#include "Vairtllm_dsp_bank.h"
#include "verilated.h"
#include "../common/airtllm_sim_common.hpp"

using namespace airtllm_sim;

static inline int32_t sext8(uint8_t v) { return static_cast<int32_t>(static_cast<int8_t>(v)); }

// Pack 112-bit airtllm_dsp_wgt_col_t into VlWide<56> (16 cols x 112b = 1792b = 56 x 32b)
// Field order (LSB->MSB):
//   [63:0]   wgt_int8_vec (8 x int8)
//   [87:64]  opmode_z_vec (8 x 3b: {w_acc_p, z_use_pcin, m_en})
//   [95:88]  valid_nz (8b)
//   [98:96]  band_en (3b)
//   [99]     w8_mode (1b)
//   [103:100] grp_idx (4b)
//   [111:104] reserved (8b)
static void set_wgt_col(VlWide<56>& bus, int col, const int8_t w[8], const uint8_t opz[8],
                        uint8_t valid_nz, uint8_t band_en, bool w8_mode, uint8_t grp_idx) {
  uint64_t w64 = 0;
  for (int s = 0; s < 8; ++s) {
    w64 |= (static_cast<uint64_t>(static_cast<uint8_t>(w[s])) << (s * 8));
  }
  uint32_t opz24 = 0;
  for (int s = 0; s < 8; ++s) {
    opz24 |= (static_cast<uint32_t>(opz[s] & 7U) << (s * 3));
  }
  uint64_t hi48 = static_cast<uint64_t>(opz24)
                | (static_cast<uint64_t>(valid_nz) << 24)
                | (static_cast<uint64_t>(band_en & 7U) << 32)
                | (static_cast<uint64_t>(w8_mode ? 1U : 0U) << 35)
                | (static_cast<uint64_t>(grp_idx & 0xFU) << 36);

  // Bit offset = col * 112. Since 112 = 3.5 * 32, even col starts at word 7*(col/2), odd col at +3.5 words.
  uint32_t bit_off = static_cast<uint32_t>(col) * 112U;
  auto write_bits = [&](uint32_t rel_bit, uint32_t val, uint32_t width) {
    uint32_t b = bit_off + rel_bit;
    uint32_t wi = b >> 5;
    uint32_t bi = b & 31U;
    uint64_t mask = (width == 32) ? 0xFFFFFFFFULL : ((1ULL << width) - 1ULL);
    uint64_t cur = static_cast<uint64_t>(bus[wi]) | (static_cast<uint64_t>(bus[wi + 1]) << 32);
    cur &= ~(mask << bi);
    cur |= (static_cast<uint64_t>(val) & mask) << bi;
    bus[wi] = static_cast<uint32_t>(cur & 0xFFFFFFFFULL);
    if (bi + width > 32) bus[wi + 1] = static_cast<uint32_t>((cur >> 32) & 0xFFFFFFFFULL);
  };
  write_bits(0,  static_cast<uint32_t>(w64 & 0xFFFFFFFFULL), 32);
  write_bits(32, static_cast<uint32_t>(w64 >> 32), 32);
  write_bits(64, static_cast<uint32_t>(hi48 & 0xFFFFFFFFULL), 32);
  write_bits(96, static_cast<uint32_t>(hi48 >> 32), 16);
}

// Pack 384b per fanout group (4 groups x 3 bands x 8 stages x {r1[7:0], r0[7:0]})
static void set_act_stage(VlWide<48>& bus, int grp, int band, int stage, int8_t r0, int8_t r1) {
  // grp: 0..3 (384b = 12 words), band: 0..2 (128b = 4 words), stage: 0..7 (16b)
  uint32_t word_idx = static_cast<uint32_t>(grp * 12 + band * 4 + (stage / 2));
  uint32_t shift = static_cast<uint32_t>((stage & 1) * 16);
  uint32_t packed16 = static_cast<uint32_t>(static_cast<uint8_t>(r0))
                    | (static_cast<uint32_t>(static_cast<uint8_t>(r1)) << 8);
  bus[word_idx] = (bus[word_idx] & ~(0xFFFFU << shift)) | (packed16 << shift);
}

static int32_t get_acc(const VlWide<96>& bus, int col, int band, int row) {
  // 16 cols x 6 words (b0_r0, b0_r1, b1_r0, b1_r1, b2_r0, b2_r1)
  uint32_t wi = static_cast<uint32_t>(col * 6 + band * 2 + row);
  return static_cast<int32_t>(bus[wi]);
}

int main(int argc, char** argv) {
  Verilated::commandArgs(argc, argv);
  Vairtllm_dsp_bank dut;
  dut.i_clk = 0;
  wide_zero(dut.i_dsp_act_bus, 48);
  wide_zero(dut.i_dsp_wgt_bus, 56);
  dut.eval();

  auto tick = [&]() {
    dut.i_clk = 1; dut.eval();
    dut.i_clk = 0; dut.eval();
  };

  for (int i = 0; i < 16; ++i) tick();

  std::mt19937 rng(0xD5B48E20U);
  static const int8_t NVFP4_VALS[15] = {-12, -8, -6, -4, -3, -2, -1, 0, 1, 2, 3, 4, 6, 8, 12};

  // Helper to run 1 skewed wave (either 8-elem W_INT8 or 16-elem NVFP4 = 2 back-to-back skewed halves)
  // Per #53: stage s receives inputs at cycle (base + s); ADREG=1/BREG=1, MREG=1, PREG=1 ->
  // stage 0 PREG updates at base+3; stage s cascade PREG updates at base + 3 + s -> stage 7 PREG ready at base + 10!
  // Let's measure latency on first vector too so we catch any off-by-1 pipeline mismatch immediately.
  auto run_mode_test = [&](bool w8_mode, int num_cases, const char* label) -> bool {
    uint64_t mismatches = 0;
    uint64_t total_checks = 0;

    for (int tc = 0; tc < num_cases; ++tc) {
      int k_elems = w8_mode ? 8 : 16;
      // Generate activations [3 bands][2 rows][k_elems] and weights [16 cols][k_elems]
      int8_t act[3][2][16]{};
      int8_t wgt[16][16]{};
      int32_t exp_acc[16][3][2]{};

      for (int b = 0; b < 3; ++b) {
        for (int r = 0; r < 2; ++r) {
          for (int k = 0; k < k_elems; ++k) {
            if (tc == 0) {
              // Extreme worst-case negative r0 carry compensation test: r0 = -127, r1 = +127 (or -127)
              act[b][r][k] = (r == 0) ? -127 : 127;
            } else if (tc == 1) {
              act[b][r][k] = -127; // Both max negative
            } else if (tc == 2) {
              act[b][r][k] = (r == 0) ? -1 : 1; // Minimal negative carry-borrow case (-1 in lower 18b!)
            } else {
              act[b][r][k] = static_cast<int8_t>((static_cast<int>(rng() % 255U)) - 127);
            }
          }
        }
      }
      for (int c = 0; c < 16; ++c) {
        for (int k = 0; k < k_elems; ++k) {
          if (w8_mode) {
            if (tc <= 1) wgt[c][k] = (c & 1) ? -127 : 127;
            else if (tc == 2) wgt[c][k] = 1;
            else wgt[c][k] = static_cast<int8_t>((static_cast<int>(rng() % 255U)) - 127);
          } else {
            if (tc <= 1) wgt[c][k] = (c & 1) ? -12 : 12;
            else if (tc == 2) wgt[c][k] = 1;
            else wgt[c][k] = NVFP4_VALS[rng() % 15U];
          }
        }
      }

      for (int c = 0; c < 16; ++c) {
        for (int b = 0; b < 3; ++b) {
          for (int r = 0; r < 2; ++r) {
            int32_t sum = 0;
            for (int k = 0; k < k_elems; ++k) {
              sum += static_cast<int32_t>(act[b][r][k]) * static_cast<int32_t>(wgt[c][k]);
            }
            exp_acc[c][b][r] = sum;
          }
        }
      }

      // Drive skewed systolic schedule:
      // half 0 starts at t=0 (stage s driven at t=s);
      // for NVFP4, half 1 starts at t=1 (stage s driven at t=1+s, with stage 7 W=P, Z=PCIN at t=8)!
      int num_halves = w8_mode ? 1 : 2;
      int total_t = (num_halves == 1) ? 11 : 12; // 0-indexed tick 9 = 10th edge (t0+3 -> t0+13 exact!)
      int sample_t = (num_halves == 1) ? 9 : 10;

      for (int t = 0; t < total_t; ++t) {
        wide_zero(dut.i_dsp_act_bus, 48);
        wide_zero(dut.i_dsp_wgt_bus, 56);

        for (int s = 0; s < 8; ++s) {
          int h = t - s;
          if (h >= 0 && h < num_halves) {
            int k_idx = h * 8 + s;
            for (int g = 0; g < 4; ++g) {
              for (int b = 0; b < 3; ++b) {
                set_act_stage(dut.i_dsp_act_bus, g, b, s, act[b][0][k_idx], act[b][1][k_idx]);
              }
            }
          }
        }
        for (int c = 0; c < 16; ++c) {
          int8_t wv[8]{};
          uint8_t opz[8]{};
          uint8_t vnz = 0;
          for (int s = 0; s < 8; ++s) {
            int h = t - s;
            if (h >= 0 && h < num_halves) {
              wv[s] = wgt[c][h * 8 + s];
              vnz |= static_cast<uint8_t>(1U << s);
              // opmode_z_vec[s*3 +: 3] = {w_acc_p, z_use_pcin, m_en}
              uint8_t m_en = 1U;
              uint8_t z_pcin = (s > 0) ? 1U : 0U;
              uint8_t w_acc_p = (!w8_mode && s == 7 && h == 1) ? 1U : 0U;
              opz[s] = (w_acc_p << 2) | (z_pcin << 1) | m_en;
            }
          }
          set_wgt_col(dut.i_dsp_wgt_bus, c, wv, opz, vnz, 7U, w8_mode, 0U);
        }

        tick();

        if (t == sample_t) {
          for (int c = 0; c < 16; ++c) {
            for (int b = 0; b < 3; ++b) {
              for (int r = 0; r < 2; ++r) {
                ++total_checks;
                int32_t got = get_acc(dut.o_dsp_acc_bus, c, b, r);
                int32_t exp = exp_acc[c][b][r];
                if (got != exp) {
                  if (++mismatches <= 16) {
                    std::fprintf(stderr, "[FAIL][%s] tc=%d c=%d b=%d r=%d exp=%d got=%d (diff=%d)\n",
                                 label, tc, c, b, r, exp, got, got - exp);
                  }
                }
              }
            }
          }
        }
      }
    }

    bool pass = (mismatches == 0);
    std::printf("[%s][dsp_bank:%s] cases=%d checks=%llu mismatches=%llu\n",
                pass ? "PASS" : "FAIL", label, num_cases,
                static_cast<unsigned long long>(total_checks),
                static_cast<unsigned long long>(mismatches));
    return pass;
  };

  bool ok = true;
  ok &= run_mode_test(true,  200, "W_INT8_8elem_DualRow_DA");
  ok &= run_mode_test(false, 200, "NVFP4_16elem_DualRow_DA");
  return ok ? 0 : 1;
}
