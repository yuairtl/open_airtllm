#include "Vairtllm_hub_allreduce.h"
#include "verilated.h"
#include "../common/airtllm_sim_common.hpp"
#include "../common/airtllm_fp32_hw_ref.hpp"

using namespace airtllm_sim;

// Pack hub_cfg_word[127:0] per #97:
// [4:0]=opcode, [6:5]=act_fmt, [8:7]=reduce_mode, [11:9]=ch_mask, [16]=route_to_moe, [19]=sw_soft_rst
static void pack_hub_cfg(VlWide<4>& w, uint8_t opcode, uint8_t reduce_mode, uint8_t ch_mask,
                         bool route_to_moe, bool sw_soft_rst) {
  w[0] = (static_cast<uint32_t>(opcode & 0x1FU))
       | (static_cast<uint32_t>(reduce_mode & 3U) << 7)
       | (static_cast<uint32_t>(ch_mask & 7U) << 9)
       | (static_cast<uint32_t>(route_to_moe ? 1U : 0U) << 16)
       | (static_cast<uint32_t>(sw_soft_rst ? 1U : 0U) << 19);
  w[1] = 0; w[2] = 0; w[3] = 0;
}

int main(int argc, char** argv) {
  Verilated::commandArgs(argc, argv);
  std::string vec_dir = get_vec_dir(argc, argv, "./vectors");
  std::string base = vec_dir + "/vec_vechub_nq_moe/";

  auto ch0 = load_bin_vec<uint32_t>(base + "ar_ch0.bin");
  auto ch1 = load_bin_vec<uint32_t>(base + "ar_ch1.bin");
  auto ch2 = load_bin_vec<uint32_t>(base + "ar_ch2.bin");
  auto exp = load_bin_vec<uint32_t>(base + "ar_out.bin");
  assert(ch0.size() == 1024 && exp.size() == 1024);

  Vairtllm_hub_allreduce dut;
  dut.i_clk = 0; dut.i_rst_n = 0;
  dut.i_hub_cfg_valid = 0; wide_zero(dut.i_hub_cfg_word, 4);
  dut.s_axis_res_ch0_tvalid = 0; wide_zero(dut.s_axis_res_ch0_tdata, 4); dut.s_axis_res_ch0_tuser = 0; dut.s_axis_res_ch0_tlast = 0;
  dut.s_axis_res_ch1_tvalid = 0; wide_zero(dut.s_axis_res_ch1_tdata, 4); dut.s_axis_res_ch1_tuser = 0; dut.s_axis_res_ch1_tlast = 0;
  dut.s_axis_res_ch2_tvalid = 0; wide_zero(dut.s_axis_res_ch2_tdata, 4); dut.s_axis_res_ch2_tuser = 0; dut.s_axis_res_ch2_tlast = 0;
  dut.m_axis_red_out_tready = 1;
  dut.m_axis_topk_out_tready = 1;
  dut.m_axis_moe_out_tready = 1;
  dut.eval();

  auto tick = [&]() { dut.i_clk = 1; dut.eval(); dut.i_clk = 0; dut.eval(); };
  for (int i = 0; i < 8; ++i) tick();
  dut.i_rst_n = 1;
  for (int i = 0; i < 4; ++i) tick();

  bool ok = true;
  std::mt19937 rng(0x3A11ED01U);

  // Test 1: 3-Way Lockstep AllReduce ((ch0 + ch1) + ch2) 0-ULP vs Golden ar_out.bin + skewed CH2 arrival!
  {
    pack_hub_cfg(dut.i_hub_cfg_word, 6 /*OP_GEMM*/, 1 /*ALLREDUCE*/, 7 /*ch0..2*/, false, false);
    dut.i_hub_cfg_valid = 1;
    tick();
    dut.i_hub_cfg_valid = 0;
    tick();

    const size_t NBEATS = 256; // 1024 FP32 / 4
    size_t s0 = 0, s1 = 0, s2 = 0;
    std::vector<uint32_t> rx;
    uint64_t ch2_wait_cyc = 0;
    bool hold0 = false, hold1 = false, hold2 = false;
    bool saw_tlast = false;

    for (int cyc = 0; cyc < 5000 && !saw_tlast; ++cyc) {
      dut.m_axis_red_out_tready = ((rng() % 5U) != 0U) ? 1 : 0;

      // Skew CH2 intentionally (delay start by 8 cycles + extra stalls) to verify lockstep & o_ch2_align_wait!
      if (!hold0 && s0 < NBEATS && ((rng() % 10U) < 8U)) {
        dut.s_axis_res_ch0_tvalid = 1;
        for (int w = 0; w < 4; ++w) dut.s_axis_res_ch0_tdata[w] = ch0[s0 * 4 + w];
        dut.s_axis_res_ch0_tuser = 8; dut.s_axis_res_ch0_tlast = (s0 + 1 == NBEATS) ? 1 : 0;
        hold0 = true;
      } else if (!hold0) dut.s_axis_res_ch0_tvalid = 0;

      if (!hold1 && s1 < NBEATS && ((rng() % 10U) < 8U)) {
        dut.s_axis_res_ch1_tvalid = 1;
        for (int w = 0; w < 4; ++w) dut.s_axis_res_ch1_tdata[w] = ch1[s1 * 4 + w];
        dut.s_axis_res_ch1_tuser = 8; dut.s_axis_res_ch1_tlast = (s1 + 1 == NBEATS) ? 1 : 0;
        hold1 = true;
      } else if (!hold1) dut.s_axis_res_ch1_tvalid = 0;

      if (!hold2 && s2 < NBEATS && cyc >= 8 && ((rng() % 10U) < 6U)) {
        dut.s_axis_res_ch2_tvalid = 1;
        for (int w = 0; w < 4; ++w) dut.s_axis_res_ch2_tdata[w] = ch2[s2 * 4 + w];
        dut.s_axis_res_ch2_tuser = 8; dut.s_axis_res_ch2_tlast = (s2 + 1 == NBEATS) ? 1 : 0;
        hold2 = true;
      } else if (!hold2) dut.s_axis_res_ch2_tvalid = 0;

      dut.eval();
      if (dut.o_ch2_align_wait) ++ch2_wait_cyc;
      bool h0 = dut.s_axis_res_ch0_tvalid && dut.s_axis_res_ch0_tready;
      bool h1 = dut.s_axis_res_ch1_tvalid && dut.s_axis_res_ch1_tready;
      bool h2 = dut.s_axis_res_ch2_tvalid && dut.s_axis_res_ch2_tready;
      bool out_hs = dut.m_axis_red_out_tvalid && dut.m_axis_red_out_tready;
      uint32_t out_w[4];
      uint8_t out_l = dut.m_axis_red_out_tlast;
      if (out_hs) for (int w = 0; w < 4; ++w) out_w[w] = dut.m_axis_red_out_tdata[w];

      tick();
      if (h0) { ++s0; hold0 = false; }
      if (h1) { ++s1; hold1 = false; }
      if (h2) { ++s2; hold2 = false; }
      if (out_hs) {
        for (int w = 0; w < 4; ++w) rx.push_back(out_w[w]);
        if (out_l) saw_tlast = true;
      }
    }
    dut.s_axis_res_ch0_tvalid = 0; dut.s_axis_res_ch1_tvalid = 0; dut.s_axis_res_ch2_tvalid = 0;
    dut.m_axis_red_out_tready = 1;
    for (int i = 0; i < 4; ++i) tick();

    Fp32Checker chk("allreduce.3ch_FP32_0ULP");
    for (size_t i = 0; i < std::min(rx.size(), exp.size()); ++i) chk.check(i, rx[i], exp[i]);
    chk.summary();
    std::printf("[INFO][allreduce] rx=%zu ch2_align_wait_cyc=%llu ar_tlast_idle=%d\n",
                rx.size(), static_cast<unsigned long long>(ch2_wait_cyc), dut.o_ar_tlast_idle);
    if (rx.size() != 1024 || !chk.passed() || !dut.o_ar_tlast_idle || ch2_wait_cyc == 0) ok = false;
  }

  // Test 2: 3-Way Sorted-Head Global TopK-16 Merger vs Golden vec_post_fuse_topk/expected_topk.json!
  // Exact channel top-16 inputs from expected_topk.json (including 4-way exact tie at 7.25f: IDs 5, 19, 35, 70!)
  {
    const std::pair<uint32_t, uint32_t> ch_in[3][16] = {
      { {2,1096334650U},{5,1088946176U},{19,1088946176U},{6,1087387752U},
        {11,1083939450U},{31,1079648585U},{10,1077983395U},{4,1075929480U},
        {3,1075230460U},{17,1073284550U},{18,1069123077U},{30,1066445506U},
        {14,1058511966U},{7,3172773424U},{16,3203448205U},{12,3215694707U} },
      { {44,1093850803U},{45,1092208487U},{35,1088946176U},{40,1088055159U},
        {60,1085809714U},{58,1084041478U},{61,1081990064U},{32,1080988187U},
        {62,1080268401U},{56,1079493328U},{57,1077821777U},{59,1077697634U},
        {63,1077203825U},{51,1077111871U},{49,1076877595U},{33,1076778507U} },
      { {76,1089508772U},{70,1088946176U},{65,1083129991U},{79,1082243572U},
        {85,1082225425U},{71,1080207965U},{88,1075846134U},{75,1075303200U},
        {73,1068371759U},{78,1066755554U},{81,1065622734U},{72,3181548313U},
        {68,3184228146U},{74,3190865802U},{82,3198990086U},{80,3209166324U} }
    };
    const std::pair<uint32_t, uint32_t> exp_global[16] = {
      {2,1096334650U},{44,1093850803U},{45,1092208487U},{76,1089508772U},
      {5,1088946176U},{19,1088946176U},{35,1088946176U},{70,1088946176U},
      {40,1088055159U},{6,1087387752U},{60,1085809714U},{58,1084041478U},
      {11,1083939450U},{65,1083129991U},{79,1082243572U},{85,1082225425U}
    };

    pack_hub_cfg(dut.i_hub_cfg_word, 11 /*OP_LM_HEAD_TOPK*/, 3 /*TOPK16_MRG*/, 7, false, false);
    dut.i_hub_cfg_valid = 1;
    tick();
    dut.i_hub_cfg_valid = 0;
    tick();

    size_t b0 = 0, b1 = 0, b2 = 0;
    std::vector<std::pair<uint32_t, uint32_t>> got_global;
    bool got_last = false;
    for (int cyc = 0; cyc < 500 && !got_last; ++cyc) {
      dut.m_axis_topk_out_tready = ((rng() % 4U) != 0U) ? 1 : 0;
      // Feed all 3 channels asynchronously (CH2 delayed 5 cycles)
      if (b0 < 8) {
        dut.s_axis_res_ch0_tvalid = 1;
        dut.s_axis_res_ch0_tdata[0] = ch_in[0][2*b0].first;
        dut.s_axis_res_ch0_tdata[1] = ch_in[0][2*b0].second;
        dut.s_axis_res_ch0_tdata[2] = ch_in[0][2*b0+1].first;
        dut.s_axis_res_ch0_tdata[3] = ch_in[0][2*b0+1].second;
        dut.s_axis_res_ch0_tuser = 9; dut.s_axis_res_ch0_tlast = (b0 == 7) ? 1 : 0;
      } else dut.s_axis_res_ch0_tvalid = 0;

      if (b1 < 8) {
        dut.s_axis_res_ch1_tvalid = 1;
        dut.s_axis_res_ch1_tdata[0] = ch_in[1][2*b1].first;
        dut.s_axis_res_ch1_tdata[1] = ch_in[1][2*b1].second;
        dut.s_axis_res_ch1_tdata[2] = ch_in[1][2*b1+1].first;
        dut.s_axis_res_ch1_tdata[3] = ch_in[1][2*b1+1].second;
        dut.s_axis_res_ch1_tuser = 9; dut.s_axis_res_ch1_tlast = (b1 == 7) ? 1 : 0;
      } else dut.s_axis_res_ch1_tvalid = 0;

      if (b2 < 8 && cyc >= 5) {
        dut.s_axis_res_ch2_tvalid = 1;
        dut.s_axis_res_ch2_tdata[0] = ch_in[2][2*b2].first;
        dut.s_axis_res_ch2_tdata[1] = ch_in[2][2*b2].second;
        dut.s_axis_res_ch2_tdata[2] = ch_in[2][2*b2+1].first;
        dut.s_axis_res_ch2_tdata[3] = ch_in[2][2*b2+1].second;
        dut.s_axis_res_ch2_tuser = 9; dut.s_axis_res_ch2_tlast = (b2 == 7) ? 1 : 0;
      } else dut.s_axis_res_ch2_tvalid = 0;

      dut.eval();
      bool h0 = dut.s_axis_res_ch0_tvalid && dut.s_axis_res_ch0_tready;
      bool h1 = dut.s_axis_res_ch1_tvalid && dut.s_axis_res_ch1_tready;
      bool h2 = dut.s_axis_res_ch2_tvalid && dut.s_axis_res_ch2_tready;
      bool oh = dut.m_axis_topk_out_tvalid && dut.m_axis_topk_out_tready;
      uint32_t w0 = dut.m_axis_topk_out_tdata[0], w1 = dut.m_axis_topk_out_tdata[1];
      uint32_t w2 = dut.m_axis_topk_out_tdata[2], w3 = dut.m_axis_topk_out_tdata[3];
      uint8_t ol = dut.m_axis_topk_out_tlast;
      tick();
      if (h0) ++b0;
      if (h1) ++b1;
      if (h2) ++b2;
      if (oh) {
        got_global.push_back({w0, w1});
        got_global.push_back({w2, w3});
        if (ol) got_last = true;
      }
    }

    size_t tk_mm = 0;
    for (size_t i = 0; i < 16; ++i) {
      if (i >= got_global.size() || got_global[i] != exp_global[i]) {
        ++tk_mm;
        std::fprintf(stderr, "[FAIL][TopK16_Merge] rank=%zu exp=(id=%u,0x%08x) got=(id=%u,0x%08x)\n",
                     i, exp_global[i].first, exp_global[i].second,
                     i < got_global.size() ? got_global[i].first : 0,
                     i < got_global.size() ? got_global[i].second : 0);
      }
    }
    if (got_global.size() != 16 || tk_mm > 0) ok = false;
    std::printf("[%s][allreduce.Global_TopK16_3WayMerge] entries=%zu/16 mismatches=%zu (4-way tie 5<19<35<70)\n",
                (got_global.size() == 16 && tk_mm == 0) ? "PASS" : "FAIL", got_global.size(), tk_mm);
  }

  return ok ? 0 : 1;
}
