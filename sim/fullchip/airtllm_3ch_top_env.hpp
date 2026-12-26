#ifndef AIRTLLM_3CH_TOP_ENV_HPP
#define AIRTLLM_3CH_TOP_ENV_HPP

#include "Vairtllm_3ch_top.h"
#include "verilated.h"
#include "../common/airtllm_chip_harness.hpp"
#include "../common/airtllm_fp32_hw_ref.hpp"

namespace airtllm_sim {

// ============================================================================
// Cycle-Accurate 3-Clock-Domain Full-Chip Environment for Vairtllm_3ch_top
// - Exact ps clocks: clk_hp=250 MHz (4000 ps), clk_mig0/1=300.12 MHz (3332 ps)
// - Realistic F002 3-ch DDR4+OCM models: MIG0 (~18 GB/s), MIG1 (~18 GB/s),
//   PS 4xHP (~13.0 GB/s configurable 12.0..14.5 GB/s)
// - Zero-delta-bug BFM edge discipline per clock domain
// ============================================================================
class Airtllm3ChTopEnv {
public:
  Vairtllm_3ch_top dut;
  PlMigAxi4Model   mig0;
  PlMigAxi4Model   mig1;
  PsHp4xAxi4Model  ps_hp;
  MultiClkScheduler sched;

  size_t clk_hp_id   = 0;
  size_t clk_mig0_id = 1;
  size_t clk_mig1_id = 2;

  static uint64_t hp_mhz_to_period_ps(double mhz) {
    if (std::abs(mhz - 250.0) < 0.05) return CLK_HP_250M_PS; // 4000 ps
    if (std::abs(mhz - 225.0) < 0.05) return CLK_HP_225M_PS; // 4444 ps (225.0225 MHz)
    uint64_t p = static_cast<uint64_t>(std::llround(1.0e6 / mhz));
    if (p < 2ULL) p = 2ULL;
    return (p & ~1ULL); // even ps so 2 * half_period_ps == period_ps
  }

  explicit Airtllm3ChTopEnv(bool realistic_bw = true, double ps_agg_gbps = 13.0,
                            uint64_t hp_period_ps = CLK_HP_250M_PS,
                            bool random_stall = false)
      : mig0(make_mig_cfg("MIG0", realistic_bw, 0x11110000U, random_stall)),
        mig1(make_mig_cfg("MIG1", realistic_bw, 0x22220000U, random_stall)),
        ps_hp(make_ps_cfg(realistic_bw, ps_agg_gbps, hp_period_ps, random_stall)),
        hp_period_ps_(hp_period_ps),
        random_stall_(random_stall) {
    clk_hp_id   = sched.add_clock("clk_hp",   hp_period_ps,       0ULL);
    clk_mig0_id = sched.add_clock("clk_mig0", CLK_MIG_PERIOD_PS,  317ULL);
    clk_mig1_id = sched.add_clock("clk_mig1", CLK_MIG_PERIOD_PS,  791ULL);

    dut.i_clk_hp     = 0;
    dut.i_clk_mig0   = 0;
    dut.i_clk_mig1   = 0;
    dut.i_rst_hp_n   = 0;
    dut.i_rst_mig0_n = 0;
    dut.i_rst_mig1_n = 0;

    dut.s_axi_ctrl_awaddr  = 0;
    dut.s_axi_ctrl_awprot  = 0;
    dut.s_axi_ctrl_awvalid = 0;
    dut.s_axi_ctrl_wdata   = 0;
    dut.s_axi_ctrl_wstrb   = 0xF;
    dut.s_axi_ctrl_wvalid  = 0;
    dut.s_axi_ctrl_bready  = 0;
    dut.s_axi_ctrl_araddr  = 0;
    dut.s_axi_ctrl_arprot  = 0;
    dut.s_axi_ctrl_arvalid = 0;
    dut.s_axi_ctrl_rready  = 0;

    wire_mig0_bfm();
    wire_mig1_bfm();
    wire_ps_bfm();
    dut.eval();
  }

  void release_resets(uint64_t hold_hp_cyc = 20, uint64_t post_hp_cyc = 16) {
    dut.i_rst_hp_n = 0; dut.i_rst_mig0_n = 0; dut.i_rst_mig1_n = 0;
    dut.eval();
    step_hp_cycles(hold_hp_cyc);
    dut.i_rst_hp_n = 1; dut.i_rst_mig0_n = 1; dut.i_rst_mig1_n = 1;
    dut.eval();
    step_hp_cycles(post_hp_cyc);
  }

  // Advance simulation by one earliest clock edge across all 3 domains
  void step_edge() {
    sched.step_next_edge();

    bool hp_rose   = sched.clks[clk_hp_id].rose;
    bool mig0_rose = sched.clks[clk_mig0_id].rose;
    bool mig1_rose = sched.clks[clk_mig1_id].rose;

    // 1. Sample PRE-edge DUT master outputs into BFMs for every rising domain
    if (mig0_rose) eval_mig0_posedge();
    if (mig1_rose) eval_mig1_posedge();
    if (hp_rose)   eval_ps_posedge();

    // 2. Drive new clock levels & evaluate DUT (FFs see PRE-edge BFM slave outputs!)
    dut.i_clk_hp   = sched.clks[clk_hp_id].level;
    dut.i_clk_mig0 = sched.clks[clk_mig0_id].level;
    dut.i_clk_mig1 = sched.clks[clk_mig1_id].level;
    dut.eval();

    // 3. Propagate post-posedge registered BFM slave outputs for rising domains
    if (mig0_rose) wire_mig0_bfm();
    if (mig1_rose) wire_mig1_bfm();
    if (hp_rose)   wire_ps_bfm();
    if (mig0_rose || mig1_rose || hp_rose) dut.eval();
  }

  // Advance until clk_hp completes one full rising+falling cycle (leaves clk_hp == 0)
  void step_hp_cycle() {
    uint64_t target = sched.clks[clk_hp_id].cycles + 1;
    while (sched.clks[clk_hp_id].cycles < target || sched.clks[clk_hp_id].level != 0) {
      step_edge();
    }
  }

  void step_hp_cycles(uint64_t n) {
    for (uint64_t i = 0; i < n; ++i) step_hp_cycle();
  }

  uint64_t hp_cycles()   const { return sched.clks[clk_hp_id].cycles; }
  uint64_t mig0_cycles() const { return sched.clks[clk_mig0_id].cycles; }
  uint64_t mig1_cycles() const { return sched.clks[clk_mig1_id].cycles; }
  uint64_t now_ps()      const { return sched.now_ps; }
  double   hp_clk_mhz()  const { return 1.0e6 / static_cast<double>(hp_period_ps_); }
  bool     random_stall_enabled() const { return random_stall_; }

  // AXI-Lite CSR helpers
  void csr_write32(uint16_t addr, uint32_t data, uint8_t strb = 0xF) {
    AxiLiteCtrlMaster<Vairtllm_3ch_top, std::function<void()>> m(dut, [this]() { step_hp_cycle(); });
    m.write32(addr, data, strb);
  }

  uint32_t csr_read32(uint16_t addr) {
    AxiLiteCtrlMaster<Vairtllm_3ch_top, std::function<void()>> m(dut, [this]() { step_hp_cycle(); });
    return m.read32(addr);
  }

  void write_desc_table(const std::vector<uint32_t>& words, uint16_t start_idx = 0) {
    assert(words.size() % 8 == 0);
    size_t n = words.size() / 8;
    for (size_t i = 0; i < n; ++i) {
      uint16_t base = static_cast<uint16_t>(csr::DESC_RAM_BASE + (start_idx + i) * 32U);
      for (int w = 0; w < 8; ++w) {
        csr_write32(static_cast<uint16_t>(base + w * 4), words[i * 8 + w]);
      }
    }
  }

  // Wait for IRQ (or STATUS[0] idle / error) with bounded HP-cycle guard
  struct RunResult {
    bool     ok           = false;
    bool     timeout      = false;
    uint32_t status       = 0;
    uint32_t err_detail   = 0;
    uint64_t elapsed_ps   = 0;
    uint64_t elapsed_hp   = 0;
    uint64_t mig0_rd_b    = 0;
    uint64_t mig0_wr_b    = 0;
    uint64_t mig1_rd_b    = 0;
    uint64_t mig1_wr_b    = 0;
    uint64_t ps_rd_b      = 0;
    uint64_t ps_wr_b      = 0;
    uint32_t perf_dsp     = 0;
    uint32_t perf_dma     = 0;
    uint32_t perf_ch2w    = 0;
    uint32_t perf_nq      = 0;
  };

  void set_step_csr(uint32_t tok_id, uint16_t pos, uint16_t kv_len,
                    uint8_t batch_m = 1, bool is_prefill = false, bool use_nvfp4_lmh = false) {
    csr_write32(csr::STEP_TOK_ID, tok_id & 0x3FFFFU);
    csr_write32(csr::STEP_POS,    static_cast<uint32_t>(pos) | (static_cast<uint32_t>(kv_len) << 16));
    uint32_t sb = static_cast<uint32_t>(batch_m)
                | (is_prefill    ? (1U << 16) : 0U)
                | (use_nvfp4_lmh ? (1U << 18) : 0U);
    csr_write32(csr::STEP_BATCH, sb);
  }

  RunResult start_and_wait_irq(uint16_t desc_start, uint16_t desc_cnt, bool /*is_prefill*/ = false,
                               uint64_t max_hp_cyc = 5000000ULL, bool clear_irq_after = true) {
    uint64_t t0_ps   = now_ps();
    uint64_t c0_hp   = hp_cycles();
    uint64_t m0r0    = mig0.total_rd_beats, m0w0 = mig0.total_wr_beats;
    uint64_t m1r0    = mig1.total_rd_beats, m1w0 = mig1.total_wr_beats;
    uint64_t psr0    = ps_hp.total_rd_beats_128, psw0 = ps_hp.total_wr_beats_128;

    // Clear previous IRQ & perf counters, configure DESC_CFG, pulse START (CTRL[2] = irq_en!)
    uint32_t dcfg = static_cast<uint32_t>(desc_start & 0x1FFU)
                  | (static_cast<uint32_t>(desc_cnt & 0x3FFU) << 16);
    csr_write32(csr::DESC_CFG, dcfg);
    csr_write32(csr::CTRL, (1U << 3) /*irq_clr*/ | (1U << 4) /*perf_clr*/ | (1U << 2) /*irq_en*/);
    csr_write32(csr::CTRL, (1U << 0) /*start*/ | (1U << 2) /*irq_en*/);

    RunResult res;
    uint64_t waited = 0;
    while (waited < max_hp_cyc) {
      step_hp_cycle();
      ++waited;
      if (dut.o_irq) break;
    }
    res.elapsed_ps = now_ps() - t0_ps;
    res.elapsed_hp = hp_cycles() - c0_hp;
    res.mig0_rd_b  = (mig0.total_rd_beats - m0r0) * 64ULL;
    res.mig0_wr_b  = (mig0.total_wr_beats - m0w0) * 64ULL;
    res.mig1_rd_b  = (mig1.total_rd_beats - m1r0) * 64ULL;
    res.mig1_wr_b  = (mig1.total_wr_beats - m1w0) * 64ULL;
    res.ps_rd_b    = (ps_hp.total_rd_beats_128 - psr0) * 16ULL;
    res.ps_wr_b    = (ps_hp.total_wr_beats_128 - psw0) * 16ULL;

    res.status     = csr_read32(csr::STATUS);
    res.err_detail = csr_read32(csr::ERR_DETAIL);
    res.perf_dsp   = csr_read32(csr::PERF_DSP_ACT);
    res.perf_dma   = csr_read32(csr::PERF_DMA_STALL);
    res.perf_ch2w  = csr_read32(csr::PERF_CH2_WAIT);
    res.perf_nq    = csr_read32(csr::PERF_NQ_CYC);

    res.timeout = (waited >= max_hp_cyc);
    bool err_bit = ((res.status >> 2) & 1U) != 0; // STATUS[2] = err_sticky_q
    res.ok = !res.timeout && !err_bit && (total_axi_errors() == 0);

    if (clear_irq_after) {
      csr_write32(csr::CTRL, (1U << 3) /*irq_clr*/ | (1U << 2) /*irq_en*/);
    }
    return res;
  }

  std::vector<std::pair<uint32_t, uint32_t>> read_csr_topk16() {
    std::vector<std::pair<uint32_t, uint32_t>> out(16);
    for (int i = 0; i < 16; ++i) {
      uint32_t score = csr_read32(static_cast<uint16_t>(csr::TOPK_BASE + i * 8));
      uint32_t id    = csr_read32(static_cast<uint16_t>(csr::TOPK_BASE + i * 8 + 4));
      out[i] = {id, score};
    }
    return out;
  }

  uint64_t total_axi_errors() const {
    return mig0.protocol_errors + mig1.protocol_errors +
           ps_hp.protocol_errors + ps_hp.bl31_ocm_violations;
  }

  void print_ddr_physics_summary(const char* tag) const {
    std::printf("[DDR-PHYS][%s] MIG0(ref=%llu turn=%llu rowm=%llu) | MIG1(ref=%llu turn=%llu rowm=%llu) | PS4xHP(ref=%llu turn=%llu rowm=%llu decerr=%llu)\n",
                tag,
                static_cast<unsigned long long>(mig0.total_refresh_evts),
                static_cast<unsigned long long>(mig0.total_rw_turnarounds),
                static_cast<unsigned long long>(mig0.total_row_conflicts),
                static_cast<unsigned long long>(mig1.total_refresh_evts),
                static_cast<unsigned long long>(mig1.total_rw_turnarounds),
                static_cast<unsigned long long>(mig1.total_row_conflicts),
                static_cast<unsigned long long>(ps_hp.total_refresh_evts),
                static_cast<unsigned long long>(ps_hp.total_rw_turnarounds),
                static_cast<unsigned long long>(ps_hp.total_row_conflicts),
                static_cast<unsigned long long>(ps_hp.decerr_count));
  }

  void print_bw_summary(const char* label, const RunResult& r) const {
    double sec = static_cast<double>(r.elapsed_ps) * 1e-12;
    double ms  = static_cast<double>(r.elapsed_ps) * 1e-9;
    double g0  = (sec > 0) ? (static_cast<double>(r.mig0_rd_b + r.mig0_wr_b) / (sec * 1e9)) : 0.0;
    double g1  = (sec > 0) ? (static_cast<double>(r.mig1_rd_b + r.mig1_wr_b) / (sec * 1e9)) : 0.0;
    double gp  = (sec > 0) ? (static_cast<double>(r.ps_rd_b   + r.ps_wr_b)   / (sec * 1e9)) : 0.0;
    std::printf("[BW][%s] %.3f ms (%llu HPc) | MIG0=%.2f GB/s | MIG1=%.2f GB/s | PS4xHP=%.2f GB/s | "
                "dsp=%u dma_stl=%u ch2w=%u nq=%u\n",
                label, ms, static_cast<unsigned long long>(r.elapsed_hp),
                g0, g1, gp, r.perf_dsp, r.perf_dma, r.perf_ch2w, r.perf_nq);
  }

private:
  uint64_t hp_period_ps_ = CLK_HP_250M_PS;
  bool     random_stall_ = false;

  static PlMigConfig make_mig_cfg(const char* name, bool realistic, uint32_t seed, bool random_stall) {
    PlMigConfig c;
    c.name         = name;
    c.realistic_bw = realistic;
    c.random_stall = random_stall;
    c.target_gbps  = 18.0;
    c.rd_lat_cyc   = 50;
    c.max_rd_os    = 16;
    c.seed         = seed;
    return c;
  }

  static PsHpConfig make_ps_cfg(bool realistic, double agg_gbps, uint64_t hp_period_ps, bool random_stall) {
    PsHpConfig c;
    c.clk_mhz            = 1.0e6 / static_cast<double>(hp_period_ps);
    c.realistic_bw       = realistic;
    c.random_stall       = random_stall;
    c.strict_zynqmp_addr = true;
    c.agg_rd_gbps        = agg_gbps;
    c.ddr_rd_lat_cyc     = 60;
    c.max_rd_os          = 8;
    return c;
  }

  void eval_mig0_posedge() {
    uint32_t ww[16];
    for (int i = 0; i < 16; ++i) ww[i] = dut.m_axi_mig0_wdata[i];
    mig0.eval_posedge(
        dut.m_axi_mig0_awvalid, dut.m_axi_mig0_awid, dut.m_axi_mig0_awaddr,
        dut.m_axi_mig0_awlen, dut.m_axi_mig0_awsize, dut.m_axi_mig0_awburst, dut.m_axi_mig0_awcache,
        dut.m_axi_mig0_wvalid, ww, dut.m_axi_mig0_wstrb, dut.m_axi_mig0_wlast,
        dut.m_axi_mig0_bready,
        dut.m_axi_mig0_arvalid, dut.m_axi_mig0_arid, dut.m_axi_mig0_araddr,
        dut.m_axi_mig0_arlen, dut.m_axi_mig0_arsize, dut.m_axi_mig0_arburst, dut.m_axi_mig0_arcache,
        dut.m_axi_mig0_rready);
  }

  void eval_mig1_posedge() {
    uint32_t ww[16];
    for (int i = 0; i < 16; ++i) ww[i] = dut.m_axi_mig1_wdata[i];
    mig1.eval_posedge(
        dut.m_axi_mig1_awvalid, dut.m_axi_mig1_awid, dut.m_axi_mig1_awaddr,
        dut.m_axi_mig1_awlen, dut.m_axi_mig1_awsize, dut.m_axi_mig1_awburst, dut.m_axi_mig1_awcache,
        dut.m_axi_mig1_wvalid, ww, dut.m_axi_mig1_wstrb, dut.m_axi_mig1_wlast,
        dut.m_axi_mig1_bready,
        dut.m_axi_mig1_arvalid, dut.m_axi_mig1_arid, dut.m_axi_mig1_araddr,
        dut.m_axi_mig1_arlen, dut.m_axi_mig1_arsize, dut.m_axi_mig1_arburst, dut.m_axi_mig1_arcache,
        dut.m_axi_mig1_rready);
  }

  void eval_ps_posedge() {
    std::array<HpPortIn, 4> hp{};
    #define CAPTURE_HP(K) \
      hp[K].awvalid = dut.m_axi_hp##K##_awvalid; \
      hp[K].awid    = dut.m_axi_hp##K##_awid;    \
      hp[K].awaddr  = dut.m_axi_hp##K##_awaddr;  \
      hp[K].awlen   = dut.m_axi_hp##K##_awlen;   \
      hp[K].awsize  = dut.m_axi_hp##K##_awsize;  \
      hp[K].awburst = dut.m_axi_hp##K##_awburst; \
      hp[K].awcache = dut.m_axi_hp##K##_awcache; \
      hp[K].wvalid  = dut.m_axi_hp##K##_wvalid;  \
      for (int j = 0; j < 4; ++j) hp[K].wdata[j] = dut.m_axi_hp##K##_wdata[j]; \
      hp[K].wstrb   = dut.m_axi_hp##K##_wstrb;   \
      hp[K].wlast   = dut.m_axi_hp##K##_wlast;   \
      hp[K].bready  = dut.m_axi_hp##K##_bready;  \
      hp[K].arvalid = dut.m_axi_hp##K##_arvalid; \
      hp[K].arid    = dut.m_axi_hp##K##_arid;    \
      hp[K].araddr  = dut.m_axi_hp##K##_araddr;  \
      hp[K].arlen   = dut.m_axi_hp##K##_arlen;   \
      hp[K].arsize  = dut.m_axi_hp##K##_arsize;  \
      hp[K].arburst = dut.m_axi_hp##K##_arburst; \
      hp[K].arcache = dut.m_axi_hp##K##_arcache; \
      hp[K].rready  = dut.m_axi_hp##K##_rready;
    CAPTURE_HP(0)
    CAPTURE_HP(1)
    CAPTURE_HP(2)
    CAPTURE_HP(3)
    #undef CAPTURE_HP
    ps_hp.eval_posedge(hp);
  }

  void wire_mig0_bfm() {
    dut.m_axi_mig0_awready = mig0.awready;
    dut.m_axi_mig0_wready  = mig0.wready;
    dut.m_axi_mig0_bid     = mig0.bid;
    dut.m_axi_mig0_bresp   = mig0.bresp;
    dut.m_axi_mig0_bvalid  = mig0.bvalid;
    dut.m_axi_mig0_arready = mig0.arready;
    dut.m_axi_mig0_rid     = mig0.rid;
    dut.m_axi_mig0_rresp   = mig0.rresp;
    dut.m_axi_mig0_rlast   = mig0.rlast;
    dut.m_axi_mig0_rvalid  = mig0.rvalid;
    for (int i = 0; i < 16; ++i) dut.m_axi_mig0_rdata[i] = mig0.rdata[i];
  }

  void wire_mig1_bfm() {
    dut.m_axi_mig1_awready = mig1.awready;
    dut.m_axi_mig1_wready  = mig1.wready;
    dut.m_axi_mig1_bid     = mig1.bid;
    dut.m_axi_mig1_bresp   = mig1.bresp;
    dut.m_axi_mig1_bvalid  = mig1.bvalid;
    dut.m_axi_mig1_arready = mig1.arready;
    dut.m_axi_mig1_rid     = mig1.rid;
    dut.m_axi_mig1_rresp   = mig1.rresp;
    dut.m_axi_mig1_rlast   = mig1.rlast;
    dut.m_axi_mig1_rvalid  = mig1.rvalid;
    for (int i = 0; i < 16; ++i) dut.m_axi_mig1_rdata[i] = mig1.rdata[i];
  }

  void wire_ps_bfm() {
    #define DRIVE_HP(K) \
      dut.m_axi_hp##K##_awready = ps_hp.out[K].awready; \
      dut.m_axi_hp##K##_wready  = ps_hp.out[K].wready;  \
      dut.m_axi_hp##K##_bid     = ps_hp.out[K].bid;     \
      dut.m_axi_hp##K##_bresp   = ps_hp.out[K].bresp;   \
      dut.m_axi_hp##K##_bvalid  = ps_hp.out[K].bvalid;  \
      dut.m_axi_hp##K##_arready = ps_hp.out[K].arready; \
      dut.m_axi_hp##K##_rid     = ps_hp.out[K].rid;     \
      dut.m_axi_hp##K##_rresp   = ps_hp.out[K].rresp;   \
      dut.m_axi_hp##K##_rlast   = ps_hp.out[K].rlast;   \
      dut.m_axi_hp##K##_rvalid  = ps_hp.out[K].rvalid;  \
      for (int j = 0; j < 4; ++j) dut.m_axi_hp##K##_rdata[j] = ps_hp.out[K].rdata[j];
    DRIVE_HP(0)
    DRIVE_HP(1)
    DRIVE_HP(2)
    DRIVE_HP(3)
    #undef DRIVE_HP
  }
};

// Helper to pack 256-bit airtllm_desc_t matching pack_airtllm_v3.py & airtllm_pkg.sv
struct Desc256Pack {
  uint8_t  opcode            = 0;
  uint8_t  wgt_fmt           = 0;
  uint8_t  act_fmt           = 0;
  uint8_t  hub_reduce_mode   = 0;
  uint8_t  ch_mask           = 7;
  bool     flag_res_add      = false;
  bool     flag_direct_stream= false;
  bool     flag_qkn_en       = false;
  bool     flag_rope_en      = false;
  bool     flag_prefetch_hint= false;
  bool     flag_push_ocm     = false;
  bool     flag_last_desc    = false;
  bool     flag_kv_write_en  = false;
  bool     flag_moe_asym     = false;
  bool     flag_use_csr_step = false;
  uint8_t  layer_idx         = 0;
  uint8_t  gamma_sub_idx     = 0;
  uint16_t dim_k             = 0;
  uint16_t dim_n_ch0         = 0;
  uint16_t dim_n_ch1         = 0;
  uint16_t dim_n_ch2         = 0;
  uint32_t base_ch0_beat     = 0;
  uint32_t base_ch1_beat     = 0;
  uint32_t base_ch2_beat     = 0;
  uint32_t aux_word_lo       = 0;
  uint32_t aux_word_hi       = 0;

  std::array<uint32_t, 8> pack() const {
    uint32_t w0 = (static_cast<uint32_t>(opcode & 0x1FU))
                | (static_cast<uint32_t>(wgt_fmt & 3U) << 5)
                | (static_cast<uint32_t>(act_fmt & 3U) << 7)
                | (static_cast<uint32_t>(hub_reduce_mode & 3U) << 9)
                | (static_cast<uint32_t>(ch_mask & 7U) << 11)
                | (static_cast<uint32_t>(flag_res_add ? 1U : 0U) << 14)
                | (static_cast<uint32_t>(flag_direct_stream ? 1U : 0U) << 15)
                | (static_cast<uint32_t>(flag_qkn_en ? 1U : 0U) << 16)
                | (static_cast<uint32_t>(flag_rope_en ? 1U : 0U) << 17)
                | (static_cast<uint32_t>(flag_prefetch_hint ? 1U : 0U) << 18)
                | (static_cast<uint32_t>(flag_push_ocm ? 1U : 0U) << 19)
                | (static_cast<uint32_t>(flag_last_desc ? 1U : 0U) << 20)
                | (static_cast<uint32_t>(flag_kv_write_en ? 1U : 0U) << 21)
                | (static_cast<uint32_t>(flag_moe_asym ? 1U : 0U) << 22)
                | (static_cast<uint32_t>(flag_use_csr_step ? 1U : 0U) << 23)
                | (static_cast<uint32_t>(layer_idx & 0x3FU) << 24)
                | (static_cast<uint32_t>(gamma_sub_idx & 3U) << 30);
    uint32_t w1 = static_cast<uint32_t>(dim_k) | (static_cast<uint32_t>(dim_n_ch0) << 16);
    uint32_t w2 = static_cast<uint32_t>(dim_n_ch1) | (static_cast<uint32_t>(dim_n_ch2) << 16);
    return {w0, w1, w2, base_ch0_beat, base_ch1_beat, base_ch2_beat, aux_word_lo, aux_word_hi};
  }
};

} // namespace airtllm_sim

#endif // AIRTLLM_3CH_TOP_ENV_HPP
