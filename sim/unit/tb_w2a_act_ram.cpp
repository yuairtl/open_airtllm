#include "Vairtllm_act_ram.h"
#include "verilated.h"
#include "../common/airtllm_sim_common.hpp"

using namespace airtllm_sim;

static uint64_t pack_act_ctrl(bool op_start, bool beat_fire, bool clear_act_rows, bool use_scratch,
                              bool w8_mode, bool sw_soft_rst, uint8_t band_en, uint8_t row_base,
                              uint16_t k_beat_abs, uint16_t dim_k_div16, uint8_t batch_m) {
  uint64_t w = 0;
  w |= (op_start       ? 1ULL : 0ULL) << 0;
  w |= (beat_fire      ? 1ULL : 0ULL) << 1;
  w |= (clear_act_rows ? 1ULL : 0ULL) << 2;
  w |= (use_scratch    ? 1ULL : 0ULL) << 3;
  w |= (w8_mode        ? 1ULL : 0ULL) << 4;
  w |= (sw_soft_rst    ? 1ULL : 0ULL) << 5;
  w |= static_cast<uint64_t>(band_en & 7U) << 6;
  w |= static_cast<uint64_t>(row_base & 0x3FU) << 9;
  w |= static_cast<uint64_t>(k_beat_abs & 0x1FFFU) << 15;
  w |= static_cast<uint64_t>(dim_k_div16 & 0xFFFU) << 28;
  w |= static_cast<uint64_t>(batch_m) << 40;
  return w;
}

static uint16_t get_act_stage_pair(const VlWide<48>& bus, int grp, int band, int stage) {
  uint32_t wi = static_cast<uint32_t>(grp * 12 + band * 4 + (stage / 2));
  uint32_t sh = static_cast<uint32_t>((stage & 1) * 16);
  return static_cast<uint16_t>((bus[wi] >> sh) & 0xFFFFU);
}

int main(int argc, char** argv) {
  Verilated::commandArgs(argc, argv);
  std::string vec_dir = get_vec_dir(argc, argv, "./vectors");
  std::string base = vec_dir + "/vec_gemm_directpack/";

  auto act_q  = load_bin_vec<int8_t>(base + "act_q_i8.bin");
  auto act_sc = load_bin_vec<uint16_t>(base + "act_sc_bf16.bin");
  const int M = 4, K = 256, G = K / 16; // 16 groups
  assert(static_cast<int>(act_q.size()) == M * K);
  assert(static_cast<int>(act_sc.size()) == M * G);

  Vairtllm_act_ram dut;
  dut.i_clk = 0; dut.i_rst_n = 0;
  dut.i_act_ctrl_valid = 0; dut.i_act_ctrl_word = 0;
  dut.s_axis_act_tvalid = 0; wide_zero(dut.s_axis_act_tdata, 4); dut.s_axis_act_tuser = 0; dut.s_axis_act_tlast = 0;
  dut.s_axis_int_wr_tvalid = 0; wide_zero(dut.s_axis_int_wr_tdata, 4); dut.s_axis_int_wr_tuser = 0; dut.s_axis_int_wr_tlast = 0;
  dut.i_bf16_rd_en = 0; dut.i_bf16_rd_addr = 0;
  dut.i_fa2_bf16_wr_en = 0; dut.i_fa2_bf16_wr_addr = 0; wide_zero(dut.i_fa2_bf16_wr_data, 4);
  dut.eval();

  auto tick = [&]() {
    dut.i_clk = 1; dut.eval();
    dut.i_clk = 0; dut.eval();
  };

  for (int i = 0; i < 8; ++i) tick();
  dut.i_rst_n = 1;
  for (int i = 0; i < 4; ++i) tick();

  auto send_axis_beat = [&](bool is_int, const uint32_t data[4], uint8_t tuser, bool tlast) {
    int guard = 0;
    while (guard++ < 200) {
      if (is_int) {
        dut.s_axis_int_wr_tvalid = 1;
        for (int w = 0; w < 4; ++w) dut.s_axis_int_wr_tdata[w] = data[w];
        dut.s_axis_int_wr_tuser = tuser;
        dut.s_axis_int_wr_tlast = tlast ? 1 : 0;
      } else {
        dut.s_axis_act_tvalid = 1;
        for (int w = 0; w < 4; ++w) dut.s_axis_act_tdata[w] = data[w];
        dut.s_axis_act_tuser = tuser;
        dut.s_axis_act_tlast = tlast ? 1 : 0;
      }
      dut.eval();
      bool hs = is_int ? (dut.s_axis_int_wr_tready != 0) : (dut.s_axis_act_tready != 0);
      tick();
      if (hs) break;
    }
    dut.s_axis_act_tvalid = 0; dut.s_axis_int_wr_tvalid = 0;
    assert(guard < 200 && "Timeout sending act_ram beat!");
  };

  bool ok = true;

  // Test 1: Load 4 PURE_A8 rows (K=256) via s_axis_act (TUSER_ACT_META=0, SCALES=1, A8_DATA=2)
  for (int r = 0; r < M; ++r) {
    uint32_t meta[4] = {0, 0, 0, 0};
    meta[0] = static_cast<uint32_t>(r) | (static_cast<uint32_t>(K) << 8) | (0U << 24); // PURE_A8
    send_axis_beat(false, meta, 0 /*TUSER_ACT_META*/, false);
    // 16 groups -> 2 beats of 8xBF16 scales
    for (int sb = 0; sb < G / 8; ++sb) {
      uint32_t scw[4] = {0, 0, 0, 0};
      std::memcpy(scw, &act_sc[r * G + sb * 8], 16);
      send_axis_beat(false, scw, 1 /*TUSER_ACT_SCALES*/, false);
    }
    // 16 beats of 16xINT8
    for (int g = 0; g < G; ++g) {
      uint32_t qw[4] = {0, 0, 0, 0};
      std::memcpy(qw, &act_q[r * K + g * 16], 16);
      send_axis_beat(false, qw, 2 /*TUSER_ACT_A8_DATA*/, g == G - 1);
    }
  }
  for (int i = 0; i < 4; ++i) tick();
  std::printf("[INFO][act_ram] o_act_rows_loaded=%u (expected %d) err=%u\n",
              dut.o_act_rows_loaded, M, dut.o_act_err);
  if (dut.o_act_rows_loaded < M || dut.o_act_err) ok = false;

  // Fire 32 systolic k_beats (256 / 8 = 32 halves) and capture o_dsp_act_bus + o_ascale_bus every cycle!
  dut.i_act_ctrl_valid = 1;
  dut.i_act_ctrl_word  = pack_act_ctrl(true, false, false, false, false, false, 3 /*b0+b1*/, 0, 0, G, M);
  tick();

  std::vector<std::array<uint32_t, 48>> act_hist;
  std::vector<std::array<uint32_t, 3>>  asc_hist;
  for (int kb = 0; kb < 32; ++kb) {
    dut.i_act_ctrl_valid = 1;
    dut.i_act_ctrl_word  = pack_act_ctrl(false, true, false, false, false, false, 3, 0,
                                         static_cast<uint16_t>(kb), G, M);
    tick();
    std::array<uint32_t, 48> ab{}; std::array<uint32_t, 3> sb{};
    for (int i = 0; i < 48; ++i) ab[i] = dut.o_dsp_act_bus[i];
    for (int i = 0; i < 3;  ++i) sb[i] = dut.o_ascale_bus[i];
    act_hist.push_back(ab); asc_hist.push_back(sb);
  }
  dut.i_act_ctrl_valid = 0;
  for (int d = 0; d < 24; ++d) {
    tick();
    std::array<uint32_t, 48> ab{}; std::array<uint32_t, 3> sb{};
    for (int i = 0; i < 48; ++i) ab[i] = dut.o_dsp_act_bus[i];
    for (int i = 0; i < 3;  ++i) sb[i] = dut.o_ascale_bus[i];
    act_hist.push_back(ab); asc_hist.push_back(sb);
  }

  // Verify 0..7 staircase skew across ALL 4 fanout groups (stage s arrives at t0 + 3 + s -> hist[kb + 2 + s])
  // AND verify o_ascale_bus arrives at t0 + 13 -> hist[kb + 12] for all 4 rows!
  uint64_t act_mm = 0, asc_mm = 0;
  for (int kb = 0; kb < 32; ++kb) {
    for (int s = 0; s < 8; ++s) {
      size_t hi = static_cast<size_t>(kb + 2 + s);
      for (int b = 0; b < 2; ++b) { // 4 rows -> band 0 (rows 0,1) & band 1 (rows 2,3)
        int8_t er0 = act_q[(b * 2 + 0) * K + kb * 8 + s];
        int8_t er1 = act_q[(b * 2 + 1) * K + kb * 8 + s];
        uint16_t exp_pair = static_cast<uint16_t>(static_cast<uint8_t>(er0))
                          | (static_cast<uint16_t>(static_cast<uint8_t>(er1)) << 8);
        for (int g = 0; g < 4; ++g) {
          VlWide<48> wtmp;
          for (int i = 0; i < 48; ++i) wtmp[i] = act_hist[hi][i];
          uint16_t got_pair = get_act_stage_pair(wtmp, g, b, s);
          if (got_pair != exp_pair) {
            if (++act_mm <= 10)
              std::fprintf(stderr, "[FAIL][act_ram] act kb=%d s=%d b=%d fg=%d exp=0x%04x got=0x%04x\n",
                           kb, s, b, g, exp_pair, got_pair);
          }
        }
      }
    }
    // Check ascale at t0+13 (hist[kb + 12])
    int grp = kb >> 1;
    const auto& sc3 = asc_hist[kb + 12];
    uint16_t got_s[4] = {
      static_cast<uint16_t>(sc3[0] & 0xFFFFU),
      static_cast<uint16_t>(sc3[0] >> 16),
      static_cast<uint16_t>(sc3[1] & 0xFFFFU),
      static_cast<uint16_t>(sc3[1] >> 16)
    };
    for (int r = 0; r < 4; ++r) {
      if (got_s[r] != act_sc[r * G + grp]) {
        if (++asc_mm <= 10)
          std::fprintf(stderr, "[FAIL][act_ram] ascale kb=%d grp=%d row=%d exp=0x%04x got=0x%04x\n",
                       kb, grp, r, act_sc[r * G + grp], got_s[r]);
      }
    }
  }
  if (act_mm > 0 || asc_mm > 0) ok = false;
  std::printf("[%s][act_ram:QBank+Scale+Skew] act_mismatches=%llu ascale_mismatches=%llu\n",
              (act_mm == 0 && asc_mm == 0) ? "PASS" : "FAIL",
              static_cast<unsigned long long>(act_mm), static_cast<unsigned long long>(asc_mm));

  // Test 2: BF16 Q/K/V buffer 2:1 write (fa2_wr) + exact 2-cycle read latency (DOA_REG=1)
  {
    uint32_t pat[4] = {0x3F804000U, 0x40404080U, 0xBF80C000U, 0xC040C080U};
    dut.i_fa2_bf16_wr_en   = 1;
    dut.i_fa2_bf16_wr_addr = (3U << 8) | 5U; // row_slot=3, beat=5
    for (int w = 0; w < 4; ++w) dut.i_fa2_bf16_wr_data[w] = pat[w];
    tick();
    dut.i_fa2_bf16_wr_en = 0;
    tick();

    dut.i_bf16_rd_en   = 1;
    dut.i_bf16_rd_addr = (3U << 8) | 5U;
    int bf_lat = -1;
    bool bf_match = false;
    for (int st = 1; st <= 5; ++st) {
      tick();
      dut.i_bf16_rd_en = 0;
      if (dut.o_bf16_rd_valid) {
        bf_lat = st;
        bf_match = true;
        for (int w = 0; w < 4; ++w) bf_match &= (dut.o_bf16_rd_data[w] == pat[w]);
        break;
      }
    }
    if (bf_lat != 2 || !bf_match) {
      std::fprintf(stderr, "[FAIL][act_ram:BF16] lat=%d (expected 2) match=%d\n", bf_lat, bf_match ? 1 : 0);
      ok = false;
    } else {
      std::printf("[PASS][act_ram:BF16] 2-cycle read latency & bit-exact readback verified\n");
    }
  }

  return ok ? 0 : 1;
}
