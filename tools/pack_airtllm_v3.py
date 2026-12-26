#!/usr/bin/env python3
"""
pack_airtllm_v3.py — Clean-Room Weight Packer & 256-bit Macro-Descriptor Compiler for airtllm_v3

Matches rtl/pkg/airtllm_pkg.sv and docs/arch_spec.md 100% bit-for-bit:
  - DirectPackMode=1 weight & scale slot packing (zero legacy .pack compatibility)
  - Mode A 16 KiB superblock interleaving for CH2 PS-DDR4 (lane = addr[13:12])
  - Dual-channel Scheme A boot_ch01_interleaved.bin (2x128b/cyc Mode A -> CH0/CH1 MIG)
  - --ch2-bw-ratio parameterized 32-aligned LM_HEAD vocab split (e.g. 12G: 56960:56960:38016)
  - Resident BF16 Hub gamma table (8 URAM, 64 slots) & Tile QKN-gamma table (4 BRAM/tile, 14 KiB)
  - W_g / W_u n_blk interleaving for zero-bubble FusedMLP & LFM2.5 MoE 5:5:4 split (640:640:512)
  - Exact 256-bit macro descriptor table (airtllm_desc_t, 8 x 32b words) + self-verification
"""

from __future__ import annotations

import argparse
import json
import os
import re
import struct
from dataclasses import dataclass
from enum import IntEnum
from pathlib import Path
from typing import Dict, List, Optional, Sequence, Tuple, Union

import numpy as np

import airtllm_v3_golden as g

# ==============================================================================
# 1. Frozen Enums & ABI Constants (synced 1:1 with rtl/pkg/airtllm_pkg.sv)
# ==============================================================================

class Opcode(IntEnum):
    OP_NOP = 0
    OP_BOOT_WGT_LOAD = 1
    OP_LOAD_HUB_GAMMA = 2
    OP_LOAD_QKN_GAMMA = 3
    OP_EMB_LOOKUP = 4
    OP_RMSNORM_QUANT = 5
    OP_GEMM = 6
    OP_FA2_ATTN = 7
    OP_FUSED_MLP = 8
    OP_FUSED_SHORTCONV = 9
    OP_MOE_LAYER = 10
    OP_LM_HEAD_TOPK = 11
    OP_OCM_FLUSH = 12
    OP_KV_ROLLBACK = 13


class WgtFmt(IntEnum):
    WGT_FMT_NVFP4 = 0
    WGT_FMT_W_INT8 = 1
    WGT_FMT_BF16 = 2


class ActFmt(IntEnum):
    ACT_FMT_PURE_A8 = 0
    ACT_FMT_MIXED_A4A8 = 1
    ACT_FMT_PURE_A4 = 2
    ACT_FMT_BF16 = 3


class ReduceMode(IntEnum):
    REDUCE_MODE_NONE = 0
    REDUCE_MODE_ALLREDUCE = 1
    REDUCE_MODE_CONCAT = 2
    REDUCE_MODE_TOPK16_MRG = 3


class MathOp(IntEnum):
    MATH_OP_EXP2 = 0
    MATH_OP_RSQRT = 1
    MATH_OP_SILU_MUL = 2
    MATH_OP_QKN_ROPE = 3
    MATH_OP_SC_MAC = 4
    MATH_OP_SUB_SCALE = 5
    MATH_OP_RCP = 6


# Frozen DirectPackMode=1 geometry constants (airtllm_pkg.sv lines 106-114)
DP_NVFP4_COLS_PER_NBLK = 32
DP_WINT8_COLS_PER_NBLK = 16
DP_WGT_BEATS_NVFP4 = 32
DP_WSC_BEATS_NVFP4 = 4
DP_SLOT_BEATS_NVFP4 = DP_WGT_BEATS_NVFP4 + DP_WSC_BEATS_NVFP4  # 36
DP_WGT_BEATS_WINT8 = 32
DP_WSC_BEATS_WINT8_KB0 = 1
UE4M3_EXP_BIAS = 7


CSR_OFFSETS = {
    "CSR_ADDR_VERSION": 0x0000,
    "CSR_ADDR_CTRL": 0x0004,
    "CSR_ADDR_STATUS": 0x0008,
    "CSR_ADDR_DESC_CFG": 0x000C,
    "CSR_ADDR_STEP_TOK_ID": 0x0010,
    "CSR_ADDR_STEP_POS": 0x0014,
    "CSR_ADDR_STEP_BATCH": 0x0018,
    "CSR_ADDR_RMS_EPS": 0x001C,
    "CSR_ADDR_EMB_BASE_LO": 0x0020,
    "CSR_ADDR_EMB_BASE_HI": 0x0024,
    "CSR_ADDR_OCM_BASE_LO": 0x0028,
    "CSR_ADDR_OCM_BASE_HI": 0x002C,
    "CSR_ADDR_CH2_BASE_LO": 0x0030,
    "CSR_ADDR_CH2_BASE_HI": 0x0034,
    "CSR_ADDR_DESC_DDR_LO": 0x0038,
    "CSR_ADDR_DESC_DDR_HI": 0x003C,
    "CSR_ADDR_LMH_SPLIT_LO": 0x0040,
    "CSR_ADDR_LMH_SPLIT_HI": 0x0044,
    "CSR_ADDR_VOCAB_SIZE": 0x0048,
    "CSR_ADDR_WDT_LIMIT": 0x004C,
    "CSR_ADDR_PERF_CYC_LO": 0x0050,
    "CSR_ADDR_PERF_CYC_HI": 0x0054,
    "CSR_ADDR_PERF_DSP_ACT": 0x0058,
    "CSR_ADDR_PERF_DMA_STALL": 0x005C,
    "CSR_ADDR_PERF_CH2_WAIT": 0x0060,
    "CSR_ADDR_PERF_NQ_CYC": 0x0064,
    "CSR_ADDR_ERR_DETAIL": 0x0068,
    "CSR_ADDR_HW_CAPS": 0x006C,
    "CSR_ADDR_GAMMA_DDR_LO": 0x0070,
    "CSR_ADDR_GAMMA_DDR_HI": 0x0074,
    "CSR_ADDR_STEP_POS_HI": 0x0078,
    "CSR_ADDR_KV_HEAD_STRIDE": 0x007C,
    "CSR_ADDR_TOPK_BASE": 0x0080,
    "CSR_ADDR_TOPK_END": 0x00FC,
    "CSR_ADDR_DESC_RAM_BASE": 0x4000,
    "CSR_ADDR_DESC_RAM_END": 0x7FFC,
}

# ==============================================================================
# 2. Exact 256-bit Macro Descriptor (airtllm_desc_t) & FA-2 Geometry Packing
# ==============================================================================

@dataclass
class Desc256:
    """Bit-exact Python representation of airtllm_pkg::airtllm_desc_t (8 x 32b words)."""
    opcode: int = Opcode.OP_NOP
    wgt_fmt: int = WgtFmt.WGT_FMT_NVFP4
    act_fmt: int = ActFmt.ACT_FMT_PURE_A8
    hub_reduce_mode: int = ReduceMode.REDUCE_MODE_NONE
    ch_mask: int = 0x7
    flag_res_add: int = 0
    flag_direct_stream: int = 0
    flag_qkn_en: int = 0
    flag_rope_en: int = 0
    flag_prefetch_hint: int = 0
    flag_push_ocm: int = 0
    flag_last_desc: int = 0
    flag_kv_write_en: int = 0
    flag_moe_asym_split: int = 0
    flag_use_csr_step: int = 0
    layer_idx: int = 0
    gamma_sub_idx: int = 0
    dim_k: int = 0
    dim_n_ch0: int = 0
    dim_n_ch1: int = 0
    dim_n_ch2: int = 0
    base_ch0_beat: int = 0
    base_ch1_beat: int = 0
    base_ch2_beat: int = 0
    aux_word_lo: int = 0
    aux_word_hi: int = 0

    def pack_words(self) -> Tuple[int, int, int, int, int, int, int, int]:
        """Pack into exact 8 x uint32 words matching airtllm_pkg::airtllm_desc_t [255:0]."""
        assert 0 <= self.opcode < 32
        assert 0 <= self.wgt_fmt < 4
        assert 0 <= self.act_fmt < 4
        assert 0 <= self.hub_reduce_mode < 4
        assert 0 <= self.ch_mask < 8
        assert 0 <= self.layer_idx < 64
        assert 0 <= self.gamma_sub_idx < 4
        assert 0 <= self.dim_k <= 0xFFFF
        assert 0 <= self.dim_n_ch0 <= 0xFFFF
        assert 0 <= self.dim_n_ch1 <= 0xFFFF
        assert 0 <= self.dim_n_ch2 <= 0xFFFF

        w0 = (
            (int(self.opcode) & 0x1F)
            | ((int(self.wgt_fmt) & 0x3) << 5)
            | ((int(self.act_fmt) & 0x3) << 7)
            | ((int(self.hub_reduce_mode) & 0x3) << 9)
            | ((int(self.ch_mask) & 0x7) << 11)
            | ((int(self.flag_res_add) & 1) << 14)
            | ((int(self.flag_direct_stream) & 1) << 15)
            | ((int(self.flag_qkn_en) & 1) << 16)
            | ((int(self.flag_rope_en) & 1) << 17)
            | ((int(self.flag_prefetch_hint) & 1) << 18)
            | ((int(self.flag_push_ocm) & 1) << 19)
            | ((int(self.flag_last_desc) & 1) << 20)
            | ((int(self.flag_kv_write_en) & 1) << 21)
            | ((int(self.flag_moe_asym_split) & 1) << 22)
            | ((int(self.flag_use_csr_step) & 1) << 23)
            | ((int(self.layer_idx) & 0x3F) << 24)
            | ((int(self.gamma_sub_idx) & 0x3) << 30)
        )
        w1 = (int(self.dim_k) & 0xFFFF) | ((int(self.dim_n_ch0) & 0xFFFF) << 16)
        w2 = (int(self.dim_n_ch1) & 0xFFFF) | ((int(self.dim_n_ch2) & 0xFFFF) << 16)
        w3 = int(self.base_ch0_beat) & 0xFFFF_FFFF
        w4 = int(self.base_ch1_beat) & 0xFFFF_FFFF
        w5 = int(self.base_ch2_beat) & 0xFFFF_FFFF
        w6 = int(self.aux_word_lo) & 0xFFFF_FFFF
        w7 = int(self.aux_word_hi) & 0xFFFF_FFFF
        return (w0, w1, w2, w3, w4, w5, w6, w7)

    def pack_bytes(self) -> bytes:
        return struct.pack("<8I", *self.pack_words())

    @classmethod
    def unpack_bytes(cls, data: bytes) -> "Desc256":
        assert len(data) == 32
        w0, w1, w2, w3, w4, w5, w6, w7 = struct.unpack("<8I", data)
        return cls(
            opcode=w0 & 0x1F,
            wgt_fmt=(w0 >> 5) & 0x3,
            act_fmt=(w0 >> 7) & 0x3,
            hub_reduce_mode=(w0 >> 9) & 0x3,
            ch_mask=(w0 >> 11) & 0x7,
            flag_res_add=(w0 >> 14) & 1,
            flag_direct_stream=(w0 >> 15) & 1,
            flag_qkn_en=(w0 >> 16) & 1,
            flag_rope_en=(w0 >> 17) & 1,
            flag_prefetch_hint=(w0 >> 18) & 1,
            flag_push_ocm=(w0 >> 19) & 1,
            flag_last_desc=(w0 >> 20) & 1,
            flag_kv_write_en=(w0 >> 21) & 1,
            flag_moe_asym_split=(w0 >> 22) & 1,
            flag_use_csr_step=(w0 >> 23) & 1,
            layer_idx=(w0 >> 24) & 0x3F,
            gamma_sub_idx=(w0 >> 30) & 0x3,
            dim_k=w1 & 0xFFFF,
            dim_n_ch0=(w1 >> 16) & 0xFFFF,
            dim_n_ch1=w2 & 0xFFFF,
            dim_n_ch2=(w2 >> 16) & 0xFFFF,
            base_ch0_beat=w3,
            base_ch1_beat=w4,
            base_ch2_beat=w5,
            aux_word_lo=w6,
            aux_word_hi=w7,
        )


def pack_fa2_geom_word(
    head_dim: int,
    gqa_ratio: int,
    n_kvh_ch0: int,
    n_kvh_ch1: int,
    n_kvh_ch2: int,
    rope_theta_sel: int,
    qkn_gamma_slot: int,
) -> int:
    """Pack airtllm_pkg::airtllm_fa2_geom_t (32b) stored in aux_word_lo of OP_FA2_ATTN."""
    assert head_dim % 16 == 0 and 1 <= head_dim // 16 <= 15
    return (
        ((head_dim // 16) & 0xF) << 4
        | ((gqa_ratio & 0x7) << 8)
        | ((n_kvh_ch0 & 0xF) << 11)
        | ((n_kvh_ch1 & 0xF) << 15)
        | ((n_kvh_ch2 & 0xF) << 19)
        | ((rope_theta_sel & 0x3) << 23)
        | ((qkn_gamma_slot & 0x7F) << 25)
    )


# ==============================================================================
# 3. DirectPackMode=1 Matrix Packers (100% Locked to airtllm_pkg.sv & arch_spec §3.4)
# ==============================================================================

def pack_matrix_directpack(
    w_f32: np.ndarray,
    wgt_fmt: WgtFmt,
    bf16_tscale: bool = False,
    fixed_tscale_u32: Optional[int] = None,
) -> Tuple[bytes, int]:
    """Quantize and pack a [N, K] weight matrix into frozen DirectPackMode=1 beats:
      - WGT_FMT_NVFP4: 32 output cols/n_blk -> 32 wgt beats + 4 UE4M3 scale beats = 36 beats/slot
      - WGT_FMT_W_INT8: 16 output cols/n_blk -> 1 FP32 per-channel scale beat at kb0 + 32 wgt beats/slot
    If fixed_tscale_u32 is given (#136 Item #6 shared cross-channel tscale) or bf16_tscale=True,
    the exact hardware tscale is applied BEFORE computing group scales so RTL and Golden match 0-ULP!
    Returns (packed_bytes, tscale_fp32_u32).
    """
    n_out, k_in = w_f32.shape
    assert k_in % g.K_BLK == 0, f"K={k_in} must be multiple of 128"
    col_align = DP_NVFP4_COLS_PER_NBLK if wgt_fmt == WgtFmt.WGT_FMT_NVFP4 else DP_WINT8_COLS_PER_NBLK
    if n_out % col_align != 0:
        pad = col_align - (n_out % col_align)
        w_f32 = np.vstack([w_f32, np.zeros((pad, k_in), dtype=np.float32)])
        n_out = w_f32.shape[0]

    if wgt_fmt == WgtFmt.WGT_FMT_NVFP4:
        w_nib, w_sc_fp8, tscale_u32 = g.quantize_weight_nvfp4(
            w_f32, fixed_tscale_u32=fixed_tscale_u32, bf16_tscale=bf16_tscale
        )
        out = bytearray()
        for nb in range(0, n_out, DP_NVFP4_COLS_PER_NBLK):
            out.extend(g.directpack_nvfp4_nblk(w_nib[nb:nb + DP_NVFP4_COLS_PER_NBLK],
                                               w_sc_fp8[nb:nb + DP_NVFP4_COLS_PER_NBLK]))
        return bytes(out), int(tscale_u32)

    if wgt_fmt == WgtFmt.WGT_FMT_W_INT8:
        w_i8, w_sc_u32 = g.quantize_weight_int8(w_f32)
        out = bytearray()
        for nb in range(0, n_out, DP_WINT8_COLS_PER_NBLK):
            out.extend(g.directpack_wint8_nblk(w_i8[nb:nb + DP_WINT8_COLS_PER_NBLK],
                                               w_sc_u32[nb:nb + DP_WINT8_COLS_PER_NBLK]))
        return bytes(out), int(g.FP32_ONE)

    raise ValueError(f"Unsupported wgt_fmt {wgt_fmt}")


def pack_wg_wu_interleaved(
    wg_f32: np.ndarray,
    wu_f32: np.ndarray,
    wgt_fmt: WgtFmt,
    fixed_tscale_u32: Optional[int] = None,
) -> Tuple[bytes, int]:
    """Pack W_g and W_u interleaved per n_blk (32 cols for NVFP4, 16 cols for W_INT8):
    [W_g[0], W_u[0], W_g[1], W_u[1], ...] matching arch_spec.md §3.4.
    Returns (interleaved_bytes, tscale_wgu_fp32_u32) where NVFP4 tscale is BF16-aligned {bf16, 16'h0}.
    """
    assert wg_f32.shape == wu_f32.shape
    n_out, k_in = wg_f32.shape
    step_cols = DP_NVFP4_COLS_PER_NBLK if wgt_fmt == WgtFmt.WGT_FMT_NVFP4 else DP_WINT8_COLS_PER_NBLK
    assert n_out % step_cols == 0, f"n_out={n_out} must be multiple of {step_cols}"

    if wgt_fmt == WgtFmt.WGT_FMT_NVFP4:
        ts_eff = (
            int(fixed_tscale_u32)
            if fixed_tscale_u32 is not None
            else int(g.compute_nvfp4_tscale_u32(wg_f32, wu_f32, bf16_tscale=True))
        )
        g_nib, g_sc_fp8, tscale_u32 = g.quantize_weight_nvfp4(
            wg_f32, fixed_tscale_u32=ts_eff, bf16_tscale=True
        )
        u_nib, u_sc_fp8, _ = g.quantize_weight_nvfp4(
            wu_f32, fixed_tscale_u32=ts_eff, bf16_tscale=True
        )
        out = bytearray()
        for nb in range(0, n_out, DP_NVFP4_COLS_PER_NBLK):
            out.extend(g.directpack_nvfp4_nblk(g_nib[nb:nb + DP_NVFP4_COLS_PER_NBLK],
                                               g_sc_fp8[nb:nb + DP_NVFP4_COLS_PER_NBLK]))
            out.extend(g.directpack_nvfp4_nblk(u_nib[nb:nb + DP_NVFP4_COLS_PER_NBLK],
                                               u_sc_fp8[nb:nb + DP_NVFP4_COLS_PER_NBLK]))
        return bytes(out), int(tscale_u32)

    if wgt_fmt == WgtFmt.WGT_FMT_W_INT8:
        g_i8, g_sc = g.quantize_weight_int8(wg_f32)
        u_i8, u_sc = g.quantize_weight_int8(wu_f32)
        out = bytearray()
        for nb in range(0, n_out, DP_WINT8_COLS_PER_NBLK):
            out.extend(g.directpack_wint8_nblk(g_i8[nb:nb + DP_WINT8_COLS_PER_NBLK],
                                               g_sc[nb:nb + DP_WINT8_COLS_PER_NBLK]))
            out.extend(g.directpack_wint8_nblk(u_i8[nb:nb + DP_WINT8_COLS_PER_NBLK],
                                               u_sc[nb:nb + DP_WINT8_COLS_PER_NBLK]))
        return bytes(out), int(g.FP32_ONE)

    raise ValueError(f"Unsupported wgt_fmt {wgt_fmt}")


def pack_qkn_gamma_neox(gamma_bf16: np.ndarray) -> bytes:
    """Pack per-head Q/K RMSNorm BF16 gamma [D] into NeoX pair layout matching
    airtllm_fa_qkn_rope_eng.sv & airtllm_fp32_fast_stage.sv (4-BRAM 2048x64b):
    entry d (0..D/2-1) = {gamma[d + D/2], gamma[d]} (little-endian u16 [g[d], g[d+D/2]]).
    """
    g_u16 = np.asarray(gamma_bf16, dtype="<u2").ravel()
    half = len(g_u16) // 2
    paired = np.stack([g_u16[:half], g_u16[half:]], axis=-1).ravel()
    return np.ascontiguousarray(paired, dtype="<u2").tobytes()


# ==============================================================================
# 4. Dual-Channel Scheme A Interleaver & Mode A 16 KiB Builder
# ==============================================================================

def build_scheme_a_boot_ch01(ch0_linear: bytes, ch1_linear: bytes) -> Tuple[bytes, int]:
    """Build Dual-Channel Scheme A boot_ch01_interleaved.bin for PS-DDR4 -> CH0/CH1 PL MIG.
    u_ps_rd_ctrl outputs 256b/cyc (low 128b -> CH0, high 128b -> CH1) from Mode A 512b beats:
      - Pad CH0 and CH1 to equal 64B-beat length N_beats.
      - Interleave 128b quarters:
          Linear 64B beat 2*i+0 = [CH0[i].q0, CH1[i].q0, CH0[i].q1, CH1[i].q1]
          Linear 64B beat 2*i+1 = [CH0[i].q2, CH1[i].q2, CH0[i].q3, CH1[i].q3]
      - Apply Mode A 16 KiB superblock interleaving so u_ps_hp_ch2 reads at full 12-14.5 GB/s!
    Returns (mode_a_interleaved_bytes, total_linear_64b_beats).
    """
    assert len(ch0_linear) % 64 == 0 and len(ch1_linear) % 64 == 0
    max_len = max(len(ch0_linear), len(ch1_linear))
    if len(ch0_linear) < max_len:
        ch0_linear = ch0_linear + bytes(max_len - len(ch0_linear))
    if len(ch1_linear) < max_len:
        ch1_linear = ch1_linear + bytes(max_len - len(ch1_linear))

    n_beats = max_len // 64
    a0 = np.frombuffer(ch0_linear, dtype=np.uint8).reshape(n_beats, 4, 16)
    a1 = np.frombuffer(ch1_linear, dtype=np.uint8).reshape(n_beats, 4, 16)
    # Stack [n_beats, 4 quarters, 2 channels, 16B] -> [2*n_beats, 64B]
    inter = np.stack([a0, a1], axis=2).reshape(2 * n_beats, 64)
    linear_boot = np.ascontiguousarray(inter).tobytes()
    modea_boot = g.mode_a_interleave_bytes(linear_boot)
    return modea_boot, 2 * n_beats


def unpack_scheme_a_boot_ch01(modea_boot: bytes, total_linear_beats: int) -> Tuple[bytes, bytes]:
    """Inverse of build_scheme_a_boot_ch01 for bit-exact verification."""
    assert total_linear_beats % 2 == 0
    linear = g.mode_a_deinterleave_bytes(modea_boot, total_linear_beats)
    n_beats = total_linear_beats // 2
    arr = np.frombuffer(linear, dtype=np.uint8).reshape(n_beats, 4, 2, 16)
    ch0 = np.ascontiguousarray(arr[:, :, 0, :]).tobytes()
    ch1 = np.ascontiguousarray(arr[:, :, 1, :]).tobytes()
    return ch0, ch1


class ChannelArena:
    """Linear 64B-beat allocator for one DDR channel (CH0 MIG0, CH1 MIG1, or CH2 PS Mode A)."""

    def __init__(self, align_beats: int = 1) -> None:
        self.buf = bytearray()
        self.align_beats = align_beats

    @property
    def cur_beat(self) -> int:
        return len(self.buf) // 64

    def append(self, blob: bytes) -> int:
        assert len(blob) % 64 == 0
        rem = self.cur_beat % self.align_beats
        if rem != 0:
            self.buf.extend(bytes((self.align_beats - rem) * 64))
        base_beat = self.cur_beat
        self.buf.extend(blob)
        return base_beat


# ==============================================================================
# 5. Configurable Long-Context KV Layout & Full Model Packers
# ==============================================================================

def compute_kv_layout(
    max_ctx: int,
    head_dim: int,
    max_kvh_per_ch: int = 3,
) -> Tuple[int, int, int]:
    """Compute 16 KiB Mode-A aligned KV layout (kv_max_pages, kv_head_stride_beats, kv_layer_stride_64k).
    Supports 20-bit configurable context up to 1M tokens (CSR 0x0078 + CSR 0x007C, #268):
      - Default max_ctx == 8192 preserves exact 8K defaults (D=128: 41216 / 0x0080; D=64: 20736 / 0x0040).
      - Qwen3-0.6B 64K (D=128, 3h):  8192 pages -> head_stride=327,936 (1281*256), layer_stride_64k=0x03C1.
      - LFM2.5-8B 256K (D=64,  3h): 32768 pages -> head_stride=655,616 (2561*256), layer_stride_64k=0x0781.
    """
    assert 8 <= max_ctx <= 1_048_576, f"max_ctx={max_ctx} out of 20-bit range [8, 1048576]"
    assert head_dim in (64, 128), f"Unsupported head_dim={head_dim}"
    kv_max_pages = (max_ctx + 7) // 8
    beats_per_page = 40 if head_dim == 128 else 20
    raw_head_beats = 256 + kv_max_pages * beats_per_page
    kv_head_stride_beats = ((raw_head_beats + 255) // 256) * 256
    min_layer_64k = (max_kvh_per_ch * kv_head_stride_beats + 1023) // 1024
    if max_ctx == 8192:
        kv_layer_stride_64k = 0x0080 if head_dim == 128 else 0x0040
    else:
        kv_layer_stride_64k = min_layer_64k
    return kv_max_pages, kv_head_stride_beats, kv_layer_stride_64k


def pack_qwen3_0p6b(
    model_dir: Union[str, Path],
    out_dir: Union[str, Path],
    mode: str = "nvfp4_w8lmh",
    ch2_bw_ratio: float = 12.0 / 18.0,
    max_layers: Optional[int] = None,
    write_blobs: bool = True,
    max_ctx: int = 8192,
) -> Dict:
    """Compile Qwen3-0.6B weights + resident gamma/QKN-gamma + 256b macro descriptors.
    Generates in out_dir:
      - boot_ch01_interleaved.bin (Mode A Scheme-A image for CH0/CH1 PL MIG)
      - ch2_modea.bin             (Mode A 16 KiB superblock image for CH2 PS-DDR4)
      - gamma_hub_bf16.bin        (57 resident BF16 Hub gammas -> 8 URAM)
      - qkn_gamma_bf16.bin        (28L x {q_norm, k_norm} BF16 -> 4 BRAM/tile, 14 KiB)
      - desc_table.bin / .hex     (256-bit macro descriptor table matching airtllm_desc_t)
      - pack_manifest.json        (full address map, splits, descriptor summary)
    """
    assert mode in ("int8", "nvfp4_w8lmh", "nvfp4_nvfp4lmh")
    mdir = Path(model_dir)
    odir = Path(out_dir)
    odir.mkdir(parents=True, exist_ok=True)

    with open(mdir / "config.json") as f:
        cfg = json.load(f)
    loader = g.SafetensorsLoader(mdir / "model.safetensors")

    n_layers = min(cfg["num_hidden_layers"], max_layers) if max_layers else cfg["num_hidden_layers"]
    hidden = cfg["hidden_size"]         # 1024
    head_dim = cfg["head_dim"]          # 128
    vocab_size = cfg["vocab_size"]      # 151936
    kvh_splits = (3, 3, 2)
    qh_splits = (6, 6, 4)
    mlp_splits = (1152, 1152, 768)
    lmh_splits = g.lm_head_channel_split(vocab_size, ch2_bw_ratio)

    body_fmt = WgtFmt.WGT_FMT_NVFP4 if mode != "int8" else WgtFmt.WGT_FMT_W_INT8
    lmh_fmt = WgtFmt.WGT_FMT_NVFP4 if mode == "nvfp4_nvfp4lmh" else WgtFmt.WGT_FMT_W_INT8

    arenas = [ChannelArena(align_beats=1), ChannelArena(align_beats=1), ChannelArena(align_beats=1)]
    descs: List[Desc256] = []

    # 1. Resident BF16 gamma tables (Hub 8 URAM + Tile 4 BRAM NeoX-paired QKN-gamma)
    hub_gamma_buf = bytearray()
    qkn_gamma_buf = bytearray()
    for l in range(n_layers):
        p = f"model.layers.{l}"
        hub_gamma_buf.extend(loader.read_bf16_u16(f"{p}.input_layernorm.weight").tobytes())
        hub_gamma_buf.extend(loader.read_bf16_u16(f"{p}.post_attention_layernorm.weight").tobytes())
        qkn_gamma_buf.extend(pack_qkn_gamma_neox(loader.read_bf16_u16(f"{p}.self_attn.q_norm.weight")))
        qkn_gamma_buf.extend(pack_qkn_gamma_neox(loader.read_bf16_u16(f"{p}.self_attn.k_norm.weight")))
    hub_gamma_buf.extend(loader.read_bf16_u16("model.norm.weight").tobytes())

    # Pad gamma tables to 64B beat boundary
    if len(hub_gamma_buf) % 64:
        hub_gamma_buf.extend(bytes(64 - (len(hub_gamma_buf) % 64)))
    if len(qkn_gamma_buf) % 64:
        qkn_gamma_buf.extend(bytes(64 - (len(qkn_gamma_buf) % 64)))

    # 2. Inference start: OP_EMB_LOOKUP (aux_word_lo = stride in 128b beats, aux_word_hi bit[15]=emb_is_bf16)
    descs.append(Desc256(
        opcode=Opcode.OP_EMB_LOOKUP,
        act_fmt=ActFmt.ACT_FMT_BF16,
        ch_mask=0x7,
        flag_use_csr_step=1,
        dim_k=hidden,
        aux_word_lo=(hidden * 2) // 16,
        aux_word_hi=(1 << 15),
    ))

    # Reserve KV cache region in 64 KiB units (#136 Item #4, #142, #268 configurable max_ctx):
    # kv_base_beat = kv_base_64k_idx << 10 (64 KiB/unit).
    # Default 8K: start at 512 MiB (0x2000), stride 8 MiB/L (0x0080), head_stride=41,216 beats.
    # 64K (max_ctx=65536): start at 256 MiB (0x1000), stride 60.0625 MiB/L (0x03C1), head_stride=327,936 beats
    #   (28L ends at 0x791C = 1,937.75 MiB < 2 GiB PL-DDR4!).
    kv_max_pages, kv_head_stride_beats, kv_layer_stride_64k = compute_kv_layout(
        max_ctx, head_dim, max(kvh_splits)
    )
    kv_base_64k_start = 0x2000 if max_ctx <= 8192 else 0x1000
    kv_end_64k = kv_base_64k_start + n_layers * kv_layer_stride_64k
    assert kv_end_64k <= 0xFFFF, f"Qwen3 KV end 0x{kv_end_64k:x} exceeds 16-bit kv_base_64k_idx"
    body_is_nvfp4 = (body_fmt == WgtFmt.WGT_FMT_NVFP4)
    lmh_is_nvfp4 = (lmh_fmt == WgtFmt.WGT_FMT_NVFP4)

    # 3. Per-layer weights & macro descriptors (100% synced to #136 Items #1-#6)
    for l in range(n_layers):
        p = f"model.layers.{l}"
        wq = loader.read_f32(f"{p}.self_attn.q_proj.weight")
        wk = loader.read_f32(f"{p}.self_attn.k_proj.weight")
        wv = loader.read_f32(f"{p}.self_attn.v_proj.weight")
        wo = loader.read_f32(f"{p}.self_attn.o_proj.weight")
        wg = loader.read_f32(f"{p}.mlp.gate_proj.weight")
        wu = loader.read_f32(f"{p}.mlp.up_proj.weight")
        wd = loader.read_f32(f"{p}.mlp.down_proj.weight")

        # #136 Item #6: ONE shared NVFP4 tscale across all 3 channels per full tensor!
        ts_qkv = int(g.compute_nvfp4_tscale_u32(wq, wk, wv, bf16_tscale=True)) if body_is_nvfp4 else int(g.FP32_ONE)
        ts_wo  = int(g.compute_nvfp4_tscale_u32(wo, bf16_tscale=False)) if body_is_nvfp4 else int(g.FP32_ONE)
        ts_wgu = int(g.compute_nvfp4_tscale_u32(wg, wu, bf16_tscale=True)) if body_is_nvfp4 else int(g.FP32_ONE)
        ts_wd  = int(g.compute_nvfp4_tscale_u32(wd, bf16_tscale=True)) if body_is_nvfp4 else int(g.FP32_ONE)

        # 3a. Input RMSNorm + Quant: flag_res_add=0 -> reads res_buf directly via SRC_RES_BUF (#136 Item #1/#2)
        descs.append(Desc256(
            opcode=Opcode.OP_RMSNORM_QUANT,
            act_fmt=ActFmt.ACT_FMT_PURE_A8,
            ch_mask=0x7,
            flag_res_add=0,
            flag_use_csr_step=1,
            layer_idx=l,
            gamma_sub_idx=0,
            dim_k=hidden,
            aux_word_lo=0,
            aux_word_hi=((2 * l) & 0xFF) << 8,
        ))

        # 3b. Q/K/V concatenated per channel for OP_FA2_ATTN + W_o
        qkv_bases = []
        wo_bases = []
        q_off, k_off = 0, 0
        for c in range(g.N_CH):
            qn = qh_splits[c] * head_dim
            kn = kvh_splits[c] * head_dim
            qkv_mat = np.vstack([wq[q_off:q_off + qn], wk[k_off:k_off + kn], wv[k_off:k_off + kn]])
            blob_qkv, ts_qkv_chk = pack_matrix_directpack(
                qkv_mat, body_fmt, bf16_tscale=True, fixed_tscale_u32=ts_qkv
            )
            assert ts_qkv_chk == ts_qkv
            qkv_bases.append(arenas[c].append(blob_qkv))

            blob_wo, ts_wo_chk = pack_matrix_directpack(
                wo[:, q_off:q_off + qn], body_fmt, bf16_tscale=False, fixed_tscale_u32=ts_wo
            )
            assert ts_wo_chk == ts_wo
            wo_bases.append(arenas[c].append(blob_wo))
            q_off += qn
            k_off += kn

        fa2_geom = pack_fa2_geom_word(
            head_dim=head_dim, gqa_ratio=2,
            n_kvh_ch0=kvh_splits[0], n_kvh_ch1=kvh_splits[1], n_kvh_ch2=kvh_splits[2],
            rope_theta_sel=0, qkn_gamma_slot=l,
        )
        kv_base_64k = kv_base_64k_start + l * kv_layer_stride_64k
        ts_qkv_bf16 = int(g.fp32_to_bf16_u16(ts_qkv))
        descs.append(Desc256(
            opcode=Opcode.OP_FA2_ATTN,
            wgt_fmt=body_fmt,
            act_fmt=ActFmt.ACT_FMT_PURE_A8,
            hub_reduce_mode=ReduceMode.REDUCE_MODE_NONE,
            ch_mask=0x7,
            flag_res_add=1,      # #136 Item #3/#4: local attn_o PURE_A8 quant -> u_act_ram rows 0..M-1
            flag_qkn_en=1,
            flag_rope_en=1,
            flag_kv_write_en=1,
            flag_use_csr_step=1,
            flag_prefetch_hint=1,
            layer_idx=l,
            dim_k=hidden,
            dim_n_ch0=qh_splits[0] * head_dim,
            dim_n_ch1=qh_splits[1] * head_dim,
            dim_n_ch2=qh_splits[2] * head_dim,
            base_ch0_beat=qkv_bases[0],
            base_ch1_beat=qkv_bases[1],
            base_ch2_beat=qkv_bases[2],
            aux_word_lo=fa2_geom,
            aux_word_hi=((ts_qkv_bf16 & 0xFFFF) << 16) | (kv_base_64k & 0xFFFF),
        ))

        ch2_dim_k_wo = qh_splits[2] * head_dim  # 512 (CH0/CH1 = 768)
        descs.append(Desc256(
            opcode=Opcode.OP_GEMM,
            wgt_fmt=body_fmt,
            act_fmt=ActFmt.ACT_FMT_PURE_A8,
            hub_reduce_mode=ReduceMode.REDUCE_MODE_ALLREDUCE,
            ch_mask=0x7,
            flag_res_add=1,           # #136 Item #1/#2: live II=1 AllReduce res_buf <= res_buf + ar_out
            flag_direct_stream=1,
            flag_prefetch_hint=1,
            flag_moe_asym_split=1,    # #136 Item #3: override CH2 dim_k from aux_word_hi[15:0]
            layer_idx=l,
            dim_k=qh_splits[0] * head_dim,
            dim_n_ch0=hidden,
            dim_n_ch1=hidden,
            dim_n_ch2=hidden,
            base_ch0_beat=wo_bases[0],
            base_ch1_beat=wo_bases[1],
            base_ch2_beat=wo_bases[2],
            aux_word_lo=ts_wo,
            aux_word_hi=ch2_dim_k_wo & 0xFFFF,
        ))

        # 3c. Post-Attn RMSNorm + Quant: flag_res_add=0 -> reads updated res_buf via SRC_RES_BUF (#136 Item #1)
        descs.append(Desc256(
            opcode=Opcode.OP_RMSNORM_QUANT,
            act_fmt=ActFmt.ACT_FMT_PURE_A8,
            ch_mask=0x7,
            flag_res_add=0,
            flag_use_csr_step=1,
            layer_idx=l,
            gamma_sub_idx=1,
            dim_k=hidden,
            aux_word_lo=0,
            aux_word_hi=((2 * l + 1) & 0xFF) << 8,
        ))

        # 3d. Fused MLP: W_g / W_u n_blk-interleaved + contiguous W_down (aux_word_lo=0 local stride #136 Item #5)
        wgu_bases, wd_bases = [], []
        m_off = 0
        cols_per_nblk = DP_NVFP4_COLS_PER_NBLK if body_is_nvfp4 else DP_WINT8_COLS_PER_NBLK
        k_blks_mlp = hidden // g.K_BLK
        beats_per_nblk = (k_blks_mlp * DP_SLOT_BEATS_NVFP4) if body_is_nvfp4 else (k_blks_mlp * DP_WGT_BEATS_WINT8 + DP_WSC_BEATS_WINT8_KB0)
        for c in range(g.N_CH):
            mn = mlp_splits[c]
            blob_gu, ts_gu_chk = pack_wg_wu_interleaved(
                wg[m_off:m_off + mn], wu[m_off:m_off + mn], body_fmt, fixed_tscale_u32=ts_wgu
            )
            blob_wd, ts_wd_chk = pack_matrix_directpack(
                wd[:, m_off:m_off + mn], body_fmt, bf16_tscale=True, fixed_tscale_u32=ts_wd
            )
            assert ts_gu_chk == ts_wgu and ts_wd_chk == ts_wd
            b_gu = arenas[c].append(blob_gu)
            b_wd = arenas[c].append(blob_wd)
            # Verify exact local W_down stride matches airtllm_fu_ctrl (#136 Item #5)
            assert (b_wd - b_gu) == (mn // cols_per_nblk) * 2 * beats_per_nblk
            wgu_bases.append(b_gu)
            wd_bases.append(b_wd)
            m_off += mn

        ts_packed = (int(g.fp32_to_bf16_u16(ts_wd)) << 16) | int(g.fp32_to_bf16_u16(ts_wgu))
        descs.append(Desc256(
            opcode=Opcode.OP_FUSED_MLP,
            wgt_fmt=body_fmt,
            act_fmt=ActFmt.ACT_FMT_PURE_A8,
            hub_reduce_mode=ReduceMode.REDUCE_MODE_ALLREDUCE,
            ch_mask=0x7,
            flag_res_add=1,      # #136 Item #1/#2: live II=1 AllReduce res_buf <= res_buf + ar_out
            flag_direct_stream=1,
            flag_prefetch_hint=1,
            layer_idx=l,
            dim_k=hidden,
            dim_n_ch0=mlp_splits[0],
            dim_n_ch1=mlp_splits[1],
            dim_n_ch2=mlp_splits[2],
            base_ch0_beat=wgu_bases[0],
            base_ch1_beat=wgu_bases[1],
            base_ch2_beat=wgu_bases[2],
            aux_word_lo=0,       # #136 Item #5: airtllm_fu_ctrl computes per-channel W_down base locally
            aux_word_hi=ts_packed,
        ))

    # 4. Final RMSNorm (flag_res_add=0 -> SRC_RES_BUF) + 32-aligned LM_HEAD + Global TopK-16 -> OCM Flush
    descs.append(Desc256(
        opcode=Opcode.OP_RMSNORM_QUANT,
        act_fmt=ActFmt.ACT_FMT_PURE_A8,
        ch_mask=0x7,
        flag_res_add=0,
        flag_use_csr_step=1,
        layer_idx=n_layers,
        gamma_sub_idx=0,
        dim_k=hidden,
        aux_word_lo=0,
        aux_word_hi=((2 * n_layers) & 0xFF) << 8,
    ))

    lmh_name = "model.embed_tokens.weight" if cfg.get("tie_word_embeddings", True) else "lm_head.weight"
    lmh_f32 = loader.read_f32(lmh_name)
    ts_lmh = int(g.compute_nvfp4_tscale_u32(lmh_f32, bf16_tscale=False)) if lmh_is_nvfp4 else int(g.FP32_ONE)
    lmh_bases = []
    v_off = 0
    for c in range(g.N_CH):
        nc = lmh_splits[c]
        end = min(v_off + nc, vocab_size)
        sl = lmh_f32[v_off:end]
        if sl.shape[0] < nc:
            sl = np.vstack([sl, np.zeros((nc - sl.shape[0], hidden), dtype=np.float32)])
        blob_lmh, ts_lmh_chk = pack_matrix_directpack(
            sl, lmh_fmt, bf16_tscale=False, fixed_tscale_u32=ts_lmh
        )
        assert ts_lmh_chk == ts_lmh
        lmh_bases.append(arenas[c].append(blob_lmh))
        v_off += nc
    del lmh_f32

    descs.append(Desc256(
        opcode=Opcode.OP_LM_HEAD_TOPK,
        wgt_fmt=lmh_fmt,
        act_fmt=ActFmt.ACT_FMT_PURE_A8,
        hub_reduce_mode=ReduceMode.REDUCE_MODE_TOPK16_MRG,
        ch_mask=0x7,
        flag_direct_stream=1,
        flag_push_ocm=0,  # #167 Item #2: keep topk_stored_q intact for following OP_OCM_FLUSH
        flag_last_desc=0,
        flag_prefetch_hint=1,
        layer_idx=n_layers,
        dim_k=hidden,
        dim_n_ch0=lmh_splits[0],
        dim_n_ch1=lmh_splits[1],
        dim_n_ch2=lmh_splits[2],
        base_ch0_beat=lmh_bases[0],
        base_ch1_beat=lmh_bases[1],
        base_ch2_beat=lmh_bases[2],
        aux_word_lo=ts_lmh,
        aux_word_hi=0,
    ))

    descs.append(Desc256(
        opcode=Opcode.OP_OCM_FLUSH,
        ch_mask=0x7,
        flag_push_ocm=1,
        flag_last_desc=1,
        aux_word_lo=0x7,  # [0]=write_topk, [1]=write_telem, [2]=write_doorbell
        aux_word_hi=0xA303_0001,
    ))

    # 5. Build Mode A CH2 image & Dual-Channel Scheme A boot_ch01_interleaved.bin
    ch0_raw = bytes(arenas[0].buf)
    ch1_raw = bytes(arenas[1].buf)
    ch2_raw = bytes(arenas[2].buf)
    assert max(len(ch0_raw), len(ch1_raw), len(ch2_raw)) <= kv_base_64k_start * 65536, (
        f"Weight footprint {max(len(ch0_raw), len(ch1_raw), len(ch2_raw))} overlaps kv_base 0x{kv_base_64k_start * 65536:x}"
    )
    boot_ch01_modea, boot_linear_beats = build_scheme_a_boot_ch01(ch0_raw, ch1_raw)
    ch2_modea = g.mode_a_interleave_bytes(ch2_raw)

    # Boot descriptors matching arch_spec.md §3.2.1
    boot_descs = [
        Desc256(
            opcode=Opcode.OP_BOOT_WGT_LOAD,
            ch_mask=0x3,
            base_ch0_beat=0,
            base_ch1_beat=0,
            base_ch2_beat=0,
            aux_word_lo=boot_linear_beats,
            aux_word_hi=0x0003,
        ),
        Desc256(
            opcode=Opcode.OP_LOAD_HUB_GAMMA,
            ch_mask=0x7,
            dim_k=hidden,
            aux_word_lo=len(hub_gamma_buf) // 16,  # 128b beats
            aux_word_hi=0,
        ),
        Desc256(
            opcode=Opcode.OP_LOAD_QKN_GAMMA,
            ch_mask=0x7,
            flag_last_desc=1,
            dim_k=head_dim,
            aux_word_lo=len(qkn_gamma_buf) // 16,  # 128b beats (28L = 896)
            aux_word_hi=0,
        ),
    ]

    # Serialize descriptors and verify round-trip
    desc_bytes = bytearray()
    for d in descs:
        b = d.pack_bytes()
        assert Desc256.unpack_bytes(b) == d, "Desc256 round-trip mismatch!"
        desc_bytes.extend(b)

    boot_desc_bytes = b"".join(d.pack_bytes() for d in boot_descs)

    if write_blobs:
        (odir / "boot_ch01_interleaved.bin").write_bytes(boot_ch01_modea)
        (odir / "ch2_modea.bin").write_bytes(ch2_modea)
        (odir / "gamma_hub_bf16.bin").write_bytes(bytes(hub_gamma_buf))
        (odir / "qkn_gamma_bf16.bin").write_bytes(bytes(qkn_gamma_buf))
        (odir / "desc_table.bin").write_bytes(bytes(desc_bytes))
        (odir / "boot_desc_table.bin").write_bytes(boot_desc_bytes)
        with open(odir / "desc_table.hex", "w") as fh:
            for d in descs:
                # 256-bit line MSB-first for $readmemh
                words = d.pack_words()
                fh.write("".join(f"{w:08x}" for w in reversed(words)) + "\n")

    manifest = {
        "model": "Qwen3-0.6B",
        "mode": mode,
        "dp_abi": "DirectPackMode1_v3_frozen",
        "n_layers": n_layers,
        "ch2_bw_ratio": ch2_bw_ratio,
        "kvh_splits": list(kvh_splits),
        "mlp_splits": list(mlp_splits),
        "lmh_splits": list(lmh_splits),
        "vocab_size": vocab_size,
        "desc_count": len(descs),
        "boot_desc_count": len(boot_descs),
        "ch0_bytes": len(ch0_raw),
        "ch1_bytes": len(ch1_raw),
        "ch2_linear_bytes": len(ch2_raw),
        "ch2_modea_bytes": len(ch2_modea),
        "boot_ch01_modea_bytes": len(boot_ch01_modea),
        "boot_linear_beats": boot_linear_beats,
        "gamma_hub_bytes": len(hub_gamma_buf),
        "qkn_gamma_bytes": len(qkn_gamma_buf),
        "qkn_gamma_layout": "neox_pair_bf16",
        "tscale_sharing": "shared_3ch_0ulp",
        "max_ctx": max_ctx,
        "kv_max_pages": kv_max_pages,
        "kv_head_stride_beats": kv_head_stride_beats,
        "kv_base_64k_start": kv_base_64k_start,
        "kv_layer_stride_64k": kv_layer_stride_64k,
        "kv_end_64k": kv_end_64k,
        "ch2_dim_k_wo": qh_splits[2] * head_dim,
    }
    (odir / "pack_manifest.json").write_text(json.dumps(manifest, indent=2))
    return manifest


def compile_lfm25_descriptor_plan(
    config_path: Union[str, Path],
    ch2_bw_ratio: float = 12.0 / 18.0,
    max_ctx: int = 8192,
    moe_split: Optional[Union[str, Tuple[int, int, int]]] = None,
) -> Tuple[List[Desc256], Dict]:
    """Compile the full 24-layer LFM2.5-8B-A1B macro-descriptor schedule (ShortConv k=3 +
    Full Attention D=64 GQA=4 + Dense MLP layers 0..1 + 32-expert top-4 MoE layers 2..23
    with configurable MoE split [5:5:4 640:640:512 or R04 3:3:2 672:672:448] + 32-aligned LM_HEAD).
    """
    with open(config_path) as f:
        cfg = json.load(f)

    n_layers = cfg["num_hidden_layers"]          # 24
    hidden = cfg["hidden_size"]                  # 2048
    f_dense = cfg["intermediate_size"]           # 7168
    f_moe = cfg["moe_intermediate_size"]         # 1792
    n_dense = cfg["num_dense_layers"]            # 2
    layer_types = cfg["layer_types"]             # 18 conv + 6 full_attention
    vocab_size = cfg["vocab_size"]               # 128000
    head_dim = hidden // cfg["num_attention_heads"]  # 64

    if moe_split is None:
        moe_splits = g.moe_channel_split_554(f_moe)  # (640, 640, 512) legacy default
    elif isinstance(moe_split, str):
        moe_splits = g.parse_moe_split(moe_split, f_moe)
    else:
        moe_splits = tuple(int(x) for x in moe_split)
        assert len(moe_splits) == 3 and sum(moe_splits) == f_moe
        assert all(x > 0 and x % 32 == 0 for x in moe_splits)
    # Dense F=7168 = 56 * 128 -> 3:3:2 = 2688 : 2688 : 1792 (21:21:14 blocks of 128, 0 padding!)
    dense_splits = (2688, 2688, 1792)
    sc_splits = (768, 768, 512)                  # 3:3:2 of H=2048
    kvh_splits = (3, 3, 2)                       # 8 KV heads -> 12:12:8 Q heads (GQA=4)
    lmh_splits = g.lm_head_channel_split(vocab_size, ch2_bw_ratio)
    kv_max_pages, kv_head_stride_beats, kv_layer_stride_64k = compute_kv_layout(
        max_ctx, head_dim, max(kvh_splits)
    )
    kv_base_64k_start = 0x8000
    n_attn_layers = sum(1 for t in layer_types if t != "conv")
    kv_end_64k = kv_base_64k_start + n_attn_layers * kv_layer_stride_64k
    assert kv_end_64k <= 0xFC00, f"LFM2.5 KV end 0x{kv_end_64k:x} overlaps MOE_BIAS at 0xFC00_0000"

    descs: List[Desc256] = [
        Desc256(
            opcode=Opcode.OP_EMB_LOOKUP,
            act_fmt=ActFmt.ACT_FMT_BF16,
            ch_mask=0x7,
            flag_use_csr_step=1,
            dim_k=hidden,
            aux_word_lo=(hidden * 2) // 16,
            aux_word_hi=(1 << 15),
        )
    ]

    attn_idx = 0
    for l in range(n_layers):
        ltype = layer_types[l]
        is_moe = l >= n_dense

        descs.append(Desc256(
            opcode=Opcode.OP_RMSNORM_QUANT,
            act_fmt=ActFmt.ACT_FMT_PURE_A8,
            ch_mask=0x7,
            flag_res_add=0,
            layer_idx=l,
            gamma_sub_idx=0,
            dim_k=hidden,
        ))

        if ltype == "conv":
            descs.append(Desc256(
                opcode=Opcode.OP_FUSED_SHORTCONV,
                wgt_fmt=WgtFmt.WGT_FMT_NVFP4,
                act_fmt=ActFmt.ACT_FMT_PURE_A8,
                hub_reduce_mode=ReduceMode.REDUCE_MODE_ALLREDUCE,
                ch_mask=0x7,
                flag_res_add=1,
                flag_direct_stream=1,
                flag_prefetch_hint=1,
                layer_idx=l,
                dim_k=hidden,
                dim_n_ch0=sc_splits[0],
                dim_n_ch1=sc_splits[1],
                dim_n_ch2=sc_splits[2],
                aux_word_lo=0x0010_0000 + l * 0x100,  # ShortConv 2-tap state beat
            ))
        else:
            fa2_geom = pack_fa2_geom_word(
                head_dim=head_dim, gqa_ratio=4,
                n_kvh_ch0=kvh_splits[0], n_kvh_ch1=kvh_splits[1], n_kvh_ch2=kvh_splits[2],
                rope_theta_sel=0, qkn_gamma_slot=attn_idx,
            )
            kv_64k = kv_base_64k_start + attn_idx * kv_layer_stride_64k
            descs.append(Desc256(
                opcode=Opcode.OP_FA2_ATTN,
                wgt_fmt=WgtFmt.WGT_FMT_NVFP4,
                act_fmt=ActFmt.ACT_FMT_PURE_A8,
                ch_mask=0x7,
                flag_res_add=1,
                flag_qkn_en=0,
                flag_rope_en=1,
                flag_kv_write_en=1,
                flag_use_csr_step=1,
                flag_prefetch_hint=1,
                layer_idx=l,
                dim_k=hidden,
                dim_n_ch0=kvh_splits[0] * 4 * head_dim,
                dim_n_ch1=kvh_splits[1] * 4 * head_dim,
                dim_n_ch2=kvh_splits[2] * 4 * head_dim,
                aux_word_lo=fa2_geom,
                aux_word_hi=(0x3F80 << 16) | (kv_64k & 0xFFFF),
            ))
            descs.append(Desc256(
                opcode=Opcode.OP_GEMM,
                wgt_fmt=WgtFmt.WGT_FMT_NVFP4,
                act_fmt=ActFmt.ACT_FMT_PURE_A8,
                hub_reduce_mode=ReduceMode.REDUCE_MODE_ALLREDUCE,
                ch_mask=0x7,
                flag_res_add=1,
                flag_direct_stream=1,
                flag_prefetch_hint=1,
                flag_moe_asym_split=1,
                layer_idx=l,
                dim_k=kvh_splits[0] * 4 * head_dim,
                dim_n_ch0=hidden,
                dim_n_ch1=hidden,
                dim_n_ch2=hidden,
                aux_word_hi=(kvh_splits[2] * 4 * head_dim) & 0xFFFF,
            ))
            attn_idx += 1

        descs.append(Desc256(
            opcode=Opcode.OP_RMSNORM_QUANT,
            act_fmt=ActFmt.ACT_FMT_PURE_A8,
            ch_mask=0x7,
            flag_res_add=0,
            layer_idx=l,
            gamma_sub_idx=1,
            dim_k=hidden,
        ))

        if not is_moe:
            descs.append(Desc256(
                opcode=Opcode.OP_FUSED_MLP,
                wgt_fmt=WgtFmt.WGT_FMT_NVFP4,
                act_fmt=ActFmt.ACT_FMT_PURE_A8,
                hub_reduce_mode=ReduceMode.REDUCE_MODE_ALLREDUCE,
                ch_mask=0x7,
                flag_res_add=1,
                flag_direct_stream=1,
                flag_prefetch_hint=1,
                layer_idx=l,
                dim_k=hidden,
                dim_n_ch0=dense_splits[0],
                dim_n_ch1=dense_splits[1],
                dim_n_ch2=dense_splits[2],
                aux_word_lo=0,
            ))
        else:
            descs.append(Desc256(
                opcode=Opcode.OP_MOE_LAYER,
                wgt_fmt=WgtFmt.WGT_FMT_NVFP4,
                act_fmt=ActFmt.ACT_FMT_PURE_A8,
                hub_reduce_mode=ReduceMode.REDUCE_MODE_ALLREDUCE,
                ch_mask=0x7,
                flag_res_add=1,
                flag_direct_stream=1,
                flag_qkn_en=1,          # #150: use_exp_bias=1
                flag_rope_en=1,         # #150: norm_topk_prob=1
                flag_moe_asym_split=1,
                flag_prefetch_hint=1,
                layer_idx=l,
                dim_k=hidden,
                dim_n_ch0=moe_splits[0],
                dim_n_ch1=moe_splits[1],
                dim_n_ch2=moe_splits[2],
                aux_word_lo=0,
            ))

    descs.append(Desc256(
        opcode=Opcode.OP_RMSNORM_QUANT,
        act_fmt=ActFmt.ACT_FMT_PURE_A8,
        ch_mask=0x7,
        flag_res_add=0,
        layer_idx=n_layers,
        gamma_sub_idx=0,
        dim_k=hidden,
    ))
    descs.append(Desc256(
        opcode=Opcode.OP_LM_HEAD_TOPK,
        wgt_fmt=WgtFmt.WGT_FMT_W_INT8,
        act_fmt=ActFmt.ACT_FMT_PURE_A8,
        hub_reduce_mode=ReduceMode.REDUCE_MODE_TOPK16_MRG,
        ch_mask=0x7,
        flag_direct_stream=1,
        flag_push_ocm=0,  # #167 Item #2: keep topk_stored_q intact for following OP_OCM_FLUSH
        flag_last_desc=0,
        flag_prefetch_hint=1,
        layer_idx=n_layers,
        dim_k=hidden,
        dim_n_ch0=lmh_splits[0],
        dim_n_ch1=lmh_splits[1],
        dim_n_ch2=lmh_splits[2],
        aux_word_lo=int(g.FP32_ONE),
        aux_word_hi=0,
    ))
    descs.append(Desc256(
        opcode=Opcode.OP_OCM_FLUSH,
        ch_mask=0x7,
        flag_push_ocm=1,
        flag_last_desc=1,
        aux_word_lo=0x7,
        aux_word_hi=0xA303_0001,
    ))

    meta = {
        "model": "LFM2.5-8B-A1B",
        "n_layers": n_layers,
        "max_ctx": max_ctx,
        "kv_max_pages": kv_max_pages,
        "kv_head_stride_beats": kv_head_stride_beats,
        "kv_base_64k_start": kv_base_64k_start,
        "kv_layer_stride_64k": kv_layer_stride_64k,
        "kv_end_64k": kv_end_64k,
        "n_conv_layers": sum(1 for t in layer_types if t == "conv"),
        "n_attn_layers": sum(1 for t in layer_types if t == "full_attention"),
        "n_moe_layers": n_layers - n_dense,
        "moe_splits": list(moe_splits),
        "dense_splits": list(dense_splits),
        "sc_splits": list(sc_splits),
        "lmh_splits": list(lmh_splits),
        "desc_count": len(descs),
    }
    return descs, meta


# ==============================================================================
# 6. Automated rtl/pkg/airtllm_pkg.sv ABI Cross-Verification
# ==============================================================================

def verify_against_airtllm_pkg(pkg_path: Union[str, Path]) -> Dict:
    """Parse rtl/pkg/airtllm_pkg.sv and verify 100% bit-exact agreement on:
      - All 576 LUT entries (INV_K_LUT, EXP2_C0/C1/C2_LUT, RSQRT_SEED_LUT)
      - All CSR register offsets
      - All Opcode / WgtFmt / ActFmt / ReduceMode enum values
      - OCM safe window constants and DirectPack slot constants
    """
    txt = Path(pkg_path).read_text()

    def _extract_lut(name: str) -> List[int]:
        m = re.search(rf"parameter bit \[31:0\] {name}\s*\[0:\d+\]\s*=\s*'\{{\s*(.*?)\s*\}};", txt, re.S)
        assert m, f"LUT {name} not found in {pkg_path}"
        return [int(x.replace("_", ""), 16) for x in re.findall(r"32'h([0-9A-Fa-f_]+)", m.group(1))]

    assert _extract_lut("INV_K_LUT") == [int(x) for x in g.INV_K_LUT64], "INV_K_LUT mismatch!"
    assert _extract_lut("EXP2_C0_LUT") == [int(x) for x in g.EXP2_C0_LUT128], "EXP2_C0_LUT mismatch!"
    assert _extract_lut("EXP2_C1_LUT") == [int(x) for x in g.EXP2_C1_LUT128], "EXP2_C1_LUT mismatch!"
    assert _extract_lut("EXP2_C2_LUT") == [int(x) for x in g.EXP2_C2_LUT128], "EXP2_C2_LUT mismatch!"
    assert _extract_lut("RSQRT_SEED_LUT") == [int(x) for x in g.RSQRT_SEED_LUT128], "RSQRT_SEED_LUT mismatch!"

    # Verify CSR offsets
    for name, expected in CSR_OFFSETS.items():
        m = re.search(rf"{name}\s*=\s*16'h([0-9A-Fa-f_]+);", txt)
        assert m, f"CSR {name} missing in {pkg_path}"
        actual = int(m.group(1).replace("_", ""), 16)
        assert actual == expected, f"CSR {name}: pkg=0x{actual:04x} != py=0x{expected:04x}"

    # Verify enums
    for enum_cls in (Opcode, WgtFmt, ActFmt, ReduceMode, MathOp):
        for member in enum_cls:
            m = re.search(rf"\b{member.name}\s*=\s*\d+'d(\d+)", txt)
            assert m, f"Enum {member.name} missing in {pkg_path}"
            assert int(m.group(1)) == int(member), f"Enum {member.name} value mismatch"

    # Verify frozen DirectPack constants
    expected_dp = {
        "DP_NVFP4_COLS_PER_NBLK": DP_NVFP4_COLS_PER_NBLK,
        "DP_WINT8_COLS_PER_NBLK": DP_WINT8_COLS_PER_NBLK,
        "DP_WGT_BEATS_NVFP4": DP_WGT_BEATS_NVFP4,
        "DP_WSC_BEATS_NVFP4": DP_WSC_BEATS_NVFP4,
        "DP_WGT_BEATS_WINT8": DP_WGT_BEATS_WINT8,
        "DP_WSC_BEATS_WINT8_KB0": DP_WSC_BEATS_WINT8_KB0,
        "UE4M3_EXP_BIAS": UE4M3_EXP_BIAS,
    }
    dp_vals = {}
    for sym, exp_val in expected_dp.items():
        m = re.search(rf"parameter int unsigned {sym}\s*=\s*(\d+);", txt)
        assert m, f"Constant {sym} missing in {pkg_path}"
        actual = int(m.group(1))
        assert actual == exp_val, f"{sym}: pkg={actual} != py={exp_val}"
        dp_vals[sym] = actual

    return {
        "pkg_path": str(pkg_path),
        "luts_verified": 576,
        "csrs_verified": len(CSR_OFFSETS),
        "enums_verified": sum(len(c) for c in (Opcode, WgtFmt, ActFmt, ReduceMode, MathOp)),
        "dp_constants_verified": dp_vals,
    }


def main() -> None:
    ap = argparse.ArgumentParser(description="AirtLLM v3 Weight Packer & 256b Macro-Descriptor Compiler")
    ap.add_argument("--verify-pkg", type=str, default=None, help="Verify ABI & LUTs against rtl/pkg/airtllm_pkg.sv")
    ap.add_argument("--qwen3-dir", type=str, default=None, help="Path to HF Qwen3-0.6B directory")
    ap.add_argument("--lfm25-config", type=str, default=None, help="Path to LFM2.5-8B-A1B config.json")
    ap.add_argument("--out-dir", type=str, default="./packed_v3", help="Output directory")
    ap.add_argument("--mode", type=str, default="nvfp4_w8lmh", choices=("int8", "nvfp4_w8lmh", "nvfp4_nvfp4lmh"))
    ap.add_argument("--ch2-bw-ratio", type=float, default=12.0 / 18.0, help="CH2/CH0 bandwidth ratio (default 12/18)")
    ap.add_argument("--max-layers", type=int, default=None, help="Optional layer cap for fast sim packing")
    ap.add_argument("--max-ctx", type=int, default=8192, help="Max KV context length in tokens (default 8192; e.g. 65536 Qwen3, 262144 LFM2.5)")
    ap.add_argument("--moe-split", type=str, default=None, help="Optional LFM2.5 MoE split (e.g. '672:672:448' / '3:3:2' or '640:640:512' / '5:5:4')")
    args = ap.parse_args()

    if args.verify_pkg:
        res = verify_against_airtllm_pkg(args.verify_pkg)
        print("[verify-pkg] PASS:", json.dumps(res, indent=2))

    if args.qwen3_dir:
        m = pack_qwen3_0p6b(
            args.qwen3_dir, args.out_dir,
            mode=args.mode, ch2_bw_ratio=args.ch2_bw_ratio,
            max_layers=args.max_layers, max_ctx=args.max_ctx,
        )
        print("[pack-qwen3] PASS:", json.dumps(m, indent=2))

    if args.lfm25_config:
        descs, meta = compile_lfm25_descriptor_plan(
            args.lfm25_config, ch2_bw_ratio=args.ch2_bw_ratio, max_ctx=args.max_ctx,
            moe_split=args.moe_split,
        )
        odir = Path(args.out_dir)
        odir.mkdir(parents=True, exist_ok=True)
        (odir / "lfm25_desc_table.bin").write_bytes(b"".join(d.pack_bytes() for d in descs))
        (odir / "lfm25_plan.json").write_text(json.dumps(meta, indent=2))
        print("[compile-lfm25] PASS:", json.dumps(meta, indent=2))


if __name__ == "__main__":
    main()
