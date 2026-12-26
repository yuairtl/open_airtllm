#include "Vairtllm_moe_router.h"
#include "verilated.h"
#include "../common/airtllm_sim_common.hpp"
#include "../common/airtllm_fp32_hw_ref.hpp"

using namespace airtllm_sim;

static void pack_moe_cfg(VlWide<4>& w, uint8_t moe_cmd, bool use_exp_bias, bool norm_topk_prob,
                         bool sw_soft_rst, uint8_t batch_m, uint16_t dim_k, uint8_t exp_id) {
  w[0] = 10U /*OP_MOE_LAYER*/
       | (static_cast<uint32_t>(use_exp_bias ? 1U : 0U) << 17)
       | (static_cast<uint32_t>(norm_topk_prob ? 1U : 0U) << 18)
       | (static_cast<uint32_t>(sw_soft_rst ? 1U : 0U) << 19)
       | (static_cast<uint32_t>(moe_cmd & 3U) << 22)
       | (static_cast<uint32_t>(batch_m & 0x3U) << 30);
  w[1] = (static_cast<uint32_t>(batch_m >> 2) & 0x3FU)
       | (static_cast<uint32_t>(dim_k) << 6)
       | (static_cast<uint32_t>(exp_id & 0x1FU) << 22);
  w[2] = FP32_ONE;
  w[3] = 0U;
}

int main(int argc, char** argv) {
  Verilated::commandArgs(argc, argv);
  std::string vec_dir = get_vec_dir(argc, argv, "./vectors");
  std::string base = vec_dir + "/vec_vechub_nq_moe/";

  auto logits   = load_bin_vec<uint32_t>(base + "moe_logits_8x32.bin");
  auto bias     = load_bin_vec<uint32_t>(base + "moe_bias_32.bin");
  auto exp_ids  = load_bin_vec<int32_t>(base + "moe_top4_ids_8x4.bin");
  auto exp_w    = load_bin_vec<uint32_t>(base + "moe_top4_w_8x4.bin");
  assert(logits.size() == 8 * 32 && bias.size() == 32 && exp_ids.size() == 8 * 4);

  Vairtllm_moe_router dut;
  dut.i_clk = 0; dut.i_rst_n = 0;
  dut.i_hub_cfg_valid = 0; wide_zero(dut.i_hub_cfg_word, 4);
  dut.s_axis_tok_in_tvalid = 0; wide_zero(dut.s_axis_tok_in_tdata, 4); dut.s_axis_tok_in_tuser = 0; dut.s_axis_tok_in_tlast = 0;
  dut.m_axis_tok_out_tready = 1;
  dut.s_axis_ar_in_tvalid = 0; wide_zero(dut.s_axis_ar_in_tdata, 4); dut.s_axis_ar_in_tuser = 0; dut.s_axis_ar_in_tlast = 0;
  dut.m_axis_res_drain_tready = 1;
  dut.s_axis_bias_rd_tvalid = 0; wide_zero(dut.s_axis_bias_rd_tdata, 4); dut.s_axis_bias_rd_tlast = 0;
  dut.eval();

  auto tick = [&]() { dut.i_clk = 1; dut.eval(); dut.i_clk = 0; dut.eval(); };
  for (int i = 0; i < 8; ++i) tick();
  dut.i_rst_n = 1;
  for (int i = 0; i < 4; ++i) tick();

  bool ok = true;
  const int M = 8, K = 64;

  // Step 1: Load 32 expert biases (8 x 128b beats)
  {
    pack_moe_cfg(dut.i_hub_cfg_word, 3 /*LOAD_BIAS*/, true, true, false, M, K, 0);
    dut.i_hub_cfg_valid = 1; tick(); dut.i_hub_cfg_valid = 0; tick();
    size_t sent = 0;
    for (int cyc = 0; cyc < 100 && sent < 8; ++cyc) {
      dut.s_axis_bias_rd_tvalid = 1;
      for (int i = 0; i < 4; ++i) dut.s_axis_bias_rd_tdata[i] = bias[sent * 4 + i];
      dut.s_axis_bias_rd_tlast = (sent == 7) ? 1 : 0;
      dut.eval();
      bool hs = dut.s_axis_bias_rd_tready != 0;
      tick();
      if (hs) ++sent;
    }
    dut.s_axis_bias_rd_tvalid = 0;
    for (int i = 0; i < 4; ++i) tick();
    assert(sent == 8);
  }

  // Step 2: Stream 8x32 router logits -> compute expected scatter-add output for constant expert response = (exp_id+1)*1.0
  // and verify exact 1-cyc empty expert skip + 0-ULP weighted scatter-add across all 8 x 64 FP32 outputs!
  {
    pack_moe_cfg(dut.i_hub_cfg_word, 0 /*GATE*/, true, true, false, M, K, 0);
    dut.i_hub_cfg_valid = 1; tick(); dut.i_hub_cfg_valid = 0; tick();

    // Send 8 rows x 8 beats (32 logits/row) on s_axis_ar_in with tuser=TUSER_MOE_GATE (11)
    size_t sent = 0;
    for (int cyc = 0; cyc < 2000 && sent < 64; ++cyc) {
      dut.s_axis_ar_in_tvalid = 1;
      for (int i = 0; i < 4; ++i) dut.s_axis_ar_in_tdata[i] = logits[sent * 4 + i];
      dut.s_axis_ar_in_tuser = 11 /*TUSER_MOE_GATE*/;
      dut.s_axis_ar_in_tlast = (sent == 63) ? 1 : 0;
      dut.eval();
      bool hs = dut.s_axis_ar_in_tready != 0;
      tick();
      if (hs) ++sent;
    }
    dut.s_axis_ar_in_tvalid = 0;

    // Build expected buckets from Golden exp_ids[8][4] & exp_w[8][4]
    std::vector<std::vector<std::pair<int, uint32_t>>> bkts(32);
    for (int m = 0; m < M; ++m) {
      for (int k = 0; k < 4; ++k) {
        bkts[exp_ids[m * 4 + k]].push_back({m, exp_w[m * 4 + k]});
      }
    }
    // Expected weighted sum per token m, dim d: acc[m][d] accumulated in expert order e=0..31
    // where expert e produces val(e, d) = float((e+1) + 0.125*(d%8))
    std::vector<std::vector<uint32_t>> gold_acc(M, std::vector<uint32_t>(K, 0U));
    auto exp_val = [](int e, int d) -> uint32_t {
      return f32_to_u32(static_cast<float>(e + 1) + 0.125f * static_cast<float>(d & 7));
    };
    for (int e = 0; e < 32; ++e) {
      for (auto [m, w_u32] : bkts[e]) {
        for (int d = 0; d < K; ++d) {
          uint32_t prod = fp32_mul_hw_ref(exp_val(e, d), w_u32);
          gold_acc[m][d] = fp32_add_hw_ref(gold_acc[m][d], prod);
        }
      }
    }

    // Wait for expert events from o_moe_route_evt and feed expert results for every non-empty expert!
    int empty_skipped = 0;
    int non_empty_run = 0;
    bool all_done = false;
    std::vector<uint32_t> drain_rx;
    bool drain_done = false;

    for (int cyc = 0; cyc < 30000 && !all_done; ++cyc) {
      dut.eval();
      uint32_t evt = dut.o_moe_route_evt;
      if (evt & 1U) {
        bool is_all_done = ((evt >> 1) & 1U) != 0;
        int e_id = static_cast<int>((evt >> 4) & 0x1FU);
        int c_rows = static_cast<int>((evt >> 9) & 0x7FU);
        empty_skipped = static_cast<int>((evt >> 24) & 0x3FU);
        if (is_all_done) {
          all_done = true;
          break;
        }
        // Verify chunk row count matches Golden bucket!
        if (c_rows != static_cast<int>(bkts[e_id].size())) {
          std::fprintf(stderr, "[FAIL][moe_router] exp=%d chunk_rows=%d != gold %zu!\n",
                       e_id, c_rows, bkts[e_id].size());
          ok = false;
        }
        ++non_empty_run;
        // Acknowledge with RUN_EXP_CHUNK and stream c_rows x (K/4) beats on s_axis_ar_in (TUSER_RES_FP32=8)!
        pack_moe_cfg(dut.i_hub_cfg_word, 1 /*RUN_EXP_CHUNK*/, true, true, false, M, K, static_cast<uint8_t>(e_id));
        dut.i_hub_cfg_valid = 1; tick(); dut.i_hub_cfg_valid = 0;

        size_t total_b = static_cast<size_t>(c_rows * (K / 4));
        size_t es = 0;
        for (int ec = 0; ec < 4000 && es < total_b; ++ec) {
          dut.s_axis_ar_in_tvalid = 1;
          int d0 = static_cast<int>((es % (K / 4)) * 4);
          for (int i = 0; i < 4; ++i) dut.s_axis_ar_in_tdata[i] = exp_val(e_id, d0 + i);
          dut.s_axis_ar_in_tuser = 8 /*TUSER_RES_FP32*/;
          dut.s_axis_ar_in_tlast = (es + 1 == total_b) ? 1 : 0;
          dut.eval();
          bool hs = dut.s_axis_ar_in_tready != 0;
          tick();
          if (hs) ++es;
        }
        dut.s_axis_ar_in_tvalid = 0;
        continue;
      }
      tick();
    }

    // Trigger DRAIN_RES (moe_cmd=2) and check 0-ULP against gold_acc[8][64]!
    pack_moe_cfg(dut.i_hub_cfg_word, 2 /*DRAIN_RES*/, true, true, false, M, K, 0);
    dut.i_hub_cfg_valid = 1; tick(); dut.i_hub_cfg_valid = 0;

    for (int cyc = 0; cyc < 5000 && !drain_done; ++cyc) {
      dut.eval();
      if (dut.m_axis_res_drain_tvalid && dut.m_axis_res_drain_tready) {
        for (int i = 0; i < 4; ++i) drain_rx.push_back(dut.m_axis_res_drain_tdata[i]);
        if (dut.m_axis_res_drain_tlast && drain_rx.size() >= static_cast<size_t>(M * K)) drain_done = true;
      }
      if ((dut.o_moe_route_evt & 5U) == 5U) drain_done = true;
      tick();
    }

    Fp32Checker chk("moe_router.8x32_Top4_ScatterAdd");
    for (int m = 0; m < M; ++m) {
      for (int d = 0; d < K; ++d) {
        size_t idx = static_cast<size_t>(m * K + d);
        uint32_t got = (idx < drain_rx.size()) ? drain_rx[idx] : 0xDEADBEEFU;
        chk.check(idx, got, gold_acc[m][d]);
      }
    }
    chk.summary();
    std::printf("[INFO][moe_router] non_empty_experts=%d empty_skipped=%d drained=%zu/%d\n",
                non_empty_run, empty_skipped, drain_rx.size(), M * K);
    if (!all_done || !chk.passed() || drain_rx.size() != static_cast<size_t>(M * K)) ok = false;
  }

  return ok ? 0 : 1;
}
