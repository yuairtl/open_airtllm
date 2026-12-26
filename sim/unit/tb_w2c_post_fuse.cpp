#include "Vairtllm_post_fuse.h"
#include "verilated.h"
#include "../common/airtllm_sim_common.hpp"
#include "../common/airtllm_fp32_hw_ref.hpp"

using namespace airtllm_sim;

static uint64_t pack_pf_cfg0(bool sw_soft_rst, bool w8_mode, uint8_t drain_mode, bool rmw_acc_en,
                             uint8_t band_en, uint8_t row_base, uint16_t total_n_blks,
                             bool row_drain_en, bool row_drain_now, bool res_is_moe_gate,
                             uint32_t tscale_fp32) {
  uint64_t w = 1ULL; // [0]=1 (op_start), [1]=0, [2]=0 (beat 0)
  w |= (sw_soft_rst     ? 1ULL : 0ULL) << 3;
  w |= (w8_mode         ? 1ULL : 0ULL) << 4;
  w |= static_cast<uint64_t>(drain_mode & 3U) << 5;
  w |= (rmw_acc_en      ? 1ULL : 0ULL) << 7;
  w |= static_cast<uint64_t>(band_en & 7U) << 8;
  w |= static_cast<uint64_t>(row_base & 0x3FU) << 11;
  w |= static_cast<uint64_t>(total_n_blks & 0xFFFU) << 17;
  w |= (row_drain_en    ? 1ULL : 0ULL) << 29;
  w |= (row_drain_now   ? 1ULL : 0ULL) << 30;
  w |= (res_is_moe_gate ? 1ULL : 0ULL) << 31;
  w |= static_cast<uint64_t>(tscale_fp32) << 32;
  return w;
}

static uint64_t pack_pf_cfg1(bool sw_soft_rst, uint32_t vocab_base_id, uint32_t vocab_valid_cnt,
                             uint16_t n_blk_idx, uint8_t batch_m) {
  uint64_t w = 1ULL | (1ULL << 2); // [0]=1 (op_start), [1]=0, [2]=1 (beat 1)
  w |= (sw_soft_rst ? 1ULL : 0ULL) << 3;
  w |= static_cast<uint64_t>(vocab_base_id & 0x3FFFFU) << 4;
  w |= static_cast<uint64_t>(vocab_valid_cnt & 0x3FFFFU) << 22;
  w |= static_cast<uint64_t>(n_blk_idx) << 40;
  w |= static_cast<uint64_t>(batch_m) << 56;
  return w;
}

static uint64_t pack_pf_run(bool beat_fire, bool w8_mode, bool subcol_pass, bool grp_last,
                            bool k_last, uint8_t drain_mode, bool rmw_acc_en, bool sw_soft_rst,
                            uint8_t band_en, uint8_t row_base, uint16_t n_blk_idx) {
  uint64_t w = 0;
  w |= (beat_fire   ? 1ULL : 0ULL) << 1;
  w |= (w8_mode     ? 1ULL : 0ULL) << 2;
  w |= (subcol_pass ? 1ULL : 0ULL) << 3;
  w |= (grp_last    ? 1ULL : 0ULL) << 4;
  w |= (k_last      ? 1ULL : 0ULL) << 5;
  w |= static_cast<uint64_t>(drain_mode & 3U) << 6;
  w |= (rmw_acc_en  ? 1ULL : 0ULL) << 8;
  w |= (sw_soft_rst ? 1ULL : 0ULL) << 9;
  w |= static_cast<uint64_t>(band_en & 7U) << 10;
  w |= static_cast<uint64_t>(row_base & 0x3FU) << 13;
  w |= static_cast<uint64_t>(n_blk_idx) << 19;
  return w;
}

static void set_wscale_col(VlWide<24>& bus, int col, uint32_t wscale_fp32, bool w8_mode,
                           bool subcol_pass, bool grp_last, bool k_last, uint8_t k_grp) {
  uint64_t entry = static_cast<uint64_t>(wscale_fp32)
                 | (static_cast<uint64_t>(w8_mode ? 1U : 0U) << 32)
                 | (static_cast<uint64_t>(subcol_pass ? 1U : 0U) << 33)
                 | (static_cast<uint64_t>(grp_last ? 1U : 0U) << 34)
                 | (static_cast<uint64_t>(k_last ? 1U : 0U) << 35)
                 | (static_cast<uint64_t>(k_grp & 0xFU) << 36);
  uint32_t bo = static_cast<uint32_t>(col) * 48U;
  uint32_t wi = bo >> 5;
  uint32_t bi = bo & 31U;
  if (bi == 0) {
    bus[wi] = static_cast<uint32_t>(entry & 0xFFFFFFFFULL);
    bus[wi + 1] = (bus[wi + 1] & 0xFFFF0000U) | static_cast<uint32_t>((entry >> 32) & 0xFFFFU);
  } else {
    bus[wi] = (bus[wi] & 0x0000FFFFU) | (static_cast<uint32_t>(entry & 0xFFFFULL) << 16);
    bus[wi + 1] = static_cast<uint32_t>((entry >> 16) & 0xFFFFFFFFULL);
  }
}

static void set_ascale(VlWide<3>& bus, const uint16_t sc[6]) {
  bus[0] = static_cast<uint32_t>(sc[0]) | (static_cast<uint32_t>(sc[1]) << 16);
  bus[1] = static_cast<uint32_t>(sc[2]) | (static_cast<uint32_t>(sc[3]) << 16);
  bus[2] = static_cast<uint32_t>(sc[4]) | (static_cast<uint32_t>(sc[5]) << 16);
}

static void set_dsp_acc(VlWide<96>& bus, int col, int band, int row, int32_t val) {
  bus[col * 6 + band * 2 + row] = static_cast<uint32_t>(val);
}

static int8_t nvfp4_nib_s8(uint8_t nib) {
  static const int8_t M[8] = {0, 1, 2, 3, 4, 6, 8, 12};
  int8_t v = M[nib & 7U];
  return (nib & 8U) ? static_cast<int8_t>(-v) : v;
}

static uint32_t ue4m3_to_fp32(uint8_t b) {
  uint32_t e = (b >> 3) & 0xFU, m = b & 7U;
  if (e == 0xFU && m == 7U) return FP32_QNAN;
  if (e == 0U) {
    static const uint32_t SUB[8] = {0x00000000U, 0x3B000000U, 0x3B800000U, 0x3BC00000U,
                                    0x3C000000U, 0x3C200000U, 0x3C400000U, 0x3C600000U};
    return SUB[m];
  }
  return ((120U + e) << 23) | (m << 20);
}

int main(int argc, char** argv) {
  Verilated::commandArgs(argc, argv);
  std::string vec_dir = get_vec_dir(argc, argv, "./vectors");

  auto act_q     = load_bin_vec<int8_t>(vec_dir + "/vec_gemm_directpack/act_q_i8.bin");
  auto act_sc    = load_bin_vec<uint16_t>(vec_dir + "/vec_gemm_directpack/act_sc_bf16.bin");
  auto nvfp4_dp  = load_bin_vec<uint8_t>(vec_dir + "/vec_gemm_directpack/nvfp4_directpack.bin");
  auto nvfp4_out = load_bin_vec<uint32_t>(vec_dir + "/vec_gemm_directpack/nvfp4_out_u32.bin");
  auto wint8_dp  = load_bin_vec<uint8_t>(vec_dir + "/vec_gemm_directpack/wint8_directpack.bin");
  auto wint8_out = load_bin_vec<uint32_t>(vec_dir + "/vec_gemm_directpack/wint8_out_u32.bin");
  auto logits96  = load_bin_vec<uint32_t>(vec_dir + "/vec_post_fuse_topk/logits_96_u32.bin");

  uint32_t NVFP4_TSCALE = 0x39087388U;
  {
    std::ifstream mf(vec_dir + "/manifest.json");
    std::string line;
    while (std::getline(mf, line)) {
      auto pos = line.find("nvfp4_tscale_hex");
      if (pos != std::string::npos) {
        auto hx = line.find("0x", pos);
        if (hx != std::string::npos) NVFP4_TSCALE = static_cast<uint32_t>(std::stoul(line.substr(hx), nullptr, 16));
      }
    }
  }

  Vairtllm_post_fuse dut;
  dut.i_clk = 0; dut.i_rst_n = 0;
  dut.i_pf_ctrl_valid = 0; dut.i_pf_ctrl_word = 0;
  wide_zero(dut.i_dsp_acc_bus, 96);
  wide_zero(dut.i_ascale_bus, 3);
  wide_zero(dut.i_wscale_bus, 24);
  dut.s_axis_fa_in_tvalid = 0; wide_zero(dut.s_axis_fa_in_tdata, 4);
  dut.s_axis_fa_in_tuser = 0; dut.s_axis_fa_in_tlast = 0;
  dut.i_fu_row_rd_en = 0; dut.i_fu_row_rd_addr = 0;
  dut.i_fa2_row_rd_en = 0; dut.i_fa2_row_rd_addr = 0;
  dut.m_axis_res_tready = 1;
  dut.eval();

  auto tick = [&]() { dut.i_clk = 1; dut.eval(); dut.i_clk = 0; dut.eval(); };
  auto do_reset = [&]() {
    dut.i_rst_n = 0;
    for (int i = 0; i < 6; ++i) tick();
    dut.i_rst_n = 1;
    for (int i = 0; i < 4; ++i) tick();
  };
  do_reset();

  bool ok = true;

  // Test 1: FA-2 Direct Bypass (drain_mode=3) with random backpressure
  {
    dut.i_pf_ctrl_valid = 1;
    dut.i_pf_ctrl_word = pack_pf_cfg0(false, false, 3 /*FA2*/, false, 1, 0, 1, false, false, false, FP32_ONE);
    tick();
    dut.i_pf_ctrl_valid = 0;

    std::mt19937 rng(0xFA205F00U);
    const size_t N = 64;
    std::vector<std::array<uint32_t, 4>> tx(N);
    for (size_t i = 0; i < N; ++i) for (int w = 0; w < 4; ++w) tx[i][w] = rng();
    size_t sent = 0, got = 0, mm = 0;
    for (int cyc = 0; cyc < 500 && got < N; ++cyc) {
      dut.m_axis_res_tready = ((rng() % 3U) != 0U) ? 1 : 0;
      if (sent < N) {
        dut.s_axis_fa_in_tvalid = 1;
        for (int w = 0; w < 4; ++w) dut.s_axis_fa_in_tdata[w] = tx[sent][w];
        dut.s_axis_fa_in_tuser = 8;
        dut.s_axis_fa_in_tlast = (sent + 1 == N) ? 1 : 0;
      } else dut.s_axis_fa_in_tvalid = 0;
      dut.eval();
      bool s_hs = dut.s_axis_fa_in_tvalid && dut.s_axis_fa_in_tready;
      bool m_hs = dut.m_axis_res_tvalid && dut.m_axis_res_tready;
      std::array<uint32_t, 4> rx{};
      if (m_hs) for (int w = 0; w < 4; ++w) rx[w] = dut.m_axis_res_tdata[w];
      tick();
      if (s_hs) ++sent;
      if (m_hs) { if (rx != tx[got]) ++mm; ++got; }
    }
    dut.s_axis_fa_in_tvalid = 0; dut.m_axis_res_tready = 1;
    if (got != N || mm != 0) ok = false;
    std::printf("[%s][post_fuse:FA2_Bypass] got=%zu/%zu mismatches=%zu\n",
                (got == N && mm == 0) ? "PASS" : "FAIL", got, N, mm);
  }

  // Pre-R06-A Test 2/3/4 used 2*R cadence; R06-A 48-lane BFP41 is true II=1 (0 pause!)
  // Test 2: NVFP4 M=4, K=256 (II=1 0-pause per-group p0/p1 interleaved!) -> 0-ULP vs nvfp4_out_u32!
  {
    do_reset();
    dut.i_pf_ctrl_valid = 1;
    dut.i_pf_ctrl_word = pack_pf_cfg0(false, false, 0 /*ROW_BUF*/, false, 3 /*b0+b1=4rows*/, 0, 1,
                                      true /*auto_drain*/, false, false, NVFP4_TSCALE);
    tick();
    dut.i_pf_ctrl_word = pack_pf_cfg1(false, 0, 32, 0, 4);
    tick();
    dut.i_pf_ctrl_valid = 0;
    tick();

    struct FeedEvent {
      int fire_cyc;
      std::array<uint32_t, 96> acc{};
      std::array<uint32_t, 3>  asc{};
      std::array<uint32_t, 24> wsc{};
    };
    std::deque<FeedEvent> pipe_q;
    std::vector<uint32_t> rx_out;
    int cyc = 0;

    auto drive_cycle = [&](bool fire, bool pass, bool g_last, bool k_last, int kb, int g_in_kb) {
      if (fire) {
        dut.i_pf_ctrl_valid = 1;
        dut.i_pf_ctrl_word = pack_pf_run(true, false, pass, g_last, k_last, 0, false, false, 3, 0, 0);
        if (g_last) {
          FeedEvent ev;
          ev.fire_cyc = cyc + 13; // exact t0+13: 1 shadow + 12 SRL16E taps!
          int g_abs = kb * 8 + g_in_kb;
          uint16_t sc6[6] = {act_sc[0*16+g_abs], act_sc[1*16+g_abs], act_sc[2*16+g_abs], act_sc[3*16+g_abs], 0, 0};
          VlWide<3> aw; set_ascale(aw, sc6);
          for (int i = 0; i < 3; ++i) ev.asc[i] = aw[i];

          VlWide<96> accw; wide_zero(accw, 96);
          VlWide<24> wscw; wide_zero(wscw, 24);
          for (int c = 0; c < 16; ++c) {
            int lc = c & 7;
            for (int r = 0; r < 4; ++r) {
              int32_t sum = 0;
              for (int half = 0; half < 2; ++half) {
                int st = g_in_kb * 2 + half;
                size_t bi = static_cast<size_t>(kb * 36 + st * 2 + (c >= 8 ? 1 : 0));
                for (int s = 0; s < 8; ++s) {
                  uint8_t pb = nvfp4_dp[bi * 64 + lc * 8 + s];
                  uint8_t nib = pass ? ((pb >> 4) & 0xFU) : (pb & 0xFU);
                  sum += static_cast<int32_t>(act_q[r * 256 + g_abs * 16 + half * 8 + s]) *
                         static_cast<int32_t>(nvfp4_nib_s8(nib));
                }
              }
              set_dsp_acc(accw, c, r / 2, r % 2, sum);
            }
            int grp_half = g_in_kb >> 2;
            size_t sbi = static_cast<size_t>(kb * 36 + 32 + 2 * grp_half + (c >= 8 ? 1 : 0));
            uint8_t sb = nvfp4_dp[sbi * 64 + lc * 8 + (g_in_kb & 3) * 2 + (pass ? 1 : 0)];
            set_wscale_col(wscw, c, ue4m3_to_fp32(sb), false, pass, true, k_last, static_cast<uint8_t>(g_in_kb));
          }
          for (int i = 0; i < 96; ++i) ev.acc[i] = accw[i];
          for (int i = 0; i < 24; ++i) ev.wsc[i] = wscw[i];
          pipe_q.push_back(ev);
        }
      } else dut.i_pf_ctrl_valid = 0;

      wide_zero(dut.i_dsp_acc_bus, 96);
      wide_zero(dut.i_ascale_bus, 3);
      wide_zero(dut.i_wscale_bus, 24);
      if (!pipe_q.empty() && pipe_q.front().fire_cyc == cyc) {
        const auto& ev = pipe_q.front();
        for (int i = 0; i < 96; ++i) dut.i_dsp_acc_bus[i] = ev.acc[i];
        for (int i = 0; i < 3;  ++i) dut.i_ascale_bus[i]  = ev.asc[i];
        for (int i = 0; i < 24; ++i) dut.i_wscale_bus[i]  = ev.wsc[i];
        pipe_q.pop_front();
      }
      dut.eval();
      if (dut.m_axis_res_tvalid && dut.m_axis_res_tready) {
        for (int w = 0; w < 4; ++w) rx_out.push_back(dut.m_axis_res_tdata[w]);
      }
      tick();
      ++cyc;
    };

    // R06-A true II=1 (0 pause!) cadence for R=4: continuous (h0, h1) for p0 then p1!
    for (int kb = 0; kb < 2; ++kb) {
      for (int g = 0; g < 8; ++g) {
        for (int pass = 0; pass < 2; ++pass) {
          bool k_last = (kb == 1 && g == 7);
          drive_cycle(true, pass != 0, false, false, kb, g); // h0
          drive_cycle(true, pass != 0, true,  k_last, kb, g); // h1 (grp_last=1)
        }
      }
    }
    for (int d = 0; d < 400 && rx_out.size() < 4 * 32; ++d) drive_cycle(false, false, false, false, 0, 0);

    Fp32Checker chk("post_fuse.NVFP4_M4_K256");
    for (size_t i = 0; i < std::min(rx_out.size(), nvfp4_out.size()); ++i) chk.check(i, rx_out[i], nvfp4_out[i]);
    chk.summary();
    if (rx_out.size() != nvfp4_out.size() || !chk.passed() || dut.o_pf_err) {
      std::fprintf(stderr, "[FAIL][post_fuse:NVFP4] rx=%zu exp=%zu err=%d\n", rx_out.size(), nvfp4_out.size(), dut.o_pf_err);
      ok = false;
    }
  }

  // Test 3: W_INT8 M=4, K=256 (II=1 0-pause! 16 cols, sub0 grp_last=0 / sub1 grp_last=1) -> 0-ULP vs wint8_out_u32!
  {
    do_reset();
    dut.i_pf_ctrl_valid = 1;
    dut.i_pf_ctrl_word = pack_pf_cfg0(false, true /*w8*/, 0 /*ROW_BUF*/, false, 3, 0, 1,
                                      true /*auto_drain*/, false, false, FP32_ONE);
    tick();
    dut.i_pf_ctrl_word = pack_pf_cfg1(false, 0, 16, 0, 4);
    tick();
    dut.i_pf_ctrl_valid = 0;
    tick();

    struct FeedEvent {
      int fire_cyc;
      std::array<uint32_t, 96> acc{};
      std::array<uint32_t, 3>  asc{};
      std::array<uint32_t, 24> wsc{};
    };
    std::deque<FeedEvent> pipe_q;
    std::vector<uint32_t> rx_out;
    int cyc = 0;

    auto drive_w8 = [&](bool fire, int kb, int step) {
      if (fire) {
        bool g_last = ((step & 1) == 1); // sub0=0, sub1=1
        bool k_last = (kb == 1 && (step == 14 || step == 15));
        dut.i_pf_ctrl_valid = 1;
        dut.i_pf_ctrl_word = pack_pf_run(true, true, false, g_last, k_last, 0, false, false, 3, 0, 0);
        FeedEvent ev;
        ev.fire_cyc = cyc + 13;
        int g_abs = kb * 8 + (step >> 1);
        int half = step & 1;
        uint16_t sc6[6] = {act_sc[0*16+g_abs], act_sc[1*16+g_abs], act_sc[2*16+g_abs], act_sc[3*16+g_abs], 0, 0};
        VlWide<3> aw; set_ascale(aw, sc6);
        for (int i = 0; i < 3; ++i) ev.asc[i] = aw[i];
        VlWide<96> accw; wide_zero(accw, 96);
        VlWide<24> wscw; wide_zero(wscw, 24);
        for (int c = 0; c < 16; ++c) {
          int lc = c & 7;
          size_t bi = static_cast<size_t>(1 + kb * 32 + step * 2 + (c >= 8 ? 1 : 0));
          for (int r = 0; r < 4; ++r) {
            int32_t sum = 0;
            for (int s = 0; s < 8; ++s) {
              int8_t wv = static_cast<int8_t>(wint8_dp[bi * 64 + lc * 8 + s]);
              sum += static_cast<int32_t>(act_q[r * 256 + g_abs * 16 + half * 8 + s]) * static_cast<int32_t>(wv);
            }
            set_dsp_acc(accw, c, r / 2, r % 2, sum);
          }
          uint32_t wsc_f = 0; std::memcpy(&wsc_f, wint8_dp.data() + c * 4, 4);
          set_wscale_col(wscw, c, wsc_f, true, false, g_last, k_last, static_cast<uint8_t>(step));
        }
        for (int i = 0; i < 96; ++i) ev.acc[i] = accw[i];
        for (int i = 0; i < 24; ++i) ev.wsc[i] = wscw[i];
        pipe_q.push_back(ev);
      } else dut.i_pf_ctrl_valid = 0;

      wide_zero(dut.i_dsp_acc_bus, 96);
      wide_zero(dut.i_ascale_bus, 3);
      wide_zero(dut.i_wscale_bus, 24);
      if (!pipe_q.empty() && pipe_q.front().fire_cyc == cyc) {
        const auto& ev = pipe_q.front();
        for (int i = 0; i < 96; ++i) dut.i_dsp_acc_bus[i] = ev.acc[i];
        for (int i = 0; i < 3;  ++i) dut.i_ascale_bus[i]  = ev.asc[i];
        for (int i = 0; i < 24; ++i) dut.i_wscale_bus[i]  = ev.wsc[i];
        pipe_q.pop_front();
      }
      dut.eval();
      if (dut.m_axis_res_tvalid && dut.m_axis_res_tready) {
        for (int w = 0; w < 4; ++w) rx_out.push_back(dut.m_axis_res_tdata[w]);
      }
      tick();
      ++cyc;
    };

    // R06-A true II=1 (0 pause!) cadence for R=4 W_INT8: continuous 1 cycle/step!
    for (int kb = 0; kb < 2; ++kb) {
      for (int step = 0; step < 16; ++step) {
        drive_w8(true, kb, step);
      }
    }
    for (int d = 0; d < 400 && rx_out.size() < 4 * 16; ++d) drive_w8(false, 0, 0);

    Fp32Checker chk("post_fuse.W_INT8_M4_K256");
    for (size_t i = 0; i < std::min(rx_out.size(), wint8_out.size()); ++i) chk.check(i, rx_out[i], wint8_out[i]);
    chk.summary();
    if (rx_out.size() != wint8_out.size() || !chk.passed() || dut.o_pf_err) {
      std::fprintf(stderr, "[FAIL][post_fuse:W_INT8] rx=%zu exp=%zu err=%d\n", rx_out.size(), wint8_out.size(), dut.o_pf_err);
      ok = false;
    }
  }

  // Test 4: Local TopK-16 (drain_mode=2, W_INT8 M=1, 2 n_blks = 32 cols) on CH2 of logits_96 (vocab_base=64, valid_cnt=90, ID 92 OOB=9999.0!)
  {
    const std::pair<uint32_t, uint32_t> exp_ch2[16] = {
      {76,1089508772U},{70,1088946176U},{65,1083129991U},{79,1082243572U},
      {85,1082225425U},{71,1080207965U},{88,1075846134U},{75,1075303200U},
      {73,1068371759U},{78,1066755554U},{81,1065622734U},{72,3181548313U},
      {68,3184228146U},{74,3190865802U},{82,3198990086U},{80,3209166324U}
    };
    do_reset();
    dut.i_pf_ctrl_valid = 1;
    dut.i_pf_ctrl_word = pack_pf_cfg0(false, true /*w8*/, 2 /*LMH_TOPK*/, false, 1, 0, 2 /*2 n_blks=32 cols*/,
                                      false, false, false, FP32_ONE);
    tick();
    dut.i_pf_ctrl_word = pack_pf_cfg1(false, 64 /*vocab_base*/, 90 /*vocab_valid_cnt*/, 0, 1);
    tick();
    dut.i_pf_ctrl_valid = 0;
    tick();

    struct FeedEvent {
      int fire_cyc;
      std::array<uint32_t, 96> acc{};
      std::array<uint32_t, 3>  asc{};
      std::array<uint32_t, 24> wsc{};
    };
    std::deque<FeedEvent> pipe_q;
    std::vector<std::pair<uint32_t, uint32_t>> got_tk;
    int cyc = 0;

    auto drive_tk = [&](bool fire, int nb, int step) {
      if (fire) {
        bool g_last = (step == 1);
        dut.i_pf_ctrl_valid = 1;
        dut.i_pf_ctrl_word = pack_pf_run(true, true, false, g_last, true /*k_last*/, 2, false, false, 1, 0, static_cast<uint16_t>(nb));
        FeedEvent ev;
        ev.fire_cyc = cyc + 13;
        uint16_t sc6[6] = {0x3F80U /*1.0*/, 0, 0, 0, 0, 0};
        VlWide<3> aw; set_ascale(aw, sc6);
        for (int i = 0; i < 3; ++i) ev.asc[i] = aw[i];
        VlWide<96> accw; wide_zero(accw, 96);
        VlWide<24> wscw; wide_zero(wscw, 24);
        for (int c = 0; c < 16; ++c) {
          // Use acc=1 on sub0, acc=0 on sub1, and put exact target FP32 logit in wscale -> folded=1.0, out=logit!
          set_dsp_acc(accw, c, 0, 0, (step == 0) ? 1 : 0);
          uint32_t logit_u32 = logits96[64 + nb * 16 + c];
          set_wscale_col(wscw, c, logit_u32, true, false, g_last, true, static_cast<uint8_t>(step));
        }
        for (int i = 0; i < 96; ++i) ev.acc[i] = accw[i];
        for (int i = 0; i < 24; ++i) ev.wsc[i] = wscw[i];
        pipe_q.push_back(ev);
      } else dut.i_pf_ctrl_valid = 0;

      wide_zero(dut.i_dsp_acc_bus, 96);
      wide_zero(dut.i_ascale_bus, 3);
      wide_zero(dut.i_wscale_bus, 24);
      if (!pipe_q.empty() && pipe_q.front().fire_cyc == cyc) {
        const auto& ev = pipe_q.front();
        for (int i = 0; i < 96; ++i) dut.i_dsp_acc_bus[i] = ev.acc[i];
        for (int i = 0; i < 3;  ++i) dut.i_ascale_bus[i]  = ev.asc[i];
        for (int i = 0; i < 24; ++i) dut.i_wscale_bus[i]  = ev.wsc[i];
        pipe_q.pop_front();
      }
      dut.eval();
      if (dut.m_axis_res_tvalid && dut.m_axis_res_tready) {
        got_tk.push_back({dut.m_axis_res_tdata[0], dut.m_axis_res_tdata[1]});
        got_tk.push_back({dut.m_axis_res_tdata[2], dut.m_axis_res_tdata[3]});
      }
      tick();
      ++cyc;
    };

    for (int nb = 0; nb < 2; ++nb) {
      drive_tk(true, nb, 0);
      drive_tk(true, nb, 1);
      for (int pad = 0; pad < 24; ++pad) drive_tk(false, 0, 0);
    }
    for (int d = 0; d < 200 && got_tk.size() < 16; ++d) drive_tk(false, 0, 0);

    size_t tk_mm = 0;
    for (size_t i = 0; i < 16; ++i) {
      if (i >= got_tk.size() || got_tk[i] != exp_ch2[i]) {
        ++tk_mm;
        std::fprintf(stderr, "[FAIL][post_fuse:LMH_TOPK] rank=%zu exp=(id=%u,0x%08x) got=(id=%u,0x%08x)\n",
                     i, exp_ch2[i].first, exp_ch2[i].second,
                     i < got_tk.size() ? got_tk[i].first : 0,
                     i < got_tk.size() ? got_tk[i].second : 0);
      }
    }
    if (got_tk.size() != 16 || tk_mm > 0) ok = false;
    std::printf("[%s][post_fuse:LMH_TOPK_OOB92_Ties] entries=%zu/16 mismatches=%zu (ID 92 clamped -inf)\n",
                (got_tk.size() == 16 && tk_mm == 0) ? "PASS" : "FAIL", got_tk.size(), tk_mm);
  }

  return ok ? 0 : 1;
}
