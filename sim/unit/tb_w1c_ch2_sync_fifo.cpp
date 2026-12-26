#include "Vairtllm_ch2_sync_fifo.h"
#include "verilated.h"
#include "../common/airtllm_sim_common.hpp"

using namespace airtllm_sim;

struct Beat133 {
  std::array<uint32_t, 4> data{};
  uint8_t user = 0;
  uint8_t last = 0;
};

int main(int argc, char** argv) {
  Verilated::commandArgs(argc, argv);
  Vairtllm_ch2_sync_fifo dut;
  dut.i_clk = 0; dut.i_rst_n = 0;
  dut.s_axis_act_tvalid = 0; dut.s_axis_act_tuser = 0; dut.s_axis_act_tlast = 0; wide_zero(dut.s_axis_act_tdata, 4);
  dut.m_axis_act_tready = 1;
  dut.s_axis_res_tvalid = 0; dut.s_axis_res_tuser = 0; dut.s_axis_res_tlast = 0; wide_zero(dut.s_axis_res_tdata, 4);
  dut.m_axis_res_tready = 1;
  dut.eval();

  auto tick = [&]() {
    dut.i_clk = 1; dut.eval();
    dut.i_clk = 0; dut.eval();
  };

  for (int i = 0; i < 8; ++i) tick();
  dut.i_rst_n = 1;
  for (int i = 0; i < 4; ++i) tick();

  bool ok = true;
  std::mt19937 rng(0xC2F1F000U);

  // Test 1: Depth check — verify >= 510 beats can be absorbed into act FIFO while m_axis_act_tready=0!
  {
    std::deque<Beat133> q;
    dut.m_axis_act_tready = 0;
    size_t pushed = 0;
    for (size_t i = 0; i < 520; ++i) {
      Beat133 b;
      for (int w = 0; w < 4; ++w) b.data[w] = rng();
      b.user = static_cast<uint8_t>(i & 0xFU);
      b.last = static_cast<uint8_t>(i == 511);
      dut.s_axis_act_tvalid = 1;
      for (int w = 0; w < 4; ++w) dut.s_axis_act_tdata[w] = b.data[w];
      dut.s_axis_act_tuser = b.user;
      dut.s_axis_act_tlast = b.last;
      dut.eval();
      bool hs = dut.s_axis_act_tready != 0;
      tick();
      if (hs) { q.push_back(b); ++pushed; }
      else break;
    }
    dut.s_axis_act_tvalid = 0;
    std::printf("[INFO][ch2_sync_fifo] absorbed %zu beats with tready=0 (spec 512 depth)\n", pushed);
    if (pushed < 510) {
      std::fprintf(stderr, "[FAIL][ch2_sync_fifo] Depth %zu < 510!\n", pushed);
      ok = false;
    }
    // Drain all back-to-back and verify II=1 & bit-exact
    dut.m_axis_act_tready = 1;
    size_t drained = 0;
    for (size_t c = 0; c < pushed + 20 && !q.empty(); ++c) {
      dut.eval();
      if (dut.m_axis_act_tvalid) {
        auto e = q.front(); q.pop_front();
        bool eq = (dut.m_axis_act_tuser == e.user && dut.m_axis_act_tlast == e.last);
        for (int w = 0; w < 4; ++w) eq &= (dut.m_axis_act_tdata[w] == e.data[w]);
        if (!eq) { std::fprintf(stderr, "[FAIL][ch2_sync_fifo] depth drain mismatch at %zu\n", drained); ok = false; }
        ++drained;
      }
      tick();
    }
    if (!q.empty()) { std::fprintf(stderr, "[FAIL][ch2_sync_fifo] failed to drain %zu beats!\n", q.size()); ok = false; }
  }

  // Test 2: Full-duplex 20,000-beat randomized backpressure stress (both act & res)
  {
    const size_t N = 20000;
    std::deque<Beat133> act_tx, act_exp, res_tx, res_exp;
    for (size_t i = 0; i < N; ++i) {
      Beat133 a, r;
      for (int w = 0; w < 4; ++w) { a.data[w] = rng(); r.data[w] = rng(); }
      a.user = static_cast<uint8_t>(rng() & 0xFU); a.last = static_cast<uint8_t>((i % 48) == 47);
      r.user = static_cast<uint8_t>(rng() & 0xFU); r.last = static_cast<uint8_t>((i % 32) == 31);
      act_tx.push_back(a); res_tx.push_back(r);
    }

    size_t act_rx = 0, res_rx = 0;
    uint64_t errs = 0;
    bool hold_a = false, hold_r = false;
    uint64_t cyc = 0;

    while ((act_rx < N || res_rx < N) && cyc < 150000ULL) {
      if (!hold_a) {
        if (!act_tx.empty() && ((rng() % 10U) < 8U)) {
          dut.s_axis_act_tvalid = 1;
          for (int w = 0; w < 4; ++w) dut.s_axis_act_tdata[w] = act_tx.front().data[w];
          dut.s_axis_act_tuser = act_tx.front().user;
          dut.s_axis_act_tlast = act_tx.front().last;
          hold_a = true;
        } else {
          dut.s_axis_act_tvalid = 0;
        }
      }
      if (!hold_r) {
        if (!res_tx.empty() && ((rng() % 10U) < 8U)) {
          dut.s_axis_res_tvalid = 1;
          for (int w = 0; w < 4; ++w) dut.s_axis_res_tdata[w] = res_tx.front().data[w];
          dut.s_axis_res_tuser = res_tx.front().user;
          dut.s_axis_res_tlast = res_tx.front().last;
          hold_r = true;
        } else {
          dut.s_axis_res_tvalid = 0;
        }
      }
      bool stall_a = ((cyc / 300) % 5) == 1;
      bool stall_r = ((cyc / 300) % 5) == 3;
      dut.m_axis_act_tready = stall_a ? 0 : (((rng() % 10U) < 7U) ? 1 : 0);
      dut.m_axis_res_tready = stall_r ? 0 : (((rng() % 10U) < 7U) ? 1 : 0);

      dut.eval();
      bool atx = dut.s_axis_act_tvalid && dut.s_axis_act_tready;
      bool rtx = dut.s_axis_res_tvalid && dut.s_axis_res_tready;
      bool arx = dut.m_axis_act_tvalid && dut.m_axis_act_tready;
      bool rrx = dut.m_axis_res_tvalid && dut.m_axis_res_tready;
      Beat133 ga{}, gr{};
      if (arx) { for (int w = 0; w < 4; ++w) ga.data[w] = dut.m_axis_act_tdata[w]; ga.user = dut.m_axis_act_tuser; ga.last = dut.m_axis_act_tlast; }
      if (rrx) { for (int w = 0; w < 4; ++w) gr.data[w] = dut.m_axis_res_tdata[w]; gr.user = dut.m_axis_res_tuser; gr.last = dut.m_axis_res_tlast; }

      tick();
      ++cyc;

      if (atx) { act_exp.push_back(act_tx.front()); act_tx.pop_front(); hold_a = false; }
      if (rtx) { res_exp.push_back(res_tx.front()); res_tx.pop_front(); hold_r = false; }
      if (arx) {
        if (act_exp.empty()) ++errs;
        else {
          auto e = act_exp.front(); act_exp.pop_front();
          if (ga.data != e.data || ga.user != e.user || ga.last != e.last) ++errs;
        }
        ++act_rx;
      }
      if (rrx) {
        if (res_exp.empty()) ++errs;
        else {
          auto e = res_exp.front(); res_exp.pop_front();
          if (gr.data != e.data || gr.user != e.user || gr.last != e.last) ++errs;
        }
        ++res_rx;
      }
    }

    if (errs > 0 || act_rx != N || res_rx != N) ok = false;
    std::printf("[%s][airtllm_ch2_sync_fifo] act=%zu/%zu res=%zu/%zu errs=%llu cyc=%llu\n",
                ok ? "PASS" : "FAIL", act_rx, N, res_rx, N,
                static_cast<unsigned long long>(errs), static_cast<unsigned long long>(cyc));
  }

  return ok ? 0 : 1;
}
