#include "Vairtllm_fp32_add_p3.h"
#include "verilated.h"
#include "../common/airtllm_sim_common.hpp"

using namespace airtllm_sim;

int main(int argc, char** argv) {
  Verilated::commandArgs(argc, argv);
  std::string vec_dir = get_vec_dir(argc, argv, "./vectors");
  std::string base = vec_dir + "/vec_fp32_ops/";

  auto add_a   = load_bin_vec<uint32_t>(base + "add_a.bin");
  auto add_b   = load_bin_vec<uint32_t>(base + "add_b.bin");
  auto add_exp = load_bin_vec<uint32_t>(base + "add_out.bin");
  assert(add_a.size() == add_b.size() && add_a.size() == add_exp.size());

  Vairtllm_fp32_add_p3 dut;
  dut.i_clk      = 0;
  dut.i_op_valid = 0;
  dut.i_op_a     = 0;
  dut.i_op_b     = 0;
  dut.eval();

  auto tick = [&]() {
    dut.i_clk = 1;
    dut.eval();
    dut.i_clk = 0;
    dut.eval();
  };

  // Flush pipeline (reset-free 3-cycle pipe)
  for (int i = 0; i < 6; ++i) tick();

  Fp32Checker chk("airtllm_fp32_add_p3");
  std::deque<std::pair<size_t, uint32_t>> expected_q;
  std::mt19937 rng(0xA11CE001U);

  size_t issued = 0;
  uint64_t cyc = 0;
  // Pass 1: back-to-back II=1 streaming + Pass 2: random valid bubbles
  for (int pass = 0; pass < 2; ++pass) {
    issued = 0;
    int drain = 0;
    while (issued < add_a.size() || !expected_q.empty() || drain < 6) {
      bool send = false;
      if (issued < add_a.size()) {
        send = (pass == 0) ? true : ((rng() % 3U) != 0U);
      }
      if (send) {
        dut.i_op_valid = 1;
        dut.i_op_a     = add_a[issued];
        dut.i_op_b     = add_b[issued];
        expected_q.push_back({issued, add_exp[issued]});
        ++issued;
      } else {
        dut.i_op_valid = 0;
        dut.i_op_a     = 0xDEADBEEFU;
        dut.i_op_b     = 0xCAFEBABEU;
        if (issued == add_a.size() && expected_q.empty()) ++drain;
      }

      tick();
      ++cyc;

      if (dut.o_sum_valid_q) {
        if (expected_q.empty()) {
          std::fprintf(stderr, "[FAIL][fp32_add_p3] Spurious o_sum_valid_q at cyc=%llu\n",
                       static_cast<unsigned long long>(cyc));
          return 1;
        }
        auto [idx, exp] = expected_q.front();
        expected_q.pop_front();
        char ctx[96];
        std::snprintf(ctx, sizeof(ctx), "(pass=%d a=0x%08x b=0x%08x)", pass, add_a[idx], add_b[idx]);
        chk.check(idx, dut.o_sum_fp32_q, exp, ctx);
      }
    }
  }

  // Verify exact 3-cycle latency on a single pulse
  dut.i_op_valid = 0;
  for (int i = 0; i < 6; ++i) tick();
  dut.i_op_valid = 1;
  dut.i_op_a     = 0x3F800000U; // 1.0
  dut.i_op_b     = 0x40000000U; // 2.0
  int lat = -1;
  for (int step = 1; step <= 8; ++step) {
    tick();
    dut.i_op_valid = 0;
    if (dut.o_sum_valid_q) {
      lat = step;
      chk.check(999999ULL, dut.o_sum_fp32_q, 0x40400000U, "(lat_check 1+2=3)");
      break;
    }
  }
  std::printf("[INFO][airtllm_fp32_add_p3] measured_latency=%d cyc (expected 3)\n", lat);
  chk.summary();
  if (!chk.passed() || lat != 3) return 1;
  return 0;
}
