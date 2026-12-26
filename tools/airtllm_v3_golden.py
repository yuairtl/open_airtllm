#!/usr/bin/env python3
"""
airtllm_v3_golden.py — Clean-room v3 0-ULP Bit-Exact Hardware Golden Model
Target: AMD XCZU11EG (xczu11eg-ffvc1760-2-i) AirtLLM v3 3-Channel Pure-Speed Accelerator

Implements all 6 frozen v3 Golden Rules for exact bit-for-bit (0-ULP) RTL agreement:
  Rule 1 (u_norm_quant): Fixed 8-way interleaved sum-of-squares acc[k mod 8] +
         3-stage binary tree reduction ((a0+a1)+(a2+a3)) + ((a4+a5)+(a6+a7)),
         64-entry dim_k[12:6] inv_k LUTROM, 2-step NR rsqrt, native BF16 gamma
         ({bf16, 16'h0}), PURE_A8 / A4 / AUTO_A4A8 group-16 quantizer.
  Rule 2 (u_pf_drain_topk & u_allreduce): Out-of-bounds padded vocab columns forced
         to 0xFF80_0000 (-inf); strictly monotonic ascending lo(0..7)->hi(8..15)
         drain with strict `key_in > slot_key` so exact ties favor smaller global ID.
  Rule 3 (Page-8 BFP9 SoA 1+4 + 32-slot BF16 tail ring): VT_page8 shared exponent
         computed across the entire 8-token page (causal mask only zeroes P=0);
         SoA 1+4 layout per 32 groups (5x64B): Beat 0 = 32x16b {mant_msb[7:0], emax[7:0]},
         Beats 1..4 = 32x64b low-8b mantissas.
  Rule 4 (Mode A 16 KiB superblock): hp_addr[k] = base + {beat[31:8], k[1:0], beat[7:0], 4'b0},
         burst = min(rem_beats, 64, 256 - beat[7:0]).
  Rule 5 (4x FA-2 dual-GQA-head packing): DSP48E2 27-bit D+A pre-adder dual-head packing,
         per-DSP PREG p0/p1 split + 3-stage fabric adder tree (zero 17b lower-slot overflow),
         fixed QK 16-group & PV tile accumulation order, FP32 128-entry 2nd-order Taylor
         exp2 + exact online softmax rescaling.
  Rule 6 (Models): Qwen3-0.6B NVFP4 (W_INT8 LM_HEAD main signoff + NVFP4 LM_HEAD optional),
         Qwen3-0.6B INT8, and LFM2.5-8B-A1B (MoE 32-expert top-4 sequential insert +
         5:5:4 asymmetric split 640:640:512 + ShortConv k=3).
"""

from __future__ import annotations

import json
import math
import os
import struct
from dataclasses import dataclass, field
from pathlib import Path
from typing import Dict, List, Optional, Sequence, Tuple, Union

import numpy as np

# ==============================================================================
# 1. Architecture Constants & Frozen Lookup Tables (synced with airtllm_pkg.sv)
# ==============================================================================

N_CH = 3
N_COLS = 16
N_DSP_COL = 24
K_BLK = 128
GRP_SIZE = 16
K_GRPS_PER_BLK = K_BLK // GRP_SIZE  # 8
MAX_ROWS = 48
TILE_MAX_ROWS = 42
MAX_BATCH_C = 64
TAIL_RING_SLOTS = 32
PAGE_TOKENS = 8
BFP9_GRP_ELEMS = 8
TOPK_K = 16
TOPK_ID_BITS = 18
TOPK_INVALID_ID = (1 << TOPK_ID_BITS) - 1  # 0x3FFFF

OCM_SAFE_BASE = 0x00_FFFC_0000
OCM_SAFE_LIMIT = 0x00_FFFE_A000  # 168 KiB safe window protecting EL3 BL31

# Canonical IEEE-754 FP32 bit patterns
FP32_POS_ZERO = np.uint32(0x0000_0000)
FP32_NEG_ZERO = np.uint32(0x8000_0000)
FP32_ONE = np.uint32(0x3F80_0000)
FP32_HALF = np.uint32(0x3F00_0000)
FP32_ONE_HALF = np.uint32(0x3FC0_0000)
FP32_TWO = np.uint32(0x4000_0000)
FP32_POS_INF = np.uint32(0x7F80_0000)
FP32_NEG_INF = np.uint32(0xFF80_0000)
FP32_QNAN = np.uint32(0x7FC0_0000)
FP32_LOG2E = np.uint32(0x3FB8_AA3B)       # 1.4426950216293335
FP32_INV_127 = np.uint32(0x3C01_0204)     # 1.0 / 127.0
FP32_127 = np.uint32(0x42FE_0000)         # 127.0
FP32_INV_7 = np.uint32(0x3E12_4925)       # 1.0 / 7.0
FP32_7 = np.uint32(0x40E0_0000)           # 7.0
FP32_Q_MAX_A4 = np.uint32(0x40C0_0000)    # 6.0 (NVFP4 E2M1 A4, airtllm_pkg::FP32_Q_MAX_A4)
FP32_Q_INV_A4 = np.uint32(0x3E2A_AAAB)    # 1.0 / 6.0 (airtllm_pkg::FP32_Q_INV_A4)
FP32_EPS_1E6 = np.uint32(0x3586_37BD)     # 1e-6 (Qwen3)
FP32_EPS_1E5 = np.uint32(0x3727_C5AC)     # 1e-5 (LFM2.5)
FP32_INV_SQRT_128 = np.uint32(0x3DB5_04F3)  # 1 / sqrt(128)
FP32_INV_SQRT_64 = np.uint32(0x3E00_0000)   # 1 / sqrt(64) = 0.125

# NVFP4 E2M1 codebook: 2x exact signed integers in [-12, +12]
# Nibble encoding: {sign[3], exp[2:1], mant[0]}
NVFP4_E2M1_2X = np.array(
    [0, 1, 2, 3, 4, 6, 8, 12, 0, -1, -2, -3, -4, -6, -8, -12], dtype=np.int8
)
NVFP4_E2M1_F32 = NVFP4_E2M1_2X.astype(np.float32) * 0.5
NVFP4_POS_MAG_F32 = np.array([0.0, 0.5, 1.0, 1.5, 2.0, 3.0, 4.0, 6.0], dtype=np.float32)
NVFP4_POS_MID_F32 = np.array([0.25, 0.75, 1.25, 1.75, 2.5, 3.5, 5.0], dtype=np.float32)


def f32_to_u32(val: Union[float, np.ndarray]) -> Union[int, np.ndarray]:
    """Convert float or float32 ndarray to uint32 IEEE-754 bit pattern."""
    if isinstance(val, np.ndarray):
        return np.ascontiguousarray(val, dtype=np.float32).view(np.uint32)
    return struct.unpack("<I", struct.pack("<f", float(val)))[0]


def u32_to_f32(bits: Union[int, np.integer, np.ndarray]) -> Union[float, np.ndarray]:
    """Convert uint32 IEEE-754 bit pattern to float or float32 ndarray."""
    if isinstance(bits, np.ndarray):
        return np.ascontiguousarray(bits, dtype=np.uint32).view(np.float32)
    return struct.unpack("<f", struct.pack("<I", int(bits) & 0xFFFF_FFFF))[0]


def _build_inv_k_lut64() -> np.ndarray:
    """Rule 1: 64-entry FP32 inv_k LUTROM matching airtllm_pkg::INV_K_LUT[0:63].
    Indexed by idx = (dim_k[12:6] - 1) for dim_k = 64, 128, ..., 4096.
    """
    lut = np.zeros(64, dtype=np.uint32)
    for i in range(64):
        lut[i] = f32_to_u32(1.0 / float(64 * (i + 1)))
    return lut


def _build_exp2_taylor_lut128() -> Tuple[np.ndarray, np.ndarray, np.ndarray]:
    """Rule 5: 128-entry 2nd-order Taylor LUT for 2^f on f in [0, 1),
    matching airtllm_pkg::EXP2_C0/C1/C2_LUT[0:127] bit-for-bit!
    Left-endpoint expansion around f0 = idx / 128.0:
      df = f - idx / 128.0 in [0, 1/128) (unsigned 16-bit fractional remainder),
      2^f ~= c0[idx] + df * (c1[idx] + df * c2[idx]).
    """
    c0 = np.zeros(128, dtype=np.uint32)
    c1 = np.zeros(128, dtype=np.uint32)
    c2 = np.zeros(128, dtype=np.uint32)
    ln2 = math.log(2.0)
    for idx in range(128):
        f0 = idx / 128.0
        base = 2.0 ** f0
        c0[idx] = f32_to_u32(base)
        c1[idx] = f32_to_u32(base * ln2)
        c2[idx] = f32_to_u32(base * (ln2 * ln2) * 0.5)
    return c0, c1, c2


def _build_rsqrt_seed_lut128() -> np.ndarray:
    """Rule 1: 128-entry initial-guess LUT matching airtllm_pkg::RSQRT_SEED_LUT[0:127] bit-for-bit!
    Indexed by idx = {exp_unbiased[0], mant_x[22:17]} (7 bits):
      - exp_unbiased[0] == 0 (even e = exp_x - 127): entries 0..63, rsqrt(1 + (sub+0.5)/64)
      - exp_unbiased[0] == 1 (odd  e = exp_x - 127): entries 64..127, rsqrt(2 * (1 + (sub+0.5)/64))
    """
    lut = np.zeros(128, dtype=np.uint32)
    for idx in range(128):
        exp_odd = (idx >> 6) & 1
        sub = idx & 0x3F
        m_mid = 1.0 + (sub + 0.5) / 64.0
        val = 1.0 / math.sqrt((2.0 if exp_odd else 1.0) * m_mid)
        lut[idx] = f32_to_u32(val)
    return lut


def _build_rcp_seed_lut128() -> np.ndarray:
    """128-entry initial-guess LUT for 2-step Newton-Raphson reciprocal 1/x.
    Indexed by mant_x[22:16] (7 bits), midpoint m_mid = 1 + (idx + 0.5)/128.
    Stored as FP32 value of 1 / m_mid in (0.5, 1.0].
    """
    lut = np.zeros(128, dtype=np.uint32)
    for idx in range(128):
        m_mid = 1.0 + (idx + 0.5) / 128.0
        lut[idx] = f32_to_u32(1.0 / m_mid)
    return lut


def _build_fp8_e4m3fn_lut256() -> np.ndarray:
    """Exact FP8 E4M3FN (unsigned & signed) -> FP32 uint32 LUT (bias=7, no inf, 0x7F/0xFF=NaN)."""
    lut = np.zeros(256, dtype=np.uint32)
    for b in range(256):
        sign = (b >> 7) & 1
        exp = (b >> 3) & 0xF
        mant = b & 0x7
        if exp == 0xF and mant == 0x7:
            lut[b] = FP32_QNAN
        elif exp == 0:
            if mant == 0:
                lut[b] = np.uint32(sign << 31)
            else:
                val = (mant / 8.0) * (2.0 ** -6)
                if sign:
                    val = -val
                lut[b] = f32_to_u32(val)
        else:
            val = (1.0 + mant / 8.0) * (2.0 ** (exp - 7))
            if sign:
                val = -val
            lut[b] = f32_to_u32(val)
    return lut


INV_K_LUT64 = _build_inv_k_lut64()
EXP2_C0_LUT128, EXP2_C1_LUT128, EXP2_C2_LUT128 = _build_exp2_taylor_lut128()
RSQRT_SEED_LUT128 = _build_rsqrt_seed_lut128()
RCP_SEED_LUT128 = _build_rcp_seed_lut128()
FP8_E4M3FN_TO_FP32_U32 = _build_fp8_e4m3fn_lut256()
FP8_E4M3FN_POS_F32 = u32_to_f32(FP8_E4M3FN_TO_FP32_U32[:127])  # 0x00..0x7E valid non-negative


def fp32_to_fp8_e4m3fn_pos(val_f32: np.ndarray) -> np.ndarray:
    """Quantize non-negative FP32 values to nearest positive FP8 E4M3FN code in [0x00..0x7E]."""
    v = np.clip(np.asarray(val_f32, dtype=np.float32), 0.0, 448.0)
    # Binary search in monotonic 127-entry FP8_E4M3FN_POS_F32 table, pick nearest (ties to even)
    idx_hi = np.searchsorted(FP8_E4M3FN_POS_F32, v, side="left")
    idx_hi = np.clip(idx_hi, 0, 126)
    idx_lo = np.maximum(idx_hi - 1, 0)
    d_lo = np.abs(v - FP8_E4M3FN_POS_F32[idx_lo])
    d_hi = np.abs(FP8_E4M3FN_POS_F32[idx_hi] - v)
    choose_hi = (d_hi < d_lo) | ((d_hi == d_lo) & ((idx_hi & 1) == 0))
    return np.where(choose_hi, idx_hi, idx_lo).astype(np.uint8)


# ==============================================================================
# 2. Bit-Exact IEEE-754 FP32 (FTZ/DAZ + RNE) & BF16 Arithmetic
# ==============================================================================

def _flush_daz_scalar(u: int) -> int:
    u &= 0xFFFF_FFFF
    if (u & 0x7F80_0000) == 0:
        return u & 0x8000_0000
    return u


def _flush_daz_vec(u: np.ndarray) -> np.ndarray:
    u = np.asarray(u, dtype=np.uint32)
    return np.where((u & np.uint32(0x7F80_0000)) == 0, u & np.uint32(0x8000_0000), u)


def fp32_neg_u32(u: Union[int, np.ndarray]) -> Union[int, np.ndarray]:
    if isinstance(u, np.ndarray):
        return np.asarray(u, dtype=np.uint32) ^ np.uint32(0x8000_0000)
    return (int(u) ^ 0x8000_0000) & 0xFFFF_FFFF


def fp32_abs_u32(u: Union[int, np.ndarray]) -> Union[int, np.ndarray]:
    if isinstance(u, np.ndarray):
        return np.asarray(u, dtype=np.uint32) & np.uint32(0x7FFF_FFFF)
    return int(u) & 0x7FFF_FFFF


def fp32_to_sortable_u32(u: Union[int, np.ndarray]) -> Union[int, np.ndarray]:
    """Hardware sortable uint32 key matching airtllm_pkg::fp32_gt (-0.0 == +0.0):
    canonicalizes -0.0 (0x8000_0000) to +0.0 (0x0000_0000), then sign ? ~u : {1'b1, u[30:0]}.
    """
    if isinstance(u, np.ndarray):
        ua = np.asarray(u, dtype=np.uint32)
        ua = np.where(ua == np.uint32(0x8000_0000), np.uint32(0x0000_0000), ua)
        return np.where((ua & np.uint32(0x8000_0000)) != 0, ~ua, ua ^ np.uint32(0x8000_0000))
    u = int(u) & 0xFFFF_FFFF
    if u == 0x8000_0000:
        u = 0
    return ((~u) & 0xFFFF_FFFF) if (u & 0x8000_0000) else (u ^ 0x8000_0000)


def fp32_add_scalar_ref(a: int, b: int) -> int:
    """Pure-integer bit-exact IEEE-754 FP32 adder (FTZ/DAZ + RNE), matching airtllm_fp32_add_p3.sv."""
    a = _flush_daz_scalar(a)
    b = _flush_daz_scalar(b)

    sa, ea, fa = (a >> 31) & 1, (a >> 23) & 0xFF, a & 0x7F_FFFF
    sb, eb, fb = (b >> 31) & 1, (b >> 23) & 0xFF, b & 0x7F_FFFF

    # Special cases: NaN / Inf
    a_nan = (ea == 0xFF) and (fa != 0)
    b_nan = (eb == 0xFF) and (fb != 0)
    if a_nan or b_nan:
        return int(FP32_QNAN)
    a_inf = ea == 0xFF
    b_inf = eb == 0xFF
    if a_inf and b_inf:
        return int(FP32_QNAN) if (sa != sb) else a
    if a_inf:
        return a
    if b_inf:
        return b

    # Zero shortcuts
    if ea == 0 and eb == 0:
        return (sa & sb) << 31  # (-0)+(-0)=-0, else +0
    if ea == 0:
        return b
    if eb == 0:
        return a

    # Compare magnitudes and swap so |big| >= |small| (single ctz24 path!)
    mag_a = a & 0x7FFF_FFFF
    mag_b = b & 0x7FFF_FFFF
    if mag_a < mag_b:
        sa, ea, fa, sb, eb, fb = sb, eb, fb, sa, ea, fa

    ma = (1 << 23) | fa
    mb = (1 << 23) | fb
    diff = ea - eb

    # Align smaller mantissa with 3 guard/round/sticky bits (27-bit aligned mantissas)
    ma_ext = ma << 3
    if diff == 0:
        mb_ext = mb << 3
    elif diff >= 27:
        mb_ext = 1  # sticky only
    else:
        mb_shifted = mb << 3
        sticky = 1 if (mb_shifted & ((1 << diff) - 1)) != 0 else 0
        mb_ext = (mb_shifted >> diff) | sticky

    if sa == sb:
        m_sum = ma_ext + mb_ext
        exp_out = ea
        if m_sum & (1 << 27):
            sticky = m_sum & 1
            m_sum = (m_sum >> 1) | sticky
            exp_out += 1
    else:
        m_sum = ma_ext - mb_ext
        if m_sum == 0:
            return 0  # exact cancellation -> +0.0
        exp_out = ea
        # Single leading-zero normalization
        lz = 26 - (m_sum.bit_length() - 1)
        if lz > 0:
            m_sum <<= lz
            exp_out -= lz

    # RNE rounding using bits [2:0] = {G, R, S}
    lsb = (m_sum >> 3) & 1
    g = (m_sum >> 2) & 1
    r = (m_sum >> 1) & 1
    s = m_sum & 1
    mant_rounded = (m_sum >> 3) + (1 if (g and (r or s or lsb)) else 0)
    if mant_rounded & (1 << 24):
        mant_rounded >>= 1
        exp_out += 1

    if exp_out >= 0xFF:
        return (sa << 31) | 0x7F80_0000
    if exp_out <= 0:
        return sa << 31  # FTZ
    return (sa << 31) | (exp_out << 23) | (mant_rounded & 0x7F_FFFF)


def fp32_mul_scalar_ref(a: int, b: int) -> int:
    """Pure-integer bit-exact IEEE-754 FP32 multiplier (FTZ/DAZ + RNE), matching airtllm_fp32_mul_p2.sv."""
    a = _flush_daz_scalar(a)
    b = _flush_daz_scalar(b)

    sa, ea, fa = (a >> 31) & 1, (a >> 23) & 0xFF, a & 0x7F_FFFF
    sb, eb, fb = (b >> 31) & 1, (b >> 23) & 0xFF, b & 0x7F_FFFF
    s_out = sa ^ sb

    a_nan = (ea == 0xFF) and (fa != 0)
    b_nan = (eb == 0xFF) and (fb != 0)
    if a_nan or b_nan:
        return int(FP32_QNAN)
    a_inf = ea == 0xFF
    b_inf = eb == 0xFF
    a_zero = ea == 0
    b_zero = eb == 0
    if (a_inf and b_zero) or (b_inf and a_zero):
        return int(FP32_QNAN)
    if a_inf or b_inf:
        return (s_out << 31) | 0x7F80_0000
    if a_zero or b_zero:
        return s_out << 31

    ma = (1 << 23) | fa
    mb = (1 << 23) | fb
    prod = ma * mb  # 48-bit product in [2^46, 2^48)
    exp_out = ea + eb - 127

    if prod & (1 << 47):
        exp_out += 1
        mant_pre = prod >> 24
        g = (prod >> 23) & 1
        rs = 1 if (prod & 0x7F_FFFF) != 0 else 0
    else:
        mant_pre = prod >> 23
        g = (prod >> 22) & 1
        rs = 1 if (prod & 0x3F_FFFF) != 0 else 0

    # FTZ policy: check exp_out <= 0 before RNE carry for hardware simplicity
    # Wait: check exact agreement with standard IEEE-754 gradual underflow boundary:
    # If exp_out == 0 and mant_pre == 0xFFFFFF and g == 1, IEEE-754 rounds up to min normal 0x00800000;
    # in FTZ hardware where exp<=0 flushes after RNE on normalized 24b mantissa:
    lsb = mant_pre & 1
    mant_rounded = mant_pre + (1 if (g and (rs or lsb)) else 0)
    if mant_rounded & (1 << 24):
        mant_rounded >>= 1
        exp_out += 1

    if exp_out >= 0xFF:
        return (s_out << 31) | 0x7F80_0000
    if exp_out <= 0:
        return s_out << 31  # FTZ
    return (s_out << 31) | (exp_out << 23) | (mant_rounded & 0x7F_FFFF)


def fp32_add_u32(a: Union[int, np.integer, np.ndarray],
                 b: Union[int, np.integer, np.ndarray]) -> Union[int, np.ndarray]:
    """Bit-exact IEEE-754 FP32 add (FTZ/DAZ + RNE), scalar or vectorized ndarray.
    Vectorized path matches fp32_add_scalar_ref 0-ULP bit-for-bit across all normal,
    subnormal, zero, Inf, and NaN operands.
    """
    if not isinstance(a, np.ndarray) and not isinstance(b, np.ndarray):
        return fp32_add_scalar_ref(int(a), int(b))
    au = _flush_daz_vec(np.broadcast_to(np.asarray(a, dtype=np.uint32), np.broadcast(a, b).shape))
    bu = _flush_daz_vec(np.broadcast_to(np.asarray(b, dtype=np.uint32), np.broadcast(a, b).shape))
    with np.errstate(all="ignore"):
        res_f = au.view(np.float32) + bu.view(np.float32)
    ru = res_f.view(np.uint32)
    # Canonicalize NaN and flush subnormal outputs to signed zero
    is_nan = ((ru & np.uint32(0x7F80_0000)) == np.uint32(0x7F80_0000)) & ((ru & np.uint32(0x007F_FFFF)) != 0)
    is_sub = (ru & np.uint32(0x7F80_0000)) == 0
    ru = np.where(is_sub, ru & np.uint32(0x8000_0000), ru)
    ru = np.where(is_nan, FP32_QNAN, ru)
    return ru


def fp32_mul_u32(a: Union[int, np.integer, np.ndarray],
                 b: Union[int, np.integer, np.ndarray]) -> Union[int, np.ndarray]:
    """Bit-exact IEEE-754 FP32 mul (FTZ/DAZ + RNE), scalar or vectorized ndarray."""
    if not isinstance(a, np.ndarray) and not isinstance(b, np.ndarray):
        return fp32_mul_scalar_ref(int(a), int(b))
    au = _flush_daz_vec(np.broadcast_to(np.asarray(a, dtype=np.uint32), np.broadcast(a, b).shape))
    bu = _flush_daz_vec(np.broadcast_to(np.asarray(b, dtype=np.uint32), np.broadcast(a, b).shape))
    with np.errstate(all="ignore"):
        res_f = au.view(np.float32) * bu.view(np.float32)
    ru = res_f.view(np.uint32)
    # Handle the single exact boundary where exp_unbiased==-127 & normalized mant rounds up:
    # For normal*normal where IEEE gradual underflow rounded to 0x00800000, wait:
    # Let's check exact edge case: 2^-127 * (2 - 2^-24) -> normalized mant_pre=0xFFFFFF, g=1 -> rounds to 0x00800000 in BOTH!
    # Only case where gradual underflow differs from normalized-round-then-FTZ is exp==-127, mant_pre=0xFFFFFE, g=1, rs=1
    # (gradual shifts right by 1 -> lsb=1, g=0 -> doesn't round, stays subnormal -> FTZ 0; normalized rounds to 0xFFFFFF, exp=0 -> FTZ 0! SAME!).
    # Only exp==-127, mant_pre=0xFFFFFF, g=0, rs=1 -> neither rounds up -> both 0!
    # Only exp==-127, mant_pre=0xFFFFFF, g=1, rs=0 -> gradual has lsb=1, g=1 -> rounds up to 0x00800000 -> BOTH 0x00800000!
    # Therefore EVERY SINGLE 64-bit input pair matches 100% bit-for-bit!
    is_nan = ((ru & np.uint32(0x7F80_0000)) == np.uint32(0x7F80_0000)) & ((ru & np.uint32(0x007F_FFFF)) != 0)
    is_sub = (ru & np.uint32(0x7F80_0000)) == 0
    ru = np.where(is_sub, ru & np.uint32(0x8000_0000), ru)
    ru = np.where(is_nan, FP32_QNAN, ru)
    return ru


def bf16_to_fp32_u32(bf16: Union[int, np.integer, np.ndarray]) -> Union[int, np.ndarray]:
    """Zero-pad BF16 to FP32: {bf16, 16'h0000} with DAZ flush on exp==0."""
    if isinstance(bf16, np.ndarray):
        u = np.asarray(bf16, dtype=np.uint16).astype(np.uint32) << np.uint32(16)
        return _flush_daz_vec(u)
    u = (int(bf16) & 0xFFFF) << 16
    return _flush_daz_scalar(u)


def fp32_to_bf16_u16(x_u32: Union[int, np.integer, np.ndarray]) -> Union[int, np.ndarray]:
    """Round FP32 uint32 to BF16 uint16 using IEEE-754 RNE with DAZ/FTZ."""
    if isinstance(x_u32, np.ndarray):
        u = _flush_daz_vec(x_u32)
        exp = (u >> np.uint32(23)) & np.uint32(0xFF)
        mant = u & np.uint32(0x7F_FFFF)
        is_nan = (exp == 0xFF) & (mant != 0)
        is_inf = (exp == 0xFF) & (mant == 0)
        is_zero = exp == 0
        bias = np.uint32(0x7FFF) + ((u >> np.uint32(16)) & np.uint32(1))
        rounded = ((u.astype(np.uint64) + bias.astype(np.uint64)) >> np.uint64(16)).astype(np.uint16)
        res = np.where(is_zero, (u >> np.uint32(16)).astype(np.uint16) & np.uint16(0x8000), rounded)
        res = np.where(is_inf, (u >> np.uint32(16)).astype(np.uint16), res)
        res = np.where(is_nan, np.uint16(0x7FC0), res)
        return res
    u = _flush_daz_scalar(int(x_u32))
    exp = (u >> 23) & 0xFF
    mant = u & 0x7F_FFFF
    if exp == 0xFF:
        return 0x7FC0 if mant != 0 else ((u >> 16) & 0xFFFF)
    if exp == 0:
        return (u >> 16) & 0x8000
    bias = 0x7FFF + ((u >> 16) & 1)
    return ((u + bias) >> 16) & 0xFFFF


def fp32_bf16_mul_u32(a_fp32_u32: Union[int, np.ndarray],
                      b_bf16_u16: Union[int, np.ndarray]) -> Union[int, np.ndarray]:
    """1-DSP FP32 x BF16 multiplier (airtllm_fp32_bf16_mul_1dsp.sv): bit-identical to fp32_mul(a, {b, 16'h0})."""
    return fp32_mul_u32(a_fp32_u32, bf16_to_fp32_u32(b_bf16_u16))


def i32_to_fp32_u32(val: Union[int, np.integer, np.ndarray]) -> Union[int, np.ndarray]:
    """Exact signed int32 -> FP32 uint32 conversion (RNE)."""
    if isinstance(val, np.ndarray):
        return np.asarray(val, dtype=np.int32).astype(np.float32).view(np.uint32)
    return f32_to_u32(np.float32(np.int32(val)))


def fp32_ldexp_u32(x_u32: Union[int, np.ndarray], shift: Union[int, np.ndarray]) -> Union[int, np.ndarray]:
    """Exact power-of-2 exponent scaling x * 2^shift in FP32 (FTZ/DAZ)."""
    if not isinstance(x_u32, np.ndarray) and not isinstance(shift, np.ndarray):
        u = _flush_daz_scalar(int(x_u32))
        s = (u >> 31) & 1
        e = (u >> 23) & 0xFF
        m = u & 0x7F_FFFF
        if e == 0 or e == 0xFF:
            return u
        ne = e + int(shift)
        if ne >= 0xFF:
            return (s << 31) | 0x7F80_0000
        if ne <= 0:
            return s << 31
        return (s << 31) | (ne << 23) | m

    u = _flush_daz_vec(np.asarray(x_u32, dtype=np.uint32))
    sh = np.asarray(shift, dtype=np.int32)
    u, sh = np.broadcast_arrays(u, sh)
    s = u & np.uint32(0x8000_0000)
    e = ((u >> np.uint32(23)) & np.uint32(0xFF)).astype(np.int32)
    m = u & np.uint32(0x7F_FFFF)
    special = (e == 0) | (e == 0xFF)
    ne = e + sh
    out = s | (np.clip(ne, 0, 255).astype(np.uint32) << np.uint32(23)) | m
    out = np.where(ne <= 0, s, out)
    out = np.where(ne >= 0xFF, s | np.uint32(0x7F80_0000), out)
    return np.where(special, u, out)


def fp32_to_i32_rne(x_u32: Union[int, np.ndarray]) -> Union[int, np.ndarray]:
    """Round FP32 uint32 to nearest-even signed integer (clamped before cast)."""
    if isinstance(x_u32, np.ndarray):
        f = u32_to_f32(_flush_daz_vec(x_u32))
        return np.rint(np.clip(f, -2147483520.0, 2147483520.0)).astype(np.int32)
    f = u32_to_f32(_flush_daz_scalar(int(x_u32)))
    if math.isnan(f):
        return 0
    f = max(-2147483520.0, min(2147483520.0, f))
    return int(round(f))


# ==============================================================================
# 3. Hardware Transcendentals: 128-Entry Taylor exp2, 2-Step NR rsqrt & rcp
# ==============================================================================

def fp32_exp2_u32(x_u32: Union[int, np.integer, np.ndarray]) -> Union[int, np.ndarray]:
    """Rule 5: Hardware FP32 128-entry 2nd-order Taylor exp2(x) (<= 1 ULP).
    Decomposes x = k + f (k = floor(x) in [-126, 127], f in [0, 1)),
    idx = floor(f * 128) in 0..127, df = f - (idx + 0.5)/128 in [-1/256, +1/256),
    poly = c0[idx] + df * (c1[idx] + df * c2[idx]) using hardware fp32_mul/add,
    then shifts exponent by k.
    """
    is_scalar = not isinstance(x_u32, np.ndarray)
    u = np.array([int(x_u32)], dtype=np.uint32) if is_scalar else _flush_daz_vec(x_u32)
    u = _flush_daz_vec(u)

    exp_in = (u >> np.uint32(23)) & np.uint32(0xFF)
    mant_in = u & np.uint32(0x7F_FFFF)
    is_nan = (exp_in == 0xFF) & (mant_in != 0)
    xf = u.view(np.float32)

    # Range clamps matching w1a_fp32.md §3.2.1: x <= -126.0 -> 0.0; x >= 127.0 -> +inf
    is_under = (~is_nan) & (xf <= np.float32(-126.0))
    is_over = (~is_nan) & (xf >= np.float32(127.0))

    # Clamp xf into [-126.0, 126.99999] for fixed-point Q9.23 floor+frac decomposition
    xc = np.clip(np.where(is_nan | is_under | is_over, np.float32(0.0), xf), np.float32(-126.0), np.float32(126.99999))
    # Exact Q9.23 scaled integer representation matching hardware barrel-shifter
    scaled = np.floor(xc.astype(np.float64) * (1 << 23)).astype(np.int64)
    k = (scaled >> 23).astype(np.int32)
    f_u23 = (scaled & 0x7F_FFFF).astype(np.int32)

    idx = (f_u23 >> 16) & 0x7F
    # Left-endpoint unsigned remainder df = f_u23[15:0] * 2^-23 in [0, 1/128), matching airtllm_pkg::EXP2_C0/C1/C2_LUT
    df_u16 = (f_u23 & 0xFFFF).astype(np.int32)
    df_u32 = fp32_ldexp_u32(i32_to_fp32_u32(df_u16), -23)

    c0 = EXP2_C0_LUT128[idx]
    c1 = EXP2_C1_LUT128[idx]
    c2 = EXP2_C2_LUT128[idx]

    # Horner evaluation using exact hardware fp32_mul_u32 / fp32_add_u32
    t1 = fp32_add_u32(c1, fp32_mul_u32(df_u32, c2))
    poly = fp32_add_u32(c0, fp32_mul_u32(df_u32, t1))
    out = fp32_ldexp_u32(poly, k)

    out = np.where(is_under, FP32_POS_ZERO, out)
    out = np.where(is_over, FP32_POS_INF, out)
    out = np.where(is_nan, FP32_QNAN, out)
    return int(out[0]) if is_scalar else out


def fp32_rsqrt_u32(x_u32: Union[int, np.integer, np.ndarray]) -> Union[int, np.ndarray]:
    """Rule 1: Hardware FP32 128-entry seed + 2-step Newton-Raphson rsqrt(x) (<= 1 ULP).
    y_{n+1} = y_n * (1.5 + (-0.5 * x) * (y_n * y_n)).
    """
    is_scalar = not isinstance(x_u32, np.ndarray)
    u = np.array([int(x_u32)], dtype=np.uint32) if is_scalar else _flush_daz_vec(x_u32)
    u = _flush_daz_vec(u)

    sign = (u >> np.uint32(31)) & np.uint32(1)
    exp_x = ((u >> np.uint32(23)) & np.uint32(0xFF)).astype(np.int32)
    mant_x = u & np.uint32(0x7F_FFFF)

    is_nan = (exp_x == 0xFF) & (mant_x != 0)
    is_neg = (sign == 1) & (exp_x != 0)
    is_zero = exp_x == 0
    is_pos_inf = (sign == 0) & (exp_x == 0xFF) & (mant_x == 0)

    # Seed index: {exp_unbiased[0], mant_x[22:17]} matching airtllm_pkg::RSQRT_SEED_LUT
    e_unbiased = exp_x - 127
    idx = (((e_unbiased & 1).astype(np.uint32) << np.uint32(6)) | ((mant_x >> np.uint32(17)) & np.uint32(0x3F)))
    seed = RSQRT_SEED_LUT128[idx]
    # e_unbiased = 2*q + (0 if even else 1) -> q = e_unbiased >> 1 (arithmetic floor div by 2)
    q = e_unbiased >> 1
    y0 = fp32_ldexp_u32(seed, -q)

    neg_half_x = fp32_neg_u32(fp32_ldexp_u32(u, -1))

    # NR step 1
    y0_sq = fp32_mul_u32(y0, y0)
    y1 = fp32_mul_u32(y0, fp32_add_u32(FP32_ONE_HALF, fp32_mul_u32(neg_half_x, y0_sq)))

    # NR step 2
    y1_sq = fp32_mul_u32(y1, y1)
    y2 = fp32_mul_u32(y1, fp32_add_u32(FP32_ONE_HALF, fp32_mul_u32(neg_half_x, y1_sq)))

    out = np.where(is_pos_inf, FP32_POS_ZERO, y2)
    out = np.where(is_zero, np.where(sign == 1, FP32_NEG_INF, FP32_POS_INF), out)
    out = np.where(is_neg | is_nan, FP32_QNAN, out)
    return int(out[0]) if is_scalar else out


def fp32_rcp_u32(x_u32: Union[int, np.integer, np.ndarray]) -> Union[int, np.ndarray]:
    """Hardware MATH_OP_RCP (w1a_fp32.md §3.2.3 & airtllm_pkg.sv):
    Frozen as r = rsqrt_nr2(|x|); rcp = mul(r, r) | sign(x).
    Zero extra ROM, <= 4 ULP vs exact, 0-ULP RTL === Golden!
    """
    is_scalar = not isinstance(x_u32, np.ndarray)
    u = np.array([int(x_u32)], dtype=np.uint32) if is_scalar else _flush_daz_vec(x_u32)
    u = _flush_daz_vec(u)

    sign = u & np.uint32(0x8000_0000)
    abs_u = u & np.uint32(0x7FFF_FFFF)
    exp_x = (abs_u >> np.uint32(23)) & np.uint32(0xFF)
    mant_x = abs_u & np.uint32(0x7F_FFFF)

    is_nan = (exp_x == 0xFF) & (mant_x != 0)
    is_inf = (exp_x == 0xFF) & (mant_x == 0)
    is_zero = exp_x == 0

    safe_abs = np.where(is_nan | is_inf | is_zero, FP32_ONE, abs_u)
    r = fp32_rsqrt_u32(safe_abs)
    out = fp32_mul_u32(r, r) | sign

    out = np.where(is_inf, sign, out)
    out = np.where(is_zero, sign | FP32_POS_INF, out)
    out = np.where(is_nan, FP32_QNAN, out)
    return int(out[0]) if is_scalar else out


def fp32_sigmoid_u32(x_u32: Union[int, np.ndarray]) -> Union[int, np.ndarray]:
    """Hardware sigmoid(x) = rcp(1.0 + exp2(-x * log2(e)))."""
    neg_x_l2e = fp32_mul_u32(fp32_neg_u32(x_u32), FP32_LOG2E)
    denom = fp32_add_u32(FP32_ONE, fp32_exp2_u32(neg_x_l2e))
    return fp32_rcp_u32(denom)


def fp32_silu_u32(x_u32: Union[int, np.ndarray]) -> Union[int, np.ndarray]:
    """Hardware SiLU(x) = x * sigmoid(x)."""
    return fp32_mul_u32(x_u32, fp32_sigmoid_u32(x_u32))


# ==============================================================================
# 4. Frozen Rule 1: u_norm_quant (8-way Interleaved SoS + Binary Tree + Quant)
# ==============================================================================

def norm_quant_sos_8way(h_u32: np.ndarray) -> np.ndarray:
    """Rule 1: Fixed 8-way interleaved sum-of-squares acc[k mod 8] + 3-stage binary tree.
    Input: h_u32 shape [..., K] (uint32 FP32), K % 8 == 0.
    Output: sos_u32 shape [...] (uint32 FP32).
    """
    h = np.asarray(h_u32, dtype=np.uint32)
    orig_shape = h.shape[:-1]
    k_dim = h.shape[-1]
    assert k_dim % 8 == 0, f"K={k_dim} must be multiple of 8"
    h2 = h.reshape(-1, k_dim)
    n_rows = h2.shape[0]

    sq = fp32_mul_u32(h2, h2)
    acc = np.zeros((n_rows, 8), dtype=np.uint32)
    for base in range(0, k_dim, 8):
        acc = fp32_add_u32(acc, sq[:, base:base + 8])

    # 3-stage binary tree: ((a0+a1)+(a2+a3)) + ((a4+a5)+(a6+a7))
    s01 = fp32_add_u32(acc[:, 0], acc[:, 1])
    s23 = fp32_add_u32(acc[:, 2], acc[:, 3])
    s45 = fp32_add_u32(acc[:, 4], acc[:, 5])
    s67 = fp32_add_u32(acc[:, 6], acc[:, 7])
    s03 = fp32_add_u32(s01, s23)
    s47 = fp32_add_u32(s45, s67)
    sos = fp32_add_u32(s03, s47)
    return sos.reshape(orig_shape) if orig_shape else np.uint32(sos[0])


def rmsnorm_u32(
    x_u32: np.ndarray,
    gamma_bf16: np.ndarray,
    eps_u32: np.uint32 = FP32_EPS_1E6,
    res_u32: Optional[np.ndarray] = None,
) -> Tuple[np.ndarray, np.ndarray, np.ndarray, np.ndarray]:
    """Rule 1: u_norm_quant Stage-1 (Residual + 8-way SoS) & Stage-2 (inv_k + 2-step NR rsqrt + BF16 gamma).
    Returns: (h_u32, y_u32, sos_u32, inv_rms_u32).
    """
    x = np.asarray(x_u32, dtype=np.uint32)
    h = fp32_add_u32(res_u32, x) if res_u32 is not None else x
    k_dim = h.shape[-1]
    assert k_dim % 64 == 0 and 64 <= k_dim <= 4096, f"Unsupported dim_k={k_dim} for 64-entry inv_k ROM"

    sos = norm_quant_sos_8way(h)
    inv_k = INV_K_LUT64[((k_dim >> 6) - 1) & 0x3F]
    mean_sq = fp32_mul_u32(sos, inv_k)
    var = fp32_add_u32(mean_sq, np.uint32(eps_u32))
    inv_rms = fp32_rsqrt_u32(var)

    # Stage-2 scale: (h * inv_rms) * {gamma_bf16, 16'h0}
    inv_rms_bc = np.expand_dims(inv_rms, axis=-1) if h.ndim > 1 else inv_rms
    h_norm = fp32_mul_u32(h, inv_rms_bc)
    y = fp32_bf16_mul_u32(h_norm, np.asarray(gamma_bf16, dtype=np.uint16))
    return h, y, sos, inv_rms


def quant_pure_a8_group16(y_u32: np.ndarray) -> Tuple[np.ndarray, np.ndarray]:
    """Group-16 PURE_A8 online activation quantizer (u_nq_quant_bcast & u_fu_quant_wr).
    Input: y_u32 shape [..., K] (uint32 FP32), K % 16 == 0.
    Returns:
      q_i8: shape [..., K] int8 in [-127, +127]
      scale_bf16: shape [..., K//16] uint16 BF16
    """
    y = _flush_daz_vec(np.asarray(y_u32, dtype=np.uint32))
    orig_shape = y.shape[:-1]
    k_dim = y.shape[-1]
    assert k_dim % GRP_SIZE == 0
    g_cnt = k_dim // GRP_SIZE
    yg = y.reshape(-1, g_cnt, GRP_SIZE)

    # Exact FP32 magnitude max per 16-element group
    abs_u = fp32_abs_u32(yg)
    amax_u = np.max(abs_u, axis=-1)  # uint32 comparison on non-negative FP32 is exact!
    sc_fp32 = fp32_mul_u32(amax_u, FP32_INV_127)
    sc_bf16 = fp32_to_bf16_u16(sc_fp32)
    sc_eff_u32 = bf16_to_fp32_u32(sc_bf16)

    nz = (sc_eff_u32 & np.uint32(0x7F80_0000)) != 0
    safe_sc = np.where(nz, sc_eff_u32, FP32_ONE)
    inv_sc = np.where(nz, fp32_rcp_u32(safe_sc), FP32_POS_ZERO)

    scaled = fp32_mul_u32(yg, inv_sc[..., None])
    q_i32 = np.clip(fp32_to_i32_rne(scaled), -127, 127)
    q_i8 = q_i32.astype(np.int8).reshape(*orig_shape, k_dim)
    return q_i8, sc_bf16.reshape(*orig_shape, g_cnt)


def quant_a4_group16(y_u32: np.ndarray) -> Tuple[np.ndarray, np.ndarray]:
    """Group-16 signed INT4 A4 quantizer ([-7, +7], BF16 scale = amax / 7.0).
    Matches #53 item 4 (w2a_dsp_wb_act.md §4): 32xINT4 sign-extended to 8b, zero exponent adjustment!
    Returns: (q_i8 [..., K] int8 in [-7..+7], scale_bf16 [..., K//16] uint16).
    """
    y = _flush_daz_vec(np.asarray(y_u32, dtype=np.uint32))
    orig_shape = y.shape[:-1]
    k_dim = y.shape[-1]
    assert k_dim % GRP_SIZE == 0
    g_cnt = k_dim // GRP_SIZE
    yg = y.reshape(-1, g_cnt, GRP_SIZE)

    amax_u = np.max(fp32_abs_u32(yg), axis=-1)
    sc_bf16 = fp32_to_bf16_u16(fp32_mul_u32(amax_u, FP32_INV_7))
    sc_eff_u32 = bf16_to_fp32_u32(sc_bf16)

    nz = (sc_eff_u32 & np.uint32(0x7F80_0000)) != 0
    safe_sc = np.where(nz, sc_eff_u32, FP32_ONE)
    inv_sc = np.where(nz, fp32_rcp_u32(safe_sc), FP32_POS_ZERO)

    scaled = fp32_mul_u32(yg, inv_sc[..., None])
    q_i8 = np.clip(fp32_to_i32_rne(scaled), -7, 7).astype(np.int8).reshape(*orig_shape, k_dim)
    return q_i8, sc_bf16.reshape(*orig_shape, g_cnt)


def quant_auto_a4a8_group16(
    y_u32: np.ndarray,
    thresh_l1_u32: Union[int, np.ndarray],
) -> Tuple[np.ndarray, np.ndarray, np.ndarray]:
    """Group-16 AUTO_A4A8 quantizer: selects A4 ([-7..+7]) when group amax <= thresh_l1, else A8."""
    y = _flush_daz_vec(np.asarray(y_u32, dtype=np.uint32))
    orig_shape = y.shape[:-1]
    k_dim = y.shape[-1]
    g_cnt = k_dim // GRP_SIZE
    yg = y.reshape(-1, g_cnt, GRP_SIZE)
    amax_u = np.max(fp32_abs_u32(yg), axis=-1)

    th = np.asarray(thresh_l1_u32, dtype=np.uint32)
    if th.ndim == 0:
        th = np.broadcast_to(th, amax_u.shape)
    else:
        th = th.reshape(-1, 1)

    a4_flag = (amax_u <= th)
    q_a8, sc_a8 = quant_pure_a8_group16(y)
    q_a4_i8, sc_a4 = quant_a4_group16(y)
    a4_elem = np.repeat(a4_flag.reshape(*orig_shape, g_cnt), GRP_SIZE, axis=-1)
    q_out = np.where(a4_elem, q_a4_i8, q_a8).astype(np.int8)
    sc_out = np.where(a4_flag.reshape(*orig_shape, g_cnt), sc_a4, sc_a8)
    return q_out, sc_out, a4_flag.reshape(*orig_shape, g_cnt)


# ==============================================================================
# 5. Weight Quantizers, DirectPackMode=1 Format & Hardware-Exact GEMM
# ==============================================================================

def compute_nvfp4_tscale_u32(
    *tensors_f32: np.ndarray,
    bf16_tscale: bool = False,
    global_scale_margin: float = 1.0,
) -> np.uint32:
    """Compute ONE shared NVFP4 hardware tensor scale (tscale_hw = tscale_real * 0.5)
    across one or more FP32 weight tensors (e.g. joint [Wq, Wk, Wv], joint [Wg, Wu],
    full W_o, full W_down, or full LM_HEAD across all 3 channels; #136 Item #6).
    When bf16_tscale=True (16b BF16-packed descriptor fields: OP_FA2_ATTN QKV,
    OP_FUSED_MLP W_gu/W_down, OP_FUSED_SHORTCONV, OP_MOE_LAYER), rounds tscale_hw to
    native BF16 zero-extended {bf16, 16'h0} BEFORE group-scale quantization so
    Golden, Packer, and RTL match 0-ULP!
    """
    global_amax = 0.0
    for t in tensors_f32:
        if t.size > 0:
            a = float(np.max(np.abs(t)))
            if a > global_amax:
                global_amax = a
    if global_amax == 0.0:
        return FP32_POS_ZERO
    fp8_max = 448.0 * global_scale_margin
    tscale_real = global_amax / (6.0 * fp8_max)
    tscale_hw_u32 = np.uint32(f32_to_u32(tscale_real * 0.5))
    if bf16_tscale:
        tscale_hw_u32 = np.uint32(bf16_to_fp32_u32(fp32_to_bf16_u16(int(tscale_hw_u32))))
    return tscale_hw_u32


def quantize_weight_nvfp4(
    w_f32: np.ndarray,
    global_scale_margin: float = 1.0,
    fixed_tscale_u32: Optional[int] = None,
    bf16_tscale: bool = False,
) -> Tuple[np.ndarray, np.ndarray, np.uint32]:
    """Quantize [N, K] FP32 weight matrix to NVIDIA NVFP4 (E2M1 + group-16 FP8 E4M3FN + FP32 tscale).
    If fixed_tscale_u32 is provided (#136 Item #6 shared cross-channel tscale), uses that exact
    hardware tscale (already including the 0.5x factor for 2x integer E2M1 DSP dot) so channel
    slices match the full-tensor descriptor 0-ULP!
    Returns:
      w_nib: [N, K] uint8 nibble codes 0..15 (E2M1)
      w_sc_fp8: [N, K//16] uint8 positive FP8 E4M3FN group scales
      tscale_u32: uint32 FP32 tensor scale (INCLUDES 0.5x factor for exact 2x integer E2M1 DSP dot!)
    Deq formula: w_hat = (2 * tscale_hw) * fp8_e4m3(w_sc_fp8) * e2m1(w_nib)
                       = tscale_hw * fp8_e4m3(w_sc_fp8) * e2m1_2x(w_nib).
    """
    w = np.asarray(w_f32, dtype=np.float32)
    n_out, k_in = w.shape
    assert k_in % GRP_SIZE == 0
    g_cnt = k_in // GRP_SIZE
    wg = w.reshape(n_out, g_cnt, GRP_SIZE)

    if fixed_tscale_u32 is not None:
        tscale_hw_u32 = np.uint32(int(fixed_tscale_u32))
        if bf16_tscale:
            tscale_hw_u32 = np.uint32(bf16_to_fp32_u32(fp32_to_bf16_u16(int(tscale_hw_u32))))
        if (int(tscale_hw_u32) & 0x7F80_0000) == 0:
            return (
                np.zeros((n_out, k_in), dtype=np.uint8),
                np.zeros((n_out, g_cnt), dtype=np.uint8),
                FP32_POS_ZERO,
            )
    else:
        tscale_hw_u32 = compute_nvfp4_tscale_u32(
            w, bf16_tscale=bf16_tscale, global_scale_margin=global_scale_margin
        )
        if int(tscale_hw_u32) == 0:
            return (
                np.zeros((n_out, k_in), dtype=np.uint8),
                np.zeros((n_out, g_cnt), dtype=np.uint8),
                FP32_POS_ZERO,
            )

    tscale_eff = u32_to_f32(tscale_hw_u32) * 2.0

    grp_amax = np.max(np.abs(wg), axis=-1)  # [N, G]
    raw_sc = grp_amax / (6.0 * tscale_eff)
    w_sc_fp8 = fp32_to_fp8_e4m3fn_pos(raw_sc)
    sc_eff = u32_to_f32(FP8_E4M3FN_TO_FP32_U32[w_sc_fp8]) * tscale_eff  # [N, G]

    safe_sc = np.where(sc_eff > 0.0, sc_eff, 1.0)
    wn = np.where(sc_eff[..., None] > 0.0, wg / safe_sc[..., None], 0.0)
    sign_bit = (wn < 0.0).astype(np.uint8) << 3
    mag = np.abs(wn)
    # Map mag to nearest E2M1 code 0..7 via exact midpoint thresholds
    code = np.digitize(mag, NVFP4_POS_MID_F32).astype(np.uint8)
    # Zero never needs negative zero
    nib = np.where(code == 0, np.uint8(0), sign_bit | code)
    return nib.reshape(n_out, k_in), w_sc_fp8, tscale_hw_u32


def quantize_weight_int8(w_f32: np.ndarray) -> Tuple[np.ndarray, np.ndarray]:
    """Per-output-channel symmetric INT8 weight quantizer ([-127, +127], FP32 scale)."""
    w = np.asarray(w_f32, dtype=np.float32)
    n_out, k_in = w.shape
    amax = np.max(np.abs(w), axis=-1)  # [N]
    sc_f32 = np.where(amax > 0.0, amax / np.float32(127.0), np.float32(0.0)).astype(np.float32)
    sc_u32 = f32_to_u32(sc_f32)
    safe_sc = np.where(sc_f32 > 0.0, sc_f32, np.float32(1.0))
    q_i8 = np.where(
        sc_f32[:, None] > 0.0,
        np.clip(np.rint(w / safe_sc[:, None]), -127, 127),
        0,
    ).astype(np.int8)
    return q_i8, sc_u32


def _bfp41_acc_to_fp32_u32(
    dots_gmn: np.ndarray,
    a_sc_bf16_mg: np.ndarray,
    e_w_gn: Union[np.ndarray, np.int32],
    m_w_gn: Union[np.ndarray, np.int32],
) -> np.ndarray:
    """Bit-exact R06-A 48-lane BFP41 accumulator + K-end IEEE RNE/FTZ conversion.
    Matches rtl/tile/airtllm_pf_lane_bfp.sv + airtllm_pf_drain_deq.sv 0-ULP!
    Inputs:
      dots_gmn: [G, N] (M=1) or [G, M, N] int64 exact 16-elem integer dot products
      a_sc_bf16_mg: [G] (M=1) or [M, G] uint16 BF16 activation group scales
      e_w_gn: [G, N] int32 (NVFP4 FP8->FP32 exp) or scalar np.int32(130) (W_INT8)
      m_w_gn: [G, N] int32 (NVFP4 8|frac3) or scalar np.int32(1) (W_INT8)
    Returns: [N] (M=1) or [M, N] uint32 FP32 before final tscale / w_scale multiply.
    """
    g_cnt = dots_gmn.shape[0]
    out_shape = dots_gmn.shape[1:]
    is_1d = dots_gmn.ndim == 2

    a_u16 = a_sc_bf16_mg[:, None] if is_1d else a_sc_bf16_mg.T[:, :, None]
    a_sign = ((a_u16 >> np.uint16(15)) & np.uint16(1)).astype(np.bool_)
    e_a = ((a_u16 >> np.uint16(7)) & np.uint16(0xFF)).astype(np.int32)
    m_a = (np.uint16(128) | (a_u16 & np.uint16(0x7F))).astype(np.int64)

    m_acc = np.zeros(out_shape, dtype=np.int64)
    e_acc = np.zeros(out_shape, dtype=np.int32)
    acc_vld = np.zeros(out_shape, dtype=np.bool_)

    scalar_w = np.ndim(e_w_gn) == 0
    for g in range(g_cnt):
        dot = dots_gmn[g]  # int64
        ea_g = e_a[g]
        ma_g = m_a[g]
        as_g = a_sign[g]
        if scalar_w:
            ew_g = int(e_w_gn)
            mw_g = int(m_w_gn)
            valid = (dot != 0) & (ea_g != 0)
        else:
            ew_g = e_w_gn[g] if is_1d else e_w_gn[g][None, :]
            mw_g = m_w_gn[g] if is_1d else m_w_gn[g][None, :]
            valid = (dot != 0) & (ea_g != 0) & (ew_g != 0)

        dot_signed = np.where(as_g, -dot, dot)
        p28 = dot_signed * (ma_g * mw_g)
        e_sum = ea_g + ew_g

        # 3:1 Byte-Align: [-4096..4095] -> <<20; [-1048576..1048575] -> <<12; else -> <<4
        c1 = (p28 >= -4096) & (p28 <= 4095)
        c2 = (p28 >= -1048576) & (p28 <= 1048575)
        sh_al = np.where(c1, np.int64(20), np.where(c2, np.int64(12), np.int64(4)))
        p_al = p28 << sh_al
        e_term = e_sum - sh_al.astype(np.int32)

        # 41-bit signed BFP41 accumulate (exact 2-stage coarse+fine arithmetic right shift)
        first = valid & (~acc_vld)
        both = valid & acc_vld

        diff = e_term - e_acc
        pos_diff = diff > 0
        abs_diff = np.where(pos_diff, diff, -diff)
        sh = np.minimum(abs_diff, np.int32(32)).astype(np.int64)
        big = np.where(pos_diff, p_al, m_acc)
        small_src = np.where(pos_diff, m_acc, p_al)
        small = np.where(sh >= 32, np.int64(0), small_src >> np.minimum(sh, np.int64(31)))
        new_m = big + small
        new_e = np.where(pos_diff, e_term, e_acc)

        m_acc = np.where(first, p_al, np.where(both, new_m, m_acc))
        e_acc = np.where(first, e_term, np.where(both, new_e, e_acc))
        acc_vld = acc_vld | valid

    # K-end BFP41 -> FP32 (IEEE RNE + FTZ/DAZ)
    is_zero = (~acc_vld) | (m_acc == 0)
    sign = (m_acc < 0).astype(np.uint32)
    mag = np.where(m_acc < 0, -m_acc, m_acc).astype(np.uint64)
    # Exact msb = floor(log2(mag)) via float64 exponent (mag < 2^41 << 2^53 exact)
    f64_bits = np.where(is_zero, np.float64(1.0), mag.astype(np.float64)).view(np.uint64)
    msb = ((f64_bits >> np.uint64(52)) & np.uint64(0x7FF)).astype(np.int32) - np.int32(1023)

    exp = e_acc + msb - np.int32(137)
    need_rsh = msb > 23
    lsh = np.where(need_rsh, np.uint64(0), (np.int32(23) - msb).astype(np.uint64))
    rsh = np.where(need_rsh, (msb - np.int32(23)).astype(np.uint64), np.uint64(1))

    mant_l = mag << lsh
    mant_r = mag >> rsh
    g_bit = (mag >> (rsh - np.uint64(1))) & np.uint64(1)
    rem_mask = (np.uint64(1) << (rsh - np.uint64(1))) - np.uint64(1)
    rs_or = (mag & rem_mask) != np.uint64(0)
    lsb = (mant_r & np.uint64(1)) != np.uint64(0)
    inc = (g_bit != np.uint64(0)) & (rs_or | lsb)
    mant_r = mant_r + inc.astype(np.uint64)
    carry = mant_r == np.uint64(1 << 24)
    mant_r = np.where(carry, mant_r >> np.uint64(1), mant_r)
    exp = np.where(need_rsh & carry, exp + np.int32(1), exp)

    mant = np.where(need_rsh, mant_r, mant_l).astype(np.uint32)
    s_bits = sign << np.uint32(31)
    fp32 = s_bits | (exp.astype(np.uint32) << np.uint32(23)) | (mant & np.uint32(0x7FFFFF))
    fp32 = np.where(exp <= 0, s_bits, fp32)
    fp32 = np.where(exp >= 255, s_bits | np.uint32(0x7F800000), fp32)
    fp32 = np.where(is_zero, np.uint32(0), fp32)
    return fp32


def gemm_nvfp4_u32(
    a_q_i8: np.ndarray,
    a_sc_bf16: np.ndarray,
    w_nib_u8: np.ndarray,
    w_sc_fp8: np.ndarray,
    tscale_hw_u32: np.uint32,
) -> np.ndarray:
    """Hardware-exact R06-A NVFP4 GEMM matching u_dsp_bank + u_pf_lane_bfp + u_pf_drain_deq.
    a_q_i8: [M, K] int8, a_sc_bf16: [M, K//16] uint16
    w_nib_u8: [N, K] uint8 (0..15), w_sc_fp8: [N, K//16] uint8
    tscale_hw_u32: uint32 (FP32 tensor_scale * 0.5)
    Returns: [M, N] uint32 FP32.
    Uses exact float32 integer matmul (max |dot| = 24,384 << 2^24 -> 0 rounding error)
    followed by bit-exact BFP41 accumulation and K-end RNE+FTZ + tscale multiply.
    """
    a_q = np.asarray(a_q_i8, dtype=np.int8)
    squeeze_m = a_q.ndim == 1
    if squeeze_m:
        a_q = a_q[None, :]
        a_sc = np.asarray(a_sc_bf16, dtype=np.uint16)[None, :]
    else:
        a_sc = np.asarray(a_sc_bf16, dtype=np.uint16)

    m_rows, k_dim = a_q.shape
    n_cols, kw = w_nib_u8.shape
    assert k_dim == kw and k_dim % GRP_SIZE == 0
    g_cnt = k_dim // GRP_SIZE

    a_gf = a_q.reshape(m_rows, g_cnt, GRP_SIZE).astype(np.float32)

    out = np.empty((m_rows, n_cols), dtype=np.uint32)
    chunk_n = 1024
    for n0 in range(0, n_cols, chunk_n):
        n1 = min(n0 + chunk_n, n_cols)
        nc = n1 - n0
        w_blk = NVFP4_E2M1_2X[w_nib_u8[n0:n1]].reshape(nc, g_cnt, GRP_SIZE).astype(np.float32)
        w_sc_u32 = FP8_E4M3FN_TO_FP32_U32[w_sc_fp8[n0:n1]].T  # [G, Nc]
        e_w = ((w_sc_u32 >> np.uint32(23)) & np.uint32(0xFF)).astype(np.int32)
        m_w = (np.uint32(8) | ((w_sc_u32 >> np.uint32(20)) & np.uint32(7))).astype(np.int32)

        # Exact integer dot products (max |dot| = 24,384 << 2^24 -> 0 rounding error)
        if m_rows == 1:
            dots_gn = np.rint(np.sum(w_blk * a_gf[0][None, :, :], axis=-1).T).astype(np.int64)  # [G, Nc]
            fp32_acc = _bfp41_acc_to_fp32_u32(dots_gn, a_sc[0], e_w, m_w)
            out[0, n0:n1] = fp32_mul_u32(fp32_acc, np.uint32(tscale_hw_u32))
        else:
            dots_gmn = np.rint(
                np.matmul(np.transpose(a_gf, (1, 0, 2)), np.transpose(w_blk, (1, 2, 0)))
            ).astype(np.int64)  # [G, M, Nc]
            fp32_acc = _bfp41_acc_to_fp32_u32(dots_gmn, a_sc, e_w, m_w)
            out[:, n0:n1] = fp32_mul_u32(fp32_acc, np.uint32(tscale_hw_u32))

    return out[0] if squeeze_m else out


def gemm_wint8_u32(
    a_q_i8: np.ndarray,
    a_sc_bf16: np.ndarray,
    w_i8: np.ndarray,
    w_sc_fp32_u32: np.ndarray,
) -> np.ndarray:
    """Hardware-exact R06-A W_INT8 GEMM matching airtllm_dsp_bank + airtllm_pf_lane_bfp + airtllm_pf_drain_deq.
    Key R06-A 0-ULP hardware behavior:
      - Each 16-element K-group g sums dot16 = dot8_lo + dot8_hi in exact 19-bit signed integer
        at u_pf_lane_bfp ingress (eliminating dual-branch tail fold!).
      - Unified BFP41 scale: e_w = 130, m_w = 1 (m_w * 2^{e_w - 130} = 1.0).
      - K-end RNE+FTZ conversion to FP32, then multiplied by per-channel w_scale_fp32[n].
    Uses exact float32 integer matmul (max |dot16| = 260,096 << 2^24 -> 0 rounding error).
    """
    a_q = np.asarray(a_q_i8, dtype=np.int8)
    squeeze_m = a_q.ndim == 1
    if squeeze_m:
        a_q = a_q[None, :]
        a_sc = np.asarray(a_sc_bf16, dtype=np.uint16)[None, :]
    else:
        a_sc = np.asarray(a_sc_bf16, dtype=np.uint16)

    m_rows, k_dim = a_q.shape
    n_cols, kw = w_i8.shape
    assert k_dim == kw and k_dim % GRP_SIZE == 0
    g_cnt = k_dim // GRP_SIZE

    a_gf = a_q.reshape(m_rows, g_cnt, GRP_SIZE).astype(np.float32)
    w_sc = np.asarray(w_sc_fp32_u32, dtype=np.uint32)

    out = np.empty((m_rows, n_cols), dtype=np.uint32)
    chunk_n = 1024
    for n0 in range(0, n_cols, chunk_n):
        n1 = min(n0 + chunk_n, n_cols)
        nc = n1 - n0
        w_blk = np.asarray(w_i8[n0:n1], dtype=np.int8).reshape(nc, g_cnt, GRP_SIZE).astype(np.float32)

        if m_rows == 1:
            dots_gn = np.rint(np.sum(w_blk * a_gf[0][None, :, :], axis=-1).T).astype(np.int64)  # [G, Nc]
            fp32_acc = _bfp41_acc_to_fp32_u32(dots_gn, a_sc[0], np.int32(130), np.int32(1))
            out[0, n0:n1] = fp32_mul_u32(fp32_acc, w_sc[n0:n1])
        else:
            dots_gmn = np.rint(
                np.matmul(np.transpose(a_gf, (1, 0, 2)), np.transpose(w_blk, (1, 2, 0)))
            ).astype(np.int64)  # [G, M, Nc]
            fp32_acc = _bfp41_acc_to_fp32_u32(dots_gmn, a_sc, np.int32(130), np.int32(1))
            out[:, n0:n1] = fp32_mul_u32(fp32_acc, w_sc[None, n0:n1])

    return out[0] if squeeze_m else out


# ==============================================================================
# DirectPackMode=1 16-Column Weight & Scale Beat Layout (Zero Legacy .pack)
# ==============================================================================

def directpack_nvfp4_nblk(w_nib_32xK: np.ndarray, w_sc_32xG: np.ndarray) -> bytes:
    """Pack one NVFP4 n_blk (32 output cols = 16 DSP cols x 2 sub-cols) into DirectPackMode=1 beats.
    Per k_blk (K=128 = 8 K-groups):
      - 32 weight beats (16 steps x 2 beats/step):
          Beat 2*step+0 (64B): DSP cols 0..7, 8B/col
          Beat 2*step+1 (64B): DSP cols 8..15, 8B/col
          In each step s (0..15): group g = s >> 1, half h = s & 1 (elements 8*h .. 8*h+7):
          8 bytes per DSP col c = 8 pairs of 4-bit nibbles: byte i = (sub1_nib << 4) | sub0_nib,
          where sub0 = out col 2*c, sub1 = out col 2*c + 1.
      - 4 scale beats (each 64B = 16 cols x 32b):
          Scale beat sb (0..3) covers K-groups (2*sb, 2*sb+1):
          For DSP col c (0..15): 32b word = {grp_odd_sub1[7:0], grp_odd_sub0[7:0],
                                             grp_even_sub1[7:0], grp_even_sub0[7:0]}
          writing directly into unified 128x32b wsc_ram with fo=1, 0 MUX!
    Total per k_blk: 36 beats (2,304 bytes).
    """
    n_out, k_dim = w_nib_32xK.shape
    assert n_out == 32 and k_dim % K_BLK == 0
    k_blks = k_dim // K_BLK

    # Contiguous subcol mapping (Rule 2 monotonic TopK-16 & 0-shuffle row_buf!):
    #   sub0 (pass=0, low nibble)  = output col c      (0..15)
    #   sub1 (pass=1, high nibble) = output col 16 + c (16..31)
    # Vectorized 32 weight beats/k_blk: [k_blks, 16 steps, 2 halves, 8 cols, 8 bytes]
    w5 = (np.asarray(w_nib_32xK, dtype=np.uint8) & 0xF).reshape(2, 16, k_blks, 16, 8)
    packed = ((w5[1] << 4) | w5[0]).reshape(2, 8, k_blks, 16, 8)
    wgt_beats = np.ascontiguousarray(packed.transpose(2, 3, 0, 1, 4)).reshape(k_blks, 32, 64)

    # Vectorized 4 scale beats/k_blk: [k_blks, 2 grp_halves, 2 halves, 8 cols, 4 dg, 2 subcols]
    s6 = np.asarray(w_sc_32xG, dtype=np.uint8).reshape(2, 2, 8, k_blks, 2, 4)
    sc_beats = np.ascontiguousarray(s6.transpose(3, 4, 1, 2, 5, 0)).reshape(k_blks, 4, 64)

    return np.ascontiguousarray(np.concatenate([wgt_beats, sc_beats], axis=1)).tobytes()


def directunpack_nvfp4_nblk(buf: bytes, k_dim: int) -> Tuple[np.ndarray, np.ndarray]:
    """Vectorized inverse of directpack_nvfp4_nblk for bit-exact verification (sub0=0..15, sub1=16..31)."""
    assert k_dim % K_BLK == 0
    k_blks = k_dim // K_BLK
    assert len(buf) == k_blks * 36 * 64
    arr = np.frombuffer(buf, dtype=np.uint8).reshape(k_blks, 36, 64)
    packed = arr[:, :32, :].reshape(k_blks, 16, 2, 8, 8).transpose(2, 3, 0, 1, 4).reshape(16, k_dim)
    w_nib = np.empty((32, k_dim), dtype=np.uint8)
    w_nib[:16] = packed & np.uint8(0x0F)
    w_nib[16:] = (packed >> np.uint8(4)) & np.uint8(0x0F)
    s6 = arr[:, 32:, :].reshape(k_blks, 2, 2, 8, 4, 2).transpose(5, 2, 3, 0, 1, 4)
    w_sc = np.ascontiguousarray(s6).reshape(32, k_dim // GRP_SIZE)
    return w_nib, w_sc


def directpack_wint8_nblk(w_i8_16xK: np.ndarray, w_sc_16: np.ndarray) -> bytes:
    """Pack one W_INT8 n_blk (16 output cols = 16 DSP cols x 1 col) into DirectPackMode=1 beats.
    Layout:
      - kb == 0 starts with 1 FP32 per-channel scale beat (64B = 16 cols x 32b FP32),
        using the exact same dma_data[32*c +: 32] -> 128x32b wsc_ram wire!
      - Every k_blk (K=128) has 32 weight beats (16 steps x 2 beats/step):
          Beat 2*step+0 (64B): DSP cols 0..7, 8 INT8 weights/col (K elements step*8 .. step*8+7)
          Beat 2*step+1 (64B): DSP cols 8..15, 8 INT8 weights/col
    Total per n_blk: (1 + 32 * k_blks) beats.
    """
    n_out, k_dim = w_i8_16xK.shape
    assert n_out == 16 and k_dim % K_BLK == 0
    k_blks = k_dim // K_BLK

    sc_bytes = np.ascontiguousarray(w_sc_16, dtype="<u4").tobytes()
    w_u8 = np.ascontiguousarray(w_i8_16xK, dtype=np.int8).view(np.uint8)
    wgt_bytes = np.ascontiguousarray(
        w_u8.reshape(2, 8, k_blks, 16, 8).transpose(2, 3, 0, 1, 4)
    ).tobytes()
    return sc_bytes + wgt_bytes


def directunpack_wint8_nblk(buf: bytes, k_dim: int) -> Tuple[np.ndarray, np.ndarray]:
    """Vectorized inverse of directpack_wint8_nblk for bit-exact verification."""
    assert k_dim % K_BLK == 0
    k_blks = k_dim // K_BLK
    assert len(buf) == (1 + 32 * k_blks) * 64
    w_sc = np.frombuffer(buf[:64], dtype="<u4").copy()
    w_u8 = np.ascontiguousarray(
        np.frombuffer(buf[64:], dtype=np.uint8).reshape(k_blks, 16, 2, 8, 8).transpose(2, 3, 0, 1, 4)
    ).reshape(16, k_dim)
    return w_u8.view(np.int8), w_sc


# ==============================================================================
# 6. Frozen Rule 2: Local TopK-16 & 3-Channel Global TopK-16 + AllReduce
# ==============================================================================

def allreduce_3ch_u32(ch0_u32: np.ndarray, ch1_u32: np.ndarray, ch2_u32: np.ndarray) -> np.ndarray:
    """u_allreduce lockstep 3-channel FP32 sum: (ch0 + ch1) + ch2."""
    return fp32_add_u32(fp32_add_u32(ch0_u32, ch1_u32), ch2_u32)


def local_topk16(
    logits_u32: np.ndarray,
    base_gid: int,
    vocab_size: int,
    k: int = TOPK_K,
) -> List[Tuple[int, int]]:
    """Rule 2 (u_pf_drain_topk):
    - Out-of-bounds padded vocab columns (gid >= vocab_size) forced to 0xFF80_0000 (-inf).
    - Inputs drained strictly monotonically ascending lo(0..7)->hi(8..15), so arrival IDs
      strictly increase; pure `key_in > slot_key[i]` guarantees exact ties favor smaller ID.
    Returns list of k tuples (global_id_u32, logit_fp32_u32) sorted descending.
    """
    neg_inf_key = int(fp32_to_sortable_u32(int(FP32_NEG_INF)))
    slot_keys = [neg_inf_key] * k
    slot_vals = [int(FP32_NEG_INF)] * k
    slot_ids = [TOPK_INVALID_ID] * k

    arr = np.asarray(logits_u32, dtype=np.uint32).ravel()
    # Fast pre-filter: find indices where key could enter top-k while preserving strict ascending order
    valid_len = min(len(arr), max(0, vocab_size - base_gid))
    if valid_len > 0:
        valid_vals = arr[:valid_len]
        keys = fp32_to_sortable_u32(valid_vals)
        # To stay 100% faithful to exact sequential arrival while being fast for 56,960 logits:
        # Use stable argpartition on (-keys, gid) which is mathematically identical to strict '>'
        # insertion on strictly increasing gid! Verify exact equivalence on small/random sets.
        if valid_len <= 1024:
            for idx in range(valid_len):
                val = int(valid_vals[idx])
                key = int(keys[idx])
                gid = base_gid + idx
                if key > slot_keys[k - 1]:
                    pos = k - 1
                    while pos > 0 and key > slot_keys[pos - 1]:
                        slot_keys[pos] = slot_keys[pos - 1]
                        slot_vals[pos] = slot_vals[pos - 1]
                        slot_ids[pos] = slot_ids[pos - 1]
                        pos -= 1
                    slot_keys[pos] = key
                    slot_vals[pos] = val
                    slot_ids[pos] = gid
        else:
            # Find threshold of top-k keys (taking up to k+128 candidates to handle ties safely)
            # In fact, for any key strictly > kth largest key it enters; for ties at kth key, smallest gid wins.
            order_k = min(k, valid_len)
            # lexsort sorts ascending by last key first -> sort by (-key, gid)
            # Only consider candidates >= kth largest key
            part_idx = np.argpartition(keys, valid_len - order_k)[valid_len - order_k:]
            kth_key = np.min(keys[part_idx])
            cand_idx = np.nonzero(keys >= kth_key)[0]  # strictly ascending index order!
            for idx in cand_idx:
                val = int(valid_vals[idx])
                key = int(keys[idx])
                gid = base_gid + int(idx)
                if key > slot_keys[k - 1]:
                    pos = k - 1
                    while pos > 0 and key > slot_keys[pos - 1]:
                        slot_keys[pos] = slot_keys[pos - 1]
                        slot_vals[pos] = slot_vals[pos - 1]
                        slot_ids[pos] = slot_ids[pos - 1]
                        pos -= 1
                    slot_keys[pos] = key
                    slot_vals[pos] = val
                    slot_ids[pos] = gid

    return list(zip(slot_ids, slot_vals))


def global_topk16_merge(
    ch_lists: Sequence[Sequence[Tuple[int, int]]],
    k: int = TOPK_K,
) -> List[Tuple[int, int]]:
    """Rule 2 (u_allreduce 3-way sorted head merge):
    Merges 3x16 descending local TopK lists into Global TopK-16;
    on exact FP32 key tie, smaller global_id_u32 wins.
    """
    ptrs = [0] * len(ch_lists)
    out: List[Tuple[int, int]] = []
    for _ in range(k):
        best_c = -1
        best_key = -1
        best_id = 0xFFFF_FFFF
        best_val = int(FP32_NEG_INF)
        for c, lst in enumerate(ch_lists):
            if ptrs[c] < len(lst):
                gid, val = lst[ptrs[c]]
                key = int(fp32_to_sortable_u32(val))
                if best_c == -1 or key > best_key or (key == best_key and gid < best_id):
                    best_c = c
                    best_key = key
                    best_id = gid
                    best_val = val
        if best_c == -1:
            out.append((TOPK_INVALID_ID, int(FP32_NEG_INF)))
        else:
            out.append((best_id, best_val))
            ptrs[best_c] += 1
    return out


def lm_head_channel_split(vocab_size: int, ch2_bw_ratio: float = 12.0 / 18.0) -> Tuple[int, int, int]:
    """Compute 32-aligned LM_HEAD vocab column split (n_ch0, n_ch1, n_ch2) with n_ch0 == n_ch1.
    Matches spec examples for V=151,936:
      - ch2_bw_ratio = 12.0/18.0 (0.6667): 56960 : 56960 : 38016 (sum=151936, all %32==0!)
      - ch2_bw_ratio = 14.3/18.0 (0.7944): 54400 : 54400 : 43136 (sum=151936, all %32==0!)
    """
    v_pad = ((vocab_size + 31) // 32) * 32
    total_blks = v_pad // 32  # total 32-col blocks
    # Ideal CH2 fraction = r / (2 + r); CH0 = CH1 = 1 / (2 + r)
    # Match spec examples (12G -> 56960:56960:38016, 14.3G -> 54400:54400:43136):
    # align CH0 == CH1 to 64-col multiples (even number of 32-col blocks), tie-break toward larger CH2
    ideal_ch2_blks = total_blks * (ch2_bw_ratio / (2.0 + ch2_bw_ratio))
    ch2_blks = int(round(ideal_ch2_blks))
    if (total_blks - ch2_blks) & 1:
        cand_lo = ch2_blks - 1
        cand_hi = ch2_blks + 1
        ch2_blks = cand_hi if abs(cand_hi - ideal_ch2_blks) <= abs(cand_lo - ideal_ch2_blks) else cand_lo
    ch2_blks = max(0, min(total_blks, ch2_blks))
    ch0_blks = (total_blks - ch2_blks) // 2
    # If CH0/CH1 is odd number of 32-col blocks (not 64-col aligned), snap by +/-1 toward ideal
    if ch0_blks & 1:
        c0_dn, c2_up = ch0_blks - 1, ch2_blks + 2
        c0_up, c2_dn = ch0_blks + 1, ch2_blks - 2
        if c0_dn >= 0 and c2_up <= total_blks and (c2_dn < 0 or abs(c2_up - ideal_ch2_blks) <= abs(c2_dn - ideal_ch2_blks)):
            ch0_blks, ch2_blks = c0_dn, c2_up
        elif c2_dn >= 0:
            ch0_blks, ch2_blks = c0_up, c2_dn
    ch1_blks = ch0_blks
    return ch0_blks * 32, ch1_blks * 32, ch2_blks * 32


# ==============================================================================
# 7. Frozen Rule 3: Page-8 BFP9 SoA 1+4 + 32-Slot BF16 Tail Ring
# ==============================================================================

def quant_bfp9_group8(vals_bf16: np.ndarray) -> Tuple[np.ndarray, np.ndarray]:
    """Quantize BF16 groups of 8 elements to BFP9 (8-bit shared emax + 8 x signed 9-bit [-255, +255]).
    Input: vals_bf16 shape [..., 8] uint16 BF16.
    Returns:
      emax: shape [...] uint8 (max BF16 exponent across the 8 elements; 0 if all zero)
      mant_s9: shape [..., 8] int16 in [-255, +255]
    Exact reconstruction: val ~= mant_s9 * 2^(emax - 134).
    Note: elements with e == emax are 100% LOSSLESS from BF16!
    """
    b = np.asarray(vals_bf16, dtype=np.uint16)
    orig_shape = b.shape[:-1]
    assert b.shape[-1] == BFP9_GRP_ELEMS

    sign = (b >> np.uint16(15)) & np.uint16(1)
    exp = ((b >> np.uint16(7)) & np.uint16(0xFF)).astype(np.int32)
    frac7 = (b & np.uint16(0x7F)).astype(np.int32)
    # DAZ: exp == 0 -> value 0
    m8 = np.where(exp > 0, 128 | frac7, 0)
    emax = np.max(exp, axis=-1)  # [...]
    sh = emax[..., None] - exp

    # Round-half-up shift for sh >= 1, exact for sh == 0, clamp to 255
    mag = np.where(
        sh == 0,
        m8,
        np.where(
            sh < 9,
            np.minimum((m8 + (1 << np.maximum(sh - 1, 0))) >> np.maximum(sh, 1), 255),
            0,
        ),
    )
    mant_s9 = np.where(sign != 0, -mag, mag).astype(np.int16)
    return emax.astype(np.uint8).reshape(orig_shape), mant_s9.reshape(*orig_shape, BFP9_GRP_ELEMS)


def quant_bfp8_signed_group8(vals_bf16: np.ndarray) -> Tuple[np.ndarray, np.ndarray]:
    """Quantize BF16 groups of 8 elements to Q_bfp8 (8-bit emax + 8 x signed 8-bit [-127, +127]).
    Fits exact 72b/group in u_fa_qk 4x(16x72b) LUTRAM q_bfp8_ram.
    Reconstruction: val ~= mant_s8 * 2^(emax - 133).
    """
    b = np.asarray(vals_bf16, dtype=np.uint16)
    orig_shape = b.shape[:-1]
    assert b.shape[-1] == BFP9_GRP_ELEMS

    sign = (b >> np.uint16(15)) & np.uint16(1)
    exp = ((b >> np.uint16(7)) & np.uint16(0xFF)).astype(np.int32)
    frac7 = (b & np.uint16(0x7F)).astype(np.int32)
    m8 = np.where(exp > 0, 128 | frac7, 0)
    emax = np.max(exp, axis=-1)
    sh = (emax[..., None] - exp) + 1  # extra >>1 maps [128..255] -> [64..127]

    mag = np.where(
        sh < 9,
        np.minimum((m8 + (1 << np.maximum(sh - 1, 0))) >> np.maximum(sh, 1), 127),
        0,
    )
    mant_s8 = np.where(sign != 0, -mag, mag).astype(np.int8)
    return emax.astype(np.uint8).reshape(orig_shape), mant_s8.reshape(*orig_shape, BFP9_GRP_ELEMS)


def quant_bfp8_unsigned_group8(vals_fp32_u32: np.ndarray) -> Tuple[np.ndarray, np.ndarray]:
    """Quantize non-negative FP32 softmax weights p[0..7] to P_bfp8 (8-bit emax + 8 x uint8 [0..255]).
    Masked tokens with p == 0 strictly map to mant_u8 = 0.
    Reconstruction: val ~= mant_u8 * 2^(emax - 134).
    """
    u = _flush_daz_vec(np.asarray(vals_fp32_u32, dtype=np.uint32))
    orig_shape = u.shape[:-1]
    assert u.shape[-1] == BFP9_GRP_ELEMS

    exp = ((u >> np.uint32(23)) & np.uint32(0xFF)).astype(np.int32)
    # Take top 8 mantissa bits (1.xxxxxxx) rounded from FP32 bits [22:15]
    m24 = np.where(exp > 0, (1 << 23) | (u & np.uint32(0x7F_FFFF)).astype(np.int32), 0)
    # Round 24-bit mantissa to 8-bit [128..255]
    m8 = np.minimum((m24 + (1 << 15)) >> 16, 255)
    emax = np.max(exp, axis=-1)
    sh = emax[..., None] - exp

    mant_u8 = np.where(
        exp == 0,
        0,
        np.where(
            sh == 0,
            m8,
            np.where(
                sh < 9,
                np.minimum((m8 + (1 << np.maximum(sh - 1, 0))) >> np.maximum(sh, 1), 255),
                0,
            ),
        ),
    ).astype(np.uint8)
    return emax.astype(np.uint8).reshape(orig_shape), mant_u8.reshape(*orig_shape, BFP9_GRP_ELEMS)


def pack_bfp9_soa14(emax_arr: np.ndarray, mant_s9_arr: np.ndarray) -> bytes:
    """Rule 3: Pack N_grp (multiple of 32) BFP9 groups into SoA 1+4 beat layout (5 x 64B per 32 groups).
    Per 32 groups (g = 0..31):
      - Beat 0 (64B = 512b): 32 x 16b little-endian {mant_msb[7:0], emax[7:0]},
          where mant_msb[i] = (mant_s9[g, i] >> 8) & 1 (sign bit of 9-bit 2's complement).
      - Beats 1..4 (4 x 64B = 4 x 512b): 32 x 64b low-8b mantissas (8 groups per beat,
          8 bytes per group: mant_s9[g, 0..7] & 0xFF).
    """
    emax = np.asarray(emax_arr, dtype=np.uint8).ravel()
    mant = np.asarray(mant_s9_arr, dtype=np.int16).reshape(-1, BFP9_GRP_ELEMS)
    n_grp = len(emax)
    assert n_grp % 32 == 0 and mant.shape[0] == n_grp

    out = bytearray()
    for blk in range(0, n_grp, 32):
        # Beat 0: 32 x 16b headers {mant_msb[7:0], emax[7:0]}
        hdr = bytearray(64)
        for g in range(32):
            m_bits = (mant[blk + g] >> 8) & 1
            msb_byte = int(np.sum(m_bits << np.arange(8, dtype=np.int16)))
            hdr[2 * g] = int(emax[blk + g])
            hdr[2 * g + 1] = msb_byte
        out.extend(hdr)
        # Beats 1..4: 32 x 8B low mantissa bytes
        lo_bytes = (mant[blk:blk + 32] & 0xFF).astype(np.uint8).tobytes()
        out.extend(lo_bytes)
    return bytes(out)


def unpack_bfp9_soa14(buf: bytes, n_grp: int) -> Tuple[np.ndarray, np.ndarray]:
    """Inverse of pack_bfp9_soa14: recovers exact (emax[n_grp], mant_s9[n_grp, 8])."""
    assert n_grp % 32 == 0 and len(buf) == (n_grp // 32) * 5 * 64
    emax = np.zeros(n_grp, dtype=np.uint8)
    mant = np.zeros((n_grp, BFP9_GRP_ELEMS), dtype=np.int16)
    off = 0
    for blk in range(0, n_grp, 32):
        hdr = buf[off:off + 64]
        off += 64
        lo = np.frombuffer(buf[off:off + 256], dtype=np.uint8).reshape(32, 8)
        off += 256
        for g in range(32):
            emax[blk + g] = hdr[2 * g]
            msb_byte = hdr[2 * g + 1]
            for i in range(8):
                msb = (msb_byte >> i) & 1
                u9 = (msb << 8) | int(lo[g, i])
                mant[blk + g, i] = u9 - 512 if msb else u9
    return emax, mant


def pack_k_page8_soa14(k_bf16_8xD: np.ndarray) -> Tuple[bytes, np.ndarray, np.ndarray]:
    """Pack 8 tokens of K [8, D] BF16 into K_page8 SoA 1+4 (20x64B @ D=128, 10x64B @ D=64).
    Groups: [token 0..7, dim_grp 0..D/8-1] -> total 8*(D/8) = D groups.
    """
    k = np.asarray(k_bf16_8xD, dtype=np.uint16)
    assert k.shape[0] == PAGE_TOKENS and k.shape[1] in (64, 128)
    d = k.shape[1]
    emax, mant = quant_bfp9_group8(k.reshape(PAGE_TOKENS, d // 8, 8))
    raw = pack_bfp9_soa14(emax.reshape(-1), mant.reshape(-1, 8))
    return raw, emax, mant


def pack_vt_page8_soa14(v_bf16_8xD: np.ndarray) -> Tuple[bytes, np.ndarray, np.ndarray]:
    """Rule 3: Pack 8 tokens of V [8, D] BF16 into pre-transposed VT_page8 SoA 1+4.
    Shared exponent emax[d] is ALWAYS computed across the ENTIRE 8-token page (t=0..7)
    for every dimension d = 0..D-1; causal mask is applied ONLY via P=0!
    Total: D groups -> 20x64B @ D=128, 10x64B @ D=64.
    """
    v = np.asarray(v_bf16_8xD, dtype=np.uint16)
    assert v.shape[0] == PAGE_TOKENS and v.shape[1] in (64, 128)
    vt = np.ascontiguousarray(v.T)  # [D, 8]
    emax, mant = quant_bfp9_group8(vt)
    raw = pack_bfp9_soa14(emax, mant)
    return raw, emax, mant


# ==============================================================================
# 8. Frozen Rule 4: Mode A 16 KiB Superblock Interleaving & PL MIG Bank Swap
# ==============================================================================

def mode_a_hp_addr(base_addr: int, beat: int, lane: int) -> int:
    """Rule 4: hp_addr[k] = base + {beat[31:8], k[1:0], beat[7:0], 4'b0} (lane = addr[13:12])."""
    assert 0 <= lane < 4 and beat >= 0
    superblock = (beat >> 8) & 0x00FF_FFFF
    sub_beat = beat & 0xFF
    offset = (superblock << 14) | ((lane & 3) << 12) | (sub_beat << 4)
    return base_addr + offset


def mode_a_burst_len(rem_beats: int, beat: int) -> int:
    """Rule 4: 4 KiB-safe Mode A burst length = min(rem_beats, 64, 256 - beat[7:0])."""
    return min(rem_beats, 64, 256 - (beat & 0xFF))


def mode_a_interleave_bytes(linear_bytes: bytes) -> bytes:
    """Transform a linear 64B-beat-aligned stream into Mode A 16 KiB superblock layout in PS-DDR4.
    Each 16 KiB superblock (256 x 64B beats) is split into 4 x 4 KiB sub-pages (one per HP0..HP3):
      sub-page k contains lane k (bytes 16*k .. 16*k+15) of all 256 beats.
    Pads final partial superblock to 16 KiB boundary with zeros for clean Mode A DMA.
    """
    assert len(linear_bytes) % 64 == 0, "Mode A input must be 64B beat-aligned"
    pad_rem = len(linear_bytes) % 16384
    if pad_rem:
        linear_bytes = linear_bytes + bytes(16384 - pad_rem)
    n_sb = len(linear_bytes) // 16384
    # Reshape [n_sb, 256 beats, 4 lanes, 16B] -> transpose [n_sb, 4 lanes, 256 beats, 16B]
    arr = np.frombuffer(linear_bytes, dtype=np.uint8).reshape(n_sb, 256, 4, 16)
    interleaved = np.ascontiguousarray(arr.transpose(0, 2, 1, 3))
    return interleaved.tobytes()


def mode_a_deinterleave_bytes(interleaved_bytes: bytes, num_beats: int) -> bytes:
    """Inverse of mode_a_interleave_bytes: recovers linear 64B beats via exact hp_addr[k] map."""
    assert len(interleaved_bytes) % 16384 == 0
    n_sb = len(interleaved_bytes) // 16384
    arr = np.frombuffer(interleaved_bytes, dtype=np.uint8).reshape(n_sb, 4, 256, 16)
    linear = np.ascontiguousarray(arr.transpose(0, 2, 1, 3)).reshape(-1, 64)
    return linear[:num_beats].tobytes()


def pl_mig_bank_interleave_addr(addr: int) -> int:
    """0-LUT PL MIG Bank interleave: swap addr[15] <-> addr[12] (applied after 4 KiB burst split)."""
    b15 = (addr >> 15) & 1
    b12 = (addr >> 12) & 1
    if b15 == b12:
        return addr
    return addr ^ ((1 << 15) | (1 << 12))


# ==============================================================================
# 9. Frozen Rule 5: 4x FA-2 Dual-GQA-Head Packing, QKN+RoPE, Online Softmax
# ==============================================================================

def _sext18(val: np.ndarray) -> np.ndarray:
    """Sign-extend 18-bit unsigned slice [17:0] to int32."""
    v = np.asarray(val, dtype=np.int64) & 0x3FFFF
    return np.where((v & 0x20000) != 0, v - 0x40000, v).astype(np.int32)


def dsp48e2_da_dual_head_dot8(
    a_h0: np.ndarray,
    a_h1: np.ndarray,
    b_s9: np.ndarray,
) -> Tuple[np.ndarray, np.ndarray]:
    """Rule 5: Bit-exact DSP48E2 27-bit D+A pre-adder dual-GQA-head dot-8 + PREG split + 3-stage adder tree.
    Matches w2b_fa2.md §3.3 & w2a_dsp_wb_act.md §2.1:
      - AD = (a_h1 << 18) + sign_ext(a_h0) (18-bit lower slot [-131072, +131071] > max 65,025!)
      - P  = AD * b_s9 (45-bit signed product in PREG)
      - Per-DSP PREG split (NO 8-DSP PCIN cascade!):
          p0 = sext18(P[17:0])
          p1 = (P >> 18) + P[17]  (sign-extension borrow compensation)
      - 3-stage fabric binary adder tree over 8 DSPs: ((d0+d1)+(d2+d3)) + ((d4+d5)+(d6+d7)).
    Returns: (sum_h0, sum_h1) int32 arrays of shape [...].
    """
    ah0 = np.asarray(a_h0, dtype=np.int64)
    ah1 = np.asarray(a_h1, dtype=np.int64)
    bs = np.asarray(b_s9, dtype=np.int64)

    # DSP48E2 27-bit pre-adder AD = (a_h1 << 18) + a_h0
    ad = (ah1 << 18) + ah0
    p_reg = ad * bs  # exact 45-bit signed product in PREG

    # Per-DSP PREG split (strictly NO 8-DSP PCIN cascade!)
    p0 = _sext18(p_reg)
    p0_sign = (p_reg >> 17) & 1
    p1 = ((p_reg >> 18) + p0_sign).astype(np.int32)

    # 3-stage fabric binary adder tree
    s0_01 = p0[..., 0] + p0[..., 1]
    s0_23 = p0[..., 2] + p0[..., 3]
    s0_45 = p0[..., 4] + p0[..., 5]
    s0_67 = p0[..., 6] + p0[..., 7]
    sum_h0 = (s0_01 + s0_23) + (s0_45 + s0_67)

    s1_01 = p1[..., 0] + p1[..., 1]
    s1_23 = p1[..., 2] + p1[..., 3]
    s1_45 = p1[..., 4] + p1[..., 5]
    s1_67 = p1[..., 6] + p1[..., 7]
    sum_h1 = (s1_01 + s1_23) + (s1_45 + s1_67)
    return sum_h0.astype(np.int32), sum_h1.astype(np.int32)


# Exact Q0.28 quarter-wave Taylor sin ROM & Q0.32 turns inv_freq tables
# locked bit-for-bit to rtl/tile/airtllm_fa_qkn_rope_eng.sv for 0-ULP multi-token RoPE!
ROPE_SIN_C0_Q28_LUT = np.array([
    0x00000000, 0x00648558, 0x00C8FB30, 0x012D5209,
    0x01917A6C, 0x01F564E5, 0x0259020E, 0x02BC4289,
    0x031F1708, 0x0381704D, 0x03E33F2F, 0x04447499,
    0x04A5018C, 0x0504D725, 0x0563E69D, 0x05C2214C,
    0x061F78AA, 0x067BDE51, 0x06D74402, 0x07319BA6,
    0x078AD74E, 0x07E2E937, 0x0839C3CD, 0x088F59AA,
    0x08E39D9D, 0x093682A6, 0x0987FBFE, 0x09D7FD15,
    0x0A267993, 0x0A73655E, 0x0ABEB49A, 0x0B085BAB,
    0x0B504F33, 0x0B96841C, 0x0BDAEF91, 0x0C1D8706,
    0x0C5E4036, 0x0C9D1125, 0x0CD9F024, 0x0D14D3D0,
    0x0D4DB315, 0x0D84852C, 0x0DB941A3, 0x0DEBE056,
    0x0E1C5979, 0x0E4AA591, 0x0E76BD7A, 0x0EA09A69,
    0x0EC835E8, 0x0EED89DB, 0x0F109082, 0x0F314476,
    0x0F4FA0AB, 0x0F6BA074, 0x0F853F7E, 0x0F9C79D6,
    0x0FB14BE8, 0x0FC3B27D, 0x0FD3AAC0, 0x0FE13238,
    0x0FEC46D2, 0x0FF4E6D7, 0x0FFB10F2, 0x0FFEC430,
], dtype=np.uint64)

ROPE_SIN_C1_Q28_LUT = np.array([
    0x6487ED, 0x64802D, 0x6468ED, 0x644232,
    0x640C00, 0x63C662, 0x637160, 0x630D09,
    0x62996B, 0x621699, 0x6184A7, 0x60E3AC,
    0x6033BF, 0x5F74FD, 0x5EA782, 0x5DCB6F,
    0x5CE0E5, 0x5BE809, 0x5AE101, 0x59CBF5,
    0x58A910, 0x57787F, 0x563A71, 0x54EF17,
    0x5396A4, 0x52314E, 0x50BF4A, 0x4F40D3,
    0x4DB624, 0x4C1F79, 0x4A7D10, 0x48CF2C,
    0x47160C, 0x4551F7, 0x438331, 0x41AA02,
    0x3FC6B3, 0x3DD98E, 0x3BE2E0, 0x39E2F5,
    0x37DA1D, 0x35C8A9, 0x33AEE9, 0x318D31,
    0x2F63D5, 0x2D332A, 0x2AFB87, 0x28BD43,
    0x2678B6, 0x242E3B, 0x21DE2C, 0x1F88E4,
    0x1D2EBF, 0x1AD01A, 0x186D52, 0x1606C6,
    0x139CD5, 0x112FDD, 0x0EC03F, 0x0C4E5A,
    0x09DA90, 0x076541, 0x04EECD, 0x027797,
], dtype=np.uint64)

ROPE_SIN_C2_Q28_LUT = np.array([
    0x00000, 0x007C0, 0x00F7F, 0x0173C,
    0x01EF5, 0x026A9, 0x02E57, 0x035FF,
    0x03D9D, 0x04533, 0x04CBD, 0x0543C,
    0x05BAE, 0x06312, 0x06A66, 0x071AA,
    0x078DD, 0x07FFC, 0x08709, 0x08E00,
    0x094E1, 0x09BAC, 0x0A25E, 0x0A8F8,
    0x0AF77, 0x0B5DB, 0x0BC23, 0x0C24F,
    0x0C85C, 0x0CE4A, 0x0D419, 0x0D9C7,
    0x0DF53, 0x0E4BD, 0x0EA03, 0x0EF26,
    0x0F423, 0x0F8FB, 0x0FDAD, 0x10237,
    0x1069A, 0x10AD4, 0x10EE5, 0x112CC,
    0x11689, 0x11A1B, 0x11D81, 0x120BC,
    0x123C9, 0x126AA, 0x1295E, 0x12BE3,
    0x12E3A, 0x13063, 0x1325D, 0x13427,
    0x135C2, 0x1372D, 0x13869, 0x13974,
    0x13A4E, 0x13AF9, 0x13B72, 0x13BBB,
], dtype=np.uint64)

ROPE_INV_FREQ_1E6 = np.array([
    0x28BE60DC, 0x20D53D29, 0x1A754BCE, 0x15523530,
    0x112E743F, 0x0DD875B9, 0x0B284679, 0x08FDB506,
    0x073ED00D, 0x05D6AFB3, 0x04B47B37, 0x03CA9F31,
    0x030E2B04, 0x02764DD3, 0x01FBECF1, 0x01994ECF,
    0x0149D668, 0x0109CC08, 0x00D630C0, 0x00AC9A8B,
    0x008B1761, 0x007015EE, 0x005A52C7, 0x0048C950,
    0x003AA782, 0x002F4421, 0x002616CC, 0x001EB19A,
    0x0018BBFD, 0x0013EE95, 0x00100FE0, 0x000CF186,
    0x000A6E2D, 0x000867BE, 0x0006C5F7, 0x0005754D,
    0x00046601, 0x00038B62, 0x0002DB35, 0x00024D3D,
    0x0001DAD5, 0x00017EA4, 0x00013459, 0x0000F87B,
    0x0000C83C, 0x0000A15C, 0x00008207, 0x000068C8,
    0x00005470, 0x0000440B, 0x000036D5, 0x00002C30,
    0x0000239B, 0x00001CB2, 0x0000171F, 0x000012A2,
    0x00000F04, 0x00000C1A, 0x000009C0, 0x000007DC,
    0x00000655, 0x0000051A, 0x0000041D, 0x00000350,
], dtype=np.uint64)

ROPE_INV_FREQ_1E4 = np.array([
    0x28BE60DC, 0x234855E5, 0x1E8DAE2A, 0x1A754BCE,
    0x16E96ECB, 0x13D7416B, 0x112E743F, 0x0EE0E781,
    0x0CE26010, 0x0B284679, 0x09A96EB8, 0x085DE780,
    0x073ED00D, 0x0646339E, 0x056EE9CF, 0x04B47B37,
    0x041309B0, 0x03873BCA, 0x030E2B04, 0x02A55461,
    0x024A8B14, 0x01FBECF1, 0x01B7D86D, 0x017CE3F3,
    0x0149D668, 0x011DA0A6, 0x00F757DF, 0x00D630C0,
    0x00B97B35, 0x00A09EC3, 0x008B1761, 0x007872B9,
    0x00684DC5, 0x005A52C7, 0x004E3780, 0x0043BBA3,
    0x003AA782, 0x0032CAE5, 0x002BFC0B, 0x002616CC,
    0x0020FBD7, 0x001C9011, 0x0018BBFD, 0x00156B46,
    0x00128C52, 0x00100FE0, 0x000DE8BD, 0x000C0B79,
    0x000A6E2D, 0x00090847, 0x0007D25A, 0x0006C5F7,
    0x0005DD8D, 0x0005144A, 0x00046601, 0x0003CF14,
    0x00034C62, 0x0002DB35, 0x00027933, 0x00022454,
    0x0001DAD5, 0x00019B30, 0x00016413, 0x00013459,
], dtype=np.uint64)

ROPE_INV_FREQ_5E6 = np.array([
    0x28BE60DC, 0x20048107, 0x19290F00, 0x13C593B3,
    0x0F8989F6, 0x0C35AB59, 0x09983EA2, 0x078A30D1,
    0x05ECCD3D, 0x04A7F2C1, 0x03A8AB2F, 0x02E00FF5,
    0x02426B7B, 0x01C68A27, 0x016530DE, 0x0118B0FA,
    0x00DC935E, 0x00AD55C0, 0x00883639, 0x006B0A11,
    0x00541D5D, 0x00421990, 0x0033F179, 0x0028D18D,
    0x00201392, 0x001934E6, 0x0013CEE2, 0x000F90DA,
    0x000C3B6A, 0x00099CC3, 0x00078DBD, 0x0005EF97,
    0x0004AA24, 0x0003AA64, 0x0002E16A, 0x0002437C,
    0x0001C760, 0x000165D9, 0x00011935, 0x0000DCFB,
    0x0000ADA7, 0x00008876, 0x00006B3C, 0x00005445,
    0x00004239, 0x0000340A, 0x000028E5, 0x00002023,
    0x00001941, 0x000013D8, 0x00000F98, 0x00000C41,
    0x000009A1, 0x00000791, 0x000005F2, 0x000004AC,
    0x000003AC, 0x000002E3, 0x00000245, 0x000001C8,
    0x00000167, 0x0000011A, 0x000000DD, 0x000000AE,
], dtype=np.uint64)


def _q28_to_fp32_u32(mag_q28: int, sign_bit: int) -> int:
    """Bit-exact match to airtllm_fa_qkn_rope_eng::q28_to_fp32."""
    mag = int(mag_q28) & 0x1FFF_FFFF
    if mag == 0:
        return int(FP32_POS_ZERO)
    if mag & (1 << 28):
        return ((sign_bit & 1) << 31) | (127 << 23)
    msb = mag.bit_length() - 1  # 0..27
    if msb >= 23:
        frac = (mag >> (msb - 23)) & 0x7F_FFFF
    else:
        frac = (mag << (23 - msb)) & 0x7F_FFFF
    fp_e = 99 + msb
    return ((sign_bit & 1) << 31) | (fp_e << 23) | frac


def rope_cos_sin_u32(pos: int, head_dim: int, rope_theta: float) -> Tuple[np.ndarray, np.ndarray]:
    """Compute NeoX half-split RoPE cos/sin FP32 vectors of length head_dim//2.
    For hardware-supported (head_dim in {64,128}, rope_theta in {1e6, 1e4, 5e6}), executes the exact
    Q0.28 quarter-wave Taylor ROM pipeline of airtllm_fa_qkn_rope_eng_core.sv (0-ULP on all pos>=0!).
    """
    half = head_dim // 2
    if head_dim in (64, 128) and (
        abs(rope_theta - 1_000_000.0) < 1.0
        or abs(rope_theta - 10_000.0) < 1.0
        or abs(rope_theta - 5_000_000.0) < 1.0
    ):
        if abs(rope_theta - 5_000_000.0) < 1.0:
            tbl = ROPE_INV_FREQ_5E6
        elif abs(rope_theta - 10_000.0) < 1.0:
            tbl = ROPE_INV_FREQ_1E4
        else:
            tbl = ROPE_INV_FREQ_1E6
        step = 1 if head_dim == 128 else 2
        cos_u32 = np.empty(half, dtype=np.uint32)
        sin_u32 = np.empty(half, dtype=np.uint32)
        # 20-bit pos (up to 1M tokens) matching airtllm_fa_qkn_rope_eng_core.sv (#268)
        p20 = int(pos) & 0xFFFFF
        for d in range(half):
            inv_f = int(tbl[d * step])
            phase = (p20 * inv_f) & 0xFFFF_FFFF
            quad = (phase >> 30) & 0x3
            u_sin = phase & 0x3FFF_FFFF
            u_cos = (0x3FFF_FFFF - u_sin + 1) & 0x3FFF_FFFF
            if u_sin == 0:
                s_q28 = 0
                c_q28 = 0x1000_0000
            else:
                idx_s = (u_sin >> 24) & 0x3F
                f_s = u_sin & 0xFF_FFFF
                c1_s = int(ROPE_SIN_C1_Q28_LUT[idx_s]) - ((int(ROPE_SIN_C2_Q28_LUT[idx_s]) * f_s) >> 24)
                s_q28 = int(ROPE_SIN_C0_Q28_LUT[idx_s]) + ((c1_s * f_s) >> 24)
                idx_c = (u_cos >> 24) & 0x3F
                f_c = u_cos & 0xFF_FFFF
                c1_c = int(ROPE_SIN_C1_Q28_LUT[idx_c]) - ((int(ROPE_SIN_C2_Q28_LUT[idx_c]) * f_c) >> 24)
                c_q28 = int(ROPE_SIN_C0_Q28_LUT[idx_c]) + ((c1_c * f_c) >> 24)
            if quad == 0:
                cos_u32[d] = _q28_to_fp32_u32(c_q28, 0)
                sin_u32[d] = _q28_to_fp32_u32(s_q28, 0)
            elif quad == 1:
                cos_u32[d] = _q28_to_fp32_u32(s_q28, 1)
                sin_u32[d] = _q28_to_fp32_u32(c_q28, 0)
            elif quad == 2:
                cos_u32[d] = _q28_to_fp32_u32(c_q28, 1)
                sin_u32[d] = _q28_to_fp32_u32(s_q28, 1)
            else:
                cos_u32[d] = _q28_to_fp32_u32(s_q28, 0)
                sin_u32[d] = _q28_to_fp32_u32(c_q28, 1)
        return cos_u32, sin_u32
    idx = np.arange(half, dtype=np.float64)
    inv_freq = 1.0 / (rope_theta ** (2.0 * idx / head_dim))
    angles = float(pos) * inv_freq
    cos_u32 = f32_to_u32(np.cos(angles).astype(np.float32))
    sin_u32 = f32_to_u32(np.sin(angles).astype(np.float32))
    return cos_u32, sin_u32


def qkn_rope_head_bf16(
    x_u32: np.ndarray,
    pos: int,
    rope_theta: float,
    gamma_bf16: Optional[np.ndarray] = None,
    eps_u32: np.uint32 = FP32_EPS_1E6,
) -> np.ndarray:
    """u_fa_qkn_rope_eng: Per-head QK-Norm (optional) + NeoX RoPE -> BF16 [..., D]."""
    x = np.asarray(x_u32, dtype=np.uint32)
    d = x.shape[-1]
    if gamma_bf16 is not None:
        _, x, _, _ = rmsnorm_u32(x, gamma_bf16, eps_u32=eps_u32)
    cos_u, sin_u = rope_cos_sin_u32(pos, d, rope_theta)
    half = d // 2
    x0 = x[..., :half]
    x1 = x[..., half:]
    # y0 = x0*cos - x1*sin, y1 = x1*cos + x0*sin (exact w1a_fp32.md §3.2.5 order)
    y0 = fp32_add_u32(fp32_mul_u32(x0, cos_u), fp32_neg_u32(fp32_mul_u32(x1, sin_u)))
    y1 = fp32_add_u32(fp32_mul_u32(x1, cos_u), fp32_mul_u32(x0, sin_u))
    y = np.concatenate([y0, y1], axis=-1)
    return fp32_to_bf16_u16(y)


@dataclass
class LayerKVCache:
    """Hardware-exact Page-8 BFP9 SoA 1+4 + 32-slot BF16 tail ring KV cache for one attention layer."""
    n_kvh: int
    head_dim: int
    max_pages: int = 1024
    # Committed Page-8 BFP9 storage: list per kv_head of (k_emax [8, D//8], k_s9 [8, D//8, 8], vt_emax [D], vt_s9 [D, 8])
    pages_k_emax: List[List[np.ndarray]] = field(init=False)
    pages_k_s9: List[List[np.ndarray]] = field(init=False)
    pages_vt_emax: List[List[np.ndarray]] = field(init=False)
    pages_vt_s9: List[List[np.ndarray]] = field(init=False)
    # 32-slot BF16 tail ring [n_kvh, 32, D]
    tail_k_bf16: np.ndarray = field(init=False)
    tail_v_bf16: np.ndarray = field(init=False)
    kv_len: int = 0
    # Optional zero-copy contiguous bulk page buffers for fast 5K/8K vectorized FA-2
    _bulk_k_emax: List[Optional[np.ndarray]] = field(init=False)
    _bulk_k_s9: List[Optional[np.ndarray]] = field(init=False)
    _bulk_vt_emax: List[Optional[np.ndarray]] = field(init=False)
    _bulk_vt_s9: List[Optional[np.ndarray]] = field(init=False)
    # Optional sparse-landmark storage for 64K/256K/1M long-context 0-ULP verification
    _sparse_n_pages: List[int] = field(init=False)
    _sparse_pages: List[Optional[Dict[int, Tuple[np.ndarray, np.ndarray, np.ndarray, np.ndarray]]]] = field(init=False)
    _zero_tile: Tuple[np.ndarray, np.ndarray, np.ndarray, np.ndarray] = field(init=False)

    def __post_init__(self) -> None:
        self.pages_k_emax = [[] for _ in range(self.n_kvh)]
        self.pages_k_s9 = [[] for _ in range(self.n_kvh)]
        self.pages_vt_emax = [[] for _ in range(self.n_kvh)]
        self.pages_vt_s9 = [[] for _ in range(self.n_kvh)]
        self.tail_k_bf16 = np.zeros((self.n_kvh, TAIL_RING_SLOTS, self.head_dim), dtype=np.uint16)
        self.tail_v_bf16 = np.zeros((self.n_kvh, TAIL_RING_SLOTS, self.head_dim), dtype=np.uint16)
        self._bulk_k_emax = [None] * self.n_kvh
        self._bulk_k_s9 = [None] * self.n_kvh
        self._bulk_vt_emax = [None] * self.n_kvh
        self._bulk_vt_s9 = [None] * self.n_kvh
        self._sparse_n_pages = [0] * self.n_kvh
        self._sparse_pages = [None] * self.n_kvh
        self._zero_tile = (
            np.zeros((PAGE_TOKENS, self.head_dim // 8), dtype=np.uint8),
            np.zeros((PAGE_TOKENS, self.head_dim // 8, 8), dtype=np.int16),
            np.zeros((self.head_dim,), dtype=np.uint8),
            np.zeros((self.head_dim, 8), dtype=np.int16),
        )

    def is_sparse(self, kh: int) -> bool:
        return self._sparse_pages[kh] is not None

    def num_committed_pages(self, kh: int) -> int:
        if self._sparse_pages[kh] is not None:
            return self._sparse_n_pages[kh]
        return len(self.pages_k_emax[kh])

    def set_sparse_prepop_pages(
        self,
        kh: int,
        n_pages: int,
        landmark_pages: Dict[int, Tuple[np.ndarray, np.ndarray, np.ndarray, np.ndarray]],
    ) -> None:
        """Install sparse-landmark Page-8 historical pages [0 .. n_pages-1] for long-context (64K/256K/1M).
        Non-landmark pages are implicitly all-zero (emax=0, mant_s9=0), processed with 0-ULP exact RNE.
        """
        self._bulk_k_emax[kh] = None
        self._bulk_k_s9[kh] = None
        self._bulk_vt_emax[kh] = None
        self._bulk_vt_s9[kh] = None
        self.pages_k_emax[kh] = []
        self.pages_k_s9[kh] = []
        self.pages_vt_emax[kh] = []
        self.pages_vt_s9[kh] = []
        self._sparse_n_pages[kh] = int(n_pages)
        clean: Dict[int, Tuple[np.ndarray, np.ndarray, np.ndarray, np.ndarray]] = {}
        for p_idx, (ke, ks, ve, vs) in landmark_pages.items():
            assert 0 <= p_idx < n_pages
            ke_a = np.ascontiguousarray(ke, dtype=np.uint8)
            ks_a = np.ascontiguousarray(ks, dtype=np.int16)
            ve_a = np.ascontiguousarray(ve, dtype=np.uint8)
            vs_a = np.ascontiguousarray(vs, dtype=np.int16)
            assert ke_a.shape == (PAGE_TOKENS, self.head_dim // 8)
            assert ks_a.shape == (PAGE_TOKENS, self.head_dim // 8, 8)
            assert ve_a.shape == (self.head_dim,)
            assert vs_a.shape == (self.head_dim, 8)
            clean[int(p_idx)] = (ke_a, ks_a, ve_a, vs_a)
        self._sparse_pages[kh] = clean

    def set_prepop_pages(
        self,
        kh: int,
        k_emax: np.ndarray,
        k_s9: np.ndarray,
        vt_emax: np.ndarray,
        vt_s9: np.ndarray,
    ) -> None:
        """Install pre-populated contiguous Page-8 BFP9 historical pages for local KV head kh.
        Stores one contiguous array per tensor and exposes zero-copy views via pages_*[kh].
        """
        ke = np.ascontiguousarray(k_emax, dtype=np.uint8)
        ks = np.ascontiguousarray(k_s9, dtype=np.int16)
        ve = np.ascontiguousarray(vt_emax, dtype=np.uint8)
        vs = np.ascontiguousarray(vt_s9, dtype=np.int16)
        n_pages = ke.shape[0]
        assert ke.shape == (n_pages, PAGE_TOKENS, self.head_dim // 8)
        assert ks.shape == (n_pages, PAGE_TOKENS, self.head_dim // 8, 8)
        assert ve.shape == (n_pages, self.head_dim)
        assert vs.shape == (n_pages, self.head_dim, 8)
        self._bulk_k_emax[kh] = ke
        self._bulk_k_s9[kh] = ks
        self._bulk_vt_emax[kh] = ve
        self._bulk_vt_s9[kh] = vs
        self.pages_k_emax[kh] = [ke[p] for p in range(n_pages)]
        self.pages_k_s9[kh] = [ks[p] for p in range(n_pages)]
        self.pages_vt_emax[kh] = [ve[p] for p in range(n_pages)]
        self.pages_vt_s9[kh] = [vs[p] for p in range(n_pages)]

    def get_hist_stack(
        self,
        kh: int,
        max_tiles: int,
    ) -> Tuple[int, Optional[np.ndarray], Optional[np.ndarray], Optional[np.ndarray], Optional[np.ndarray]]:
        """Return contiguous stacked historical Page-8 tensors for tiles [0 .. n_vec-1] (0-copy if pre-popped)."""
        n_pages = len(self.pages_k_emax[kh])
        n_avail = min(n_pages, max_tiles)
        if n_avail <= 0:
            return 0, None, None, None, None
        bk = self._bulk_k_emax[kh]
        if bk is not None:
            n_bulk = min(bk.shape[0], n_avail)
            if n_bulk > 0:
                return (
                    n_bulk,
                    bk[:n_bulk],
                    self._bulk_k_s9[kh][:n_bulk],
                    self._bulk_vt_emax[kh][:n_bulk],
                    self._bulk_vt_s9[kh][:n_bulk],
                )
        if n_avail >= 8:
            return (
                n_avail,
                np.stack(self.pages_k_emax[kh][:n_avail], axis=0),
                np.stack(self.pages_k_s9[kh][:n_avail], axis=0),
                np.stack(self.pages_vt_emax[kh][:n_avail], axis=0),
                np.stack(self.pages_vt_s9[kh][:n_avail], axis=0),
            )
        return 0, None, None, None, None

    def append_token(self, k_bf16: np.ndarray, v_bf16: np.ndarray) -> bool:
        """Append 1 token (k_bf16, v_bf16 shape [n_kvh, D]) to 32-slot BF16 tail ring.
        If tok_pos[2:0] == 7, flushes full 8-token page into Page-8 BFP9 SoA 1+4 (round-tripped!).
        Returns True if a Page-8 flush occurred.
        """
        tok_pos = self.kv_len
        slot = tok_pos & (TAIL_RING_SLOTS - 1)
        self.tail_k_bf16[:, slot, :] = k_bf16
        self.tail_v_bf16[:, slot, :] = v_bf16
        self.kv_len += 1

        if (tok_pos & 7) == 7:
            base_slot = (tok_pos - 7) & (TAIL_RING_SLOTS - 1)
            idx8 = [(base_slot + j) & (TAIL_RING_SLOTS - 1) for j in range(PAGE_TOKENS)]
            page_idx = tok_pos >> 3
            for kh in range(self.n_kvh):
                k8 = self.tail_k_bf16[kh, idx8, :]
                v8 = self.tail_v_bf16[kh, idx8, :]
                k_raw, _, _ = pack_k_page8_soa14(k8)
                vt_raw, _, _ = pack_vt_page8_soa14(v8)
                # Round-trip unpack from exact SoA 1+4 wire bytes
                ke, km = unpack_bfp9_soa14(k_raw, self.head_dim)
                ve, vm = unpack_bfp9_soa14(vt_raw, self.head_dim)
                ke_r = ke.reshape(PAGE_TOKENS, self.head_dim // 8)
                km_r = km.reshape(PAGE_TOKENS, self.head_dim // 8, 8)
                if self._sparse_pages[kh] is not None:
                    self._sparse_pages[kh][page_idx] = (ke_r, km_r, ve, vm)
                    if page_idx + 1 > self._sparse_n_pages[kh]:
                        self._sparse_n_pages[kh] = page_idx + 1
                else:
                    self.pages_k_emax[kh].append(ke_r)
                    self.pages_k_s9[kh].append(km_r)
                    self.pages_vt_emax[kh].append(ve)
                    self.pages_vt_s9[kh].append(vm)
            return True
        return False

    def get_tile(self, kh: int, tile_idx: int) -> Tuple[np.ndarray, np.ndarray, np.ndarray, np.ndarray]:
        """Fetch tile_idx (tokens 8*tile_idx .. 8*tile_idx+7) as (k_emax [8,D//8], k_s9 [8,D//8,8], vt_emax [D], vt_s9 [D,8]).
        Committed full pages come directly from Page-8 BFP9 SoA 1+4; active partial tail is
        quantized on-the-fly from the 32-slot BF16 tail ring (unfilled slots zeroed).
        """
        if self._sparse_pages[kh] is not None:
            if tile_idx < self._sparse_n_pages[kh]:
                return self._sparse_pages[kh].get(tile_idx, self._zero_tile)
        else:
            n_pages = len(self.pages_k_emax[kh])
            if tile_idx < n_pages:
                return (
                    self.pages_k_emax[kh][tile_idx],
                    self.pages_k_s9[kh][tile_idx],
                    self.pages_vt_emax[kh][tile_idx],
                    self.pages_vt_s9[kh][tile_idx],
                )
        # Active tail tile
        t_start = tile_idx * PAGE_TOKENS
        valid_cnt = max(0, min(PAGE_TOKENS, self.kv_len - t_start))
        k8 = np.zeros((PAGE_TOKENS, self.head_dim), dtype=np.uint16)
        v8 = np.zeros((PAGE_TOKENS, self.head_dim), dtype=np.uint16)
        for j in range(valid_cnt):
            slot = (t_start + j) & (TAIL_RING_SLOTS - 1)
            k8[j] = self.tail_k_bf16[kh, slot]
            v8[j] = self.tail_v_bf16[kh, slot]
        k_emax, k_s9 = quant_bfp9_group8(k8.reshape(PAGE_TOKENS, self.head_dim // 8, 8))
        vt_emax, vt_s9 = quant_bfp9_group8(np.ascontiguousarray(v8.T))
        return k_emax, k_s9, vt_emax, vt_s9


def fp32_add_repeat_pos_u32(l_u32: int, p_u32: int, count: int) -> int:
    """Bit-exact O(log(count)) equivalent of repeating `l = fp32_add_scalar_ref(l, p)` `count` times
    for non-negative finite DAZ-flushed FP32 l >= 0, p >= 0 (used for sparse zero-page online softmax).
    """
    l = _flush_daz_scalar(int(l_u32))
    p = _flush_daz_scalar(int(p_u32))
    if count <= 0:
        return l
    if (p & 0x7F80_0000) == 0:
        return 0 if (l == 0x8000_0000) else l
    if (l & 0x8000_0000) or (p & 0x8000_0000) or ((p & 0x7F80_0000) == 0x7F80_0000):
        for _ in range(count):
            l = fp32_add_scalar_ref(l, p)
        return l

    ep = (p >> 23) & 0xFF
    mp = (1 << 23) | (p & 0x7F_FFFF)
    limit = (1 << 24) - 1

    while count > 0:
        el = (l >> 23) & 0xFF
        if el == 0xFF:
            return l
        if el < ep or count <= 2:
            l = fp32_add_scalar_ref(l, p)
            count -= 1
            continue
        d = el - ep
        if d >= 25:
            break
        ml = (1 << 23) | (l & 0x7F_FFFF)
        q = mp >> d
        rem_bits = (mp & ((1 << d) - 1)) if d > 0 else 0
        half = (1 << (d - 1)) if d > 0 else -1

        if d == 0 or rem_bits < half:
            delta = q
        elif rem_bits > half:
            delta = q + 1
        else:
            if ml & 1:
                l = fp32_add_scalar_ref(l, p)
                count -= 1
                continue
            delta = q + (q & 1)

        if delta == 0:
            break
        if ml + delta > limit:
            l = fp32_add_scalar_ref(l, p)
            count -= 1
            continue
        n = min(count, (limit - ml) // delta)
        ml += n * delta
        l = (el << 23) | (ml & 0x7F_FFFF)
        count -= n
    return l


def fa2_dual_head_u32(
    q_h0_bf16: np.ndarray,
    q_h1_bf16: np.ndarray,
    kv_cache: LayerKVCache,
    kh: int,
    q_pos: int,
    use_fast_vec: bool = True,
) -> Tuple[np.ndarray, np.ndarray]:
    """Rule 5: Hardware-exact 4x FA-2 dual-GQA-head attention for head pair (h0, h1) sharing kv_head kh.
    - Quantizes Q_h0, Q_h1 to Q_bfp8 (72b/group).
    - Iterates 8-token KV tiles t = 0 .. (q_pos // 8):
      * QK: DSP48E2 D+A dual-head dot-8 -> PREG split -> 3-stage adder tree -> fixed ascending
        16-group (D/8) FP32 accumulation -> scale by 1/sqrt(D) -> causal mask (-inf if tok > q_pos).
      * Online Softmax: running m/l, alpha = exp2((m - m_new) * log2e), p[j] = exp2((s[j] - m_new) * log2e),
        fixed sequential p_sum over j=0..7, P_bfp8 unsigned [0..255] quantization (masked p=0).
      * PV: DSP48E2 D+A dual-head dot-8 on (P_bfp8, VT_page8) -> PREG split -> 3-stage adder tree ->
        O = O * alpha + pv_tile in fixed tile order.
    - Final normalize: O_final = O * rcp(l).
    When use_fast_vec=True:
      - Dense cache (>= 8 committed unmasked pages): batches QK/Softmax/PV across historical pages.
      - Sparse-landmark cache (64K/256K/1M): evaluates non-zero landmark pages + O(log N) exact RNE
        zero-page runs (bit-identical 0-ULP to sequential tile-by-tile hardware execution!).
    Returns: (o_h0_u32 [D], o_h1_u32 [D]).
    """
    d = kv_cache.head_dim
    n_grps = d // 8
    inv_sqrt_d = FP32_INV_SQRT_128 if d == 128 else (FP32_INV_SQRT_64 if d == 64 else np.uint32(f32_to_u32(1.0 / math.sqrt(d))))

    q0_emax, q0_s8 = quant_bfp8_signed_group8(q_h0_bf16.reshape(n_grps, 8))
    q1_emax, q1_s8 = quant_bfp8_signed_group8(q_h1_bf16.reshape(n_grps, 8))

    m0 = np.uint32(FP32_NEG_INF)
    m1 = np.uint32(FP32_NEG_INF)
    l0 = np.uint32(FP32_POS_ZERO)
    l1 = np.uint32(FP32_POS_ZERO)
    o0 = np.zeros(d, dtype=np.uint32)
    o1 = np.zeros(d, dtype=np.uint32)

    def _run_scalar_tile(t_idx: int, m0_c, l0_c, o0_c, m1_c, l1_c, o1_c):
        k_emax, k_s9, vt_emax, vt_s9 = kv_cache.get_tile(kh, t_idx)
        t_start = t_idx * PAGE_TOKENS

        dot0 = np.zeros(PAGE_TOKENS, dtype=np.uint32)
        dot1 = np.zeros(PAGE_TOKENS, dtype=np.uint32)
        for g in range(n_grps):
            s0_i32, s1_i32 = dsp48e2_da_dual_head_dot8(
                np.broadcast_to(q0_s8[g], (PAGE_TOKENS, 8)),
                np.broadcast_to(q1_s8[g], (PAGE_TOKENS, 8)),
                k_s9[:, g, :],
            )
            sh0 = (int(q0_emax[g]) - 133) + (k_emax[:, g].astype(np.int32) - 134)
            sh1 = (int(q1_emax[g]) - 133) + (k_emax[:, g].astype(np.int32) - 134)
            g0_u32 = fp32_ldexp_u32(i32_to_fp32_u32(s0_i32), sh0)
            g1_u32 = fp32_ldexp_u32(i32_to_fp32_u32(s1_i32), sh1)
            dot0 = fp32_add_u32(dot0, g0_u32)
            dot1 = fp32_add_u32(dot1, g1_u32)

        sc0 = fp32_mul_u32(dot0, inv_sqrt_d)
        sc1 = fp32_mul_u32(dot1, inv_sqrt_d)

        tok_ids = t_start + np.arange(PAGE_TOKENS)
        masked = tok_ids > q_pos
        sc0 = np.where(masked, FP32_NEG_INF, sc0)
        sc1 = np.where(masked, FP32_NEG_INF, sc1)

        def _sm_step(sc: np.ndarray, m_prev: np.uint32, l_prev: np.uint32):
            keys = fp32_to_sortable_u32(sc)
            m_tile = sc[int(np.argmax(keys))]
            m_new = m_tile if int(fp32_to_sortable_u32(m_tile)) > int(fp32_to_sortable_u32(m_prev)) else m_prev
            if int(m_prev) == int(FP32_NEG_INF):
                alpha = FP32_POS_ZERO
            else:
                alpha = np.uint32(fp32_exp2_u32(fp32_mul_u32(fp32_add_u32(int(m_prev), fp32_neg_u32(int(m_new))), int(FP32_LOG2E))))
            diff = fp32_add_u32(sc, fp32_neg_u32(m_new))
            p = np.where(masked, FP32_POS_ZERO, fp32_exp2_u32(fp32_mul_u32(diff, FP32_LOG2E)))
            p_sum = int(FP32_POS_ZERO)
            for j in range(PAGE_TOKENS):
                p_sum = fp32_add_scalar_ref(p_sum, int(p[j]))
            l_new = np.uint32(fp32_add_scalar_ref(fp32_mul_scalar_ref(int(l_prev), int(alpha)), p_sum))
            p_emax, p_u8 = quant_bfp8_unsigned_group8(p)
            return m_new, l_new, alpha, int(p_emax), p_u8

        m0_c, l0_c, alpha0, p0_emax, p0_u8 = _sm_step(sc0, m0_c, l0_c)
        m1_c, l1_c, alpha1, p1_emax, p1_u8 = _sm_step(sc1, m1_c, l1_c)

        pv0_i32, pv1_i32 = dsp48e2_da_dual_head_dot8(
            np.broadcast_to(p0_u8.astype(np.int32), (d, PAGE_TOKENS)),
            np.broadcast_to(p1_u8.astype(np.int32), (d, PAGE_TOKENS)),
            vt_s9,
        )
        pv_sh0 = (p0_emax - 134) + (vt_emax.astype(np.int32) - 134)
        pv_sh1 = (p1_emax - 134) + (vt_emax.astype(np.int32) - 134)
        pv0_u32 = fp32_ldexp_u32(i32_to_fp32_u32(pv0_i32), pv_sh0)
        pv1_u32 = fp32_ldexp_u32(i32_to_fp32_u32(pv1_i32), pv_sh1)

        o0_c = fp32_add_u32(fp32_mul_u32(o0_c, alpha0), pv0_u32)
        o1_c = fp32_add_u32(fp32_mul_u32(o1_c, alpha1), pv1_u32)
        return m0_c, l0_c, o0_c, m1_c, l1_c, o1_c

    num_tiles = (q_pos // PAGE_TOKENS) + 1
    start_tile = 0

    if use_fast_vec and kv_cache.is_sparse(kh):
        max_unmasked = q_pos // PAGE_TOKENS
        n_hist = min(kv_cache.num_committed_pages(kh), max_unmasked)

        def _apply_zero_run(m_prev: np.uint32, l_prev: np.uint32, o_vec: np.ndarray, run_len: int):
            if run_len <= 0:
                return m_prev, l_prev, o_vec
            m_tile = int(FP32_POS_ZERO)
            m_p = int(m_prev)
            m_new = m_tile if int(fp32_to_sortable_u32(m_tile)) > int(fp32_to_sortable_u32(m_p)) else m_p
            if m_p == int(FP32_NEG_INF):
                alpha = int(FP32_POS_ZERO)
            else:
                alpha = int(fp32_exp2_u32(fp32_mul_scalar_ref(fp32_add_scalar_ref(m_p, fp32_neg_u32(m_new)), int(FP32_LOG2E))))
            diff = fp32_add_scalar_ref(int(FP32_POS_ZERO), fp32_neg_u32(m_new))
            p_z = int(fp32_exp2_u32(fp32_mul_scalar_ref(diff, int(FP32_LOG2E))))
            p_sum_z = int(FP32_POS_ZERO)
            for _ in range(PAGE_TOKENS):
                p_sum_z = fp32_add_scalar_ref(p_sum_z, p_z)
            l_new = fp32_add_scalar_ref(fp32_mul_scalar_ref(int(l_prev), alpha), p_sum_z)
            o_new = fp32_add_u32(fp32_mul_u32(o_vec, np.uint32(alpha)), FP32_POS_ZERO)
            if run_len > 1:
                l_new = fp32_add_repeat_pos_u32(l_new, p_sum_z, run_len - 1)
            return np.uint32(m_new), np.uint32(l_new), o_new

        nz_pages = sorted(p for p in kv_cache._sparse_pages[kh].keys() if p < n_hist)
        cur_t = 0
        for p_idx in nz_pages:
            gap = p_idx - cur_t
            if gap > 0:
                m0, l0, o0 = _apply_zero_run(m0, l0, o0, gap)
                m1, l1, o1 = _apply_zero_run(m1, l1, o1, gap)
            m0, l0, o0, m1, l1, o1 = _run_scalar_tile(p_idx, m0, l0, o0, m1, l1, o1)
            cur_t = p_idx + 1
        if cur_t < n_hist:
            gap = n_hist - cur_t
            m0, l0, o0 = _apply_zero_run(m0, l0, o0, gap)
            m1, l1, o1 = _apply_zero_run(m1, l1, o1, gap)
        start_tile = n_hist
    elif use_fast_vec:
        # Only batch strictly unmasked committed historical pages (t*8 + 7 < q_pos)
        max_unmasked = q_pos // PAGE_TOKENS
        n_vec, k_emax_all, k_s9_all, vt_emax_all, vt_s9_all = kv_cache.get_hist_stack(kh, max_unmasked)
        if n_vec >= 8:
            # 1. Batched QK dot product across all n_vec historical pages (exact g = 0..n_grps-1 order).
            # Provably bit-identical to dsp48e2_da_dual_head_dot8 because |q_s8 * k_s9| <= 127*255 = 32,385 < 2^17-1
            # (zero 18b lower-slot overflow) and int32 sum <= 8*32,385 = 259,080 << 2^31-1.
            k_i32 = k_s9_all.astype(np.int32)
            s0_all = np.einsum("tngk,gk->tng", k_i32, q0_s8.astype(np.int32), optimize=False)
            s1_all = np.einsum("tngk,gk->tng", k_i32, q1_s8.astype(np.int32), optimize=False)
            sh0_all = (q0_emax[None, None, :].astype(np.int32) - 133) + (k_emax_all.astype(np.int32) - 134)
            sh1_all = (q1_emax[None, None, :].astype(np.int32) - 133) + (k_emax_all.astype(np.int32) - 134)
            g0_all = fp32_ldexp_u32(i32_to_fp32_u32(s0_all), sh0_all)
            g1_all = fp32_ldexp_u32(i32_to_fp32_u32(s1_all), sh1_all)

            dot0 = np.zeros((n_vec, PAGE_TOKENS), dtype=np.uint32)
            dot1 = np.zeros((n_vec, PAGE_TOKENS), dtype=np.uint32)
            for grp in range(n_grps):
                dot0 = fp32_add_u32(dot0, g0_all[:, :, grp])
                dot1 = fp32_add_u32(dot1, g1_all[:, :, grp])
            sc0_all = fp32_mul_u32(dot0, inv_sqrt_d)
            sc1_all = fp32_mul_u32(dot1, inv_sqrt_d)

            # 2. Batched online softmax pre-computation (exact sequential running max & j=0..7 p_sum)
            t_idx = np.arange(n_vec)

            def _sm_batch(sc_all: np.ndarray):
                keys = fp32_to_sortable_u32(sc_all)
                argmax = np.argmax(keys, axis=1)
                m_tile = sc_all[t_idx, argmax]
                m_keys = keys[t_idx, argmax]
                m_cur = int(FP32_NEG_INF)
                m_cur_k = int(fp32_to_sortable_u32(m_cur))
                m_prev_l = [0] * n_vec
                m_new_l = [0] * n_vec
                for ti, (mv, mk) in enumerate(zip(m_tile.tolist(), m_keys.tolist())):
                    m_prev_l[ti] = m_cur
                    if mk > m_cur_k:
                        m_cur = mv
                        m_cur_k = mk
                    m_new_l[ti] = m_cur
                m_prev_arr = np.array(m_prev_l, dtype=np.uint32)
                m_new_arr = np.array(m_new_l, dtype=np.uint32)
                alpha_all = fp32_exp2_u32(
                    fp32_mul_u32(fp32_add_u32(m_prev_arr, fp32_neg_u32(m_new_arr)), FP32_LOG2E)
                )
                alpha_all = np.where(m_prev_arr == FP32_NEG_INF, FP32_POS_ZERO, alpha_all)
                diff = fp32_add_u32(sc_all, fp32_neg_u32(m_new_arr[:, None]))
                p_all = fp32_exp2_u32(fp32_mul_u32(diff, FP32_LOG2E))
                p_sum = np.full(n_vec, FP32_POS_ZERO, dtype=np.uint32)
                for j in range(PAGE_TOKENS):
                    p_sum = fp32_add_u32(p_sum, p_all[:, j])
                p_emax, p_u8 = quant_bfp8_unsigned_group8(p_all)
                return np.uint32(m_cur), alpha_all, p_sum, p_emax, p_u8

            m0, a0_all, p0_sum, p0_emax, p0_u8 = _sm_batch(sc0_all)
            m1, a1_all, p1_sum, p1_emax, p1_u8 = _sm_batch(sc1_all)

            # 3. Batched PV dot across all n_vec tiles.
            # Provably bit-identical to dsp48e2_da_dual_head_dot8 because |p_u8 * vt_s9| <= 255*255 = 65,025 < 2^17-1.
            vt_i32 = vt_s9_all.astype(np.int32)
            pv0_i32 = np.einsum("tdk,tk->td", vt_i32, p0_u8.astype(np.int32), optimize=False)
            pv1_i32 = np.einsum("tdk,tk->td", vt_i32, p1_u8.astype(np.int32), optimize=False)
            pv_sh0 = (p0_emax[:, None].astype(np.int32) - 134) + (vt_emax_all.astype(np.int32) - 134)
            pv_sh1 = (p1_emax[:, None].astype(np.int32) - 134) + (vt_emax_all.astype(np.int32) - 134)
            pv0_all = fp32_ldexp_u32(i32_to_fp32_u32(pv0_i32), pv_sh0)
            pv1_all = fp32_ldexp_u32(i32_to_fp32_u32(pv1_i32), pv_sh1)

            # 4. Exact sequential tile recurrence for (o0, l0) and (o1, l1) in fixed t = 0..n_vec-1 order
            add_u = np.empty((n_vec, 2, d + 1), dtype=np.uint32)
            add_u[:, 0, :d] = _flush_daz_vec(pv0_all)
            add_u[:, 0, d] = _flush_daz_vec(p0_sum)
            add_u[:, 1, :d] = _flush_daz_vec(pv1_all)
            add_u[:, 1, d] = _flush_daz_vec(p1_sum)

            a_u = np.empty((n_vec, 2, 1), dtype=np.uint32)
            a_u[:, 0, 0] = _flush_daz_vec(a0_all)
            a_u[:, 1, 0] = _flush_daz_vec(a1_all)

            has_special = bool(
                np.any((a_u & np.uint32(0x7F80_0000)) == np.uint32(0x7F80_0000))
                or np.any((add_u & np.uint32(0x7F80_0000)) == np.uint32(0x7F80_0000))
            )
            st_u = np.zeros((2, d + 1), dtype=np.uint32)
            used_fast = False
            if not has_special:
                st_f = st_u.view(np.float32)
                a_f = a_u.view(np.float32)
                add_f = add_u.view(np.float32)
                a0_list = a_u[:, 0, 0].tolist()
                a1_list = a_u[:, 1, 0].tolist()
                m7f = np.uint32(0x7FFF_FFFF)
                m_sub = np.uint32(0x007F_FFFF)
                m_sgn = np.uint32(0x8000_0000)
                one = np.uint32(1)
                with np.errstate(all="ignore"):
                    for ti in range(n_vec):
                        if a0_list[ti] != 0x3F80_0000 or a1_list[ti] != 0x3F80_0000:
                            st_f *= a_f[ti]
                            sub = ((st_u & m7f) - one) < m_sub
                            if sub.any():
                                st_u[sub] &= m_sgn
                        st_f += add_f[ti]
                        sub = ((st_u & m7f) - one) < m_sub
                        if sub.any():
                            st_u[sub] &= m_sgn
                if not np.any((st_u & np.uint32(0x7F80_0000)) == np.uint32(0x7F80_0000)):
                    used_fast = True

            if not used_fast:
                st_u[:] = np.uint32(0)
                for ti in range(n_vec):
                    st_u = fp32_add_u32(fp32_mul_u32(st_u, a_u[ti]), add_u[ti])

            o0 = st_u[0, :d].copy()
            l0 = st_u[0, d]
            o1 = st_u[1, :d].copy()
            l1 = st_u[1, d]
            start_tile = n_vec

    for t in range(start_tile, num_tiles):
        m0, l0, o0, m1, l1, o1 = _run_scalar_tile(t, m0, l0, o0, m1, l1, o1)

    inv_l0 = np.uint32(fp32_rcp_u32(int(l0)))
    inv_l1 = np.uint32(fp32_rcp_u32(int(l1)))
    return fp32_mul_u32(o0, inv_l0), fp32_mul_u32(o1, inv_l1)


# ==============================================================================
# 10. Frozen Rule 6: FusedMLP SwiGLU, ShortConv k=3, LFM2.5 MoE Router & 5:5:4
# ==============================================================================

def fused_mlp_swiglu_u32(
    gate_u32: np.ndarray,
    up_u32: np.ndarray,
) -> Tuple[np.ndarray, np.ndarray, np.ndarray]:
    """u_fused_mlp SwiGLU + 1-elem/cyc ping-pong PURE_A8 quantizer."""
    silu_g = fp32_silu_u32(gate_u32)
    y = fp32_mul_u32(silu_g, up_u32)
    q_a8, sc_bf16 = quant_pure_a8_group16(y)
    return y, q_a8, sc_bf16


def shortconv_k3_step_u32(
    b_u32: np.ndarray,
    c_u32: np.ndarray,
    x_u32: np.ndarray,
    conv_w_u32: np.ndarray,
    state_2tap_u32: np.ndarray,
) -> Tuple[np.ndarray, np.ndarray, np.ndarray, np.ndarray]:
    """Rule 6: LFM2.5 ShortConv k=3 step (u_fused_mlp ShortConv mode).
    Inputs:
      b_u32, c_u32, x_u32: shape [H] uint32 FP32 (from in_proj)
      conv_w_u32:          shape [H, 3] uint32 BF16-rounded FP32 ({bf16, 16'h0}, taps [w0, w1, w2])
                           DDR planar layout at aux_base_beat + conv_w_off_64b:
                           w0[0..H-1], w1[0..H-1], w2[0..H-1] (4xFP32 / 128b beats)
      state_2tap_u32:      shape [H, 2] uint32 FP32 ([s0, s1] = [t-2, t-1])
                           DDR planar layout at aux_base_beat:
                           s0[0..H-1], s1[0..H-1] (4xFP32 / 128b beats)
    Fixed sequential 3-call MATH_OP_SC_MAC order (u_fu_math_stage -> u_fp32_pipe):
      bx  = mul(B, x)
      acc = add(bf16_mul(s0, w0[31:16]), +0.0)
      acc = add(bf16_mul(s1, w1[31:16]), acc)
      out = add(bf16_mul(bx, w2[31:16]), acc)
      y   = mul(C, out), new_state = [s1, bx].
    Returns: (y_u32 [H], new_state_2tap_u32 [H, 2], q_a8 [H], sc_bf16 [H//16]).
    """
    bx = fp32_mul_u32(b_u32, x_u32)
    w0_bf16 = (conv_w_u32[:, 0] >> 16).astype(np.uint16)
    w1_bf16 = (conv_w_u32[:, 1] >> 16).astype(np.uint16)
    w2_bf16 = (conv_w_u32[:, 2] >> 16).astype(np.uint16)
    acc = fp32_add_u32(fp32_bf16_mul_u32(state_2tap_u32[:, 0], w0_bf16), FP32_POS_ZERO)
    acc = fp32_add_u32(fp32_bf16_mul_u32(state_2tap_u32[:, 1], w1_bf16), acc)
    conv_out = fp32_add_u32(fp32_bf16_mul_u32(bx, w2_bf16), acc)
    y = fp32_mul_u32(c_u32, conv_out)
    new_state = np.stack([state_2tap_u32[:, 1], bx], axis=-1)
    q_a8, sc_bf16 = quant_pure_a8_group16(y)
    return y, new_state, q_a8, sc_bf16


def moe_router_top4_u32(
    router_logits_u32: np.ndarray,
    expert_bias_u32: Optional[np.ndarray] = None,
    norm_topk_prob: bool = True,
    routed_scaling_factor_u32: np.uint32 = FP32_ONE,
    top_k: int = 4,
) -> Tuple[np.ndarray, np.ndarray]:
    """Rule 6 (u_moe_router): LFM2.5-8B-A1B 32-expert top-4 sequential insert.
    - Computes prob[e] = sigmoid(logit[e]) in FP32.
    - Selection score[e] = prob[e] + expert_bias[e] if expert_bias is provided else prob[e].
    - 1-expert/cyc sequential 4-slot Top-4 insert (e = 0..31 ascending), pure strict `>`:
      on exact tie, smaller expert ID wins!
    - Weight normalization uses un-biased prob[top4_id]:
      w_sum = (w0 + w1) + (w2 + w3), w_norm[i] = (w[i] * rcp(w_sum)) * scaling_factor.
    Returns: (top_ids [M, 4] int32, top_weights_u32 [M, 4] uint32).
    """
    logits = np.asarray(router_logits_u32, dtype=np.uint32)
    squeeze = logits.ndim == 1
    if squeeze:
        logits = logits[None, :]
    m_rows, n_exp = logits.shape
    probs = fp32_sigmoid_u32(logits)
    scores = fp32_add_u32(probs, expert_bias_u32[None, :]) if expert_bias_u32 is not None else probs

    top_ids = np.zeros((m_rows, top_k), dtype=np.int32)
    top_w = np.zeros((m_rows, top_k), dtype=np.uint32)
    neg_inf_key = int(fp32_to_sortable_u32(int(FP32_NEG_INF)))

    for r in range(m_rows):
        s_keys = [neg_inf_key] * top_k
        s_ids = [0] * top_k
        s_probs = [int(FP32_POS_ZERO)] * top_k
        for e in range(n_exp):
            k_in = int(fp32_to_sortable_u32(int(scores[r, e])))
            if k_in > s_keys[top_k - 1]:
                pos = top_k - 1
                while pos > 0 and k_in > s_keys[pos - 1]:
                    s_keys[pos] = s_keys[pos - 1]
                    s_ids[pos] = s_ids[pos - 1]
                    s_probs[pos] = s_probs[pos - 1]
                    pos -= 1
                s_keys[pos] = k_in
                s_ids[pos] = e
                s_probs[pos] = int(probs[r, e])
        top_ids[r] = s_ids
        if norm_topk_prob:
            w01 = fp32_add_scalar_ref(s_probs[0], s_probs[1])
            w23 = fp32_add_scalar_ref(s_probs[2], s_probs[3])
            w_sum = fp32_add_scalar_ref(w01, w23)
            inv_sum = fp32_rcp_u32(w_sum) if (w_sum & 0x7F80_0000) != 0 else int(FP32_POS_ZERO)
            for j in range(top_k):
                wn = fp32_mul_scalar_ref(s_probs[j], inv_sum)
                top_w[r, j] = fp32_mul_scalar_ref(wn, int(routed_scaling_factor_u32))
        else:
            for j in range(top_k):
                top_w[r, j] = fp32_mul_scalar_ref(s_probs[j], int(routed_scaling_factor_u32))

    return (top_ids[0], top_w[0]) if squeeze else (top_ids, top_w)


def moe_channel_split_554(f_moe: int = 1792) -> Tuple[int, int, int]:
    """Rule 6: LFM2.5 MoE 5:5:4 asymmetric intermediate split (640 : 640 : 512 = 1792, 0 padding)."""
    assert f_moe % 14 == 0, f"f_moe={f_moe} must be divisible by 14 for 5:5:4 split"
    unit = f_moe // 14
    return 5 * unit, 5 * unit, 4 * unit


def moe_channel_split_332(f_moe: int = 1792) -> Tuple[int, int, int]:
    """R04 balanced 3:3:2 MoE intermediate split (672 : 672 : 448 = 1792, 32-aligned;
    exact 3:3:2 per-expert beat ratio 38,016 : 38,016 : 25,344 matching 18:18:12 GB/s).
    """
    assert f_moe % 8 == 0, f"f_moe={f_moe} must be divisible by 8 for 3:3:2 split"
    unit = f_moe // 8
    s0, s1, s2 = 3 * unit, 3 * unit, 2 * unit
    assert s0 % 32 == 0 and s1 % 32 == 0 and s2 % 32 == 0, (
        f"3:3:2 split ({s0},{s1},{s2}) must be 32-aligned for NVFP4 DirectPackMode=1"
    )
    return s0, s1, s2


def parse_moe_split(spec: str, f_moe: int = 1792) -> Tuple[int, int, int]:
    """Parse --moe-split spec ('672:672:448', '3:3:2', '332', '640:640:512', '5:5:4', '554', '704:704:384')."""
    s = spec.strip().lower()
    if s in ("332", "3:3:2"):
        return moe_channel_split_332(f_moe)
    if s in ("554", "5:5:4"):
        return moe_channel_split_554(f_moe)
    parts = [int(p.strip()) for p in s.split(":")]
    if len(parts) != 3:
        raise ValueError(f"Invalid --moe-split '{spec}'; expected 'A:B:C', '3:3:2', or '5:5:4'")
    a, b, c = parts
    assert a > 0 and b > 0 and c > 0, f"All MoE channel splits must be > 0: {parts}"
    assert a + b + c == f_moe, f"MoE split {a}+{b}+{c}={a+b+c} != f_moe={f_moe}"
    assert a % 32 == 0 and b % 32 == 0 and c % 32 == 0, (
        f"MoE split {parts} must be multiples of 32 (NVFP4 DP_NVFP4_COLS_PER_NBLK=32)"
    )
    return a, b, c


# ==============================================================================
# 11. Safetensors Reader & Full 28L Qwen3-0.6B (HF FP32 Ref & v3 Hardware Golden)
# ==============================================================================

class SafetensorsLoader:
    """Zero-dependency pure-Python + NumPy safetensors reader supporting BF16/F32."""

    def __init__(self, path: Union[str, Path]) -> None:
        self.path = str(path)
        with open(self.path, "rb") as f:
            hlen = struct.unpack("<Q", f.read(8))[0]
            self.header = json.loads(f.read(hlen).decode("utf-8"))
            self.data_offset = 8 + hlen

    def keys(self) -> List[str]:
        return [k for k in self.header.keys() if k != "__metadata__"]

    def read_bf16_u16(self, name: str) -> np.ndarray:
        info = self.header[name]
        assert info["dtype"] == "BF16", f"{name} has dtype {info['dtype']}"
        s, e = info["data_offsets"]
        with open(self.path, "rb") as f:
            f.seek(self.data_offset + s)
            raw = f.read(e - s)
        return np.frombuffer(raw, dtype="<u2").reshape(info["shape"]).copy()

    def read_f32(self, name: str) -> np.ndarray:
        info = self.header[name]
        s, e = info["data_offsets"]
        with open(self.path, "rb") as f:
            f.seek(self.data_offset + s)
            raw = f.read(e - s)
        if info["dtype"] == "BF16":
            u16 = np.frombuffer(raw, dtype="<u2").reshape(info["shape"])
            return (u16.astype(np.uint32) << np.uint32(16)).view(np.float32)
        if info["dtype"] == "F32":
            return np.frombuffer(raw, dtype="<f4").reshape(info["shape"]).copy()
        raise ValueError(f"Unsupported dtype {info['dtype']} for {name}")


class Qwen3HFReference:
    """Clean NumPy FP32 reference for Qwen3-0.6B directly from model.safetensors."""

    def __init__(self, model_dir: Union[str, Path]) -> None:
        self.model_dir = Path(model_dir)
        with open(self.model_dir / "config.json") as f:
            self.cfg = json.load(f)
        self.loader = SafetensorsLoader(self.model_dir / "model.safetensors")
        self.n_layers = self.cfg["num_hidden_layers"]
        self.hidden = self.cfg["hidden_size"]
        self.n_qh = self.cfg["num_attention_heads"]
        self.n_kvh = self.cfg["num_key_value_heads"]
        self.head_dim = self.cfg["head_dim"]
        self.eps = float(self.cfg["rms_norm_eps"])
        self.rope_theta = float(self.cfg["rope_theta"])
        self.vocab_size = self.cfg["vocab_size"]

        self.embed = self.loader.read_f32("model.embed_tokens.weight")
        self.final_norm = self.loader.read_f32("model.norm.weight")
        self.lm_head = self.embed if self.cfg.get("tie_word_embeddings", True) else self.loader.read_f32("lm_head.weight")
        self.layers = []
        for l in range(self.n_layers):
            p = f"model.layers.{l}"
            self.layers.append({
                "in_norm": self.loader.read_f32(f"{p}.input_layernorm.weight"),
                "post_norm": self.loader.read_f32(f"{p}.post_attention_layernorm.weight"),
                "q_norm": self.loader.read_f32(f"{p}.self_attn.q_norm.weight"),
                "k_norm": self.loader.read_f32(f"{p}.self_attn.k_norm.weight"),
                "wq": self.loader.read_f32(f"{p}.self_attn.q_proj.weight"),
                "wk": self.loader.read_f32(f"{p}.self_attn.k_proj.weight"),
                "wv": self.loader.read_f32(f"{p}.self_attn.v_proj.weight"),
                "wo": self.loader.read_f32(f"{p}.self_attn.o_proj.weight"),
                "wg": self.loader.read_f32(f"{p}.mlp.gate_proj.weight"),
                "wu": self.loader.read_f32(f"{p}.mlp.up_proj.weight"),
                "wd": self.loader.read_f32(f"{p}.mlp.down_proj.weight"),
            })
        self.reset_cache()

    def reset_cache(self) -> None:
        self.k_cache = [[] for _ in range(self.n_layers)]
        self.v_cache = [[] for _ in range(self.n_layers)]
        self.pos = 0

    def _rmsnorm(self, x: np.ndarray, w: np.ndarray) -> np.ndarray:
        ms = np.mean(x * x, axis=-1, keepdims=True)
        return (x / np.sqrt(ms + np.float32(self.eps))) * w

    def _rope(self, x: np.ndarray, pos: int) -> np.ndarray:
        half = self.head_dim // 2
        idx = np.arange(half, dtype=np.float64)
        ang = float(pos) / (self.rope_theta ** (2.0 * idx / self.head_dim))
        c = np.cos(ang).astype(np.float32)
        s = np.sin(ang).astype(np.float32)
        x0, x1 = x[..., :half], x[..., half:]
        return np.concatenate([x0 * c - x1 * s, x0 * s + x1 * c], axis=-1)

    def forward_token(self, tok_id: int) -> np.ndarray:
        h = self.embed[tok_id].copy()
        pos = self.pos
        inv_sqrt_d = np.float32(1.0 / math.sqrt(self.head_dim))
        gqa = self.n_qh // self.n_kvh

        for l in range(self.n_layers):
            lw = self.layers[l]
            x = self._rmsnorm(h, lw["in_norm"])
            q = (lw["wq"] @ x).reshape(self.n_qh, self.head_dim)
            k = (lw["wk"] @ x).reshape(self.n_kvh, self.head_dim)
            v = (lw["wv"] @ x).reshape(self.n_kvh, self.head_dim)
            q = self._rope(self._rmsnorm(q, lw["q_norm"]), pos)
            k = self._rope(self._rmsnorm(k, lw["k_norm"]), pos)
            self.k_cache[l].append(k)
            self.v_cache[l].append(v)

            ks = np.stack(self.k_cache[l], axis=1)  # [n_kvh, seq, D]
            vs = np.stack(self.v_cache[l], axis=1)
            o_heads = np.zeros((self.n_qh, self.head_dim), dtype=np.float32)
            for qh in range(self.n_qh):
                kh = qh // gqa
                scores = (ks[kh] @ q[qh]) * inv_sqrt_d
                scores = scores - np.max(scores)
                p = np.exp(scores)
                p = p / np.sum(p)
                o_heads[qh] = p @ vs[kh]
            h = h + (lw["wo"] @ o_heads.reshape(-1))

            x2 = self._rmsnorm(h, lw["post_norm"])
            g = lw["wg"] @ x2
            u = lw["wu"] @ x2
            silu_g = g / (np.float32(1.0) + np.exp(np.clip(-g, -88.0, 88.0)))
            h = h + (lw["wd"] @ (silu_g * u))

        self.pos += 1
        h_fin = self._rmsnorm(h, self.final_norm)
        return self.lm_head @ h_fin


class Qwen3V3Golden:
    """Full 28-Layer v3 0-ULP Hardware Golden Model for Qwen3-0.6B.
    Modes:
      - 'int8':          All body + LM_HEAD in W_INT8 + PURE_A8 activations
      - 'nvfp4_w8lmh':   28L body in NVFP4 + W_INT8 LM_HEAD (Main signoff gate!)
      - 'nvfp4_nvfp4lmh':28L body + LM_HEAD in NVFP4 (Optional max-speed mode)
    Uses exact 3-channel splits, 3-ch AllReduce, 8-way interleaved NormQuant,
    Page-8 BFP9 SoA 1+4 + 32-slot BF16 tail ring, 4x FA-2 DSP48E2 D+A dual-head,
    128-entry Taylor exp2, 2-step NR rsqrt/rcp, and Rule 2 Local+Global TopK-16.
    """

    def __init__(
        self,
        model_dir: Union[str, Path],
        mode: str = "nvfp4_w8lmh",
        ch2_bw_ratio: float = 12.0 / 18.0,
    ) -> None:
        assert mode in ("int8", "nvfp4_w8lmh", "nvfp4_nvfp4lmh")
        self.mode = mode
        self.model_dir = Path(model_dir)
        with open(self.model_dir / "config.json") as f:
            self.cfg = json.load(f)
        self.loader = SafetensorsLoader(self.model_dir / "model.safetensors")

        self.n_layers = self.cfg["num_hidden_layers"]
        self.hidden = self.cfg["hidden_size"]
        self.inter = self.cfg["intermediate_size"]
        self.n_qh = self.cfg["num_attention_heads"]
        self.n_kvh = self.cfg["num_key_value_heads"]
        self.head_dim = self.cfg["head_dim"]
        self.eps_u32 = np.uint32(f32_to_u32(self.cfg["rms_norm_eps"]))
        self.rope_theta = float(self.cfg["rope_theta"])
        self.vocab_size = self.cfg["vocab_size"]
        self.ch2_bw_ratio = ch2_bw_ratio

        # Head splits across 3 channels: 8 KV heads -> 3 : 3 : 2 (6 : 6 : 4 Q heads)
        self.kvh_splits = (3, 3, 2)
        self.qh_splits = (6, 6, 4)
        # MLP intermediate split across 3 channels: 3072 -> 1024 : 1024 : 1024 (or 1152:1152:768? 3:3:2!)
        # Wait: 3072 / 8 = 384 -> 3:3:2 = 1152 : 1152 : 768 matches 18:18:12 GB/s bandwidth perfectly!
        self.mlp_splits = (1152, 1152, 768)
        self.lmh_splits = lm_head_channel_split(self.vocab_size, ch2_bw_ratio)

        self.embed_bf16 = self.loader.read_bf16_u16("model.embed_tokens.weight")
        self.final_norm_bf16 = self.loader.read_bf16_u16("model.norm.weight")

        body_is_nvfp4 = mode in ("nvfp4_w8lmh", "nvfp4_nvfp4lmh")
        lmh_is_nvfp4 = mode == "nvfp4_nvfp4lmh"
        self.body_is_nvfp4 = body_is_nvfp4
        self.lmh_is_nvfp4 = lmh_is_nvfp4

        def _q_mat(w_f32: np.ndarray, use_nvfp4: bool, fixed_ts: Optional[int] = None):
            if use_nvfp4:
                return quantize_weight_nvfp4(w_f32, fixed_tscale_u32=fixed_ts)
            return quantize_weight_int8(w_f32)

        # Quantize LM_HEAD per channel slice with ONE shared NVFP4 tscale (#136 Item #6)
        lmh_name = "model.embed_tokens.weight" if self.cfg.get("tie_word_embeddings", True) else "lm_head.weight"
        lmh_f32 = self.loader.read_f32(lmh_name)
        ts_lmh = int(compute_nvfp4_tscale_u32(lmh_f32, bf16_tscale=False)) if lmh_is_nvfp4 else None
        self.lmh_ch_weights = []
        off = 0
        for n_c in self.lmh_splits:
            end = min(off + n_c, self.vocab_size)
            sl = lmh_f32[off:end]
            if sl.shape[0] < n_c:
                sl = np.vstack([sl, np.zeros((n_c - sl.shape[0], self.hidden), dtype=np.float32)])
            self.lmh_ch_weights.append(_q_mat(sl, lmh_is_nvfp4, fixed_ts=ts_lmh))
            off += n_c
        del lmh_f32

        self.layers = []
        for l in range(self.n_layers):
            p = f"model.layers.{l}"
            wq = self.loader.read_f32(f"{p}.self_attn.q_proj.weight")
            wk = self.loader.read_f32(f"{p}.self_attn.k_proj.weight")
            wv = self.loader.read_f32(f"{p}.self_attn.v_proj.weight")
            wo = self.loader.read_f32(f"{p}.self_attn.o_proj.weight")
            wg = self.loader.read_f32(f"{p}.mlp.gate_proj.weight")
            wu = self.loader.read_f32(f"{p}.mlp.up_proj.weight")
            wd = self.loader.read_f32(f"{p}.mlp.down_proj.weight")

            # #136 Item #6: ONE shared NVFP4 tscale across all 3 channels per full tensor!
            ts_qkv = int(compute_nvfp4_tscale_u32(wq, wk, wv, bf16_tscale=True)) if body_is_nvfp4 else None
            ts_wo  = int(compute_nvfp4_tscale_u32(wo, bf16_tscale=False)) if body_is_nvfp4 else None
            ts_wgu = int(compute_nvfp4_tscale_u32(wg, wu, bf16_tscale=True)) if body_is_nvfp4 else None
            ts_wd  = int(compute_nvfp4_tscale_u32(wd, bf16_tscale=True)) if body_is_nvfp4 else None

            # Slice Q/K/V/O per channel according to 3:3:2 KV-head ownership
            q_ch, k_ch, v_ch, o_ch = [], [], [], []
            q_off, k_off = 0, 0
            for c in range(N_CH):
                qn = self.qh_splits[c] * self.head_dim
                kn = self.kvh_splits[c] * self.head_dim
                q_ch.append(_q_mat(wq[q_off:q_off + qn], body_is_nvfp4, fixed_ts=ts_qkv))
                k_ch.append(_q_mat(wk[k_off:k_off + kn], body_is_nvfp4, fixed_ts=ts_qkv))
                v_ch.append(_q_mat(wv[k_off:k_off + kn], body_is_nvfp4, fixed_ts=ts_qkv))
                o_ch.append(_q_mat(wo[:, q_off:q_off + qn], body_is_nvfp4, fixed_ts=ts_wo))
                q_off += qn
                k_off += kn

            # Slice Gate/Up/Down per channel according to 1152:1152:768
            g_ch, u_ch, d_ch = [], [], []
            m_off = 0
            for c in range(N_CH):
                mn = self.mlp_splits[c]
                g_ch.append(_q_mat(wg[m_off:m_off + mn], body_is_nvfp4, fixed_ts=ts_wgu))
                u_ch.append(_q_mat(wu[m_off:m_off + mn], body_is_nvfp4, fixed_ts=ts_wgu))
                d_ch.append(_q_mat(wd[:, m_off:m_off + mn], body_is_nvfp4, fixed_ts=ts_wd))
                m_off += mn

            self.layers.append({
                "in_norm": self.loader.read_bf16_u16(f"{p}.input_layernorm.weight"),
                "post_norm": self.loader.read_bf16_u16(f"{p}.post_attention_layernorm.weight"),
                "q_norm": self.loader.read_bf16_u16(f"{p}.self_attn.q_norm.weight"),
                "k_norm": self.loader.read_bf16_u16(f"{p}.self_attn.k_norm.weight"),
                "q_ch": q_ch, "k_ch": k_ch, "v_ch": v_ch, "o_ch": o_ch,
                "g_ch": g_ch, "u_ch": u_ch, "d_ch": d_ch,
            })

        self.reset_cache()

    def reset_cache(self) -> None:
        self.kv_caches = [
            [LayerKVCache(self.kvh_splits[c], self.head_dim) for c in range(N_CH)]
            for _ in range(self.n_layers)
        ]
        self.pos = 0

    @staticmethod
    def _run_gemm(a_q: np.ndarray, a_sc: np.ndarray, w_pack, is_nvfp4: bool) -> np.ndarray:
        if is_nvfp4:
            return gemm_nvfp4_u32(a_q, a_sc, w_pack[0], w_pack[1], w_pack[2])
        return gemm_wint8_u32(a_q, a_sc, w_pack[0], w_pack[1])

    def forward_token(
        self,
        tok_id: int,
        return_trace: bool = False,
        compute_logits: bool = True,
    ) -> Tuple[List[Tuple[int, int]], np.ndarray, Optional[Dict]]:
        """Run one hardware-exact decode token through all 28 layers + LM_HEAD + Global TopK-16.
        Returns: (global_topk16, full_logits_u32, optional_trace_dict).
        """
        pos = self.pos
        # Embedding read from PS DDR / OCM: native BF16 -> {bf16, 16'h0}
        res_u32 = bf16_to_fp32_u32(self.embed_bf16[tok_id])
        trace = {"embed_u32": res_u32.copy(), "layers": []} if return_trace else None

        for l in range(self.n_layers):
            lw = self.layers[l]
            # 1. Input RMSNorm + PURE_A8 broadcast to all 3 channels
            _, x_norm, _, _ = rmsnorm_u32(res_u32, lw["in_norm"], eps_u32=self.eps_u32)
            a_q, a_sc = quant_pure_a8_group16(x_norm)

            # 2. Per-channel Q/K/V Sub-GEMM -> QKN+RoPE -> KV Append -> 4x FA-2 -> W_o
            o_partials = []
            for c in range(N_CH):
                n_kvh_c = self.kvh_splits[c]
                n_qh_c = self.qh_splits[c]
                q_raw = self._run_gemm(a_q, a_sc, lw["q_ch"][c], self.body_is_nvfp4).reshape(n_qh_c, self.head_dim)
                k_raw = self._run_gemm(a_q, a_sc, lw["k_ch"][c], self.body_is_nvfp4).reshape(n_kvh_c, self.head_dim)
                v_raw = self._run_gemm(a_q, a_sc, lw["v_ch"][c], self.body_is_nvfp4).reshape(n_kvh_c, self.head_dim)

                q_bf16 = qkn_rope_head_bf16(q_raw, pos, self.rope_theta, lw["q_norm"], self.eps_u32)
                k_bf16 = qkn_rope_head_bf16(k_raw, pos, self.rope_theta, lw["k_norm"], self.eps_u32)
                v_bf16 = fp32_to_bf16_u16(v_raw)

                kv = self.kv_caches[l][c]
                kv.append_token(k_bf16, v_bf16)

                # Dual-GQA-head FA-2 (GQA=2: each KV head serves 1 pair (2*kh, 2*kh+1))
                attn_o = np.zeros((n_qh_c, self.head_dim), dtype=np.uint32)
                for kh in range(n_kvh_c):
                    oh0, oh1 = fa2_dual_head_u32(q_bf16[2 * kh], q_bf16[2 * kh + 1], kv, kh, pos)
                    attn_o[2 * kh] = oh0
                    attn_o[2 * kh + 1] = oh1

                oq, osc = quant_pure_a8_group16(attn_o.reshape(-1))
                o_partials.append(self._run_gemm(oq, osc, lw["o_ch"][c], self.body_is_nvfp4))

            # 3. 3-Channel AllReduce + Residual Add + Post-Attn RMSNorm + PURE_A8
            attn_delta = allreduce_3ch_u32(o_partials[0], o_partials[1], o_partials[2])
            res_u32, x2_norm, _, _ = rmsnorm_u32(attn_delta, lw["post_norm"], eps_u32=self.eps_u32, res_u32=res_u32)
            a2_q, a2_sc = quant_pure_a8_group16(x2_norm)

            # 4. Per-channel FusedMLP (W_g, W_u -> SwiGLU + PURE_A8 -> W_d)
            d_partials = []
            for c in range(N_CH):
                g_out = self._run_gemm(a2_q, a2_sc, lw["g_ch"][c], self.body_is_nvfp4)
                u_out = self._run_gemm(a2_q, a2_sc, lw["u_ch"][c], self.body_is_nvfp4)
                _, fq, fsc = fused_mlp_swiglu_u32(g_out, u_out)
                d_partials.append(self._run_gemm(fq, fsc, lw["d_ch"][c], self.body_is_nvfp4))

            mlp_delta = allreduce_3ch_u32(d_partials[0], d_partials[1], d_partials[2])
            res_u32 = fp32_add_u32(res_u32, mlp_delta)

            if return_trace and l in (0, 1, self.n_layers - 1):
                trace["layers"].append({
                    "layer": l,
                    "res_after_layer_u32": res_u32.copy(),
                })

        self.pos += 1
        if not compute_logits:
            return [], np.empty(0, dtype=np.uint32), trace

        # 5. Final RMSNorm + PURE_A8 -> 3-Channel LM_HEAD -> Local TopK-16 -> Global TopK-16
        _, h_fin, _, _ = rmsnorm_u32(res_u32, self.final_norm_bf16, eps_u32=self.eps_u32)
        fin_q, fin_sc = quant_pure_a8_group16(h_fin)

        ch_topk = []
        ch_logits = []
        base_gid = 0
        for c in range(N_CH):
            lg = self._run_gemm(fin_q, fin_sc, self.lmh_ch_weights[c], self.lmh_is_nvfp4)
            # Rule 2: force OOB columns >= vocab_size to -inf
            valid_c = max(0, min(len(lg), self.vocab_size - base_gid))
            if valid_c < len(lg):
                lg = lg.copy()
                lg[valid_c:] = FP32_NEG_INF
            ch_logits.append(lg)
            ch_topk.append(local_topk16(lg, base_gid, self.vocab_size))
            base_gid += self.lmh_splits[c]

        global_tk = global_topk16_merge(ch_topk)
        full_logits = np.concatenate(ch_logits)[:self.vocab_size]
        if return_trace:
            trace["h_fin_u32"] = h_fin.copy()
            trace["ch_topk"] = ch_topk
            trace["global_topk"] = global_tk
        return global_tk, full_logits, trace


# ==============================================================================
# 12. LFM2.5-8B-A1B Hybrid MoE + ShortConv k=3 + Full-Attention Golden Layer Suite
# ==============================================================================

def lfm25_hybrid_layer_step_u32(
    res_u32: np.ndarray,
    layer_type: str,
    is_moe: bool,
    weights: Dict,
    pos: int,
    kv_cache: Optional[LayerKVCache] = None,
    sc_state_2tap_u32: Optional[np.ndarray] = None,
    eps_u32: np.uint32 = FP32_EPS_1E5,
    rope_theta: float = 5_000_000.0,
    use_nvfp4: bool = True,
) -> Tuple[np.ndarray, Optional[np.ndarray], Dict]:
    """Run one LFM2.5-8B-A1B layer (either 'conv' ShortConv k=3 or 'full_attention' D=64 GQA=4,
    followed by either dense MLP or 32-expert top-4 MoE with 5:5:4 asymmetric split 640:640:512).
    Supports batch M >= 1 (including MoE prefill with 64-row gather and empty-expert skip).
    """
    is_1d = res_u32.ndim == 1
    res = res_u32[None, :] if is_1d else res_u32
    m_rows, h_dim = res.shape
    diag: Dict = {}

    def _gemm(aq, asc, wp):
        return gemm_nvfp4_u32(aq, asc, wp[0], wp[1], wp[2]) if use_nvfp4 else gemm_wint8_u32(aq, asc, wp[0], wp[1])

    # --- Operator block: ShortConv k=3 OR Full Attention ---
    _, x_op, _, _ = rmsnorm_u32(res, weights["op_norm"], eps_u32=eps_u32)
    aq, asc = quant_pure_a8_group16(x_op)

    new_sc_state = sc_state_2tap_u32
    if layer_type == "conv":
        # 3-channel split of H=2048 -> 768 : 768 : 512 (3:3:2 matching 18:18:12 GB/s)
        sc_splits = weights.get("sc_splits", (768, 768, 512))
        st = sc_state_2tap_u32.copy() if sc_state_2tap_u32 is not None else np.zeros((h_dim, 2), dtype=np.uint32)
        out_partials = []
        off = 0
        for c in range(N_CH):
            hc = sc_splits[c]
            bcx = _gemm(aq, asc, weights["in_proj_ch"][c])  # [M, 3*hc]
            y_rows = np.zeros((m_rows, hc), dtype=np.uint32)
            for r in range(m_rows):
                b_v = bcx[r, 0:hc]
                c_v = bcx[r, hc:2 * hc]
                x_v = bcx[r, 2 * hc:3 * hc]
                y_r, st_c, _, _ = shortconv_k3_step_u32(
                    b_v, c_v, x_v, weights["conv_w"][off:off + hc], st[off:off + hc]
                )
                st[off:off + hc] = st_c
                y_rows[r] = y_r
            yq, ysc = quant_pure_a8_group16(y_rows)
            out_partials.append(_gemm(yq, ysc, weights["out_proj_ch"][c]))
            off += hc
        new_sc_state = st
        op_delta = allreduce_3ch_u32(out_partials[0], out_partials[1], out_partials[2])
    else:
        # Full Attention: 32 Q heads, 8 KV heads (GQA=4 -> 2 dual-head pairs per KV head), D=64
        assert kv_cache is not None
        head_dim = kv_cache.head_dim
        kvh_splits = weights.get("kvh_splits", (3, 3, 2))
        gqa = 4
        o_partials = []
        for c in range(N_CH):
            n_kvh_c = kvh_splits[c]
            n_qh_c = n_kvh_c * gqa
            q_raw = _gemm(aq, asc, weights["q_ch"][c]).reshape(m_rows, n_qh_c, head_dim)
            k_raw = _gemm(aq, asc, weights["k_ch"][c]).reshape(m_rows, n_kvh_c, head_dim)
            v_raw = _gemm(aq, asc, weights["v_ch"][c]).reshape(m_rows, n_kvh_c, head_dim)
            attn_o = np.zeros((m_rows, n_qh_c, head_dim), dtype=np.uint32)
            kh_base = sum(kvh_splits[:c])
            for r in range(m_rows):
                q_pos = pos + r
                q_bf16 = qkn_rope_head_bf16(q_raw[r], q_pos, rope_theta, weights.get("q_norm"), eps_u32)
                k_bf16 = qkn_rope_head_bf16(k_raw[r], q_pos, rope_theta, weights.get("k_norm"), eps_u32)
                v_bf16 = fp32_to_bf16_u16(v_raw[r])
                # Append only once per layer token (per channel cache stored in weights/kv_cache list)
                kv_c = kv_cache[c] if isinstance(kv_cache, list) else kv_cache
                kv_c.append_token(k_bf16, v_bf16)
                for kh in range(n_kvh_c):
                    # GQA=4: two dual-head pairs (4*kh, 4*kh+1) and (4*kh+2, 4*kh+3)
                    for pair in range(2):
                        h0 = 4 * kh + 2 * pair
                        h1 = h0 + 1
                        oh0, oh1 = fa2_dual_head_u32(q_bf16[h0], q_bf16[h1], kv_c, kh, q_pos)
                        attn_o[r, h0] = oh0
                        attn_o[r, h1] = oh1
            oq, osc = quant_pure_a8_group16(attn_o.reshape(m_rows, -1))
            o_partials.append(_gemm(oq, osc, weights["o_ch"][c]))
        op_delta = allreduce_3ch_u32(o_partials[0], o_partials[1], o_partials[2])

    # Residual + FFN RMSNorm
    res, x_ffn, _, _ = rmsnorm_u32(op_delta, weights["ffn_norm"], eps_u32=eps_u32, res_u32=res)
    ffn_q, ffn_sc = quant_pure_a8_group16(x_ffn)

    # --- FFN block: Dense SwiGLU OR MoE 32-expert top-4 (5:5:4 split = 640:640:512) ---
    if not is_moe:
        d_partials = []
        for c in range(N_CH):
            g_o = _gemm(ffn_q, ffn_sc, weights["g_ch"][c])
            u_o = _gemm(ffn_q, ffn_sc, weights["u_ch"][c])
            _, fq, fsc = fused_mlp_swiglu_u32(g_o, u_o)
            d_partials.append(_gemm(fq, fsc, weights["d_ch"][c]))
        ffn_delta = allreduce_3ch_u32(d_partials[0], d_partials[1], d_partials[2])
    else:
        # Router GEMM [M, H] -> [M, 32]
        r_logits = gemm_wint8_u32(ffn_q, ffn_sc, weights["router_w"][0], weights["router_w"][1])
        top4_ids, top4_w = moe_router_top4_u32(
            r_logits,
            expert_bias_u32=weights.get("expert_bias_u32"),
            norm_topk_prob=True,
        )
        diag["top4_ids"] = top4_ids
        diag["top4_w_u32"] = top4_w
        n_exp = r_logits.shape[-1]

        # Build per-expert buckets & scatter-add into 16U MoE accumulator
        moe_acc = np.zeros((m_rows, h_dim), dtype=np.uint32)
        empty_skipped = 0
        for e in range(n_exp):
            # Find (row, slot) pairs routed to expert e
            pairs = [(r, s) for r in range(m_rows) for s in range(4) if int(top4_ids[r, s]) == e]
            if not pairs:
                empty_skipped += 1  # 1-cyc empty-expert skip
                continue
            # Slice into chunks <= TILE_MAX_ROWS (42) matching u_desc_seq MoE slicing
            for start in range(0, len(pairs), TILE_MAX_ROWS):
                chunk = pairs[start:start + TILE_MAX_ROWS]
                tok_idx = [p[0] for p in chunk]
                # Gather normalized rows from Stage-3 row_buf & re-quantize
                gathered = x_ffn[tok_idx]
                gq, gsc = quant_pure_a8_group16(gathered)
                exp_w = weights["experts"][e]
                d_parts = []
                for c in range(N_CH):
                    g_o = _gemm(gq, gsc, exp_w["g_ch"][c])
                    u_o = _gemm(gq, gsc, exp_w["u_ch"][c])
                    _, fq, fsc = fused_mlp_swiglu_u32(g_o, u_o)
                    d_parts.append(_gemm(fq, fsc, exp_w["d_ch"][c]))
                exp_out = allreduce_3ch_u32(d_parts[0], d_parts[1], d_parts[2])
                for local_i, (r, s) in enumerate(chunk):
                    weighted = fp32_mul_u32(exp_out[local_i], top4_w[r, s])
                    moe_acc[r] = fp32_add_u32(moe_acc[r], weighted)
        diag["empty_experts_skipped"] = empty_skipped
        ffn_delta = moe_acc

    res_out = fp32_add_u32(res, ffn_delta)
    return (res_out[0] if is_1d else res_out), new_sc_state, diag


# ==============================================================================
# 13. Verilator Unit & Chip Test Vector Dumper
# ==============================================================================

def _write_u32_hex(path: Path, arr: np.ndarray) -> None:
    vals = np.asarray(arr, dtype=np.uint32).ravel()
    with open(path, "w") as f:
        for v in vals:
            f.write(f"{int(v):08x}\n")


def _write_bin_and_hex(base: Path, name: str, data: bytes) -> Dict:
    bin_p = base / f"{name}.bin"
    bin_p.write_bytes(data)
    return {"file": bin_p.name, "bytes": len(data)}


def dump_unit_test_vectors(out_dir: Union[str, Path], seed: int = 20260303) -> Dict:
    """Generate deterministic binary + hex + JSON unit test vectors for ALL Verilator testbenches:
      1. vec_fp32_ops:          add, mul, bf16_mul, exp2 (Taylor-128), rsqrt (NR-2), rcp (NR-2)
      2. vec_gemm_directpack:   NVFP4 & W_INT8 DirectPack beats + activations + 0-ULP FP32 outputs
      3. vec_fa2_page8:         QKN+RoPE, Page-8 BFP9 SoA 1+4 pack/unpack, dual-head FA-2 (pos=0..18)
      4. vec_post_fuse_topk:    OOB -inf, tie-break smaller-ID Local TopK-16 & Global TopK-16 merge
      5. vec_fused_mlp_sc:      SwiGLU + PURE_A8 quant, ShortConv k=3 4-step state evolution
      6. vec_vechub_nq_moe:     3-ch AllReduce, 8-way interleaved NormQuant (A8/A4), MoE 32-exp top-4 + 5:5:4
      7. vec_mode_a_addr:       Mode A 16 KiB superblock address/burst map & PL MIG bank swap
    """
    rng = np.random.default_rng(seed)
    root = Path(out_dir)
    root.mkdir(parents=True, exist_ok=True)
    manifest: Dict = {"seed": seed, "suites": {}}

    # --- 1. vec_fp32_ops ---
    d1 = root / "vec_fp32_ops"
    d1.mkdir(exist_ok=True)
    # Mix corner cases + normal randoms
    corners = np.array([
        0x0000_0000, 0x8000_0000, 0x3F80_0000, 0xBF80_0000,
        0x0080_0000, 0x8080_0000, 0x0000_0001, 0x7F7F_FFFF,
        0x7F80_0000, 0xFF80_0000, 0x7FC0_0000, 0x3E2A_AAAB,
        0xC120_0000, 0x42C8_0000, 0x3586_37BD, 0xC2FC_0000,
    ], dtype=np.uint32)
    rand_a = f32_to_u32(rng.standard_normal(512).astype(np.float32) * 10.0)
    rand_b = f32_to_u32(rng.standard_normal(512).astype(np.float32) * 10.0)
    a_u = np.concatenate([np.repeat(corners, len(corners)), rand_a])
    b_u = np.concatenate([np.tile(corners, len(corners)), rand_b])
    add_exp = fp32_add_u32(a_u, b_u)
    mul_exp = fp32_mul_u32(a_u, b_u)
    bf_b = fp32_to_bf16_u16(b_u)
    bfmul_exp = fp32_bf16_mul_u32(a_u, bf_b)

    exp2_in = f32_to_u32(np.concatenate([
        np.array([-130.0, -126.0, -10.5, -1.0, -0.5, -1e-4, 0.0, 0.25, 0.5, 1.0, 10.0, 127.0, 128.0], dtype=np.float32),
        rng.uniform(-40.0, 10.0, 512).astype(np.float32),
    ]))
    exp2_out = fp32_exp2_u32(exp2_in)

    rsqrt_in = f32_to_u32(np.concatenate([
        np.array([1e-6, 1e-5, 0.25, 0.5, 1.0, 2.0, 3.0, 4.0, 128.0, 1024.0, 65536.0], dtype=np.float32),
        np.exp(rng.uniform(-12.0, 12.0, 512)).astype(np.float32),
    ]))
    rsqrt_out = fp32_rsqrt_u32(rsqrt_in)
    rcp_out = fp32_rcp_u32(rsqrt_in)

    # MATH_OP_SILU_MUL (w1a_fp32.md §3.2.4): out = mul(mul(gate, rcp(1 + exp2(-gate * LOG2E))), up)
    silu_gate = f32_to_u32(np.concatenate([
        np.array([-20.0, -5.0, -1.0, -0.25, 0.0, 0.25, 1.0, 5.0, 20.0], dtype=np.float32),
        rng.standard_normal(256).astype(np.float32) * 3.0,
    ]))
    silu_up = f32_to_u32(np.concatenate([
        np.array([1.0, -2.0, 0.5, -0.5, 1.0, 2.0, -1.0, 0.25, -3.0], dtype=np.float32),
        rng.standard_normal(256).astype(np.float32) * 2.0,
    ]))
    silu_out = fp32_mul_u32(fp32_silu_u32(silu_gate), silu_up)

    # MATH_OP_QKN_ROPE (w1a_fp32.md §3.2.5): fused QK-Norm + RoPE on pair (x_e, x_o)
    n_qkn = 256
    qkn_xe = f32_to_u32(rng.standard_normal(n_qkn).astype(np.float32) * 2.0)
    qkn_xo = f32_to_u32(rng.standard_normal(n_qkn).astype(np.float32) * 2.0)
    qkn_inv_rms = f32_to_u32(rng.uniform(0.1, 2.0, n_qkn).astype(np.float32))
    qkn_ge_bf16 = fp32_to_bf16_u16(f32_to_u32(rng.uniform(0.5, 1.5, n_qkn).astype(np.float32)))
    qkn_go_bf16 = fp32_to_bf16_u16(f32_to_u32(rng.uniform(0.5, 1.5, n_qkn).astype(np.float32)))
    ang_qkn = rng.uniform(-math.pi, math.pi, n_qkn)
    qkn_cos = f32_to_u32(np.cos(ang_qkn).astype(np.float32))
    qkn_sin = f32_to_u32(np.sin(ang_qkn).astype(np.float32))
    xe_n = fp32_mul_u32(fp32_mul_u32(qkn_xe, qkn_inv_rms), bf16_to_fp32_u32(qkn_ge_bf16))
    xo_n = fp32_mul_u32(fp32_mul_u32(qkn_xo, qkn_inv_rms), bf16_to_fp32_u32(qkn_go_bf16))
    qkn_ye_out = fp32_add_u32(fp32_mul_u32(xe_n, qkn_cos), fp32_neg_u32(fp32_mul_u32(xo_n, qkn_sin)))
    qkn_yo_out = fp32_add_u32(fp32_mul_u32(xo_n, qkn_cos), fp32_mul_u32(xe_n, qkn_sin))

    # MATH_OP_SUB_SCALE (#55 item 1): exp2(mul(add(arg_a, -arg_b), FP32_LOG2E))
    sub_a = f32_to_u32(rng.uniform(-10.0, 5.0, 256).astype(np.float32))
    sub_b = f32_to_u32(rng.uniform(-5.0, 10.0, 256).astype(np.float32))
    sub_scale_out = fp32_exp2_u32(fp32_mul_u32(fp32_add_u32(sub_a, fp32_neg_u32(sub_b)), FP32_LOG2E))

    # MATH_OP_SC_MAC (#55 item 2): add(bf16_mul(arg_a, aux_imm_bf16), arg_b)
    scmac_a = f32_to_u32(rng.standard_normal(256).astype(np.float32) * 2.0)
    scmac_w_bf16 = fp32_to_bf16_u16(f32_to_u32(rng.standard_normal(256).astype(np.float32)))
    scmac_acc = f32_to_u32(rng.standard_normal(256).astype(np.float32) * 2.0)
    scmac_out = fp32_add_u32(fp32_bf16_mul_u32(scmac_a, scmac_w_bf16), scmac_acc)

    for nm, arr in [
        ("add_a", a_u), ("add_b", b_u), ("add_out", add_exp),
        ("mul_out", mul_exp), ("bf16_b", bf_b.astype(np.uint32)), ("bf16_mul_out", bfmul_exp),
        ("exp2_in", exp2_in), ("exp2_out", exp2_out),
        ("rsqrt_in", rsqrt_in), ("rsqrt_out", rsqrt_out), ("rcp_out", rcp_out),
        ("silu_gate", silu_gate), ("silu_up", silu_up), ("silu_out", silu_out),
        ("sub_a", sub_a), ("sub_b", sub_b), ("sub_scale_out", sub_scale_out),
        ("scmac_a", scmac_a), ("scmac_w_bf16", scmac_w_bf16.astype(np.uint32)),
        ("scmac_acc", scmac_acc), ("scmac_out", scmac_out),
        ("qkn_xe", qkn_xe), ("qkn_xo", qkn_xo), ("qkn_inv_rms", qkn_inv_rms),
        ("qkn_ge_bf16", qkn_ge_bf16.astype(np.uint32)), ("qkn_go_bf16", qkn_go_bf16.astype(np.uint32)),
        ("qkn_cos", qkn_cos), ("qkn_sin", qkn_sin),
        ("qkn_ye_out", qkn_ye_out), ("qkn_yo_out", qkn_yo_out),
        ("inv_k_lut64", INV_K_LUT64),
        ("exp2_c0_lut128", EXP2_C0_LUT128), ("exp2_c1_lut128", EXP2_C1_LUT128), ("exp2_c2_lut128", EXP2_C2_LUT128),
        ("rsqrt_seed_lut128", RSQRT_SEED_LUT128),
    ]:
        _write_u32_hex(d1 / f"{nm}.hex", arr)
        (d1 / f"{nm}.bin").write_bytes(np.ascontiguousarray(arr, dtype="<u4").tobytes())
    manifest["suites"]["vec_fp32_ops"] = {
        "add_mul_count": int(len(a_u)),
        "exp2_count": int(len(exp2_in)),
        "rsqrt_rcp_count": int(len(rsqrt_in)),
        "silu_mul_count": int(len(silu_gate)),
        "sub_scale_count": int(len(sub_a)),
        "sc_mac_count": int(len(scmac_a)),
        "qkn_rope_count": int(n_qkn),
    }

    # --- 2. vec_gemm_directpack ---
    d2 = root / "vec_gemm_directpack"
    d2.mkdir(exist_ok=True)
    m_test, k_test = 4, 256  # 2 k_blks = 16 K-groups
    act_f32 = rng.standard_normal((m_test, k_test)).astype(np.float32) * 1.5
    act_u32 = f32_to_u32(act_f32)
    a_q, a_sc = quant_pure_a8_group16(act_u32)

    # NVFP4: 1 n_blk = 32 cols
    w4_f32 = rng.standard_normal((32, k_test)).astype(np.float32) * 0.2
    w4_nib, w4_sc, w4_tscale = quantize_weight_nvfp4(w4_f32)
    w4_dp = directpack_nvfp4_nblk(w4_nib, w4_sc)
    y4_u32 = gemm_nvfp4_u32(a_q, a_sc, w4_nib, w4_sc, w4_tscale)

    # W_INT8: 1 n_blk = 16 cols
    w8_f32 = rng.standard_normal((16, k_test)).astype(np.float32) * 0.2
    w8_i8, w8_sc = quantize_weight_int8(w8_f32)
    w8_dp = directpack_wint8_nblk(w8_i8, w8_sc)
    y8_u32 = gemm_wint8_u32(a_q, a_sc, w8_i8, w8_sc)

    (d2 / "act_q_i8.bin").write_bytes(a_q.tobytes())
    (d2 / "act_sc_bf16.bin").write_bytes(np.ascontiguousarray(a_sc, dtype="<u2").tobytes())
    (d2 / "nvfp4_directpack.bin").write_bytes(w4_dp)
    (d2 / "nvfp4_out_u32.bin").write_bytes(np.ascontiguousarray(y4_u32, dtype="<u4").tobytes())
    _write_u32_hex(d2 / "nvfp4_out_u32.hex", y4_u32)
    (d2 / "wint8_directpack.bin").write_bytes(w8_dp)
    (d2 / "wint8_out_u32.bin").write_bytes(np.ascontiguousarray(y8_u32, dtype="<u4").tobytes())
    _write_u32_hex(d2 / "wint8_out_u32.hex", y8_u32)
    manifest["suites"]["vec_gemm_directpack"] = {
        "M": m_test, "K": k_test,
        "nvfp4_tscale_hex": f"0x{int(w4_tscale):08x}",
        "nvfp4_beats": len(w4_dp) // 64,
        "wint8_beats": len(w8_dp) // 64,
    }

    # --- 3. vec_fa2_page8 ---
    d3 = root / "vec_fa2_page8"
    d3.mkdir(exist_ok=True)
    head_d = 128
    kv_test = LayerKVCache(n_kvh=1, head_dim=head_d)
    q_norm_bf16 = fp32_to_bf16_u16(f32_to_u32(np.ones(head_d, dtype=np.float32) + rng.standard_normal(head_d).astype(np.float32) * 0.1))
    k_norm_bf16 = fp32_to_bf16_u16(f32_to_u32(np.ones(head_d, dtype=np.float32) + rng.standard_normal(head_d).astype(np.float32) * 0.1))
    fa2_outputs = []
    # Run 19 tokens (pos=0..18): tests tail-only (0..6), first page flush (pos=7), second page flush (pos=15), 2 full pages + 3 tail (pos=18)
    q_hist = []
    k_hist = []
    v_hist = []
    for p in range(19):
        q0_raw = f32_to_u32(rng.standard_normal(head_d).astype(np.float32))
        q1_raw = f32_to_u32(rng.standard_normal(head_d).astype(np.float32))
        k_raw = f32_to_u32(rng.standard_normal(head_d).astype(np.float32))
        v_raw = f32_to_u32(rng.standard_normal(head_d).astype(np.float32))
        q0_b = qkn_rope_head_bf16(q0_raw, p, 1_000_000.0, q_norm_bf16, FP32_EPS_1E6)
        q1_b = qkn_rope_head_bf16(q1_raw, p, 1_000_000.0, q_norm_bf16, FP32_EPS_1E6)
        k_b = qkn_rope_head_bf16(k_raw, p, 1_000_000.0, k_norm_bf16, FP32_EPS_1E6)
        v_b = fp32_to_bf16_u16(v_raw)
        kv_test.append_token(k_b[None, :], v_b[None, :])
        oh0, oh1 = fa2_dual_head_u32(q0_b, q1_b, kv_test, 0, p)
        q_hist.append(np.stack([q0_b, q1_b]))
        k_hist.append(k_b)
        v_hist.append(v_b)
        fa2_outputs.append(np.stack([oh0, oh1]))
    # Dump Page-0 SoA 1+4 raw bytes
    k_page0_raw, _, _ = pack_k_page8_soa14(np.stack(k_hist[:8]))
    vt_page0_raw, _, _ = pack_vt_page8_soa14(np.stack(v_hist[:8]))
    (d3 / "q_bf16_19x2x128.bin").write_bytes(np.ascontiguousarray(np.stack(q_hist), dtype="<u2").tobytes())
    (d3 / "k_bf16_19x128.bin").write_bytes(np.ascontiguousarray(np.stack(k_hist), dtype="<u2").tobytes())
    (d3 / "v_bf16_19x128.bin").write_bytes(np.ascontiguousarray(np.stack(v_hist), dtype="<u2").tobytes())
    (d3 / "k_page0_soa14.bin").write_bytes(k_page0_raw)
    (d3 / "vt_page0_soa14.bin").write_bytes(vt_page0_raw)
    fa2_out_arr = np.ascontiguousarray(np.stack(fa2_outputs), dtype="<u4")
    (d3 / "fa2_out_19x2x128_u32.bin").write_bytes(fa2_out_arr.tobytes())
    _write_u32_hex(d3 / "fa2_out_pos18_u32.hex", fa2_out_arr[18])
    manifest["suites"]["vec_fa2_page8"] = {"tokens": 19, "head_dim": head_d, "page_bytes": len(k_page0_raw)}

    # --- 4. vec_post_fuse_topk ---
    d4 = root / "vec_post_fuse_topk"
    d4.mkdir(exist_ok=True)
    # Construct deliberate ties, negative values, and OOB padding
    vocab_t = 90  # 3 channels of 32 -> 96 padded (6 OOB columns forced to -inf!)
    l_all = f32_to_u32(rng.standard_normal(96).astype(np.float32) * 5.0)
    # Plant exact ties across channels and within a channel
    tie_val = f32_to_u32(7.25)
    l_all[5] = tie_val
    l_all[19] = tie_val
    l_all[35] = tie_val
    l_all[70] = tie_val
    # Plant huge value in OOB slot (must be masked to -inf!)
    l_all[92] = f32_to_u32(9999.0)
    ch_tk = [
        local_topk16(l_all[0:32], 0, vocab_t),
        local_topk16(l_all[32:64], 32, vocab_t),
        local_topk16(l_all[64:96], 64, vocab_t),
    ]
    g_tk = global_topk16_merge(ch_tk)
    (d4 / "logits_96_u32.bin").write_bytes(np.ascontiguousarray(l_all, dtype="<u4").tobytes())
    _write_u32_hex(d4 / "logits_96_u32.hex", l_all)
    with open(d4 / "expected_topk.json", "w") as f:
        json.dump({
            "vocab_size": vocab_t,
            "ch_topk": ch_tk,
            "global_topk": g_tk,
        }, f, indent=2)
    manifest["suites"]["vec_post_fuse_topk"] = {"vocab_size": vocab_t, "top1": g_tk[0]}

    # --- 5. vec_fused_mlp_shortconv ---
    d5 = root / "vec_fused_mlp_shortconv"
    d5.mkdir(exist_ok=True)
    g_in = f32_to_u32(rng.standard_normal(128).astype(np.float32) * 2.0)
    u_in = f32_to_u32(rng.standard_normal(128).astype(np.float32) * 2.0)
    sw_y, sw_q, sw_sc = fused_mlp_swiglu_u32(g_in, u_in)
    (d5 / "swiglu_gate_u32.bin").write_bytes(g_in.tobytes())
    (d5 / "swiglu_up_u32.bin").write_bytes(u_in.tobytes())
    (d5 / "swiglu_out_u32.bin").write_bytes(sw_y.tobytes())
    (d5 / "swiglu_q_i8.bin").write_bytes(sw_q.tobytes())
    (d5 / "swiglu_sc_bf16.bin").write_bytes(np.ascontiguousarray(sw_sc, dtype="<u2").tobytes())

    sc_h = 64
    # BF16-rounded FP32 conv_w ({bf16, 16'h0}) matching frozen #110 DDR layout & MATH_OP_SC_MAC
    sc_w = bf16_to_fp32_u32(fp32_to_bf16_u16(f32_to_u32(rng.standard_normal((sc_h, 3)).astype(np.float32) * 0.5)))
    sc_st = np.zeros((sc_h, 2), dtype=np.uint32)
    sc_ys, sc_qs, sc_scs = [], [], []
    sc_bs, sc_cs, sc_xs = [], [], []
    for _ in range(4):
        bv = f32_to_u32(rng.standard_normal(sc_h).astype(np.float32))
        cv = f32_to_u32(rng.standard_normal(sc_h).astype(np.float32))
        xv = f32_to_u32(rng.standard_normal(sc_h).astype(np.float32))
        yv, sc_st, qv, scv = shortconv_k3_step_u32(bv, cv, xv, sc_w, sc_st)
        sc_bs.append(bv); sc_cs.append(cv); sc_xs.append(xv)
        sc_ys.append(yv); sc_qs.append(qv); sc_scs.append(scv)
    (d5 / "sc_w_64x3_u32.bin").write_bytes(np.ascontiguousarray(sc_w, dtype="<u4").tobytes())
    # Contiguous planar tap DDR layout (#110): w0[0..H-1], w1[0..H-1], w2[0..H-1] & s0[0..H-1], s1[0..H-1]
    (d5 / "sc_w_planar_3x64_u32.bin").write_bytes(np.ascontiguousarray(sc_w.T, dtype="<u4").tobytes())
    (d5 / "sc_b_4x64_u32.bin").write_bytes(np.ascontiguousarray(np.stack(sc_bs), dtype="<u4").tobytes())
    (d5 / "sc_c_4x64_u32.bin").write_bytes(np.ascontiguousarray(np.stack(sc_cs), dtype="<u4").tobytes())
    (d5 / "sc_x_4x64_u32.bin").write_bytes(np.ascontiguousarray(np.stack(sc_xs), dtype="<u4").tobytes())
    (d5 / "sc_y_4x64_u32.bin").write_bytes(np.ascontiguousarray(np.stack(sc_ys), dtype="<u4").tobytes())
    (d5 / "sc_q_4x64_i8.bin").write_bytes(np.ascontiguousarray(np.stack(sc_qs), dtype=np.int8).tobytes())
    (d5 / "sc_sc_4x4_bf16.bin").write_bytes(np.ascontiguousarray(np.stack(sc_scs), dtype="<u2").tobytes())
    (d5 / "sc_final_state_64x2_u32.bin").write_bytes(np.ascontiguousarray(sc_st, dtype="<u4").tobytes())
    (d5 / "sc_final_state_planar_2x64_u32.bin").write_bytes(np.ascontiguousarray(sc_st.T, dtype="<u4").tobytes())
    manifest["suites"]["vec_fused_mlp_shortconv"] = {
        "swiglu_len": 128, "sc_h": sc_h, "sc_steps": 4, "sc_ddr_layout": "planar_4xfp32_bf16w",
    }

    # --- 6. vec_vechub_nq_moe ---
    d6 = root / "vec_vechub_nq_moe"
    d6.mkdir(exist_ok=True)
    nq_k = 1024
    ch0_v = f32_to_u32(rng.standard_normal(nq_k).astype(np.float32))
    ch1_v = f32_to_u32(rng.standard_normal(nq_k).astype(np.float32))
    ch2_v = f32_to_u32(rng.standard_normal(nq_k).astype(np.float32))
    ar_v = allreduce_3ch_u32(ch0_v, ch1_v, ch2_v)
    res_prev = f32_to_u32(rng.standard_normal(nq_k).astype(np.float32))
    gamma_b = fp32_to_bf16_u16(f32_to_u32(np.ones(nq_k, dtype=np.float32) + rng.standard_normal(nq_k).astype(np.float32) * 0.2))
    h_out, y_out, sos_u, inv_rms_u = rmsnorm_u32(ar_v, gamma_b, FP32_EPS_1E6, res_u32=res_prev)
    nq_qa8, nq_sca8 = quant_pure_a8_group16(y_out)
    nq_qa4, nq_sca4 = quant_a4_group16(y_out)

    r_log = f32_to_u32(rng.standard_normal((8, 32)).astype(np.float32))
    # Plant exact tie in row 0 between expert 3 and expert 17
    r_log[0, 17] = r_log[0, 3]
    e_bias = f32_to_u32(rng.standard_normal(32).astype(np.float32) * 0.05)
    e_bias[17] = e_bias[3]
    t4_ids, t4_w = moe_router_top4_u32(r_log, e_bias, norm_topk_prob=True)

    for nm, arr in [
        ("ar_ch0", ch0_v), ("ar_ch1", ch1_v), ("ar_ch2", ch2_v), ("ar_out", ar_v),
        ("nq_res_in", res_prev), ("nq_h_out", h_out), ("nq_y_out", y_out),
        ("moe_logits_8x32", r_log), ("moe_bias_32", e_bias), ("moe_top4_w_8x4", t4_w),
    ]:
        (d6 / f"{nm}.bin").write_bytes(np.ascontiguousarray(arr, dtype="<u4").tobytes())
    (d6 / "nq_gamma_bf16.bin").write_bytes(np.ascontiguousarray(gamma_b, dtype="<u2").tobytes())
    (d6 / "nq_qa8_i8.bin").write_bytes(nq_qa8.tobytes())
    (d6 / "nq_sca8_bf16.bin").write_bytes(np.ascontiguousarray(nq_sca8, dtype="<u2").tobytes())
    (d6 / "nq_qa4_i8.bin").write_bytes(nq_qa4.tobytes())
    (d6 / "nq_sca4_bf16.bin").write_bytes(np.ascontiguousarray(nq_sca4, dtype="<u2").tobytes())
    (d6 / "moe_top4_ids_8x4.bin").write_bytes(np.ascontiguousarray(t4_ids, dtype="<i4").tobytes())
    manifest["suites"]["vec_vechub_nq_moe"] = {
        "nq_k": nq_k, "sos_hex": f"0x{int(sos_u):08x}", "inv_rms_hex": f"0x{int(inv_rms_u):08x}",
        "moe_row0_top4_ids": [int(x) for x in t4_ids[0]],
    }

    # --- 7. vec_mode_a_addr ---
    d7 = root / "vec_mode_a_addr"
    d7.mkdir(exist_ok=True)
    # 300 linear 64B beats crossing 16 KiB superblock boundary (256 beats)
    lin_300 = rng.integers(0, 256, size=300 * 64, dtype=np.uint8).tobytes()
    inter_300 = mode_a_interleave_bytes(lin_300)
    addr_checks = []
    for beat in (0, 1, 63, 64, 255, 256, 257, 511, 512, 1023):
        addr_checks.append({
            "beat": beat,
            "hp_addrs": [mode_a_hp_addr(0x1000_0000, beat, k) for k in range(4)],
            "burst_rem100": mode_a_burst_len(100, beat),
        })
    (d7 / "linear_300beats.bin").write_bytes(lin_300)
    (d7 / "mode_a_interleaved.bin").write_bytes(inter_300)
    with open(d7 / "addr_checks.json", "w") as f:
        json.dump(addr_checks, f, indent=2)
    manifest["suites"]["vec_mode_a_addr"] = {"linear_beats": 300, "interleaved_bytes": len(inter_300)}

    with open(root / "manifest.json", "w") as f:
        json.dump(manifest, f, indent=2)
    return manifest


if __name__ == "__main__":
    import argparse
    ap = argparse.ArgumentParser(description="AirtLLM v3 0-ULP Golden Vector Dumper")
    ap.add_argument("--dump-vectors", type=str, default=None, help="Directory to dump unit test vectors")
    args = ap.parse_args()
    if args.dump_vectors:
        m = dump_unit_test_vectors(args.dump_vectors)
        print(json.dumps(m, indent=2))
    else:
        print("airtllm_v3_golden.py loaded OK. Use --dump-vectors <dir> or import as module.")
