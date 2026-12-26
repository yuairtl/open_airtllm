#include "Vairtllm_wbuf_replay.h"
#include "verilated.h"
#include "../common/airtllm_sim_common.hpp"
#include "../common/airtllm_fp32_hw_ref.hpp"

using namespace airtllm_sim;

static uint64_t pack_wbuf_ctrl(bool op_start, bool beat_fire, bool w8_mode, bool subcol_pass,
                               bool grp_start, bool grp_last, bool k_last, bool kb_is_zero,
                               bool prefetch_hint_en, bool sw_soft_rst, uint8_t band_en,
                               uint8_t k_beat_in_slot, uint8_t rd_slot_idx,
                               uint16_t total_k_blks, uint16_t total_n_blks, uint16_t pf_quota) {
  uint64_t w = 0;
  w |= (op_start         ? 1ULL : 0ULL) << 0;
  w |= (beat_fire        ? 1ULL : 0ULL) << 1;
  w |= (w8_mode          ? 1ULL : 0ULL) << 2;
  w |= (subcol_pass      ? 1ULL : 0ULL) << 3;
  w |= (grp_start        ? 1ULL : 0ULL) << 4;
  w |= (grp_last         ? 1ULL : 0ULL) << 5;
  w |= (k_last           ? 1ULL : 0ULL) << 6;
  w |= (kb_is_zero       ? 1ULL : 0ULL) << 7;
  w |= (prefetch_hint_en ? 1ULL : 0ULL) << 8;
  w |= (sw_soft_rst      ? 1ULL : 0ULL) << 9;
  w |= static_cast<uint64_t>(band_en & 7U) << 10;
  w |= static_cast<uint64_t>(k_beat_in_slot & 0xFU) << 13;
  w |= static_cast<uint64_t>(rd_slot_idx & 0x1FU) << 17;
  w |= static_cast<uint64_t>(total_k_blks) << 22;
  w |= static_cast<uint64_t>(total_n_blks) << 38;
  w |= static_cast<uint64_t>(pf_quota & 0x3FFU) << 54;
  return w;
}

static uint64_t get_bits_u64(const uint32_t* words, uint32_t bit_off, uint32_t width) {
  uint32_t wi = bit_off >> 5;
  uint32_t bi = bit_off & 31U;
  uint64_t lo = words[wi] >> bi;
  uint64_t hi = (bi + width > 32) ? (static_cast<uint64_t>(words[wi + 1]) << (32 - bi)) : 0ULL;
  uint64_t hi2 = (bi + width > 64) ? (static_cast<uint64_t>(words[wi + 2]) << (64 - bi)) : 0ULL;
  uint64_t v = lo | hi | hi2;
  if (width < 64) v &= ((1ULL << width) - 1ULL);
  return v;
}

static uint32_t fp8_ue4m3_to_fp32(uint8_t b) {
  uint32_t sign = (b >> 7) & 1U;
  uint32_t exp  = (b >> 3) & 0xFU;
  uint32_t mant = b & 7U;
  if (exp == 0xFU && mant == 7U) return FP32_QNAN;
  if (exp == 0U) {
    if (mant == 0U) return sign << 31;
    float v = (static_cast<float>(mant) / 8.0f) * std::ldexp(1.0f, -6);
    if (sign) v = -v;
    return f32_to_u32(v);
  }
  float v = (1.0f + static_cast<float>(mant) / 8.0f) * std::ldexp(1.0f, static_cast<int>(exp) - 7);
  if (sign) v = -v;
  return f32_to_u32(v);
}

static int8_t nvfp4_nib_to_s8_2x(uint8_t nib) {
  static const int8_t MAG[8] = {0, 1, 2, 3, 4, 6, 8, 12};
  int8_t m = MAG[nib & 7U];
  return (nib & 8U) ? static_cast<int8_t>(-m) : m;
}

int main(int argc, char** argv) {
  Verilated::commandArgs(argc, argv);
  std::string vec_dir = get_vec_dir(argc, argv, "./vectors");
  std::string base = vec_dir + "/vec_gemm_directpack/";

  auto nvfp4_dp = load_bin_vec<uint8_t>(base + "nvfp4_directpack.bin");
  auto wint8_dp = load_bin_vec<uint8_t>(base + "wint8_directpack.bin");
  assert(nvfp4_dp.size() == 72 * 64); // 2 k_blks x 36 beats
  assert(wint8_dp.size() == 65 * 64); // 1 scale beat + 2 k_blks x 32 beats

  Vairtllm_wbuf_replay dut;
  dut.i_clk = 0; dut.i_rst_n = 0;
  dut.i_wbuf_ctrl_valid = 0; dut.i_wbuf_ctrl_word = 0;
  dut.i_dma_wgt_valid = 0; wide_zero(dut.i_dma_wgt_data, 16); dut.i_dma_wgt_last = 0;
  dut.eval();

  auto tick = [&]() {
    dut.i_clk = 1; dut.eval();
    dut.i_clk = 0; dut.eval();
  };

  for (int i = 0; i < 8; ++i) tick();
  dut.i_rst_n = 1;
  for (int i = 0; i < 4; ++i) tick();

  bool ok = true;

  // Test 1: DirectPackMode=1 NVFP4 (2 k_blks = 72 beats) -> verify decoded wgt at t0+3 and wscale at t0+13!
  {
    // Issue op_start for NVFP4 (total_k_blks=2, total_n_blks=1)
    dut.i_wbuf_ctrl_valid = 1;
    dut.i_wbuf_ctrl_word  = pack_wbuf_ctrl(true, false, false, false, false, false, false, true,
                                           false, false, 7, 0, 0, 2, 1, 0);
    tick();
    dut.i_wbuf_ctrl_valid = 0;

    // Stream all 72 DMA beats
    size_t sent = 0;
    for (int cyc = 0; cyc < 500 && sent < 72; ++cyc) {
      dut.i_dma_wgt_valid = 1;
      wide_from_bytes(dut.i_dma_wgt_data, 16, nvfp4_dp.data() + sent * 64);
      dut.i_dma_wgt_last = (sent == 71) ? 1 : 0;
      dut.eval();
      bool hs = dut.o_dma_wgt_ready != 0;
      tick();
      if (hs) ++sent;
    }
    dut.i_dma_wgt_valid = 0; dut.i_dma_wgt_last = 0;
    for (int i = 0; i < 6; ++i) tick();

    if (!dut.o_wbuf_slot_ready || dut.o_wbuf_err) {
      std::fprintf(stderr, "[FAIL][wbuf:NVFP4] slot_ready=%d err=%d after 72 DMA beats!\n",
                   dut.o_wbuf_slot_ready, dut.o_wbuf_err);
      ok = false;
    }

    // Read out both k_blks (slot 0, slot 1) x both passes (subcol 0, subcol 1) x 16 steps
    // Record bus snapshots every cycle to check exact t0+3 (wgt) and t0+13 (wscale) arrival!
    struct ExpWgt { int kb; int pass; int step; int fire_cyc; };
    std::vector<ExpWgt> fires;
    std::vector<std::array<uint32_t, 56>> wgt_hist;
    std::vector<std::array<uint32_t, 24>> wsc_hist;

    int cur_cyc = 0;
    for (int kb = 0; kb < 2; ++kb) {
      for (int pass = 0; pass < 2; ++pass) {
        for (int step = 0; step < 16; ++step) {
          bool g_start = ((step & 1) == 0);
          bool g_last  = ((step & 1) == 1);
          bool k_last  = (kb == 1 && step == 15);
          dut.i_wbuf_ctrl_valid = 1;
          dut.i_wbuf_ctrl_word  = pack_wbuf_ctrl(false, true, false, pass != 0,
                                                 g_start, g_last, k_last, kb == 0,
                                                 false, false, 7, static_cast<uint8_t>(step),
                                                 static_cast<uint8_t>(kb), 2, 1, 0);
          fires.push_back({kb, pass, step, cur_cyc});
          tick();
          std::array<uint32_t, 56> wg{};
          std::array<uint32_t, 24> ws{};
          for (int i = 0; i < 56; ++i) wg[i] = dut.o_dsp_wgt_bus[i];
          for (int i = 0; i < 24; ++i) ws[i] = dut.o_wscale_bus[i];
          wgt_hist.push_back(wg);
          wsc_hist.push_back(ws);
          ++cur_cyc;
        }
      }
    }
    dut.i_wbuf_ctrl_valid = 0;
    for (int d = 0; d < 20; ++d) {
      tick();
      std::array<uint32_t, 56> wg{};
      std::array<uint32_t, 24> ws{};
      for (int i = 0; i < 56; ++i) wg[i] = dut.o_dsp_wgt_bus[i];
      for (int i = 0; i < 24; ++i) ws[i] = dut.o_wscale_bus[i];
      wgt_hist.push_back(wg);
      wsc_hist.push_back(ws);
      ++cur_cyc;
    }

    // Check weight decode with 0..7 staircase skew: stage s arrives at fire_cyc + 2 + s (t0 + 3 + s)
    // and wscale arrives at fire_cyc + 12 (t0 + 13)!
    uint64_t wgt_mismatches = 0, wsc_mismatches = 0;
    for (const auto& f : fires) {
      size_t idx_s = static_cast<size_t>(f.fire_cyc + 12); // 13th rising edge after beat_fire
      for (int c = 0; c < 16; ++c) {
        size_t beat_idx = static_cast<size_t>(f.kb * 36 + f.step * 2 + (c >= 8 ? 1 : 0));
        int lc = c & 7;
        for (int s = 0; s < 8; ++s) {
          size_t idx_w = static_cast<size_t>(f.fire_cyc + 2 + s);
          uint64_t got_w64 = get_bits_u64(wgt_hist[idx_w].data(), static_cast<uint32_t>(c * 112), 64);
          uint8_t packed_byte = nvfp4_dp[beat_idx * 64 + lc * 8 + s];
          uint8_t nib = (f.pass == 0) ? (packed_byte & 0xFU) : ((packed_byte >> 4) & 0xFU);
          int8_t exp_w = nvfp4_nib_to_s8_2x(nib);
          int8_t got_w = static_cast<int8_t>((got_w64 >> (s * 8)) & 0xFFU);
          if (got_w != exp_w) {
            if (++wgt_mismatches <= 10) {
              std::fprintf(stderr, "[FAIL][wbuf:NVFP4] wgt kb=%d pass=%d step=%d col=%d s=%d exp=%d got=%d\n",
                           f.kb, f.pass, f.step, c, s, exp_w, got_w);
            }
          }
        }
        // Check wscale at grp_last (step odd)
        if ((f.step & 1) == 1) {
          int k_grp = f.step >> 1;
          int grp_half = k_grp >> 2;
          int half_idx = (c >= 8) ? 1 : 0;
          size_t sc_beat = static_cast<size_t>(f.kb * 36 + 32 + 2 * grp_half + half_idx);
          uint8_t sc_byte = nvfp4_dp[sc_beat * 64 + lc * 8 + (k_grp & 3) * 2 + f.pass];
          uint32_t exp_sc = fp8_ue4m3_to_fp32(sc_byte);
          uint32_t got_sc = static_cast<uint32_t>(get_bits_u64(wsc_hist[idx_s].data(), static_cast<uint32_t>(c * 48), 32));
          if (got_sc != exp_sc) {
            if (++wsc_mismatches <= 10) {
              std::fprintf(stderr, "[FAIL][wbuf:NVFP4] wsc kb=%d pass=%d k_grp=%d col=%d exp=0x%08x got=0x%08x\n",
                           f.kb, f.pass, k_grp, c, exp_sc, got_sc);
            }
          }
        }
      }
    }
    if (wgt_mismatches > 0 || wsc_mismatches > 0) ok = false;
    std::printf("[%s][wbuf_replay:NVFP4] wgt_mismatches=%llu wsc_mismatches=%llu\n",
                (wgt_mismatches == 0 && wsc_mismatches == 0) ? "PASS" : "FAIL",
                static_cast<unsigned long long>(wgt_mismatches),
                static_cast<unsigned long long>(wsc_mismatches));
  }

  // Test 2: DirectPackMode=1 W_INT8 (1 scale beat @ kb0 + 2x32 wgt beats = 65 beats) + soft_rst
  {
    dut.i_wbuf_ctrl_valid = 1;
    dut.i_wbuf_ctrl_word  = pack_wbuf_ctrl(false, false, false, false, false, false, false, false,
                                           false, true, 0, 0, 0, 0, 0, 0);
    tick();
    dut.i_wbuf_ctrl_word  = pack_wbuf_ctrl(true, false, true, false, false, false, false, true,
                                           false, false, 7, 0, 0, 2, 1, 0);
    tick();
    dut.i_wbuf_ctrl_valid = 0;

    size_t sent = 0;
    for (int cyc = 0; cyc < 500 && sent < 65; ++cyc) {
      dut.i_dma_wgt_valid = 1;
      wide_from_bytes(dut.i_dma_wgt_data, 16, wint8_dp.data() + sent * 64);
      dut.i_dma_wgt_last = (sent == 64) ? 1 : 0;
      dut.eval();
      bool hs = dut.o_dma_wgt_ready != 0;
      tick();
      if (hs) ++sent;
    }
    dut.i_dma_wgt_valid = 0; dut.i_dma_wgt_last = 0;
    for (int i = 0; i < 6; ++i) tick();

    std::vector<std::array<uint32_t, 56>> wgt_hist;
    std::vector<std::array<uint32_t, 24>> wsc_hist;
    for (int kb = 0; kb < 2; ++kb) {
      for (int step = 0; step < 16; ++step) {
        dut.i_wbuf_ctrl_valid = 1;
        dut.i_wbuf_ctrl_word  = pack_wbuf_ctrl(false, true, true, false,
                                               true, true, kb == 1 && step == 15, kb == 0,
                                               false, false, 7, static_cast<uint8_t>(step),
                                               static_cast<uint8_t>(kb), 2, 1, 0);
        tick();
        std::array<uint32_t, 56> wg{}; std::array<uint32_t, 24> ws{};
        for (int i = 0; i < 56; ++i) wg[i] = dut.o_dsp_wgt_bus[i];
        for (int i = 0; i < 24; ++i) ws[i] = dut.o_wscale_bus[i];
        wgt_hist.push_back(wg); wsc_hist.push_back(ws);
      }
    }
    dut.i_wbuf_ctrl_valid = 0;
    for (int d = 0; d < 20; ++d) {
      tick();
      std::array<uint32_t, 56> wg{}; std::array<uint32_t, 24> ws{};
      for (int i = 0; i < 56; ++i) wg[i] = dut.o_dsp_wgt_bus[i];
      for (int i = 0; i < 24; ++i) ws[i] = dut.o_wscale_bus[i];
      wgt_hist.push_back(wg); wsc_hist.push_back(ws);
    }

    uint64_t wgt_mm = 0, wsc_mm = 0;
    for (int kb = 0; kb < 2; ++kb) {
      for (int step = 0; step < 16; ++step) {
        int fc = kb * 16 + step;
        for (int c = 0; c < 16; ++c) {
          size_t beat_idx = static_cast<size_t>(1 + kb * 32 + step * 2 + (c >= 8 ? 1 : 0));
          int lc = c & 7;
          for (int s = 0; s < 8; ++s) {
            uint64_t got_w64 = get_bits_u64(wgt_hist[fc + 2 + s].data(), static_cast<uint32_t>(c * 112), 64);
            int8_t got_b = static_cast<int8_t>((got_w64 >> (s * 8)) & 0xFFU);
            int8_t exp_b = static_cast<int8_t>(wint8_dp[beat_idx * 64 + lc * 8 + s]);
            if (got_b != exp_b) {
              if (++wgt_mm <= 10)
                std::fprintf(stderr, "[FAIL][wbuf:W_INT8] wgt kb=%d step=%d col=%d s=%d exp=%d got=%d\n",
                             kb, step, c, s, exp_b, got_b);
            }
          }
          uint32_t exp_sc = 0;
          std::memcpy(&exp_sc, wint8_dp.data() + c * 4, 4);
          uint32_t got_sc = static_cast<uint32_t>(get_bits_u64(wsc_hist[fc + 12].data(), static_cast<uint32_t>(c * 48), 32));
          if (got_sc != exp_sc) {
            if (++wsc_mm <= 10)
              std::fprintf(stderr, "[FAIL][wbuf:W_INT8] wsc kb=%d step=%d col=%d exp=0x%08x got=0x%08x\n",
                           kb, step, c, exp_sc, got_sc);
          }
        }
      }
    }
    if (wgt_mm > 0 || wsc_mm > 0) ok = false;
    std::printf("[%s][wbuf_replay:W_INT8] wgt_mismatches=%llu wsc_mismatches=%llu\n",
                (wgt_mm == 0 && wsc_mm == 0) ? "PASS" : "FAIL",
                static_cast<unsigned long long>(wgt_mm),
                static_cast<unsigned long long>(wsc_mm));
  }

  return ok ? 0 : 1;
}
