#include "Vairtllm_fp32_bf16_mul_1dsp.h"
#include "verilated.h"
#include "../common/airtllm_sim_common.hpp"

using namespace airtllm_sim;

int main(int argc, char** argv) {
  Verilated::commandArgs(argc, argv);
  std::string vec_dir = get_vec_dir(argc, argv, "./vectors");
  std::string base = vec_dir + "/vec_fp32_ops/";

  auto fp_a     = load_bin_vec<uint32_t>(base + "add_a.bin");
  auto bf_b_u32 = load_bin_vec<uint32_t>(base + "bf16_b.bin");
  auto exp_out  = load_bin_vec<uint32_t>(base + "bf16_mul_out.bin");
  assert(fp_a.size() == bf_b_u32.size() && fp_a.size() == exp_out.size());

  Vairtllm_fp32_bf16_mul_1dsp dut;
  dut.i_clk      = 0;
  dut.i_op_valid = 0;
  dut.i_fp32_val = 0;
  dut.i_bf16_val = 0;
  dut.eval();

  auto tick = [&]() {
    dut.i_clk = 1;
    dut.eval();
    dut.i_clk = 0;
    dut.eval();
  };

  for (int i = 0; i < 6; ++i) tick();

  Fp32Checker chk("airtllm_fp32_bf16_mul_1dsp");
  std::deque<std::pair<size_t, uint32_t>> expected_q;
  std::mt19937 rng(0xC0DE0003U);

  uint64_t cyc = 0;
  for (int pass = 0; pass < 2; ++pass) {
    size_t issued = 0;
    int drain = 0;
    while (issued < fp_a.size() || !expected_q.empty() || drain < 6) {
      bool send = false;
      if (issued < fp_a.size()) {
        send = (pass == 0) ? true : ((rng() % 3U) != 0U);
      }
      if (send) {
        dut.i_op_valid = 1;
        dut.i_fp32_val = fp_a[issued];
        dut.i_bf16_val = static_cast<uint16_t>(bf_b_u32[issued] & 0xFFFFU);
        expected_q.push_back({issued, exp_out[issued]});
        ++issued;
      } else {
        dut.i_op_valid = 0;
        dut.i_fp32_val = 0xDEADBEEFU;
        dut.i_bf16_val = 0xBEEFU;
        if (issued == fp_a.size() && expected_q.empty()) ++drain;
      }

      tick();
      ++cyc;

      if (dut.o_prod_valid_q) {
        if (expected_q.empty()) {
          std::fprintf(stderr, "[FAIL][fp32_bf16_mul_1dsp] Spurious o_prod_valid_q at cyc=%llu\n",
                       static_cast<unsigned long long>(cyc));
          return 1;
        }
        auto [idx, exp] = expected_q.front();
        expected_q.pop_front();
        char ctx[96];
        std::snprintf(ctx, sizeof(ctx), "(pass=%d fp32=0x%08x bf16=0x%04x)",
                      pass, fp_a[idx], static_cast<unsigned>(bf_b_u32[idx] & 0xFFFFU));
        chk.check(idx, dut.o_prod_fp32_q, exp, ctx);
      }
    }
  }

  dut.i_op_valid = 0;
  for (int i = 0; i < 6; ++i) tick();
  dut.i_op_valid = 1;
  dut.i_fp32_val = 0x3FC00000U; // 1.5
  dut.i_bf16_val = 0x4080U;     // 4.0
  int lat = -1;
  for (int step = 1; step <= 8; ++step) {
    tick();
    dut.i_op_valid = 0;
    if (dut.o_prod_valid_q) {
      lat = step;
      chk.check(999999ULL, dut.o_prod_fp32_q, 0x40C00000U, "(lat_check 1.5*4=6)");
      break;
    }
  }
  std::printf("[INFO][airtllm_fp32_bf16_mul_1dsp] measured_latency=%d cyc (spec 2)\n", lat);
  chk.summary();
  if (!chk.passed() || (lat != 2 && lat != 3)) return 1;
  return 0;
}
