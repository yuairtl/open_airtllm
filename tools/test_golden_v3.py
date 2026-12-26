#!/usr/bin/env python3
"""
test_golden_v3.py — Comprehensive Self-Verification Suite for airtllm_v3 Golden Model & Packer

Runs locally or on a dedicated simulation host (with `--skip-models` when HF weights
are not local). Validates:
  1. 100% bit-exact agreement with rtl/pkg/airtllm_pkg.sv (576 LUTs, 34 CSRs, 32 enums, 7 DP params)
  2. Scalar vs Vectorized IEEE-754 FP32 FTZ/DAZ+RNE 0-ULP equivalence + exp2/rsqrt/rcp ULP accuracy
  3. All 6 Frozen Golden Rules (NormQuant 8-way SoS, TopK-16 OOB/tie-break, Page-8 BFP9 SoA 1+4,
     Mode A 16 KiB + Scheme A boot round-trip, 200K 4xFA-2 DSP48E2 D+A corner tests, DirectPack 0-ULP)
  4. LFM2.5-8B-A1B MoE 32-expert top-4 (M=64, TileMaxRows=42, empty-expert skip, 5:5:4 split)
     + ShortConv k=3 + 24L descriptor compiler + real embed_tokens_bf16.bin sanity
  5. Full 28-Layer Qwen3-0.6B INT8, NVFP4 (W_INT8 LMH main signoff), and NVFP4 (NVFP4 LMH optional)
     compared token-for-token & cosine-similarity against HF FP32 reference
  6. Unit-level & chip-level Verilator test vector generation + manifest verification
"""

from __future__ import annotations

import argparse
import gc
import json
import math
import os
import sys
import time
from pathlib import Path
from typing import Dict, List, Optional

import numpy as np

TOOLS_DIR = Path(__file__).resolve().parent
sys.path.insert(0, str(TOOLS_DIR))

import airtllm_v3_golden as g
import pack_airtllm_v3 as pk


def cosine_sim(a: np.ndarray, b: np.ndarray) -> float:
    af = np.asarray(a, dtype=np.float64).ravel()
    bf = np.asarray(b, dtype=np.float64).ravel()
    denom = np.linalg.norm(af) * np.linalg.norm(bf)
    return float(np.dot(af, bf) / denom) if denom > 0 else 1.0


def test_fp32_and_transcendentals() -> Dict:
    rng = np.random.default_rng(101)
    corners = np.array([
        0x00000000, 0x80000000, 0x00000001, 0x80000001, 0x007FFFFF, 0x00800000,
        0x80800000, 0x3F800000, 0xBF800000, 0x7F7FFFFF, 0xFF7FFFFF, 0x7F800000,
        0xFF800000, 0x7FC00000, 0x7FA00001, 0x3F000000, 0x20000000, 0x1F800000,
    ], dtype=np.uint32)
    a_all = np.concatenate([
        np.repeat(corners, len(corners)),
        rng.integers(0, 0x1_0000_0000, size=10000, dtype=np.uint64).astype(np.uint32),
    ])
    b_all = np.concatenate([
        np.tile(corners, len(corners)),
        rng.integers(0, 0x1_0000_0000, size=10000, dtype=np.uint64).astype(np.uint32),
    ])
    add_v = g.fp32_add_u32(a_all, b_all)
    mul_v = g.fp32_mul_u32(a_all, b_all)
    for i in range(len(a_all)):
        sa = g.fp32_add_scalar_ref(int(a_all[i]), int(b_all[i]))
        sm = g.fp32_mul_scalar_ref(int(a_all[i]), int(b_all[i]))
        assert sa == int(add_v[i]), f"fp32_add mismatch at {i}: {sa:08x} vs {add_v[i]:08x}"
        assert sm == int(mul_v[i]), f"fp32_mul mismatch at {i}: {sm:08x} vs {mul_v[i]:08x}"

    # BF16 mul 1-DSP equivalence
    bf_b = g.fp32_to_bf16_u16(b_all)
    bf_m = g.fp32_bf16_mul_u32(a_all, bf_b)
    bf_ref = g.fp32_mul_u32(a_all, g.bf16_to_fp32_u32(bf_b))
    assert np.array_equal(bf_m, bf_ref), "bf16_mul_1dsp mismatch!"

    # exp2 Taylor-128 accuracy & range clamps (w1a_fp32.md §3.2.1)
    assert g.fp32_exp2_u32(g.f32_to_u32(-126.0)) == int(g.FP32_POS_ZERO)
    assert g.fp32_exp2_u32(g.f32_to_u32(-200.0)) == int(g.FP32_POS_ZERO)
    assert g.fp32_exp2_u32(int(g.FP32_NEG_INF)) == int(g.FP32_POS_ZERO)
    assert g.fp32_exp2_u32(g.f32_to_u32(127.0)) == int(g.FP32_POS_INF)
    assert g.fp32_exp2_u32(g.f32_to_u32(0.0)) == int(g.FP32_ONE)

    x_exp = rng.uniform(-120.0, 120.0, 100000).astype(np.float32)
    y_exp_hw = g.fp32_exp2_u32(g.f32_to_u32(x_exp))
    y_exp_ref = g.f32_to_u32(np.exp2(x_exp.astype(np.float64)).astype(np.float32))
    exp2_max_ulp = int(np.max(np.abs(y_exp_hw.astype(np.int64) - y_exp_ref.astype(np.int64))))
    assert exp2_max_ulp <= 2, f"exp2 max ULP too high: {exp2_max_ulp}"

    # rsqrt 2-step NR & rcp = rsqrt^2 accuracy
    x_pos = np.exp(rng.uniform(-40.0, 40.0, 100000)).astype(np.float32)
    y_rsq_hw = g.fp32_rsqrt_u32(g.f32_to_u32(x_pos))
    y_rsq_ref = g.f32_to_u32((1.0 / np.sqrt(x_pos.astype(np.float64))).astype(np.float32))
    rsq_max_ulp = int(np.max(np.abs(y_rsq_hw.astype(np.int64) - y_rsq_ref.astype(np.int64))))
    assert rsq_max_ulp <= 2, f"rsqrt max ULP too high: {rsq_max_ulp}"

    y_rcp_hw = g.fp32_rcp_u32(g.f32_to_u32(x_pos))
    y_rcp_ref = g.f32_to_u32((1.0 / x_pos.astype(np.float64)).astype(np.float32))
    rcp_max_ulp = int(np.max(np.abs(y_rcp_hw.astype(np.int64) - y_rcp_ref.astype(np.int64))))
    assert rcp_max_ulp <= 4, f"rcp=rsqrt^2 max ULP too high: {rcp_max_ulp}"

    return {
        "fp32_scalar_eq_vec_cases": int(len(a_all)),
        "exp2_max_ulp_100k": exp2_max_ulp,
        "rsqrt_max_ulp_100k": rsq_max_ulp,
        "rcp_max_ulp_100k": rcp_max_ulp,
    }


def test_frozen_rules_kernels() -> Dict:
    rng = np.random.default_rng(202)

    # Rule 1: 8-way interleaved SoS + 3-stage binary tree bit-exact scalar match
    for dim_k in (64, 128, 1024, 2048, 3072, 4096):
        h_u = g.f32_to_u32(rng.standard_normal(dim_k).astype(np.float32))
        acc = [0] * 8
        for k in range(dim_k):
            acc[k & 7] = g.fp32_add_scalar_ref(acc[k & 7], g.fp32_mul_scalar_ref(int(h_u[k]), int(h_u[k])))
        s01 = g.fp32_add_scalar_ref(acc[0], acc[1])
        s23 = g.fp32_add_scalar_ref(acc[2], acc[3])
        s45 = g.fp32_add_scalar_ref(acc[4], acc[5])
        s67 = g.fp32_add_scalar_ref(acc[6], acc[7])
        sos_ref = g.fp32_add_scalar_ref(g.fp32_add_scalar_ref(s01, s23), g.fp32_add_scalar_ref(s45, s67))
        assert int(g.norm_quant_sos_8way(h_u)) == sos_ref, f"8-way SoS mismatch for K={dim_k}"

    # Rule 2: TopK-16 OOB=-inf, smaller-ID tie-break, -0.0 == +0.0, LMH splits
    logits = g.f32_to_u32(rng.standard_normal(96).astype(np.float32) * 3.0)
    tie_v = g.f32_to_u32(9.5)
    logits[4] = tie_v
    logits[27] = tie_v
    logits[40] = tie_v
    logits[72] = tie_v
    logits[91] = g.f32_to_u32(1e6)  # OOB (>= 90), MUST be forced to -inf!
    ch_tk = [
        g.local_topk16(logits[0:32], 0, 90),
        g.local_topk16(logits[32:64], 32, 90),
        g.local_topk16(logits[64:96], 64, 90),
    ]
    g_tk = g.global_topk16_merge(ch_tk)
    assert [x[0] for x in g_tk[:4]] == [4, 27, 40, 72], f"Tie-break order wrong: {g_tk[:4]}"
    assert all(x[0] < 90 for x in g_tk), f"OOB ID leaked into TopK: {g_tk}"
    # -0.0 vs +0.0 tie-break: smaller ID (0) must beat larger ID (1)
    z_logits = np.array([g.FP32_NEG_ZERO, g.FP32_POS_ZERO, g.f32_to_u32(-1.0)], dtype=np.uint32)
    z_tk = g.local_topk16(z_logits, 0, 3, k=3)
    assert z_tk[0][0] == 0 and z_tk[1][0] == 1, f"-0/+0 tie break mismatch: {z_tk}"
    assert g.lm_head_channel_split(151936, 12.0 / 18.0) == (56960, 56960, 38016)
    assert g.lm_head_channel_split(151936, 14.3 / 18.0) == (54400, 54400, 43136)

    # Rule 3: Page-8 BFP9 SoA 1+4 pack/unpack round-trip + VT_page8 full-8-token emax
    for d in (64, 128):
        kv_k = g.fp32_to_bf16_u16(g.f32_to_u32(rng.standard_normal((8, d)).astype(np.float32)))
        kv_v = g.fp32_to_bf16_u16(g.f32_to_u32(rng.standard_normal((8, d)).astype(np.float32)))
        # Plant large outlier at token 7 so emax[d] MUST reflect full 8-token page
        kv_v[7, 0] = g.fp32_to_bf16_u16(g.f32_to_u32(64.0))
        k_raw, ke, km = g.pack_k_page8_soa14(kv_k)
        v_raw, ve, vm = g.pack_vt_page8_soa14(kv_v)
        exp_bytes = (20 if d == 128 else 10) * 64
        assert len(k_raw) == exp_bytes and len(v_raw) == exp_bytes
        assert int(ve[0]) == 133, f"VT_page8 emax[0] should be exp(64.0)=133, got {ve[0]}"
        uke, ukm = g.unpack_bfp9_soa14(k_raw, d)
        uve, uvm = g.unpack_bfp9_soa14(v_raw, d)
        assert np.array_equal(ke.ravel(), uke) and np.array_equal(km.reshape(-1, 8), ukm)
        assert np.array_equal(ve.ravel(), uve) and np.array_equal(vm, uvm)

    # Rule 4: Mode A 16 KiB superblock + Scheme A dual-channel boot + PL MIG bank swap
    ch0_b = rng.integers(0, 256, size=301 * 64, dtype=np.uint8).tobytes()
    ch1_b = rng.integers(0, 256, size=295 * 64, dtype=np.uint8).tobytes()
    boot_ma, n_lin = pk.build_scheme_a_boot_ch01(ch0_b, ch1_b)
    r_ch0, r_ch1 = pk.unpack_scheme_a_boot_ch01(boot_ma, n_lin)
    assert r_ch0[:len(ch0_b)] == ch0_b and r_ch1[:len(ch1_b)] == ch1_b
    for beat in (0, 63, 255, 256, 511, 1024):
        blen = g.mode_a_burst_len(100, beat)
        assert 1 <= blen <= 64 and ((beat & 0xFF) + blen) <= 256
        for k in range(4):
            addr = g.mode_a_hp_addr(0x4000_0000, beat, k)
            assert ((addr >> 12) & 3) == k
            assert g.pl_mig_bank_interleave_addr(g.pl_mig_bank_interleave_addr(addr)) == addr

    # Rule 5: 200,000 DSP48E2 D+A dual-head packing tests + multi-tile causal FA-2 accuracy
    a0 = rng.integers(0, 256, size=(200000, 8), dtype=np.int32)
    a1 = rng.integers(0, 256, size=(200000, 8), dtype=np.int32)
    b = rng.integers(-255, 256, size=(200000, 8), dtype=np.int32)
    a0[0] = 255; a1[0] = 255; b[0] = -255
    a0[1] = 255; a1[1] = 255; b[1] = 255
    a0[2] = -127; a1[2] = -127; b[2] = -255
    s0, s1 = g.dsp48e2_da_dual_head_dot8(a0, a1, b)
    assert np.array_equal(s0, np.sum(a0 * b, axis=-1))
    assert np.array_equal(s1, np.sum(a1 * b, axis=-1))

    # Multi-tile causal FA-2 (pos=0..35 -> 4 full Page-8 + 4 tail tokens) vs FP32 reference
    d_fa = 128
    kv_hw = g.LayerKVCache(1, d_fa)
    ks_ref, vs_ref = [], []
    fa_cos_list = []
    for pos in range(36):
        q0_f = rng.standard_normal(d_fa).astype(np.float32)
        q1_f = rng.standard_normal(d_fa).astype(np.float32)
        k_f = rng.standard_normal(d_fa).astype(np.float32)
        v_f = rng.standard_normal(d_fa).astype(np.float32)
        q0_b = g.fp32_to_bf16_u16(g.f32_to_u32(q0_f))
        q1_b = g.fp32_to_bf16_u16(g.f32_to_u32(q1_f))
        k_b = g.fp32_to_bf16_u16(g.f32_to_u32(k_f))
        v_b = g.fp32_to_bf16_u16(g.f32_to_u32(v_f))
        kv_hw.append_token(k_b[None, :], v_b[None, :])
        ks_ref.append(g.u32_to_f32(g.bf16_to_fp32_u32(k_b)))
        vs_ref.append(g.u32_to_f32(g.bf16_to_fp32_u32(v_b)))
        if pos in (0, 6, 7, 8, 15, 35):
            o0_u, o1_u = g.fa2_dual_head_u32(q0_b, q1_b, kv_hw, 0, pos)
            k_mat = np.stack(ks_ref)
            v_mat = np.stack(vs_ref)
            for q_b, o_u in ((q0_b, o0_u), (q1_b, o1_u)):
                qf = g.u32_to_f32(g.bf16_to_fp32_u32(q_b))
                sc = (k_mat @ qf) / math.sqrt(d_fa)
                sc -= np.max(sc)
                p = np.exp(sc)
                p /= np.sum(p)
                o_ref = p @ v_mat
                fa_cos_list.append(cosine_sim(g.u32_to_f32(o_u), o_ref))
    min_fa_cos = min(fa_cos_list)
    assert min_fa_cos > 0.999, f"FA-2 Page-8 cosine too low: {min_fa_cos}"

    # DirectPack NVFP4 & W_INT8 round-trip + GEMM scalar-exact check
    a_u = g.f32_to_u32(rng.standard_normal((4, 256)).astype(np.float32))
    aq, asc = g.quant_pure_a8_group16(a_u)
    w4_f = rng.standard_normal((32, 256)).astype(np.float32) * 0.1
    w4_nib, w4_sc, w4_ts = g.quantize_weight_nvfp4(w4_f)
    dp4 = g.directpack_nvfp4_nblk(w4_nib, w4_sc)
    u4_n, u4_s = g.directunpack_nvfp4_nblk(dp4, 256)
    assert np.array_equal(w4_nib, u4_n) and np.array_equal(w4_sc, u4_s)
    y4_fast = g.gemm_nvfp4_u32(aq, asc, w4_nib, w4_sc, w4_ts)
    y4_m1 = g.gemm_nvfp4_u32(aq[1], asc[1], w4_nib, w4_sc, w4_ts)
    assert np.array_equal(y4_fast[1], y4_m1), "NVFP4 GEMM M=1 != M=4 row 1!"
    # Scalar 0-ULP reference check on (m=1, n=7) for R06-A BFP41
    def _bfp41_scalar_dot(dots, a_sc_row, e_w_row, m_w_row):
        m_acc, e_acc, vld = 0, 0, False
        for grp in range(len(dots)):
            d = int(dots[grp])
            u16 = int(a_sc_row[grp])
            a_sgn, e_a, m_a = (u16 >> 15) & 1, (u16 >> 7) & 0xFF, 128 | (u16 & 0x7F)
            e_w, m_w = int(e_w_row[grp]), int(m_w_row[grp])
            if d == 0 or e_a == 0 or e_w == 0:
                continue
            p28 = (-d if a_sgn else d) * (m_a * m_w)
            e_sum = e_a + e_w
            if -4096 <= p28 <= 4095:
                p_al, e_term = p28 << 20, e_sum - 20
            elif -1048576 <= p28 <= 1048575:
                p_al, e_term = p28 << 12, e_sum - 12
            else:
                p_al, e_term = p28 << 4, e_sum - 4
            if not vld:
                m_acc, e_acc, vld = p_al, e_term, True
            else:
                diff = e_term - e_acc
                if diff > 0:
                    m_acc = p_al + (0 if diff >= 32 else (m_acc >> diff))
                    e_acc = e_term
                else:
                    sh = -diff
                    m_acc = m_acc + (0 if sh >= 32 else (p_al >> sh))
        if (not vld) or (m_acc == 0):
            return 0
        sgn = 1 if m_acc < 0 else 0
        mag = -m_acc if sgn else m_acc
        msb = mag.bit_length() - 1
        exp = e_acc + msb - 137
        if msb <= 23:
            mant = mag << (23 - msb)
        else:
            rsh = msb - 23
            mant = mag >> rsh
            gb = (mag >> (rsh - 1)) & 1
            rs = 1 if (mag & ((1 << (rsh - 1)) - 1)) != 0 else 0
            if gb and (rs or (mant & 1)):
                mant += 1
                if mant == (1 << 24):
                    mant >>= 1
                    exp += 1
        if exp <= 0:
            return sgn << 31
        if exp >= 255:
            return (sgn << 31) | 0x7F800000
        return (sgn << 31) | (exp << 23) | (mant & 0x7FFFFF)

    d4_list, ew4_list, mw4_list = [], [], []
    for grp in range(16):
        d4_list.append(sum(int(aq[1, grp * 16 + i]) * int(g.NVFP4_E2M1_2X[w4_nib[7, grp * 16 + i]]) for i in range(16)))
        wu = int(g.FP8_E4M3FN_TO_FP32_U32[w4_sc[7, grp]])
        ew4_list.append((wu >> 23) & 0xFF)
        mw4_list.append(8 | ((wu >> 20) & 7))
    acc_ref = _bfp41_scalar_dot(d4_list, asc[1], ew4_list, mw4_list)
    y4_scalar = g.fp32_mul_scalar_ref(acc_ref, int(w4_ts))
    assert int(y4_fast[1, 7]) == y4_scalar, f"NVFP4 GEMM fast!=scalar: {y4_fast[1,7]:08x} vs {y4_scalar:08x}"

    w8_f = rng.standard_normal((16, 256)).astype(np.float32) * 0.1
    w8_i8, w8_sc = g.quantize_weight_int8(w8_f)
    dp8 = g.directpack_wint8_nblk(w8_i8, w8_sc)
    u8_i, u8_s = g.directunpack_wint8_nblk(dp8, 256)
    assert np.array_equal(w8_i8, u8_i) and np.array_equal(w8_sc, u8_s)
    y8_fast = g.gemm_wint8_u32(aq, asc, w8_i8, w8_sc)
    y8_m1 = g.gemm_wint8_u32(aq[2], asc[2], w8_i8, w8_sc)
    assert np.array_equal(y8_fast[2], y8_m1), "W_INT8 GEMM M=1 != M=4 row 2!"
    d8_list = [sum(int(aq[2, grp * 16 + i]) * int(w8_i8[5, grp * 16 + i]) for i in range(16)) for grp in range(16)]
    acc8_ref = _bfp41_scalar_dot(d8_list, asc[2], [130] * 16, [1] * 16)
    y8_scalar = g.fp32_mul_scalar_ref(acc8_ref, int(w8_sc[5]))
    assert int(y8_fast[2, 5]) == y8_scalar, f"W_INT8 GEMM fast!=scalar: {y8_fast[2,5]:08x} vs {y8_scalar:08x}"

    # Shared NVFP4 tscale (#136 Item #6): joint vs slice-by-slice quantization must be 100% bit-exact!
    wa = rng.standard_normal((32, 256)).astype(np.float32) * 0.2
    wb = rng.standard_normal((64, 256)).astype(np.float32) * 0.4
    ts_shared = int(g.compute_nvfp4_tscale_u32(wa, wb, bf16_tscale=True))
    assert (ts_shared & 0xFFFF) == 0, "BF16 shared tscale must have low 16b == 0"
    jn, js, jts = g.quantize_weight_nvfp4(np.vstack([wa, wb]), fixed_tscale_u32=ts_shared)
    an, as_, ats = g.quantize_weight_nvfp4(wa, fixed_tscale_u32=ts_shared)
    bn, bs_, bts = g.quantize_weight_nvfp4(wb, fixed_tscale_u32=ts_shared)
    assert int(jts) == ts_shared and int(ats) == ts_shared and int(bts) == ts_shared
    assert np.array_equal(jn[:32], an) and np.array_equal(jn[32:], bn)
    assert np.array_equal(js[:32], as_) and np.array_equal(js[32:], bs_)

    # QKN-gamma NeoX pairing layout check (matching airtllm_fp32_fast_stage.sv)
    g_seq = np.arange(128, dtype=np.uint16)
    g_neox = np.frombuffer(pk.pack_qkn_gamma_neox(g_seq), dtype="<u2")
    assert all(int(g_neox[2 * d]) == d and int(g_neox[2 * d + 1]) == d + 64 for d in range(64))

    # RoPE Q0.28 hardware Taylor check: pos=0 exact 1.0/0.0, pos=17 max err < 5e-6
    c0, s0 = g.rope_cos_sin_u32(0, 128, 1_000_000.0)
    assert np.all(c0 == g.FP32_ONE) and np.all(s0 == g.FP32_POS_ZERO)
    c17, s17 = g.rope_cos_sin_u32(17, 128, 1_000_000.0)
    ang17 = 17.0 / (1_000_000.0 ** (2.0 * np.arange(64) / 128.0))
    assert float(np.max(np.abs(g.u32_to_f32(c17) - np.cos(ang17)))) < 5e-6
    assert float(np.max(np.abs(g.u32_to_f32(s17) - np.sin(ang17)))) < 5e-6

    return {
        "sos_8way_dims_checked": 6,
        "topk16_tie_and_oob": "PASS",
        "page8_bfp9_soa14_d64_d128": "PASS",
        "modea_and_schemea_roundtrip": "PASS",
        "dsp48e2_da_dual_head_200k": "PASS",
        "fa2_page8_min_cosine_pos0_35": round(min_fa_cos, 6),
        "directpack_nvfp4_wint8_0ulp": "PASS",
        "shared_tscale_neox_rope_hw": "PASS",
    }


def test_lfm25_moe_and_shortconv(lfm25_dir: Optional[Path]) -> Dict:
    """Validate LFM2.5-8B-A1B ShortConv k=3, MoE 32-expert top-4 (M=64, 5:5:4 split,
    TileMaxRows=42 chunking, empty-expert skip), and 24-layer descriptor compilation.
    """
    rng = np.random.default_rng(303)
    res_info: Dict = {}

    # 1. Descriptor plan compilation against real config.json if available
    if lfm25_dir is not None and (lfm25_dir / "config.json").exists():
        descs, meta = pk.compile_lfm25_descriptor_plan(lfm25_dir / "config.json")
        for d in descs:
            assert pk.Desc256.unpack_bytes(d.pack_bytes()) == d
        assert meta["moe_splits"] == [640, 640, 512]
        assert meta["n_conv_layers"] == 18 and meta["n_attn_layers"] == 6 and meta["n_moe_layers"] == 22
        res_info["lfm25_24l_desc_plan"] = meta
        emb_p = lfm25_dir / "embed_tokens_bf16.bin"
        if emb_p.exists():
            # Read first token embedding (2048 BF16 = 4096 bytes) as real input seed
            with open(emb_p, "rb") as f:
                raw_e = f.read(2048 * 2)
            emb0_u32 = g.bf16_to_fp32_u32(np.frombuffer(raw_e, dtype="<u2"))
            res_info["embed_tokens_bf16_norm"] = round(float(np.linalg.norm(g.u32_to_f32(emb0_u32))), 4)

    # 2. ShortConv k=3 multi-step golden vs FP32 reference (H=256 representative slice, BF16-rounded conv_w per #110)
    h_sc = 256
    conv_w_u = g.bf16_to_fp32_u32(g.fp32_to_bf16_u16(g.f32_to_u32(rng.standard_normal((h_sc, 3)).astype(np.float32) * 0.3)))
    conv_w_f = g.u32_to_f32(conv_w_u)
    st_hw = np.zeros((h_sc, 2), dtype=np.uint32)
    st_ref = np.zeros((h_sc, 2), dtype=np.float32)
    sc_cos = []
    for _ in range(8):
        bf = rng.standard_normal(h_sc).astype(np.float32)
        cf = rng.standard_normal(h_sc).astype(np.float32)
        xf = rng.standard_normal(h_sc).astype(np.float32)
        y_hw, st_hw, _, _ = g.shortconv_k3_step_u32(g.f32_to_u32(bf), g.f32_to_u32(cf), g.f32_to_u32(xf), conv_w_u, st_hw)
        bx_r = bf * xf
        y_ref = cf * (st_ref[:, 0] * conv_w_f[:, 0] + st_ref[:, 1] * conv_w_f[:, 1] + bx_r * conv_w_f[:, 2])
        st_ref = np.stack([st_ref[:, 1], bx_r], axis=-1)
        sc_cos.append(cosine_sim(g.u32_to_f32(y_hw), y_ref))
    assert min(sc_cos) > 0.999999, f"ShortConv cosine mismatch: {min(sc_cos)}"
    res_info["shortconv_k3_8step_min_cosine"] = round(min(sc_cos), 8)

    # 3. MoE 32-expert top-4 + 5:5:4 asymmetric split (scaled 640:640:512 -> 160:160:128 for fast M=64 test)
    #    Explicitly tests: (a) M=64 batch random gather, (b) bucket > TileMaxRows=42 chunking,
    #    (c) empty-expert 1-cyc skip, (d) tie-break favors smaller expert ID!
    h_m = 256
    f_splits = (160, 160, 128)  # exact 5:5:4 ratio!
    m_batch = 64
    res_in = g.f32_to_u32(rng.standard_normal((m_batch, h_m)).astype(np.float32) * 0.5)
    # Bias router so experts 0..4 get >42 tokens (forcing TileMaxRows=42 slicing) and experts 24..31 are empty!
    r_w_f = rng.standard_normal((32, h_m)).astype(np.float32) * 0.05
    e_bias_f = np.zeros(32, dtype=np.float32)
    e_bias_f[:5] = 4.0
    e_bias_f[24:] = -10.0

    # Exact tie test on moe_router_top4_u32
    tie_l = g.f32_to_u32(np.zeros(32, dtype=np.float32))
    tie_l[2] = g.f32_to_u32(2.0); tie_l[9] = g.f32_to_u32(2.0)
    tie_l[15] = g.f32_to_u32(2.0); tie_l[20] = g.f32_to_u32(2.0); tie_l[29] = g.f32_to_u32(2.0)
    tid, _ = g.moe_router_top4_u32(tie_l)
    assert list(tid) == [2, 9, 15, 20], f"MoE top-4 tie-break failed: {tid}"

    # Build 32 synthetic NVFP4 experts with exact 5:5:4 split
    experts = []
    for _ in range(32):
        g_ch, u_ch, d_ch = [], [], []
        for fc in f_splits:
            g_ch.append(g.quantize_weight_nvfp4(rng.standard_normal((fc, h_m)).astype(np.float32) * 0.05))
            u_ch.append(g.quantize_weight_nvfp4(rng.standard_normal((fc, h_m)).astype(np.float32) * 0.05))
            d_ch.append(g.quantize_weight_nvfp4(rng.standard_normal((h_m, fc)).astype(np.float32) * 0.05))
        experts.append({"g_ch": g_ch, "u_ch": u_ch, "d_ch": d_ch})

    sc_splits = (96, 96, 64)  # 3:3:2 of 256
    layer_w = {
        "op_norm": g.fp32_to_bf16_u16(g.f32_to_u32(np.ones(h_m, dtype=np.float32))),
        "ffn_norm": g.fp32_to_bf16_u16(g.f32_to_u32(np.ones(h_m, dtype=np.float32))),
        "sc_splits": sc_splits,
        "in_proj_ch": [g.quantize_weight_nvfp4(rng.standard_normal((3 * hc, h_m)).astype(np.float32) * 0.05) for hc in sc_splits],
        "out_proj_ch": [g.quantize_weight_nvfp4(rng.standard_normal((h_m, hc)).astype(np.float32) * 0.05) for hc in sc_splits],
        "conv_w": conv_w_u,
        "router_w": g.quantize_weight_int8(r_w_f),
        "expert_bias_u32": g.f32_to_u32(e_bias_f),
        "experts": experts,
    }
    out_u32, new_st, diag = g.lfm25_hybrid_layer_step_u32(
        res_in, layer_type="conv", is_moe=True, weights=layer_w, pos=0, use_nvfp4=True
    )
    assert out_u32.shape == (m_batch, h_m)
    assert not np.any(np.isnan(g.u32_to_f32(out_u32)))
    assert diag["empty_experts_skipped"] >= 8, f"Expected >=8 empty experts skipped, got {diag['empty_experts_skipped']}"
    # Check at least one expert had > 42 tokens (verifying TileMaxRows=42 slicing exercised!)
    counts = np.bincount(diag["top4_ids"].ravel(), minlength=32)
    assert int(np.max(counts)) > g.TILE_MAX_ROWS, f"Expected bucket > 42 to test slicing, max={np.max(counts)}"
    res_info["moe_m64_max_bucket"] = int(np.max(counts))
    res_info["moe_empty_experts_skipped"] = int(diag["empty_experts_skipped"])
    res_info["moe_554_ratio_verified"] = g.moe_channel_split_554(1792) == (640, 640, 512)
    res_info["moe_top4_tie_break"] = "PASS"
    return res_info


def test_qwen3_28l_models(qwen3_dir: Path, n_gen: int = 16, trace_out_dir: Optional[Path] = None) -> Dict:
    """Validate full 28-layer Qwen3-0.6B INT8, NVFP4 (W_INT8 LMH main signoff),
    and NVFP4 (NVFP4 LMH optional) against HF FP32 reference.
    """
    from tokenizers import Tokenizer
    tok = Tokenizer.from_file(str(qwen3_dir / "tokenizer.json"))
    prompt = "The capital of France is"
    prompt_ids = tok.encode(prompt).ids

    t0 = time.time()
    hf = g.Qwen3HFReference(qwen3_dir)
    t_hf_load = time.time() - t0

    t1 = time.time()
    hf_logits_seq = []
    for tid in prompt_ids:
        lg = hf.forward_token(tid)
    hf_gen = []
    cur = int(np.argmax(lg))
    hf_logits_seq.append(lg.copy())
    hf_gen.append(cur)
    for _ in range(n_gen - 1):
        lg = hf.forward_token(cur)
        hf_logits_seq.append(lg.copy())
        cur = int(np.argmax(lg))
        hf_gen.append(cur)
    t_hf_run = time.time() - t1
    del hf
    gc.collect()

    results: Dict = {
        "prompt": prompt,
        "prompt_ids": prompt_ids,
        "hf_fp32_ids": hf_gen,
        "hf_fp32_text": tok.decode(hf_gen),
        "hf_load_s": round(t_hf_load, 2),
        "hf_run_s": round(t_hf_run, 2),
        "modes": {},
    }
    print(f"[HF FP32] load={t_hf_load:.2f}s run={t_hf_run:.2f}s text={tok.decode(hf_gen)!r}", flush=True)

    for mode in ("int8", "nvfp4_w8lmh", "nvfp4_nvfp4lmh"):
        t2 = time.time()
        m = g.Qwen3V3Golden(qwen3_dir, mode=mode)
        t_load = time.time() - t2

        # 1. Free-running greedy generation (n_gen tokens); dump pos=0 & final prompt traces for nvfp4_w8lmh & int8!
        t3 = time.time()
        trace_pos0 = None
        trace_tok0 = None
        want_trace = (trace_out_dir is not None) and (mode in ("nvfp4_w8lmh", "int8"))
        for idx, tid in enumerate(prompt_ids):
            is_first_p = (idx == 0)
            is_last_p = (idx == len(prompt_ids) - 1)
            need_tr = want_trace and (is_first_p or is_last_p)
            tk, lg_u, tr = m.forward_token(
                tid,
                return_trace=need_tr,
                compute_logits=(is_last_p or (want_trace and is_first_p)),
            )
            if tr is not None:
                if is_first_p:
                    trace_pos0 = tr
                if is_last_p:
                    trace_tok0 = tr
        free_ids = [tk[0][0]]
        first_cos = cosine_sim(g.u32_to_f32(lg_u), hf_logits_seq[0])
        free_cos = [first_cos]
        nxt = tk[0][0]
        for step in range(n_gen - 1):
            tk, lg_u, _ = m.forward_token(nxt)
            if nxt == hf_gen[step]:
                free_cos.append(cosine_sim(g.u32_to_f32(lg_u), hf_logits_seq[step + 1]))
            nxt = tk[0][0]
            free_ids.append(nxt)
        t_free = time.time() - t3

        free_exact = sum(1 for a, b in zip(free_ids, hf_gen) if a == b)
        # 2. Teacher-forced next-token accuracy along HF FP32 trajectory
        if free_exact == n_gen:
            tf_hits = n_gen
            tf_top5_hits = n_gen
            cos_list = free_cos
        else:
            m.reset_cache()
            for idx, tid in enumerate(prompt_ids):
                tk, lg_u, _ = m.forward_token(tid, compute_logits=(idx == len(prompt_ids) - 1))
            tf_hits = 1 if tk[0][0] == hf_gen[0] else 0
            tf_top5_hits = 1 if hf_gen[0] in [x[0] for x in tk[:5]] else 0
            cos_list = [cosine_sim(g.u32_to_f32(lg_u), hf_logits_seq[0])]
            for step in range(n_gen - 1):
                tk, lg_u, _ = m.forward_token(hf_gen[step])
                if tk[0][0] == hf_gen[step + 1]:
                    tf_hits += 1
                if hf_gen[step + 1] in [x[0] for x in tk[:5]]:
                    tf_top5_hits += 1
                cos_list.append(cosine_sim(g.u32_to_f32(lg_u), hf_logits_seq[step + 1]))

        free_exact = sum(1 for a, b in zip(free_ids, hf_gen) if a == b)
        mode_res = {
            "load_s": round(t_load, 2),
            "free_run_s": round(t_free, 2),
            "free_ids": free_ids,
            "free_text": tok.decode(free_ids),
            "free_exact_match": f"{free_exact}/{n_gen}",
            "teacher_forced_top1": f"{tf_hits}/{n_gen}",
            "teacher_forced_top5": f"{tf_top5_hits}/{n_gen}",
            "logit_cosine_first": round(first_cos, 6),
            "logit_cosine_mean": round(float(np.mean(cos_list)), 6),
            "logit_cosine_min": round(float(np.min(cos_list)), 6),
        }
        results["modes"][mode] = mode_res
        print(
            f"[{mode}] load={t_load:.2f}s free={t_free:.2f}s free_match={free_exact}/{n_gen} "
            f"tf_top1={tf_hits}/{n_gen} tf_top5={tf_top5_hits}/{n_gen} "
            f"cos_mean={mode_res['logit_cosine_mean']:.5f} text={tok.decode(free_ids)!r}",
            flush=True,
        )

        # Save chip-level 28L golden traces (both pos=0 single-token & pos=4 prompt-end) for Wave 4 Verilator
        if trace_out_dir is not None and trace_tok0 is not None:
            td = trace_out_dir / f"vec_qwen3_28l_{mode}"
            td.mkdir(parents=True, exist_ok=True)
            (td / "embed_u32.bin").write_bytes(trace_tok0["embed_u32"].tobytes())
            (td / "h_fin_u32.bin").write_bytes(trace_tok0["h_fin_u32"].tobytes())
            for lrec in trace_tok0["layers"]:
                (td / f"layer{lrec['layer']:02d}_res_u32.bin").write_bytes(lrec["res_after_layer_u32"].tobytes())
            summary = {
                "prompt": prompt,
                "prompt_ids": prompt_ids,
                "mode": mode,
                "ch_topk": trace_tok0["ch_topk"],
                "global_topk": trace_tok0["global_topk"],
                "hf_expected_top1": hf_gen[0],
            }
            if trace_pos0 is not None:
                (td / "pos0_embed_u32.bin").write_bytes(trace_pos0["embed_u32"].tobytes())
                (td / "pos0_h_fin_u32.bin").write_bytes(trace_pos0["h_fin_u32"].tobytes())
                for lrec in trace_pos0["layers"]:
                    (td / f"pos0_layer{lrec['layer']:02d}_res_u32.bin").write_bytes(lrec["res_after_layer_u32"].tobytes())
                summary["pos0_tok_id"] = prompt_ids[0]
                summary["pos0_ch_topk"] = trace_pos0["ch_topk"]
                summary["pos0_global_topk"] = trace_pos0["global_topk"]
            (td / "trace_summary.json").write_text(json.dumps(summary, indent=2))
        del m
        gc.collect()

    # Hard signoff gates
    int8_tf = int(results["modes"]["int8"]["teacher_forced_top1"].split("/")[0])
    nv4_tf = int(results["modes"]["nvfp4_w8lmh"]["teacher_forced_top1"].split("/")[0])
    nv4_tf5 = int(results["modes"]["nvfp4_w8lmh"]["teacher_forced_top5"].split("/")[0])
    assert int8_tf >= n_gen - 1, f"INT8 teacher-forced match too low: {int8_tf}/{n_gen}"
    assert results["modes"]["int8"]["logit_cosine_mean"] > 0.998
    assert nv4_tf >= int(n_gen * 0.75), f"NVFP4 W_INT8 LMH teacher-forced match too low: {nv4_tf}/{n_gen}"
    assert nv4_tf5 == n_gen, f"NVFP4 W_INT8 LMH teacher-forced top5 too low: {nv4_tf5}/{n_gen}"
    assert results["modes"]["nvfp4_w8lmh"]["logit_cosine_mean"] > 0.965
    return results


def main() -> None:
    ap = argparse.ArgumentParser(description="AirtLLM v3 Golden Model & Packer Verification Suite")
    ap.add_argument("--pkg-path", type=str, default=None, help="Path to rtl/pkg/airtllm_pkg.sv")
    ap.add_argument("--qwen3-dir", type=str, default=None, help="Path to HF Qwen3-0.6B weights")
    ap.add_argument("--lfm25-dir", type=str, default=None, help="Path to LFM2.5-8B-A1B dir")
    ap.add_argument("--dump-vectors", type=str, default=None, help="Output directory for Verilator vectors")
    ap.add_argument("--pack-smoke-dir", type=str, default=None, help="Output directory for 2-layer packer smoke test")
    ap.add_argument("--n-gen", type=int, default=16, help="Tokens to generate for Qwen3-0.6B check")
    args = ap.parse_args()

    report: Dict = {}

    if args.pkg_path:
        print("[1/5] Verifying ABI & 576 LUTs against airtllm_pkg.sv...", flush=True)
        report["pkg_verify"] = pk.verify_against_airtllm_pkg(args.pkg_path)
        print("  PASS:", report["pkg_verify"]["luts_verified"], "LUTs,", report["pkg_verify"]["csrs_verified"], "CSRs,", report["pkg_verify"]["enums_verified"], "enums", flush=True)

    print("[2/5] Verifying bit-exact FP32 FTZ/DAZ+RNE & exp2/rsqrt/rcp...", flush=True)
    report["fp32_ops"] = test_fp32_and_transcendentals()
    print("  PASS:", json.dumps(report["fp32_ops"]), flush=True)

    print("[3/5] Verifying all 6 Frozen Rules kernels (NormQuant/TopK/Page-8/ModeA/4xFA2/DirectPack)...", flush=True)
    report["frozen_rules"] = test_frozen_rules_kernels()
    print("  PASS:", json.dumps(report["frozen_rules"]), flush=True)

    print("[4/5] Verifying LFM2.5-8B-A1B MoE 32-exp top-4 (5:5:4, M=64) + ShortConv k=3...", flush=True)
    lfm_p = Path(args.lfm25_dir) if args.lfm25_dir else None
    report["lfm25"] = test_lfm25_moe_and_shortconv(lfm_p)
    print("  PASS:", json.dumps(report["lfm25"]), flush=True)

    vec_p = Path(args.dump_vectors) if args.dump_vectors else None
    if vec_p is not None:
        print(f"[Vec] Dumping all 7 Verilator unit test vector suites to {vec_p}...", flush=True)
        report["unit_vectors"] = g.dump_unit_test_vectors(vec_p)

    if args.qwen3_dir:
        qdir = Path(args.qwen3_dir)
        print(f"[5/5] Running full 28L Qwen3-0.6B INT8 & NVFP4 validation ({args.n_gen} tokens)...", flush=True)
        report["qwen3_28l"] = test_qwen3_28l_models(qdir, n_gen=args.n_gen, trace_out_dir=vec_p)
        if args.pack_smoke_dir:
            print(f"[Pack] Running pack_airtllm_v3.py 2-layer smoke pack + Scheme A verify...", flush=True)
            pm = pk.pack_qwen3_0p6b(qdir, args.pack_smoke_dir, mode="nvfp4_w8lmh", max_layers=2)
            # Verify Scheme A boot round-trip on the real packed binary!
            pdir = Path(args.pack_smoke_dir)
            boot_bytes = (pdir / "boot_ch01_interleaved.bin").read_bytes()
            ch0_rec, ch1_rec = pk.unpack_scheme_a_boot_ch01(boot_bytes, pm["boot_linear_beats"])
            assert len(ch0_rec) >= pm["ch0_bytes"] and len(ch1_rec) >= pm["ch1_bytes"]
            report["pack_smoke_2l"] = pm
            print("  PASS pack smoke:", json.dumps(pm), flush=True)

    if vec_p is not None:
        (vec_p / "golden_verification_report.json").write_text(json.dumps(report, indent=2))
    print("\n=== ALL GOLDEN V3 VERIFICATION SUITES PASSED ===", flush=True)


if __name__ == "__main__":
    main()
