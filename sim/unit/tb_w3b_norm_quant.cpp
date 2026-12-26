#include "Vairtllm_norm_quant.h"
#include "verilated.h"
#include "../common/airtllm_sim_common.hpp"
#include "../common/airtllm_fp32_hw_ref.hpp"

using namespace airtllm_sim;

static void pack_nq_cfg(VlWide<4>& w, uint8_t opcode, uint8_t act_fmt, uint8_t reduce_mode, bool res_add,
                        bool emb_is_bf16, bool store_res_only, bool gather_mode,
                        bool route_to_moe, bool sw_soft_rst, uint8_t nq_src_sel,
                        uint8_t gamma_slot, uint8_t batch_m, uint16_t dim_k,
                        uint32_t rms_eps, uint32_t thresh_l1) {
  w[0] = (static_cast<uint32_t>(opcode & 0x1FU))
       | (static_cast<uint32_t>(act_fmt & 3U) << 5)
       | (static_cast<uint32_t>(reduce_mode & 3U) << 7)
       | (static_cast<uint32_t>(res_add ? 1U : 0U) << 12)
       | (static_cast<uint32_t>(emb_is_bf16 ? 1U : 0U) << 13)
       | (static_cast<uint32_t>(store_res_only ? 1U : 0U) << 14)
       | (static_cast<uint32_t>(gather_mode ? 1U : 0U) << 15)
       | (static_cast<uint32_t>(route_to_moe ? 1U : 0U) << 16)
       | (static_cast<uint32_t>(sw_soft_rst ? 1U : 0U) << 19)
       | (static_cast<uint32_t>(nq_src_sel & 3U) << 20)
       | (static_cast<uint32_t>(gamma_slot & 0x3FU) << 24)
       | (static_cast<uint32_t>(batch_m & 0x3U) << 30);
  w[1] = (static_cast<uint32_t>(batch_m >> 2) & 0x3FU)
       | (static_cast<uint32_t>(dim_k) << 6);
  w[2] = rms_eps;
  w[3] = thresh_l1;
}

int main(int argc, char** argv) {
  Verilated::commandArgs(argc, argv);
  std::string vec_dir = get_vec_dir(argc, argv, "./vectors");
  std::string base = vec_dir + "/vec_vechub_nq_moe/";

  auto ar_out    = load_bin_vec<uint32_t>(base + "ar_out.bin");
  auto res_in    = load_bin_vec<uint32_t>(base + "nq_res_in.bin");
  auto gamma_bf  = load_bin_vec<uint16_t>(base + "nq_gamma_bf16.bin");
  auto exp_qa8   = load_bin_vec<int8_t>(base + "nq_qa8_i8.bin");
  auto exp_sca8  = load_bin_vec<uint16_t>(base + "nq_sca8_bf16.bin");
  auto exp_qa4   = load_bin_vec<int8_t>(base + "nq_qa4_i8.bin");
  auto exp_sca4  = load_bin_vec<uint16_t>(base + "nq_sca4_bf16.bin");
  const int K = 1024, G = K / 16;
  assert(static_cast<int>(ar_out.size()) == K && static_cast<int>(gamma_bf.size()) == K);

  Vairtllm_norm_quant dut;
  dut.i_clk = 0; dut.i_rst_n = 0;
  dut.i_hub_cfg_valid = 0; wide_zero(dut.i_hub_cfg_word, 4);
  dut.s_axis_ar_in_tvalid = 0; wide_zero(dut.s_axis_ar_in_tdata, 4); dut.s_axis_ar_in_tuser = 0; dut.s_axis_ar_in_tlast = 0;
  dut.s_axis_emb_in_tvalid = 0; wide_zero(dut.s_axis_emb_in_tdata, 4); dut.s_axis_emb_in_tuser = 0; dut.s_axis_emb_in_tlast = 0;
  dut.s_axis_moe_drain_tvalid = 0; wide_zero(dut.s_axis_moe_drain_tdata, 4); dut.s_axis_moe_drain_tuser = 0; dut.s_axis_moe_drain_tlast = 0;
  dut.s_axis_gamma_rd_tvalid = 0; wide_zero(dut.s_axis_gamma_rd_tdata, 4); dut.s_axis_gamma_rd_tlast = 0;
  dut.m_axis_moe_in_tready = 1;
  dut.i_gather_slot_valid = 0; dut.i_gather_slot_id = 0;
  dut.m_axis_act_out_tready = 1;
  dut.eval();

  auto tick = [&]() { dut.i_clk = 1; dut.eval(); dut.i_clk = 0; dut.eval(); };
  for (int i = 0; i < 8; ++i) tick();
  dut.i_rst_n = 1;
  for (int i = 0; i < 4; ++i) tick();

  bool ok = true;

  // Step 1: Boot-load resident BF16 gamma into slot 0 (1024 BF16 = 128 beats of 128b = 8xBF16/beat)
  {
    pack_nq_cfg(dut.i_hub_cfg_word, 2 /*OP_LOAD_HUB_GAMMA*/, 0, 0, false, false, false, false, false, false,
                0, 0 /*slot*/, 1, K, 0x358637BDU, 128U);
    dut.i_hub_cfg_valid = 1; tick(); dut.i_hub_cfg_valid = 0; tick();
    size_t sent = 0;
    for (int cyc = 0; cyc < 500 && sent < 128; ++cyc) {
      dut.s_axis_gamma_rd_tvalid = 1;
      uint32_t w[4]; std::memcpy(w, &gamma_bf[sent * 8], 16);
      for (int i = 0; i < 4; ++i) dut.s_axis_gamma_rd_tdata[i] = w[i];
      dut.s_axis_gamma_rd_tlast = (sent == 127) ? 1 : 0;
      dut.eval();
      bool hs = dut.s_axis_gamma_rd_tready != 0;
      tick();
      if (hs) ++sent;
    }
    dut.s_axis_gamma_rd_tvalid = 0; dut.s_axis_gamma_rd_tlast = 0;
    for (int i = 0; i < 8; ++i) tick();
    assert(sent == 128);
  }

  // Step 2: Preload residual res_buf row 0 via OP_EMB_LOOKUP (store_res_only=1, nq_src_sel=1 EMB FP32)
  {
    pack_nq_cfg(dut.i_hub_cfg_word, 4 /*OP_EMB_LOOKUP*/, 0, 0, false, false /*FP32*/, true /*store_res_only*/,
                false, false, false, 1 /*EMB*/, 0, 1, K, 0x358637BDU, 0);
    dut.i_hub_cfg_valid = 1; tick(); dut.i_hub_cfg_valid = 0; tick();
    size_t sent = 0;
    for (int cyc = 0; cyc < 1000 && sent < 256; ++cyc) {
      dut.s_axis_emb_in_tvalid = 1;
      for (int i = 0; i < 4; ++i) dut.s_axis_emb_in_tdata[i] = res_in[sent * 4 + i];
      dut.s_axis_emb_in_tuser = 8; dut.s_axis_emb_in_tlast = (sent == 255) ? 1 : 0;
      dut.eval();
      bool hs = dut.s_axis_emb_in_tready != 0;
      tick();
      if (hs) ++sent;
    }
    dut.s_axis_emb_in_tvalid = 0;
    for (int i = 0; i < 16; ++i) tick();
    assert(sent == 256);
  }

  // Step 3: #136 Item #1 — OP_GEMM (REDUCE_MODE_ALLREDUCE, store_res_only=1, res_add=1) live res_buf += ar_out,
  //         then OP_RMSNORM_QUANT (SRC_RES_BUF=3, res_add=0) -> 0-ULP vs exp_sca8/exp_qa8 AND <= 620 cyc!
  {
    // 3a: Live AllReduce store-add during OP_GEMM
    pack_nq_cfg(dut.i_hub_cfg_word, 6 /*OP_GEMM*/, 0, 1 /*REDUCE_MODE_ALLREDUCE*/, true /*res_add*/,
                false, true /*store_res_only*/, false, false, false, 0 /*SRC_AR*/, 0, 1, K, 0x358637BDU, 0);
    dut.i_hub_cfg_valid = 1; tick(); dut.i_hub_cfg_valid = 0;
    size_t sent = 0;
    for (int c = 0; c < 1000 && (sent < 256 || dut.o_nq_busy); ++c) {
      if (sent < 256) {
        dut.s_axis_ar_in_tvalid = 1;
        for (int i = 0; i < 4; ++i) dut.s_axis_ar_in_tdata[i] = ar_out[sent * 4 + i];
        dut.s_axis_ar_in_tuser = 8; dut.s_axis_ar_in_tlast = (sent == 255) ? 1 : 0;
      } else dut.s_axis_ar_in_tvalid = 0;
      dut.eval();
      bool hs = dut.s_axis_ar_in_tvalid && dut.s_axis_ar_in_tready;
      tick();
      if (hs) ++sent;
    }
    dut.s_axis_ar_in_tvalid = 0;
    assert(sent == 256);
    for (int i = 0; i < 4; ++i) tick();

    // 3b: OP_RMSNORM_QUANT reading SRC_RES_BUF (nq_src_sel=3) with res_add=0 (no external input!)
    pack_nq_cfg(dut.i_hub_cfg_word, 5 /*OP_RMSNORM_QUANT*/, 0 /*PURE_A8*/, 0, false /*res_add=0*/,
                false, false, false, false, false, 3 /*SRC_RES_BUF*/, 0 /*slot*/, 1 /*M=1*/, K, 0x358637BDU, 0);
    dut.i_hub_cfg_valid = 1; tick(); dut.i_hub_cfg_valid = 0;

    int cyc = 0;
    bool ext_tready_bug = false;
    std::vector<uint16_t> got_sc;
    std::vector<int8_t>   got_q;
    bool got_last = false;
    while (!got_last && cyc < 2000) {
      dut.eval();
      if (dut.s_axis_ar_in_tready || dut.s_axis_emb_in_tready || dut.s_axis_moe_drain_tready) {
        ext_tready_bug = true;
      }
      bool o_hs = dut.m_axis_act_out_tvalid && dut.m_axis_act_out_tready;
      uint32_t ow[4]; uint8_t ou = dut.m_axis_act_out_tuser, ol = dut.m_axis_act_out_tlast;
      if (o_hs) for (int i = 0; i < 4; ++i) ow[i] = dut.m_axis_act_out_tdata[i];
      tick();
      ++cyc;
      if (o_hs) {
        if (ou == 1 /*TUSER_ACT_SCALES*/) {
          uint16_t tmp[8]; std::memcpy(tmp, ow, 16);
          for (int i = 0; i < 8; ++i) got_sc.push_back(tmp[i]);
        } else if (ou == 2 /*TUSER_ACT_A8_DATA*/) {
          int8_t tmp[16]; std::memcpy(tmp, ow, 16);
          for (int i = 0; i < 16; ++i) got_q.push_back(tmp[i]);
        }
        if (ol) got_last = true;
      }
    }

    size_t sc_mm = 0, q_mm = 0;
    for (size_t i = 0; i < std::min(got_sc.size(), exp_sca8.size()); ++i) if (got_sc[i] != exp_sca8[i]) ++sc_mm;
    for (size_t i = 0; i < std::min(got_q.size(),  exp_qa8.size());  ++i) if (got_q[i]  != exp_qa8[i])  ++q_mm;
    bool pass_m1 = got_last && !ext_tready_bug &&
                   (got_sc.size() == static_cast<size_t>(G)) && (got_q.size() == static_cast<size_t>(K)) &&
                   (sc_mm == 0) && (q_mm == 0) && (cyc <= 620);
    std::printf("[%s][norm_quant:AR_StoreAdd+SRC_RES_BUF_M1_A8] cyc=%d (gate <=620) ext_rdy_bug=%d sc=%zu/%d(mm=%zu) q=%zu/%d(mm=%zu)\n",
                pass_m1 ? "PASS" : "FAIL", cyc, ext_tready_bug ? 1 : 0, got_sc.size(), G, sc_mm, got_q.size(), K, q_mm);
    ok &= pass_m1;

    // 3c: Also verify PURE_A4 from the exact same res_buf (SRC_RES_BUF=3) -> 0-ULP vs exp_sca4/exp_qa4!
    for (int i = 0; i < 4; ++i) tick();
    pack_nq_cfg(dut.i_hub_cfg_word, 5 /*OP_RMSNORM_QUANT*/, 2 /*PURE_A4*/, 0, false,
                false, false, false, false, false, 3 /*SRC_RES_BUF*/, 0, 1, K, 0x358637BDU, 0);
    dut.i_hub_cfg_valid = 1; tick(); dut.i_hub_cfg_valid = 0;
    std::vector<uint16_t> got_sc4;
    std::vector<int8_t>   got_q4;
    bool got_last4 = false;
    for (int c = 0; c < 2000 && !got_last4; ++c) {
      dut.eval();
      bool o_hs = dut.m_axis_act_out_tvalid && dut.m_axis_act_out_tready;
      uint32_t ow[4]; uint8_t ou = dut.m_axis_act_out_tuser, ol = dut.m_axis_act_out_tlast;
      if (o_hs) for (int i = 0; i < 4; ++i) ow[i] = dut.m_axis_act_out_tdata[i];
      tick();
      if (o_hs) {
        if (ou == 1) {
          uint16_t tmp[8]; std::memcpy(tmp, ow, 16);
          for (int i = 0; i < 8; ++i) got_sc4.push_back(tmp[i]);
        } else if (ou == 3 /*TUSER_ACT_A4_DATA: 16x4b nibbles in low 64b*/) {
          uint8_t raw[8]; std::memcpy(raw, ow, 8);
          for (int b = 0; b < 8; ++b) {
            int8_t lo = static_cast<int8_t>(static_cast<int8_t>(raw[b] << 4) >> 4);
            int8_t hi = static_cast<int8_t>(static_cast<int8_t>(raw[b]) >> 4);
            got_q4.push_back(lo); got_q4.push_back(hi);
          }
        }
        if (ol) got_last4 = true;
      }
    }
    size_t sc4_mm = 0, q4_mm = 0;
    for (size_t i = 0; i < std::min(got_sc4.size(), exp_sca4.size()); ++i) if (got_sc4[i] != exp_sca4[i]) ++sc4_mm;
    for (size_t i = 0; i < std::min(got_q4.size(),  exp_qa4.size());  ++i) if (got_q4[i]  != exp_qa4[i])  ++q4_mm;
    bool pass_a4 = got_last4 && (got_sc4.size() == static_cast<size_t>(G)) && (got_q4.size() == static_cast<size_t>(K)) &&
                   (sc4_mm == 0) && (q4_mm == 0);
    std::printf("[%s][norm_quant:SRC_RES_BUF_M1_PURE_A4] sc=%zu/%d(mm=%zu) q=%zu/%d(mm=%zu)\n",
                pass_a4 ? "PASS" : "FAIL", got_sc4.size(), G, sc4_mm, got_q4.size(), K, q4_mm);
    ok &= pass_a4;
  }

  // Step 4: Prefill M=16 K=1024 PURE_A8 -> measure steady-state cyc/row (HARD GATE <= 280 cyc/row)!
  {
    const int PM = 16;
    pack_nq_cfg(dut.i_hub_cfg_word, 5 /*OP_RMSNORM_QUANT*/, 0 /*PURE_A8*/, 0, false /*res_add=0*/,
                false, false, false, false, false, 0 /*AR*/, 0 /*slot*/, PM, K, 0x358637BDU, 0);
    dut.i_hub_cfg_valid = 1; tick(); dut.i_hub_cfg_valid = 0;

    int cyc = 0;
    size_t sent = 0, total_beats = PM * 256;
    int rows_done = 0;
    int first_row_cyc = 0, last_row_cyc = 0;
    while (rows_done < PM && cyc < 10000) {
      if (sent < total_beats) {
        dut.s_axis_ar_in_tvalid = 1;
        size_t in_row = sent % 256;
        for (int i = 0; i < 4; ++i) dut.s_axis_ar_in_tdata[i] = ar_out[in_row * 4 + i];
        dut.s_axis_ar_in_tuser = 8;
        dut.s_axis_ar_in_tlast = (in_row == 255) ? 1 : 0;
      } else dut.s_axis_ar_in_tvalid = 0;

      dut.eval();
      bool s_hs = dut.s_axis_ar_in_tvalid && dut.s_axis_ar_in_tready;
      bool o_hs = dut.m_axis_act_out_tvalid && dut.m_axis_act_out_tready;
      bool ol   = dut.m_axis_act_out_tlast != 0;
      tick();
      ++cyc;
      if (s_hs) ++sent;
      if (o_hs && ol) {
        ++rows_done;
        if (rows_done == 1) first_row_cyc = cyc;
        if (rows_done == PM) last_row_cyc = cyc;
      }
    }
    double steady_cpr = (PM > 1) ? static_cast<double>(last_row_cyc - first_row_cyc) / static_cast<double>(PM - 1) : 9999.0;
    bool pass_pf = (rows_done == PM) && (steady_cpr <= 280.0);
    std::printf("[%s][norm_quant:Prefill_M16] rows=%d/%d total_cyc=%d steady=%.2f cyc/row (gate <=280)\n",
                pass_pf ? "PASS" : "FAIL", rows_done, PM, last_row_cyc, steady_cpr);
    ok &= pass_pf;
  }

  return ok ? 0 : 1;
}
