#include "Vairtllm_hub_csr_axil_reg.h"
#include "Vairtllm_desc_seq.h"
#include "Vairtllm_hub_xbar.h"
#include "verilated.h"
#include "../common/airtllm_chip_harness.hpp"

using namespace airtllm_sim;

int main(int argc, char** argv) {
  Verilated::commandArgs(argc, argv);

  Vairtllm_hub_csr_axil_reg csr_dut;
  Vairtllm_desc_seq         seq_dut;
  Vairtllm_hub_xbar         xbr_dut;

  // Tie unused external inputs cleanly
  csr_dut.i_clk = 0; csr_dut.i_rst_n = 0;
  csr_dut.i_topk_snoop_valid = 0; wide_zero(csr_dut.i_topk_snoop_data, 4); csr_dut.i_topk_snoop_last = 0;

  seq_dut.i_clk = 0; seq_dut.i_rst_n = 0;
  seq_dut.m_axis_cmd_ch0_tready = 1;
  seq_dut.m_axis_cmd_ch1_tready = 1;
  seq_dut.m_axis_cmd_ch2_tready = 1;
  seq_dut.s_axis_evt_ch0_tvalid = 0; seq_dut.s_axis_evt_ch0_tdata = 0; seq_dut.s_axis_evt_ch0_tlast = 0;
  seq_dut.s_axis_evt_ch1_tvalid = 0; seq_dut.s_axis_evt_ch1_tdata = 0; seq_dut.s_axis_evt_ch1_tlast = 0;
  seq_dut.s_axis_evt_ch2_tvalid = 0; seq_dut.s_axis_evt_ch2_tdata = 0; seq_dut.s_axis_evt_ch2_tlast = 0;
  seq_dut.i_ar_tlast_idle = 1;
  seq_dut.i_nq_busy = 0;
  seq_dut.i_moe_route_evt = 0;
  seq_dut.i_ps_rd_req_ready = 1;
  seq_dut.i_ocm_wr_done_evt = 0;

  xbr_dut.i_clk = 0; xbr_dut.i_rst_n = 0;
  xbr_dut.s_axis_norm_act_tvalid = 0; wide_zero(xbr_dut.s_axis_norm_act_tdata, 4); xbr_dut.s_axis_norm_act_tuser = 0; xbr_dut.s_axis_norm_act_tlast = 0;
  xbr_dut.s_axis_moe_act_tvalid  = 0; wide_zero(xbr_dut.s_axis_moe_act_tdata, 4);  xbr_dut.s_axis_moe_act_tuser = 0;  xbr_dut.s_axis_moe_act_tlast = 0;
  xbr_dut.s_axis_topk_tvalid     = 0; wide_zero(xbr_dut.s_axis_topk_tdata, 4);     xbr_dut.s_axis_topk_tlast = 0;
  xbr_dut.i_ps_rd_ret_valid      = 0; wide_zero(xbr_dut.i_ps_rd_ret_data, 8);      xbr_dut.i_ps_rd_ret_last = 0;
  xbr_dut.m_axis_act_ch0_tready  = 1;
  xbr_dut.m_axis_act_ch1_tready  = 1;
  xbr_dut.m_axis_act_ch2_tready  = 1;
  xbr_dut.m_axis_ocm_wr_tready   = 1;
  xbr_dut.m_axis_emb_out_tready  = 1;
  xbr_dut.m_axis_gamma_out_tready = 1;
  xbr_dut.m_axis_bias_out_tready = 1;

  auto wire_comb = [&]() {
    // CSR <-> DescSeq
    csr_dut.i_desc_rd_en   = seq_dut.o_desc_rd_en;
    csr_dut.i_desc_rd_addr = seq_dut.o_desc_rd_addr;
    csr_dut.i_seq_stat_word = seq_dut.o_seq_stat_word;
    seq_dut.i_csr_cmd_valid   = csr_dut.o_csr_cmd_valid;
    for (int i = 0; i < 8; ++i) seq_dut.i_csr_cmd_word[i] = csr_dut.o_csr_cmd_word[i];
    seq_dut.i_csr_start_pulse = csr_dut.o_csr_start_pulse;
    seq_dut.i_csr_soft_rst    = csr_dut.o_csr_soft_rst;
    seq_dut.i_ch2_base        = csr_dut.o_ch2_base;
    for (int i = 0; i < 10; ++i) seq_dut.i_csr_step_bus[i] = csr_dut.o_csr_step_bus[i];
    // DescSeq <-> Xbar
    xbr_dut.i_hub_cfg_valid = seq_dut.o_hub_cfg_valid;
    for (int i = 0; i < 4; ++i) xbr_dut.i_hub_cfg_word[i] = seq_dut.o_hub_cfg_word[i];
    xbr_dut.s_axis_wr_cmd_tvalid = seq_dut.m_axis_ocm_cmd_tvalid;
    for (int i = 0; i < 4; ++i) xbr_dut.s_axis_wr_cmd_tdata[i] = seq_dut.m_axis_ocm_cmd_tdata[i];
    xbr_dut.s_axis_wr_cmd_tlast = seq_dut.m_axis_ocm_cmd_tlast;
    seq_dut.m_axis_ocm_cmd_tready = xbr_dut.s_axis_wr_cmd_tready;
    // Xbar -> CSR desc_load
    csr_dut.s_axis_desc_load_tvalid = xbr_dut.m_axis_desc_load_tvalid;
    for (int i = 0; i < 4; ++i) csr_dut.s_axis_desc_load_tdata[i] = xbr_dut.m_axis_desc_load_tdata[i];
    csr_dut.s_axis_desc_load_tlast = xbr_dut.m_axis_desc_load_tlast;
    xbr_dut.m_axis_desc_load_tready = csr_dut.s_axis_desc_load_tready;
  };

  auto eval_all = [&]() {
    for (int it = 0; it < 3; ++it) {
      wire_comb();
      csr_dut.eval(); seq_dut.eval(); xbr_dut.eval();
    }
  };

  auto tick = [&]() {
    eval_all();
    csr_dut.i_clk = 1; seq_dut.i_clk = 1; xbr_dut.i_clk = 1;
    eval_all();
    csr_dut.i_clk = 0; seq_dut.i_clk = 0; xbr_dut.i_clk = 0;
    eval_all();
  };

  AxiLiteCtrlMaster<Vairtllm_hub_csr_axil_reg, decltype(tick)> axil(csr_dut, tick);

  for (int i = 0; i < 8; ++i) tick();
  csr_dut.i_rst_n = 1; seq_dut.i_rst_n = 1; xbr_dut.i_rst_n = 1;
  for (int i = 0; i < 4; ++i) tick();

  bool ok = true;

  // Test 1: CSR VERSION / HW_CAPS + 4-BRAM Resident Desc RAM Read/Write + IRQ enable
  uint32_t ver  = axil.read32(csr::VERSION);
  uint32_t caps = axil.read32(csr::HW_CAPS);
  if (ver != 0xA3030001U || caps != 0x10184020U) {
    std::fprintf(stderr, "[FAIL][w3a:CSR_ID] ver=0x%08x caps=0x%08x\n", ver, caps);
    ok = false;
  } else {
    std::printf("[PASS][w3a:CSR_ID] VERSION=0x%08x HW_CAPS=0x%08x\n", ver, caps);
  }

  // Test 2: Write OP_LM_HEAD_TOPK descriptor into resident 4-BRAM desc RAM, run via desc_seq,
  // verify global vocab_valid_cnt=151936 on ALL 3 channels + 4-beat cmd + 3-beat evt + IRQ hold & clear!
  {
    axil.write32(csr::VOCAB_SIZE, 151936U);
    axil.write32(csr::STEP_BATCH, 1U);
    axil.write32(csr::DESC_CFG, (1U << 16) | 0U); // start=0, count=1

    // Build OP_LM_HEAD_TOPK (opcode=11, W_INT8=1, PURE_A8=0, TOPK16_MRG=3, ch_mask=7, flag_last_desc=1)
    uint32_t desc_w[8] = {};
    desc_w[0] = 11U | (1U << 5) | (0U << 7) | (3U << 9) | (7U << 11) | (1U << 15) | (1U << 20);
    desc_w[1] = 1024U | (56960U << 16); // dim_k=1024, dim_n_ch0=56960
    desc_w[2] = 56960U | (38016U << 16); // dim_n_ch1=56960, dim_n_ch2=38016
    desc_w[3] = 0x1000U; desc_w[4] = 0x2000U; desc_w[5] = 0x3000U;
    desc_w[6] = FP32_ONE; // aux_word_lo = tscale_fp32
    desc_w[7] = 0U;       // aux_word_hi = 0 -> use CSR_ADDR_VOCAB_SIZE
    axil.write_desc_ram(0, desc_w);

    // Readback check on 4-BRAM desc RAM
    for (int w = 0; w < 8; ++w) {
      uint32_t rb = axil.read32(static_cast<uint16_t>(csr::DESC_RAM_BASE + w * 4));
      if (rb != desc_w[w]) {
        std::fprintf(stderr, "[FAIL][w3a:DescRAM] word=%d exp=0x%08x got=0x%08x\n", w, desc_w[w], rb);
        ok = false;
      }
    }

    // Start + enable IRQ
    axil.write32(csr::CTRL, 0x5U); // start=1, irq_en=1

    // Capture 4-beat commands on all 3 channels
    std::array<std::vector<std::array<uint32_t, 4>>, 3> cmds;
    for (int cyc = 0; cyc < 100; ++cyc) {
      eval_all();
      auto cap = [&](int ch, uint8_t v, uint8_t r, const VlWide<4>& d) {
        if (v && r) cmds[ch].push_back({d[0], d[1], d[2], d[3]});
      };
      cap(0, seq_dut.m_axis_cmd_ch0_tvalid, seq_dut.m_axis_cmd_ch0_tready, seq_dut.m_axis_cmd_ch0_tdata);
      cap(1, seq_dut.m_axis_cmd_ch1_tvalid, seq_dut.m_axis_cmd_ch1_tready, seq_dut.m_axis_cmd_ch1_tdata);
      cap(2, seq_dut.m_axis_cmd_ch2_tvalid, seq_dut.m_axis_cmd_ch2_tready, seq_dut.m_axis_cmd_ch2_tdata);
      tick();
      if (cmds[0].size() == 4 && cmds[1].size() == 4 && cmds[2].size() == 4) break;
    }

    // Verify vocab_valid_cnt (Beat 2[81:64] = global bit [337:320], i.e., word2[17:0] -> wait: let's check airtllm_cmd_pkt_t!)
    // Beat 2 [127:0] = {boot_beats_lo[11:0], prefetch_kblks[15:0], vocab_base_id[17:0], vocab_valid_cnt[17:0], rms_eps_fp32[31:0], fa2_or_sc_cfg[31:0]}
    // -> Beat 2[63:0] = {rms_eps, fa2_or_sc_cfg}; [81:64] = vocab_valid_cnt[17:0]; [99:82] = vocab_base_id[17:0]
    const uint32_t exp_vbase[3] = {0U, 56960U, 56960U + 56960U};
    bool cmd_ok = true;
    for (int ch = 0; ch < 3; ++ch) {
      if (cmds[ch].size() != 4) { cmd_ok = false; break; }
      uint64_t b2_hi = static_cast<uint64_t>(cmds[ch][2][2]) | (static_cast<uint64_t>(cmds[ch][2][3]) << 32);
      uint32_t v_valid = static_cast<uint32_t>(b2_hi & 0x3FFFFULL);
      uint32_t v_base  = static_cast<uint32_t>((b2_hi >> 18) & 0x3FFFFULL);
      if (v_valid != 151936U || v_base != exp_vbase[ch]) {
        std::fprintf(stderr, "[FAIL][w3a:LMH_Cmd] ch=%d v_valid=%u (exp 151936) v_base=%u (exp %u)\n",
                     ch, v_valid, v_base, exp_vbase[ch]);
        cmd_ok = false;
      }
    }
    if (!cmd_ok) ok = false;
    else std::printf("[PASS][w3a:LMH_Cmd] 3-ch 4-beat cmds verified (global vocab_valid_cnt=151936, bases 0/56960/113920)\n");

    // Hold i_ar_tlast_idle = 0 while sending 3-beat completion events -> verify desc_seq waits for i_ar_tlast_idle!
    seq_dut.i_ar_tlast_idle = 0;
    for (int b = 0; b < 3; ++b) {
      seq_dut.s_axis_evt_ch0_tvalid = 1; seq_dut.s_axis_evt_ch0_tdata = (b == 0) ? (11ULL << 19) : 0ULL; seq_dut.s_axis_evt_ch0_tlast = (b == 2);
      seq_dut.s_axis_evt_ch1_tvalid = 1; seq_dut.s_axis_evt_ch1_tdata = (b == 0) ? ((1ULL << 8) | (11ULL << 19)) : 0ULL; seq_dut.s_axis_evt_ch1_tlast = (b == 2);
      seq_dut.s_axis_evt_ch2_tvalid = 1; seq_dut.s_axis_evt_ch2_tdata = (b == 0) ? ((2ULL << 8) | (11ULL << 19)) : 0ULL; seq_dut.s_axis_evt_ch2_tlast = (b == 2);
      tick();
    }
    seq_dut.s_axis_evt_ch0_tvalid = 0; seq_dut.s_axis_evt_ch1_tvalid = 0; seq_dut.s_axis_evt_ch2_tvalid = 0;
    for (int i = 0; i < 6; ++i) tick();
    if (csr_dut.o_irq != 0) {
      std::fprintf(stderr, "[FAIL][w3a:Barrier] IRQ asserted BEFORE i_ar_tlast_idle=1!\n");
      ok = false;
    }
    seq_dut.i_ar_tlast_idle = 1;
    for (int i = 0; i < 12; ++i) tick();
    uint32_t st = axil.read32(csr::STATUS);
    if (!csr_dut.o_irq || ((st & 2U) == 0U)) {
      std::fprintf(stderr, "[FAIL][w3a:IRQ] Expected done & o_irq=1 after barrier! status=0x%08x irq=%d\n", st, csr_dut.o_irq);
      ok = false;
    }
    axil.write32(csr::CTRL, (1U << 3) | (1U << 2)); // irq_clr=1, irq_en=1
    for (int i = 0; i < 4; ++i) tick();
    if (csr_dut.o_irq != 0) {
      std::fprintf(stderr, "[FAIL][w3a:IRQ_Clr] o_irq stayed high after CSR_CTRL[3]!\n");
      ok = false;
    } else {
      std::printf("[PASS][w3a:Barrier+IRQ] ar_tlast_idle barrier, done status=0x%08x, IRQ hold & clear verified\n", st);
    }
  }

  // Test 3: Hub Xbar Dual-Channel Scheme A 256b -> 2x128b/cyc (CH0 + CH1) under random backpressure!
  {
    std::mt19937 rng(0x5C4E3AA1U);
    // Drive OP_BOOT_WGT_LOAD config into xbar via direct hub_cfg_word (override temporarily by driving seq idle & xbar)
    // Better: launch real OP_BOOT_WGT_LOAD descriptor through desc_seq so desc_seq configures xbar naturally!
    uint32_t bdesc[8] = {};
    bdesc[0] = 1U /*OP_BOOT_WGT_LOAD*/ | (3U << 11) /*ch0+ch1*/ | (1U << 20) /*last*/;
    bdesc[3] = 0x0U; bdesc[4] = 0x0U; bdesc[5] = 0x40000U;
    bdesc[6] = 16U; // 16 x 64B beats -> 32 x 256b PS beats -> 32 x 128b to CH0 + 32 x 128b to CH1 (= 8 x 64B each!)
    bdesc[7] = 3U;  // boot_dst_ch_mask = CH0+CH1
    axil.write_desc_ram(1, bdesc);
    axil.write32(csr::DESC_CFG, (1U << 16) | 1U);
    axil.write32(csr::CTRL, 0x1U);

    // Wait for PS read req from desc_seq
    bool got_ps_req = false;
    for (int c = 0; c < 60 && !got_ps_req; ++c) {
      eval_all();
      if (seq_dut.o_ps_rd_req_valid && seq_dut.i_ps_rd_req_ready) got_ps_req = true;
      tick();
    }
    if (!got_ps_req) { std::fprintf(stderr, "[FAIL][w3a:Boot_PS_Req] No PS read req emitted!\n"); ok = false; }

    // Stream 32 x 256b beats into xbr_dut.i_ps_rd_ret_data with independent random backpressure on CH0 & CH1!
    std::vector<std::array<uint32_t, 4>> exp_ch0, exp_ch1, got_ch0, got_ch1;
    for (int b = 0; b < 32; ++b) {
      exp_ch0.push_back({rng(), rng(), rng(), rng()});
      exp_ch1.push_back({rng(), rng(), rng(), rng()});
    }
    size_t tx_i = 0;
    for (int c = 0; c < 400 && (got_ch0.size() < 32 || got_ch1.size() < 32); ++c) {
      xbr_dut.m_axis_act_ch0_tready = ((rng() % 4U) != 0U) ? 1 : 0;
      xbr_dut.m_axis_act_ch1_tready = ((rng() % 3U) != 0U) ? 1 : 0;
      if (tx_i < 32) {
        xbr_dut.i_ps_rd_ret_valid = 1;
        for (int w = 0; w < 4; ++w) {
          xbr_dut.i_ps_rd_ret_data[w]     = exp_ch0[tx_i][w];
          xbr_dut.i_ps_rd_ret_data[w + 4] = exp_ch1[tx_i][w];
        }
        xbr_dut.i_ps_rd_ret_last = (tx_i == 31) ? 1 : 0;
      } else {
        xbr_dut.i_ps_rd_ret_valid = 0;
      }
      eval_all();
      bool ps_hs = xbr_dut.i_ps_rd_ret_valid && xbr_dut.o_ps_rd_ret_ready;
      bool c0_hs = xbr_dut.m_axis_act_ch0_tvalid && xbr_dut.m_axis_act_ch0_tready;
      bool c1_hs = xbr_dut.m_axis_act_ch1_tvalid && xbr_dut.m_axis_act_ch1_tready;
      std::array<uint32_t, 4> d0{}, d1{};
      if (c0_hs) for (int w = 0; w < 4; ++w) d0[w] = xbr_dut.m_axis_act_ch0_tdata[w];
      if (c1_hs) for (int w = 0; w < 4; ++w) d1[w] = xbr_dut.m_axis_act_ch1_tdata[w];
      tick();
      if (ps_hs) ++tx_i;
      if (c0_hs) got_ch0.push_back(d0);
      if (c1_hs) got_ch1.push_back(d1);
    }
    if (got_ch0 != exp_ch0 || got_ch1 != exp_ch1) {
      std::fprintf(stderr, "[FAIL][w3a:Xbar_SchemeA] ch0=%zu/32 ch1=%zu/32 mismatch!\n", got_ch0.size(), got_ch1.size());
      ok = false;
    } else {
      std::printf("[PASS][w3a:Xbar_SchemeA] Dual-Ch 256b->2x128b/cyc w/ indep random BP (32+32 beats, 0 errs)\n");
    }
  }

  // Test 4 (#268): 20-bit STEP_POS_HI (0x0078) + KV_HEAD_STRIDE (0x007C) + 512b cmd_pkt + ShortConv pos=65536
  {
    constexpr uint16_t CSR_STEP_POS_HI    = 0x0078;
    constexpr uint16_t CSR_KV_HEAD_STRIDE = 0x007C;
    axil.write32(csr::CTRL, 0x2U); // soft_rst
    for (int i = 0; i < 4; ++i) tick();
    // Default after reset is 0
    uint32_t hi_def = axil.read32(CSR_STEP_POS_HI);
    uint32_t st_def = axil.read32(CSR_KV_HEAD_STRIDE);
    if (hi_def != 0U || st_def != 0U) {
      std::fprintf(stderr, "[FAIL][w3a:LongCtx_Def] hi=0x%08x stride=0x%08x\n", hi_def, st_def);
      ok = false;
    }
    // Write 256K LFM2.5 values: pos=0x3FFF7 (262135), kv_len=0x3FFF8 (262136), stride=655616
    axil.write32(csr::STEP_POS, (0xFFF8U << 16) | 0xFFF7U);
    axil.write32(CSR_STEP_POS_HI, (0x3U << 16) | 0x3U);
    axil.write32(CSR_KV_HEAD_STRIDE, 655616U);
    // Verify persistence across soft_rst (like STEP_POS)
    axil.write32(csr::CTRL, 0x2U);
    for (int i = 0; i < 4; ++i) tick();
    if (axil.read32(CSR_STEP_POS_HI) != 0x00030003U || axil.read32(CSR_KV_HEAD_STRIDE) != 655616U) {
      std::fprintf(stderr, "[FAIL][w3a:LongCtx_Persist] CSR not preserved across soft_rst!\n");
      ok = false;
    }
    // Dispatch OP_FA2_ATTN (flag_use_csr_step=1, ch_mask=7)
    uint32_t fdesc[8] = {};
    fdesc[0] = 7U | (7U << 11) | (1U << 20) | (1U << 23); // OP_FA2_ATTN, ch_mask=7, last=1, use_csr_step=1
    fdesc[1] = 2048U | (256U << 16);
    fdesc[2] = 256U | (256U << 16);
    axil.write_desc_ram(2, fdesc);
    axil.write32(csr::DESC_CFG, (1U << 16) | 2U);
    axil.write32(csr::CTRL, 0x5U);
    std::array<std::vector<std::array<uint32_t, 4>>, 3> fcmds;
    for (int cyc = 0; cyc < 100; ++cyc) {
      eval_all();
      auto cap = [&](int ch, uint8_t v, uint8_t r, const VlWide<4>& d) {
        if (v && r) fcmds[ch].push_back({d[0], d[1], d[2], d[3]});
      };
      cap(0, seq_dut.m_axis_cmd_ch0_tvalid, seq_dut.m_axis_cmd_ch0_tready, seq_dut.m_axis_cmd_ch0_tdata);
      cap(1, seq_dut.m_axis_cmd_ch1_tvalid, seq_dut.m_axis_cmd_ch1_tready, seq_dut.m_axis_cmd_ch1_tdata);
      cap(2, seq_dut.m_axis_cmd_ch2_tvalid, seq_dut.m_axis_cmd_ch2_tready, seq_dut.m_axis_cmd_ch2_tdata);
      tick();
      if (fcmds[0].size() == 4 && fcmds[1].size() == 4 && fcmds[2].size() == 4) break;
    }
    bool lc_ok = true;
    for (int ch = 0; ch < 3; ++ch) {
      if (fcmds[ch].size() != 4) { lc_ok = false; break; }
      uint32_t pos_lo  = (fcmds[ch][0][2] >> 16) & 0xFFFFU;
      uint32_t kvl_lo  = fcmds[ch][0][3] & 0xFFFFU;
      uint32_t pos_hi  = (fcmds[ch][3][2] >> 24) & 0xFU;
      uint32_t kvl_hi  = (fcmds[ch][3][2] >> 28) & 0xFU;
      uint32_t stride  = fcmds[ch][3][3];
      if (pos_lo != 0xFFF7U || kvl_lo != 0xFFF8U || pos_hi != 3U || kvl_hi != 3U || stride != 655616U) {
        std::fprintf(stderr, "[FAIL][w3a:LongCtx_FA2] ch=%d pos=0x%x_%04x kvl=0x%x_%04x stride=%u\n",
                     ch, pos_hi, pos_lo, kvl_hi, kvl_lo, stride);
        lc_ok = false;
      }
    }
    // Check OP_FUSED_SHORTCONV at pos=65536 (pos_lo=0, pos_hi=1) -> sc_clr_pos0 (bit 24) MUST be 0!
    axil.write32(csr::CTRL, 0x2U);
    for (int i = 0; i < 4; ++i) tick();
    axil.write32(csr::STEP_POS, (0x0001U << 16) | 0x0000U);
    axil.write32(CSR_STEP_POS_HI, (0x1U << 16) | 0x1U);
    uint32_t sdesc[8] = {};
    sdesc[0] = 9U | (7U << 11) | (1U << 20) | (1U << 23); // OP_FUSED_SHORTCONV
    sdesc[1] = 2048U | (768U << 16);
    sdesc[2] = 768U | (512U << 16);
    axil.write_desc_ram(3, sdesc);
    axil.write32(csr::DESC_CFG, (1U << 16) | 3U);
    axil.write32(csr::CTRL, 0x5U);
    std::array<std::vector<std::array<uint32_t, 4>>, 3> scmds;
    for (int cyc = 0; cyc < 100; ++cyc) {
      eval_all();
      auto cap = [&](int ch, uint8_t v, uint8_t r, const VlWide<4>& d) {
        if (v && r) scmds[ch].push_back({d[0], d[1], d[2], d[3]});
      };
      cap(0, seq_dut.m_axis_cmd_ch0_tvalid, seq_dut.m_axis_cmd_ch0_tready, seq_dut.m_axis_cmd_ch0_tdata);
      cap(1, seq_dut.m_axis_cmd_ch1_tvalid, seq_dut.m_axis_cmd_ch1_tready, seq_dut.m_axis_cmd_ch1_tdata);
      cap(2, seq_dut.m_axis_cmd_ch2_tvalid, seq_dut.m_axis_cmd_ch2_tready, seq_dut.m_axis_cmd_ch2_tdata);
      tick();
      if (scmds[0].size() == 4 && scmds[1].size() == 4 && scmds[2].size() == 4) break;
    }
    for (int ch = 0; ch < 3; ++ch) {
      if (scmds[ch].size() != 4 || ((scmds[ch][2][0] >> 24) & 1U) != 0U) {
        std::fprintf(stderr, "[FAIL][w3a:LongCtx_SC65536] ch=%d sc_cfg=0x%08x\n",
                     ch, scmds[ch].size() >= 3 ? scmds[ch][2][0] : 0U);
        lc_ok = false;
      }
    }
    if (!lc_ok) ok = false;
    else std::printf("[PASS][w3a:LongCtx_1M] 20b pos/kv_len + 32b kv_head_stride + ShortConv pos=65536 non-reset verified\n");
  }

  // Test 5 (R06-Q9): 40-bit CH2_BASE CSR -> o_ch2_base (16 KiB aligned) -> desc_seq relocation
  //   - Boot & MoE bias (base_ch2_beat != 0) MUST add i_ch2_base!
  //   - EMB_LOOKUP (EMB_BASE_LO/HI) MUST stay 40-bit absolute (NO double-add of i_ch2_base)!
  {
    bool t5_ok = true;
    axil.write32(csr::CTRL, 0x2U); // soft_rst
    for (int i = 0; i < 4; ++i) tick();
    if (csr_dut.o_ch2_base != 0ULL) {
      std::fprintf(stderr, "[FAIL][w3a:CH2_BASE_Def] exp=0 got=0x%llx\n",
                   static_cast<unsigned long long>(csr_dut.o_ch2_base));
      t5_ok = false;
    }
    // Write unaligned low 14 bits (0x3FFF) -> hardware MUST mask to 16 KiB boundary (0x08_0010_0000)!
    axil.write32(csr::CH2_BASE_LO, 0x00103FFFU);
    axil.write32(csr::CH2_BASE_HI, 0x00000008U);
    tick();
    const uint64_t exp_ch2 = 0x0800100000ULL;
    if (csr_dut.o_ch2_base != exp_ch2) {
      std::fprintf(stderr, "[FAIL][w3a:CH2_BASE_Align] exp=0x%llx got=0x%llx\n",
                   static_cast<unsigned long long>(exp_ch2),
                   static_cast<unsigned long long>(csr_dut.o_ch2_base));
      t5_ok = false;
    }

    auto capture_ps_req_addr = [&](uint16_t desc_idx, const uint32_t dwords[8], uint64_t& out_addr) -> bool {
      axil.write32(csr::CTRL, 0x2U); // soft_rst
      for (int i = 0; i < 4; ++i) tick();
      axil.write_desc_ram(desc_idx, dwords);
      axil.write32(csr::DESC_CFG, (1U << 16) | desc_idx);
      axil.write32(csr::CTRL, 0x1U);
      for (int c = 0; c < 80; ++c) {
        eval_all();
        if (seq_dut.o_ps_rd_req_valid && seq_dut.i_ps_rd_req_ready) {
          out_addr = static_cast<uint64_t>(seq_dut.o_ps_rd_req_pkt[0]) |
                     (static_cast<uint64_t>(seq_dut.o_ps_rd_req_pkt[1] & 0xFFU) << 32);
          tick();
          return true;
        }
        tick();
      }
      return false;
    };

    // 5a. OP_BOOT_WGT_LOAD with base_ch2_beat = 0x8000 (+0x20_0000) -> 0x08_0030_0000
    uint32_t bd[8] = {};
    bd[0] = 1U | (3U << 11) | (1U << 20);
    bd[5] = 0x8000U;
    bd[6] = 16U;
    bd[7] = 3U;
    uint64_t got_boot_addr = 0;
    if (!capture_ps_req_addr(4, bd, got_boot_addr) || got_boot_addr != 0x0800300000ULL) {
      std::fprintf(stderr, "[FAIL][w3a:CH2_BASE_Boot] exp=0x0800300000 got=0x%010llx\n",
                   static_cast<unsigned long long>(got_boot_addr));
      t5_ok = false;
    }

    // 5b. OP_LOAD_HUB_GAMMA (MoE bias: flag_moe_asym=1, base_ch2_beat=0x03F00000) -> 0x08_FC10_0000
    uint32_t md[8] = {};
    md[0] = 2U | (7U << 11) | (1U << 20) | (1U << 22); // OP_LOAD_HUB_GAMMA + flag_moe_asym + last
    md[5] = 0x03F00000U;
    md[6] = 8U;
    uint64_t got_moe_addr = 0;
    if (!capture_ps_req_addr(5, md, got_moe_addr) || got_moe_addr != 0x08FC100000ULL) {
      std::fprintf(stderr, "[FAIL][w3a:CH2_BASE_MoEBias] exp=0x08fc100000 got=0x%010llx\n",
                   static_cast<unsigned long long>(got_moe_addr));
      t5_ok = false;
    }

    // 5c. OP_EMB_LOOKUP (EMB_BASE=0x0A_1000_0000, tok=3, K=1024 BF16 -> +0x1800 = 0x0A_1000_1800 absolute!)
    axil.write32(csr::EMB_BASE_LO, 0x10000000U);
    axil.write32(csr::EMB_BASE_HI, 0x0000000AU);
    axil.write32(csr::STEP_TOK_ID, 3U);
    axil.write32(csr::STEP_BATCH,  1U);
    uint32_t ed[8] = {};
    ed[0] = 4U | (3U << 7) | (7U << 11) | (1U << 20) | (1U << 23); // OP_EMB_LOOKUP, BF16, use_csr_step
    ed[1] = 1024U;
    ed[6] = 128U;
    ed[7] = (1U << 15); // emb_is_bf16
    uint64_t got_emb_addr = 0;
    if (!capture_ps_req_addr(6, ed, got_emb_addr) || got_emb_addr != 0x0A10001800ULL) {
      std::fprintf(stderr, "[FAIL][w3a:CH2_BASE_EmbAbs] exp=0x0a10001800 got=0x%010llx\n",
                   static_cast<unsigned long long>(got_emb_addr));
      t5_ok = false;
    }

    if (!t5_ok) ok = false;
    else std::printf("[PASS][w3a:CH2_BASE_Reloc] 16KiB mask=0x08_0010_0000 | Boot=0x08_0030_0000 | MoEBias=0x08_FC10_0000 | EmbAbs=0x0A_1000_1800\n");
  }

  return ok ? 0 : 1;
}
