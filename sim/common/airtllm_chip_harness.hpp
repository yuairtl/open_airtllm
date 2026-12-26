#ifndef AIRTLLM_CHIP_HARNESS_HPP
#define AIRTLLM_CHIP_HARNESS_HPP

#include "airtllm_sim_common.hpp"
#include "axi4_mem_bfm.hpp"

namespace airtllm_sim {

// Frozen CSR offsets mirroring rtl/pkg/airtllm_pkg.sv
namespace csr {
  static constexpr uint16_t VERSION        = 0x0000;
  static constexpr uint16_t CTRL           = 0x0004;
  static constexpr uint16_t STATUS         = 0x0008;
  static constexpr uint16_t DESC_CFG       = 0x000C;
  static constexpr uint16_t STEP_TOK_ID    = 0x0010;
  static constexpr uint16_t STEP_POS       = 0x0014;
  static constexpr uint16_t STEP_BATCH     = 0x0018;
  static constexpr uint16_t RMS_EPS        = 0x001C;
  static constexpr uint16_t EMB_BASE_LO    = 0x0020;
  static constexpr uint16_t EMB_BASE_HI    = 0x0024;
  static constexpr uint16_t OCM_BASE_LO    = 0x0028;
  static constexpr uint16_t OCM_BASE_HI    = 0x002C;
  static constexpr uint16_t CH2_BASE_LO    = 0x0030;
  static constexpr uint16_t CH2_BASE_HI    = 0x0034;
  static constexpr uint16_t DESC_DDR_LO    = 0x0038;
  static constexpr uint16_t DESC_DDR_HI    = 0x003C;
  static constexpr uint16_t LMH_SPLIT_LO   = 0x0040;
  static constexpr uint16_t LMH_SPLIT_HI   = 0x0044;
  static constexpr uint16_t VOCAB_SIZE     = 0x0048;
  static constexpr uint16_t WDT_LIMIT      = 0x004C;
  static constexpr uint16_t PERF_CYC_LO    = 0x0050;
  static constexpr uint16_t PERF_CYC_HI    = 0x0054;
  static constexpr uint16_t PERF_DSP_ACT   = 0x0058;
  static constexpr uint16_t PERF_DMA_STALL = 0x005C;
  static constexpr uint16_t PERF_CH2_WAIT  = 0x0060;
  static constexpr uint16_t PERF_NQ_CYC    = 0x0064;
  static constexpr uint16_t ERR_DETAIL     = 0x0068;
  static constexpr uint16_t HW_CAPS        = 0x006C;
  static constexpr uint16_t GAMMA_DDR_LO   = 0x0070;
  static constexpr uint16_t GAMMA_DDR_HI   = 0x0074;
  static constexpr uint16_t TOPK_BASE      = 0x0080;
  static constexpr uint16_t DESC_RAM_BASE  = 0x4000;
} // namespace csr

struct SignoffMetrics {
  double   pos14_tok_s     = 0.0;
  double   pos272_tok_s    = 0.0;
  double   pos4096_tok_s   = 0.0;
  uint64_t nq_m1_cyc       = 0;
  double   nq_prefill_cyc  = 0.0;
  double   boot_time_s     = 0.0;
  uint64_t ulp_mismatches  = 0;

  bool check_all_gates(bool enforce_250m_tok_s = true) const {
    bool ok = true;
    auto check_ge = [&](const char* nm, double v, double tgt, bool enforce) {
      bool p = (v >= tgt);
      if (enforce) {
        std::printf("[%s] %-26s = %8.2f (target >= %.2f)\n", p ? "PASS" : "FAIL", nm, v, tgt);
        ok &= p;
      } else {
        std::printf("[INFO] %-26s = %8.2f (250M ref >= %.2f)\n", nm, v, tgt);
      }
    };
    auto check_le = [&](const char* nm, double v, double tgt) {
      bool p = (v <= tgt);
      std::printf("[%s] %-26s = %8.3f (target <= %.3f)\n", p ? "PASS" : "FAIL", nm, v, tgt);
      ok &= p;
    };
    std::printf("\n================== WAVE 4 FULL-CHIP SIGNOFF GATES ==================\n");
    check_ge("Qwen3 NVFP4 pos=14 tok/s",   pos14_tok_s,   95.0, enforce_250m_tok_s);
    check_ge("Qwen3 NVFP4 pos=272 tok/s",  pos272_tok_s,  85.0, enforce_250m_tok_s);
    check_ge("Qwen3 NVFP4 pos=4096 tok/s", pos4096_tok_s, 42.0, enforce_250m_tok_s);
    check_le("RMSNORM_QUANT M=1 (cyc)",    static_cast<double>(nq_m1_cyc), 620.0);
    check_le("RMSNORM_QUANT Prefill(c/r)", nq_prefill_cyc, 280.0);
    check_le("Scheme-A Cold Boot (sec)",   boot_time_s,    1.000);
    bool z_ulp = (ulp_mismatches == 0);
    std::printf("[%s] %-26s = %8llu (target == 0)\n",
                z_ulp ? "PASS" : "FAIL", "0-ULP Bit-Exact Mismatches",
                static_cast<unsigned long long>(ulp_mismatches));
    ok &= z_ulp;
    std::printf("====================================================================\n");
    return ok;
  }
};

// Generic AXI4-Lite Master BFM templated on DUT type (airtllm_3ch_top or airtllm_hub_csr_axil_reg)
template <typename DutT, typename StepHpFn>
class AxiLiteCtrlMaster {
public:
  AxiLiteCtrlMaster(DutT& dut, StepHpFn step_hp) : dut_(dut), step_hp_(step_hp) {
    dut_.s_axi_ctrl_awaddr  = 0;
    dut_.s_axi_ctrl_awprot  = 0;
    dut_.s_axi_ctrl_awvalid = 0;
    dut_.s_axi_ctrl_wdata   = 0;
    dut_.s_axi_ctrl_wstrb   = 0xF;
    dut_.s_axi_ctrl_wvalid  = 0;
    dut_.s_axi_ctrl_bready  = 0;
    dut_.s_axi_ctrl_araddr  = 0;
    dut_.s_axi_ctrl_arprot  = 0;
    dut_.s_axi_ctrl_arvalid = 0;
    dut_.s_axi_ctrl_rready  = 0;
  }

  void write32(uint16_t addr, uint32_t data, uint8_t strb = 0xF) {
    dut_.s_axi_ctrl_awaddr  = addr;
    dut_.s_axi_ctrl_awprot  = 0;
    dut_.s_axi_ctrl_awvalid = 1;
    dut_.s_axi_ctrl_wdata   = data;
    dut_.s_axi_ctrl_wstrb   = strb;
    dut_.s_axi_ctrl_wvalid  = 1;
    dut_.s_axi_ctrl_bready  = 1;

    bool aw_done = false, w_done = false, b_done = false;
    for (int guard = 0; guard < 200 && !b_done; ++guard) {
      dut_.eval();
      bool aw_hs = dut_.s_axi_ctrl_awvalid && dut_.s_axi_ctrl_awready;
      bool w_hs  = dut_.s_axi_ctrl_wvalid  && dut_.s_axi_ctrl_wready;
      bool b_hs  = dut_.s_axi_ctrl_bvalid  && dut_.s_axi_ctrl_bready;
      step_hp_();
      if (aw_hs) { aw_done = true; dut_.s_axi_ctrl_awvalid = 0; }
      if (w_hs)  { w_done  = true; dut_.s_axi_ctrl_wvalid  = 0; }
      if (b_hs)  { b_done  = true; dut_.s_axi_ctrl_bready  = 0; }
    }
    assert(aw_done && w_done && b_done && "AXI-Lite write32 timeout!");
  }

  uint32_t read32(uint16_t addr) {
    dut_.s_axi_ctrl_araddr  = addr;
    dut_.s_axi_ctrl_arprot  = 0;
    dut_.s_axi_ctrl_arvalid = 1;
    dut_.s_axi_ctrl_rready  = 1;

    bool ar_done = false, r_done = false;
    uint32_t val = 0;
    for (int guard = 0; guard < 200 && !r_done; ++guard) {
      dut_.eval();
      bool ar_hs = dut_.s_axi_ctrl_arvalid && dut_.s_axi_ctrl_arready;
      bool r_hs  = dut_.s_axi_ctrl_rvalid  && dut_.s_axi_ctrl_rready;
      if (r_hs) val = dut_.s_axi_ctrl_rdata;
      step_hp_();
      if (ar_hs) { ar_done = true; dut_.s_axi_ctrl_arvalid = 0; }
      if (r_hs)  { r_done  = true; dut_.s_axi_ctrl_rready  = 0; }
    }
    assert(ar_done && r_done && "AXI-Lite read32 timeout!");
    return val;
  }

  void write_desc_ram(uint16_t desc_idx, const uint32_t words[8]) {
    uint16_t base = static_cast<uint16_t>(csr::DESC_RAM_BASE + desc_idx * 32U);
    for (int w = 0; w < 8; ++w) {
      write32(static_cast<uint16_t>(base + w * 4), words[w]);
    }
  }

private:
  DutT& dut_;
  StepHpFn step_hp_;
};

} // namespace airtllm_sim

#endif // AIRTLLM_CHIP_HARNESS_HPP
