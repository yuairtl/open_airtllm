// Zero-FSM AXI4-Lite CSR bank, 4-BRAM resident descriptor RAM, perf counters, and level IRQ.
// RTL_STRUCTURE: behavioral
// RTL_CHILD_INSTANCE_SITES: 0
module airtllm_hub_csr_axil_reg (
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic         i_clk,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic         i_rst_n,
  // Unified AXI4-Lite CSR slave (16b addr, 32b data).
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic [15:0]  s_axi_ctrl_awaddr,
  /* verilator lint_off UNUSEDSIGNAL */
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic [2:0]   s_axi_ctrl_awprot,
  /* verilator lint_on UNUSEDSIGNAL */
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         s_axi_ctrl_awvalid,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         s_axi_ctrl_awready,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic [31:0]  s_axi_ctrl_wdata,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic [3:0]   s_axi_ctrl_wstrb,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         s_axi_ctrl_wvalid,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         s_axi_ctrl_wready,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [1:0]   s_axi_ctrl_bresp,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         s_axi_ctrl_bvalid,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         s_axi_ctrl_bready,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic [15:0]  s_axi_ctrl_araddr,
  /* verilator lint_off UNUSEDSIGNAL */
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic [2:0]   s_axi_ctrl_arprot,
  /* verilator lint_on UNUSEDSIGNAL */
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         s_axi_ctrl_arvalid,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         s_axi_ctrl_arready,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [31:0]  s_axi_ctrl_rdata,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [1:0]   s_axi_ctrl_rresp,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         s_axi_ctrl_rvalid,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         s_axi_ctrl_rready,
  // Boot descriptor DMA load from u_hub_xbar (128b) and TopK mirror snoop.
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         s_axis_desc_load_tvalid,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         s_axis_desc_load_tready,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic [127:0] s_axis_desc_load_tdata,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         s_axis_desc_load_tlast,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         i_topk_snoop_valid,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic [127:0] i_topk_snoop_data,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         i_topk_snoop_last,
  // Level-held IRQ out (2FF-synced to 100M in BD wrapper).
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         o_irq,
  // Interface to u_desc_seq.
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         i_desc_rd_en,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic [8:0]   i_desc_rd_addr,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         o_csr_cmd_valid,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [255:0] o_csr_cmd_word,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         o_csr_start_pulse,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         o_csr_soft_rst,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [295:0] o_csr_step_bus,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic [63:0]  i_seq_stat_word,
  // Registered 40-bit 16 KiB-aligned CH2 PS-DDR4 relocation base (reset 40'd0).
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [39:0]  o_ch2_base
);
  localparam bit [1:0]  AXIL_RESP_OKAY  = 2'b00;
  localparam bit [1:0]  PERF_KIND_DSP   = 2'd1;
  localparam bit [1:0]  PERF_KIND_DMA   = 2'd2;
  localparam bit [1:0]  PERF_KIND_ERR   = 2'd3;
  localparam bit [7:0]  ERR_CODE_WDT    = 8'hEE;
  localparam bit [2:0]  TOPK_LAST_BEAT  = 3'd7;
  localparam bit [31:0] DEF_STEP_BATCH  = 32'h0000_0001;

  // Replicated Stage-2 local reset leaves (8 x <=179 FFs each -> crushes #2 RSTC 765 -> <=179).
  (* CLOCK_BUFFER_TYPE = "NONE", equivalent_register_removal = "no",
     shreg_extract = "no", keep = "true" *)
  logic [7:0] local_rst_n_rep_q;

  logic rst_released_q;

  // AXI4-Lite slave handshake registers (registered write-exec + 2-stage scalar & BRAM readback).
  logic        aw_captured_q;
  logic        w_captured_q;
  logic        wr_exec_q;
  logic        bvalid_q;
  logic        rvalid_q;
  logic        ar_sc_s0_q;
  logic        ar_sc_s1_q;
  logic [2:0]  ar_sc_mode_q;
  logic        ar_topk_s1_q;
  logic        ar_topk_s2_q;
  logic        ar_desc_s1_q;
  logic        ar_desc_s2_q;
  logic [2:0]  ar_desc_word_sel_q;

  (* direct_reset = "no", extract_reset = "no" *)
  logic [11:0] awaddr_q;
  (* direct_reset = "no", extract_reset = "no" *)
  logic        aw_is_desc_q;
  (* direct_reset = "no", extract_reset = "no" *)
  logic        aw_is_scalar_q;
  (* direct_reset = "no", extract_reset = "no" *)
  logic [31:0] wdata_q;
  (* direct_reset = "no", extract_reset = "no" *)
  logic [3:0]  wstrb_q;
  (* direct_reset = "no", extract_reset = "no",
     equivalent_register_removal = "no", shreg_extract = "no" *)
  logic [2:0]  ar_word_idx_lo_q;
  (* direct_reset = "no", extract_reset = "no",
     equivalent_register_removal = "no", shreg_extract = "no" *)
  logic [2:0]  ar_word_idx_hi_q;
  (* direct_reset = "no", extract_reset = "no" *)
  logic [31:0] rd_g0_q;
  (* direct_reset = "no", extract_reset = "no" *)
  logic [31:0] rd_g1_q;
  (* direct_reset = "no", extract_reset = "no" *)
  logic [31:0] rd_g2_q;
  (* direct_reset = "no", extract_reset = "no" *)
  logic [31:0] rd_g3_q;
  (* direct_reset = "no", extract_reset = "no" *)
  logic [31:0] rdata_q;

  // Control, status, IRQ, WDT, and sequencer command registers (all use FDRE R/S pin).
  logic        irq_en_q;
  logic        irq_pending_q;
  logic        irq_out_q;
  logic        done_sticky_q;
  logic        err_sticky_q;
  logic [7:0]  err_code_q;
  logic [31:0] err_detail_q;
  logic        start_pulse_q;
  logic        soft_rst_pulse_q;
  logic        spec_rollback_pulse_q;
  logic        boot_desc_load_pulse_q;
  logic        gamma_load_pulse_q;
  logic        wdt_timeout_pulse_q;
  logic        desc_dma_done_pulse_q;
  logic        csr_cmd_v1_q;
  logic        csr_cmd_valid_q;
  logic [31:0] wdt_cnt_q;

  // Read-only snapshots of sequencer status (F2 rule: dbg_state_q only from i_seq_stat_word[7:4]).
  logic        seq_busy_q;
  logic [3:0]  seq_dbg_state_q;
  logic [8:0]  seq_desc_idx_q;

  // Software-programmable CSR configuration registers.
  logic [31:0] desc_cfg_q;
  logic [31:0] step_tok_id_q;
  logic [31:0] step_pos_q;
  logic [31:0] step_batch_q;
  logic [31:0] rms_eps_q;
  logic [31:0] emb_base_lo_q;
  logic [31:0] emb_base_hi_q;
  logic [31:0] ocm_base_lo_q;
  logic [31:0] ocm_base_hi_q;
  logic [31:0] ch2_base_lo_q;
  logic [31:0] ch2_base_hi_q;
  logic [31:0] desc_ddr_lo_q;
  logic [30:0] desc_ddr_hi_q;
  logic [31:0] lmh_split_lo_q;
  logic [31:0] lmh_split_hi_q;
  logic [31:0] vocab_size_q;
  logic [31:0] wdt_limit_q;
  logic [31:0] gamma_ddr_lo_q;
  logic [30:0] gamma_ddr_hi_q;
  logic [31:0] step_pos_hi_q;
  logic [31:0] kv_head_stride_q;
  logic        dma_sel_desc_q;
  // Pre-registered step-bus fields (eliminates comb mux/reduction on o_csr_step_bus).
  logic        ocm_hi_nz_q;
  logic [31:0] dma_src_16b_q;
  logic [3:0]  dma_src_hi4_q;
  logic [15:0] dma_xfer_cnt_q;

  // Performance counters (resettable via dedicated FDRE R pins in Partitions 1 & 2).
  logic [63:0] perf_cyc_q;
  logic [31:0] perf_dsp_act_q;
  logic [31:0] perf_dma_stall_q;
  logic [31:0] perf_ch2_wait_q;
  logic [31:0] perf_nq_cyc_q;

  // Boot descriptor DMA write pointers and TopK mirror write index.
  logic [8:0]  dma_wr_addr_q;
  logic        dma_half_q;
  logic [2:0]  topk_snoop_idx_q;

  // 4.0 BRAM36 resident 512x256b descriptor RAM (4 x 512x64b byte-writeable SDP banks).
  (* ram_style = "block" *)
  logic [63:0] desc_ram_b0 [0:511];
  (* ram_style = "block" *)
  logic [63:0] desc_ram_b1 [0:511];
  (* ram_style = "block" *)
  logic [63:0] desc_ram_b2 [0:511];
  (* ram_style = "block" *)
  logic [63:0] desc_ram_b3 [0:511];

  // 2-stage BRAM36 output pipeline (DOA_REG=1: NO keep on desc_rd_b*_q / desc_rd_b*_s2_q).
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [63:0] desc_rd_b0_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [63:0] desc_rd_b1_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [63:0] desc_rd_b2_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [63:0] desc_rd_b3_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [63:0] desc_rd_b0_s2_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [63:0] desc_rd_b1_s2_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [63:0] desc_rd_b2_s2_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [63:0] desc_rd_b3_s2_q;

  // Global TopK-16 CSR readback mirror (8 x 128b distributed LUTRAM + 32b 2-stage read pipe).
  (* ram_style = "distributed" *)
  logic [127:0] topk_mirror_mem [0:7];
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [31:0]  topk_rd_s1_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [31:0]  topk_rd_s2_q;

  // Internal combinational handshake, decode, and BRAM port signals.
  logic         aw_fire;
  logic         w_fire;
  logic         wr_arm;
  logic         wr_is_ctrl;
  logic         wr_is_desc_ddr_hi;
  logic         wr_is_gamma_ddr_hi;
  logic         wr_ctrl_start;
  logic         wr_ctrl_soft_clr;
  logic         soft_clr_hold;
  logic         wr_ctrl_irq_clr;
  logic         wr_ctrl_perf_clr;
  logic         wr_ctrl_rollback;
  logic         wr_desc_dma_go;
  logic         wr_gamma_dma_go;

  logic         ar_fire;
  logic         ar_is_desc_ram;
  logic         ar_is_topk_win;
  logic [2:0]   ar_topk_row_sel;
  logic [127:0] topk_row_rd;
  logic [31:0]  topk_word_rd;
  logic         desc_dma_fire;
  logic         desc_rd_fire;
  logic [8:0]   desc_rd_addr;
  logic [8:0]   desc_wr_addr;
  logic [7:0]   b0_we;
  logic [7:0]   b1_we;
  logic [7:0]   b2_we;
  logic [7:0]   b3_we;
  logic [63:0]  b0_wr_val;
  logic [63:0]  b1_wr_val;
  logic [63:0]  b2_wr_val;
  logic [63:0]  b3_wr_val;

  logic         stat_busy;
  logic         stat_done;
  logic         stat_err;
  logic         stat_boot_dma_act;
  logic [3:0]   stat_dbg_state;
  logic [7:0]   stat_err_code;
  logic [8:0]   stat_desc_idx;
  logic         stat_evt_valid;
  logic         stat_ch2_wait;
  logic         stat_nq_active;
  logic [1:0]   stat_evt_kind;
  logic [31:0]  stat_evt_val;
  logic         stat_ocm_err;
  logic         stat_moe_act;
  logic         wdt_hit;
  logic         err_rise;

  logic [31:0]  status_word;
  logic [31:0]  rd_g0_val;
  logic [31:0]  rd_g1_val;
  logic [31:0]  rd_g2_val;
  logic [31:0]  rd_g3_val;
  logic [31:0]  desc_ram_rd_val;
  logic [7:0]   next_ocm_hi_lo8;
  logic [27:0]  next_desc_lo_hi28;
  logic [23:0]  next_desc_hi_lo24;
  logic [27:0]  next_gamma_lo_hi28;
  logic [23:0]  next_gamma_hi_lo24;

  // Replicated Stage-2 local reset registers (input already synchronous to clk_hp).
  // rtl-quality: allow sequential-block-without-reset -- Stage-2 replicated local reset leaves
  always_ff @(posedge i_clk) begin
    local_rst_n_rep_q <= {8{i_rst_n}};
  end

  // Unpack sequencer status word (F2: dbg_state_q arrives pre-registered in [7:4]).
  assign stat_busy         = i_seq_stat_word[0];
  assign stat_done         = i_seq_stat_word[1];
  assign stat_err          = i_seq_stat_word[2];
  assign stat_boot_dma_act = i_seq_stat_word[3];
  assign stat_dbg_state    = i_seq_stat_word[7:4];
  assign stat_err_code     = i_seq_stat_word[15:8];
  assign stat_desc_idx     = i_seq_stat_word[24:16];
  assign stat_evt_valid    = i_seq_stat_word[25];
  assign stat_ch2_wait     = i_seq_stat_word[26];
  assign stat_nq_active    = i_seq_stat_word[27];
  assign stat_evt_kind     = i_seq_stat_word[29:28];
  assign stat_evt_val      = i_seq_stat_word[61:30];
  assign stat_ocm_err      = i_seq_stat_word[62];
  assign stat_moe_act      = i_seq_stat_word[63];

  // AXI4-Lite slave channel handshakes (registered write-exec & 2-stage readback).
  assign s_axi_ctrl_awready = rst_released_q && (!aw_captured_q) && (!wr_exec_q) && (!bvalid_q);
  assign s_axi_ctrl_wready  = rst_released_q && (!w_captured_q) && (!wr_exec_q) && (!bvalid_q);
  assign s_axi_ctrl_bresp   = AXIL_RESP_OKAY;
  assign s_axi_ctrl_bvalid  = bvalid_q;

  assign s_axi_ctrl_arready = rst_released_q && (!rvalid_q) && (!ar_sc_s0_q) && (!ar_sc_s1_q) &&
      (!ar_topk_s1_q) && (!ar_topk_s2_q) && (!ar_desc_s1_q) && (!ar_desc_s2_q) && (!i_desc_rd_en);
  assign s_axi_ctrl_rdata   = rdata_q;
  assign s_axi_ctrl_rresp   = AXIL_RESP_OKAY;
  assign s_axi_ctrl_rvalid  = rvalid_q;

  assign aw_fire = s_axi_ctrl_awvalid && s_axi_ctrl_awready;
  assign w_fire  = s_axi_ctrl_wvalid && s_axi_ctrl_wready;
  assign wr_arm  = (aw_captured_q || aw_fire) && (w_captured_q || w_fire);

  assign wr_is_ctrl         = wr_exec_q && aw_is_scalar_q && (awaddr_q[4:0] == 5'd1);
  assign wr_is_desc_ddr_hi  = wr_exec_q && aw_is_scalar_q && (awaddr_q[4:0] == 5'd15);
  assign wr_is_gamma_ddr_hi = wr_exec_q && aw_is_scalar_q && (awaddr_q[4:0] == 5'd29);

  assign wr_ctrl_start    = wr_is_ctrl && wstrb_q[0] && wdata_q[0];
  assign wr_ctrl_soft_clr = wr_is_ctrl && wstrb_q[0] && wdata_q[1];
  assign soft_clr_hold    = wr_ctrl_soft_clr || soft_rst_pulse_q;
  assign wr_ctrl_irq_clr  = wr_is_ctrl && wstrb_q[0] && wdata_q[3];
  assign wr_ctrl_perf_clr = wr_is_ctrl && wstrb_q[0] && wdata_q[4];
  assign wr_ctrl_rollback = wr_is_ctrl && wstrb_q[0] && wdata_q[5];
  assign wr_desc_dma_go   = wr_is_desc_ddr_hi && wstrb_q[3] && wdata_q[31];
  assign wr_gamma_dma_go  = wr_is_gamma_ddr_hi && wstrb_q[3] && wdata_q[31];

  assign ar_fire         = s_axi_ctrl_arvalid && s_axi_ctrl_arready;
  assign ar_is_desc_ram  = (s_axi_ctrl_araddr[15:14] == 2'b01);
  assign ar_is_topk_win  = (s_axi_ctrl_araddr >= airtllm_pkg::CSR_ADDR_TOPK_BASE) &&
      (s_axi_ctrl_araddr <= airtllm_pkg::CSR_ADDR_TOPK_END);
  assign ar_topk_row_sel = s_axi_ctrl_araddr[6:4];
  assign topk_row_rd     = topk_mirror_mem[ar_topk_row_sel];

  assign s_axis_desc_load_tready = rst_released_q && (!wr_exec_q);
  assign desc_dma_fire           = s_axis_desc_load_tvalid && s_axis_desc_load_tready;

  // Watchdog expiry and single-shot rising error edge (prevents IRQ storm while in S_ERR).
  assign wdt_hit  = stat_busy && (wdt_limit_q != 32'd0) && (wdt_cnt_q >= wdt_limit_q);
  assign err_rise = (stat_err || stat_ocm_err || wdt_hit) && (!err_sticky_q);

  // Resident 4.0-BRAM write-port steering (AXI-Lite 32b write vs Boot DMA 128b write).
  always_comb begin
    desc_wr_addr = dma_wr_addr_q;
    b0_we        = 8'h00;
    b1_we        = 8'h00;
    b2_we        = 8'h00;
    b3_we        = 8'h00;
    b0_wr_val    = s_axis_desc_load_tdata[63:0];
    b1_wr_val    = s_axis_desc_load_tdata[127:64];
    b2_wr_val    = s_axis_desc_load_tdata[63:0];
    b3_wr_val    = s_axis_desc_load_tdata[127:64];

    if (wr_exec_q && aw_is_desc_q) begin
      desc_wr_addr = awaddr_q[11:3];
      b0_wr_val    = {wdata_q, wdata_q};
      b1_wr_val    = {wdata_q, wdata_q};
      b2_wr_val    = {wdata_q, wdata_q};
      b3_wr_val    = {wdata_q, wdata_q};
      case (awaddr_q[2:0])
        3'd0:    b0_we = {4'h0, wstrb_q};
        3'd1:    b0_we = {wstrb_q, 4'h0};
        3'd2:    b1_we = {4'h0, wstrb_q};
        3'd3:    b1_we = {wstrb_q, 4'h0};
        3'd4:    b2_we = {4'h0, wstrb_q};
        3'd5:    b2_we = {wstrb_q, 4'h0};
        3'd6:    b3_we = {4'h0, wstrb_q};
        default: b3_we = {wstrb_q, 4'h0};
      endcase
    end else if (desc_dma_fire) begin
      desc_wr_addr = dma_wr_addr_q;
      if (!dma_half_q) begin
        b0_we = 8'hFF;
        b1_we = 8'hFF;
      end else begin
        b2_we = 8'hFF;
        b3_we = 8'hFF;
      end
    end
  end

  // Resident 4.0-BRAM read-port arbitration (u_desc_seq priority, else AXI-Lite readback).
  assign desc_rd_fire = i_desc_rd_en || (ar_fire && ar_is_desc_ram);
  assign desc_rd_addr = i_desc_rd_en ? i_desc_rd_addr : s_axi_ctrl_araddr[13:5];

  // Status word and scalar CSR read mux (driven into registered rdata_q on ar_fire).
  assign status_word = {
      7'd0,
      seq_desc_idx_q,
      err_code_q,
      seq_dbg_state_q,
      irq_out_q,
      err_sticky_q,
      done_sticky_q,
      seq_busy_q
  };

  // Precompute exact-width next values for DMA/OCM CSR writes from pure-FF wdata_q/wstrb_q.
  assign next_ocm_hi_lo8 = wstrb_q[0] ? wdata_q[7:0] : ocm_base_hi_q[7:0];
  assign next_desc_lo_hi28 = {
      wstrb_q[3] ? wdata_q[31:24] : desc_ddr_lo_q[31:24],
      wstrb_q[2] ? wdata_q[23:16] : desc_ddr_lo_q[23:16],
      wstrb_q[1] ? wdata_q[15:8]  : desc_ddr_lo_q[15:8],
      wstrb_q[0] ? wdata_q[7:4]   : desc_ddr_lo_q[7:4]
  };
  assign next_desc_hi_lo24 = {
      wstrb_q[2] ? wdata_q[23:16] : desc_ddr_hi_q[23:16],
      wstrb_q[1] ? wdata_q[15:8]  : desc_ddr_hi_q[15:8],
      wstrb_q[0] ? wdata_q[7:0]   : desc_ddr_hi_q[7:0]
  };
  assign next_gamma_lo_hi28 = {
      wstrb_q[3] ? wdata_q[31:24] : gamma_ddr_lo_q[31:24],
      wstrb_q[2] ? wdata_q[23:16] : gamma_ddr_lo_q[23:16],
      wstrb_q[1] ? wdata_q[15:8]  : gamma_ddr_lo_q[15:8],
      wstrb_q[0] ? wdata_q[7:4]   : gamma_ddr_lo_q[7:4]
  };
  assign next_gamma_hi_lo24 = {
      wstrb_q[2] ? wdata_q[23:16] : gamma_ddr_hi_q[23:16],
      wstrb_q[1] ? wdata_q[15:8]  : gamma_ddr_hi_q[15:8],
      wstrb_q[0] ? wdata_q[7:0]   : gamma_ddr_hi_q[7:0]
  };

  // Stage-1 4x 8:1 scalar CSR readback groups from replicated ar_word_idx_{lo,hi}_q (0 MUXF8).
  always_comb begin
    case (ar_word_idx_lo_q)
      3'd0:    rd_g0_val = airtllm_pkg::CSR_VERSION_VALUE;
      3'd1:    rd_g0_val = {29'd0, irq_en_q, 2'd0};
      3'd2:    rd_g0_val = status_word;
      3'd3:    rd_g0_val = desc_cfg_q;
      3'd4:    rd_g0_val = step_tok_id_q;
      3'd5:    rd_g0_val = step_pos_q;
      3'd6:    rd_g0_val = step_batch_q;
      default: rd_g0_val = rms_eps_q;
    endcase

    case (ar_word_idx_lo_q)
      3'd0:    rd_g1_val = emb_base_lo_q;
      3'd1:    rd_g1_val = emb_base_hi_q;
      3'd2:    rd_g1_val = ocm_base_lo_q;
      3'd3:    rd_g1_val = ocm_base_hi_q;
      3'd4:    rd_g1_val = ch2_base_lo_q;
      3'd5:    rd_g1_val = ch2_base_hi_q;
      3'd6:    rd_g1_val = desc_ddr_lo_q;
      default: rd_g1_val = {1'b0, desc_ddr_hi_q[30:0]};
    endcase

    case (ar_word_idx_hi_q)
      3'd0:    rd_g2_val = lmh_split_lo_q;
      3'd1:    rd_g2_val = lmh_split_hi_q;
      3'd2:    rd_g2_val = vocab_size_q;
      3'd3:    rd_g2_val = wdt_limit_q;
      3'd4:    rd_g2_val = perf_cyc_q[31:0];
      3'd5:    rd_g2_val = perf_cyc_q[63:32];
      3'd6:    rd_g2_val = perf_dsp_act_q;
      default: rd_g2_val = perf_dma_stall_q;
    endcase

    case (ar_word_idx_hi_q)
      3'd0:    rd_g3_val = perf_ch2_wait_q;
      3'd1:    rd_g3_val = perf_nq_cyc_q;
      3'd2:    rd_g3_val = err_detail_q;
      3'd3:    rd_g3_val = airtllm_pkg::CSR_HW_CAPS_VALUE;
      3'd4:    rd_g3_val = gamma_ddr_lo_q;
      3'd5:    rd_g3_val = {1'b0, gamma_ddr_hi_q[30:0]};
      3'd6:    rd_g3_val = step_pos_hi_q;
      default: rd_g3_val = kv_head_stride_q;
    endcase

    case (s_axi_ctrl_araddr[3:2])
      2'b00:   topk_word_rd = topk_row_rd[63:32];
      2'b01:   topk_word_rd = topk_row_rd[31:0];
      2'b10:   topk_word_rd = topk_row_rd[127:96];
      default: topk_word_rd = topk_row_rd[95:64];
    endcase
  end

  always_comb begin
    case (ar_desc_word_sel_q)
      3'd0:    desc_ram_rd_val = desc_rd_b0_s2_q[31:0];
      3'd1:    desc_ram_rd_val = desc_rd_b0_s2_q[63:32];
      3'd2:    desc_ram_rd_val = desc_rd_b1_s2_q[31:0];
      3'd3:    desc_ram_rd_val = desc_rd_b1_s2_q[63:32];
      3'd4:    desc_ram_rd_val = desc_rd_b2_s2_q[31:0];
      3'd5:    desc_ram_rd_val = desc_rd_b2_s2_q[63:32];
      3'd6:    desc_ram_rd_val = desc_rd_b3_s2_q[31:0];
      default: desc_ram_rd_val = desc_rd_b3_s2_q[63:32];
    endcase
  end

  // Reset Partition 0 (local_rst_n_rep_q[0], 138 FFs): AXIL handshake, pulses, IRQ, WDT, DMA ptrs.
  always_ff @(posedge i_clk) begin
    if (!local_rst_n_rep_q[0]) begin
      rst_released_q         <= 1'b0;
      aw_captured_q          <= 1'b0;
      w_captured_q           <= 1'b0;
      wr_exec_q              <= 1'b0;
      bvalid_q               <= 1'b0;
      rvalid_q               <= 1'b0;
      ar_sc_s0_q             <= 1'b0;
      ar_sc_s1_q             <= 1'b0;
      ar_sc_mode_q           <= 3'd0;
      ar_topk_s1_q           <= 1'b0;
      ar_topk_s2_q           <= 1'b0;
      ar_desc_s1_q           <= 1'b0;
      ar_desc_s2_q           <= 1'b0;
      ar_desc_word_sel_q     <= 3'd0;
      irq_en_q               <= 1'b1;
      irq_pending_q          <= 1'b0;
      irq_out_q              <= 1'b0;
      done_sticky_q          <= 1'b0;
      err_sticky_q           <= 1'b0;
      err_code_q             <= 8'd0;
      err_detail_q           <= 32'd0;
      start_pulse_q          <= 1'b0;
      soft_rst_pulse_q       <= 1'b0;
      spec_rollback_pulse_q  <= 1'b0;
      boot_desc_load_pulse_q <= 1'b0;
      gamma_load_pulse_q     <= 1'b0;
      wdt_timeout_pulse_q    <= 1'b0;
      desc_dma_done_pulse_q  <= 1'b0;
      csr_cmd_v1_q           <= 1'b0;
      csr_cmd_valid_q        <= 1'b0;
      wdt_cnt_q              <= 32'd0;
      seq_busy_q             <= 1'b0;
      seq_dbg_state_q        <= 4'd0;
      seq_desc_idx_q         <= 9'd0;
      dma_wr_addr_q          <= 9'd0;
      dma_half_q             <= 1'b0;
      topk_snoop_idx_q       <= 3'd0;
    end else begin
      rst_released_q <= 1'b1;

      // One-cycle command pulses default low.
      start_pulse_q          <= wr_ctrl_start;
      soft_rst_pulse_q       <= wr_ctrl_soft_clr;
      spec_rollback_pulse_q  <= wr_ctrl_rollback;
      boot_desc_load_pulse_q <= wr_desc_dma_go;
      gamma_load_pulse_q     <= wr_gamma_dma_go;
      wdt_timeout_pulse_q    <= wdt_hit && (!err_sticky_q);
      desc_dma_done_pulse_q  <= desc_dma_fire && s_axis_desc_load_tlast &&
          (!wr_ctrl_soft_clr) && (!wr_desc_dma_go);
      csr_cmd_v1_q           <= i_desc_rd_en;
      csr_cmd_valid_q        <= csr_cmd_v1_q;

      // Capture sequencer status snapshots (F2: dbg_state_q isolated from live FSM).
      seq_busy_q      <= stat_busy || stat_boot_dma_act;
      seq_dbg_state_q <= stat_dbg_state;
      seq_desc_idx_q  <= stat_desc_idx;

      // AXI4-Lite registered write-exec handshake (eliminates wr_data/wr_strb/wr_addr bypass mux).
      if (wr_exec_q) begin
        wr_exec_q <= 1'b0;
        bvalid_q  <= 1'b1;
      end else if (wr_arm) begin
        aw_captured_q <= 1'b0;
        w_captured_q  <= 1'b0;
        wr_exec_q     <= 1'b1;
      end else begin
        if (aw_fire) begin
          aw_captured_q <= 1'b1;
        end
        if (w_fire) begin
          w_captured_q <= 1'b1;
        end
        if (bvalid_q && s_axi_ctrl_bready) begin
          bvalid_q <= 1'b0;
        end
      end

      // AXI4-Lite read channel registered scalar (0 MUXF8) & BRAM DOA_REG=1 response control.
      if (ar_fire) begin
        if (ar_is_desc_ram) begin
          ar_desc_s1_q       <= 1'b1;
          ar_desc_word_sel_q <= s_axi_ctrl_araddr[4:2];
        end else if (ar_is_topk_win) begin
          ar_topk_s1_q <= 1'b1;
        end else begin
          ar_sc_s0_q   <= 1'b1;
          ar_sc_mode_q <= {
              ((s_axi_ctrl_araddr[15:7] == 9'd0) && (s_axi_ctrl_araddr[1:0] == 2'd0)),
              s_axi_ctrl_araddr[6:5]
          };
        end
      end else if (ar_sc_s0_q) begin
        ar_sc_s0_q <= 1'b0;
        ar_sc_s1_q <= 1'b1;
      end else if (ar_sc_s1_q) begin
        ar_sc_s1_q <= 1'b0;
        rvalid_q   <= 1'b1;
      end else if (ar_topk_s1_q) begin
        ar_topk_s1_q <= 1'b0;
        ar_topk_s2_q <= 1'b1;
      end else if (ar_topk_s2_q) begin
        ar_topk_s2_q <= 1'b0;
        rvalid_q     <= 1'b1;
      end else if (ar_desc_s1_q) begin
        ar_desc_s1_q <= 1'b0;
        ar_desc_s2_q <= 1'b1;
      end else if (ar_desc_s2_q) begin
        ar_desc_s2_q <= 1'b0;
        rvalid_q     <= 1'b1;
      end else if (rvalid_q && s_axi_ctrl_rready) begin
        rvalid_q <= 1'b0;
      end

      if (wr_is_ctrl && wstrb_q[0]) begin
        irq_en_q <= wdata_q[2];
      end

      // Done, error, WDT, and level-held IRQ state.
      if (soft_clr_hold) begin
        done_sticky_q <= 1'b0;
        err_sticky_q  <= 1'b0;
        err_code_q    <= 8'd0;
        err_detail_q  <= 32'd0;
        irq_pending_q <= 1'b0;
        wdt_cnt_q     <= 32'd0;
      end else begin
        if (wr_ctrl_start || wr_desc_dma_go || wr_gamma_dma_go) begin
          done_sticky_q <= 1'b0;
          err_sticky_q  <= 1'b0;
          err_code_q    <= 8'd0;
          err_detail_q  <= 32'd0;
          wdt_cnt_q     <= 32'd0;
        end else begin
          if (stat_done) begin
            done_sticky_q <= 1'b1;
          end
          if (stat_err || stat_ocm_err) begin
            err_sticky_q <= 1'b1;
            err_code_q   <= stat_err_code;
          end else if (wdt_hit) begin
            err_sticky_q <= 1'b1;
            err_code_q   <= ERR_CODE_WDT;
            err_detail_q <= {24'd0, ERR_CODE_WDT};
          end
          if (stat_evt_valid && (stat_evt_kind == PERF_KIND_ERR)) begin
            err_detail_q <= stat_evt_val;
          end
          if (stat_busy) begin
            if (!wdt_hit) begin
              wdt_cnt_q <= wdt_cnt_q + 32'd1;
            end
          end else begin
            wdt_cnt_q <= 32'd0;
          end
        end

        // Level-held IRQ latch: set on done or rising error edge, cleared by CSR_CTRL[3]/soft_rst.
        if (wr_ctrl_irq_clr) begin
          irq_pending_q <= 1'b0;
        end else if (stat_done || err_rise) begin
          irq_pending_q <= 1'b1;
        end
      end

      // Registered level-held IRQ output gated by irq_en_q.
      if (soft_clr_hold || wr_ctrl_irq_clr) begin
        irq_out_q <= 1'b0;
      end else if (wr_is_ctrl && wstrb_q[0]) begin
        irq_out_q <= (irq_pending_q || stat_done || err_rise) && wdata_q[2];
      end else begin
        irq_out_q <= (irq_pending_q || stat_done || err_rise) && irq_en_q;
      end

      // Boot descriptor DMA 2x128b -> 256b packing pointers.
      if (wr_ctrl_soft_clr || wr_desc_dma_go) begin
        dma_wr_addr_q <= 9'd0;
        dma_half_q    <= 1'b0;
      end else if (desc_dma_fire) begin
        if (s_axis_desc_load_tlast) begin
          dma_wr_addr_q <= 9'd0;
          dma_half_q    <= 1'b0;
        end else if (!dma_half_q) begin
          dma_half_q <= 1'b1;
        end else begin
          dma_half_q    <= 1'b0;
          dma_wr_addr_q <= dma_wr_addr_q + 9'd1;
        end
      end

      // TopK snoop beat counter (8 beats = 16 entries).
      if (wr_ctrl_soft_clr) begin
        topk_snoop_idx_q <= 3'd0;
      end else if (i_topk_snoop_valid) begin
        if (i_topk_snoop_last || (topk_snoop_idx_q == TOPK_LAST_BEAT)) begin
          topk_snoop_idx_q <= 3'd0;
        end else begin
          topk_snoop_idx_q <= topk_snoop_idx_q + 3'd1;
        end
      end
    end
  end

  // Reset Partition 1 (local_rst_n_rep_q[1], 128 FFs): Performance counters group A.
  always_ff @(posedge i_clk) begin
    if (!local_rst_n_rep_q[1]) begin
      perf_cyc_q       <= 64'd0;
      perf_dsp_act_q   <= 32'd0;
      perf_dma_stall_q <= 32'd0;
    end else if (wr_ctrl_soft_clr || wr_ctrl_perf_clr || wr_ctrl_start) begin
      perf_cyc_q       <= 64'd0;
      perf_dsp_act_q   <= 32'd0;
      perf_dma_stall_q <= 32'd0;
    end else begin
      if (stat_busy) begin
        perf_cyc_q <= perf_cyc_q + 64'd1;
      end
      if (stat_evt_valid) begin
        if (stat_evt_kind == PERF_KIND_DSP) begin
          perf_dsp_act_q <= perf_dsp_act_q + stat_evt_val;
        end else if (stat_evt_kind == PERF_KIND_DMA) begin
          perf_dma_stall_q <= perf_dma_stall_q + stat_evt_val;
        end
      end
    end
  end

  // Reset Partition 2 (local_rst_n_rep_q[2], 64 FFs): Performance counters group B.
  always_ff @(posedge i_clk) begin
    if (!local_rst_n_rep_q[2]) begin
      perf_ch2_wait_q <= 32'd0;
      perf_nq_cyc_q   <= 32'd0;
    end else if (wr_ctrl_soft_clr || wr_ctrl_perf_clr || wr_ctrl_start) begin
      perf_ch2_wait_q <= 32'd0;
      perf_nq_cyc_q   <= 32'd0;
    end else if (stat_busy) begin
      if (stat_ch2_wait) begin
        perf_ch2_wait_q <= perf_ch2_wait_q + 32'd1;
      end
      if (stat_nq_active || stat_moe_act) begin
        perf_nq_cyc_q <= perf_nq_cyc_q + 32'd1;
      end
    end
  end

  // Reset Partition 3 (local_rst_n_rep_q[3], 160 FFs): CSR Bank A (desc_cfg .. rms_eps).
  always_ff @(posedge i_clk) begin
    if (!local_rst_n_rep_q[3]) begin
      desc_cfg_q    <= 32'd0;
      step_tok_id_q <= 32'd0;
      step_pos_q    <= 32'd0;
      step_batch_q  <= DEF_STEP_BATCH;
      rms_eps_q     <= airtllm_pkg::FP32_RMS_EPS_QWEN3;
    end else if (wr_exec_q && aw_is_scalar_q) begin
      case (awaddr_q[4:0])
        5'd3: begin
          for (int b = 0; b < 4; b = b + 1) begin
            if (wstrb_q[b]) desc_cfg_q[b * 8 +: 8] <= wdata_q[b * 8 +: 8];
          end
        end
        5'd4: begin
          for (int b = 0; b < 4; b = b + 1) begin
            if (wstrb_q[b]) step_tok_id_q[b * 8 +: 8] <= wdata_q[b * 8 +: 8];
          end
        end
        5'd5: begin
          for (int b = 0; b < 4; b = b + 1) begin
            if (wstrb_q[b]) step_pos_q[b * 8 +: 8] <= wdata_q[b * 8 +: 8];
          end
        end
        5'd6: begin
          for (int b = 0; b < 4; b = b + 1) begin
            if (wstrb_q[b]) step_batch_q[b * 8 +: 8] <= wdata_q[b * 8 +: 8];
          end
        end
        5'd7: begin
          for (int b = 0; b < 4; b = b + 1) begin
            if (wstrb_q[b]) rms_eps_q[b * 8 +: 8] <= wdata_q[b * 8 +: 8];
          end
        end
        default: begin
          // Offsets owned by other partitions.
        end
      endcase
    end
  end

  // Reset Partition 4 (local_rst_n_rep_q[4], 161 FFs): CSR Bank B (emb_base .. ch2_base_lo).
  always_ff @(posedge i_clk) begin
    if (!local_rst_n_rep_q[4]) begin
      emb_base_lo_q <= 32'd0;
      emb_base_hi_q <= 32'd0;
      ocm_base_lo_q <= airtllm_pkg::OCM_SAFE_BASE[31:0];
      ocm_base_hi_q <= {24'd0, airtllm_pkg::OCM_SAFE_BASE[39:32]};
      ocm_hi_nz_q   <= (airtllm_pkg::OCM_SAFE_BASE[39:32] != 8'd0);
      ch2_base_lo_q <= 32'd0;
    end else if (wr_exec_q && aw_is_scalar_q) begin
      case (awaddr_q[4:0])
        5'd8: begin
          for (int b = 0; b < 4; b = b + 1) begin
            if (wstrb_q[b]) emb_base_lo_q[b * 8 +: 8] <= wdata_q[b * 8 +: 8];
          end
        end
        5'd9: begin
          for (int b = 0; b < 4; b = b + 1) begin
            if (wstrb_q[b]) emb_base_hi_q[b * 8 +: 8] <= wdata_q[b * 8 +: 8];
          end
        end
        5'd10: begin
          for (int b = 0; b < 4; b = b + 1) begin
            if (wstrb_q[b]) ocm_base_lo_q[b * 8 +: 8] <= wdata_q[b * 8 +: 8];
          end
        end
        5'd11: begin
          for (int b = 0; b < 4; b = b + 1) begin
            if (wstrb_q[b]) ocm_base_hi_q[b * 8 +: 8] <= wdata_q[b * 8 +: 8];
          end
          ocm_hi_nz_q <= (next_ocm_hi_lo8 != 8'd0);
        end
        5'd12: begin
          for (int b = 0; b < 4; b = b + 1) begin
            if (wstrb_q[b]) ch2_base_lo_q[b * 8 +: 8] <= wdata_q[b * 8 +: 8];
          end
        end
        default: begin
          // Offsets owned by other partitions.
        end
      endcase
    end
  end

  // Reset Partition 5 (local_rst_n_rep_q[5], 160 FFs): CSR Bank C (ch2_base_hi .. wdt_limit).
  always_ff @(posedge i_clk) begin
    if (!local_rst_n_rep_q[5]) begin
      ch2_base_hi_q  <= 32'd0;
      lmh_split_lo_q <= 32'd0;
      lmh_split_hi_q <= 32'd0;
      vocab_size_q   <= 32'd0;
      wdt_limit_q    <= airtllm_pkg::CSR_DEFAULT_WDT_CYCLES;
    end else if (wr_exec_q && aw_is_scalar_q) begin
      case (awaddr_q[4:0])
        5'd13: begin
          for (int b = 0; b < 4; b = b + 1) begin
            if (wstrb_q[b]) ch2_base_hi_q[b * 8 +: 8] <= wdata_q[b * 8 +: 8];
          end
        end
        5'd16: begin
          for (int b = 0; b < 4; b = b + 1) begin
            if (wstrb_q[b]) lmh_split_lo_q[b * 8 +: 8] <= wdata_q[b * 8 +: 8];
          end
        end
        5'd17: begin
          for (int b = 0; b < 4; b = b + 1) begin
            if (wstrb_q[b]) lmh_split_hi_q[b * 8 +: 8] <= wdata_q[b * 8 +: 8];
          end
        end
        5'd18: begin
          for (int b = 0; b < 4; b = b + 1) begin
            if (wstrb_q[b]) vocab_size_q[b * 8 +: 8] <= wdata_q[b * 8 +: 8];
          end
        end
        5'd19: begin
          for (int b = 0; b < 4; b = b + 1) begin
            if (wstrb_q[b]) wdt_limit_q[b * 8 +: 8] <= wdata_q[b * 8 +: 8];
          end
        end
        default: begin
          // Offsets owned by other partitions.
        end
      endcase
    end
  end

  // Reset Partition 6 (local_rst_n_rep_q[6], 64 FFs): CSR Bank D (step_pos_hi, kv_head_stride).
  always_ff @(posedge i_clk) begin
    if (!local_rst_n_rep_q[6]) begin
      step_pos_hi_q    <= 32'd0;
      kv_head_stride_q <= 32'd0;
    end else if (wr_exec_q && aw_is_scalar_q) begin
      case (awaddr_q[4:0])
        5'd30: begin
          for (int b = 0; b < 4; b = b + 1) begin
            if (wstrb_q[b]) step_pos_hi_q[b * 8 +: 8] <= wdata_q[b * 8 +: 8];
          end
        end
        5'd31: begin
          for (int b = 0; b < 4; b = b + 1) begin
            if (wstrb_q[b]) kv_head_stride_q[b * 8 +: 8] <= wdata_q[b * 8 +: 8];
          end
        end
        default: begin
          // Offsets owned by other partitions.
        end
      endcase
    end
  end

  // Reset Partition 7 (local_rst_n_rep_q[7], 179 FFs): CSR Bank E (desc/gamma DMA base & xfer).
  always_ff @(posedge i_clk) begin
    if (!local_rst_n_rep_q[7]) begin
      desc_ddr_lo_q  <= 32'd0;
      desc_ddr_hi_q  <= 31'd0;
      gamma_ddr_lo_q <= 32'd0;
      gamma_ddr_hi_q <= 31'd0;
      dma_sel_desc_q <= 1'b0;
      dma_src_16b_q  <= 32'd0;
      dma_src_hi4_q  <= 4'd0;
      dma_xfer_cnt_q <= 16'd0;
    end else if (wr_exec_q && aw_is_scalar_q) begin
      case (awaddr_q[4:0])
        5'd14: begin
          for (int b = 0; b < 4; b = b + 1) begin
            if (wstrb_q[b]) desc_ddr_lo_q[b * 8 +: 8] <= wdata_q[b * 8 +: 8];
          end
          if (dma_sel_desc_q) begin
            dma_src_16b_q[27:0] <= next_desc_lo_hi28;
          end
        end
        5'd15: begin
          if (wstrb_q[0]) desc_ddr_hi_q[7:0]   <= wdata_q[7:0];
          if (wstrb_q[1]) desc_ddr_hi_q[15:8]  <= wdata_q[15:8];
          if (wstrb_q[2]) desc_ddr_hi_q[23:16] <= wdata_q[23:16];
          if (wstrb_q[3]) desc_ddr_hi_q[30:24] <= wdata_q[30:24];
          if (wstrb_q[3] && wdata_q[31]) begin
            dma_sel_desc_q <= 1'b1;
          end
          if ((wstrb_q[3] && wdata_q[31]) || dma_sel_desc_q) begin
            dma_src_16b_q  <= {next_desc_hi_lo24[3:0], desc_ddr_lo_q[31:4]};
            dma_src_hi4_q  <= next_desc_hi_lo24[7:4];
            dma_xfer_cnt_q <= next_desc_hi_lo24[23:8];
          end
        end
        5'd28: begin
          for (int b = 0; b < 4; b = b + 1) begin
            if (wstrb_q[b]) gamma_ddr_lo_q[b * 8 +: 8] <= wdata_q[b * 8 +: 8];
          end
          if (!dma_sel_desc_q) begin
            dma_src_16b_q[27:0] <= next_gamma_lo_hi28;
          end
        end
        5'd29: begin
          if (wstrb_q[0]) gamma_ddr_hi_q[7:0]   <= wdata_q[7:0];
          if (wstrb_q[1]) gamma_ddr_hi_q[15:8]  <= wdata_q[15:8];
          if (wstrb_q[2]) gamma_ddr_hi_q[23:16] <= wdata_q[23:16];
          if (wstrb_q[3]) gamma_ddr_hi_q[30:24] <= wdata_q[30:24];
          if (wstrb_q[3] && wdata_q[31]) begin
            dma_sel_desc_q <= 1'b0;
          end
          if ((wstrb_q[3] && wdata_q[31]) || (!dma_sel_desc_q)) begin
            dma_src_16b_q  <= {next_gamma_hi_lo24[3:0], gamma_ddr_lo_q[31:4]};
            dma_src_hi4_q  <= next_gamma_hi_lo24[7:4];
            dma_xfer_cnt_q <= next_gamma_hi_lo24[23:8];
          end
        end
        default: begin
          // Offsets owned by other partitions.
        end
      endcase
    end
  end

  // Isolated single-write-port 8 x 128b distributed LUTRAM TopK-16 CSR readback mirror.
  // rtl-quality: allow sequential-block-without-reset -- distributed LUTRAM TopK mirror
  always_ff @(posedge i_clk) begin
    if (i_topk_snoop_valid) begin
      topk_mirror_mem[topk_snoop_idx_q] <= i_topk_snoop_data;
    end
  end

  // Reset-free AXI-Lite payload capture and registered 2-stage readback mux.
  // rtl-quality: allow sequential-block-without-reset -- reset-free AXIL payload & readback
  always_ff @(posedge i_clk) begin
    if (ar_fire && ar_is_topk_win) begin
      topk_rd_s1_q <= topk_word_rd;
    end
    topk_rd_s2_q <= topk_rd_s1_q;

    if (aw_fire) begin
      awaddr_q       <= s_axi_ctrl_awaddr[13:2];
      aw_is_desc_q   <= (s_axi_ctrl_awaddr[15:14] == 2'b01);
      aw_is_scalar_q <= (s_axi_ctrl_awaddr[15:7] == 9'd0) && (s_axi_ctrl_awaddr[1:0] == 2'd0);
    end
    if (w_fire) begin
      wdata_q <= s_axi_ctrl_wdata;
      wstrb_q <= s_axi_ctrl_wstrb;
    end
    if (ar_fire) begin
      ar_word_idx_lo_q <= s_axi_ctrl_araddr[4:2];
      ar_word_idx_hi_q <= s_axi_ctrl_araddr[4:2];
    end

    // Stage-1 registered 4x 8:1 scalar groups from pure-FF ar_word_idx_q (0 MUXF8).
    if (ar_sc_s0_q) begin
      rd_g0_q <= rd_g0_val;
      rd_g1_q <= rd_g1_val;
      rd_g2_q <= rd_g2_val;
      rd_g3_q <= rd_g3_val;
    end

    // Stage-2 final AXI-Lite readback register (scalar 4:1, TopK BRAM 4:1, or Desc BRAM 8:1).
    if (ar_sc_s1_q) begin
      if (ar_sc_mode_q[2]) begin
        case (ar_sc_mode_q[1:0])
          2'd0:    rdata_q <= rd_g0_q;
          2'd1:    rdata_q <= rd_g1_q;
          2'd2:    rdata_q <= rd_g2_q;
          default: rdata_q <= rd_g3_q;
        endcase
      end else begin
        rdata_q <= 32'd0;
      end
    end else if (ar_topk_s2_q) begin
      rdata_q <= topk_rd_s2_q;
    end else if (ar_desc_s2_q) begin
      rdata_q <= desc_ram_rd_val;
    end
  end

  // 4.0 BRAM36 resident 512x256b descriptor RAM (4 x 512x64b SDP banks with hard DOA_REG=1).
  // rtl-quality: allow sequential-block-without-reset -- UG901 4.0 BRAM36 SDP DOA_REG=1 inference
  always_ff @(posedge i_clk) begin
    for (int i = 0; i < 8; i = i + 1) begin
      if (b0_we[i]) begin
        desc_ram_b0[desc_wr_addr][i * 8 +: 8] <= b0_wr_val[i * 8 +: 8];
      end
      if (b1_we[i]) begin
        desc_ram_b1[desc_wr_addr][i * 8 +: 8] <= b1_wr_val[i * 8 +: 8];
      end
      if (b2_we[i]) begin
        desc_ram_b2[desc_wr_addr][i * 8 +: 8] <= b2_wr_val[i * 8 +: 8];
      end
      if (b3_we[i]) begin
        desc_ram_b3[desc_wr_addr][i * 8 +: 8] <= b3_wr_val[i * 8 +: 8];
      end
    end

    if (desc_rd_fire) begin
      desc_rd_b0_q <= desc_ram_b0[desc_rd_addr];
      desc_rd_b1_q <= desc_ram_b1[desc_rd_addr];
      desc_rd_b2_q <= desc_ram_b2[desc_rd_addr];
      desc_rd_b3_q <= desc_ram_b3[desc_rd_addr];
    end
    desc_rd_b0_s2_q <= desc_rd_b0_q;
    desc_rd_b1_s2_q <= desc_rd_b1_q;
    desc_rd_b2_s2_q <= desc_rd_b2_q;
    desc_rd_b3_s2_q <= desc_rd_b3_q;
  end

  // Pure registered outputs (zero comb mux/reduction on o_csr_step_bus).
  assign o_irq             = irq_out_q;
  assign o_csr_cmd_valid   = csr_cmd_valid_q;
  assign o_csr_cmd_word    = {desc_rd_b3_s2_q, desc_rd_b2_s2_q, desc_rd_b1_s2_q, desc_rd_b0_s2_q};
  assign o_csr_start_pulse = start_pulse_q;
  assign o_csr_soft_rst    = soft_rst_pulse_q;
  assign o_ch2_base        = {ch2_base_hi_q[7:0], ch2_base_lo_q[31:14], 14'd0};

  assign o_csr_step_bus = {
      kv_head_stride_q,
      step_pos_hi_q[19:16],
      step_pos_hi_q[3:0],
      2'd0,
      desc_dma_done_pulse_q,
      dma_src_hi4_q,
      emb_base_hi_q[7:4],
      dma_xfer_cnt_q,
      dma_src_16b_q,
      ocm_hi_nz_q,
      ocm_base_lo_q[31:4],
      emb_base_hi_q[3:0],
      emb_base_lo_q[31:4],
      wdt_timeout_pulse_q,
      gamma_load_pulse_q,
      boot_desc_load_pulse_q,
      vocab_size_q[17:0],
      desc_cfg_q[25:16],
      desc_cfg_q[8:0],
      rms_eps_q,
      spec_rollback_pulse_q,
      step_batch_q[18],
      step_batch_q[17],
      step_batch_q[16],
      step_batch_q[9:8],
      step_batch_q[7:0],
      step_pos_q[31:16],
      step_pos_q[15:0],
      step_tok_id_q[17:0]
  };
endmodule
