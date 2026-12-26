#include "Vairtllm_hp_rst_tree.h"
#include "Vairtllm_mig_rst_sync.h"
#include "verilated.h"
#include "../common/airtllm_sim_common.hpp"

int main(int argc, char** argv) {
  Verilated::commandArgs(argc, argv);
  bool ok = true;

  // 1. Test airtllm_hp_rst_tree: Stage-1 roots release exactly 1 cycle before all 4 Stage-2 flat leaves!
  {
    Vairtllm_hp_rst_tree dut;
    dut.i_clk_hp      = 0;
    dut.i_rst_async_n = 0;
    dut.eval();

    auto tick = [&]() {
      dut.i_clk_hp = 1; dut.eval();
      dut.i_clk_hp = 0; dut.eval();
    };

    for (int c = 0; c < 10; ++c) {
      tick();
      if (dut.o_rst_hub_root_n || dut.o_rst_ch2_root_n ||
          dut.o_rst_ps_hp_n || dut.o_rst_ch2_fifo_n ||
          dut.o_rst_cdc0_hp_n || dut.o_rst_cdc1_hp_n) {
        std::fprintf(stderr, "[FAIL][hp_rst_tree] Output high while reset asserted at cyc=%d\n", c);
        ok = false;
      }
    }

    // Release async reset and record exact release cycle for every port (plus simulated Stage-2 local_rst_n_q)
    dut.i_rst_async_n = 1;
    uint8_t sim_hub_local_q = 0;
    uint8_t sim_ch2_local_q = 0;
    int rel_hub_root = -1, rel_ch2_root = -1;
    int rel_hub_s2 = -1, rel_ch2_s2 = -1;
    int rel_ps = -1, rel_fifo = -1, rel_cdc0 = -1, rel_cdc1 = -1;

    for (int c = 1; c <= 20; ++c) {
      uint8_t next_hub_s2 = dut.o_rst_hub_root_n;
      uint8_t next_ch2_s2 = dut.o_rst_ch2_root_n;
      tick();
      sim_hub_local_q = next_hub_s2;
      sim_ch2_local_q = next_ch2_s2;

      if (rel_hub_root < 0 && dut.o_rst_hub_root_n) rel_hub_root = c;
      if (rel_ch2_root < 0 && dut.o_rst_ch2_root_n) rel_ch2_root = c;
      if (rel_hub_s2   < 0 && sim_hub_local_q)      rel_hub_s2   = c;
      if (rel_ch2_s2   < 0 && sim_ch2_local_q)      rel_ch2_s2   = c;
      if (rel_ps       < 0 && dut.o_rst_ps_hp_n)    rel_ps       = c;
      if (rel_fifo     < 0 && dut.o_rst_ch2_fifo_n) rel_fifo     = c;
      if (rel_cdc0     < 0 && dut.o_rst_cdc0_hp_n)  rel_cdc0     = c;
      if (rel_cdc1     < 0 && dut.o_rst_cdc1_hp_n)  rel_cdc1     = c;
    }

    std::printf("[INFO][hp_rst_tree] release cycles: roots=(%d,%d) s2_sim=(%d,%d) flat=(ps:%d,fifo:%d,cdc0:%d,cdc1:%d)\n",
                rel_hub_root, rel_ch2_root, rel_hub_s2, rel_ch2_s2, rel_ps, rel_fifo, rel_cdc0, rel_cdc1);

    if (rel_hub_root < 3 || rel_hub_root != rel_ch2_root ||
        rel_ps != rel_hub_s2 || rel_fifo != rel_hub_s2 ||
        rel_cdc0 != rel_hub_s2 || rel_cdc1 != rel_hub_s2 ||
        rel_ch2_s2 != rel_hub_s2) {
      std::fprintf(stderr, "[FAIL][hp_rst_tree] Unequal-depth release detected!\n");
      ok = false;
    }
  }

  // 2. Test airtllm_mig_rst_sync: Stage-1 tile root releases exactly 1 cycle before Stage-2 mem/cdc leaves!
  {
    Vairtllm_mig_rst_sync dut;
    dut.i_clk_mig     = 0;
    dut.i_rst_async_n = 0;
    dut.eval();

    auto tick = [&]() {
      dut.i_clk_mig = 1; dut.eval();
      dut.i_clk_mig = 0; dut.eval();
    };

    for (int c = 0; c < 10; ++c) {
      tick();
      if (dut.o_rst_tile_root_n || dut.o_rst_mem_n || dut.o_rst_cdc_n) {
        std::fprintf(stderr, "[FAIL][mig_rst_sync] Output high while reset asserted!\n");
        ok = false;
      }
    }

    dut.i_rst_async_n = 1;
    uint8_t sim_tile_s2 = 0;
    int rel_root = -1, rel_tile_s2 = -1, rel_mem = -1, rel_cdc = -1;
    for (int c = 1; c <= 20; ++c) {
      uint8_t nxt = dut.o_rst_tile_root_n;
      tick();
      sim_tile_s2 = nxt;
      if (rel_root    < 0 && dut.o_rst_tile_root_n) rel_root    = c;
      if (rel_tile_s2 < 0 && sim_tile_s2)           rel_tile_s2 = c;
      if (rel_mem     < 0 && dut.o_rst_mem_n)       rel_mem     = c;
      if (rel_cdc     < 0 && dut.o_rst_cdc_n)       rel_cdc     = c;
    }

    std::printf("[INFO][mig_rst_sync] release cycles: root=%d s2_sim=%d flat=(mem:%d,cdc:%d)\n",
                rel_root, rel_tile_s2, rel_mem, rel_cdc);
    if (rel_root < 3 || rel_mem != rel_tile_s2 || rel_cdc != rel_tile_s2) {
      std::fprintf(stderr, "[FAIL][mig_rst_sync] Unequal-depth release detected!\n");
      ok = false;
    }
  }

  std::printf("[%s][w1c_rst_tree] equal-depth 2-stage synchronous reset check\n", ok ? "PASS" : "FAIL");
  return ok ? 0 : 1;
}
