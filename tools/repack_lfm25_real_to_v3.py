#!/usr/bin/env python3
"""
Lossless LFM2.5-8B-A1B Real-Weight Transcoder & Full-Model 0-ULP Golden Runner
for airtllm_v3 (24L LFM2.5-8B-A1B + 28L Qwen3-0.6B 16-Token Autoregressive Traces).

Capabilities:
  1. --repack-lfm25:
     Streamingly transcodes the real 5.1 GB 24-layer LFM2.5-8B-A1B packed binary
     weights + hub_aux + sc_aux + embed_tokens_bf16.bin into clean airtllm_v3
     DirectPackMode=1 images (uniform 16-col across CH0/CH1/CH2, Mode A 16 KiB CH2,
     3:3:2 Dense/SC/Attn/LMH, 5:5:4 MoE 640:640:512, NeoX-paired D=64 QKN-gamma,
     per-layer OP_LOAD_HUB_GAMMA(flag_moe_asym_split=1) MoE exp_bias, kv_base >= 2 GiB).
     Peak RAM < 600 MiB via mmap + streaming file writers.
  2. --run-lfm25-golden:
     Executes ALL 24 real layers directly against the transcoded DirectPackMode=1
     mmap images + desc_table.bin using airtllm_v3_golden.py 0-ULP kernels,
     validating real 10-tok prompt + 8-tok autoregressive English generation vs HF FP32
     and dumping per-step 0-ULP Wave 4 traces (plus M=10 Prefill parity check).
  3. --dump-qwen3-gen16:
     Runs real 28-layer Qwen3-0.6B (nvfp4_w8lmh & int8) for 5-tok prompt + 16-tok
     autoregressive generation, dumping per-step 0-ULP TopK-16 & h_fin traces vs HF FP32.
"""

from __future__ import annotations

import argparse
import gc
import json
import mmap
import os
import struct
import sys
import time
from pathlib import Path
from typing import Dict, List, Optional, Sequence, Tuple

import numpy as np

sys.path.insert(0, str(Path(__file__).resolve().parent))
import airtllm_v3_golden as g
import pack_airtllm_v3 as pk

# Source binary schema constants (for lossless transcoding of real 5.1 GB LFM2.5 pack)
SRC_N_COLS_CH01 = 16
SRC_N_COLS_CH2 = 13
SRC_HUB_AUX_PREFIX = 0x7F00_0000
SRC_OP_GEMM = 0x01
SRC_OP_FUSED_MLP = 0x02
SRC_OP_FUSED_SHORTCONV = 0x03
SRC_OP_FLASH_ATTN2 = 0x04
SRC_OP_MOE_ROUTER = 0x05
SRC_OP_RMSNORM = 0x06
SRC_OP_LM_HEAD = 0x07
SRC_OP_LOAD_AUX = 0x09
SRC_OP_HALT = 0xFF

# v3 LFM2.5 memory map constants
# Weights end around ~1.71 GiB (CH0/1) & ~1.33 GiB (CH2).
# KV cache starts at 2.00 GiB (kv_base_64k_idx = 0x8000, stride 4 MiB/layer = 0x40 -> 65,536 beats/L > 3*20,736=62,208 for D=64 8K ctx).
# MoE per-layer exp_bias lives in Mode-C PS-DDR4 at 0x00_FC00_0000 (beat 0x03F0_0000).
LFM25_KV_BASE_64K_START = 0x8000
LFM25_KV_LAYER_STRIDE_64K = 0x0040
LFM25_MOE_BIAS_PS_BASE_BEAT = 0x03F0_0000


def align_up(x: int, a: int) -> int:
    return ((x + a - 1) // a) * a


# ==============================================================================
# 1. Streaming File Writers (Linear & Mode A 16 KiB) + Fast Mode A Mmap Reader
# ==============================================================================

class StreamingLinearWriter:
    """Zero-copy-friendly streaming 64B-beat binary writer."""

    def __init__(self, path: Path) -> None:
        self.path = path
        self._fh = open(path, "wb")
        self.beat = 0

    def append(self, blob: bytes) -> int:
        assert len(blob) % 64 == 0, f"Unaligned blob size {len(blob)}"
        base = self.beat
        self._fh.write(blob)
        self.beat += len(blob) // 64
        return base

    def pad_to_align(self, align_beats: int) -> int:
        rem = self.beat % align_beats
        if rem != 0:
            pad_b = align_beats - rem
            self._fh.write(bytes(pad_b * 64))
            self.beat += pad_b
        return self.beat

    def close(self) -> int:
        self._fh.flush()
        self._fh.close()
        return self.beat


class StreamingModeAWriter:
    """Streaming Mode A 16 KiB superblock writer (256 x 64B beats/superblock, < 1 MiB RAM)."""

    def __init__(self, path: Path) -> None:
        self.path = path
        self._fh = open(path, "wb")
        self._buf = bytearray()
        self.linear_beat = 0
        self.modea_bytes = 0

    def _flush_full_superblocks(self) -> None:
        sb_bytes = 16384  # 16 KiB = 256 x 64B Mode A superblock
        n_sb = len(self._buf) // sb_bytes
        if n_sb == 0:
            return
        chunk = bytes(self._buf[: n_sb * sb_bytes])
        arr = np.frombuffer(chunk, dtype=np.uint8).reshape(n_sb, 256, 4, 16)
        inter = np.ascontiguousarray(arr.transpose(0, 2, 1, 3))
        self._fh.write(inter.tobytes())
        self.modea_bytes += n_sb * sb_bytes
        del self._buf[: n_sb * sb_bytes]

    def append(self, blob: bytes) -> int:
        assert len(blob) % 64 == 0
        base = self.linear_beat
        self._buf.extend(blob)
        self.linear_beat += len(blob) // 64
        if len(self._buf) >= 256 * 16384:  # flush every 4 MiB
            self._flush_full_superblocks()
        return base

    def pad_to_align(self, align_beats: int) -> int:
        rem = self.linear_beat % align_beats
        if rem != 0:
            pad_b = align_beats - rem
            self.append(bytes(pad_b * 64))
        return self.linear_beat

    def close(self) -> Tuple[int, int]:
        self._flush_full_superblocks()
        if len(self._buf) > 0:
            rem = 16384 - len(self._buf)
            self._buf.extend(bytes(rem))
            self._flush_full_superblocks()
        self._fh.flush()
        self._fh.close()
        return self.linear_beat, self.modea_bytes


def read_modea_linear_bytes(mm: mmap.mmap, start_beat: int, n_beats: int) -> bytes:
    """Zero-loop O(n_beats) read of linear 64B beats directly from Mode A 16 KiB mmap."""
    if n_beats == 0:
        return b""
    sb0 = start_beat // 256
    sb1 = (start_beat + n_beats - 1) // 256
    n_sb = sb1 - sb0 + 1
    raw = mm[sb0 * 16384 : (sb1 + 1) * 16384]
    arr = np.frombuffer(raw, dtype=np.uint8).reshape(n_sb, 4, 256, 16)
    lin = np.ascontiguousarray(arr.transpose(0, 2, 1, 3)).reshape(n_sb * 256, 64)
    off = start_beat - sb0 * 256
    return np.ascontiguousarray(lin[off : off + n_beats]).tobytes()


# ==============================================================================
# 2. Lossless Source Unpackers (Source 3:3:2 N_COLS=16/13 -> Raw Nibbles/Scales)
# ==============================================================================

def src_unpack_desc(raw32: bytes) -> Dict:
    w0, w1, w2, w3 = struct.unpack("<4Q", raw32)
    imm_u32 = (w3 >> 32) & 0xFFFF_FFFF
    return {
        "opcode": w0 & 0xFF,
        "flags": (w0 >> 8) & 0xFF,
        "dim_k": (w0 >> 16) & 0xFFFFF,
        "dim_n_ch01": (w0 >> 36) & 0xFFFFF,
        "dep_mask": (w0 >> 56) & 0xFF,
        "ch01_base_64b": w1 & 0xFFFF_FFFF,
        "ch2_base_64b": (w1 >> 32) & 0xFFFF_FFFF,
        "dim_n_ch2": w2 & 0xFFFFF,
        "head_cfg_or_err_thr": (w2 >> 20) & 0xFFF,
        "kv_or_act_base_64b": (w2 >> 32) & 0xFFFF_FFFF,
        "expert_stride_64b": w3 & 0xFFFF_FFFF,
        "imm_u32": imm_u32,
        "imm_f32": struct.unpack("<f", struct.pack("<I", imm_u32))[0],
    }


def src_nvfp4_nbytes(n_local: int, k_dim: int, n_cols: int) -> int:
    n_step = 2 * n_cols
    n_scale_beats = (n_step + 7) // 8
    n_nblks = (n_local + n_step - 1) // n_step
    n_kblks = k_dim // 128
    return n_nblks * n_kblks * (n_step + n_scale_beats) * 64


def src_unpack_nvfp4_tile(buf: bytes, n_local: int, k_dim: int, n_cols: int) -> Tuple[np.ndarray, np.ndarray]:
    """Exact inverse of source NVFP4 tile format -> (nibbles [N, K] u8, fp8_sc [N, K//16] u8)."""
    n_step = 2 * n_cols
    n_scale_beats = (n_step + 7) // 8
    n_nblks = (n_local + n_step - 1) // n_step
    n_kblks = k_dim // 128
    beats_kb = n_step + n_scale_beats
    arr = np.frombuffer(buf, dtype=np.uint8).reshape(n_nblks, n_kblks, beats_kb, 64)

    w_packed = arr[:, :, :n_step, :].transpose(0, 2, 1, 3).reshape(n_nblks * n_step, k_dim // 2)[:n_local]
    nib = np.empty((n_local, k_dim), dtype=np.uint8)
    nib[:, 0::2] = w_packed & np.uint8(0x0F)
    nib[:, 1::2] = (w_packed >> np.uint8(4)) & np.uint8(0x0F)

    sc_raw = arr[:, :, n_step:, :].reshape(n_nblks, n_kblks, n_scale_beats * 64)[:, :, : n_step * 8]
    sc = sc_raw.reshape(n_nblks, n_kblks, n_step, 8).transpose(0, 2, 1, 3).reshape(n_nblks * n_step, k_dim // 16)[:n_local]
    return np.ascontiguousarray(nib), np.ascontiguousarray(sc)


def src_int8_nbytes(n_local: int, k_dim: int, n_cols: int) -> int:
    n_nblks = (n_local + n_cols - 1) // n_cols
    n_kblks = k_dim // 128
    return n_nblks * n_kblks * (2 * n_cols + 1) * 64


def src_unpack_int8_tile(buf: bytes, n_local: int, k_dim: int, n_cols: int) -> Tuple[np.ndarray, np.ndarray]:
    """Exact inverse of source blk-128 INT8 tile format -> (q_i8 [N, K], sc_f32 [N, K//128])."""
    n_nblks = (n_local + n_cols - 1) // n_cols
    n_kblks = k_dim // 128
    beats_kb = 2 * n_cols + 1
    arr = np.frombuffer(buf, dtype=np.uint8).reshape(n_nblks, n_kblks, beats_kb, 64)

    q_u8 = arr[:, :, : 2 * n_cols, :].reshape(n_nblks, n_kblks, n_cols, 2, 64)
    q_i8 = np.ascontiguousarray(q_u8.transpose(0, 2, 1, 3, 4)).reshape(n_nblks * n_cols, k_dim)[:n_local].view(np.int8)

    sc_raw = np.ascontiguousarray(arr[:, :, 2 * n_cols :, :]).view(np.float32).reshape(n_nblks, n_kblks, 16)
    sc_f32 = np.ascontiguousarray(sc_raw[:, :, :n_cols].transpose(0, 2, 1)).reshape(n_nblks * n_cols, n_kblks)[:n_local]
    return q_i8, sc_f32


def dequant_nvfp4_to_f32(nib: np.ndarray, sc_fp8: np.ndarray, t_scale_real: float) -> np.ndarray:
    """Exact FP32 reconstruction of NVFP4 matrix (t_scale_real WITHOUT 0.5x HW factor)."""
    n_out, k_dim = nib.shape
    w2x = g.NVFP4_E2M1_2X[nib].astype(np.float32).reshape(n_out, k_dim // 16, 16)
    sc_f = g.u32_to_f32(g.FP8_E4M3FN_TO_FP32_U32[sc_fp8]) * np.float32(t_scale_real * 0.5)
    return (w2x * sc_f[:, :, None]).reshape(n_out, k_dim).astype(np.float32)


def pack_nvfp4_directpack_from_q(nib: np.ndarray, sc_fp8: np.ndarray) -> bytes:
    """Vectorized DirectPackMode=1 packer from already-quantized NVFP4 (nib [N, K], sc [N, K//16]).
    Supports K aligned to GRP_SIZE=16 (zero-padding trailing columns up to align_up(K, K_BLK=128)
    to match airtllm_desc_seq/tile_gemm_sched ceil(K/128) and fu_quant_wr zero-padded trailing scales).
    """
    n_out, k_in = nib.shape
    assert n_out % pk.DP_NVFP4_COLS_PER_NBLK == 0 and k_in % g.GRP_SIZE == 0
    assert sc_fp8.shape == (n_out, k_in // g.GRP_SIZE)
    k_pad = align_up(k_in, g.K_BLK)
    if k_pad != k_in:
        nib_p = np.zeros((n_out, k_pad), dtype=np.uint8)
        nib_p[:, :k_in] = nib
        sc_p = np.zeros((n_out, k_pad // g.GRP_SIZE), dtype=np.uint8)
        sc_p[:, : (k_in // g.GRP_SIZE)] = sc_fp8
        nib, sc_fp8 = nib_p, sc_p
    out = bytearray()
    for nb in range(0, n_out, pk.DP_NVFP4_COLS_PER_NBLK):
        out.extend(g.directpack_nvfp4_nblk(nib[nb : nb + 32], sc_fp8[nb : nb + 32]))
    return bytes(out)


def moe_expert_beats(fc: int, h_dim: int) -> Tuple[int, int, int]:
    """Exact per-channel MoE expert beats matching airtllm_desc_seq.sv L552-572:
    Returns (wgu_beats, wdn_beats, total_expert_beats).
    """
    assert fc % 32 == 0 and h_dim % 128 == 0
    wgu_b = 2 * (fc // 32) * (h_dim // 128) * pk.DP_SLOT_BEATS_NVFP4
    kblks_dn = (fc + 127) // 128
    wdn_b = (h_dim // 32) * kblks_dn * pk.DP_SLOT_BEATS_NVFP4
    return wgu_b, wdn_b, wgu_b + wdn_b


def pack_wgu_directpack_from_q(
    g_nib: np.ndarray, g_sc: np.ndarray, u_nib: np.ndarray, u_sc: np.ndarray
) -> bytes:
    """Interleaved W_g/W_u DirectPackMode=1 from already-quantized NVFP4 matrices."""
    n_out, k_in = g_nib.shape
    assert u_nib.shape == (n_out, k_in) and n_out % 32 == 0 and k_in % g.K_BLK == 0
    out = bytearray()
    for nb in range(0, n_out, 32):
        out.extend(g.directpack_nvfp4_nblk(g_nib[nb : nb + 32], g_sc[nb : nb + 32]))
        out.extend(g.directpack_nvfp4_nblk(u_nib[nb : nb + 32], u_sc[nb : nb + 32]))
    return bytes(out)


def src_unpack_fused_mlp_tile(
    mm: mmap.mmap,
    base_beat: int,
    n_loc: int,
    h_dim: int,
    u_down: int,
    ch: int,
    n_cols: int,
) -> Tuple[np.ndarray, np.ndarray, np.ndarray, np.ndarray, np.ndarray, np.ndarray]:
    """Unpack one source OP_FUSED_MLP tile (OPT-09 512-row chunks) into raw NVFP4 (nib, sc) for W_g, W_u, W_down."""
    half_gu = (3 * u_down) // 2 if ch < 2 else u_down
    udown_off = (3 * u_down) if ch < 2 else (2 * u_down)

    wg_nibs, wg_scs = [], []
    wu_nibs, wu_scs = [], []
    wd_nibs, wd_scs = [], []

    off_g = base_beat * 64
    off_u = (base_beat + half_gu) * 64
    off_d = (base_beat + udown_off) * 64

    for off in range(0, n_loc, 512):
        cff = min(512, n_loc - off)
        nb_gu = src_nvfp4_nbytes(cff, h_dim, n_cols)
        gn, gs = src_unpack_nvfp4_tile(mm[off_g : off_g + nb_gu], cff, h_dim, n_cols)
        un, us = src_unpack_nvfp4_tile(mm[off_u : off_u + nb_gu], cff, h_dim, n_cols)
        wg_nibs.append(gn); wg_scs.append(gs)
        wu_nibs.append(un); wu_scs.append(us)
        off_g += nb_gu
        off_u += nb_gu

        ckb = align_up(cff, 128)
        nb_d = src_nvfp4_nbytes(h_dim, ckb, n_cols)
        dn, ds = src_unpack_nvfp4_tile(mm[off_d : off_d + nb_d], h_dim, ckb, n_cols)
        wd_nibs.append(dn[:, :cff])
        wd_scs.append(ds[:, : (cff // 16)])
        off_d += nb_d

    return (
        np.vstack(wg_nibs), np.vstack(wg_scs),
        np.vstack(wu_nibs), np.vstack(wu_scs),
        np.hstack(wd_nibs), np.hstack(wd_scs),
    )


def src_unpack_row_parallel_nvfp4(
    mms: Sequence[mmap.mmap],
    b01: int,
    b2: int,
    n_out: int,
    k_splits: Tuple[int, int, int],
) -> Tuple[List[np.ndarray], List[np.ndarray]]:
    """Unpack source K_SPLIT_332 NVFP4 matrix -> per-channel [(nib [N, Kc], sc [N, Kc//16])]."""
    nibs, scs = [], []
    for c, (mm, base, kc, ncols) in enumerate([
        (mms[0], b01, k_splits[0], SRC_N_COLS_CH01),
        (mms[1], b01, k_splits[1], SRC_N_COLS_CH01),
        (mms[2], b2, k_splits[2], SRC_N_COLS_CH2),
    ]):
        nb = src_nvfp4_nbytes(n_out, kc, ncols)
        n_c, s_c = src_unpack_nvfp4_tile(mm[base * 64 : base * 64 + nb], n_out, kc, ncols)
        nibs.append(n_c)
        scs.append(s_c)
    return nibs, scs


# ==============================================================================
# 3. Real 24-Layer LFM2.5-8B-A1B Lossless Transcoder -> airtllm_v3 DirectPackMode=1
# ==============================================================================

def repack_lfm25_real(
    src_dir: Path,
    model_dir: Path,
    out_dir: Path,
    max_ctx: int = 8192,
    moe_split: str = "640:640:512",
) -> Dict:
    """Losslessly transcode ALL 24 real LFM2.5-8B-A1B layers into airtllm_v3 DirectPackMode=1."""
    t0 = time.time()
    out_dir.mkdir(parents=True, exist_ok=True)
    cfg = json.loads((model_dir / "config.json").read_text())
    src_man = json.loads((src_dir / "manifest.json").read_text())
    src_raw_descs = (src_dir / "descs.bin").read_bytes()
    src_descs = [src_unpack_desc(src_raw_descs[i : i + 32]) for i in range(0, len(src_raw_descs), 32)]
    hub_aux_bytes = (src_dir / "hub_aux.bin").read_bytes()
    sc_aux_src = [
        (src_dir / "sc_aux_ch0.bin").read_bytes(),
        (src_dir / "sc_aux_ch1.bin").read_bytes(),
        (src_dir / "sc_aux_ch2.bin").read_bytes(),
    ]

    h_dim = int(cfg["hidden_size"])             # 2048
    n_layers = int(cfg["num_hidden_layers"])    # 24
    n_dense = int(cfg["num_dense_layers"])      # 2
    f_dense = int(cfg["intermediate_size"])     # 7168
    f_moe = int(cfg["moe_intermediate_size"])   # 1792
    n_experts = int(cfg["num_experts"])         # 32
    n_q = int(cfg["num_attention_heads"])       # 32
    n_kv = int(cfg["num_key_value_heads"])      # 8
    head_dim = h_dim // n_q                     # 64
    gqa = n_q // n_kv                           # 4
    vocab_size = int(cfg["vocab_size"])         # 128000
    rms_eps = float(cfg["norm_eps"])            # 1e-5
    rms_eps_u32 = int(g.f32_to_u32(np.float32(rms_eps)))
    layer_types = list(cfg["layer_types"])

    sc_splits = (768, 768, 512)
    kvh_splits = (3, 3, 2)
    qh_splits = (12, 12, 8)
    dense_splits = (2688, 2688, 1792)
    src_moe_splits = (672, 672, 448)
    v3_moe_splits = g.parse_moe_split(moe_split, f_moe)  # e.g. (672, 672, 448) or (640, 640, 512)
    lmh_splits = g.lm_head_channel_split(vocab_size, 12.0 / 18.0)  # (48000, 48000, 32000)
    kv_max_pages, kv_head_stride_beats, kv_layer_stride_64k = pk.compute_kv_layout(
        max_ctx, head_dim, max(kvh_splits)
    )
    n_attn_layers = sum(1 for t in layer_types if t != "conv")
    kv_end_64k = LFM25_KV_BASE_64K_START + n_attn_layers * kv_layer_stride_64k
    assert kv_end_64k <= (LFM25_MOE_BIAS_PS_BASE_BEAT >> 10), (
        f"LFM2.5 KV end 0x{kv_end_64k:x} overlaps MOE_BIAS at 0x{LFM25_MOE_BIAS_PS_BASE_BEAT >> 10:x}"
    )

    # Open read-only mmaps of source 5.1 GB files
    f_src = [open(src_dir / f"ch{c}.bin", "rb") for c in range(3)]
    mm_src = [mmap.mmap(fh.fileno(), 0, access=mmap.ACCESS_READ) for fh in f_src]

    # Open streaming v3 writers
    w_ch0 = StreamingLinearWriter(out_dir / "ch0_linear.bin")
    w_ch1 = StreamingLinearWriter(out_dir / "ch1_linear.bin")
    w_ch2 = StreamingModeAWriter(out_dir / "ch2_modea.bin")

    # Parse all hub_aux gamma and exp_bias vectors in descriptor order
    def read_hub_fp32(desc: Dict) -> np.ndarray:
        off = desc["kv_or_act_base_64b"] - SRC_HUB_AUX_PREFIX
        cnt = desc["dim_k"]
        return np.frombuffer(hub_aux_bytes[off : off + cnt * 4], dtype="<f4").copy()

    gamma_slots: Dict[int, np.ndarray] = {}  # slot_id (0..48) -> BF16 u16 [2048]
    moe_biases_f32: List[np.ndarray] = []    # 22 x [32] f32
    qkn_gamma_buf = bytearray()              # 6 attn layers x 512 B (padded D=64 NeoX)
    sc_aux_v3_lin = [bytearray(), bytearray(), bytearray()]

    # Slot 0 = layer 0 operator_norm from src_descs[0]
    assert src_descs[0]["opcode"] == SRC_OP_LOAD_AUX and src_descs[0]["flags"] == 0
    gamma_slots[0] = g.fp32_to_bf16_u16(g.f32_to_u32(read_hub_fp32(src_descs[0])))

    v3_descs: List[pk.Desc256] = [
        pk.Desc256(
            opcode=pk.Opcode.OP_EMB_LOOKUP,
            act_fmt=pk.ActFmt.ACT_FMT_BF16,
            ch_mask=0x7,
            flag_use_csr_step=1,
            dim_k=h_dim,
            aux_word_lo=(h_dim * 2) // 16,  # 256 x 128b beats
            aux_word_hi=(1 << 15),          # emb_is_bf16=1
        )
    ]

    sc_desc_patch: List[Tuple[int, int]] = []  # (v3_desc_idx, sc_slot)
    sc_slot_cnt = 0
    attn_slot_cnt = 0
    moe_layer_cnt = 0

    src_layers_meta = src_man["descriptors"]["layers"]
    assert len(src_layers_meta) == n_layers

    print(f"[repack_lfm25] Starting lossless transcode of 24 real layers from {src_dir} -> {out_dir}...", flush=True)

    for l in range(n_layers):
        lm = src_layers_meta[l]
        ltype = lm["type"]
        assert ltype == layer_types[l]
        pc = lm["pc_start"]
        pc_end = lm["pc_end"]
        is_moe = l >= n_dense

        # 1. Pre-mixer OP_RMSNORM_QUANT (slot 2*l, flag_res_add=0 -> SRC_RES_BUF)
        v3_descs.append(pk.Desc256(
            opcode=pk.Opcode.OP_RMSNORM_QUANT,
            act_fmt=pk.ActFmt.ACT_FMT_PURE_A8,
            ch_mask=0x7,
            flag_res_add=0,
            flag_use_csr_step=1,
            layer_idx=l,
            gamma_sub_idx=0,
            dim_k=h_dim,
            aux_word_lo=0,
            aux_word_hi=((2 * l) & 0xFF) << 8,
        ))

        # 2. Mixer: ShortConv OR Full-Attention
        if ltype == "conv":
            d_sc = src_descs[pc]
            d_gn2 = src_descs[pc + 1]
            d_wo = src_descs[pc + 2]
            assert d_sc["opcode"] == SRC_OP_FUSED_SHORTCONV
            assert d_gn2["opcode"] == SRC_OP_LOAD_AUX and d_gn2["flags"] == 0
            assert d_wo["opcode"] == SRC_OP_GEMM
            gamma_slots[2 * l + 1] = g.fp32_to_bf16_u16(g.f32_to_u32(read_hub_fp32(d_gn2)))

            # BF16-rounded shared tscale_hw for W_in and W_out (0.5x folded)
            ts_in_u32 = int(g.bf16_to_fp32_u32(g.fp32_to_bf16_u16(int(g.f32_to_u32(d_sc["imm_f32"] * 0.5)))))
            ts_out_u32 = int(g.bf16_to_fp32_u32(g.fp32_to_bf16_u16(int(g.f32_to_u32(d_wo["imm_f32"] * 0.5)))))
            ts_packed = (int(g.fp32_to_bf16_u16(ts_out_u32)) << 16) | int(g.fp32_to_bf16_u16(ts_in_u32))

            # Unpack W_out (K_SPLIT_332) per channel
            wo_nibs, wo_scs = src_unpack_row_parallel_nvfp4(
                mm_src, d_wo["ch01_base_64b"], d_wo["ch2_base_64b"], h_dim, sc_splits
            )

            sc_bases = []
            for c, (mm_c, b_in, h_c, ncols) in enumerate([
                (mm_src[0], d_sc["ch01_base_64b"], sc_splits[0], SRC_N_COLS_CH01),
                (mm_src[1], d_sc["ch01_base_64b"], sc_splits[1], SRC_N_COLS_CH01),
                (mm_src[2], d_sc["ch2_base_64b"], sc_splits[2], SRC_N_COLS_CH2),
            ]):
                # Source packs 64-ch blocks in [B_64 | X_64 | C_64] order; reorder to v3 [B_all | C_all | X_all]!
                nb64 = src_nvfp4_nbytes(64, h_dim, ncols)
                pos_b = b_in * 64
                b_nibs, c_nibs, x_nibs = [], [], []
                b_scs, c_scs, x_scs = [], [], []
                for _ in range(h_c // 64):
                    bn, bs = src_unpack_nvfp4_tile(mm_c[pos_b : pos_b + nb64], 64, h_dim, ncols); pos_b += nb64
                    xn, xs = src_unpack_nvfp4_tile(mm_c[pos_b : pos_b + nb64], 64, h_dim, ncols); pos_b += nb64
                    cn, cs = src_unpack_nvfp4_tile(mm_c[pos_b : pos_b + nb64], 64, h_dim, ncols); pos_b += nb64
                    b_nibs.append(bn); b_scs.append(bs)
                    c_nibs.append(cn); c_scs.append(cs)
                    x_nibs.append(xn); x_scs.append(xs)
                win_nib = np.vstack(b_nibs + c_nibs + x_nibs)  # [3*h_c, 2048]
                win_sc = np.vstack(b_scs + c_scs + x_scs)      # [3*h_c, 128]

                blob_win = pack_nvfp4_directpack_from_q(win_nib, win_sc)
                blob_wout = pack_nvfp4_directpack_from_q(wo_nibs[c], wo_scs[c])
                writer = (w_ch0, w_ch1, w_ch2)[c]
                base_c = writer.append(blob_win)
                base_wo_c = writer.append(blob_wout)
                # Verify exact auto-stride expected by airtllm_fu_ctrl (#168 Track 2a)
                expected_win_beats = (3 * h_c // 32) * (h_dim // 128) * pk.DP_SLOT_BEATS_NVFP4
                assert (base_wo_c - base_c) == expected_win_beats
                sc_bases.append(base_c)

                # Transcode sc_aux_ch[c] for sc_slot_cnt -> planar [s0, s1] zeros + planar BF16-rounded [w0, w1, w2]
                src_slot_bytes = sc_aux_src[c][sc_slot_cnt * 256 * 64 : (sc_slot_cnt + 1) * 256 * 64]
                st_bytes = (h_c // 8) * 64
                w_all = np.zeros((3, h_c), dtype=np.uint32)
                w_off = st_bytes
                for sl_off in range(0, h_c, 64):
                    for tap in range(3):
                        chunk_u32 = np.frombuffer(src_slot_bytes[w_off : w_off + 256], dtype="<u4")
                        # BF16-rounded FP32 ({bf16, 16'h0}) matching #110 & MATH_OP_SC_MAC!
                        w_all[tap, sl_off : sl_off + 64] = g.bf16_to_fp32_u32(g.fp32_to_bf16_u16(chunk_u32))
                        w_off += 256
                slot_buf = bytearray(st_bytes)  # zero-init planar s0[0..h_c-1], s1[0..h_c-1]
                slot_buf.extend(np.ascontiguousarray(w_all, dtype="<u4").tobytes())
                assert len(slot_buf) <= 256 * 64
                slot_buf.extend(bytes(256 * 64 - len(slot_buf)))  # pad to 16 KiB (1 Mode A superblock!)
                sc_aux_v3_lin[c].extend(slot_buf)

            sc_desc_patch.append((len(v3_descs), sc_slot_cnt))
            v3_descs.append(pk.Desc256(
                opcode=pk.Opcode.OP_FUSED_SHORTCONV,
                wgt_fmt=pk.WgtFmt.WGT_FMT_NVFP4,
                act_fmt=pk.ActFmt.ACT_FMT_PURE_A8,
                hub_reduce_mode=pk.ReduceMode.REDUCE_MODE_ALLREDUCE,
                ch_mask=0x7,
                flag_res_add=1,
                flag_direct_stream=1,
                flag_use_csr_step=1,  # CRITICAL: eff_pos = csr_pos so clear_state_pos0 works!
                flag_prefetch_hint=1,
                layer_idx=l,
                dim_k=h_dim,
                dim_n_ch0=sc_splits[0],
                dim_n_ch1=sc_splits[1],
                dim_n_ch2=sc_splits[2],
                base_ch0_beat=sc_bases[0],
                base_ch1_beat=sc_bases[1],
                base_ch2_beat=sc_bases[2],
                aux_word_lo=0,        # patched with sc_aux_base_beat + sc_slot * 256
                aux_word_hi=ts_packed,
            ))
            sc_slot_cnt += 1
            pc_ffn = pc + 3
        else:
            d_fa = src_descs[pc]
            d_gn2 = src_descs[pc + 1]
            d_wo = src_descs[pc + 2]
            assert d_fa["opcode"] == SRC_OP_FLASH_ATTN2
            assert d_gn2["opcode"] == SRC_OP_LOAD_AUX and d_gn2["flags"] == 0
            assert d_wo["opcode"] == SRC_OP_GEMM
            gamma_slots[2 * l + 1] = g.fp32_to_bf16_u16(g.f32_to_u32(read_hub_fp32(d_gn2)))

            # Read FA2 header from CH0 (identical across CH0/1/2)
            hdr0_off = d_fa["ch01_base_64b"] * 64
            hdr_words = struct.unpack("<16I", mm_src[0][hdr0_off : hdr0_off + 64])
            t_q, t_k, t_v = [struct.unpack("<f", struct.pack("<I", x))[0] for x in hdr_words[:3]]
            gq_p_u32 = np.frombuffer(mm_src[0][hdr0_off + 64 : hdr0_off + 64 + head_dim * 4], dtype="<u4").copy()
            gk_p_u32 = np.frombuffer(mm_src[0][hdr0_off + 64 + head_dim * 4 : hdr0_off + 64 + 2 * head_dim * 4], dtype="<u4").copy()

            # gq_p / gk_p are already in interleaved (g[d], g[d+32]) = NeoX pair order!
            # Pad each D=64 Q_norm & K_norm to 256 B (16 x 128b beats) so slot*64 + is_k*32 matches hardware!
            gq_bf16_pair = g.fp32_to_bf16_u16(gq_p_u32)
            gk_bf16_pair = g.fp32_to_bf16_u16(gk_p_u32)
            qkn_gamma_buf.extend(np.ascontiguousarray(gq_bf16_pair, dtype="<u2").tobytes())
            qkn_gamma_buf.extend(bytes(128))  # pad Q_norm 128 B -> 256 B
            qkn_gamma_buf.extend(np.ascontiguousarray(gk_bf16_pair, dtype="<u2").tobytes())
            qkn_gamma_buf.extend(bytes(128))  # pad K_norm 128 B -> 256 B

            # Unpack Wq_p, Wk_p, Wv from all 3 channels, un-permute Wq/Wk interleaved->NeoX,
            # and re-quantize with ONE shared BF16 ts_qkv across all 3 channels!
            wq_list, wk_list, wv_list = [], [], []
            for c, (mm_c, base_c, n_kvh_c, ncols) in enumerate([
                (mm_src[0], d_fa["ch01_base_64b"], kvh_splits[0], SRC_N_COLS_CH01),
                (mm_src[1], d_fa["ch01_base_64b"], kvh_splits[1], SRC_N_COLS_CH01),
                (mm_src[2], d_fa["ch2_base_64b"], kvh_splits[2], SRC_N_COLS_CH2),
            ]):
                ch_hdr = struct.unpack("<16I", mm_c[base_c * 64 : base_c * 64 + 64])
                off_wq, off_wk, off_wv = ch_hdr[4], ch_hdr[5], ch_hdr[6]
                qn_c = n_kvh_c * gqa * head_dim
                kn_c = n_kvh_c * head_dim
                nb_q = src_nvfp4_nbytes(qn_c, h_dim, ncols)
                nb_k = src_nvfp4_nbytes(kn_c, h_dim, ncols)
                qn, qs = src_unpack_nvfp4_tile(mm_c[(base_c + off_wq) * 64 : (base_c + off_wq) * 64 + nb_q], qn_c, h_dim, ncols)
                kn, ks = src_unpack_nvfp4_tile(mm_c[(base_c + off_wk) * 64 : (base_c + off_wk) * 64 + nb_k], kn_c, h_dim, ncols)
                vn, vs = src_unpack_nvfp4_tile(mm_c[(base_c + off_wv) * 64 : (base_c + off_wv) * 64 + nb_k], kn_c, h_dim, ncols)

                wq_f = dequant_nvfp4_to_f32(qn, qs, t_q).reshape(n_kvh_c * gqa, head_dim, h_dim)
                wk_f = dequant_nvfp4_to_f32(kn, ks, t_k).reshape(n_kvh_c, head_dim, h_dim)
                wv_f = dequant_nvfp4_to_f32(vn, vs, t_v)

                # Un-permute interleaved (2i, 2i+1) -> NeoX half-split (i, i+D/2)
                half = head_dim // 2
                wq_neox = np.empty_like(wq_f)
                wq_neox[:, :half, :] = wq_f[:, 0::2, :]
                wq_neox[:, half:, :] = wq_f[:, 1::2, :]
                wk_neox = np.empty_like(wk_f)
                wk_neox[:, :half, :] = wk_f[:, 0::2, :]
                wk_neox[:, half:, :] = wk_f[:, 1::2, :]

                wq_list.append(wq_neox.reshape(qn_c, h_dim))
                wk_list.append(wk_neox.reshape(kn_c, h_dim))
                wv_list.append(wv_f)

            ts_qkv = int(g.compute_nvfp4_tscale_u32(*wq_list, *wk_list, *wv_list, bf16_tscale=True))
            ts_qkv_bf16 = int(g.fp32_to_bf16_u16(ts_qkv))

            # Unpack W_o (lossless: full FP32 tscale_hw = 0.5 * t_o!)
            ts_wo_u32 = int(g.f32_to_u32(d_wo["imm_f32"] * 0.5))
            wo_nibs, wo_scs = src_unpack_row_parallel_nvfp4(
                mm_src, d_wo["ch01_base_64b"], d_wo["ch2_base_64b"], h_dim,
                (qh_splits[0] * head_dim, qh_splits[1] * head_dim, qh_splits[2] * head_dim),
            )

            qkv_bases, wo_bases = [], []
            for c in range(3):
                writer = (w_ch0, w_ch1, w_ch2)[c]
                qkv_mat = np.vstack([wq_list[c], wk_list[c], wv_list[c]])
                blob_qkv, ts_chk = pk.pack_matrix_directpack(
                    qkv_mat, pk.WgtFmt.WGT_FMT_NVFP4, bf16_tscale=True, fixed_tscale_u32=ts_qkv
                )
                assert ts_chk == ts_qkv
                qkv_bases.append(writer.append(blob_qkv))
                wo_bases.append(writer.append(pack_nvfp4_directpack_from_q(wo_nibs[c], wo_scs[c])))

            fa2_geom = pk.pack_fa2_geom_word(
                head_dim=head_dim, gqa_ratio=gqa,
                n_kvh_ch0=kvh_splits[0], n_kvh_ch1=kvh_splits[1], n_kvh_ch2=kvh_splits[2],
                rope_theta_sel=2,  # theta = 5,000,000.0 (ROPE_INV_FREQ_5E6)!
                qkn_gamma_slot=attn_slot_cnt,
            )
            kv_64k = LFM25_KV_BASE_64K_START + attn_slot_cnt * kv_layer_stride_64k
            v3_descs.append(pk.Desc256(
                opcode=pk.Opcode.OP_FA2_ATTN,
                wgt_fmt=pk.WgtFmt.WGT_FMT_NVFP4,
                act_fmt=pk.ActFmt.ACT_FMT_PURE_A8,
                hub_reduce_mode=pk.ReduceMode.REDUCE_MODE_NONE,
                ch_mask=0x7,
                flag_res_add=1,      # local attn_o PURE_A8 quant -> u_act_ram rows 0..M-1
                flag_qkn_en=1,       # LFM2.5 HAS q_layernorm & k_layernorm!
                flag_rope_en=1,
                flag_kv_write_en=1,
                flag_use_csr_step=1,
                flag_prefetch_hint=1,
                layer_idx=l,
                dim_k=h_dim,
                dim_n_ch0=qh_splits[0] * head_dim,
                dim_n_ch1=qh_splits[1] * head_dim,
                dim_n_ch2=qh_splits[2] * head_dim,
                base_ch0_beat=qkv_bases[0],
                base_ch1_beat=qkv_bases[1],
                base_ch2_beat=qkv_bases[2],
                aux_word_lo=fa2_geom,
                aux_word_hi=((ts_qkv_bf16 & 0xFFFF) << 16) | (kv_64k & 0xFFFF),
            ))
            v3_descs.append(pk.Desc256(
                opcode=pk.Opcode.OP_GEMM,
                wgt_fmt=pk.WgtFmt.WGT_FMT_NVFP4,
                act_fmt=pk.ActFmt.ACT_FMT_PURE_A8,
                hub_reduce_mode=pk.ReduceMode.REDUCE_MODE_ALLREDUCE,
                ch_mask=0x7,
                flag_res_add=1,           # live II=1 AllReduce res_buf <= res_buf + ar_out
                flag_direct_stream=1,
                flag_prefetch_hint=1,
                flag_moe_asym_split=1,    # override CH2 dim_k = 512
                flag_use_csr_step=1,
                layer_idx=l,
                dim_k=qh_splits[0] * head_dim,
                dim_n_ch0=h_dim,
                dim_n_ch1=h_dim,
                dim_n_ch2=h_dim,
                base_ch0_beat=wo_bases[0],
                base_ch1_beat=wo_bases[1],
                base_ch2_beat=wo_bases[2],
                aux_word_lo=ts_wo_u32,
                aux_word_hi=(qh_splits[2] * head_dim) & 0xFFFF,
            ))
            attn_slot_cnt += 1
            pc_ffn = pc + 3

        # 3. Pre-FFN OP_RMSNORM_QUANT (slot 2*l + 1, flag_res_add=0 -> SRC_RES_BUF)
        v3_descs.append(pk.Desc256(
            opcode=pk.Opcode.OP_RMSNORM_QUANT,
            act_fmt=pk.ActFmt.ACT_FMT_PURE_A8,
            ch_mask=0x7,
            flag_res_add=0,
            flag_use_csr_step=1,
            layer_idx=l,
            gamma_sub_idx=1,
            dim_k=h_dim,
            aux_word_lo=0,
            aux_word_hi=((2 * l + 1) & 0xFF) << 8,
        ))

        # 4. FFN: Dense SwiGLU MLP (layers 0..1) OR 32-Expert MoE 5:5:4 (layers 2..23)
        if not is_moe:
            d_gnext = src_descs[pc_ffn]
            d_mlp = src_descs[pc_ffn + 1]
            assert d_gnext["opcode"] == SRC_OP_LOAD_AUX and d_gnext["flags"] == 0
            assert d_mlp["opcode"] == SRC_OP_FUSED_MLP and (pc_ffn + 1) == pc_end
            gamma_slots[2 * (l + 1)] = g.fp32_to_bf16_u16(g.f32_to_u32(read_hub_fp32(d_gnext)))

            ts_mlp_u32 = int(g.bf16_to_fp32_u32(g.fp32_to_bf16_u16(int(g.f32_to_u32(d_mlp["imm_f32"] * 0.5)))))
            ts_bf16 = int(g.fp32_to_bf16_u16(ts_mlp_u32))
            ts_packed = (ts_bf16 << 16) | ts_bf16

            u_down = d_mlp["kv_or_act_base_64b"]
            mlp_bases = []
            for c, (mm_c, base_c, fc, ncols) in enumerate([
                (mm_src[0], d_mlp["ch01_base_64b"], dense_splits[0], SRC_N_COLS_CH01),
                (mm_src[1], d_mlp["ch01_base_64b"], dense_splits[1], SRC_N_COLS_CH01),
                (mm_src[2], d_mlp["ch2_base_64b"], dense_splits[2], SRC_N_COLS_CH2),
            ]):
                gn, gs, un, us, dn, ds = src_unpack_fused_mlp_tile(mm_c, base_c, fc, h_dim, u_down, c, ncols)
                blob_gu = pack_wgu_directpack_from_q(gn, gs, un, us)
                blob_dn = pack_nvfp4_directpack_from_q(dn, ds)
                writer = (w_ch0, w_ch1, w_ch2)[c]
                b_gu = writer.append(blob_gu)
                b_dn = writer.append(blob_dn)
                assert (b_dn - b_gu) == (fc // 32) * 2 * (h_dim // 128) * pk.DP_SLOT_BEATS_NVFP4
                mlp_bases.append(b_gu)

            v3_descs.append(pk.Desc256(
                opcode=pk.Opcode.OP_FUSED_MLP,
                wgt_fmt=pk.WgtFmt.WGT_FMT_NVFP4,
                act_fmt=pk.ActFmt.ACT_FMT_PURE_A8,
                hub_reduce_mode=pk.ReduceMode.REDUCE_MODE_ALLREDUCE,
                ch_mask=0x7,
                flag_res_add=1,
                flag_direct_stream=1,
                flag_use_csr_step=1,
                flag_prefetch_hint=1,
                layer_idx=l,
                dim_k=h_dim,
                dim_n_ch0=dense_splits[0],
                dim_n_ch1=dense_splits[1],
                dim_n_ch2=dense_splits[2],
                base_ch0_beat=mlp_bases[0],
                base_ch1_beat=mlp_bases[1],
                base_ch2_beat=mlp_bases[2],
                aux_word_lo=0,  # airtllm_fu_ctrl auto-computes per-channel W_down stride!
                aux_word_hi=ts_packed,
            ))
        else:
            d_ebias = src_descs[pc_ffn]
            d_router = src_descs[pc_ffn + 1]
            d_gnext = src_descs[pc_ffn + 2]
            d_moe = src_descs[pc_ffn + 3]
            assert d_ebias["opcode"] == SRC_OP_LOAD_AUX and d_ebias["flags"] == 1
            assert d_router["opcode"] == SRC_OP_MOE_ROUTER
            assert d_gnext["opcode"] == SRC_OP_LOAD_AUX and d_gnext["flags"] == 0
            assert d_moe["opcode"] == SRC_OP_FUSED_MLP and (pc_ffn + 3) == pc_end

            ebias_f32 = read_hub_fp32(d_ebias)
            assert ebias_f32.shape == (n_experts,)
            moe_biases_f32.append(ebias_f32)
            gamma_slots[2 * (l + 1)] = g.fp32_to_bf16_u16(g.f32_to_u32(read_hub_fp32(d_gnext)))

            # Emit per-layer OP_LOAD_HUB_GAMMA(flag_moe_asym_split=1) -> loads 32 FP32 exp_bias (8 beats)
            v3_descs.append(pk.Desc256(
                opcode=pk.Opcode.OP_LOAD_HUB_GAMMA,
                ch_mask=0x7,
                flag_moe_asym_split=1,  # #220 Track 4: is_moe_bias_load!
                layer_idx=l,
                dim_k=n_experts,
                base_ch2_beat=LFM25_MOE_BIAS_PS_BASE_BEAT + moe_layer_cnt * 2,
                aux_word_lo=8,          # 8 x 128b beats = 128 B = 32 x FP32
                aux_word_hi=0,
            ))

            # Unpack Router W_gate [32, 2048] (source K_SPLIT_332 blk-128 INT8) -> v3 per-channel W_INT8 on CH0!
            r_parts = []
            for c, (mm_c, base_c, kc, ncols) in enumerate([
                (mm_src[0], d_router["ch01_base_64b"], sc_splits[0], SRC_N_COLS_CH01),
                (mm_src[1], d_router["ch01_base_64b"], sc_splits[1], SRC_N_COLS_CH01),
                (mm_src[2], d_router["ch2_base_64b"], sc_splits[2], SRC_N_COLS_CH2),
            ]):
                nb_r = src_int8_nbytes(n_experts, kc, ncols)
                qi, si = src_unpack_int8_tile(mm_c[base_c * 64 : base_c * 64 + nb_r], n_experts, kc, ncols)
                wf = (qi.astype(np.float32).reshape(n_experts, kc // 128, 128) * si[:, :, None]).reshape(n_experts, kc)
                r_parts.append(wf)
            w_gate_f32 = np.hstack(r_parts)  # [32, 2048]
            blob_router, _ = pk.pack_matrix_directpack(w_gate_f32, pk.WgtFmt.WGT_FMT_W_INT8)
            router_base_ch0 = w_ch0.append(blob_router)

            # Transcode all 32 experts from source 3:3:2 (672:672:448) -> v3_moe_splits losslessly!
            u_down = d_moe["kv_or_act_base_64b"]
            estr_u = d_moe["expert_stride_64b"]
            ts_exp_u32 = int(g.bf16_to_fp32_u32(g.fp32_to_bf16_u16(int(g.f32_to_u32(d_moe["imm_f32"] * 0.5)))))
            ts_exp_bf16 = int(g.fp32_to_bf16_u16(ts_exp_u32))
            ts_exp_packed = (ts_exp_bf16 << 16) | ts_exp_bf16

            exp_bases = [w_ch0.beat, w_ch1.beat, w_ch2.linear_beat]
            s0, s1 = v3_moe_splits[0], v3_moe_splits[0] + v3_moe_splits[1]
            ch_exp_geom = [moe_expert_beats(v3_moe_splits[c], h_dim) for c in range(3)]
            slices_moe = [(0, s0), (s0, s1), (s1, f_moe)]

            for ee in range(n_experts):
                b01_e = d_moe["ch01_base_64b"] + ee * 3 * estr_u
                b2_e = d_moe["ch2_base_64b"] + ee * 2 * estr_u
                gn0, gs0, un0, us0, dn0, ds0 = src_unpack_fused_mlp_tile(mm_src[0], b01_e, src_moe_splits[0], h_dim, u_down, 0, SRC_N_COLS_CH01)
                gn1, gs1, un1, us1, dn1, ds1 = src_unpack_fused_mlp_tile(mm_src[1], b01_e, src_moe_splits[1], h_dim, u_down, 1, SRC_N_COLS_CH01)
                gn2, gs2, un2, us2, dn2, ds2 = src_unpack_fused_mlp_tile(mm_src[2], b2_e, src_moe_splits[2], h_dim, u_down, 2, SRC_N_COLS_CH2)

                # Reassemble full F=1792 and slice to v3_moe_splits (e.g. 672:672:448 or 640:640:512)
                gn_all = np.vstack([gn0, gn1, gn2]); gs_all = np.vstack([gs0, gs1, gs2])
                un_all = np.vstack([un0, un1, un2]); us_all = np.vstack([us0, us1, us2])
                dn_all = np.hstack([dn0, dn1, dn2]); ds_all = np.hstack([ds0, ds1, ds2])

                for c, (a_i, b_i) in enumerate(slices_moe):
                    writer = (w_ch0, w_ch1, w_ch2)[c]
                    wgu_b, wdn_b, exp_s = ch_exp_geom[c]
                    b_start = writer.append(pack_wgu_directpack_from_q(
                        gn_all[a_i:b_i], gs_all[a_i:b_i], un_all[a_i:b_i], us_all[a_i:b_i]
                    ))
                    b_mid = writer.append(pack_nvfp4_directpack_from_q(
                        dn_all[:, a_i:b_i], ds_all[:, (a_i // 16) : (b_i // 16)]
                    ))
                    b_end = writer.beat if c < 2 else writer.linear_beat
                    assert b_start == exp_bases[c] + ee * exp_s
                    assert (b_mid - b_start) == wgu_b
                    assert (b_end - b_mid) == wdn_b

            v3_descs.append(pk.Desc256(
                opcode=pk.Opcode.OP_MOE_LAYER,
                wgt_fmt=pk.WgtFmt.WGT_FMT_NVFP4,
                act_fmt=pk.ActFmt.ACT_FMT_PURE_A8,
                hub_reduce_mode=pk.ReduceMode.REDUCE_MODE_ALLREDUCE,
                ch_mask=0x7,
                flag_res_add=1,
                flag_direct_stream=1,
                flag_qkn_en=1,           # #150: use_exp_bias=1
                flag_rope_en=1,          # #150: norm_topk_prob=1
                flag_moe_asym_split=1,   # 5:5:4 = 640:640:512
                flag_use_csr_step=1,
                flag_prefetch_hint=1,
                layer_idx=l,
                dim_k=h_dim,
                dim_n_ch0=v3_moe_splits[0],
                dim_n_ch1=v3_moe_splits[1],
                dim_n_ch2=v3_moe_splits[2],
                base_ch0_beat=exp_bases[0],
                base_ch1_beat=exp_bases[1],
                base_ch2_beat=exp_bases[2],
                aux_word_lo=router_base_ch0,  # #146/#150: CH0 W_INT8 Router GEMM base
                aux_word_hi=ts_exp_packed,
            ))
            moe_layer_cnt += 1

        if (l + 1) % 4 == 0 or (l + 1) == n_layers:
            print(
                f"  [repack_lfm25] layer {l+1:02d}/{n_layers} ({ltype:14s}, {'MoE' if is_moe else 'Dns'}): "
                f"CH0={w_ch0.beat*64/1e6:.1f} MB, CH1={w_ch1.beat*64/1e6:.1f} MB, CH2={w_ch2.linear_beat*64/1e6:.1f} MB "
                f"({time.time()-t0:.1f}s)",
                flush=True,
            )

    # Close source mmaps before LM_HEAD
    for mm in mm_src:
        mm.close()
    for fh in f_src:
        fh.close()

    # 5. Final RMSNorm (slot 48, flag_res_add=0 -> SRC_RES_BUF) + Tied W_INT8 LM_HEAD + OCM Flush
    assert len(gamma_slots) == 2 * n_layers + 1 == 49
    assert len(moe_biases_f32) == 22
    assert sc_slot_cnt == 18 and attn_slot_cnt == 6

    v3_descs.append(pk.Desc256(
        opcode=pk.Opcode.OP_RMSNORM_QUANT,
        act_fmt=pk.ActFmt.ACT_FMT_PURE_A8,
        ch_mask=0x7,
        flag_res_add=0,
        flag_use_csr_step=1,
        layer_idx=n_layers,
        gamma_sub_idx=0,
        dim_k=h_dim,
        aux_word_lo=0,
        aux_word_hi=((2 * n_layers) & 0xFF) << 8,
    ))

    # Quantize tied LM_HEAD directly from exact raw HF BF16 embed_tokens_bf16.bin in 4K-row chunks (< 64 MiB RAM!)
    emb_path = model_dir / "embed_tokens_bf16.bin"
    assert emb_path.exists(), f"Missing {emb_path}"
    lmh_bases = [w_ch0.beat, w_ch1.beat, w_ch2.linear_beat]
    with open(emb_path, "rb") as ef:
        v_off = 0
        for c, nc in enumerate(lmh_splits):
            writer = (w_ch0, w_ch1, w_ch2)[c]
            rem = nc
            while rem > 0:
                blk = min(4096, rem)
                raw_e = ef.read(blk * h_dim * 2)
                e_u16 = np.frombuffer(raw_e, dtype="<u2").reshape(blk, h_dim)
                e_f32 = g.u32_to_f32(g.bf16_to_fp32_u32(e_u16))
                blob_blk, _ = pk.pack_matrix_directpack(e_f32, pk.WgtFmt.WGT_FMT_W_INT8)
                writer.append(blob_blk)
                rem -= blk
                v_off += blk
    assert v_off == vocab_size

    v3_descs.append(pk.Desc256(
        opcode=pk.Opcode.OP_LM_HEAD_TOPK,
        wgt_fmt=pk.WgtFmt.WGT_FMT_W_INT8,
        act_fmt=pk.ActFmt.ACT_FMT_PURE_A8,
        hub_reduce_mode=pk.ReduceMode.REDUCE_MODE_TOPK16_MRG,
        ch_mask=0x7,
        flag_direct_stream=1,
        flag_push_ocm=0,  # #167 Item #2: explicit OP_OCM_FLUSH follows
        flag_last_desc=0,
        flag_prefetch_hint=1,
        layer_idx=n_layers,
        dim_k=h_dim,
        dim_n_ch0=lmh_splits[0],
        dim_n_ch1=lmh_splits[1],
        dim_n_ch2=lmh_splits[2],
        base_ch0_beat=lmh_bases[0],
        base_ch1_beat=lmh_bases[1],
        base_ch2_beat=lmh_bases[2],
        aux_word_lo=int(g.FP32_ONE),
        aux_word_hi=0,
    ))
    v3_descs.append(pk.Desc256(
        opcode=pk.Opcode.OP_OCM_FLUSH,
        ch_mask=0x7,
        flag_push_ocm=1,
        flag_last_desc=1,
        aux_word_lo=0x7,
        aux_word_hi=0xA303_0001,
    ))

    # Close weight files & place ShortConv aux right after max weight beat (16 KiB Mode A aligned!)
    ch0_w_beats = w_ch0.close()
    ch1_w_beats = w_ch1.close()
    ch2_w_lin_beats, ch2_w_modea_bytes = w_ch2.close()

    sc_aux_base_beat = align_up(max(ch0_w_beats, ch1_w_beats, ch2_w_lin_beats), 256)
    sc_aux_end_beat = sc_aux_base_beat + sc_slot_cnt * 256
    kv_start_beat = LFM25_KV_BASE_64K_START << 10
    assert sc_aux_end_beat <= kv_start_beat, f"SC aux end {sc_aux_end_beat} overlaps KV start {kv_start_beat}!"

    for d_idx, s_slot in sc_desc_patch:
        v3_descs[d_idx].aux_word_lo = sc_aux_base_beat + s_slot * 256

    # Write ShortConv aux files (CH0/1 linear + CH2 linear & Mode A 16 KiB interleaved)
    (out_dir / "sc_aux_ch0.bin").write_bytes(bytes(sc_aux_v3_lin[0]))
    (out_dir / "sc_aux_ch1.bin").write_bytes(bytes(sc_aux_v3_lin[1]))
    (out_dir / "sc_aux_ch2_linear.bin").write_bytes(bytes(sc_aux_v3_lin[2]))
    (out_dir / "sc_aux_ch2_modea.bin").write_bytes(g.mode_a_interleave_bytes(bytes(sc_aux_v3_lin[2])))

    # Write Hub gamma (49 x 2048 BF16 = 200,704 B = 12,544 beats), QKN gamma (3,072 B = 192 beats), MoE biases (2,816 B)
    hub_gamma_buf = bytearray()
    for slot in range(2 * n_layers + 1):
        hub_gamma_buf.extend(np.ascontiguousarray(gamma_slots[slot], dtype="<u2").tobytes())
    assert len(hub_gamma_buf) == 49 * h_dim * 2
    (out_dir / "gamma_hub_bf16.bin").write_bytes(bytes(hub_gamma_buf))
    (out_dir / "qkn_gamma_bf16.bin").write_bytes(bytes(qkn_gamma_buf))
    moe_bias_blob = b"".join(np.ascontiguousarray(b, dtype="<f4").tobytes() for b in moe_biases_f32)
    assert len(moe_bias_blob) == 22 * 32 * 4
    (out_dir / "moe_exp_bias_fp32.bin").write_bytes(moe_bias_blob)

    # Also build a 4 MiB Scheme-A sample (2 MiB CH0 + 2 MiB CH1) for fast Verilator Scheme-A boot perf verification
    sample_bytes = 2 * 1024 * 1024
    with open(out_dir / "ch0_linear.bin", "rb") as f0, open(out_dir / "ch1_linear.bin", "rb") as f1:
        s_modea, s_lin_beats = pk.build_scheme_a_boot_ch01(f0.read(sample_bytes), f1.read(sample_bytes))
    (out_dir / "boot_ch01_sample_modea.bin").write_bytes(s_modea)

    # Boot descriptors (Hub Gamma + QKN Gamma; Scheme-A sample beats documented in manifest)
    boot_descs = [
        pk.Desc256(
            opcode=pk.Opcode.OP_LOAD_HUB_GAMMA,
            ch_mask=0x7,
            dim_k=h_dim,
            aux_word_lo=len(hub_gamma_buf) // 16,  # 12,544 x 128b beats
            aux_word_hi=0,
        ),
        pk.Desc256(
            opcode=pk.Opcode.OP_LOAD_QKN_GAMMA,
            ch_mask=0x7,
            flag_last_desc=1,
            dim_k=head_dim,
            aux_word_lo=len(qkn_gamma_buf) // 16,  # 192 x 128b beats
            aux_word_hi=0,
        ),
    ]

    desc_bytes = bytearray()
    for d in v3_descs:
        b = d.pack_bytes()
        assert pk.Desc256.unpack_bytes(b) == d
        desc_bytes.extend(b)
    (out_dir / "desc_table.bin").write_bytes(bytes(desc_bytes))
    (out_dir / "boot_desc_table.bin").write_bytes(b"".join(d.pack_bytes() for d in boot_descs))
    with open(out_dir / "desc_table.hex", "w") as fh:
        for d in v3_descs:
            fh.write("".join(f"{w:08x}" for w in reversed(d.pack_words())) + "\n")

    manifest = {
        "model": "LFM2.5-8B-A1B",
        "mode": "nvfp4_w8lmh_real",
        "dp_abi": "DirectPackMode1_v3_frozen",
        "n_layers": n_layers,
        "hidden_size": h_dim,
        "head_dim": head_dim,
        "gqa_ratio": gqa,
        "vocab_size": vocab_size,
        "rms_eps": rms_eps,
        "rms_eps_fp32_hex": f"0x{rms_eps_u32:08x}",
        "rope_theta": 5_000_000.0,
        "rope_theta_sel": 2,
        "kvh_splits": list(kvh_splits),
        "qh_splits": list(qh_splits),
        "sc_splits": list(sc_splits),
        "dense_splits": list(dense_splits),
        "moe_splits": list(v3_moe_splits),
        "moe_exp_strides_beats": [moe_expert_beats(v3_moe_splits[c], h_dim)[2] for c in range(3)],
        "lmh_splits": list(lmh_splits),
        "desc_count": len(v3_descs),
        "boot_desc_count": len(boot_descs),
        "ch0_linear_beats": ch0_w_beats,
        "ch0_linear_bytes": ch0_w_beats * 64,
        "ch1_linear_beats": ch1_w_beats,
        "ch1_linear_bytes": ch1_w_beats * 64,
        "ch2_linear_beats": ch2_w_lin_beats,
        "ch2_modea_bytes": ch2_w_modea_bytes,
        "full_boot_ch01_linear_beats": 2 * max(ch0_w_beats, ch1_w_beats),
        "boot_sample_linear_beats": s_lin_beats,
        "boot_sample_bytes": len(s_modea),
        "sc_aux_base_beat": sc_aux_base_beat,
        "sc_aux_byte_base": f"0x{sc_aux_base_beat * 64:010x}",
        "sc_aux_slots": sc_slot_cnt,
        "sc_aux_slot_stride_beats": 256,
        "max_ctx": max_ctx,
        "kv_max_pages": kv_max_pages,
        "kv_head_stride_beats": kv_head_stride_beats,
        "kv_base_64k_start": LFM25_KV_BASE_64K_START,
        "kv_layer_stride_64k": kv_layer_stride_64k,
        "kv_end_64k": kv_end_64k,
        "kv_byte_base": f"0x{(LFM25_KV_BASE_64K_START << 10) * 64:010x}",
        "moe_bias_ps_base_beat": LFM25_MOE_BIAS_PS_BASE_BEAT,
        "moe_bias_ps_byte_base": f"0x{LFM25_MOE_BIAS_PS_BASE_BEAT * 64:010x}",
        "moe_bias_stride_bytes": 128,
        "moe_bias_layers": moe_layer_cnt,
        "gamma_hub_bytes": len(hub_gamma_buf),
        "gamma_hub_beats_128b": len(hub_gamma_buf) // 16,
        "qkn_gamma_bytes": len(qkn_gamma_buf),
        "qkn_gamma_beats_128b": len(qkn_gamma_buf) // 16,
        "qkn_gamma_layout": "neox_pair_bf16_d64_padded512b",
        "embed_tokens_bf16_path": str(emb_path),
        "repack_seconds": round(time.time() - t0, 2),
    }
    (out_dir / "pack_manifest.json").write_text(json.dumps(manifest, indent=2))

    # Also emit 256K long-context descriptor table + manifest sharing the exact same weight images!
    if max_ctx == 8192:
        kv256_pages, kv256_hstride, kv256_lstride = pk.compute_kv_layout(
            262144, head_dim, max(kvh_splits)
        )
        kv256_end_64k = LFM25_KV_BASE_64K_START + n_attn_layers * kv256_lstride
        assert kv256_end_64k <= (LFM25_MOE_BIAS_PS_BASE_BEAT >> 10)
        v3_descs_256k: List[pk.Desc256] = []
        a_idx = 0
        for d in v3_descs:
            d2 = pk.Desc256(**d.__dict__)
            if d2.opcode == pk.Opcode.OP_FA2_ATTN:
                kv_64k_256 = LFM25_KV_BASE_64K_START + a_idx * kv256_lstride
                d2.aux_word_hi = (d2.aux_word_hi & 0xFFFF_0000) | (kv_64k_256 & 0xFFFF)
                a_idx += 1
            v3_descs_256k.append(d2)
        assert a_idx == n_attn_layers
        (out_dir / "desc_table_256k.bin").write_bytes(b"".join(d.pack_bytes() for d in v3_descs_256k))
        with open(out_dir / "desc_table_256k.hex", "w") as fh:
            for d in v3_descs_256k:
                fh.write("".join(f"{w:08x}" for w in reversed(d.pack_words())) + "\n")
        man256 = dict(manifest)
        man256.update({
            "max_ctx": 262144,
            "kv_max_pages": kv256_pages,
            "kv_head_stride_beats": kv256_hstride,
            "kv_layer_stride_64k": kv256_lstride,
            "kv_end_64k": kv256_end_64k,
            "kv_byte_end": f"0x{(kv256_end_64k << 10) * 64:010x}",
        })
        (out_dir / "pack_manifest_256k.json").write_text(json.dumps(man256, indent=2))

    print(f"[repack_lfm25] PASS in {manifest['repack_seconds']}s (moe_splits={list(v3_moe_splits)}, "
          f"exp_strides={manifest['moe_exp_strides_beats']}): {len(v3_descs)} descs, "
          f"CH0={ch0_w_beats*64/1e9:.3f}GB, CH1={ch1_w_beats*64/1e9:.3f}GB, CH2_modea={ch2_w_modea_bytes/1e9:.3f}GB", flush=True)
    return manifest


# ==============================================================================
# 4. Direct Mmap 0-ULP Golden Runner for Transcoded 24L LFM2.5-8B-A1B
# ==============================================================================

class PackedLFM25V3Golden:
    """Executes ALL 24 real LFM2.5-8B-A1B layers DIRECTLY from packed_lfm25_24l_real/
    using mmap + exact airtllm_v3_golden.py 0-ULP kernels (< 1 GiB RAM).
    Proves 100% end-to-end consistency of desc_table.bin, ch0/ch1/ch2_modea.bin,
    gamma_hub_bf16.bin, qkn_gamma_bf16.bin, sc_aux_ch0..2, and moe_exp_bias_fp32.bin!
    """

    def __init__(self, packed_dir: Path, model_dir: Path) -> None:
        self.pdir = packed_dir
        self.mdir = model_dir
        self.man = json.loads((packed_dir / "pack_manifest.json").read_text())
        self.h_dim = int(self.man["hidden_size"])
        self.head_dim = int(self.man["head_dim"])
        self.gqa = int(self.man["gqa_ratio"])
        self.vocab_size = int(self.man["vocab_size"])
        self.n_layers = int(self.man["n_layers"])
        self.eps_u32 = np.uint32(int(self.man["rms_eps_fp32_hex"], 16))
        self.rope_theta = float(self.man["rope_theta"])
        self.kvh_splits = tuple(self.man["kvh_splits"])
        self.qh_splits = tuple(self.man["qh_splits"])
        self.sc_splits = tuple(self.man["sc_splits"])
        self.dense_splits = tuple(self.man["dense_splits"])
        self.moe_splits = tuple(self.man["moe_splits"])
        self.lmh_splits = tuple(self.man["lmh_splits"])

        raw_d = (packed_dir / "desc_table.bin").read_bytes()
        self.descs = [pk.Desc256.unpack_bytes(raw_d[i : i + 32]) for i in range(0, len(raw_d), 32)]

        self.hub_gamma = np.frombuffer((packed_dir / "gamma_hub_bf16.bin").read_bytes(), dtype="<u2").reshape(-1, self.h_dim)
        # QKN gamma: [6, 2 (Q/K), 64 (NeoX pairs: 32 valid + 32 pad), 2 (lo, hi)]
        qkn_raw = np.frombuffer((packed_dir / "qkn_gamma_bf16.bin").read_bytes(), dtype="<u2").reshape(-1, 2, 64, 2)
        half = self.head_dim // 2
        self.qkn_gamma = np.zeros((qkn_raw.shape[0], 2, self.head_dim), dtype=np.uint16)
        self.qkn_gamma[:, :, :half] = qkn_raw[:, :, :half, 0]
        self.qkn_gamma[:, :, half:] = qkn_raw[:, :, :half, 1]

        self.moe_biases = np.frombuffer((packed_dir / "moe_exp_bias_fp32.bin").read_bytes(), dtype="<u4").reshape(-1, 32)
        self.sc_aux = [
            (packed_dir / "sc_aux_ch0.bin").read_bytes(),
            (packed_dir / "sc_aux_ch1.bin").read_bytes(),
            g.mode_a_deinterleave_bytes((packed_dir / "sc_aux_ch2_modea.bin").read_bytes(), 18 * 256),
        ]
        # Verify CH2 Mode A SC aux matches linear file byte-for-byte!
        assert self.sc_aux[2] == (packed_dir / "sc_aux_ch2_linear.bin").read_bytes()

        self._fhs = [
            open(packed_dir / "ch0_linear.bin", "rb"),
            open(packed_dir / "ch1_linear.bin", "rb"),
            open(packed_dir / "ch2_modea.bin", "rb"),
            open(model_dir / "embed_tokens_bf16.bin", "rb"),
        ]
        self._mms = [mmap.mmap(fh.fileno(), 0, access=mmap.ACCESS_READ) for fh in self._fhs]
        self.reset_state()

    def close(self) -> None:
        for m in self._mms:
            m.close()
        for f in self._fhs:
            f.close()

    def reset_state(self) -> None:
        self.pos = 0
        self.sc_states = [
            [np.zeros((self.sc_splits[c], 2), dtype=np.uint32) for c in range(3)]
            for _ in range(18)
        ]
        self.kv_caches = [
            [g.LayerKVCache(self.kvh_splits[c], self.head_dim) for c in range(3)]
            for _ in range(6)
        ]

    def _read_ch_beats(self, ch: int, base_beat: int, n_beats: int) -> bytes:
        if ch < 2:
            return self._mms[ch][base_beat * 64 : (base_beat + n_beats) * 64]
        return read_modea_linear_bytes(self._mms[2], base_beat, n_beats)

    def _unpack_nvfp4_mat(self, ch: int, base_beat: int, n_out: int, k_dim: int) -> Tuple[np.ndarray, np.ndarray]:
        n_nblks = n_out // 32
        k_pad = align_up(k_dim, 128)
        n_kblks = k_pad // 128
        n_beats = n_nblks * n_kblks * pk.DP_SLOT_BEATS_NVFP4
        raw = self._read_ch_beats(ch, base_beat, n_beats)
        stride_b = n_kblks * pk.DP_SLOT_BEATS_NVFP4 * 64
        nibs = np.empty((n_out, k_pad), dtype=np.uint8)
        scs = np.empty((n_out, k_pad // 16), dtype=np.uint8)
        for nb in range(n_nblks):
            n_c, s_c = g.directunpack_nvfp4_nblk(raw[nb * stride_b : (nb + 1) * stride_b], k_pad)
            nibs[nb * 32 : (nb + 1) * 32] = n_c
            scs[nb * 32 : (nb + 1) * 32] = s_c
        return nibs, scs

    def _unpack_wgu_interleaved(self, ch: int, base_beat: int, n_out: int, k_dim: int) -> Tuple[np.ndarray, np.ndarray, np.ndarray, np.ndarray]:
        n_nblks = n_out // 32
        n_kblks = k_dim // 128
        nb_beats = n_kblks * pk.DP_SLOT_BEATS_NVFP4
        raw = self._read_ch_beats(ch, base_beat, 2 * n_nblks * nb_beats)
        stride_b = nb_beats * 64
        gn = np.empty((n_out, k_dim), dtype=np.uint8)
        gs = np.empty((n_out, k_dim // 16), dtype=np.uint8)
        un = np.empty((n_out, k_dim), dtype=np.uint8)
        us = np.empty((n_out, k_dim // 16), dtype=np.uint8)
        for nb in range(n_nblks):
            off_g = (2 * nb) * stride_b
            off_u = (2 * nb + 1) * stride_b
            gn[nb * 32 : (nb + 1) * 32], gs[nb * 32 : (nb + 1) * 32] = g.directunpack_nvfp4_nblk(raw[off_g : off_g + stride_b], k_dim)
            un[nb * 32 : (nb + 1) * 32], us[nb * 32 : (nb + 1) * 32] = g.directunpack_nvfp4_nblk(raw[off_u : off_u + stride_b], k_dim)
        return gn, gs, un, us

    def _unpack_wint8_mat(self, ch: int, base_beat: int, n_out: int, k_dim: int) -> Tuple[np.ndarray, np.ndarray]:
        n_nblks = n_out // 16
        n_kblks = k_dim // 128
        nb_beats = n_kblks * pk.DP_WGT_BEATS_WINT8 + pk.DP_WSC_BEATS_WINT8_KB0
        raw = self._read_ch_beats(ch, base_beat, n_nblks * nb_beats)
        stride_b = nb_beats * 64
        qi = np.empty((n_out, k_dim), dtype=np.int8)
        sc = np.empty((n_out,), dtype=np.uint32)
        for nb in range(n_nblks):
            q_c, s_c = g.directunpack_wint8_nblk(raw[nb * stride_b : (nb + 1) * stride_b], k_dim)
            qi[nb * 16 : (nb + 1) * 16] = q_c
            sc[nb * 16 : (nb + 1) * 16] = s_c
        return qi, sc

    def _read_sc_conv_w(self, ch: int, sc_slot: int) -> np.ndarray:
        hc = self.sc_splits[ch]
        slot_b = self.sc_aux[ch][sc_slot * 256 * 64 : (sc_slot + 1) * 256 * 64]
        st_b = (hc // 8) * 64
        w_planar = np.frombuffer(slot_b[st_b : st_b + 3 * hc * 4], dtype="<u4").reshape(3, hc)
        return np.ascontiguousarray(w_planar.T)  # [hc, 3]

    def _run_lm_head_chunked(
        self,
        a_q: np.ndarray,
        a_sc: np.ndarray,
        d: pk.Desc256,
        return_full_logits: bool = False,
    ) -> Tuple[List[List[Tuple[int, int]]], List[Tuple[int, int]], Optional[np.ndarray]]:
        """Stream LM_HEAD W_INT8 in 4K-col chunks per channel -> 0-ULP Local & Global TopK-16."""
        bases = (d.base_ch0_beat, d.base_ch1_beat, d.base_ch2_beat)
        dims = (d.dim_n_ch0, d.dim_n_ch1, d.dim_n_ch2)
        k_dim = d.dim_k
        n_kblks = k_dim // 128
        nb_beats = n_kblks * pk.DP_WGT_BEATS_WINT8 + pk.DP_WSC_BEATS_WINT8_KB0
        ch_tk = []
        full_parts = [] if return_full_logits else None
        v_off = 0
        for c in range(3):
            nc = dims[c]
            logits_c = np.empty(nc, dtype=np.uint32)
            for col0 in range(0, nc, 4096):
                blk = min(4096, nc - col0)
                b_blk = bases[c] + (col0 // 16) * nb_beats
                qi, sc = self._unpack_wint8_mat(c, b_blk, blk, k_dim)
                logits_c[col0 : col0 + blk] = g.gemm_wint8_u32(a_q, a_sc, qi, sc)
            ch_tk.append(g.local_topk16(logits_c, v_off, self.vocab_size))
            if full_parts is not None:
                full_parts.append(logits_c)
            v_off += nc
        full_u32 = np.concatenate(full_parts)[: self.vocab_size] if full_parts is not None else None
        return ch_tk, g.global_topk16_merge(ch_tk), full_u32

    def forward_batch(
        self,
        tok_ids: Sequence[int],
        compute_logits: bool = True,
        trace_layers: Tuple[int, ...] = (0, 1, 2, 12, 23),
        return_full_logits: bool = False,
    ) -> Tuple[Optional[List[Tuple[int, int]]], Dict]:
        """Run M>=1 tokens (M=1 decode OR M>1 prefill) strictly executing self.descs 0-ULP!"""
        m_rows = len(tok_ids)
        pos0 = self.pos

        # Read BF16 embeddings from mmap
        res_u32 = np.empty((m_rows, self.h_dim), dtype=np.uint32)
        for r, tid in enumerate(tok_ids):
            off = int(tid) * self.h_dim * 2
            e_u16 = np.frombuffer(self._mms[3][off : off + self.h_dim * 2], dtype="<u2")
            res_u32[r] = g.bf16_to_fp32_u32(e_u16)

        diag: Dict = {
            "pos_start": pos0,
            "batch_m": m_rows,
            "tok_ids": [int(t) for t in tok_ids],
            "embed_last_u32": res_u32[-1].copy(),
            "layer_res_last": {},
            "moe_top4_last": {},
        }

        cur_a_q: Optional[np.ndarray] = None
        cur_a_sc: Optional[np.ndarray] = None
        cur_x_norm: Optional[np.ndarray] = None
        cur_attn_oq: List[Optional[np.ndarray]] = [None, None, None]
        cur_attn_osc: List[Optional[np.ndarray]] = [None, None, None]
        cur_ebias: Optional[np.ndarray] = None
        sc_base_global = int(self.man["sc_aux_base_beat"])

        ch_tk = None
        g_tk = None

        for d in self.descs:
            op = d.opcode
            if op == pk.Opcode.OP_EMB_LOOKUP:
                continue
            elif op == pk.Opcode.OP_RMSNORM_QUANT:
                assert d.flag_res_add == 0
                slot = (d.layer_idx * 2 + d.gamma_sub_idx) if d.layer_idx < 32 else d.layer_idx
                gamma_bf16 = self.hub_gamma[slot]
                _, x_n, _, _ = g.rmsnorm_u32(res_u32, gamma_bf16, eps_u32=self.eps_u32)
                cur_x_norm = x_n
                cur_a_q, cur_a_sc = g.quant_pure_a8_group16(x_n)
                if d.layer_idx == self.n_layers:
                    diag["h_fin_last_u32"] = x_n[-1].copy()

            elif op == pk.Opcode.OP_FUSED_SHORTCONV:
                sc_slot = (d.aux_word_lo - sc_base_global) // 256
                ts_in = np.uint32(g.bf16_to_fp32_u32(d.aux_word_hi & 0xFFFF))
                ts_out = np.uint32(g.bf16_to_fp32_u32((d.aux_word_hi >> 16) & 0xFFFF))
                bases = (d.base_ch0_beat, d.base_ch1_beat, d.base_ch2_beat)
                dims = (d.dim_n_ch0, d.dim_n_ch1, d.dim_n_ch2)
                out_parts = []
                for c in range(3):
                    hc = dims[c]
                    win_n, win_s = self._unpack_nvfp4_mat(c, bases[c], 3 * hc, d.dim_k)
                    win_beats = (3 * hc // 32) * (d.dim_k // 128) * pk.DP_SLOT_BEATS_NVFP4
                    wout_n, wout_s = self._unpack_nvfp4_mat(c, bases[c] + win_beats, d.dim_k, hc)
                    conv_w = self._read_sc_conv_w(c, sc_slot)

                    bcx = g.gemm_nvfp4_u32(cur_a_q, cur_a_sc, win_n, win_s, ts_in)  # [M, 3*hc]
                    st = self.sc_states[sc_slot][c]
                    if pos0 == 0:
                        st = np.zeros_like(st)
                    yq = np.empty((m_rows, hc), dtype=np.int8)
                    ysc = np.empty((m_rows, hc // 16), dtype=np.uint16)
                    for r in range(m_rows):
                        _, st, qr, scr = g.shortconv_k3_step_u32(
                            bcx[r, 0:hc], bcx[r, hc : 2 * hc], bcx[r, 2 * hc : 3 * hc], conv_w, st
                        )
                        yq[r] = qr
                        ysc[r] = scr
                    self.sc_states[sc_slot][c] = st
                    out_parts.append(g.gemm_nvfp4_u32(yq, ysc, wout_n, wout_s, ts_out))
                delta = g.allreduce_3ch_u32(out_parts[0], out_parts[1], out_parts[2])
                res_u32 = g.fp32_add_u32(res_u32, delta)

            elif op == pk.Opcode.OP_FA2_ATTN:
                attn_slot = (d.aux_word_lo >> 25) & 0x7F
                ts_qkv = np.uint32(g.bf16_to_fp32_u32((d.aux_word_hi >> 16) & 0xFFFF))
                bases = (d.base_ch0_beat, d.base_ch1_beat, d.base_ch2_beat)
                q_norm_b = self.qkn_gamma[attn_slot, 0]
                k_norm_b = self.qkn_gamma[attn_slot, 1]
                for c in range(3):
                    nkvh = self.kvh_splits[c]
                    nqh = self.qh_splits[c]
                    qn = nqh * self.head_dim
                    kn = nkvh * self.head_dim
                    qkv_n, qkv_s = self._unpack_nvfp4_mat(c, bases[c], qn + 2 * kn, d.dim_k)
                    qkv_out = g.gemm_nvfp4_u32(cur_a_q, cur_a_sc, qkv_n, qkv_s, ts_qkv)
                    q_raw = qkv_out[:, :qn].reshape(m_rows, nqh, self.head_dim)
                    k_raw = qkv_out[:, qn : qn + kn].reshape(m_rows, nkvh, self.head_dim)
                    v_raw = qkv_out[:, qn + kn :].reshape(m_rows, nkvh, self.head_dim)

                    kv = self.kv_caches[attn_slot][c]
                    attn_o = np.empty((m_rows, nqh, self.head_dim), dtype=np.uint32)
                    for r in range(m_rows):
                        q_pos = pos0 + r
                        q_b = g.qkn_rope_head_bf16(q_raw[r], q_pos, self.rope_theta, q_norm_b, self.eps_u32)
                        k_b = g.qkn_rope_head_bf16(k_raw[r], q_pos, self.rope_theta, k_norm_b, self.eps_u32)
                        v_b = g.fp32_to_bf16_u16(v_raw[r])
                        kv.append_token(k_b, v_b)
                        for kh in range(nkvh):
                            for pair in range(self.gqa // 2):
                                h0 = self.gqa * kh + 2 * pair
                                h1 = h0 + 1
                                oh0, oh1 = g.fa2_dual_head_u32(q_b[h0], q_b[h1], kv, kh, q_pos)
                                attn_o[r, h0] = oh0
                                attn_o[r, h1] = oh1
                    cur_attn_oq[c], cur_attn_osc[c] = g.quant_pure_a8_group16(attn_o.reshape(m_rows, qn))

            elif op == pk.Opcode.OP_GEMM:
                ts_wo = np.uint32(d.aux_word_lo)
                bases = (d.base_ch0_beat, d.base_ch1_beat, d.base_ch2_beat)
                k_ch2 = (d.aux_word_hi & 0xFFFF) if (d.flag_moe_asym_split and (d.aux_word_hi & 0xFFFF)) else d.dim_k
                ks = (d.dim_k, d.dim_k, k_ch2)
                o_parts = []
                for c in range(3):
                    wn, ws = self._unpack_nvfp4_mat(c, bases[c], d.dim_n_ch0, ks[c])
                    o_parts.append(g.gemm_nvfp4_u32(cur_attn_oq[c], cur_attn_osc[c], wn, ws, ts_wo))
                delta = g.allreduce_3ch_u32(o_parts[0], o_parts[1], o_parts[2])
                res_u32 = g.fp32_add_u32(res_u32, delta)

            elif op == pk.Opcode.OP_FUSED_MLP:
                ts_gu = np.uint32(g.bf16_to_fp32_u32(d.aux_word_hi & 0xFFFF))
                ts_dn = np.uint32(g.bf16_to_fp32_u32((d.aux_word_hi >> 16) & 0xFFFF))
                bases = (d.base_ch0_beat, d.base_ch1_beat, d.base_ch2_beat)
                dims = (d.dim_n_ch0, d.dim_n_ch1, d.dim_n_ch2)
                d_parts = []
                for c in range(3):
                    fc = dims[c]
                    gn, gs, un, us = self._unpack_wgu_interleaved(c, bases[c], fc, d.dim_k)
                    wgu_beats = (fc // 32) * 2 * (d.dim_k // 128) * pk.DP_SLOT_BEATS_NVFP4
                    dn, ds = self._unpack_nvfp4_mat(c, bases[c] + wgu_beats, d.dim_k, fc)
                    g_o = g.gemm_nvfp4_u32(cur_a_q, cur_a_sc, gn, gs, ts_gu)
                    u_o = g.gemm_nvfp4_u32(cur_a_q, cur_a_sc, un, us, ts_gu)
                    _, fq, fsc = g.fused_mlp_swiglu_u32(g_o, u_o)
                    d_parts.append(g.gemm_nvfp4_u32(fq, fsc, dn, ds, ts_dn))
                delta = g.allreduce_3ch_u32(d_parts[0], d_parts[1], d_parts[2])
                res_u32 = g.fp32_add_u32(res_u32, delta)
                if d.layer_idx in trace_layers:
                    diag["layer_res_last"][d.layer_idx] = res_u32[-1].copy()

            elif op == pk.Opcode.OP_LOAD_HUB_GAMMA and d.flag_moe_asym_split == 1:
                moe_idx = (d.base_ch2_beat - LFM25_MOE_BIAS_PS_BASE_BEAT) // 2
                cur_ebias = self.moe_biases[moe_idx]

            elif op == pk.Opcode.OP_MOE_LAYER:
                # 1. Router GEMM on CH0 (W_INT8 32 x 2048)
                rq, rsc = self._unpack_wint8_mat(0, d.aux_word_lo, 32, d.dim_k)
                r_logits = g.gemm_wint8_u32(cur_a_q, cur_a_sc, rq, rsc)  # [M, 32]
                top4_ids, top4_w = g.moe_router_top4_u32(
                    r_logits,
                    expert_bias_u32=cur_ebias if d.flag_qkn_en else None,
                    norm_topk_prob=bool(d.flag_rope_en),
                )
                if d.layer_idx in trace_layers:
                    diag["moe_top4_last"][d.layer_idx] = {
                        "ids": [int(x) for x in top4_ids[-1]],
                        "w_hex": [f"0x{int(x):08x}" for x in top4_w[-1]],
                    }

                # 2. Only unpack & run ACTIVE experts (4/32 for M=1!)
                ts_gu = np.uint32(g.bf16_to_fp32_u32(d.aux_word_hi & 0xFFFF))
                ts_dn = np.uint32(g.bf16_to_fp32_u32((d.aux_word_hi >> 16) & 0xFFFF))
                bases = (d.base_ch0_beat, d.base_ch1_beat, d.base_ch2_beat)
                dims = (d.dim_n_ch0, d.dim_n_ch1, d.dim_n_ch2)
                ch_geom = [moe_expert_beats(dims[c], d.dim_k) for c in range(3)]
                moe_acc = np.zeros((m_rows, self.h_dim), dtype=np.uint32)
                for e in range(32):
                    pairs = [(r, s) for r in range(m_rows) for s in range(4) if int(top4_ids[r, s]) == e]
                    if not pairs:
                        continue
                    # Unpack active expert e once across all chunks
                    exp_w = []
                    for c in range(3):
                        fc = dims[c]
                        wgu_b, _, exp_s = ch_geom[c]
                        eb = bases[c] + e * exp_s
                        gn, gs, un, us = self._unpack_wgu_interleaved(c, eb, fc, d.dim_k)
                        dn, ds = self._unpack_nvfp4_mat(c, eb + wgu_b, d.dim_k, fc)
                        exp_w.append((gn, gs, un, us, dn, ds))
                    for st_i in range(0, len(pairs), g.TILE_MAX_ROWS):
                        chunk = pairs[st_i : st_i + g.TILE_MAX_ROWS]
                        tok_r = [p[0] for p in chunk]
                        gq, gsc = g.quant_pure_a8_group16(cur_x_norm[tok_r])
                        d_parts = []
                        for c in range(3):
                            gn, gs, un, us, dn, ds = exp_w[c]
                            g_o = g.gemm_nvfp4_u32(gq, gsc, gn, gs, ts_gu)
                            u_o = g.gemm_nvfp4_u32(gq, gsc, un, us, ts_gu)
                            _, fq, fsc = g.fused_mlp_swiglu_u32(g_o, u_o)
                            k_pad = dn.shape[1]
                            if fq.shape[1] < k_pad:
                                fq_p = np.zeros((fq.shape[0], k_pad), dtype=np.int8)
                                fq_p[:, : fq.shape[1]] = fq
                                fsc_p = np.zeros((fsc.shape[0], k_pad // 16), dtype=np.uint16)
                                fsc_p[:, : fsc.shape[1]] = fsc
                                fq, fsc = fq_p, fsc_p
                            d_parts.append(g.gemm_nvfp4_u32(fq, fsc, dn, ds, ts_dn))
                        exp_out = g.allreduce_3ch_u32(d_parts[0], d_parts[1], d_parts[2])
                        for loc_i, (r, s) in enumerate(chunk):
                            wt = g.fp32_mul_u32(exp_out[loc_i], top4_w[r, s])
                            moe_acc[r] = g.fp32_add_u32(moe_acc[r], wt)
                res_u32 = g.fp32_add_u32(res_u32, moe_acc)
                if d.layer_idx in trace_layers:
                    diag["layer_res_last"][d.layer_idx] = res_u32[-1].copy()

            elif op == pk.Opcode.OP_LM_HEAD_TOPK:
                if compute_logits:
                    ch_tk, g_tk, full_u32 = self._run_lm_head_chunked(
                        cur_a_q[-1], cur_a_sc[-1], d, return_full_logits=return_full_logits
                    )
                    diag["ch_topk"] = ch_tk
                    diag["global_topk"] = g_tk
                    if full_u32 is not None:
                        diag["full_logits_u32"] = full_u32
            elif op == pk.Opcode.OP_OCM_FLUSH:
                continue

        self.pos += m_rows
        return g_tk, diag


def run_lfm25_real_golden(
    packed_dir: Path,
    model_dir: Path,
    src_dir: Path,
    out_dir: Path,
    n_gen: int = 8,
) -> Dict:
    """Run real 24L LFM2.5-8B-A1B:
    1. 10-tok prompt ('Why are FPGAs fast for AI?') + 8-tok autoregressive decode (pos=0..17)
       dumped step-by-step (0-ULP TopK-16, layer checkpoints, decoded text vs HF FP32).
    2. Also verifies M=10 Prefill matches sequential decode pos=0..9 0-ULP!
    """
    from tokenizers import Tokenizer

    out_dir.mkdir(parents=True, exist_ok=True)
    tok = Tokenizer.from_file(str(model_dir / "tokenizer.json"))
    meta_path = src_dir / "golden_meta.json"
    assert meta_path.exists(), f"Missing real 24L HF golden_meta.json at {meta_path}"
    if "smoke" in src_dir.name.lower():
        raise ValueError(
            f"Refusing to load HF FP32 reference from smoke dir {src_dir!s}! "
            "Pass the full 24L reference dir (e.g., .../lfm25_8b_nvfp4)."
        )
    meta_src = json.loads(meta_path.read_text())
    prompt = meta_src["prompt"]
    prompt_ids = list(meta_src["prompt_ids"])
    fp32_gen_ids = list(meta_src["fp32_gen_ids"])
    fp32_gen_text = meta_src["fp32_gen_text"]
    src_v3_gen_ids = list(meta_src.get("v3_gen_ids", []))
    assert len(fp32_gen_ids) >= n_gen, (
        f"HF reference {meta_path} only has {len(fp32_gen_ids)} fp32_gen_ids (need >= {n_gen}); "
        "do not point --src-dir at a 4L smoke directory!"
    )

    m = PackedLFM25V3Golden(packed_dir, model_dir)
    t0 = time.time()

    # 1. Single-token pos=0 + sequential 10-token prompt (pos=0..9)
    print(f"[lfm25_golden] Running 10-tok prompt {prompt!r} + {n_gen} autoregressive tokens...", flush=True)
    pos0_diag = None
    prompt_last_diag = None
    for idx, tid in enumerate(prompt_ids):
        is_first = (idx == 0)
        is_last = (idx == len(prompt_ids) - 1)
        g_tk, diag = m.forward_batch(
            [tid], compute_logits=(is_first or is_last), return_full_logits=is_last
        )
        if is_first:
            pos0_diag = diag
            print(f"  pos=0 (tok={tid}): top1={g_tk[0][0]} (0x{g_tk[0][1]:08x})", flush=True)
        if is_last:
            prompt_last_diag = diag
            print(f"  pos={idx} (prompt end, tok={tid}): top1={g_tk[0][0]} ({tok.decode([g_tk[0][0]])!r}, 0x{g_tk[0][1]:08x})", flush=True)

    # Dump pos=0 and pos=9 binary checkpoints
    def _save_ckpt(prefix: str, d: Dict) -> None:
        (out_dir / f"{prefix}embed_u32.bin").write_bytes(np.ascontiguousarray(d["embed_last_u32"], dtype="<u4").tobytes())
        (out_dir / f"{prefix}h_fin_u32.bin").write_bytes(np.ascontiguousarray(d["h_fin_last_u32"], dtype="<u4").tobytes())
        for l_id, arr in d["layer_res_last"].items():
            (out_dir / f"{prefix}layer{l_id:02d}_res_u32.bin").write_bytes(np.ascontiguousarray(arr, dtype="<u4").tobytes())

    _save_ckpt("pos0_", pos0_diag)
    _save_ckpt("prompt_end_", prompt_last_diag)

    # 2. Autoregressive generation (n_gen tokens: gen[0] from pos=9, gen[1..n_gen-1] from pos=10..10+n_gen-2)
    gen_steps = []
    cur_tok = prompt_last_diag["global_topk"][0][0]
    gen_ids = [cur_tok]
    gen_steps.append({
        "gen_idx": 0,
        "pos": len(prompt_ids) - 1,
        "in_tok": prompt_ids[-1],
        "out_tok": cur_tok,
        "out_piece": tok.decode([cur_tok]),
        "global_topk": prompt_last_diag["global_topk"],
        "ch_topk": prompt_last_diag["ch_topk"],
        "moe_top4": prompt_last_diag["moe_top4_last"],
    })
    for step in range(1, n_gen):
        g_tk, diag = m.forward_batch([cur_tok], compute_logits=True)
        nxt = g_tk[0][0]
        gen_ids.append(nxt)
        (out_dir / f"gen{step:02d}_pos{diag['pos_start']:02d}_h_fin_u32.bin").write_bytes(
            np.ascontiguousarray(diag["h_fin_last_u32"], dtype="<u4").tobytes()
        )
        gen_steps.append({
            "gen_idx": step,
            "pos": diag["pos_start"],
            "in_tok": cur_tok,
            "out_tok": nxt,
            "out_piece": tok.decode([nxt]),
            "global_topk": diag["global_topk"],
            "ch_topk": diag["ch_topk"],
            "moe_top4": diag["moe_top4_last"],
        })
        print(f"  gen[{step}] pos={diag['pos_start']} in={cur_tok} -> out={nxt} ({tok.decode([nxt])!r}, 0x{g_tk[0][1]:08x})", flush=True)
        cur_tok = nxt

    gen_text = tok.decode(gen_ids)
    exact_vs_fp32 = sum(1 for a, b in zip(gen_ids, fp32_gen_ids[:n_gen]) if a == b)
    exact_vs_src_v3 = sum(1 for a, b in zip(gen_ids, src_v3_gen_ids[:n_gen]) if a == b)

    # Full-vocab Logit Cosine & Top-1/Top-5 vs real 24L HF FP32 prefill logits (if present)
    prefill_logit_cosine = None
    prefill_top1_match = (gen_ids[0] == fp32_gen_ids[0])
    prefill_top5_match = (fp32_gen_ids[0] in [x[0] for x in prompt_last_diag["global_topk"][:5]])
    hf_logits_bin = src_dir / "golden_fp32_logits_prefill.bin"
    if hf_logits_bin.exists() and "full_logits_u32" in prompt_last_diag:
        hf_lg = np.frombuffer(hf_logits_bin.read_bytes(), dtype="<f4").astype(np.float64)
        hw_lg = g.u32_to_f32(prompt_last_diag["full_logits_u32"]).astype(np.float64)
        assert hf_lg.shape == hw_lg.shape, f"HF logits shape {hf_lg.shape} != HW {hw_lg.shape}"
        denom = float(np.linalg.norm(hf_lg) * np.linalg.norm(hw_lg))
        prefill_logit_cosine = round(float(np.dot(hf_lg, hw_lg) / denom), 6) if denom > 0 else 0.0
        print(
            f"[lfm25_golden] Real 24L HF FP32 Prefill Full-Vocab ({len(hw_lg)}) Logit Cosine = {prefill_logit_cosine:.6f} "
            f"| Top-1={prefill_top1_match} Top-5={prefill_top5_match}",
            flush=True,
        )

    print(f"[lfm25_golden] Generated ({n_gen} tok, {time.time()-t0:.1f}s): {gen_text!r}", flush=True)
    print(f"  HF FP32 ref ({n_gen} tok): {tok.decode(fp32_gen_ids[:n_gen])!r} -> exact_match={exact_vs_fp32}/{n_gen}", flush=True)
    print(f"  Src v3 ref  ({n_gen} tok): {tok.decode(src_v3_gen_ids[:n_gen])!r} -> exact_match={exact_vs_src_v3}/{n_gen}", flush=True)

    # 3. Verify M=10 Prefill matches sequential decode pos=0..9 0-ULP!
    m.reset_state()
    pf_tk, pf_diag = m.forward_batch(prompt_ids, compute_logits=True)
    h_fin_diff = int(np.sum(pf_diag["h_fin_last_u32"] != prompt_last_diag["h_fin_last_u32"]))
    tk_match = (pf_tk == prompt_last_diag["global_topk"])
    print(f"[lfm25_golden] Prefill M=10 vs Sequential Decode pos=0..9: h_fin_diffs={h_fin_diff}/2048, topk16_exact={tk_match}", flush=True)
    assert h_fin_diff == 0 and tk_match, "Prefill M=10 != Sequential Decode pos=0..9!"
    m.close()

    summary = {
        "model": "LFM2.5-8B-A1B",
        "hf_ref_dir": str(src_dir),
        "prompt": prompt,
        "prompt_ids": prompt_ids,
        "n_gen": n_gen,
        "golden_gen_ids": gen_ids,
        "golden_gen_text": gen_text,
        "hf_fp32_gen_ids": fp32_gen_ids[:n_gen],
        "hf_fp32_gen_text": tok.decode(fp32_gen_ids[:n_gen]),
        "hf_fp32_full_text": fp32_gen_text,
        "exact_match_vs_hf_fp32": f"{exact_vs_fp32}/{n_gen}",
        "exact_match_vs_src_v3": f"{exact_vs_src_v3}/{n_gen}",
        "prefill_top1_match_vs_hf_fp32": prefill_top1_match,
        "prefill_top5_match_vs_hf_fp32": prefill_top5_match,
        "prefill_logit_cosine_vs_hf_fp32": prefill_logit_cosine,
        "prefill_m10_0ulp_eq_seq_decode": True,
        "pos0_tok_id": prompt_ids[0],
        "pos0_global_topk": pos0_diag["global_topk"],
        "pos0_ch_topk": pos0_diag["ch_topk"],
        "pos0_moe_top4": pos0_diag["moe_top4_last"],
        "gen_steps": gen_steps,
        "runtime_seconds": round(time.time() - t0, 2),
    }
    (out_dir / "trace_summary.json").write_text(json.dumps(summary, indent=2))
    return summary


# ==============================================================================
# 5. Real 28-Layer Qwen3-0.6B 16-Token Autoregressive 0-ULP Trace Dumper
# ==============================================================================

def dump_qwen3_gen16_traces(qwen3_dir: Path, vectors_dir: Path, n_gen: int = 16) -> Dict:
    """Dump per-step 0-ULP Golden token IDs, TopK-16 scores, h_fin, and real decoded English
    for 5-tok prompt + 16 generated tokens across BOTH nvfp4_w8lmh AND int8 modes!
    """
    from tokenizers import Tokenizer

    tok = Tokenizer.from_file(str(qwen3_dir / "tokenizer.json"))
    prompt = "The capital of France is"
    prompt_ids = tok.encode(prompt).ids

    hf = g.Qwen3HFReference(qwen3_dir)
    for tid in prompt_ids:
        lg = hf.forward_token(tid)
    hf_ids = [int(np.argmax(lg))]
    for _ in range(n_gen - 1):
        lg = hf.forward_token(hf_ids[-1])
        hf_ids.append(int(np.argmax(lg)))
    hf_text = tok.decode(hf_ids)
    del hf
    gc.collect()
    print(f"[qwen3_gen16] HF FP32 ({n_gen} tok): {hf_text!r}", flush=True)

    out_summary = {"prompt": prompt, "prompt_ids": prompt_ids, "hf_fp32_ids": hf_ids, "hf_fp32_text": hf_text, "modes": {}}

    for mode in ("nvfp4_w8lmh", "int8"):
        t0 = time.time()
        td = vectors_dir / f"vec_qwen3_28l_{mode}"
        td.mkdir(parents=True, exist_ok=True)
        m = g.Qwen3V3Golden(qwen3_dir, mode=mode)
        steps = []
        for idx, tid in enumerate(prompt_ids):
            is_last = (idx == len(prompt_ids) - 1)
            tk, _, tr = m.forward_token(tid, return_trace=is_last, compute_logits=is_last)
            if is_last:
                cur_tok = tk[0][0]
                (td / f"gen00_pos{idx:02d}_h_fin_u32.bin").write_bytes(tr["h_fin_u32"].tobytes())
                steps.append({
                    "gen_idx": 0, "pos": idx, "in_tok": tid, "out_tok": cur_tok,
                    "out_piece": tok.decode([cur_tok]), "global_topk": tr["global_topk"], "ch_topk": tr["ch_topk"],
                })
        gen_ids = [cur_tok]
        for step in range(1, n_gen):
            pos = len(prompt_ids) - 1 + step
            tk, _, tr = m.forward_token(cur_tok, return_trace=True, compute_logits=True)
            nxt = tk[0][0]
            gen_ids.append(nxt)
            (td / f"gen{step:02d}_pos{pos:02d}_h_fin_u32.bin").write_bytes(tr["h_fin_u32"].tobytes())
            steps.append({
                "gen_idx": step, "pos": pos, "in_tok": cur_tok, "out_tok": nxt,
                "out_piece": tok.decode([nxt]), "global_topk": tr["global_topk"], "ch_topk": tr["ch_topk"],
            })
            cur_tok = nxt
        gen_text = tok.decode(gen_ids)
        rec = {
            "mode": mode,
            "prompt": prompt,
            "prompt_ids": prompt_ids,
            "n_gen": n_gen,
            "golden_gen_ids": gen_ids,
            "golden_gen_text": gen_text,
            "hf_fp32_ids": hf_ids,
            "hf_fp32_text": hf_text,
            "gen_steps": steps,
            "runtime_seconds": round(time.time() - t0, 2),
        }
        (td / "gen16_trace.json").write_text(json.dumps(rec, indent=2))
        out_summary["modes"][mode] = {
            "golden_gen_ids": gen_ids,
            "golden_gen_text": gen_text,
            "runtime_seconds": rec["runtime_seconds"],
        }
        print(f"[qwen3_gen16] [{mode}] ({rec['runtime_seconds']}s): {gen_text!r}", flush=True)
        del m
        gc.collect()
    return out_summary


def main() -> None:
    ap = argparse.ArgumentParser(description="airtllm_v3 Real LFM2.5-8B-A1B Transcoder & Full-Model Golden Traces")
    ap.add_argument("--repack-lfm25", action="store_true", help="Transcode 24L LFM2.5-8B-A1B weights into DirectPackMode=1")
    ap.add_argument("--run-lfm25-golden", action="store_true", help="Run 24L LFM2.5-8B-A1B 0-ULP Golden directly on packed dir")
    ap.add_argument("--dump-qwen3-gen16", action="store_true", help="Dump 28L Qwen3-0.6B 16-token autoregressive traces")
    ap.add_argument("--src-dir", type=str, default=None, help="Source real 5.1 GB LFM2.5 binary pack directory")
    ap.add_argument("--model-dir", type=str, default=None, help="HF LFM2.5-8B-A1B directory (config, tokenizer, embed_tokens_bf16.bin)")
    ap.add_argument("--packed-dir", type=str, default=None, help="Output / input airtllm_v3 packed_lfm25_24l_real directory")
    ap.add_argument("--vectors-dir", type=str, default=None, help="Output vectors directory")
    ap.add_argument("--qwen3-dir", type=str, default=None, help="HF Qwen3-0.6B model directory")
    ap.add_argument("--n-gen", type=int, default=8, help="Number of tokens to generate for LFM2.5 (default 8)")
    ap.add_argument("--qwen3-n-gen", type=int, default=16, help="Number of tokens to generate for Qwen3 (default 16)")
    ap.add_argument("--max-ctx", type=int, default=8192, help="Max KV context length in tokens (default 8192; e.g. 262144)")
    ap.add_argument("--moe-split", type=str, default="640:640:512", help="MoE intermediate channel split (e.g. '672:672:448' / '3:3:2' or '640:640:512' / '5:5:4')")
    ap.add_argument("--trace-subdir", type=str, default="vec_lfm25_24l_real", help="Output subdir under --vectors-dir for --run-lfm25-golden")
    args = ap.parse_args()

    if args.repack_lfm25:
        assert args.src_dir and args.model_dir and args.packed_dir
        repack_lfm25_real(
            Path(args.src_dir), Path(args.model_dir), Path(args.packed_dir),
            max_ctx=args.max_ctx, moe_split=args.moe_split,
        )
    if args.run_lfm25_golden:
        assert args.packed_dir and args.model_dir and args.src_dir and args.vectors_dir
        run_lfm25_real_golden(
            Path(args.packed_dir), Path(args.model_dir), Path(args.src_dir),
            Path(args.vectors_dir) / args.trace_subdir, n_gen=args.n_gen,
        )
    if args.dump_qwen3_gen16:
        assert args.qwen3_dir and args.vectors_dir
        dump_qwen3_gen16_traces(Path(args.qwen3_dir), Path(args.vectors_dir), n_gen=args.qwen3_n_gen)


if __name__ == "__main__":
    main()
