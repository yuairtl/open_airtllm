#!/usr/bin/env python3
"""
airtllm_v3 Configurable Long-Context (64K Qwen3 / 256K LFM2.5) 0-ULP Golden Generator
=====================================================================================
Clean-room sparse-landmark 0-ULP trace generator for 20-bit configurable long-context (#268, #269):
  1. Real 28-layer Qwen3-0.6B NVFP4 (W_INT8-LMH) at 64K (`pos=65535->65536`, `stride=327,936`,
     `n_pages=8191`, 12 landmark pages, live Page-8191 flush & `pos_hi=1` rollover readback).
  2. Real 24-layer LFM2.5-8B-A1B at 64K ShortConv non-reset (`pos=65535->65536`) AND 256K
     (`pos=262135->262136`, `stride=655,616`, `n_pages=32766`, 12 landmark pages, live Page-32766 flush).

Implements frozen `mix32_v2_longctx` (21-bit page index & 20-bit token position) shared bit-for-bit
with `sim/fullchip/tb_w5_5k_ctx.cpp`. Non-landmark historical pages are zero (`emax=0, mant_s9=0`) and
accumulated with O(log N) bit-exact IEEE-754 RNE (`fp32_add_repeat_pos_u32`) matching sequential
tile-by-tile hardware execution 0-ULP!
"""

from __future__ import annotations

import argparse
import gc
import hashlib
import json
import os
import sys
import time
from pathlib import Path
from typing import Dict, List, Sequence, Tuple

import numpy as np

sys.path.insert(0, str(Path(__file__).resolve().parent))
import airtllm_v3_golden as g
import gen_5k_ctx_golden as g5k
import repack_lfm25_real_to_v3 as rl


# ==============================================================================
# 1. Frozen mix32_v2_longctx (21-bit Page Index & 20-bit Token Position)
# ==============================================================================

def gen_v2_page_for_head(
    attn_slot: int,
    global_kh: int,
    page_idx: int,
    head_dim: int,
) -> Tuple[np.ndarray, np.ndarray, np.ndarray, np.ndarray]:
    """Generate one landmark Page-8 BFP9 page using frozen mix32_v2_longctx:
      outer = ((s & 0x3F)<<25) | ((kh & 7)<<22) | ((is_v & 1)<<21) | (p & 0x1FFFFF)
      key   = mix32(outer) ^ (((g & 0x7F)<<4) | (i & 7))
      h     = mix32(key)
      emax[g]       = 123 + ((mix32(key_i0)>>24) & 3)
      raw9          = (h & 0x1FF) - 256
      mant_s9[g, i] = -255 if raw9 == -256 else raw9
    """
    assert head_dim in (64, 128) and 0 <= attn_slot < 64 and 0 <= global_kh < 8 and 0 <= page_idx <= 0x1FFFFF
    g_arr = (np.arange(head_dim, dtype=np.uint64) & np.uint64(0x7F)) << np.uint64(4)
    i_arr = np.arange(8, dtype=np.uint64) & np.uint64(7)
    gi_xor = g_arr[:, None] | i_arr[None, :]

    # is_v = 0: K_page8
    outer_k = ((attn_slot & 0x3F) << 25) | ((global_kh & 7) << 22) | (page_idx & 0x1FFFFF)
    base_k = np.uint64(g5k.mix32_scalar(outer_k))
    hk = g5k.mix32_vec(base_k ^ gi_xor)
    raw9_k = (hk & np.uint32(0x1FF)).astype(np.int16) - np.int16(256)
    k_mant_flat = np.where(raw9_k == np.int16(-256), np.int16(-255), raw9_k)
    k_emax_flat = (np.uint32(123) + ((hk[:, 0] >> np.uint32(24)) & np.uint32(3))).astype(np.uint8)
    k_emax = np.ascontiguousarray(k_emax_flat.reshape(g.PAGE_TOKENS, head_dim // 8))
    k_s9 = np.ascontiguousarray(k_mant_flat.reshape(g.PAGE_TOKENS, head_dim // 8, 8))

    # is_v = 1: VT_page8
    outer_v = ((attn_slot & 0x3F) << 25) | ((global_kh & 7) << 22) | (1 << 21) | (page_idx & 0x1FFFFF)
    base_v = np.uint64(g5k.mix32_scalar(outer_v))
    hv = g5k.mix32_vec(base_v ^ gi_xor)
    raw9_v = (hv & np.uint32(0x1FF)).astype(np.int16) - np.int16(256)
    vt_s9 = np.ascontiguousarray(np.where(raw9_v == np.int16(-256), np.int16(-255), raw9_v))
    vt_emax = np.ascontiguousarray((np.uint32(123) + ((hv[:, 0] >> np.uint32(24)) & np.uint32(3))).astype(np.uint8))
    return k_emax, k_s9, vt_emax, vt_s9


def gen_v2_tail_token(
    attn_slot: int,
    global_kh: int,
    tok_pos: int,
    head_dim: int,
) -> Tuple[np.ndarray, np.ndarray]:
    """Generate one BF16 tail ring token (K[D], V[D]) using frozen mix32_v2_longctx:
      outer = (1<<31) | ((s & 0x3F)<<24) | ((kh & 7)<<21) | ((is_v & 1)<<20) | (tok_pos & 0xFFFFF)
      key   = mix32(outer) ^ (d & 0x7F)
      h     = mix32(key)
      bf16  = (((h>>31)&1)<<15) | ((124 + ((h>>24)&3))<<7) | ((h>>16)&0x7F)
    """
    d_arr = np.arange(head_dim, dtype=np.uint64) & np.uint64(0x7F)
    outer_k = (1 << 31) | ((attn_slot & 0x3F) << 24) | ((global_kh & 7) << 21) | (tok_pos & 0xFFFFF)
    outer_v = outer_k | (1 << 20)
    hk = g5k.mix32_vec(np.uint64(g5k.mix32_scalar(outer_k)) ^ d_arr)
    hv = g5k.mix32_vec(np.uint64(g5k.mix32_scalar(outer_v)) ^ d_arr)

    def _to_bf16(h: np.ndarray) -> np.ndarray:
        return (
            (((h >> np.uint32(31)) & np.uint32(1)) << np.uint32(15))
            | ((np.uint32(124) + ((h >> np.uint32(24)) & np.uint32(3))) << np.uint32(7))
            | ((h >> np.uint32(16)) & np.uint32(0x7F))
        ).astype(np.uint16)

    return _to_bf16(hk), _to_bf16(hv)


def gen_v2_pages_bulk_for_head(
    attn_slot: int,
    global_kh: int,
    n_pages: int,
    head_dim: int,
) -> Tuple[np.ndarray, np.ndarray, np.ndarray, np.ndarray]:
    """Vectorized dense mix32_v2_longctx Page-8 generator for p = 0 .. n_pages - 1 (bit-identical to gen_v2_page_for_head)."""
    assert head_dim in (64, 128) and 0 <= attn_slot < 64 and 0 <= global_kh < 8 and 0 <= n_pages <= 0x200000
    p_arr = np.arange(n_pages, dtype=np.uint64) & np.uint64(0x1FFFFF)
    g_arr = (np.arange(head_dim, dtype=np.uint64) & np.uint64(0x7F)) << np.uint64(4)
    i_arr = np.arange(8, dtype=np.uint64) & np.uint64(7)
    gi_xor = g_arr[None, :, None] | i_arr[None, None, :]

    prefix = np.uint64(((attn_slot & 0x3F) << 25) | ((global_kh & 7) << 22))

    # is_v = 0: K_page8
    base_k = g5k.mix32_vec(prefix | p_arr).astype(np.uint64)[:, None, None]
    hk = g5k.mix32_vec(base_k ^ gi_xor)
    raw9_k = (hk & np.uint32(0x1FF)).astype(np.int16) - np.int16(256)
    k_mant_flat = np.where(raw9_k == np.int16(-256), np.int16(-255), raw9_k)
    k_emax_flat = (np.uint32(123) + ((hk[:, :, 0] >> np.uint32(24)) & np.uint32(3))).astype(np.uint8)
    k_emax = np.ascontiguousarray(k_emax_flat.reshape(n_pages, g.PAGE_TOKENS, head_dim // 8))
    k_s9 = np.ascontiguousarray(k_mant_flat.reshape(n_pages, g.PAGE_TOKENS, head_dim // 8, 8))

    # is_v = 1: VT_page8
    base_v = g5k.mix32_vec(prefix | np.uint64(1 << 21) | p_arr).astype(np.uint64)[:, None, None]
    hv = g5k.mix32_vec(base_v ^ gi_xor)
    raw9_v = (hv & np.uint32(0x1FF)).astype(np.int16) - np.int16(256)
    vt_s9 = np.ascontiguousarray(np.where(raw9_v == np.int16(-256), np.int16(-255), raw9_v))
    vt_emax = np.ascontiguousarray((np.uint32(123) + ((hv[:, :, 0] >> np.uint32(24)) & np.uint32(3))).astype(np.uint8))
    return k_emax, k_s9, vt_emax, vt_s9


def prepop_dense_v2_model_kv_caches(
    kv_caches: List[List[g.LayerKVCache]],
    kvh_splits: Tuple[int, int, int],
    head_dim: int,
    n_pages: int,
    tail_tok_positions: Sequence[int],
    init_kv_len: int,
) -> None:
    """Populate all attention layers & 3 channels with DENSE mix32_v2_longctx pages [0..n_pages-1] + tail ring."""
    for attn_slot, ch_kvs in enumerate(kv_caches):
        kh_base = 0
        for c, kv in enumerate(ch_kvs):
            n_kvh_c = kvh_splits[c]
            assert kv.n_kvh == n_kvh_c and kv.head_dim == head_dim
            kv.tail_k_bf16[:] = np.uint16(0)
            kv.tail_v_bf16[:] = np.uint16(0)
            for kh_loc in range(n_kvh_c):
                g_kh = kh_base + kh_loc
                ke, ks, ve, vs = gen_v2_pages_bulk_for_head(attn_slot, g_kh, n_pages, head_dim)
                kv.set_prepop_pages(kh_loc, ke, ks, ve, vs)
                for tok_pos in tail_tok_positions:
                    slot = tok_pos & (g.TAIL_RING_SLOTS - 1)
                    k_b, v_b = gen_v2_tail_token(attn_slot, g_kh, tok_pos, head_dim)
                    kv.tail_k_bf16[kh_loc, slot, :] = k_b
                    kv.tail_v_bf16[kh_loc, slot, :] = v_b
            kv.kv_len = init_kv_len
            kh_base += n_kvh_c


def build_mix32_v2_9k_sanity(head_dim: int, rope_theta: float) -> Dict:
    """Build exact cycle-0 cross-check sanity vectors for dense 9K mix32_v2_longctx (p=0,1024,1124 & tok=9000,9006)."""
    ke0, ks0, ve0, vs0 = gen_v2_page_for_head(0, 0, 0, head_dim)
    ke1024, ks1024, ve1024, vs1024 = gen_v2_page_for_head(0, 0, 1024, head_dim)
    ke1124, ks1124, ve1124, vs1124 = gen_v2_page_for_head(0, 7, 1124, head_dim)
    k0_raw = g.pack_bfp9_soa14(ke0.reshape(-1), ks0.reshape(-1, 8))
    k1024_raw = g.pack_bfp9_soa14(ke1024.reshape(-1), ks1024.reshape(-1, 8))
    vt1124_raw = g.pack_bfp9_soa14(ve1124, vs1124)

    # Verify bulk generator matches single-page generator bit-for-bit on p=0, 1024, 1124
    bk_e, bk_s, bv_e, bv_s = gen_v2_pages_bulk_for_head(0, 7, 1125, head_dim)
    assert np.array_equal(bk_e[1124], ke1124) and np.array_equal(bk_s[1124], ks1124)
    assert np.array_equal(bv_e[1124], ve1124) and np.array_equal(bv_s[1124], vs1124)

    tk9000, tv9000 = gen_v2_tail_token(0, 0, 9000, head_dim)
    tk9006, tv9006 = gen_v2_tail_token(0, 7, 9006, head_dim)

    rope_samples = {}
    for pos in (9007, 9008):
        c_u, s_u = g.rope_cos_sin_u32(pos, head_dim, rope_theta)
        rope_samples[str(pos)] = {
            "cos_first4_hex": [f"0x{int(x):08x}" for x in c_u[:4]],
            "sin_first4_hex": [f"0x{int(x):08x}" for x in s_u[:4]],
        }

    return {
        "formula_version": "mix32_v2_longctx",
        "mix32_0": f"0x{g5k.mix32_scalar(0):08x}",
        "mix32_1": f"0x{g5k.mix32_scalar(1):08x}",
        "s0_kh0_p0_k_soa_beat0_first16B_hex": k0_raw[:16].hex(),
        "s0_kh0_p1024_k_emax_first8": [int(x) for x in ke1024.reshape(-1)[:8]],
        "s0_kh0_p1024_k_soa_beat0_first16B_hex": k1024_raw[:16].hex(),
        "s0_kh7_p1124_vt_emax_first8": [int(x) for x in ve1124[:8]],
        "s0_kh7_p1124_vt_g0_s9": [int(x) for x in vs1124[0]],
        "s0_kh7_p1124_vt_soa_beat0_first16B_hex": vt1124_raw[:16].hex(),
        "s0_kh0_tok9000_tail_k_bf16_first8_hex": [f"0x{int(x):04x}" for x in tk9000[:8]],
        "s0_kh0_tok9000_tail_v_bf16_first8_hex": [f"0x{int(x):04x}" for x in tv9000[:8]],
        "s0_kh7_tok9006_tail_k_bf16_first8_hex": [f"0x{int(x):04x}" for x in tk9006[:8]],
        "s0_kh7_tok9006_tail_v_bf16_first8_hex": [f"0x{int(x):04x}" for x in tv9006[:8]],
        "rope_20b_samples": rope_samples,
    }


def prepop_sparse_model_kv_caches(
    kv_caches: List[List[g.LayerKVCache]],
    kvh_splits: Tuple[int, int, int],
    head_dim: int,
    n_pages: int,
    landmark_pages: Sequence[int],
    tail_tok_positions: Sequence[int],
    init_kv_len: int,
) -> None:
    """Populate all attention layers & 3 channels with sparse-landmark Page-8 + BF16 tail ring state."""
    for attn_slot, ch_kvs in enumerate(kv_caches):
        kh_base = 0
        for c, kv in enumerate(ch_kvs):
            n_kvh_c = kvh_splits[c]
            assert kv.n_kvh == n_kvh_c and kv.head_dim == head_dim
            kv.tail_k_bf16[:] = np.uint16(0)
            kv.tail_v_bf16[:] = np.uint16(0)
            for kh_loc in range(n_kvh_c):
                g_kh = kh_base + kh_loc
                lm_dict = {
                    int(p): gen_v2_page_for_head(attn_slot, g_kh, int(p), head_dim)
                    for p in landmark_pages
                }
                kv.set_sparse_prepop_pages(kh_loc, n_pages, lm_dict)
                for tok_pos in tail_tok_positions:
                    slot = tok_pos & (g.TAIL_RING_SLOTS - 1)
                    k_b, v_b = gen_v2_tail_token(attn_slot, g_kh, tok_pos, head_dim)
                    kv.tail_k_bf16[kh_loc, slot, :] = k_b
                    kv.tail_v_bf16[kh_loc, slot, :] = v_b
            kv.kv_len = init_kv_len
            kh_base += n_kvh_c


def build_mix32_v2_sanity(head_dim: int, rope_theta: float) -> Dict:
    """Build exact cycle-0 cross-check sanity vectors for mix32_v2_longctx & 20-bit RoPE."""
    ke8190, ks8190, ve8190, vs8190 = gen_v2_page_for_head(0, 0, 8190, head_dim)
    k8190_raw = g.pack_bfp9_soa14(ke8190.reshape(-1), ks8190.reshape(-1, 8))
    vt8190_raw = g.pack_bfp9_soa14(ve8190, vs8190)
    ke_c, ks_c = g.unpack_bfp9_soa14(k8190_raw, head_dim)
    assert np.array_equal(ke_c.reshape(8, head_dim // 8), ke8190)
    assert np.array_equal(ks_c.reshape(8, head_dim // 8, 8), ks8190)

    ke32765, ks32765, ve32765, vs32765 = gen_v2_page_for_head(0, 7, 32765, head_dim)
    k32765_raw = g.pack_bfp9_soa14(ke32765.reshape(-1), ks32765.reshape(-1, 8))
    vt32765_raw = g.pack_bfp9_soa14(ve32765, vs32765)
    ve_c, vs_c = g.unpack_bfp9_soa14(vt32765_raw, head_dim)
    assert np.array_equal(ve_c, ve32765) and np.array_equal(vs_c, vs32765)

    tk65528, tv65528 = gen_v2_tail_token(0, 0, 65528, head_dim)
    tk262128, tv262128 = gen_v2_tail_token(0, 7, 262128, head_dim)

    rope_samples = {}
    for pos in (65535, 65536, 262135, 262136):
        c_u, s_u = g.rope_cos_sin_u32(pos, head_dim, rope_theta)
        rope_samples[str(pos)] = {
            "cos_first4_hex": [f"0x{int(x):08x}" for x in c_u[:4]],
            "sin_first4_hex": [f"0x{int(x):08x}" for x in s_u[:4]],
        }

    return {
        "formula_version": "mix32_v2_longctx",
        "mix32_0": f"0x{g5k.mix32_scalar(0):08x}",
        "mix32_1": f"0x{g5k.mix32_scalar(1):08x}",
        "s0_kh0_p8190_k_emax_first8": [int(x) for x in ke8190.reshape(-1)[:8]],
        "s0_kh0_p8190_k_g0_s9": [int(x) for x in ks8190.reshape(-1, 8)[0]],
        "s0_kh0_p8190_k_soa_beat0_first16B_hex": k8190_raw[:16].hex(),
        "s0_kh0_p8190_k_soa_beat1_first16B_hex": k8190_raw[64:80].hex(),
        "s0_kh0_p8190_vt_soa_beat0_first16B_hex": vt8190_raw[:16].hex(),
        "s0_kh7_p32765_k_emax_first8": [int(x) for x in ke32765.reshape(-1)[:8]],
        "s0_kh7_p32765_k_soa_beat0_first16B_hex": k32765_raw[:16].hex(),
        "s0_kh7_p32765_vt_emax_first8": [int(x) for x in ve32765[:8]],
        "s0_kh7_p32765_vt_g0_s9": [int(x) for x in vs32765[0]],
        "s0_kh7_p32765_vt_soa_beat0_first16B_hex": vt32765_raw[:16].hex(),
        "s0_kh0_tok65528_tail_k_bf16_first8_hex": [f"0x{int(x):04x}" for x in tk65528[:8]],
        "s0_kh0_tok65528_tail_v_bf16_first8_hex": [f"0x{int(x):04x}" for x in tv65528[:8]],
        "s0_kh7_tok262128_tail_k_bf16_first8_hex": [f"0x{int(x):04x}" for x in tk262128[:8]],
        "s0_kh7_tok262128_tail_v_bf16_first8_hex": [f"0x{int(x):04x}" for x in tv262128[:8]],
        "rope_20b_samples": rope_samples,
    }


def self_verify_long_ctx_primitives() -> None:
    """Assert mix32_v2_longctx sparse FA-2 == dense scalar ref 0-ULP on D=128 & D=64 + 20-bit RoPE."""
    rng = np.random.default_rng(777)
    for head_dim in (128, 64):
        n_pages = 96
        lms = [0, 1, 15, 16, 47, 48, 94, 95]
        kv_sp = g.LayerKVCache(n_kvh=1, head_dim=head_dim)
        kv_dn = g.LayerKVCache(n_kvh=1, head_dim=head_dim)
        lm_dict = {}
        ke_all = np.zeros((n_pages, 8, head_dim // 8), dtype=np.uint8)
        ks_all = np.zeros((n_pages, 8, head_dim // 8, 8), dtype=np.int16)
        ve_all = np.zeros((n_pages, head_dim), dtype=np.uint8)
        vs_all = np.zeros((n_pages, head_dim, 8), dtype=np.int16)
        for p in lms:
            ke, ks, ve, vs = gen_v2_page_for_head(0, 0, p, head_dim)
            lm_dict[p] = (ke, ks, ve, vs)
            ke_all[p], ks_all[p], ve_all[p], vs_all[p] = ke, ks, ve, vs
        kv_sp.set_sparse_prepop_pages(0, n_pages, lm_dict)
        kv_dn.set_prepop_pages(0, ke_all, ks_all, ve_all, vs_all)
        base_pos = n_pages * 8
        for j in range(7):
            tp = base_pos + j
            kb, vb = gen_v2_tail_token(0, 0, tp, head_dim)
            kv_sp.tail_k_bf16[0, tp & 31] = kb
            kv_sp.tail_v_bf16[0, tp & 31] = vb
            kv_dn.tail_k_bf16[0, tp & 31] = kb
            kv_dn.tail_v_bf16[0, tp & 31] = vb
        kv_sp.kv_len = base_pos + 7
        kv_dn.kv_len = base_pos + 7
        for step in range(2):
            pos = kv_sp.kv_len
            kb = g.fp32_to_bf16_u16(g.f32_to_u32(rng.standard_normal((1, head_dim)).astype(np.float32) * 0.5))
            vb = g.fp32_to_bf16_u16(g.f32_to_u32(rng.standard_normal((1, head_dim)).astype(np.float32) * 0.5))
            kv_sp.append_token(kb, vb)
            kv_dn.append_token(kb, vb)
            q0 = g.fp32_to_bf16_u16(g.f32_to_u32(rng.standard_normal(head_dim).astype(np.float32)))
            q1 = g.fp32_to_bf16_u16(g.f32_to_u32(rng.standard_normal(head_dim).astype(np.float32)))
            o0_sp, o1_sp = g.fa2_dual_head_u32(q0, q1, kv_sp, 0, pos, use_fast_vec=True)
            o0_rf, o1_rf = g.fa2_dual_head_u32(q0, q1, kv_dn, 0, pos, use_fast_vec=False)
            assert np.array_equal(o0_sp, o0_rf) and np.array_equal(o1_sp, o1_rf), (
                f"v2 sparse mismatch D={head_dim} step={step}"
            )
    c0, s0 = g.rope_cos_sin_u32(0, 128, 1_000_000.0)
    c64k, s64k = g.rope_cos_sin_u32(65536, 128, 1_000_000.0)
    assert not np.array_equal(c0, c64k) and not np.array_equal(s0, s64k)
    print("[self_verify_v2] PASS: mix32_v2_longctx sparse FA-2 == dense scalar ref 0-ULP (D=128 & D=64) + 20b RoPE", flush=True)


def _format_ckpt(
    pos: int,
    in_tok: int,
    kv_len_after: int,
    n_pages_after: int,
    global_topk: List[Tuple[int, int]],
    ch_topk: List[List[Tuple[int, int]]],
    h_fin_u32: np.ndarray,
) -> Dict:
    h_bytes = np.ascontiguousarray(h_fin_u32, dtype="<u4").tobytes()
    return {
        "pos": int(pos),
        "pos_lo16": int(pos & 0xFFFF),
        "pos_hi4": int((pos >> 16) & 0xF),
        "in_tok": int(in_tok),
        "kv_len_after": int(kv_len_after),
        "n_pages_after": int(n_pages_after),
        "page_flushed": bool((pos & 7) == 7),
        "flushed_page_idx": int(pos >> 3) if (pos & 7) == 7 else None,
        "top1_id": int(global_topk[0][0]),
        "top1_u32": int(global_topk[0][1]),
        "top1_u32_hex": f"0x{int(global_topk[0][1]):08x}",
        "global_topk": [[int(tid), int(val)] for tid, val in global_topk],
        "global_topk_hex": [[int(tid), f"0x{int(val):08x}"] for tid, val in global_topk],
        "ch_topk": [[[int(tid), int(val)] for tid, val in ch_l] for ch_l in ch_topk],
        "h_fin_sha256": hashlib.sha256(h_bytes).hexdigest(),
        "h_fin_first8_hex": [f"0x{int(x):08x}" for x in h_fin_u32[:8]],
    }


def _atomic_write_json(path: Path, obj: Dict) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    tmp = path.with_suffix(path.suffix + ".tmp")
    tmp.write_text(json.dumps(obj, indent=2))
    os.replace(tmp, path)


# ==============================================================================
# 2. Real 28L Qwen3-0.6B NVFP4 64K Golden Trace Generator
# ==============================================================================

QWEN3_64K_LANDMARKS = [0, 1, 511, 512, 639, 640, 1023, 1024, 4095, 4096, 8189, 8190]
QWEN3_64K_TOKS = [(65535, 785), (65536, 6722)]


def run_qwen3_64k_golden(qwen3_dir: Path, out_dir: Path) -> Dict:
    t0 = time.time()
    print(f"[qwen3_64k] Loading real 28L Qwen3-0.6B (nvfp4_w8lmh) from {qwen3_dir}...", flush=True)
    m = g.Qwen3V3Golden(qwen3_dir, mode="nvfp4_w8lmh")
    print(f"[qwen3_64k] Loaded in {time.time() - t0:.1f}s. Pre-popping 8,191 sparse pages (12 landmarks) + tail 65528..65534...", flush=True)

    t1 = time.time()
    m.reset_cache()
    prepop_sparse_model_kv_caches(
        m.kv_caches, m.kvh_splits, m.head_dim,
        n_pages=8191,
        landmark_pages=QWEN3_64K_LANDMARKS,
        tail_tok_positions=range(65528, 65535),
        init_kv_len=65535,
    )
    m.pos = 65535

    ckpts: Dict[str, Dict] = {}
    for pos, tid in QWEN3_64K_TOKS:
        assert m.pos == pos
        ts = time.time()
        g_tk, _, tr = m.forward_token(tid, return_trace=True, compute_logits=True)
        kv0 = m.kv_caches[0][0]
        ck = _format_ckpt(
            pos, tid, kv0.kv_len, kv0.num_committed_pages(0),
            tr["global_topk"], tr["ch_topk"], tr["h_fin_u32"],
        )
        ckpts[str(pos)] = ck
        print(
            f"  [qwen3_64k] pos={pos} (hi={pos>>16}, lo=0x{pos&0xFFFF:04x}) tok={tid} -> "
            f"top1={ck['top1_id']} ({ck['top1_u32_hex']}), kv_len={ck['kv_len_after']}, "
            f"pages={ck['n_pages_after']} ({time.time()-ts:.2f}s)",
            flush=True,
        )

    result = {
        "model": "Qwen3-0.6B",
        "mode": "nvfp4_w8lmh",
        "formula_version": "mix32_v2_longctx",
        "max_ctx": 65536,
        "n_layers": m.n_layers,
        "head_dim": m.head_dim,
        "kvh_splits": list(m.kvh_splits),
        "kv_base_64k_start": 0x1000,
        "kv_layer_stride_64k": 0x03C1,
        "kv_head_stride_beats": 327936,
        "mix32_v2_sanity": build_mix32_v2_sanity(m.head_dim, m.rope_theta),
        "test_64k_rollover": {
            "init_n_pages": 8191,
            "landmark_pages": QWEN3_64K_LANDMARKS,
            "init_tail_tok_positions": list(range(65528, 65535)),
            "init_kv_len": 65535,
            "start_pos": 65535,
            "tok_ids": [t for _, t in QWEN3_64K_TOKS],
            "checkpoints": ckpts,
            "runtime_seconds": round(time.time() - t1, 2),
        },
        "runtime_seconds": round(time.time() - t0, 2),
    }
    out_path = out_dir / "qwen3_nvfp4_64k_trace.json"
    _atomic_write_json(out_path, result)
    print(f"[qwen3_64k] SAVED {out_path} in {result['runtime_seconds']}s!", flush=True)
    del m
    gc.collect()
    return result


# ==============================================================================
# 3. Real 24L LFM2.5-8B-A1B 64K ShortConv + 256K Flush Golden Trace Generator
# ==============================================================================

LFM25_64K_SC_LANDMARKS = [0, 1, 511, 512, 1023, 1024, 4095, 4096, 8190]
LFM25_64K_SC_TOKS = [(65535, 124894), (65536, 9555)]

LFM25_256K_LANDMARKS = [0, 1, 511, 512, 1023, 1024, 8191, 8192, 16383, 16384, 32764, 32765]
LFM25_256K_TOKS = [(262135, 124894), (262136, 9555)]


def run_lfm25_256k_golden(packed_dir: Path, model_dir: Path, out_dir: Path) -> Dict:
    t0 = time.time()
    print(f"[lfm25_256k] Opening real 24L LFM2.5-8B-A1B mmap from {packed_dir}...", flush=True)
    m = rl.PackedLFM25V3Golden(packed_dir, model_dir)

    # --- Subtest 1: test_shortconv_65536 ---
    print("[lfm25_256k] Running test_shortconv_65536 (n_pages=8191, pos=65535->65536, ShortConv init=0)...", flush=True)
    t1 = time.time()
    m.reset_state()
    prepop_sparse_model_kv_caches(
        m.kv_caches, m.kvh_splits, m.head_dim,
        n_pages=8191,
        landmark_pages=LFM25_64K_SC_LANDMARKS,
        tail_tok_positions=range(65528, 65535),
        init_kv_len=65535,
    )
    m.pos = 65535
    sc64k_ckpts: Dict[str, Dict] = {}
    for pos, tid in LFM25_64K_SC_TOKS:
        assert m.pos == pos
        ts = time.time()
        g_tk, diag = m.forward_batch([tid], compute_logits=True)
        kv0 = m.kv_caches[0][0]
        ck = _format_ckpt(
            pos, tid, kv0.kv_len, kv0.num_committed_pages(0),
            diag["global_topk"], diag["ch_topk"], diag["h_fin_last_u32"],
        )
        ck["moe_top4"] = diag["moe_top4_last"]
        sc64k_ckpts[str(pos)] = ck
        print(
            f"  [shortconv_65536] pos={pos} tok={tid} -> top1={ck['top1_id']} ({ck['top1_u32_hex']}), "
            f"kv_len={ck['kv_len_after']}, pages={ck['n_pages_after']} ({time.time()-ts:.2f}s)",
            flush=True,
        )
    t_sc64k = time.time() - t1

    # --- Subtest 2: test_256k_flush ---
    print("[lfm25_256k] Running test_256k_flush (n_pages=32766, pos=262135->262136, ShortConv init=0)...", flush=True)
    t2 = time.time()
    m.reset_state()
    prepop_sparse_model_kv_caches(
        m.kv_caches, m.kvh_splits, m.head_dim,
        n_pages=32766,
        landmark_pages=LFM25_256K_LANDMARKS,
        tail_tok_positions=range(262128, 262135),
        init_kv_len=262135,
    )
    m.pos = 262135
    f256k_ckpts: Dict[str, Dict] = {}
    for pos, tid in LFM25_256K_TOKS:
        assert m.pos == pos
        ts = time.time()
        g_tk, diag = m.forward_batch([tid], compute_logits=True)
        kv0 = m.kv_caches[0][0]
        ck = _format_ckpt(
            pos, tid, kv0.kv_len, kv0.num_committed_pages(0),
            diag["global_topk"], diag["ch_topk"], diag["h_fin_last_u32"],
        )
        ck["moe_top4"] = diag["moe_top4_last"]
        f256k_ckpts[str(pos)] = ck
        print(
            f"  [256k_flush]      pos={pos} tok={tid} -> top1={ck['top1_id']} ({ck['top1_u32_hex']}), "
            f"kv_len={ck['kv_len_after']}, pages={ck['n_pages_after']} ({time.time()-ts:.2f}s)",
            flush=True,
        )
    t_256k = time.time() - t2

    result = {
        "model": "LFM2.5-8B-A1B",
        "mode": "real_24l_nvfp4_w8lmh",
        "formula_version": "mix32_v2_longctx",
        "max_ctx": 262144,
        "n_layers": m.n_layers,
        "attn_layers": [2, 6, 10, 14, 18, 21],
        "head_dim": m.head_dim,
        "kvh_splits": list(m.kvh_splits),
        "moe_splits": list(m.moe_splits),
        "kv_base_64k_start": 0x8000,
        "kv_layer_stride_64k": 0x0781,
        "kv_head_stride_beats": 655616,
        "shortconv_init_zero_per_subtest": True,
        "mix32_v2_sanity": build_mix32_v2_sanity(m.head_dim, m.rope_theta),
        "test_shortconv_65536": {
            "init_n_pages": 8191,
            "landmark_pages": LFM25_64K_SC_LANDMARKS,
            "init_tail_tok_positions": list(range(65528, 65535)),
            "init_kv_len": 65535,
            "start_pos": 65535,
            "tok_ids": [t for _, t in LFM25_64K_SC_TOKS],
            "checkpoints": sc64k_ckpts,
            "runtime_seconds": round(t_sc64k, 2),
        },
        "test_256k_flush": {
            "init_n_pages": 32766,
            "landmark_pages": LFM25_256K_LANDMARKS,
            "init_tail_tok_positions": list(range(262128, 262135)),
            "init_kv_len": 262135,
            "start_pos": 262135,
            "tok_ids": [t for _, t in LFM25_256K_TOKS],
            "checkpoints": f256k_ckpts,
            "runtime_seconds": round(t_256k, 2),
        },
        "runtime_seconds": round(time.time() - t0, 2),
    }
    out_path = out_dir / "lfm25_24l_256k_trace.json"
    _atomic_write_json(out_path, result)
    print(f"[lfm25_256k] SAVED {out_path} in {result['runtime_seconds']}s!", flush=True)
    m.close()
    del m
    gc.collect()
    return result


# ==============================================================================
# 4. Fast Dense 9K (pos=9007->9008, 1,125 dense pages > 8K ceiling!) Golden Runners
# ==============================================================================

QWEN3_9K_TOKS = [(9007, 785), (9008, 6722)]
LFM25_9K_TOKS = [(9007, 124894), (9008, 9555)]


def run_qwen3_9k_golden(qwen3_dir: Path, out_dir: Path) -> Dict:
    t0 = time.time()
    print(f"[qwen3_9k] Loading real 28L Qwen3-0.6B (nvfp4_w8lmh) from {qwen3_dir}...", flush=True)
    m = g.Qwen3V3Golden(qwen3_dir, mode="nvfp4_w8lmh")
    print(f"[qwen3_9k] Loaded in {time.time() - t0:.1f}s. Pre-popping 1,125 DENSE pages (mix32_v2) + tail 9000..9006...", flush=True)

    t1 = time.time()
    m.reset_cache()
    prepop_dense_v2_model_kv_caches(
        m.kv_caches, m.kvh_splits, m.head_dim,
        n_pages=1125, tail_tok_positions=range(9000, 9007), init_kv_len=9007,
    )
    m.pos = 9007
    print(f"[qwen3_9k] Pre-popped 1,125 dense pages across 28L x 8kvh in {time.time() - t1:.2f}s.", flush=True)

    ckpts: Dict[str, Dict] = {}
    for pos, tid in QWEN3_9K_TOKS:
        assert m.pos == pos
        ts = time.time()
        g_tk, _, tr = m.forward_token(tid, return_trace=True, compute_logits=True)
        kv0 = m.kv_caches[0][0]
        ck = _format_ckpt(
            pos, tid, kv0.kv_len, kv0.num_committed_pages(0),
            tr["global_topk"], tr["ch_topk"], tr["h_fin_u32"],
        )
        ckpts[str(pos)] = ck
        print(
            f"  [qwen3_9k] pos={pos} tok={tid} -> top1={ck['top1_id']} ({ck['top1_u32_hex']}), "
            f"kv_len={ck['kv_len_after']}, pages={ck['n_pages_after']} ({time.time()-ts:.2f}s)",
            flush=True,
        )

    result = {
        "model": "Qwen3-0.6B",
        "mode": "nvfp4_w8lmh",
        "formula_version": "mix32_v2_longctx",
        "dense_pages": True,
        "max_ctx": 65536,
        "n_layers": m.n_layers,
        "head_dim": m.head_dim,
        "kvh_splits": list(m.kvh_splits),
        "kv_base_64k_start": 0x1000,
        "kv_layer_stride_64k": 0x03C1,
        "kv_head_stride_beats": 327936,
        "mix32_v2_sanity": build_mix32_v2_9k_sanity(m.head_dim, m.rope_theta),
        "test_9k_flush": {
            "init_n_pages": 1125,
            "init_tail_tok_positions": list(range(9000, 9007)),
            "init_kv_len": 9007,
            "start_pos": 9007,
            "tok_ids": [t for _, t in QWEN3_9K_TOKS],
            "checkpoints": ckpts,
            "runtime_seconds": round(time.time() - t1, 2),
        },
        "runtime_seconds": round(time.time() - t0, 2),
    }
    out_path = out_dir / "qwen3_nvfp4_9k_trace.json"
    _atomic_write_json(out_path, result)
    print(f"[qwen3_9k] SAVED {out_path} in {result['runtime_seconds']}s!", flush=True)
    del m
    gc.collect()
    return result


def run_lfm25_9k_golden(packed_dir: Path, model_dir: Path, out_dir: Path) -> Dict:
    t0 = time.time()
    print(f"[lfm25_9k] Opening real 24L LFM2.5-8B-A1B mmap from {packed_dir}...", flush=True)
    m = rl.PackedLFM25V3Golden(packed_dir, model_dir)

    t1 = time.time()
    m.reset_state()
    prepop_dense_v2_model_kv_caches(
        m.kv_caches, m.kvh_splits, m.head_dim,
        n_pages=1125, tail_tok_positions=range(9000, 9007), init_kv_len=9007,
    )
    m.pos = 9007
    print(f"[lfm25_9k] Pre-popped 1,125 dense pages across 6 AttnL x 8kvh in {time.time() - t1:.2f}s.", flush=True)

    ckpts: Dict[str, Dict] = {}
    for pos, tid in LFM25_9K_TOKS:
        assert m.pos == pos
        ts = time.time()
        g_tk, diag = m.forward_batch([tid], compute_logits=True)
        kv0 = m.kv_caches[0][0]
        ck = _format_ckpt(
            pos, tid, kv0.kv_len, kv0.num_committed_pages(0),
            diag["global_topk"], diag["ch_topk"], diag["h_fin_last_u32"],
        )
        ck["moe_top4"] = diag["moe_top4_last"]
        ckpts[str(pos)] = ck
        print(
            f"  [lfm25_9k] pos={pos} tok={tid} -> top1={ck['top1_id']} ({ck['top1_u32_hex']}), "
            f"kv_len={ck['kv_len_after']}, pages={ck['n_pages_after']} ({time.time()-ts:.2f}s)",
            flush=True,
        )

    result = {
        "model": "LFM2.5-8B-A1B",
        "mode": "real_24l_nvfp4_w8lmh",
        "formula_version": "mix32_v2_longctx",
        "dense_pages": True,
        "max_ctx": 262144,
        "n_layers": m.n_layers,
        "attn_layers": [2, 6, 10, 14, 18, 21],
        "head_dim": m.head_dim,
        "kvh_splits": list(m.kvh_splits),
        "moe_splits": list(m.moe_splits),
        "kv_base_64k_start": 0x8000,
        "kv_layer_stride_64k": 0x0781,
        "kv_head_stride_beats": 655616,
        "shortconv_init_zero": True,
        "mix32_v2_sanity": build_mix32_v2_9k_sanity(m.head_dim, m.rope_theta),
        "test_9k_flush": {
            "init_n_pages": 1125,
            "init_tail_tok_positions": list(range(9000, 9007)),
            "init_kv_len": 9007,
            "start_pos": 9007,
            "tok_ids": [t for _, t in LFM25_9K_TOKS],
            "checkpoints": ckpts,
            "runtime_seconds": round(time.time() - t1, 2),
        },
        "runtime_seconds": round(time.time() - t0, 2),
    }
    out_path = out_dir / "lfm25_24l_9k_trace.json"
    _atomic_write_json(out_path, result)
    print(f"[lfm25_9k] SAVED {out_path} in {result['runtime_seconds']}s!", flush=True)
    m.close()
    del m
    gc.collect()
    return result


def main() -> None:
    ap = argparse.ArgumentParser(description="airtllm_v3 Long-Context (9K/64K/256K) 0-ULP Golden Trace Generator")
    ap.add_argument("--qwen3-dir", type=str, default=None, help="HF Qwen3-0.6B model directory")
    ap.add_argument("--lfm25-packed", type=str, default=None, help="airtllm_v3 packed_lfm25_24l_real directory")
    ap.add_argument("--lfm25-model", type=str, default=None, help="HF LFM2.5-8B-A1B model directory")
    ap.add_argument("--out-dir", type=str, default=None, help="Output directory for long-ctx trace JSONs")
    ap.add_argument("--mode-9k", action="store_true", help="Generate dense 9K (pos=9007->9008, 1125 pages) traces")
    ap.add_argument("--qwen3-only", action="store_true")
    ap.add_argument("--lfm25-only", action="store_true")
    ap.add_argument("--self-verify-only", action="store_true")
    args = ap.parse_args()

    self_verify_long_ctx_primitives()
    if args.self_verify_only:
        return

    assert args.out_dir, "--out-dir is required"
    out_dir = Path(args.out_dir)
    out_dir.mkdir(parents=True, exist_ok=True)
    if args.mode_9k:
        if not args.lfm25_only:
            assert args.qwen3_dir, "--qwen3-dir is required unless --lfm25-only"
            run_qwen3_9k_golden(Path(args.qwen3_dir), out_dir)
        if not args.qwen3_only:
            assert args.lfm25_packed and args.lfm25_model, "--lfm25-packed and --lfm25-model are required unless --qwen3-only"
            run_lfm25_9k_golden(Path(args.lfm25_packed), Path(args.lfm25_model), out_dir)
        return

    if not args.lfm25_only:
        assert args.qwen3_dir, "--qwen3-dir is required unless --lfm25-only"
        run_qwen3_64k_golden(Path(args.qwen3_dir), out_dir)
    if not args.qwen3_only:
        assert args.lfm25_packed and args.lfm25_model, "--lfm25-packed and --lfm25-model are required unless --qwen3-only"
        run_lfm25_256k_golden(Path(args.lfm25_packed), Path(args.lfm25_model), out_dir)


if __name__ == "__main__":
    main()
