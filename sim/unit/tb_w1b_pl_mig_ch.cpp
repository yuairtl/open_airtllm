#include "Vairtllm_pl_mig_ch.h"
#include "verilated.h"
#include "../common/axi4_mem_bfm.hpp"

using namespace airtllm_sim;

static void connect_mig_to_dut(Vairtllm_pl_mig_ch& dut, const PlMigAxi4Model& mig) {
  dut.m_axi_mig_awready = mig.awready;
  dut.m_axi_mig_wready  = mig.wready;
  dut.m_axi_mig_bid     = mig.bid;
  dut.m_axi_mig_bresp   = mig.bresp;
  dut.m_axi_mig_bvalid  = mig.bvalid;
  dut.m_axi_mig_arready = mig.arready;
  dut.m_axi_mig_rid     = mig.rid;
  dut.m_axi_mig_rresp   = mig.rresp;
  dut.m_axi_mig_rlast   = mig.rlast;
  dut.m_axi_mig_rvalid  = mig.rvalid;
  for (int i = 0; i < 16; ++i) dut.m_axi_mig_rdata[i] = mig.rdata[i];
}

int main(int argc, char** argv) {
  Verilated::commandArgs(argc, argv);

  Vairtllm_pl_mig_ch dut;
  PlMigConfig mcfg;
  mcfg.name = "MIG0";
  mcfg.realistic_bw = true;
  mcfg.random_stall = false;
  PlMigAxi4Model mig(mcfg);
  mig.record_txns = true;

  dut.i_clk          = 0;
  dut.i_rst_n        = 0;
  dut.i_sw_soft_rst  = 0;
  dut.i_rd_req_valid = 0;
  wide_zero(dut.i_rd_req_pkt, 3);
  dut.i_rd_ret_ready = 1;
  dut.i_wr_valid     = 0;
  dut.i_wr_addr      = 0;
  dut.i_wr_len       = 0;
  wide_zero(dut.i_wr_data, 16);
  dut.i_wr_last      = 0;
  dut.i_wr_is_boot   = 0;
  connect_mig_to_dut(dut, mig);
  dut.eval();

  uint64_t cyc = 0;
  auto step_cycle = [&]() {
    dut.eval();
    uint32_t wwords[16];
    for (int i = 0; i < 16; ++i) wwords[i] = dut.m_axi_mig_wdata[i];
    mig.eval_posedge(
        dut.m_axi_mig_awvalid, dut.m_axi_mig_awid, dut.m_axi_mig_awaddr,
        dut.m_axi_mig_awlen, dut.m_axi_mig_awsize, dut.m_axi_mig_awburst, dut.m_axi_mig_awcache,
        dut.m_axi_mig_wvalid, wwords, dut.m_axi_mig_wstrb, dut.m_axi_mig_wlast,
        dut.m_axi_mig_bready,
        dut.m_axi_mig_arvalid, dut.m_axi_mig_arid, dut.m_axi_mig_araddr,
        dut.m_axi_mig_arlen, dut.m_axi_mig_arsize, dut.m_axi_mig_arburst, dut.m_axi_mig_arcache,
        dut.m_axi_mig_rready);

    dut.i_clk = 1;
    dut.eval();
    dut.i_clk = 0;
    connect_mig_to_dut(dut, mig);
    dut.eval();
    ++cyc;
  };

  for (int i = 0; i < 8; ++i) step_cycle();
  dut.i_rst_n = 1;
  for (int i = 0; i < 4; ++i) step_cycle();

  std::mt19937 rng(0x1B012026U);
  auto make_pattern_beat = [](uint64_t linear_addr, uint32_t tag) {
    std::array<uint8_t, 64> b{};
    for (int w = 0; w < 16; ++w) {
      uint32_t v = static_cast<uint32_t>((linear_addr >> 6) * 16 + w) ^ (tag * 0x9E3779B9U);
      std::memcpy(b.data() + w * 4, &v, 4);
    }
    return b;
  };

  auto issue_read_and_check = [&](uint64_t linear_base, uint16_t num_beats, uint32_t tag,
                                  bool rand_bp, const char* test_name) -> bool {
    MemReq96 req;
    req.base_addr = linear_base;
    req.num_beats = num_beats;
    req.dest_tag = MEM_TAG_WBUF;
    req.req_id = static_cast<uint16_t>(tag & 0xFFFFU);
    auto pk = req.pack();
    for (int i = 0; i < 3; ++i) dut.i_rd_req_pkt[i] = pk[i];
    dut.i_rd_req_valid = 1;

    uint32_t got_beats = 0;
    uint32_t mismatches = 0;
    uint64_t start_c = cyc;
    while (got_beats < num_beats && (cyc - start_c) < 50000ULL) {
      dut.i_rd_ret_ready = (!rand_bp || ((rng() % 3U) != 0U)) ? 1 : 0;
      dut.eval();
      bool req_acc = dut.i_rd_req_valid && dut.o_rd_req_ready;
      bool ret_hs  = dut.o_rd_ret_valid && dut.i_rd_ret_ready;
      std::array<uint8_t, 64> rx_bytes{};
      uint8_t rx_last = dut.o_rd_ret_last;
      if (ret_hs) wide_to_bytes(dut.o_rd_ret_data, 16, rx_bytes.data());

      step_cycle();
      if (req_acc) dut.i_rd_req_valid = 0;
      if (ret_hs) {
        auto exp = make_pattern_beat(linear_base + static_cast<uint64_t>(got_beats) * 64ULL, tag);
        if (rx_bytes != exp) {
          if (++mismatches <= 8) {
            std::fprintf(stderr, "[FAIL][%s] beat=%u data mismatch at linear=0x%llx\n",
                         test_name, got_beats,
                         static_cast<unsigned long long>(linear_base + static_cast<uint64_t>(got_beats) * 64ULL));
          }
        }
        bool exp_last = (got_beats + 1 == num_beats);
        if (static_cast<bool>(rx_last) != exp_last) {
          std::fprintf(stderr, "[FAIL][%s] beat=%u tlast mismatch exp=%d got=%d\n",
                       test_name, got_beats, exp_last ? 1 : 0, rx_last);
          ++mismatches;
        }
        ++got_beats;
      }
    }
    dut.i_rd_req_valid = 0;
    dut.i_rd_ret_ready = 1;
    if (got_beats != num_beats || mismatches > 0) {
      std::fprintf(stderr, "[FAIL][%s] got=%u/%u mismatches=%u\n", test_name, got_beats, num_beats, mismatches);
      return false;
    }
    return true;
  };

  auto issue_write_and_wait = [&](uint64_t linear_base, uint16_t num_beats, uint32_t tag,
                                  bool is_boot, bool expect_err, const char* test_name) -> bool {
    uint32_t sent = 0;
    bool saw_done = false;
    bool saw_err  = false;
    uint64_t start_c = cyc;
    size_t txn_start = mig.txns.size();

    while ((!saw_done || sent < num_beats) && (cyc - start_c) < 50000ULL) {
      if (sent < num_beats) {
        auto pat = make_pattern_beat(linear_base + static_cast<uint64_t>(sent) * 64ULL, tag);
        dut.i_wr_valid   = 1;
        dut.i_wr_addr    = linear_base;
        dut.i_wr_len     = num_beats;
        dut.i_wr_is_boot = is_boot ? 1 : 0;
        dut.i_wr_last    = (sent + 1 == num_beats) ? 1 : 0;
        wide_from_bytes(dut.i_wr_data, 16, pat.data());
      } else {
        dut.i_wr_valid = 0;
        dut.i_wr_last  = 0;
      }
      dut.eval();
      bool wr_hs = dut.i_wr_valid && dut.o_wr_ready;
      uint8_t evt = dut.o_wr_done_evt;
      if (evt & 1U) saw_done = true;
      if (evt & 2U) saw_err  = true;

      step_cycle();
      if (wr_hs) ++sent;
    }
    dut.i_wr_valid = 0;
    dut.i_wr_last = 0;

    // Verify Scheme A AWLEN <= 15
    if (is_boot) {
      for (size_t i = txn_start; i < mig.txns.size(); ++i) {
        if (mig.txns[i].is_write && mig.txns[i].len > 15U) {
          std::fprintf(stderr, "[FAIL][%s] Scheme A boot AWLEN=%u > 15!\n", test_name, mig.txns[i].len);
          return false;
        }
      }
    }
    if (!saw_done || (saw_err != expect_err)) {
      std::fprintf(stderr, "[FAIL][%s] saw_done=%d saw_err=%d expect_err=%d\n",
                   test_name, saw_done ? 1 : 0, saw_err ? 1 : 0, expect_err ? 1 : 0);
      return false;
    }
    // Check physical memory written with addr[15]<->addr[12] bank swap!
    if (!expect_err) {
      for (uint16_t b = 0; b < num_beats; ++b) {
        uint64_t lin = linear_base + static_cast<uint64_t>(b) * 64ULL;
        std::array<uint8_t, 64> got{};
        mig.mem.read_pl_mig_linear(lin, got.data(), 64);
        auto exp = make_pattern_beat(lin, tag);
        if (got != exp) {
          std::fprintf(stderr, "[FAIL][%s] bank-swapped DDR backing mismatch at beat=%u lin=0x%llx\n",
                       test_name, b, static_cast<unsigned long long>(lin));
          return false;
        }
      }
    }
    return true;
  };

  bool ok = true;

  // Test 1: 4 KiB Cross-Boundary Read + Bank Swap + Random Backpressure
  {
    const uint64_t base = 0x00010F40ULL; // 3 beats before 4 KiB boundary (0x11000)
    const uint16_t nbeats = 135;         // Crosses 3 x 4 KiB boundaries & swaps bit[15]<->bit[12]
    for (uint16_t b = 0; b < nbeats; ++b) {
      auto pat = make_pattern_beat(base + static_cast<uint64_t>(b) * 64ULL, 1U);
      mig.mem.write_pl_mig_linear(base + static_cast<uint64_t>(b) * 64ULL, pat.data(), 64);
    }
    size_t t0 = mig.txns.size();
    ok &= issue_read_and_check(base, nbeats, 1U, true, "T1_4KB_Split_BankSwap_RandBP");
    // Verify first AR address was bank-swapped!
    bool found_swap = false;
    for (size_t i = t0; i < mig.txns.size(); ++i) {
      if (!mig.txns[i].is_write && mig.txns[i].addr == pl_mig_bank_swap(base)) {
        found_swap = true;
        break;
      }
    }
    if (!found_swap) {
      std::fprintf(stderr, "[FAIL][T1] First AR addr did not match pl_mig_bank_swap(0x%llx)=0x%llx\n",
                   static_cast<unsigned long long>(base), static_cast<unsigned long long>(pl_mig_bank_swap(base)));
      ok = false;
    }
  }

  // Test 2: Scheme A Boot Writes with Random Tail Lengths (1, 7, 15, 16, 17, 33, 64, 129)
  {
    const uint16_t lens[] = {1, 7, 15, 16, 17, 33, 64, 129};
    uint64_t addr = 0x00100FC0ULL; // Unaligned near 4 KiB boundary!
    for (size_t i = 0; i < sizeof(lens) / sizeof(lens[0]); ++i) {
      ok &= issue_write_and_wait(addr, lens[i], static_cast<uint32_t>(10 + i), true, false, "T2_SchemeA_Tail");
      ok &= issue_read_and_check(addr, lens[i], static_cast<uint32_t>(10 + i), false, "T2_SchemeA_Readback");
      addr += static_cast<uint64_t>(lens[i] + 3) * 64ULL;
    }
  }

  // Test 3: RAW CAM Hazard Stress — back-to-back Write followed immediately by Read to SAME 4 KiB page!
  {
    const uint64_t haz_addr = 0x00204000ULL;
    const uint16_t nbeats = 16;
    // Pre-fill OLD data (tag 0xAA)
    for (uint16_t b = 0; b < nbeats; ++b) {
      auto old_p = make_pattern_beat(haz_addr + static_cast<uint64_t>(b) * 64ULL, 0xAAU);
      mig.mem.write_pl_mig_linear(haz_addr + static_cast<uint64_t>(b) * 64ULL, old_p.data(), 64);
    }
    // Issue write (tag 0xBB) AND immediately assert read request on beat 1 before BVALID!
    uint32_t w_sent = 0;
    uint32_t r_got = 0;
    bool rd_issued = false;
    bool wr_done = false;
    uint32_t haz_mismatches = 0;
    uint64_t t0 = cyc;
    while ((r_got < nbeats || !wr_done) && (cyc - t0) < 20000ULL) {
      if (w_sent < nbeats) {
        auto new_p = make_pattern_beat(haz_addr + static_cast<uint64_t>(w_sent) * 64ULL, 0xBBU);
        dut.i_wr_valid = 1;
        dut.i_wr_addr = haz_addr;
        dut.i_wr_len = nbeats;
        dut.i_wr_is_boot = 0;
        dut.i_wr_last = (w_sent + 1 == nbeats) ? 1 : 0;
        wide_from_bytes(dut.i_wr_data, 16, new_p.data());
      } else {
        dut.i_wr_valid = 0;
        dut.i_wr_last = 0;
      }
      if (!rd_issued && w_sent >= 1) {
        MemReq96 req;
        req.base_addr = haz_addr;
        req.num_beats = nbeats;
        req.dest_tag = MEM_TAG_FA2_KV;
        auto pk = req.pack();
        for (int i = 0; i < 3; ++i) dut.i_rd_req_pkt[i] = pk[i];
        dut.i_rd_req_valid = 1;
      }
      dut.i_rd_ret_ready = 1;
      dut.eval();
      bool whs = dut.i_wr_valid && dut.o_wr_ready;
      bool rreq_hs = dut.i_rd_req_valid && dut.o_rd_req_ready;
      bool rret_hs = dut.o_rd_ret_valid && dut.i_rd_ret_ready;
      std::array<uint8_t, 64> rx{};
      if (rret_hs) wide_to_bytes(dut.o_rd_ret_data, 16, rx.data());
      if (dut.o_wr_done_evt & 1U) wr_done = true;

      step_cycle();
      if (whs) ++w_sent;
      if (rreq_hs) { dut.i_rd_req_valid = 0; rd_issued = true; }
      if (rret_hs) {
        auto exp_new = make_pattern_beat(haz_addr + static_cast<uint64_t>(r_got) * 64ULL, 0xBBU);
        if (rx != exp_new) ++haz_mismatches;
        ++r_got;
      }
    }
    if (r_got != nbeats || haz_mismatches != 0) {
      std::fprintf(stderr, "[FAIL][T3_RAW_CAM] Read bypassed uncommitted write! r_got=%u/%u mismatches=%u\n",
                   r_got, nbeats, haz_mismatches);
      ok = false;
    } else {
      std::printf("[PASS][T3_RAW_CAM] Read properly waited for write retirement (0 stale beats)\n");
    }
  }

  // Test 4: Sustained 16-OS Bandwidth Benchmark @ 300.12 MHz (target ~18.0 GB/s)
  {
    const uint64_t bw_base = 0x01000000ULL;
    const uint32_t total_beats = 4096; // 256 KiB sequential stream
    const uint16_t chunk = 256;
    for (uint32_t b = 0; b < total_beats; ++b) {
      auto p = make_pattern_beat(bw_base + static_cast<uint64_t>(b) * 64ULL, 0x55U);
      mig.mem.write_pl_mig_linear(bw_base + static_cast<uint64_t>(b) * 64ULL, p.data(), 64);
    }
    mig.record_txns = false;
    uint64_t b0 = mig.total_rd_beats;
    uint64_t c0 = cyc;
    uint32_t req_sent = 0;
    uint32_t got = 0;
    const uint32_t n_reqs = total_beats / chunk;
    while (got < total_beats && (cyc - c0) < 50000ULL) {
      if (req_sent < n_reqs) {
        MemReq96 req;
        req.base_addr = bw_base + static_cast<uint64_t>(req_sent) * chunk * 64ULL;
        req.num_beats = chunk;
        req.dest_tag = MEM_TAG_WBUF;
        auto pk = req.pack();
        for (int i = 0; i < 3; ++i) dut.i_rd_req_pkt[i] = pk[i];
        dut.i_rd_req_valid = 1;
      } else {
        dut.i_rd_req_valid = 0;
      }
      dut.i_rd_ret_ready = 1;
      dut.eval();
      bool req_hs = dut.i_rd_req_valid && dut.o_rd_req_ready;
      bool ret_hs = dut.o_rd_ret_valid && dut.i_rd_ret_ready;
      step_cycle();
      if (req_hs) ++req_sent;
      if (ret_hs) ++got;
    }
    uint64_t dt = cyc - c0;
    uint64_t db = mig.total_rd_beats - b0;
    double gbps = (static_cast<double>(db) * 64.0) / ((static_cast<double>(dt) / (300.12e6)) * 1e9);
    // Under real DDR4 physics (18.0 GB/s shared bucket minus ~4.5% tRFC + ~3% sequential row-miss),
    // sustained sequential streaming achieves ~16.4-16.9 GB/s (gate >= 15.5 GB/s).
    std::printf("[PERF][pl_mig_ch] 256 KiB stream: %llu beats in %llu cyc -> %.2f GB/s (max_rd_os=%u, avg_lat=%.1f cyc, ref=%llu rowm=%llu)\n",
                static_cast<unsigned long long>(db),
                static_cast<unsigned long long>(dt),
                gbps, mig.max_observed_rd_os, mig.avg_rd_lat(),
                static_cast<unsigned long long>(mig.total_refresh_evts),
                static_cast<unsigned long long>(mig.total_row_conflicts));
    if (got != total_beats || gbps < 15.5) {
      std::fprintf(stderr, "[FAIL][T4_BW] Sustained BW %.2f GB/s < 15.5 GB/s or incomplete (%u/%u)\n",
                   gbps, got, total_beats);
      ok = false;
    }
  }

  // Test 5: BRESP Error Injection + Soft Reset Recovery
  {
    mig.inject_next_bresp_err = true;
    ok &= issue_write_and_wait(0x00300000ULL, 8, 0xEEU, false, true, "T5_BRESP_Err");
    dut.i_sw_soft_rst = 1;
    step_cycle();
    step_cycle();
    dut.i_sw_soft_rst = 0;
    step_cycle();
    ok &= issue_write_and_wait(0x00300000ULL, 8, 0xFFU, false, false, "T5_PostSoftRst_Recovery");
  }

  if (mig.protocol_errors > 0) {
    std::fprintf(stderr, "[FAIL][pl_mig_ch] AXI4 protocol errors = %llu\n",
                 static_cast<unsigned long long>(mig.protocol_errors));
    ok = false;
  }

  std::printf("[%s][airtllm_pl_mig_ch] protocol_errors=%llu total_rd_beats=%llu total_wr_beats=%llu\n",
              ok ? "PASS" : "FAIL",
              static_cast<unsigned long long>(mig.protocol_errors),
              static_cast<unsigned long long>(mig.total_rd_beats),
              static_cast<unsigned long long>(mig.total_wr_beats));
  return ok ? 0 : 1;
}
