#!/usr/bin/env python3
"""
Generate compact, 0-ULP bit-exact LFM2.5-8B-A1B Hybrid Layer (ShortConv k=3 + 32-Expert Top-4 MoE)
full-chip test images (CH0/CH1/CH2 DirectPackMode=1 + Mode A + Hub gamma + expert bias + Golden TopK-16 & SC state)
for Wave 4 full-chip Verilator verification (`tb_w4_lfm25_signoff.cpp`).

Exercises ALL LFM2.5 hardware invariants on full-chip `airtllm_3ch_top`:
  1. 3-ch `OP_FUSED_SHORTCONV` (k=3, 3:3:2 split 96:96:64 of H=256, 4 causal steps -> exact final DDR state + AllReduce store-add)
  2. 32-expert Top-4 `OP_MOE_LAYER`:
      * M=64 batch forcing `TileMaxRows=42` chunking (64 rows -> 42 + 22 chunks!)
      * Exact LFM2.5 `5:5:4` asymmetric channel split (`640:640:512`, 128-aligned `kblks_dn = 5:5:4`!)
      * 64-row Gather from `u_norm_quant` Stage-3 row_buf
      * Planted empty experts (>=10 empty -> 1-cyc empty-expert skip verified!)
      * Shared cross-channel BF16-aligned NVFP4 tscales (`#136` Item #6)
      * Final `OP_RMSNORM_QUANT (SRC_RES_BUF)` -> `OP_LM_HEAD_TOPK` -> 0-ULP Global TopK-16 check!
"""

from __future__ import annotations

import json
import sys
from pathlib import Path
import numpy as np

TOOLS_DIR = Path(__file__).resolve().parents[2] / "tools"
sys.path.insert(0, str(TOOLS_DIR))

import airtllm_v3_golden as g
import pack_airtllm_v3 as p


def pack_nvfp4_shared_tscale(w_full: np.ndarray, bf16_tscale: bool = True):
    w_nib, w_sc, ts_u32 = g.quantize_weight_nvfp4(w_full)
    if bf16_tscale:
        ts_u32 = np.uint32(g.bf16_to_fp32_u32(g.fp32_to_bf16_u16(int(ts_u32))))
    return w_nib, w_sc, ts_u32


def main():
    out_dir = Path(sys.argv[1]) if len(sys.argv) > 1 else Path("./vectors/vec_lfm25_chip")
    out_dir.mkdir(parents=True, exist_ok=True)
    rng = np.random.default_rng(20260401)

    M = 64
    H = 256                      # Multiple of 128 (2 k_blks); fast full-chip Verilator run
    SC_SPLITS = (128, 128, 128)  # 3x128 = 384 (128-aligned for W_out k_blk=1 per channel!)
    H_SC = sum(SC_SPLITS)        # 384 -> note: H_SC must be multiple of 128; let's use H_SC = 256? Wait: 128+128+128=384!
    # Actually let's use H=256 for MoE (MOE_SPLITS=640:640:512) and H=384? Better: keep ONE uniform H=256 for MoE
    # and for ShortConv use H_sc_splits = (128, 128, 128) with H_in=256 -> W_in [3*128, 256], W_out [256, 128]!
    MOE_SPLITS = (640, 640, 512) # Exact LFM2.5 5:5:4 split (128-aligned!)
    F_MOE = sum(MOE_SPLITS)      # 1792
    N_EXP = 32
    VOCAB = 96                   # 32:32:32 W_INT8 readout head

    # 1. Input embeddings [M, H] (BF16 -> FP32) and 3 Hub gamma slots (slot0=op_norm, slot1=ffn_norm, slot2=final_norm)
    emb_bf16      = g.fp32_to_bf16_u16(g.f32_to_u32(rng.standard_normal((M, H)).astype(np.float32) * 0.5))
    res_init      = g.bf16_to_fp32_u32(emb_bf16)
    op_norm_bf16  = g.fp32_to_bf16_u16(g.f32_to_u32((rng.standard_normal(H) * 0.1 + 1.0).astype(np.float32)))
    ffn_norm_bf16 = g.fp32_to_bf16_u16(g.f32_to_u32((rng.standard_normal(H) * 0.1 + 1.0).astype(np.float32)))
    fin_norm_bf16 = g.fp32_to_bf16_u16(g.f32_to_u32((rng.standard_normal(H) * 0.1 + 1.0).astype(np.float32)))

    gamma_hub = np.concatenate([op_norm_bf16, ffn_norm_bf16, fin_norm_bf16])

    # 2. ShortConv k=3 (4 causal steps on token 0, H_tile=128 per channel, 3 channels -> H_out=256 AllReduce!)
    arenas = [p.ChannelArena(1), p.ChannelArena(1), p.ChannelArena(1)]
    sc_in_all  = rng.standard_normal((3, 3 * 128, H)).astype(np.float32) * 0.2
    sc_out_all = rng.standard_normal((3, H, 128)).astype(np.float32) * 0.2
    sc_in_nib, sc_in_sc, ts_sc_in   = pack_nvfp4_shared_tscale(sc_in_all.reshape(-1, H), bf16_tscale=True)
    sc_out_nib, sc_out_sc, ts_sc_out = pack_nvfp4_shared_tscale(sc_out_all.reshape(-1, 128), bf16_tscale=True)
    sc_in_nib  = sc_in_nib.reshape(3, 3 * 128, H)
    sc_in_sc   = sc_in_sc.reshape(3, 3 * 128, H // 16)
    sc_out_nib = sc_out_nib.reshape(3, H, 128)
    sc_out_sc  = sc_out_sc.reshape(3, H, 128 // 16)

    sc_wgt_bases = []
    sc_out_delta = 0
    for c in range(3):
        b_in = bytearray()
        for nb in range(0, 3 * 128, 32):
            b_in.extend(g.directpack_nvfp4_nblk(sc_in_nib[c, nb:nb + 32], sc_in_sc[c, nb:nb + 32]))
        b_out = bytearray()
        for nb in range(0, H, 32):
            b_out.extend(g.directpack_nvfp4_nblk(sc_out_nib[c, nb:nb + 32], sc_out_sc[c, nb:nb + 32]))
        base_in  = arenas[c].append(bytes(b_in))
        base_out = arenas[c].append(bytes(b_out))
        sc_wgt_bases.append(base_in)
        sc_out_delta = base_out - base_in

    # Planar conv_w [3, 3, 128] (BF16 zero-extended to FP32)
    sc_conv_w_bf16 = g.fp32_to_bf16_u16(g.f32_to_u32(rng.standard_normal((3, 3, 128)).astype(np.float32) * 0.3))
    sc_conv_w_u32  = g.bf16_to_fp32_u32(sc_conv_w_bf16) # shape [3_ch, 3_tap, 128]

    # Run 4-step ShortConv Golden on prompt tokens 0..3 -> capture final state & res_after_sc[step=3]
    sc_state = np.zeros((3, 2, 128), dtype=np.uint32) # planar [ch, 2_tap, 128]
    res_sc_steps = []
    for st in range(4):
        res_r = res_init[st]
        _, x_op, _, _ = g.rmsnorm_u32(res_r, op_norm_bf16, eps_u32=g.FP32_EPS_1E5)
        aq, asc = g.quant_pure_a8_group16(x_op)
        parts = []
        for c in range(3):
            bcx = g.gemm_nvfp4_u32(aq, asc, sc_in_nib[c], sc_in_sc[c], ts_sc_in)
            b_v, c_v, x_v = bcx[0:128], bcx[128:256], bcx[256:384]
            w_c = sc_conv_w_u32[c].T  # [128, 3]
            st_c = sc_state[c].T      # [128, 2]
            y_r, st_next, yq, ysc = g.shortconv_k3_step_u32(b_v, c_v, x_v, w_c, st_c)
            sc_state[c] = st_next.T
            parts.append(g.gemm_nvfp4_u32(yq, ysc, sc_out_nib[c], sc_out_sc[c], ts_sc_out))
        sc_delta = g.allreduce_3ch_u32(parts[0], parts[1], parts[2])
        res_sc_steps.append(g.fp32_add_u32(res_r, sc_delta))

    # 3. Router weights [32, H] (W_INT8) with no bias dependency: steer expert 0 > 42 rows and >=10 experts EMPTY!
    router_w_f32 = rng.standard_normal((N_EXP, H)).astype(np.float32) * 0.1
    # Use sign-correlated weight pattern with x_ffn_test so expert 0 scores highest on all 64 rows & experts 10..31 never win top-4
    _, x_ffn_test, _, _ = g.rmsnorm_u32(res_init, ffn_norm_bf16, eps_u32=g.FP32_EPS_1E5)
    fq_t, fsc_t = g.quant_pure_a8_group16(x_ffn_test)
    # Build deterministic row-sum steering vector from x_ffn_test
    x_mean = np.mean(x_ffn_test.view(np.float32), axis=0)
    router_w_f32[0] = np.sign(x_mean) * 0.5 + 0.05
    for e in range(1, 8):
        router_w_f32[e] = rng.standard_normal(H).astype(np.float32) * 0.25 + np.sign(x_mean) * 0.12
    for e in range(8, N_EXP):
        router_w_f32[e] = -np.sign(x_mean) * 0.6

    rw_i8, rw_sc = g.quantize_weight_int8(router_w_f32)
    r_logits = g.gemm_wint8_u32(fq_t, fsc_t, rw_i8, rw_sc)
    t4_ids, t4_w = g.moe_router_top4_u32(r_logits, expert_bias_u32=None, norm_topk_prob=True)
    counts = [int(np.sum(t4_ids == e)) for e in range(N_EXP)]
    empty_cnt = sum(1 for c in counts if c == 0)
    max_exp_rows = max(counts)
    assert max_exp_rows > 42 and empty_cnt >= 10, f"max_exp_rows={max_exp_rows}, empty_cnt={empty_cnt}"
    exp_bias_u32 = np.zeros(N_EXP, dtype=np.uint32)

    r_blob = bytearray()
    for nb in range(0, N_EXP, 16):
        r_blob.extend(g.directpack_wint8_nblk(rw_i8[nb:nb + 16], rw_sc[nb:nb + 16]))
    router_base_ch0 = arenas[0].append(bytes(r_blob))

    # 4. Pack 32 experts (5:5:4 = 640:640:512) with shared BF16 tscale_gu / tscale_wd
    all_wg = rng.standard_normal((N_EXP, F_MOE, H)).astype(np.float32) * 0.2
    all_wu = rng.standard_normal((N_EXP, F_MOE, H)).astype(np.float32) * 0.2
    all_wd = rng.standard_normal((N_EXP, H, F_MOE)).astype(np.float32) * 0.2

    joint_gu = np.concatenate([all_wg, all_wu], axis=1).reshape(N_EXP * 2 * F_MOE, H)
    jgu_nib, jgu_sc, ts_gu = pack_nvfp4_shared_tscale(joint_gu, bf16_tscale=True)
    jgu_nib = jgu_nib.reshape(N_EXP, 2, F_MOE, H)
    jgu_sc  = jgu_sc.reshape(N_EXP, 2, F_MOE, H // 16)

    jwd_nib, jwd_sc, ts_wd = pack_nvfp4_shared_tscale(all_wd.reshape(N_EXP * H, F_MOE), bf16_tscale=True)
    jwd_nib = jwd_nib.reshape(N_EXP, H, F_MOE)
    jwd_sc  = jwd_sc.reshape(N_EXP, H, F_MOE // 16)

    exp_bases = [arenas[0].cur_beat, arenas[1].cur_beat, arenas[2].cur_beat]
    exp_weights_golden = []
    for e in range(N_EXP):
        g_ch, u_ch, d_ch = [], [], []
        off = 0
        for c in range(3):
            sp = MOE_SPLITS[c]
            gn, gs = jgu_nib[e, 0, off:off + sp], jgu_sc[e, 0, off:off + sp]
            un, us = jgu_nib[e, 1, off:off + sp], jgu_sc[e, 1, off:off + sp]
            dn, ds = jwd_nib[e, :, off:off + sp], jwd_sc[e, :, off // 16:(off + sp) // 16]
            g_ch.append((gn, gs, ts_gu))
            u_ch.append((un, us, ts_gu))
            d_ch.append((dn, ds, ts_wd))

            b_gu = bytearray()
            for nb in range(0, sp, 32):
                b_gu.extend(g.directpack_nvfp4_nblk(gn[nb:nb + 32], gs[nb:nb + 32]))
                b_gu.extend(g.directpack_nvfp4_nblk(un[nb:nb + 32], us[nb:nb + 32]))
            b_wd = bytearray()
            for nb in range(0, H, 32):
                b_wd.extend(g.directpack_nvfp4_nblk(dn[nb:nb + 32], ds[nb:nb + 32]))
            arenas[c].append(bytes(b_gu))
            arenas[c].append(bytes(b_wd))
            off += sp
        exp_weights_golden.append({"g_ch": g_ch, "u_ch": u_ch, "d_ch": d_ch})

    # Compute exact Golden MoE output (res_init + moe_delta)
    moe_acc = np.zeros((M, H), dtype=np.uint32)
    for e in range(N_EXP):
        pairs = [(r, s) for r in range(M) for s in range(4) if int(t4_ids[r, s]) == e]
        if not pairs:
            continue
        for start in range(0, len(pairs), 42):
            chunk = pairs[start:start + 42]
            tok_idx = [pr[0] for pr in chunk]
            gq, gsc = g.quant_pure_a8_group16(x_ffn_test[tok_idx])
            ew = exp_weights_golden[e]
            d_parts = []
            for c in range(3):
                go = g.gemm_nvfp4_u32(gq, gsc, *ew["g_ch"][c])
                uo = g.gemm_nvfp4_u32(gq, gsc, *ew["u_ch"][c])
                _, fq, fsc = g.fused_mlp_swiglu_u32(go, uo)
                d_parts.append(g.gemm_nvfp4_u32(fq, fsc, *ew["d_ch"][c]))
            exp_out = g.allreduce_3ch_u32(d_parts[0], d_parts[1], d_parts[2])
            for li, (r, s) in enumerate(chunk):
                wgt = g.fp32_mul_u32(exp_out[li], t4_w[r, s])
                moe_acc[r] = g.fp32_add_u32(moe_acc[r], wgt)
    res_after_moe = g.fp32_add_u32(res_init, moe_acc)

    # 5. Add a W_INT8 96-vocab LM_HEAD (32:32:32) to verify 0-ULP TopK-16 readout after ShortConv & after MoE!
    lmh_f32 = rng.standard_normal((VOCAB, H)).astype(np.float32) * 0.25
    lmh_i8, lmh_sc = g.quantize_weight_int8(lmh_f32)
    lmh_bases = []
    for c in range(3):
        sl_i8 = lmh_i8[c * 32:(c + 1) * 32]
        sl_sc = lmh_sc[c * 32:(c + 1) * 32]
        b_lmh = bytearray()
        for nb in range(0, 32, 16):
            b_lmh.extend(g.directpack_wint8_nblk(sl_i8[nb:nb + 16], sl_sc[nb:nb + 16]))
        lmh_bases.append(arenas[c].append(bytes(b_lmh)))

    def _eval_topk(vec_u32: np.ndarray):
        _, h_f, _, _ = g.rmsnorm_u32(vec_u32, fin_norm_bf16, eps_u32=g.FP32_EPS_1E5)
        q, sc = g.quant_pure_a8_group16(h_f)
        ch_tk = []
        for c in range(3):
            lg = g.gemm_wint8_u32(q, sc, lmh_i8[c * 32:(c + 1) * 32], lmh_sc[c * 32:(c + 1) * 32])
            ch_tk.append(g.local_topk16(lg, c * 32, VOCAB))
        return g.global_topk16_merge(ch_tk)

    sc_step3_topk = _eval_topk(res_sc_steps[3])
    moe_row0_topk = _eval_topk(res_after_moe[0])

    # Write all artifacts
    (out_dir / "ch0_linear.bin").write_bytes(bytes(arenas[0].buf))
    (out_dir / "ch1_linear.bin").write_bytes(bytes(arenas[1].buf))
    (out_dir / "ch2_modea.bin").write_bytes(g.mode_a_interleave_bytes(bytes(arenas[2].buf)))
    (out_dir / "emb_64x256_bf16.bin").write_bytes(np.ascontiguousarray(emb_bf16, dtype="<u2").tobytes())
    (out_dir / "gamma_hub_bf16.bin").write_bytes(np.ascontiguousarray(gamma_hub, dtype="<u2").tobytes())
    (out_dir / "exp_bias_32_u32.bin").write_bytes(np.ascontiguousarray(exp_bias_u32, dtype="<u4").tobytes())
    (out_dir / "sc_conv_w_3x3x128_u32.bin").write_bytes(np.ascontiguousarray(sc_conv_w_u32, dtype="<u4").tobytes())
    (out_dir / "sc_final_state_3x2x128_u32.bin").write_bytes(np.ascontiguousarray(sc_state, dtype="<u4").tobytes())
    (out_dir / "res_after_moe_64x256_u32.bin").write_bytes(np.ascontiguousarray(res_after_moe, dtype="<u4").tobytes())

    meta = {
        "M": M, "H": H, "N_EXP": N_EXP, "VOCAB": VOCAB,
        "sc_wgt_bases": sc_wgt_bases,
        "sc_out_delta": sc_out_delta,
        "ts_sc_in_bf16": int(g.fp32_to_bf16_u16(int(ts_sc_in))),
        "ts_sc_out_bf16": int(g.fp32_to_bf16_u16(int(ts_sc_out))),
        "moe_splits": list(MOE_SPLITS),
        "router_base_ch0": router_base_ch0,
        "exp_bases": exp_bases,
        "ts_gu_bf16": int(g.fp32_to_bf16_u16(int(ts_gu))),
        "ts_wd_bf16": int(g.fp32_to_bf16_u16(int(ts_wd))),
        "lmh_bases": lmh_bases,
        "expert_counts": counts,
        "empty_experts": empty_cnt,
        "max_expert_rows": max_exp_rows,
        "sc_step3_topk": [[int(i), int(s)] for i, s in sc_step3_topk],
        "moe_row0_topk": [[int(i), int(s)] for i, s in moe_row0_topk],
    }
    (out_dir / "lfm25_chip_meta.json").write_text(json.dumps(meta, indent=2))
    print(f"[GEN_LFM25] Wrote {out_dir}: M={M} H={H} splits={MOE_SPLITS} max_exp_rows={max_exp_rows} empty={empty_cnt}/32")
    print(f"  SC step3 top0={sc_step3_topk[0]}, MoE row0 top0={moe_row0_topk[0]}")


if __name__ == "__main__":
    main()
