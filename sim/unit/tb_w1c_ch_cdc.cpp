#include "Vairtllm_ch_cdc.h"
#include "verilated.h"
#include "../common/airtllm_sim_common.hpp"

using namespace airtllm_sim;

struct Beat133 {
  std::array<uint32_t, 4> data{};
  uint8_t user = 0;
  uint8_t last = 0;
};

struct Beat129 {
  std::array<uint32_t, 4> data{};
  uint8_t last = 0;
};

struct Beat65 {
  uint64_t data = 0;
  uint8_t  last = 0;
};

static bool run_cdc_stress(uint64_t hp_period_ps, uint64_t mig_period_ps, uint64_t phase_ps, const char* tag) {
  Vairtllm_ch_cdc dut;
  MultiClkScheduler sched;
  size_t id_hp  = sched.add_clock("clk_hp",  hp_period_ps, 0ULL);
  size_t id_mig = sched.add_clock("clk_mig", mig_period_ps, phase_ps);

  dut.i_clk_hp = 0; dut.i_rst_hp_n = 0;
  dut.i_clk_mig = 0; dut.i_rst_mig_n = 0;
  dut.s_axis_cmd_hp_tvalid = 0; dut.s_axis_cmd_hp_tlast = 0; wide_zero(dut.s_axis_cmd_hp_tdata, 4);
  dut.m_axis_evt_hp_tready = 1;
  dut.s_axis_act_hp_tvalid = 0; dut.s_axis_act_hp_tuser = 0; dut.s_axis_act_hp_tlast = 0; wide_zero(dut.s_axis_act_hp_tdata, 4);
  dut.m_axis_res_hp_tready = 1;
  dut.m_axis_cmd_mig_tready = 1;
  dut.s_axis_evt_mig_tvalid = 0; dut.s_axis_evt_mig_tlast = 0; dut.s_axis_evt_mig_tdata = 0;
  dut.m_axis_act_mig_tready = 1;
  dut.s_axis_res_mig_tvalid = 0; dut.s_axis_res_mig_tuser = 0; dut.s_axis_res_mig_tlast = 0; wide_zero(dut.s_axis_res_mig_tdata, 4);
  dut.eval();

  // Hold both domains in reset for 16 cycles
  while (sched.clks[id_hp].cycles < 16 || sched.clks[id_mig].cycles < 16) {
    sched.step_next_edge();
    dut.i_clk_hp  = sched.clks[id_hp].level;
    dut.i_clk_mig = sched.clks[id_mig].level;
    dut.eval();
  }
  dut.i_rst_hp_n  = 1;
  dut.i_rst_mig_n = 1;
  for (int i = 0; i < 32; ++i) {
    sched.step_next_edge();
    dut.i_clk_hp  = sched.clks[id_hp].level;
    dut.i_clk_mig = sched.clks[id_mig].level;
    dut.eval();
  }

  std::mt19937 rng(0xCDC01234U ^ static_cast<uint32_t>(hp_period_ps));
  const size_t N_ACT = 12000;
  const size_t N_RES = 12000;
  const size_t N_CMD = 2000; // 500 x 4-beat commands
  const size_t N_EVT = 1500; // 500 x 3-beat events

  std::deque<Beat133> act_tx, act_exp, res_tx, res_exp;
  std::deque<Beat129> cmd_tx, cmd_exp;
  std::deque<Beat65>  evt_tx, evt_exp;

  for (size_t i = 0; i < N_ACT; ++i) {
    Beat133 b;
    for (int w = 0; w < 4; ++w) b.data[w] = rng();
    b.user = static_cast<uint8_t>(rng() & 0xFU);
    b.last = static_cast<uint8_t>(((i % 64) == 63) || (i + 1 == N_ACT));
    act_tx.push_back(b);
  }
  for (size_t i = 0; i < N_RES; ++i) {
    Beat133 b;
    for (int w = 0; w < 4; ++w) b.data[w] = rng();
    b.user = static_cast<uint8_t>(rng() & 0xFU);
    b.last = static_cast<uint8_t>(((i % 32) == 31) || (i + 1 == N_RES));
    res_tx.push_back(b);
  }
  for (size_t i = 0; i < N_CMD; ++i) {
    Beat129 b;
    for (int w = 0; w < 4; ++w) b.data[w] = rng();
    b.last = static_cast<uint8_t>((i % 4) == 3);
    cmd_tx.push_back(b);
  }
  for (size_t i = 0; i < N_EVT; ++i) {
    Beat65 b;
    b.data = (static_cast<uint64_t>(rng()) << 32) | rng();
    b.last = static_cast<uint8_t>((i % 3) == 2);
    evt_tx.push_back(b);
  }

  uint64_t errors = 0;
  size_t act_rx = 0, res_rx = 0, cmd_rx = 0, evt_rx = 0;
  uint64_t max_edges = 600000ULL;
  uint64_t edges = 0;

  // Track AXI-Stream valid stability while !ready
  bool hold_act = false, hold_cmd = false, hold_res = false, hold_evt = false;

  while ((act_rx < N_ACT || res_rx < N_RES || cmd_rx < N_CMD || evt_rx < N_EVT) && edges < max_edges) {
    sched.step_next_edge();
    ++edges;
    bool hp_rise  = sched.clks[id_hp].rose;
    bool mig_rise = sched.clks[id_mig].rose;

    // Sample pre-posedge handshakes in each rising domain
    bool act_tx_hs = hp_rise  && dut.s_axis_act_hp_tvalid && dut.s_axis_act_hp_tready;
    bool cmd_tx_hs = hp_rise  && dut.s_axis_cmd_hp_tvalid && dut.s_axis_cmd_hp_tready;
    bool res_rx_hs = hp_rise  && dut.m_axis_res_hp_tvalid && dut.m_axis_res_hp_tready;
    bool evt_rx_hs = hp_rise  && dut.m_axis_evt_hp_tvalid && dut.m_axis_evt_hp_tready;

    bool res_tx_hs = mig_rise && dut.s_axis_res_mig_tvalid && dut.s_axis_res_mig_tready;
    bool evt_tx_hs = mig_rise && dut.s_axis_evt_mig_tvalid && dut.s_axis_evt_mig_tready;
    bool act_rx_hs = mig_rise && dut.m_axis_act_mig_tvalid && dut.m_axis_act_mig_tready;
    bool cmd_rx_hs = mig_rise && dut.m_axis_cmd_mig_tvalid && dut.m_axis_cmd_mig_tready;

    // Capture received data BEFORE clock toggles
    Beat133 got_act{}, got_res{};
    Beat129 got_cmd{};
    Beat65  got_evt{};
    if (act_rx_hs) {
      for (int w = 0; w < 4; ++w) got_act.data[w] = dut.m_axis_act_mig_tdata[w];
      got_act.user = dut.m_axis_act_mig_tuser;
      got_act.last = dut.m_axis_act_mig_tlast;
    }
    if (res_rx_hs) {
      for (int w = 0; w < 4; ++w) got_res.data[w] = dut.m_axis_res_hp_tdata[w];
      got_res.user = dut.m_axis_res_hp_tuser;
      got_res.last = dut.m_axis_res_hp_tlast;
    }
    if (cmd_rx_hs) {
      for (int w = 0; w < 4; ++w) got_cmd.data[w] = dut.m_axis_cmd_mig_tdata[w];
      got_cmd.last = dut.m_axis_cmd_mig_tlast;
    }
    if (evt_rx_hs) {
      got_evt.data = dut.m_axis_evt_hp_tdata;
      got_evt.last = dut.m_axis_evt_hp_tlast;
    }

    // Apply clock transition
    dut.i_clk_hp  = sched.clks[id_hp].level;
    dut.i_clk_mig = sched.clks[id_mig].level;
    dut.eval();

    // Update queues & check RX data
    if (act_tx_hs) { act_exp.push_back(act_tx.front()); act_tx.pop_front(); hold_act = false; }
    if (cmd_tx_hs) { cmd_exp.push_back(cmd_tx.front()); cmd_tx.pop_front(); hold_cmd = false; }
    if (res_tx_hs) { res_exp.push_back(res_tx.front()); res_tx.pop_front(); hold_res = false; }
    if (evt_tx_hs) { evt_exp.push_back(evt_tx.front()); evt_tx.pop_front(); hold_evt = false; }

    if (act_rx_hs) {
      if (act_exp.empty()) { ++errors; }
      else {
        auto e = act_exp.front(); act_exp.pop_front();
        if (got_act.data != e.data || got_act.user != e.user || got_act.last != e.last) {
          if (++errors <= 10) std::fprintf(stderr, "[FAIL][%s][ACT] mismatch at idx=%zu\n", tag, act_rx);
        }
      }
      ++act_rx;
    }
    if (res_rx_hs) {
      if (res_exp.empty()) { ++errors; }
      else {
        auto e = res_exp.front(); res_exp.pop_front();
        if (got_res.data != e.data || got_res.user != e.user || got_res.last != e.last) {
          if (++errors <= 10) std::fprintf(stderr, "[FAIL][%s][RES] mismatch at idx=%zu\n", tag, res_rx);
        }
      }
      ++res_rx;
    }
    if (cmd_rx_hs) {
      if (cmd_exp.empty()) { ++errors; }
      else {
        auto e = cmd_exp.front(); cmd_exp.pop_front();
        if (got_cmd.data != e.data || got_cmd.last != e.last) {
          if (++errors <= 10) std::fprintf(stderr, "[FAIL][%s][CMD] mismatch at idx=%zu\n", tag, cmd_rx);
        }
      }
      ++cmd_rx;
    }
    if (evt_rx_hs) {
      if (evt_exp.empty()) { ++errors; }
      else {
        auto e = evt_exp.front(); evt_exp.pop_front();
        if (got_evt.data != e.data || got_evt.last != e.last) {
          if (++errors <= 10) std::fprintf(stderr, "[FAIL][%s][EVT] mismatch at idx=%zu\n", tag, evt_rx);
        }
      }
      ++evt_rx;
    }

    // Drive new stimuli on falling edge of respective clock
    if (sched.clks[id_hp].fell) {
      // Vary backpressure regime by phase of test (full-speed, random 50%, bursty stall)
      bool burst_stall = ((sched.clks[id_hp].cycles / 400) % 5) == 3;
      dut.m_axis_res_hp_tready = burst_stall ? 0 : (((rng() % 10U) < 7U) ? 1 : 0);
      dut.m_axis_evt_hp_tready = ((rng() % 4U) != 0U) ? 1 : 0;

      if (!hold_act) {
        if (!act_tx.empty() && ((rng() % 10U) < 8U)) {
          dut.s_axis_act_hp_tvalid = 1;
          for (int w = 0; w < 4; ++w) dut.s_axis_act_hp_tdata[w] = act_tx.front().data[w];
          dut.s_axis_act_hp_tuser = act_tx.front().user;
          dut.s_axis_act_hp_tlast = act_tx.front().last;
          hold_act = true;
        } else {
          dut.s_axis_act_hp_tvalid = 0;
        }
      }
      if (!hold_cmd) {
        if (!cmd_tx.empty() && ((rng() % 5U) != 0U)) {
          dut.s_axis_cmd_hp_tvalid = 1;
          for (int w = 0; w < 4; ++w) dut.s_axis_cmd_hp_tdata[w] = cmd_tx.front().data[w];
          dut.s_axis_cmd_hp_tlast = cmd_tx.front().last;
          hold_cmd = true;
        } else {
          dut.s_axis_cmd_hp_tvalid = 0;
        }
      }
      dut.eval();
    }

    if (sched.clks[id_mig].fell) {
      bool burst_stall = ((sched.clks[id_mig].cycles / 350) % 5) == 2;
      dut.m_axis_act_mig_tready = burst_stall ? 0 : (((rng() % 10U) < 7U) ? 1 : 0);
      dut.m_axis_cmd_mig_tready = ((rng() % 4U) != 0U) ? 1 : 0;

      if (!hold_res) {
        if (!res_tx.empty() && ((rng() % 10U) < 8U)) {
          dut.s_axis_res_mig_tvalid = 1;
          for (int w = 0; w < 4; ++w) dut.s_axis_res_mig_tdata[w] = res_tx.front().data[w];
          dut.s_axis_res_mig_tuser = res_tx.front().user;
          dut.s_axis_res_mig_tlast = res_tx.front().last;
          hold_res = true;
        } else {
          dut.s_axis_res_mig_tvalid = 0;
        }
      }
      if (!hold_evt) {
        if (!evt_tx.empty() && ((rng() % 5U) != 0U)) {
          dut.s_axis_evt_mig_tvalid = 1;
          dut.s_axis_evt_mig_tdata = evt_tx.front().data;
          dut.s_axis_evt_mig_tlast = evt_tx.front().last;
          hold_evt = true;
        } else {
          dut.s_axis_evt_mig_tvalid = 0;
        }
      }
      dut.eval();
    }
  }

  bool pass = (errors == 0) && (act_rx == N_ACT) && (res_rx == N_RES) &&
              (cmd_rx == N_CMD) && (evt_rx == N_EVT);
  std::printf("[%s][airtllm_ch_cdc:%s] act=%zu/%zu res=%zu/%zu cmd=%zu/%zu evt=%zu/%zu errors=%llu (hp_cyc=%llu mig_cyc=%llu)\n",
              pass ? "PASS" : "FAIL", tag,
              act_rx, N_ACT, res_rx, N_RES, cmd_rx, N_CMD, evt_rx, N_EVT,
              static_cast<unsigned long long>(errors),
              static_cast<unsigned long long>(sched.clks[id_hp].cycles),
              static_cast<unsigned long long>(sched.clks[id_mig].cycles));
  return pass;
}

int main(int argc, char** argv) {
  Verilated::commandArgs(argc, argv);
  bool ok = true;
  ok &= run_cdc_stress(CLK_HP_250M_PS, CLK_MIG_PERIOD_PS, 317ULL, "250M_vs_300.12M");
  ok &= run_cdc_stress(CLK_HP_225M_PS, CLK_MIG_PERIOD_PS, 773ULL, "225M_vs_300.12M");
  return ok ? 0 : 1;
}
