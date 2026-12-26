#include "Vairtllm_fa2_da_mac_pair.h"
#include "verilated.h"
#include "../common/airtllm_sim_common.hpp"

using namespace airtllm_sim;

static inline int32_t sext21(uint32_t v) {
  v &= 0x1FFFFFU;
  return (v & 0x100000U) ? static_cast<int32_t>(v | 0xFFE00000U) : static_cast<int32_t>(v);
}

int main(int argc, char** argv) {
  Verilated::commandArgs(argc, argv);
  Vairtllm_fa2_da_mac_pair dut;
#ifdef PV_UNSIGNED
  constexpr bool IS_UNSIGNED = true;
  const char* MODE_STR = "PV_u8xs9_200k";
#else
  constexpr bool IS_UNSIGNED = false;
  const char* MODE_STR = "QK_s8xs9_200k";
#endif
  dut.i_clk = 0; dut.i_mac_valid = 0;
  dut.i_a_h0 = 0; dut.i_a_h1 = 0; wide_zero(dut.i_b_s9, 3);
  dut.eval();

  auto tick = [&]() { dut.i_clk = 1; dut.eval(); dut.i_clk = 0; dut.eval(); };
  for (int i = 0; i < 12; ++i) tick();

  const int N_VECS = 200000;
  std::mt19937 rng(IS_UNSIGNED ? 0xFA220001U : 0xFA220000U);
  std::deque<std::pair<int32_t, int32_t>> exp_q;
  uint64_t mismatches = 0;
  uint64_t checked = 0;

  static const int16_t CORNER_S8[8] = {-127, -127, -1, 0, 1, 127, 127, -128};
  static const int16_t CORNER_U8[8] = {0, 1, 127, 128, 254, 255, 255, 255};
  static const int16_t CORNER_B[8]  = {-255, 255, -1, 0, 1, 255, -255, 255};

  for (int t = 0; t < N_VECS + 20; ++t) {
    if (t < N_VECS) {
      uint64_t a0 = 0, a1 = 0;
      uint32_t b_words[3] = {0, 0, 0};
      int32_t s0 = 0, s1 = 0;

      for (int i = 0; i < 8; ++i) {
        int32_t va0, va1;
        int16_t vb;
        if (t < 2000) {
          if (IS_UNSIGNED) {
            va0 = (t & 1) ? CORNER_U8[(t + i) & 7] : ((t & 2) ? 255 : 0);
            va1 = (t & 4) ? CORNER_U8[(t * 3 + i) & 7] : ((t & 8) ? 255 : 1);
          } else {
            va0 = (t & 1) ? CORNER_S8[(t + i) & 7] : ((t & 2) ? -127 : 127);
            va1 = (t & 4) ? CORNER_S8[(t * 3 + i) & 7] : ((t & 8) ? 127 : -127);
          }
          vb = (t & 16) ? CORNER_B[(t + i) & 7] : ((t & 32) ? -255 : 255);
        } else {
          if (IS_UNSIGNED) {
            va0 = static_cast<int32_t>(rng() & 0xFFU);
            va1 = static_cast<int32_t>(rng() & 0xFFU);
          } else {
            va0 = static_cast<int32_t>(rng() % 255U) - 127;
            va1 = static_cast<int32_t>(rng() % 255U) - 127;
          }
          vb = static_cast<int16_t>(static_cast<int>(rng() % 511U) - 255);
        }
        s0 += va0 * static_cast<int32_t>(vb);
        s1 += va1 * static_cast<int32_t>(vb);
        a0 |= static_cast<uint64_t>(static_cast<uint8_t>(va0)) << (i * 8);
        a1 |= static_cast<uint64_t>(static_cast<uint8_t>(va1)) << (i * 8);
        uint32_t b9 = static_cast<uint32_t>(vb) & 0x1FFU;
        uint32_t bo = static_cast<uint32_t>(i * 9);
        uint32_t wi = bo >> 5, bi = bo & 31U;
        b_words[wi] |= (b9 << bi);
        if (bi + 9 > 32) b_words[wi + 1] |= (b9 >> (32 - bi));
      }
      dut.i_mac_valid = 1;
      dut.i_a_h0 = a0;
      dut.i_a_h1 = a1;
      for (int w = 0; w < 3; ++w) dut.i_b_s9[w] = b_words[w];
      exp_q.push_back({s0, s1});
    } else {
      dut.i_mac_valid = 0;
    }

    tick();
    if (dut.o_mac_valid_q) {
      assert(!exp_q.empty());
      auto [e0, e1] = exp_q.front(); exp_q.pop_front();
      int32_t g0 = sext21(dut.o_dot_h0_q);
      int32_t g1 = sext21(dut.o_dot_h1_q);
      if (g0 != e0 || g1 != e1) {
        if (++mismatches <= 10)
          std::fprintf(stderr, "[FAIL][fa2_da:%s] idx=%llu exp=(%d,%d) got=(%d,%d)\n",
                       MODE_STR, static_cast<unsigned long long>(checked), e0, e1, g0, g1);
      }
      ++checked;
    }
  }

  bool pass = (checked == static_cast<uint64_t>(N_VECS)) && (mismatches == 0);
  std::printf("[%s][fa2_da_mac_pair:%s] checked=%llu/%d mismatches=%llu (0 lower-slot overflow)\n",
              pass ? "PASS" : "FAIL", MODE_STR, static_cast<unsigned long long>(checked), N_VECS,
              static_cast<unsigned long long>(mismatches));
  return pass ? 0 : 1;
}
