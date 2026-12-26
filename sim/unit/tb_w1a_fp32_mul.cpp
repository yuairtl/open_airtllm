#include "Vairtllm_fp32_mul_p2.h"
#include "verilated.h"
#include "../common/airtllm_sim_common.hpp"

using namespace airtllm_sim;

int main(int argc, char** argv) {
  Verilated::commandArgs(argc, argv);
  std::string vec_dir = get_vec_dir(argc, argv, "./vectors");
  std::string base = vec_dir + "/vec_fp32_ops/";

  auto mul_a   = load_bin_vec<uint32_t>(base + "add_a.bin");
  auto mul_b   = load_bin_vec<uint32_t>(base + "add_b.bin");
  auto mul_exp = load_bin_vec<uint32_t>(base + "mul_out.bin");
  assert(mul_a.size() == mul_b.size() && mul_a.size() == mul_exp.size());

  Vairtllm_fp32_mul_p2 dut;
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

  for (int i = 0; i < 6; ++i) tick();

  Fp32Checker chk("airtllm_fp32_mul_p2");
  std::deque<std::pair<size_t, uint32_t>> expected_q;
  std::mt19937 rng(0xB0B00002U);

  uint64_t cyc = 0;
  for (int pass = 0; pass < 2; ++pass) {
    size_t issued = 0;
    int drain = 0;
    while (issued < mul_a.size() || !expected_q.empty() || drain < 6) {
      bool send = false;
      if (issued < mul_a.size()) {
        send = (pass == 0) ? true : ((rng() % 3U) != 0U);
      }
      if (send) {
        dut.i_op_valid = 1;
        dut.i_op_a     = mul_a[issued];
        dut.i_op_b     = mul_b[issued];
        expected_q.push_back({issued, mul_exp[issued]});
        ++issued;
      } else {
        dut.i_op_valid = 0;
        dut.i_op_a     = 0xDEADBEEFU;
        dut.i_op_b     = 0xCAFEBABEU;
        if (issued == mul_a.size() && expected_q.empty()) ++drain;
      }

      tick();
      ++cyc;

      if (dut.o_prod_valid_q) {
        if (expected_q.empty()) {
          std::fprintf(stderr, "[FAIL][fp32_mul_p2] Spurious o_prod_valid_q at cyc=%llu\n",
                       static_cast<unsigned long long>(cyc));
          return 1;
        }
        auto [idx, exp] = expected_q.front();
        expected_q.pop_front();
        char ctx[96];
        std::snprintf(ctx, sizeof(ctx), "(pass=%d a=0x%08x b=0x%08x)", pass, mul_a[idx], mul_b[idx]);
        chk.check(idx, dut.o_prod_fp32_q, exp, ctx);
      }
    }
  }

  // Verify latency (2 cycles expected, or 3 if input isolation reg is internal)
  dut.i_op_valid = 0;
  for (int i = 0; i < 6; ++i) tick();
  dut.i_op_valid = 1;
  dut.i_op_a     = 0x40400000U; // 3.0
  dut.i_op_b     = 0x40800000U; // 4.0
  int lat = -1;
  for (int step = 1; step <= 8; ++step) {
    tick();
    dut.i_op_valid = 0;
    if (dut.o_prod_valid_q) {
      lat = step;
      chk.check(999999ULL, dut.o_prod_fp32_q, 0x41400000U, "(lat_check 3*4=12)");
      break;
    }
  }
  std::printf("[INFO][airtllm_fp32_mul_p2] measured_latency=%d cyc (spec 2)\n", lat);
  chk.summary();
  if (!chk.passed() || (lat != 2 && lat != 3)) return 1;
  return 0;
}
