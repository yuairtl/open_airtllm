#!/usr/bin/env python3
"""
airtllm_v3 5K-Context (pos=5120, kv_len=5121, 8K-headroom 1024-page) 0-ULP Golden Generator
===========================================================================================
Clean-room deterministic 5K-context pre-population + full-model 0-ULP trace generator for:
  1. Real 28-layer Qwen3-0.6B (NVFP4 body + W_INT8 LM_HEAD, D=128, GQA=2, 8 KV heads)
  2. Real 24-layer LFM2.5-8B-A1B (6 Attn D=64 GQA=4 + 18 ShortConv + 2 Dense + 22 MoE)

Implements the frozen v1 deterministic `mix32` KV pre-population contract shared bit-for-bit
with Verilator full-chip 5K testbench `sim/fullchip/tb_w5_5k_ctx.cpp`:
  - Historical Page-8 BFP9 pages (`p = 0 .. n_pages - 1`, K_page8 + VT_page8)
  - 32-slot BF16 Tail Ring pre-populated slots (`slot = tok_pos & 31`)
  - Test A (`test_decode_flush`): 640 pages + tail slots 24..31 (kv_len=5120), 9 tokens
    pos=5120..5128 crossing live Page-8 flush at page_idx=640 (pos=5127 -> 5128 readback)
  - Test B (`test_prefill_5k`): 638 pages + tail slots 16..21 (kv_len=5110), multi-token
    Prefill crossing 5K boundary (flushing pages 638 & 639) + follow-on decode token!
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
import repack_lfm25_real_to_v3 as rl


# ==============================================================================
# 1. Frozen v1 mix32 PRNG & Deterministic 5K KV Cache Pre-Population
# ==============================================================================

def mix32_scalar(x: int) -> int:
    """Frozen v1 mix32 matching C++ uint32_t bit-for-bit."""
    x = (int(x) ^ 0x9E3779B9) & 0xFFFF_FFFF
    x = (x * 0x85EBCA6B) & 0xFFFF_FFFF
    x = (x ^ (x >> 13)) & 0xFFFF_FFFF
    x = (x * 0xC2B2AE35) & 0xFFFF_FFFF
    x = (x ^ (x >> 16)) & 0xFFFF_FFFF
    return x


def mix32_vec(x: np.ndarray) -> np.ndarray:
    """Vectorized uint64-masked mix32 (zero overflow warnings, bit-identical to mix32_scalar)."""
    m32 = np.uint64(0xFFFF_FFFF)
    u = np.asarray(x, dtype=np.uint64) & m32
    u = (u ^ np.uint64(0x9E3779B9)) & m32
    u = (u * np.uint64(0x85EBCA6B)) & m32
    u = (u ^ (u >> np.uint64(13))) & m32
    u = (u * np.uint64(0xC2B2AE35)) & m32
    u = (u ^ (u >> np.uint64(16))) & m32
    return u.astype(np.uint32)


def gen_prepop_pages_for_head(
    attn_slot: int,
    global_kh: int,
    n_pages: int,
    head_dim: int,
) -> Tuple[np.ndarray, np.ndarray, np.ndarray, np.ndarray]:
    """Generate deterministic historical Page-8 BFP9 pages p = 0 .. n_pages - 1 for (attn_slot, global_kh).
    Key layout (bit 31 = 0):
      key = ((s & 0x3F)<<25) | ((kh & 7)<<22) | ((p & 0x3FF)<<12) | ((is_v & 1)<<11) | ((g & 0x7F)<<4) | (i & 7)
      h = mix32(key)
      raw9 = (h & 0x1FF) - 256
      mant_s9[g, i] = -255 if raw9 == -256 else raw9
      emax[g] = 123 + ((mix32(key_i0) >> 24) & 3)
    Returns:
      k_emax  [n_pages, 8, head_dim//8]    uint8
      k_s9    [n_pages, 8, head_dim//8, 8] int16
      vt_emax [n_pages, head_dim]          uint8
      vt_s9   [n_pages, head_dim, 8]       int16
    """
    assert head_dim in (64, 128) and 0 <= attn_slot < 64 and 0 <= global_kh < 8 and 0 <= n_pages <= 1024
    prefix = np.uint64(((attn_slot & 0x3F) << 25) | ((global_kh & 7) << 22))
    p_arr = (np.arange(n_pages, dtype=np.uint64) & np.uint64(0x3FF)) << np.uint64(12)
    g_arr = (np.arange(head_dim, dtype=np.uint64) & np.uint64(0x7F)) << np.uint64(4)
    i_arr = np.arange(8, dtype=np.uint64) & np.uint64(7)
    base = prefix | p_arr[:, None, None] | g_arr[None, :, None] | i_arr[None, None, :]

    # is_v = 0: K_page8
    hk = mix32_vec(base)
    raw9_k = (hk & np.uint32(0x1FF)).astype(np.int16) - np.int16(256)
    k_mant_flat = np.where(raw9_k == np.int16(-256), np.int16(-255), raw9_k)
    k_emax_flat = (np.uint32(123) + ((hk[:, :, 0] >> np.uint32(24)) & np.uint32(3))).astype(np.uint8)
    k_emax = np.ascontiguousarray(k_emax_flat.reshape(n_pages, g.PAGE_TOKENS, head_dim // 8))
    k_s9 = np.ascontiguousarray(k_mant_flat.reshape(n_pages, g.PAGE_TOKENS, head_dim // 8, 8))

    # is_v = 1: VT_page8
    hv = mix32_vec(base | np.uint64(1 << 11))
    raw9_v = (hv & np.uint32(0x1FF)).astype(np.int16) - np.int16(256)
    vt_s9 = np.ascontiguousarray(np.where(raw9_v == np.int16(-256), np.int16(-255), raw9_v))
    vt_emax = np.ascontiguousarray(
        (np.uint32(123) + ((hv[:, :, 0] >> np.uint32(24)) & np.uint32(3))).astype(np.uint8)
    )
    return k_emax, k_s9, vt_emax, vt_s9


def gen_prepop_tail_token(
    attn_slot: int,
    global_kh: int,
    tok_pos: int,
    head_dim: int,
) -> Tuple[np.ndarray, np.ndarray]:
    """Generate deterministic BF16 tail ring (K[D], V[D]) for (attn_slot, global_kh, tok_pos).
    Key layout (bit 31 = 1):
      key = (1<<31) | ((s & 0x3F)<<25) | ((kh & 7)<<22) | ((tok_pos & 0x1FFF)<<9) | ((is_v & 1)<<8) | (d & 0x7F)
      h = mix32(key)
      bf16_u16 = (((h>>31)&1)<<15) | ((124 + ((h>>24)&3))<<7) | ((h>>16)&0x7F)
    """
    d_arr = np.arange(head_dim, dtype=np.uint64) & np.uint64(0x7F)
    base = (
        np.uint64(1 << 31)
        | np.uint64((attn_slot & 0x3F) << 25)
        | np.uint64((global_kh & 7) << 22)
        | np.uint64((tok_pos & 0x1FFF) << 9)
        | d_arr
    )
    hk = mix32_vec(base)
    hv = mix32_vec(base | np.uint64(1 << 8))

    def _to_bf16(h: np.ndarray) -> np.ndarray:
        return (
            (((h >> np.uint32(31)) & np.uint32(1)) << np.uint32(15))
            | ((np.uint32(124) + ((h >> np.uint32(24)) & np.uint32(3))) << np.uint32(7))
            | ((h >> np.uint32(16)) & np.uint32(0x7F))
        ).astype(np.uint16)

    return _to_bf16(hk), _to_bf16(hv)


def prepop_model_kv_caches(
    kv_caches: List[List[g.LayerKVCache]],
    kvh_splits: Tuple[int, int, int],
    head_dim: int,
    n_pages: int,
    tail_tok_positions: Sequence[int],
    init_kv_len: int,
) -> None:
    """Populate all attention layers & 3 channels (global kh 0..7) with deterministic 5K KV state."""
    for attn_slot, ch_kvs in enumerate(kv_caches):
        kh_base = 0
        for c, kv in enumerate(ch_kvs):
            n_kvh_c = kvh_splits[c]
            assert kv.n_kvh == n_kvh_c and kv.head_dim == head_dim
            kv.tail_k_bf16[:] = np.uint16(0)
            kv.tail_v_bf16[:] = np.uint16(0)
            for kh_loc in range(n_kvh_c):
                g_kh = kh_base + kh_loc
                ke, ks, ve, vs = gen_prepop_pages_for_head(attn_slot, g_kh, n_pages, head_dim)
                kv.set_prepop_pages(kh_loc, ke, ks, ve, vs)
                for tok_pos in tail_tok_positions:
                    slot = tok_pos & (g.TAIL_RING_SLOTS - 1)
                    k_b, v_b = gen_prepop_tail_token(attn_slot, g_kh, tok_pos, head_dim)
                    kv.tail_k_bf16[kh_loc, slot, :] = k_b
                    kv.tail_v_bf16[kh_loc, slot, :] = v_b
            kv.kv_len = init_kv_len
            kh_base += n_kvh_c


def build_mix32_sanity(head_dim: int) -> Dict:
    """Build exact cycle-0 cross-check sanity vectors so C++ TB can assert mix32 + SoA 1+4 agreement."""
    ke0, ks0, _, _ = gen_prepop_pages_for_head(0, 0, 1, head_dim)
    k0_raw = g.pack_bfp9_soa14(ke0[0].reshape(-1), ks0[0].reshape(-1, 8))
    ke_chk, ks_chk = g.unpack_bfp9_soa14(k0_raw, head_dim)
    assert np.array_equal(ke_chk.reshape(8, head_dim // 8), ke0[0])
    assert np.array_equal(ks_chk.reshape(8, head_dim // 8, 8), ks0[0])

    _, _, ve639, vs639 = gen_prepop_pages_for_head(0, 7, 640, head_dim)
    vt639_raw = g.pack_bfp9_soa14(ve639[639], vs639[639])
    ve_chk, vs_chk = g.unpack_bfp9_soa14(vt639_raw, head_dim)
    assert np.array_equal(ve_chk, ve639[639]) and np.array_equal(vs_chk, vs639[639])

    tk5112, tv5112 = gen_prepop_tail_token(0, 0, 5112, head_dim)
    tk5104, tv5104 = gen_prepop_tail_token(0, 7, 5104, head_dim)

    return {
        "mix32_0": f"0x{mix32_scalar(0):08x}",
        "mix32_1": f"0x{mix32_scalar(1):08x}",
        "mix32_deadbeef": f"0x{mix32_scalar(0xDEADBEEF):08x}",
        "s0_kh0_p0_k_emax_first8": [int(x) for x in ke0[0].reshape(-1)[:8]],
        "s0_kh0_p0_k_g0_s9": [int(x) for x in ks0[0].reshape(-1, 8)[0]],
        "s0_kh0_p0_k_soa_beat0_first16B_hex": k0_raw[:16].hex(),
        "s0_kh0_p0_k_soa_beat1_first16B_hex": k0_raw[64:80].hex(),
        "s0_kh7_p639_vt_emax_first8": [int(x) for x in ve639[639][:8]],
        "s0_kh7_p639_vt_g0_s9": [int(x) for x in vs639[639][0]],
        "s0_kh7_p639_vt_soa_beat0_first16B_hex": vt639_raw[:16].hex(),
        "s0_kh0_tok5112_tail_k_bf16_first8_hex": [f"0x{int(x):04x}" for x in tk5112[:8]],
        "s0_kh0_tok5112_tail_v_bf16_first8_hex": [f"0x{int(x):04x}" for x in tv5112[:8]],
        "s0_kh7_tok5104_tail_k_bf16_first8_hex": [f"0x{int(x):04x}" for x in tk5104[:8]],
        "s0_kh7_tok5104_tail_v_bf16_first8_hex": [f"0x{int(x):04x}" for x in tv5104[:8]],
    }


def self_verify_primitives() -> None:
    """Assert mix32_vec == mix32_scalar and fast vectorized FA-2 == scalar ref 0-ULP on mix32 pages."""
    test_keys = np.array([0, 1, 2, 0x12345678, 0x80000000, 0xFFFFFFFF, (1 << 31) | 0x5A5A5A5], dtype=np.uint64)
    vec_out = mix32_vec(test_keys)
    for k, v in zip(test_keys.tolist(), vec_out.tolist()):
        assert v == mix32_scalar(k), f"mix32 mismatch on key 0x{k:08x}: {v:08x} != {mix32_scalar(k):08x}"

    rng = np.random.default_rng(12345)
    for head_dim in (128, 64):
        kv = g.LayerKVCache(n_kvh=1, head_dim=head_dim)
        ke, ks, ve, vs = gen_prepop_pages_for_head(0, 0, 16, head_dim)
        kv.set_prepop_pages(0, ke, ks, ve, vs)
        kv.kv_len = 16 * 8
        for step in range(9):  # covers partial tail + flush at step 7 + readback at step 8
            pos = kv.kv_len
            kb = g.fp32_to_bf16_u16(g.f32_to_u32(rng.standard_normal((1, head_dim)).astype(np.float32) * 0.5))
            vb = g.fp32_to_bf16_u16(g.f32_to_u32(rng.standard_normal((1, head_dim)).astype(np.float32) * 0.5))
            kv.append_token(kb, vb)
            q0 = g.fp32_to_bf16_u16(g.f32_to_u32(rng.standard_normal(head_dim).astype(np.float32)))
            q1 = g.fp32_to_bf16_u16(g.f32_to_u32(rng.standard_normal(head_dim).astype(np.float32)))
            o0_f, o1_f = g.fa2_dual_head_u32(q0, q1, kv, 0, pos, use_fast_vec=True)
            o0_r, o1_r = g.fa2_dual_head_u32(q0, q1, kv, 0, pos, use_fast_vec=False)
            assert np.array_equal(o0_f, o0_r) and np.array_equal(o1_f, o1_r), (
                f"FA-2 fast vs scalar mismatch at D={head_dim}, step={step}, pos={pos}!"
            )
    print("[self_verify] PASS: mix32_vec == mix32_scalar & FA-2 fast == scalar_ref 0-ULP (D=128 & D=64)", flush=True)


def _format_checkpoint(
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
        "in_tok": int(in_tok),
        "kv_len_after": int(kv_len_after),
        "n_pages_after": int(n_pages_after),
        "page_flushed": bool((pos & 7) == 7),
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
# 2. Real 28L Qwen3-0.6B NVFP4 (W_INT8-LMH) 5K Golden Generator
# ==============================================================================

QWEN3_DECODE_IDS = [785, 6722, 315, 9625, 374, 12095, 13, 576, 6722]
QWEN3_PREFILL_IDS = [785, 6722, 315, 9625, 374, 12095, 13, 576, 6722, 315, 9625, 374, 12095, 13, 785, 6722]
QWEN3_PREFILL_DEC_ID = 315


def run_qwen3_5k_golden(qwen3_dir: Path, out_dir: Path) -> Dict:
    t0 = time.time()
    print(f"[qwen3_5k] Loading real 28L Qwen3-0.6B (nvfp4_w8lmh) from {qwen3_dir}...", flush=True)
    m = g.Qwen3V3Golden(qwen3_dir, mode="nvfp4_w8lmh")
    print(f"[qwen3_5k] Loaded in {time.time() - t0:.1f}s. Running test_decode_flush (pos=5120..5128)...", flush=True)

    # --- Test 1: test_decode_flush ---
    t1 = time.time()
    m.reset_cache()
    prepop_model_kv_caches(
        m.kv_caches, m.kvh_splits, m.head_dim,
        n_pages=640, tail_tok_positions=range(5112, 5120), init_kv_len=5120,
    )
    m.pos = 5120
    dec_ckpts: Dict[str, Dict] = {}
    dump_positions = {5120, 5127, 5128}
    for step, tid in enumerate(QWEN3_DECODE_IDS):
        pos = 5120 + step
        want = pos in dump_positions
        ts = time.time()
        g_tk, _, tr = m.forward_token(tid, return_trace=want, compute_logits=want)
        kv0 = m.kv_caches[0][0]
        if want:
            ck = _format_checkpoint(
                pos, tid, kv0.kv_len, len(kv0.pages_k_emax[0]),
                tr["global_topk"], tr["ch_topk"], tr["h_fin_u32"],
            )
            dec_ckpts[str(pos)] = ck
            print(
                f"  [decode_flush] pos={pos} tok={tid} -> top1={ck['top1_id']} ({ck['top1_u32_hex']}), "
                f"kv_len={ck['kv_len_after']}, pages={ck['n_pages_after']} ({time.time()-ts:.2f}s)",
                flush=True,
            )
        else:
            print(
                f"  [decode_flush] pos={pos} tok={tid} (no logits, kv_len={kv0.kv_len}, "
                f"pages={len(kv0.pages_k_emax[0])}, {time.time()-ts:.2f}s)",
                flush=True,
            )
    t_dec = time.time() - t1

    # --- Test 2: test_prefill_5k ---
    print("[qwen3_5k] Running test_prefill_5k (prepop 638p + tail 16..21 -> seq 5110..5125 + dec 5126)...", flush=True)
    t2 = time.time()
    m.reset_cache()
    prepop_model_kv_caches(
        m.kv_caches, m.kvh_splits, m.head_dim,
        n_pages=638, tail_tok_positions=range(5104, 5110), init_kv_len=5110,
    )
    m.pos = 5110
    pf_ckpts: Dict[str, Dict] = {}
    for step, tid in enumerate(QWEN3_PREFILL_IDS):
        pos = 5110 + step
        want = (pos == 5125)
        ts = time.time()
        g_tk, _, tr = m.forward_token(tid, return_trace=want, compute_logits=want)
        kv0 = m.kv_caches[0][0]
        if want:
            ck = _format_checkpoint(
                pos, tid, kv0.kv_len, len(kv0.pages_k_emax[0]),
                tr["global_topk"], tr["ch_topk"], tr["h_fin_u32"],
            )
            pf_ckpts[str(pos)] = ck
            print(
                f"  [prefill_5k]   pos={pos} (prefill end) tok={tid} -> top1={ck['top1_id']} ({ck['top1_u32_hex']}), "
                f"kv_len={ck['kv_len_after']}, pages={ck['n_pages_after']} ({time.time()-ts:.2f}s)",
                flush=True,
            )
        elif step in (0, 1, 9):
            print(
                f"  [prefill_5k]   pos={pos} tok={tid} (kv_len={kv0.kv_len}, pages={len(kv0.pages_k_emax[0])}, "
                f"{time.time()-ts:.2f}s)",
                flush=True,
            )
    ts = time.time()
    g_tk, _, tr = m.forward_token(QWEN3_PREFILL_DEC_ID, return_trace=True, compute_logits=True)
    kv0 = m.kv_caches[0][0]
    ck5126 = _format_checkpoint(
        5126, QWEN3_PREFILL_DEC_ID, kv0.kv_len, len(kv0.pages_k_emax[0]),
        tr["global_topk"], tr["ch_topk"], tr["h_fin_u32"],
    )
    pf_ckpts["5126"] = ck5126
    print(
        f"  [prefill_5k]   pos=5126 (decode) tok={QWEN3_PREFILL_DEC_ID} -> top1={ck5126['top1_id']} "
        f"({ck5126['top1_u32_hex']}), kv_len={ck5126['kv_len_after']}, pages={ck5126['n_pages_after']} ({time.time()-ts:.2f}s)",
        flush=True,
    )
    t_pf = time.time() - t2

    result = {
        "model": "Qwen3-0.6B",
        "mode": "nvfp4_w8lmh",
        "formula_version": "mix32_v1_frozen",
        "n_layers": m.n_layers,
        "head_dim": m.head_dim,
        "kvh_splits": list(m.kvh_splits),
        "kv_base_64k_start": 0x2000,
        "kv_layer_stride_64k": 0x0080,
        "head_stride_beats": 41216,
        "mix32_sanity": build_mix32_sanity(m.head_dim),
        "test_decode_flush": {
            "init_n_pages": 640,
            "init_tail_tok_positions": list(range(5112, 5120)),
            "init_kv_len": 5120,
            "start_pos": 5120,
            "tok_ids": QWEN3_DECODE_IDS,
            "checkpoints": dec_ckpts,
            "runtime_seconds": round(t_dec, 2),
        },
        "test_prefill_5k": {
            "init_n_pages": 638,
            "init_tail_tok_positions": list(range(5104, 5110)),
            "init_kv_len": 5110,
            "prefill_start_pos": 5110,
            "prefill_tok_ids": QWEN3_PREFILL_IDS,
            "decode_pos": 5126,
            "decode_tok_id": QWEN3_PREFILL_DEC_ID,
            "checkpoints": pf_ckpts,
            "runtime_seconds": round(t_pf, 2),
        },
        "runtime_seconds": round(time.time() - t0, 2),
    }
    out_path = out_dir / "qwen3_nvfp4_5k_trace.json"
    _atomic_write_json(out_path, result)
    print(f"[qwen3_5k] SAVED {out_path} in {result['runtime_seconds']}s!", flush=True)
    del m
    gc.collect()
    return result


# ==============================================================================
# 3. Real 24L LFM2.5-8B-A1B 5K Golden Generator
# ==============================================================================

LFM25_DECODE_IDS = [124894, 9555, 437, 410, 22897, 2276, 5071, 374, 13508]
LFM25_PREFILL_IDS = [124894, 9555, 437, 410, 22897, 2276, 5071, 374, 13508, 39]
LFM25_PREFILL_DEC_ID = 124894


def run_lfm25_5k_golden(packed_dir: Path, model_dir: Path, out_dir: Path) -> Dict:
    t0 = time.time()
    print(f"[lfm25_5k] Opening real 24L LFM2.5-8B-A1B mmap from {packed_dir}...", flush=True)
    m = rl.PackedLFM25V3Golden(packed_dir, model_dir)
    assert int(m.man["kv_layer_stride_64k"]) == 0x0040, f"Expected 8K stride 0x40, got {m.man['kv_layer_stride_64k']}"

    # --- Test 1: test_decode_flush ---
    print("[lfm25_5k] Running test_decode_flush (pos=5120..5128, ShortConv states=0)...", flush=True)
    t1 = time.time()
    m.reset_state()
    prepop_model_kv_caches(
        m.kv_caches, m.kvh_splits, m.head_dim,
        n_pages=640, tail_tok_positions=range(5112, 5120), init_kv_len=5120,
    )
    m.pos = 5120
    dec_ckpts: Dict[str, Dict] = {}
    dump_positions = {5120, 5127, 5128}
    for step, tid in enumerate(LFM25_DECODE_IDS):
        pos = 5120 + step
        want = pos in dump_positions
        ts = time.time()
        g_tk, diag = m.forward_batch([tid], compute_logits=want)
        kv0 = m.kv_caches[0][0]
        if want:
            ck = _format_checkpoint(
                pos, tid, kv0.kv_len, len(kv0.pages_k_emax[0]),
                diag["global_topk"], diag["ch_topk"], diag["h_fin_last_u32"],
            )
            ck["moe_top4"] = diag["moe_top4_last"]
            dec_ckpts[str(pos)] = ck
            print(
                f"  [decode_flush] pos={pos} tok={tid} -> top1={ck['top1_id']} ({ck['top1_u32_hex']}), "
                f"kv_len={ck['kv_len_after']}, pages={ck['n_pages_after']} ({time.time()-ts:.2f}s)",
                flush=True,
            )
        else:
            print(
                f"  [decode_flush] pos={pos} tok={tid} (no logits, kv_len={kv0.kv_len}, "
                f"pages={len(kv0.pages_k_emax[0])}, {time.time()-ts:.2f}s)",
                flush=True,
            )
    t_dec = time.time() - t1

    # --- Test 2: test_prefill_5k (sequential reference + M=10 batched 0-ULP cross-check!) ---
    print("[lfm25_5k] Running test_prefill_5k (prepop 638p + tail 16..21 -> seq 5110..5119 + dec 5120)...", flush=True)
    t2 = time.time()
    m.reset_state()
    prepop_model_kv_caches(
        m.kv_caches, m.kvh_splits, m.head_dim,
        n_pages=638, tail_tok_positions=range(5104, 5110), init_kv_len=5110,
    )
    m.pos = 5110
    pf_ckpts: Dict[str, Dict] = {}
    for step, tid in enumerate(LFM25_PREFILL_IDS):
        pos = 5110 + step
        want = (pos == 5119)
        ts = time.time()
        g_tk, diag = m.forward_batch([tid], compute_logits=want)
        kv0 = m.kv_caches[0][0]
        if want:
            ck = _format_checkpoint(
                pos, tid, kv0.kv_len, len(kv0.pages_k_emax[0]),
                diag["global_topk"], diag["ch_topk"], diag["h_fin_last_u32"],
            )
            ck["moe_top4"] = diag["moe_top4_last"]
            pf_ckpts[str(pos)] = ck
            print(
                f"  [prefill_5k]   pos={pos} (prefill end) tok={tid} -> top1={ck['top1_id']} ({ck['top1_u32_hex']}), "
                f"kv_len={ck['kv_len_after']}, pages={ck['n_pages_after']} ({time.time()-ts:.2f}s)",
                flush=True,
            )
        elif step in (0, 1):
            print(
                f"  [prefill_5k]   pos={pos} tok={tid} (kv_len={kv0.kv_len}, pages={len(kv0.pages_k_emax[0])}, "
                f"{time.time()-ts:.2f}s)",
                flush=True,
            )
    ts = time.time()
    g_tk, diag5120 = m.forward_batch([LFM25_PREFILL_DEC_ID], compute_logits=True)
    kv0 = m.kv_caches[0][0]
    ck5120 = _format_checkpoint(
        5120, LFM25_PREFILL_DEC_ID, kv0.kv_len, len(kv0.pages_k_emax[0]),
        diag5120["global_topk"], diag5120["ch_topk"], diag5120["h_fin_last_u32"],
    )
    ck5120["moe_top4"] = diag5120["moe_top4_last"]
    pf_ckpts["5120"] = ck5120
    print(
        f"  [prefill_5k]   pos=5120 (decode) tok={LFM25_PREFILL_DEC_ID} -> top1={ck5120['top1_id']} "
        f"({ck5120['top1_u32_hex']}), kv_len={ck5120['kv_len_after']}, pages={ck5120['n_pages_after']} ({time.time()-ts:.2f}s)",
        flush=True,
    )

    # Cross-check M=10 batched forward_batch(LFM25_PREFILL_IDS) + decode pos=5120 == sequential 0-ULP!
    print("[lfm25_5k] Cross-checking batched M=10 Prefill + pos=5120 decode == sequential 0-ULP...", flush=True)
    tb = time.time()
    m.reset_state()
    prepop_model_kv_caches(
        m.kv_caches, m.kvh_splits, m.head_dim,
        n_pages=638, tail_tok_positions=range(5104, 5110), init_kv_len=5110,
    )
    m.pos = 5110
    _, diag_b_pf = m.forward_batch(LFM25_PREFILL_IDS, compute_logits=True)
    _, diag_b_dec = m.forward_batch([LFM25_PREFILL_DEC_ID], compute_logits=True)
    h_diff = int(np.sum(diag_b_dec["h_fin_last_u32"] != diag5120["h_fin_last_u32"]))
    tk_pf_eq = (diag_b_pf["global_topk"] == [(x[0], x[1]) for x in pf_ckpts["5119"]["global_topk"]])
    tk_dec_eq = (diag_b_dec["global_topk"] == diag5120["global_topk"])
    assert h_diff == 0 and tk_pf_eq and tk_dec_eq, (
        f"LFM2.5 5K M=10 Prefill mismatch vs seq: h_diff={h_diff}, tk_pf_eq={tk_pf_eq}, tk_dec_eq={tk_dec_eq}"
    )
    print(f"  [PASS 0-ULP] Batched M=10 Prefill + pos=5120 == sequential decode (0/2048 h_fin diffs, {time.time()-tb:.2f}s)!", flush=True)
    t_pf = time.time() - t2

    result = {
        "model": "LFM2.5-8B-A1B",
        "mode": "real_24l_nvfp4_w8lmh",
        "formula_version": "mix32_v1_frozen",
        "n_layers": m.n_layers,
        "attn_layers": [2, 6, 10, 14, 18, 21],
        "head_dim": m.head_dim,
        "kvh_splits": list(m.kvh_splits),
        "moe_splits": list(m.moe_splits),
        "kv_base_64k_start": 0x8000,
        "kv_layer_stride_64k": 0x0040,
        "head_stride_beats": 20736,
        "shortconv_init_zero": True,
        "mix32_sanity": build_mix32_sanity(m.head_dim),
        "test_decode_flush": {
            "init_n_pages": 640,
            "init_tail_tok_positions": list(range(5112, 5120)),
            "init_kv_len": 5120,
            "start_pos": 5120,
            "tok_ids": LFM25_DECODE_IDS,
            "checkpoints": dec_ckpts,
            "runtime_seconds": round(t_dec, 2),
        },
        "test_prefill_5k": {
            "init_n_pages": 638,
            "init_tail_tok_positions": list(range(5104, 5110)),
            "init_kv_len": 5110,
            "prefill_start_pos": 5110,
            "prefill_tok_ids": LFM25_PREFILL_IDS,
            "decode_pos": 5120,
            "decode_tok_id": LFM25_PREFILL_DEC_ID,
            "batch_m10_0ulp_eq_seq": True,
            "checkpoints": pf_ckpts,
            "runtime_seconds": round(t_pf, 2),
        },
        "runtime_seconds": round(time.time() - t0, 2),
    }
    out_path = out_dir / "lfm25_24l_5k_trace.json"
    _atomic_write_json(out_path, result)
    print(f"[lfm25_5k] SAVED {out_path} in {result['runtime_seconds']}s!", flush=True)
    m.close()
    del m
    gc.collect()
    return result


def main() -> None:
    ap = argparse.ArgumentParser(description="airtllm_v3 5K-Context 0-ULP Golden Trace Generator")
    ap.add_argument("--qwen3-dir", type=str, default=None, help="HF Qwen3-0.6B model directory")
    ap.add_argument("--lfm25-packed", type=str, default=None, help="airtllm_v3 packed_lfm25_24l_real directory")
    ap.add_argument("--lfm25-model", type=str, default=None, help="HF LFM2.5-8B-A1B model directory")
    ap.add_argument("--out-dir", type=str, default=None, help="Output directory for 5K trace JSONs")
    ap.add_argument("--qwen3-only", action="store_true")
    ap.add_argument("--lfm25-only", action="store_true")
    ap.add_argument("--self-verify-only", action="store_true")
    args = ap.parse_args()

    self_verify_primitives()
    if args.self_verify_only:
        return

    assert args.out_dir, "--out-dir is required"
    out_dir = Path(args.out_dir)
    out_dir.mkdir(parents=True, exist_ok=True)
    if not args.lfm25_only:
        assert args.qwen3_dir, "--qwen3-dir is required unless --lfm25-only"
        run_qwen3_5k_golden(Path(args.qwen3_dir), out_dir)
    if not args.qwen3_only:
        assert args.lfm25_packed and args.lfm25_model, "--lfm25-packed and --lfm25-model are required unless --qwen3-only"
        run_lfm25_5k_golden(Path(args.lfm25_packed), Path(args.lfm25_model), out_dir)


if __name__ == "__main__":
    main()
