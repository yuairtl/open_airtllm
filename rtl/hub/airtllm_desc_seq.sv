// Seven-state one-hot macro descriptor sequencer with 4-beat cmd and 3-beat evt serdes.
// RTL_STRUCTURE: behavioral
// RTL_CHILD_INSTANCE_SITES: 0
module airtllm_desc_seq (
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic         i_clk,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic         i_rst_n,
  // CSR interface from u_csr_axil_reg.
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         o_desc_rd_en,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [8:0]   o_desc_rd_addr,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         i_csr_cmd_valid,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic [255:0] i_csr_cmd_word,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         i_csr_start_pulse,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         i_csr_soft_rst,
  /* verilator lint_off UNUSEDSIGNAL */
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic [295:0] i_csr_step_bus,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic [39:0]  i_ch2_base,
  /* verilator lint_on UNUSEDSIGNAL */
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [63:0]  o_seq_stat_word,
  // 4-beat cmd out (128b) and 3-beat evt in (64b) for CH0/CH1/CH2.
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         m_axis_cmd_ch0_tvalid,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         m_axis_cmd_ch0_tready,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [127:0] m_axis_cmd_ch0_tdata,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         m_axis_cmd_ch0_tlast,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         m_axis_cmd_ch1_tvalid,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         m_axis_cmd_ch1_tready,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [127:0] m_axis_cmd_ch1_tdata,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         m_axis_cmd_ch1_tlast,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         m_axis_cmd_ch2_tvalid,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         m_axis_cmd_ch2_tready,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [127:0] m_axis_cmd_ch2_tdata,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         m_axis_cmd_ch2_tlast,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         s_axis_evt_ch0_tvalid,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         s_axis_evt_ch0_tready,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic [63:0]  s_axis_evt_ch0_tdata,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         s_axis_evt_ch0_tlast,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         s_axis_evt_ch1_tvalid,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         s_axis_evt_ch1_tready,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic [63:0]  s_axis_evt_ch1_tdata,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         s_axis_evt_ch1_tlast,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         s_axis_evt_ch2_tvalid,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         s_axis_evt_ch2_tready,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic [63:0]  s_axis_evt_ch2_tdata,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         s_axis_evt_ch2_tlast,
  // Hub config broadcast (128b), AllReduce tlast barrier, NormQuant busy, and MoE event.
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         o_hub_cfg_valid,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [127:0] o_hub_cfg_word,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         i_ar_tlast_idle,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         i_nq_busy,
  /* verilator lint_off UNUSEDSIGNAL */
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic [31:0]  i_moe_route_evt,
  /* verilator lint_on UNUSEDSIGNAL */
  // PS-HP read req (96b), OCM write cmd (128b), and OCM wr_done event.
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         o_ps_rd_req_valid,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         i_ps_rd_req_ready,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [95:0]  o_ps_rd_req_pkt,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         m_axis_ocm_cmd_tvalid,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         m_axis_ocm_cmd_tready,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [127:0] m_axis_ocm_cmd_tdata,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         m_axis_ocm_cmd_tlast,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic [1:0]   i_ocm_wr_done_evt
);
  localparam bit [1:0]  BOOT_SUB_WGT_SCHA = 2'd0;
  localparam bit [1:0]  BOOT_SUB_MODE_C   = 2'd1;
  localparam bit [1:0]  BOOT_SUB_DESC_DMA = 2'd2;
  localparam bit [1:0]  BOOT_SUB_GAMMA_C  = 2'd3;

  localparam bit [1:0]  MOE_PHASE_GATE    = 2'd0;
  localparam bit [1:0]  MOE_PHASE_EXP     = 2'd1;
  localparam bit [1:0]  MOE_PHASE_DRAIN   = 2'd2;

  localparam bit [1:0]  PS_DST_BOOT_CH01  = 2'd0;
  localparam bit [1:0]  PS_DST_EMB        = 2'd1;
  localparam bit [1:0]  PS_DST_GAMMA      = 2'd2;
  localparam bit [1:0]  PS_DST_BIAS_DESC  = 2'd3;

  localparam bit [1:0]  PERF_KIND_DSP     = 2'd1;
  localparam bit [1:0]  PERF_KIND_DMA     = 2'd2;
  localparam bit [1:0]  PERF_KIND_ERR     = 2'd3;

  localparam bit [7:0]  ERR_CODE_TILE     = 8'hE1;
  localparam bit [7:0]  ERR_CODE_OCM      = 8'hE2;
  localparam bit [7:0]  ERR_CODE_MOE      = 8'hE3;
  localparam bit [7:0]  ERR_CODE_WDT      = 8'hEE;

  localparam bit [1:0]  FETCH_NEXT_BOOT   = 2'd0;
  localparam bit [1:0]  FETCH_NEXT_DISP   = 2'd1;
  localparam bit [1:0]  FETCH_NEXT_BAR    = 2'd2;
  localparam bit [1:0]  FETCH_NEXT_OCM    = 2'd3;

  localparam bit [31:0] MAX_BOOT_CHUNK    = 32'd32768;
  localparam bit [31:0] OCM_DBELL_MAGIC   = 32'hA303_DB00;
  localparam bit [15:0] OCM_FLAGS_TOPK_DB = 16'h0005;
  localparam bit [6:0]  TILE_MAX_ROWS_U7  = 7'd42;
  localparam bit [7:0]  TILE_MAX_ROWS_U8  = 8'd42;
  localparam bit [3:0]  NQ_GUARD_CYCLES   = 4'd6;

  // Compact shared ceiling division for MoE W_INT8 (div16) vs NVFP4 (div32) N-blocks.
  function automatic logic [12:0] calc_nblks(
    input logic [15:0] dim_n,
    input logic        is_w8
  );
    logic [11:0] base_div;
    logic        has_rem;
    base_div   = is_w8 ? dim_n[15:4] : {1'b0, dim_n[15:5]};
    has_rem    = is_w8 ? (|dim_n[3:0]) : (|dim_n[4:0]);
    calc_nblks = {1'b0, base_div} + {12'd0, has_rem};
  endfunction

  typedef enum logic [6:0] {
    S_IDLE     = 7'b000_0001,
    S_FETCH    = 7'b000_0010,
    S_BOOT_LD  = 7'b000_0100,
    S_DISPATCH = 7'b000_1000,
    S_BARRIER  = 7'b001_0000,
    S_OCM_SYNC = 7'b010_0000,
    S_ERR      = 7'b100_0000
  } seq_state_e;

  // Stage-2 local reset register (control FFs only, no BUFG promotion).
  (* CLOCK_BUFFER_TYPE = "NONE", equivalent_register_removal = "no",
     shreg_extract = "no", keep = "true" *)
  logic local_rst_n_q;

  logic rst_released_q;

  // Seven-state one-hot main sequencer FSM and isolated 1-cycle registered status copies.
  (* fsm_encoding = "one_hot" *)
  seq_state_e  state_q;
  logic [3:0]  dbg_state_q;
  logic        seq_busy_q;
  logic        seq_boot_act_q;
  logic        seq_moe_act_q;

  // Descriptor fetch and program loop registers (control FFs share FDRE R pin; addr reset-free).
  logic        desc_rd_en_q;
  (* direct_reset = "no", extract_reset = "no" *)
  logic [8:0]  desc_rd_addr_q;
  logic [8:0]  desc_idx_q;
  logic [9:0]  desc_rem_q;
  logic        desc_use_cnt_q;
  logic        fetch_prep_s1_q;
  logic        fetch_prep_s2_q;
  // Replicated Stage-1/Stage-2 pure-FDRE CE drivers (crushes #1 emb_addr_16b_q0 FO 766 -> <=168).
  (* equivalent_register_removal = "no", shreg_extract = "no" *)
  logic [5:0]  fetch_s1_ce_q;
  (* equivalent_register_removal = "no", shreg_extract = "no" *)
  logic [4:0]  fetch_s2_ce_q;
  logic [7:0]  seq_tag_q;

  // Active descriptor split into 2 x 128b halves (FDRE R/S rollback clear; <=128 CE/R fanout).
  logic [127:0] desc_lo_q;
  logic [127:0] desc_hi_q;
  airtllm_pkg::airtllm_desc_t desc_q;
  airtllm_pkg::airtllm_desc_t desc_rb_const;
  (* direct_reset = "no", extract_reset = "no" *)
  logic [17:0] lmh_base_ch1_q;
  (* direct_reset = "no", extract_reset = "no" *)
  logic [17:0] lmh_base_ch2_q;
  (* use_dsp = "yes", direct_reset = "no", extract_reset = "no" *)
  logic [35:0] emb_addr_16b_q;
  // Stage-1 S_FETCH pre-decoded launch controls & command fields (0-LUT Stage-2 cmd_pkt_init).
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic        fetch_is_nop_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic        fetch_is_moe_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic        fetch_batch_gt42_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [2:0]  fetch_armed_mask_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic        fetch_hub_cfg_vld_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic        fetch_nq_arm_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic        fetch_is_boot_op_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic        fetch_boot_is_emb_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [1:0]  fetch_boot_submode_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [1:0]  fetch_boot_aux_dst_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic        fetch_boot_mode_a_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic        fetch_boot_post_bar_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic        fetch_boot_moe_bias_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [31:0] fetch_boot_rem_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [35:0] fetch_boot_addr_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [1:0]  fetch_next_mode_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [4:0]  fetch_cmd_opcode_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [1:0]  fetch_cmd_wgt_fmt_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [12:0] fetch_cmd_flags_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [15:0] fetch_cmd_dim_n_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [7:0]  fetch_cmd_batch_m_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [31:0] fetch_cmd_wgt_base_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [31:0] fetch_cmd_tscale_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [31:0] fetch_cmd_aux_base_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [31:0] fetch_cmd_pf_base_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [15:0] fetch_cmd_pf_kblks_q;
  // Stage-1 S_FETCH pre-decoded scalar/config invariants (cuts comb muxes off S_DISPATCH).
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [19:0]  eff_pos_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [19:0]  eff_kv_len_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [7:0]   eff_batch_m_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [31:0]  eff_tscale_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [31:0]  eff_tile_boot_beats_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [31:0]  eff_fa2_sc_ch0_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [31:0]  eff_fa2_sc_ch1_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [31:0]  eff_fa2_sc_ch2_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [15:0]  ch2_dim_k_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [15:0]  ocm_hdr_flags_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [15:0]  ocm_hdr_beats_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic         ocm_use_aux_magic_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [39:0]  ocm_target_addr_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [127:0] desc_hub_cfg_q;
  // Stage-2 S_FETCH pre-assembled 512-bit CH0 command packet (updated in-place for MoE phases).
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  airtllm_pkg::airtllm_cmd_pkt_t cmd_pkt_base_q;
  // Stage-1 S_FETCH MoE DSP operand FFs & DSP48E2 MACC stride registers (0 fabric 26b adders).
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [15:0] moe_beats_nb_gu_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [12:0] moe_nblks_dn_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [13:0] moe_nblks_gu_ch0_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [13:0] moe_nblks_gu_ch1_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [13:0] moe_nblks_gu_ch2_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [15:0] moe_beats_nb_dn_ch0_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [15:0] moe_beats_nb_dn_ch1_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [15:0] moe_beats_nb_dn_ch2_q;
  (* use_dsp = "yes", direct_reset = "no", extract_reset = "no" *)
  logic [25:0] moe_wgu_stride_ch0_q;
  (* use_dsp = "yes", direct_reset = "no", extract_reset = "no" *)
  logic [25:0] moe_wgu_stride_ch1_q;
  (* use_dsp = "yes", direct_reset = "no", extract_reset = "no" *)
  logic [25:0] moe_wgu_stride_ch2_q;
  (* use_dsp = "yes", direct_reset = "no", extract_reset = "no" *)
  logic [25:0] moe_exp_stride_ch0_q;
  (* use_dsp = "yes", direct_reset = "no", extract_reset = "no" *)
  logic [25:0] moe_exp_stride_ch1_q;
  (* use_dsp = "yes", direct_reset = "no", extract_reset = "no" *)
  logic [25:0] moe_exp_stride_ch2_q;
  (* use_dsp = "yes", direct_reset = "no", extract_reset = "no" *)
  logic [31:0] moe_exp_base_ch0_q;
  (* use_dsp = "yes", direct_reset = "no", extract_reset = "no" *)
  logic [31:0] moe_exp_base_ch1_q;
  (* use_dsp = "yes", direct_reset = "no", extract_reset = "no" *)
  logic [31:0] moe_exp_base_ch2_q;
  // Pre-resolved CH1/CH2 beat-1 weight base and MoE gate NOP flag (0 comb MoE overlay in DISPATCH).
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [31:0] ch1_wgt_base_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [31:0] ch2_wgt_base_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic        ch12_gate_nop_q;

  // Command dispatch (Stage-1 selects CH0 128b + CH1/CH2 lo 32b; Stage-2 applies 2:1 high patches).
  logic [2:0]   armed_ch_mask_q;
  logic [1:0]   cmd_beat_q;
  logic         cmd_gen_done_q;
  logic         cmd_s1_vld_q;
  (* equivalent_register_removal = "no", shreg_extract = "no" *)
  logic [2:0]   cmd_s1_vld_ch_q;
  logic [1:0]   cmd_s1_beat_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [127:0] cmd_s1_ch0_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [31:0]  cmd_s1_ch1_lo_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [31:0]  cmd_s1_ch2_lo_q;
  logic        cmd_ch0_valid_q;
  logic        cmd_ch1_valid_q;
  logic        cmd_ch2_valid_q;
  (* direct_reset = "no", extract_reset = "no" *)
  logic        cmd_ch0_last_q;
  (* direct_reset = "no", extract_reset = "no" *)
  logic        cmd_ch1_last_q;
  (* direct_reset = "no", extract_reset = "no" *)
  logic        cmd_ch2_last_q;

  (* direct_reset = "no", extract_reset = "no" *)
  logic [127:0] cmd_ch0_data_q;
  (* direct_reset = "no", extract_reset = "no" *)
  logic [127:0] cmd_ch1_data_q;
  (* direct_reset = "no", extract_reset = "no" *)
  logic [127:0] cmd_ch2_data_q;

  // 3-beat tile completion event deserializers (CH0, CH1, CH2).
  logic [2:0]  evt_rcvd_mask_q;
  logic [1:0]  evt_beat_ch0_q;
  logic [1:0]  evt_beat_ch1_q;
  logic [1:0]  evt_beat_ch2_q;
  logic [2:0]  evt_err_mask_q;
  logic [7:0]  evt_err_code_ch0_q;
  logic [7:0]  evt_err_code_ch1_q;
  logic [7:0]  evt_err_code_ch2_q;

  (* direct_reset = "no", extract_reset = "no" *)
  logic [31:0] evt_dsp_act_q;
  (* direct_reset = "no", extract_reset = "no" *)
  logic [31:0] evt_dma_stall_q;
  logic        evt_perf_captured_q;
  logic [1:0]  perf_push_phase_q;

  // Hub config broadcast output registers.
  logic         hub_cfg_valid_q;
  (* direct_reset = "no", extract_reset = "no" *)
  logic [127:0] hub_cfg_word_q;

  // Boot / auxiliary PS-HP read state (control flags reset; payload/addr/rem reset-free).
  (* direct_reset = "no", extract_reset = "no" *)
  logic [1:0]  boot_submode_q;
  (* direct_reset = "no", extract_reset = "no" *)
  logic [1:0]  boot_aux_dest_q;
  (* direct_reset = "no", extract_reset = "no" *)
  logic        boot_is_mode_a_q;
  (* direct_reset = "no", extract_reset = "no" *)
  logic        boot_post_barrier_q;
  logic        boot_desc_done_q;
  logic        boot_is_moe_bias_q;
  logic        boot_bias_done_q;
  (* direct_reset = "no", extract_reset = "no" *)
  logic [31:0] boot_rem_beats_q;
  (* direct_reset = "no", extract_reset = "no" *)
  logic [35:0] boot_cur_addr_16b_q;
  logic        ps_rd_req_valid_q;
  (* direct_reset = "no", extract_reset = "no" *)
  logic [95:0] ps_rd_req_pkt_q;

  // MoE chunking and expert sequencing registers (payload ID/rows reset-free).
  logic        nq_wait_armed_q;
  logic        nq_busy_seen_q;
  logic [3:0]  nq_guard_cnt_q;
  logic [1:0]  moe_phase_q;
  logic        moe_gate_c1_q;
  (* direct_reset = "no", extract_reset = "no" *)
  logic [4:0]  moe_expert_id_q;
  (* direct_reset = "no", extract_reset = "no" *)
  logic [6:0]  moe_chunk_rows_q;
  logic        moe_evt_latched_q;
  logic        moe_all_done_q;
  logic        moe_drain_done_q;
  logic        moe_err_latched_q;

  // OCM write command and completion wait registers.
  logic         ocm_cmd_sent_q;
  logic         ocm_send_telem_q;
  logic         ocm_cmd_valid_q;
  (* direct_reset = "no", extract_reset = "no" *)
  logic [127:0] ocm_cmd_data_q;
  (* direct_reset = "no", extract_reset = "no" *)
  logic         ocm_cmd_last_q;

  // Status, error, and perf-event outputs toward u_csr_axil_reg (payload val/kind reset-free).
  logic        done_pulse_q;
  logic        err_flag_q;
  logic        ocm_err_flag_q;
  logic [7:0]  err_code_q;
  logic        stat_evt_valid_q;
  (* direct_reset = "no", extract_reset = "no" *)
  logic [1:0]  stat_evt_kind_q;
  (* direct_reset = "no", extract_reset = "no" *)
  logic [31:0] stat_evt_val_q;

  // Unpacked fields from i_csr_step_bus.
  logic [17:0] csr_tok_id;
  logic [15:0] csr_pos;
  logic [15:0] csr_kv_len;
  logic [7:0]  csr_batch_m;
  logic        csr_is_prefill;
  logic        csr_use_nvfp4_lmh;
  logic        csr_spec_rollback;
  logic [31:0] csr_rms_eps;
  logic [8:0]  csr_desc_start;
  logic [9:0]  csr_desc_cnt;
  logic [17:0] csr_vocab_size;
  logic        csr_boot_desc_go;
  logic        csr_gamma_go;
  logic        csr_wdt_timeout;
  logic [31:0] csr_emb_base_16b;
  logic [27:0] csr_ocm_base_16b;
  logic        csr_ocm_hi_nz;
  logic [31:0] csr_dma_src_16b;
  logic [15:0] csr_dma_xfer_cnt;
  logic [3:0]  csr_emb_base_hi4;
  logic [3:0]  csr_dma_src_hi4;
  logic        csr_desc_dma_done;
  logic [3:0]  csr_pos_hi;
  logic [3:0]  csr_kv_len_hi;
  logic [31:0] csr_kv_head_stride;

  // Combinational helper signals.
  logic        run_enabled;
  logic        wdt_abort;
  logic        cmd_all_can_accept;
  logic        cmd_s1_can_load;
  logic        cmd_all_drained;
  logic        desc_rb_lo;
  logic        desc_rb_hi;
  logic        desc_ld_lo;
  logic        desc_ld_hi;
  logic        cmd_out_load_ch0;
  logic        cmd_out_load_ch1;
  logic        cmd_out_load_ch2;
  logic        evt_ch0_fire;
  logic        evt_ch1_fire;
  logic        evt_ch2_fire;
  logic [19:0] eff_pos;
  logic [19:0] eff_kv_len;
  logic [7:0]  eff_batch_m;
  logic [7:0]  nq_batch_m;
  logic [4:0]  eff_cmd_flags_hi;
  logic [6:0]  eff_cmd_flags_lo;
  logic [1:0]  eff_wgt_fmt;
  logic [31:0] eff_tscale;
  logic [31:0] eff_tile_boot_beats;
  logic [5:0]  eff_gamma_slot;
  logic        boot_gt_32k;
  logic [15:0] boot_chunk_beats;
  logic [15:0] ocm_hdr_flags;
  logic [15:0] ocm_hdr_default_beats;
  logic [15:0] ocm_hdr_beats;
  logic [31:0] ocm_hdr_magic;
  logic        desc_is_final;
  logic        desc_is_ar_store;
  logic        desc_is_moe_bias;
  logic        desc_is_moe_d;
  logic        nq_wait_done;
  logic [17:0] vocab_total_pre;
  logic [17:0] ch1_base_pre;
  logic [17:0] ch2_base_pre;
  logic        moe_w8_mode;
  logic [9:0]  moe_kblks_h;
  logic [15:0] moe_beats_nb_gu;
  logic [12:0] moe_nblks_dn;
  logic [13:0] moe_nblks_gu_ch0;
  logic [13:0] moe_nblks_gu_ch1;
  logic [13:0] moe_nblks_gu_ch2;
  logic [9:0]  moe_kblks_dn_ch0;
  logic [9:0]  moe_kblks_dn_ch1;
  logic [9:0]  moe_kblks_dn_ch2;
  logic [15:0] moe_beats_nb_dn_ch0;
  logic [15:0] moe_beats_nb_dn_ch1;
  logic [15:0] moe_beats_nb_dn_ch2;

  // Shared S_BARRIER & descriptor-advance transition wires (eliminates duplicated decode cones).
  logic        barrier_armed_done;
  logic        barrier_tile_err;
  logic        barrier_ok;
  logic        barrier_moe_ok;
  logic        moe_go_gate_c1;
  logic        moe_go_drain;
  logic        moe_go_exp;
  logic        desc_done_trigger;
  logic        cfg_is_desc_base;
  logic        cfg_is_boot_desc;
  logic        cfg_is_gamma_go;
  logic        hub_cfg_load_en;
  logic [127:0] hub_cfg_next;
  logic [8:0]  desc_idx_next;
  logic [9:0]  desc_rem_next;
  logic [7:0]  seq_tag_next;
  logic        fetch_ch_nz;
  logic        fetch_is_nop_d;
  logic [2:0]  fetch_armed_mask_d;
  logic        fetch_hub_cfg_vld_d;
  logic        fetch_nq_arm_d;
  logic        fetch_is_boot_op_d;
  logic        fetch_boot_is_emb_d;
  logic [1:0]  fetch_boot_submode_d;
  logic [1:0]  fetch_boot_aux_dst_d;
  logic        fetch_boot_mode_a_d;
  logic        fetch_boot_post_bar_d;
  logic        fetch_boot_moe_bias_d;
  logic [31:0] fetch_boot_rem_d;
  logic [35:0] fetch_boot_ch2_16b;
  logic [35:0] fetch_boot_addr_d;
  logic [1:0]  fetch_next_mode_d;

  logic [511:0] cmd_pad_base;
  logic [12:0]  b0_ch12_flags;
  logic [4:0]   b0_ch12_op;
  logic [31:0]  b0_ch1_lo;
  logic [31:0]  b0_ch2_lo;
  logic [127:0] cmd_beat_word_ch0;
  logic [31:0]  cmd_beat_lo_ch1;
  logic [31:0]  cmd_beat_lo_ch2;
  logic         s1_is_b0;
  logic         s1_is_b2;
  logic [127:0] cmd_beat_word_ch1;
  logic [127:0] cmd_beat_word_ch2;
  logic [127:0] desc_hub_cfg_word;
  airtllm_pkg::airtllm_mem_req_t ps_req_next;

  // Stage-2 local reset register (input already synchronous to clk_hp).
  // rtl-quality: allow sequential-block-without-reset -- Stage-2 local reset root register
  always_ff @(posedge i_clk) begin
    local_rst_n_q <= i_rst_n;
  end

  // Isolated 1-cycle registered debug/status copies (F2 rule: state_q never leaves module).
  always_ff @(posedge i_clk) begin
    if (!local_rst_n_q) begin
      dbg_state_q    <= 4'd0;
      seq_busy_q     <= 1'b0;
      seq_boot_act_q <= 1'b0;
      seq_moe_act_q  <= 1'b0;
    end else begin
      seq_busy_q     <= (state_q != S_IDLE) && (state_q != S_ERR);
      seq_boot_act_q <= (state_q == S_BOOT_LD);
      seq_moe_act_q  <= fetch_is_moe_q && (state_q != S_IDLE) && (state_q != S_FETCH);
      case (state_q)
        S_IDLE:     dbg_state_q <= 4'd0;
        S_FETCH:    dbg_state_q <= 4'd1;
        S_BOOT_LD:  dbg_state_q <= 4'd2;
        S_DISPATCH: dbg_state_q <= 4'd3;
        S_BARRIER:  dbg_state_q <= 4'd4;
        S_OCM_SYNC: dbg_state_q <= 4'd5;
        S_ERR:      dbg_state_q <= 4'd6;
        default:    dbg_state_q <= 4'd7;
      endcase
    end
  end

  assign desc_q = airtllm_pkg::airtllm_desc_t'({desc_hi_q, desc_lo_q});

  always_comb begin
    desc_rb_const                   = '0;
    desc_rb_const.opcode            = airtllm_pkg::OP_KV_ROLLBACK;
    desc_rb_const.ch_mask           = 3'b111;
    desc_rb_const.flag_last_desc    = 1'b1;
    desc_rb_const.flag_use_csr_step = 1'b1;
  end

  assign desc_rb_lo = (state_q == S_IDLE) && csr_spec_rollback;
  assign desc_rb_hi = (state_q == S_IDLE) && csr_spec_rollback;
  assign desc_ld_lo = (state_q == S_FETCH) && i_csr_cmd_valid;
  assign desc_ld_hi = (state_q == S_FETCH) && i_csr_cmd_valid;

  // Unpack CSR step override bus.
  assign csr_tok_id        = i_csr_step_bus[17:0];
  assign csr_pos           = i_csr_step_bus[33:18];
  assign csr_kv_len        = i_csr_step_bus[49:34];
  assign csr_batch_m       = i_csr_step_bus[57:50];
  assign csr_is_prefill    = i_csr_step_bus[60];
  assign csr_use_nvfp4_lmh = i_csr_step_bus[62];
  assign csr_spec_rollback = i_csr_step_bus[63];
  assign csr_rms_eps       = i_csr_step_bus[95:64];
  assign csr_desc_start    = i_csr_step_bus[104:96];
  assign csr_desc_cnt      = i_csr_step_bus[114:105];
  assign csr_vocab_size    = i_csr_step_bus[132:115];
  assign csr_boot_desc_go  = i_csr_step_bus[133];
  assign csr_gamma_go      = i_csr_step_bus[134];
  assign csr_wdt_timeout   = i_csr_step_bus[135];
  assign csr_emb_base_16b  = i_csr_step_bus[167:136];
  assign csr_ocm_base_16b  = i_csr_step_bus[195:168];
  assign csr_ocm_hi_nz     = i_csr_step_bus[196];
  assign csr_dma_src_16b   = i_csr_step_bus[228:197];
  assign csr_dma_xfer_cnt  = i_csr_step_bus[244:229];
  assign csr_emb_base_hi4  = i_csr_step_bus[248:245];
  assign csr_dma_src_hi4   = i_csr_step_bus[252:249];
  assign csr_desc_dma_done  = i_csr_step_bus[253];
  assign csr_pos_hi         = i_csr_step_bus[259:256];
  assign csr_kv_len_hi      = i_csr_step_bus[263:260];
  assign csr_kv_head_stride = i_csr_step_bus[295:264];

  assign run_enabled = rst_released_q && (!i_csr_soft_rst);
  assign wdt_abort   = csr_wdt_timeout && (state_q != S_IDLE) && (state_q != S_ERR);

  // Handshake readiness for command output slices and event deserializers.
  assign cmd_all_can_accept =
      ((!armed_ch_mask_q[0]) || (!cmd_ch0_valid_q) || m_axis_cmd_ch0_tready) &&
      ((!armed_ch_mask_q[1]) || (!cmd_ch1_valid_q) || m_axis_cmd_ch1_tready) &&
      ((!armed_ch_mask_q[2]) || (!cmd_ch2_valid_q) || m_axis_cmd_ch2_tready);
  assign cmd_s1_can_load  = (!cmd_s1_vld_q) || cmd_all_can_accept;
  assign cmd_all_drained  = (!cmd_ch0_valid_q) && (!cmd_ch1_valid_q) && (!cmd_ch2_valid_q);
  assign cmd_out_load_ch0 = (state_q == S_DISPATCH) && cmd_s1_vld_ch_q[0] && cmd_all_can_accept;
  assign cmd_out_load_ch1 = (state_q == S_DISPATCH) && cmd_s1_vld_ch_q[1] && cmd_all_can_accept;
  assign cmd_out_load_ch2 = (state_q == S_DISPATCH) && cmd_s1_vld_ch_q[2] && cmd_all_can_accept;

  assign s_axis_evt_ch0_tready = run_enabled && (state_q == S_BARRIER) &&
      armed_ch_mask_q[0] && (!evt_rcvd_mask_q[0]);
  assign s_axis_evt_ch1_tready = run_enabled && (state_q == S_BARRIER) &&
      armed_ch_mask_q[1] && (!evt_rcvd_mask_q[1]);
  assign s_axis_evt_ch2_tready = run_enabled && (state_q == S_BARRIER) &&
      armed_ch_mask_q[2] && (!evt_rcvd_mask_q[2]);

  assign evt_ch0_fire = s_axis_evt_ch0_tvalid && s_axis_evt_ch0_tready;
  assign evt_ch1_fire = s_axis_evt_ch1_tvalid && s_axis_evt_ch1_tready;
  assign evt_ch2_fire = s_axis_evt_ch2_tvalid && s_axis_evt_ch2_tready;

  // Precompute descriptor-driven LM_HEAD vocab bases and global vocab_total during S_FETCH prep.
  // Channel splits come from airtllm_desc_t.dim_n_ch{0,1,2}; global vocab_total feeds
  // vocab_valid_cnt on all 3 channels so tiles guard (vocab_base_id + local_col) >= vocab_total.
  assign ch1_base_pre = {2'd0, desc_q.dim_n_ch0};
  assign ch2_base_pre = {2'd0, desc_q.dim_n_ch0} + {2'd0, desc_q.dim_n_ch1};

  always_comb begin
    if ((desc_q.opcode == airtllm_pkg::OP_LM_HEAD_TOPK) &&
        (desc_q.aux_word_hi[17:0] != 18'd0)) begin
      vocab_total_pre = desc_q.aux_word_hi[17:0];
    end else if (csr_vocab_size != 18'd0) begin
      vocab_total_pre = csr_vocab_size;
    end else begin
      vocab_total_pre = lmh_base_ch2_q + {2'd0, desc_q.dim_n_ch2};
    end
  end

  // Precompute per-channel MoE expert weight stride (shared calc_nblks -> 4 adders instead of 8).
  assign moe_w8_mode      = (desc_q.wgt_fmt == airtllm_pkg::WGT_FMT_W_INT8);
  assign moe_kblks_h      = 10'({1'b0, desc_q.dim_k[15:7]} + {9'd0, |desc_q.dim_k[6:0]});
  assign moe_beats_nb_gu  = moe_w8_mode ?
      {1'b0, moe_kblks_h, 5'b00001} :
      {({1'b0, moe_kblks_h} + {4'd0, moe_kblks_h[9:3]}), moe_kblks_h[2:0], 2'b00};
  assign moe_nblks_dn     = calc_nblks(desc_q.dim_k, moe_w8_mode);
  assign moe_nblks_gu_ch0 = {calc_nblks(desc_q.dim_n_ch0, moe_w8_mode), 1'b0};
  assign moe_nblks_gu_ch1 = {calc_nblks(desc_q.dim_n_ch1, moe_w8_mode), 1'b0};
  assign moe_nblks_gu_ch2 = {calc_nblks(desc_q.dim_n_ch2, moe_w8_mode), 1'b0};
  assign moe_kblks_dn_ch0 = 10'({1'b0, desc_q.dim_n_ch0[15:7]} + {9'd0, |desc_q.dim_n_ch0[6:0]});
  assign moe_kblks_dn_ch1 = 10'({1'b0, desc_q.dim_n_ch1[15:7]} + {9'd0, |desc_q.dim_n_ch1[6:0]});
  assign moe_kblks_dn_ch2 = 10'({1'b0, desc_q.dim_n_ch2[15:7]} + {9'd0, |desc_q.dim_n_ch2[6:0]});
  assign moe_beats_nb_dn_ch0 = moe_w8_mode ?
      {1'b0, moe_kblks_dn_ch0, 5'b00001} :
      {({1'b0, moe_kblks_dn_ch0} + {4'd0, moe_kblks_dn_ch0[9:3]}), moe_kblks_dn_ch0[2:0], 2'b00};
  assign moe_beats_nb_dn_ch1 = moe_w8_mode ?
      {1'b0, moe_kblks_dn_ch1, 5'b00001} :
      {({1'b0, moe_kblks_dn_ch1} + {4'd0, moe_kblks_dn_ch1[9:3]}), moe_kblks_dn_ch1[2:0], 2'b00};
  assign moe_beats_nb_dn_ch2 = moe_w8_mode ?
      {1'b0, moe_kblks_dn_ch2, 5'b00001} :
      {({1'b0, moe_kblks_dn_ch2} + {4'd0, moe_kblks_dn_ch2[9:3]}), moe_kblks_dn_ch2[2:0], 2'b00};

  // Derived descriptor parameters with CSR per-step overrides (latched in S_FETCH Stage-1).
  assign eff_pos     = desc_q.flag_use_csr_step ?
      {csr_pos_hi, csr_pos} : {4'd0, desc_q.aux_word_lo[15:0]};
  assign eff_kv_len  = desc_q.flag_use_csr_step ?
      {csr_kv_len_hi, csr_kv_len} : {4'd0, desc_q.aux_word_lo[31:16]};
  assign eff_batch_m = (csr_batch_m != 8'd0) ? csr_batch_m : 8'd1;

  always_comb begin
    if ((desc_q.opcode == airtllm_pkg::OP_LM_HEAD_TOPK) &&
        desc_q.flag_use_csr_step && csr_use_nvfp4_lmh) begin
      eff_wgt_fmt = airtllm_pkg::WGT_FMT_NVFP4;
    end else begin
      eff_wgt_fmt = desc_q.wgt_fmt;
    end
  end

  always_comb begin
    if (desc_q.opcode == airtllm_pkg::OP_LOAD_HUB_GAMMA) begin
      eff_gamma_slot = desc_q.aux_word_hi[5:0];
    end else if ((desc_q.opcode == airtllm_pkg::OP_RMSNORM_QUANT) &&
        (!desc_q.flag_use_csr_step)) begin
      eff_gamma_slot = desc_q.aux_word_hi[13:8];
    end else if (desc_q.layer_idx < 6'd32) begin
      eff_gamma_slot = {desc_q.layer_idx[4:0], 1'b0} + {4'd0, desc_q.gamma_sub_idx};
    end else begin
      eff_gamma_slot = desc_q.layer_idx;
    end
  end

  assign nq_batch_m = ((desc_q.opcode == airtllm_pkg::OP_RMSNORM_QUANT) &&
      (!desc_q.flag_use_csr_step) && (desc_q.aux_word_hi[7:0] != 8'd0)) ?
      desc_q.aux_word_hi[7:0] : eff_batch_m;

  // Dual-Channel Scheme A splits N 64B PS beats into N/2 64B beats per tile (CH0 and CH1).
  assign eff_tile_boot_beats = ((desc_q.opcode == airtllm_pkg::OP_BOOT_WGT_LOAD) &&
      desc_q.ch_mask[0] && desc_q.ch_mask[1]) ?
      {1'b0, desc_q.aux_word_lo[31:1]} : desc_q.aux_word_lo;

  always_comb begin
    case (desc_q.opcode)
      airtllm_pkg::OP_GEMM,
      airtllm_pkg::OP_LM_HEAD_TOPK: begin
        eff_tscale = (desc_q.aux_word_lo != 32'd0) ? desc_q.aux_word_lo : airtllm_pkg::FP32_ONE;
      end
      airtllm_pkg::OP_FA2_ATTN: begin
        eff_tscale = (desc_q.aux_word_hi[31:16] != 16'd0) ?
            airtllm_pkg::bf16_to_fp32(desc_q.aux_word_hi[31:16]) : airtllm_pkg::FP32_ONE;
      end
      airtllm_pkg::OP_FUSED_MLP,
      airtllm_pkg::OP_FUSED_SHORTCONV,
      airtllm_pkg::OP_MOE_LAYER: begin
        eff_tscale = (desc_q.aux_word_hi != 32'd0) ?
            desc_q.aux_word_hi : {airtllm_pkg::BF16_ONE, airtllm_pkg::BF16_ONE};
      end
      default: begin
        eff_tscale = airtllm_pkg::FP32_ONE;
      end
    endcase
  end

  // Tile cmd_flags[12:0] bit map frozen across Wave 2 and Wave 3 (latched in S_FETCH Stage-1).
  always_comb begin
    eff_cmd_flags_lo    = 7'd0;
    eff_cmd_flags_lo[0] = desc_q.flag_direct_stream;
    eff_cmd_flags_lo[1] = (desc_q.opcode == airtllm_pkg::OP_MOE_LAYER) ? 1'b0 : desc_q.flag_qkn_en;
    eff_cmd_flags_lo[2] = (desc_q.opcode == airtllm_pkg::OP_MOE_LAYER) ? 1'b0 : desc_q.flag_rope_en;
    eff_cmd_flags_lo[3] = desc_q.flag_kv_write_en;
    eff_cmd_flags_lo[4] = desc_q.flag_prefetch_hint;
    eff_cmd_flags_lo[5] = (desc_q.opcode == airtllm_pkg::OP_LM_HEAD_TOPK);
    eff_cmd_flags_lo[6] = (desc_q.opcode == airtllm_pkg::OP_BOOT_WGT_LOAD);

    eff_cmd_flags_hi    = 5'd0;
    eff_cmd_flags_hi[0] = csr_is_prefill || (eff_batch_m > 8'd1);
    eff_cmd_flags_hi[1] = (desc_q.opcode == airtllm_pkg::OP_GEMM) ||
        (desc_q.opcode == airtllm_pkg::OP_FA2_ATTN) ||
        (desc_q.opcode == airtllm_pkg::OP_FUSED_MLP) ||
        (desc_q.opcode == airtllm_pkg::OP_FUSED_SHORTCONV) ||
        (desc_q.opcode == airtllm_pkg::OP_MOE_LAYER) ||
        (desc_q.opcode == airtllm_pkg::OP_LM_HEAD_TOPK);
    eff_cmd_flags_hi[2] = 1'b0;
    eff_cmd_flags_hi[3] = 1'b0;
    eff_cmd_flags_hi[4] = desc_q.flag_res_add;
  end

  // Pure-FF 512b packet -> Stage-1 4:1 beat select (CH0 128b + CH1/CH2 lo 32b) -> Stage-2 2:1.
  assign cmd_pad_base  = cmd_pkt_base_q;
  assign b0_ch12_flags = ch12_gate_nop_q ? 13'h0200 : cmd_pad_base[31:19];
  assign b0_ch12_op    = ch12_gate_nop_q ? airtllm_pkg::OP_NOP : cmd_pad_base[4:0];
  assign b0_ch1_lo     = {b0_ch12_flags, cmd_pad_base[18:11], 2'd1, cmd_pad_base[8:5], b0_ch12_op};
  assign b0_ch2_lo     = {b0_ch12_flags, cmd_pad_base[18:11], 2'd2, cmd_pad_base[8:5], b0_ch12_op};

  always_comb begin
    case (cmd_beat_q)
      2'd0: begin
        cmd_beat_word_ch0 = cmd_pad_base[127:0];
        cmd_beat_lo_ch1   = b0_ch1_lo;
        cmd_beat_lo_ch2   = b0_ch2_lo;
      end
      2'd1: begin
        cmd_beat_word_ch0 = cmd_pad_base[255:128];
        cmd_beat_lo_ch1   = ch1_wgt_base_q;
        cmd_beat_lo_ch2   = ch2_wgt_base_q;
      end
      2'd2: begin
        cmd_beat_word_ch0 = cmd_pad_base[383:256];
        cmd_beat_lo_ch1   = eff_fa2_sc_ch1_q;
        cmd_beat_lo_ch2   = eff_fa2_sc_ch2_q;
      end
      default: begin
        cmd_beat_word_ch0 = cmd_pad_base[511:384];
        cmd_beat_lo_ch1   = cmd_pad_base[415:384];
        cmd_beat_lo_ch2   = cmd_pad_base[415:384];
      end
    endcase
  end

  assign s1_is_b0 = (cmd_s1_beat_q == 2'd0);
  assign s1_is_b2 = (cmd_s1_beat_q == 2'd2);

  assign cmd_beat_word_ch1 = {
      (s1_is_b0 ? {4'd0, lmh_base_ch1_q[15:4]} : cmd_s1_ch0_q[127:112]),
      cmd_s1_ch0_q[111:100],
      (s1_is_b2 ? lmh_base_ch1_q : cmd_s1_ch0_q[99:82]),
      cmd_s1_ch0_q[81:64],
      (s1_is_b0 ? desc_q.dim_n_ch1 : cmd_s1_ch0_q[63:48]),
      cmd_s1_ch0_q[47:32],
      cmd_s1_ch1_lo_q
  };

  assign cmd_beat_word_ch2 = {
      (s1_is_b0 ? {4'd0, lmh_base_ch2_q[15:4]} : cmd_s1_ch0_q[127:112]),
      cmd_s1_ch0_q[111:100],
      (s1_is_b2 ? lmh_base_ch2_q : cmd_s1_ch0_q[99:82]),
      cmd_s1_ch0_q[81:64],
      (s1_is_b0 ? desc_q.dim_n_ch2 : cmd_s1_ch0_q[63:48]),
      (s1_is_b0 ? ch2_dim_k_q : cmd_s1_ch0_q[47:32]),
      cmd_s1_ch2_lo_q
  };

  assign desc_is_moe_d    = (desc_q.opcode == airtllm_pkg::OP_MOE_LAYER);
  assign desc_is_ar_store = ((desc_q.opcode == airtllm_pkg::OP_GEMM) ||
      (desc_q.opcode == airtllm_pkg::OP_FUSED_MLP) ||
      (desc_q.opcode == airtllm_pkg::OP_FUSED_SHORTCONV)) &&
      (desc_q.hub_reduce_mode == airtllm_pkg::REDUCE_MODE_ALLREDUCE);
  assign desc_is_moe_bias = (desc_q.opcode == airtllm_pkg::OP_LOAD_HUB_GAMMA) &&
      desc_q.flag_moe_asym_split;

  // Build 128-bit frozen hub_cfg_word for the active descriptor (registered on emit).
  always_comb begin
    desc_hub_cfg_word         = 128'd0;
    desc_hub_cfg_word[4:0]    = desc_q.opcode;
    desc_hub_cfg_word[6:5]    = desc_q.act_fmt;
    desc_hub_cfg_word[8:7]    = (desc_q.opcode == airtllm_pkg::OP_MOE_LAYER) ?
        airtllm_pkg::REDUCE_MODE_CONCAT : desc_q.hub_reduce_mode;
    desc_hub_cfg_word[11:9]   = (desc_q.opcode == airtllm_pkg::OP_MOE_LAYER) ?
        3'b001 : desc_q.ch_mask;
    desc_hub_cfg_word[12]     = desc_q.flag_res_add;
    desc_hub_cfg_word[13]     = (desc_q.opcode == airtllm_pkg::OP_EMB_LOOKUP) &&
        desc_q.aux_word_hi[15];
    desc_hub_cfg_word[14]     = (desc_q.opcode == airtllm_pkg::OP_EMB_LOOKUP) || desc_is_ar_store;
    desc_hub_cfg_word[15]     = 1'b0;
    desc_hub_cfg_word[16]     = (desc_q.opcode == airtllm_pkg::OP_MOE_LAYER);
    desc_hub_cfg_word[17]     = (desc_q.opcode == airtllm_pkg::OP_MOE_LAYER) &&
        desc_q.flag_qkn_en;
    desc_hub_cfg_word[18]     = (desc_q.opcode == airtllm_pkg::OP_MOE_LAYER) &&
        desc_q.flag_rope_en;
    desc_hub_cfg_word[19]     = 1'b0;
    if (desc_q.opcode == airtllm_pkg::OP_EMB_LOOKUP) begin
      desc_hub_cfg_word[21:20] = 2'd1;
    end else if ((desc_q.opcode == airtllm_pkg::OP_RMSNORM_QUANT) && (!desc_q.flag_res_add)) begin
      desc_hub_cfg_word[21:20] = 2'd3;
    end else begin
      desc_hub_cfg_word[21:20] = 2'd0;
    end
    desc_hub_cfg_word[23:22]  = 2'd0;
    desc_hub_cfg_word[29:24]  = eff_gamma_slot;
    desc_hub_cfg_word[37:30]  = nq_batch_m;
    desc_hub_cfg_word[53:38]  = ((desc_q.opcode == airtllm_pkg::OP_GEMM) &&
        (desc_q.hub_reduce_mode == airtllm_pkg::REDUCE_MODE_ALLREDUCE)) ?
        desc_q.dim_n_ch0 : desc_q.dim_k;
    desc_hub_cfg_word[58:54]  = 5'd0;
    desc_hub_cfg_word[61]     = 1'b0;
    desc_hub_cfg_word[95:64]  = (desc_q.opcode == airtllm_pkg::OP_MOE_LAYER) ?
        airtllm_pkg::FP32_ONE : csr_rms_eps;
    desc_hub_cfg_word[127:96] = ((desc_q.opcode == airtllm_pkg::OP_RMSNORM_QUANT) ||
        (desc_q.opcode == airtllm_pkg::OP_LOAD_HUB_GAMMA)) ?
        desc_q.aux_word_lo : desc_q.aux_word_hi;

    case (desc_q.opcode)
      airtllm_pkg::OP_BOOT_WGT_LOAD:  desc_hub_cfg_word[60:59] = PS_DST_BOOT_CH01;
      airtllm_pkg::OP_EMB_LOOKUP:     desc_hub_cfg_word[60:59] = PS_DST_EMB;
      airtllm_pkg::OP_LOAD_HUB_GAMMA: desc_hub_cfg_word[60:59] = PS_DST_GAMMA;
      airtllm_pkg::OP_LOAD_QKN_GAMMA: desc_hub_cfg_word[60:59] = PS_DST_BOOT_CH01;
      default:                        desc_hub_cfg_word[60:59] = PS_DST_BOOT_CH01;
    endcase

    // Per-layer LFM2.5 MoE expert bias load (OP_LOAD_HUB_GAMMA + flag_moe_asym_split=1).
    if (desc_is_moe_bias) begin
      desc_hub_cfg_word[4:0]   = airtllm_pkg::OP_MOE_LAYER;
      desc_hub_cfg_word[8:7]   = airtllm_pkg::REDUCE_MODE_NONE;
      desc_hub_cfg_word[11:9]  = 3'b000;
      desc_hub_cfg_word[15]    = 1'b0;
      desc_hub_cfg_word[16]    = 1'b0;
      desc_hub_cfg_word[23:22] = 2'd3;
      desc_hub_cfg_word[60:59] = PS_DST_BIAS_DESC;
      desc_hub_cfg_word[61]    = 1'b0;
    end
  end

  // Boot / auxiliary PS-HP chunked request calculation (power-of-2 32768 chunk -> 0 32b cmp).
  assign boot_gt_32k      = (|boot_rem_beats_q[31:16]) ||
      (boot_rem_beats_q[15] && (|boot_rem_beats_q[14:0]));
  assign boot_chunk_beats = boot_gt_32k ? MAX_BOOT_CHUNK[15:0] : boot_rem_beats_q[15:0];

  always_comb begin
    ps_req_next                  = '0;
    ps_req_next.base_addr        = {boot_cur_addr_16b_q, 4'd0};
    ps_req_next.num_beats        = boot_chunk_beats;
    ps_req_next.dest_tag         = airtllm_pkg::MEM_TAG_HUB_AUX;
    ps_req_next.ps_mode          = boot_is_mode_a_q ?
        airtllm_pkg::PS_MODE_A_BOOT : airtllm_pkg::PS_MODE_C_HP0;
    ps_req_next.hub_aux_dest     = airtllm_pkg::airtllm_hub_aux_e'(boot_aux_dest_q);
    ps_req_next.need_fence       = 1'b0;
    ps_req_next.is_scheme_a_boot = (boot_submode_q == BOOT_SUB_WGT_SCHA);
    ps_req_next.req_id           = {8'd0, seq_tag_q};
    ps_req_next.reserved_req     = 16'd0;
  end

  // OCM write beat-0 header fields (0-LUT bit-pack for default 8+1 beats).
  assign ocm_hdr_flags         = ((desc_q.opcode == airtllm_pkg::OP_OCM_FLUSH) &&
      (desc_q.aux_word_lo[15:0] != 16'd0)) ? desc_q.aux_word_lo[15:0] : OCM_FLAGS_TOPK_DB;
  assign ocm_hdr_default_beats = {12'd0, ocm_hdr_flags[0], 2'd0, ocm_hdr_flags[1]};
  assign ocm_hdr_beats         = ((desc_q.opcode == airtllm_pkg::OP_OCM_FLUSH) &&
      (desc_q.aux_word_lo[31:16] != 16'd0)) ? desc_q.aux_word_lo[31:16] : ocm_hdr_default_beats;
  assign ocm_hdr_magic         = ocm_use_aux_magic_q ?
      desc_q.aux_word_hi : (OCM_DBELL_MAGIC | {24'd0, seq_tag_q});

  assign desc_is_final = desc_q.flag_last_desc || (desc_use_cnt_q && (desc_rem_q <= 10'd1));
  assign desc_idx_next = desc_idx_q + 9'd1;
  assign desc_rem_next = desc_rem_q - 10'd1;
  assign seq_tag_next  = seq_tag_q + 8'd1;
  assign fetch_ch_nz   = (desc_q.ch_mask != 3'b000);
  assign nq_wait_done  = (!nq_wait_armed_q) ||
      (nq_busy_seen_q ? (!i_nq_busy) : ((!i_nq_busy) && (nq_guard_cnt_q >= NQ_GUARD_CYCLES)));

  // Stage-1 S_FETCH launch control pre-decode (registered into fetch_*_q -> tiny Stage-2 mux).
  always_comb begin
    fetch_is_nop_d        = 1'b0;
    fetch_armed_mask_d    = desc_q.ch_mask;
    fetch_hub_cfg_vld_d   = 1'b1;
    fetch_nq_arm_d        = 1'b0;
    fetch_is_boot_op_d    = 1'b0;
    fetch_boot_is_emb_d   = 1'b0;
    fetch_boot_submode_d  = BOOT_SUB_MODE_C;
    fetch_boot_aux_dst_d  = airtllm_pkg::HUB_AUX_EMB;
    fetch_boot_mode_a_d   = 1'b0;
    fetch_boot_post_bar_d = 1'b0;
    fetch_boot_moe_bias_d = 1'b0;
    fetch_boot_rem_d      = desc_q.aux_word_lo;
    fetch_boot_ch2_16b    = {({2'd0, desc_q.base_ch2_beat[31:8]} + i_ch2_base[39:14]),
                             desc_q.base_ch2_beat[7:0], 2'd0};
    fetch_boot_addr_d     = ((desc_q.opcode == airtllm_pkg::OP_BOOT_WGT_LOAD) ||
        (desc_q.base_ch2_beat != 32'd0)) ?
        fetch_boot_ch2_16b : {csr_dma_src_hi4, csr_dma_src_16b};
    fetch_next_mode_d     = fetch_ch_nz ? FETCH_NEXT_DISP : FETCH_NEXT_BAR;

    case (desc_q.opcode)
      airtllm_pkg::OP_NOP: begin
        fetch_is_nop_d      = 1'b1;
        fetch_hub_cfg_vld_d = 1'b0;
      end
      airtllm_pkg::OP_BOOT_WGT_LOAD: begin
        fetch_is_boot_op_d    = 1'b1;
        fetch_boot_submode_d  = (desc_q.ch_mask[0] && desc_q.ch_mask[1]) ?
            BOOT_SUB_WGT_SCHA : BOOT_SUB_MODE_C;
        fetch_boot_aux_dst_d  = airtllm_pkg::HUB_AUX_EMB;
        fetch_boot_mode_a_d   = desc_q.ch_mask[0] && desc_q.ch_mask[1];
        fetch_boot_post_bar_d = fetch_ch_nz;
        fetch_next_mode_d     = fetch_ch_nz ? FETCH_NEXT_DISP : FETCH_NEXT_BOOT;
      end
      airtllm_pkg::OP_LOAD_HUB_GAMMA: begin
        fetch_armed_mask_d    = 3'b000;
        fetch_nq_arm_d        = !desc_is_moe_bias;
        fetch_is_boot_op_d    = 1'b1;
        fetch_boot_aux_dst_d  = desc_is_moe_bias ?
            airtllm_pkg::HUB_AUX_BIAS : airtllm_pkg::HUB_AUX_GAMMA;
        fetch_boot_moe_bias_d = desc_is_moe_bias;
        fetch_boot_rem_d      = (desc_is_moe_bias && (desc_q.aux_word_lo == 32'd0)) ?
            32'd8 : desc_q.aux_word_lo;
        fetch_next_mode_d     = FETCH_NEXT_BOOT;
      end
      airtllm_pkg::OP_LOAD_QKN_GAMMA: begin
        fetch_is_boot_op_d    = 1'b1;
        fetch_boot_aux_dst_d  = airtllm_pkg::HUB_AUX_GAMMA;
        fetch_boot_post_bar_d = fetch_ch_nz;
        fetch_next_mode_d     = fetch_ch_nz ? FETCH_NEXT_DISP : FETCH_NEXT_BOOT;
      end
      airtllm_pkg::OP_EMB_LOOKUP: begin
        fetch_armed_mask_d    = 3'b000;
        fetch_nq_arm_d        = 1'b1;
        fetch_is_boot_op_d    = 1'b1;
        fetch_boot_is_emb_d   = 1'b1;
        fetch_boot_aux_dst_d  = airtllm_pkg::HUB_AUX_EMB;
        fetch_boot_rem_d      = {16'd0, desc_q.aux_word_lo[15:0]};
        fetch_next_mode_d     = FETCH_NEXT_BOOT;
      end
      airtllm_pkg::OP_RMSNORM_QUANT: begin
        fetch_armed_mask_d = 3'b000;
        fetch_nq_arm_d     = 1'b1;
        fetch_next_mode_d  = FETCH_NEXT_BAR;
      end
      airtllm_pkg::OP_OCM_FLUSH: begin
        fetch_armed_mask_d  = 3'b000;
        fetch_hub_cfg_vld_d = 1'b0;
        fetch_next_mode_d   = FETCH_NEXT_OCM;
      end
      airtllm_pkg::OP_MOE_LAYER: begin
        fetch_next_mode_d = fetch_ch_nz ? FETCH_NEXT_DISP : FETCH_NEXT_BAR;
      end
      default: begin
        fetch_hub_cfg_vld_d = (desc_q.opcode != airtllm_pkg::OP_KV_ROLLBACK);
        fetch_nq_arm_d      = desc_is_ar_store;
        fetch_next_mode_d   = fetch_ch_nz ? FETCH_NEXT_DISP : FETCH_NEXT_BAR;
      end
    endcase
  end

  // Shared S_BARRIER completion and MoE phase-transition wires (computed once for FSM & datapath).
  assign barrier_armed_done = (state_q == S_BARRIER) &&
      (evt_rcvd_mask_q == armed_ch_mask_q) && cmd_all_drained;
  assign barrier_tile_err   = barrier_armed_done && (evt_err_mask_q != 3'b000);
  assign barrier_ok         = barrier_armed_done && (evt_err_mask_q == 3'b000) &&
      i_ar_tlast_idle && nq_wait_done;
  assign barrier_moe_ok     = barrier_ok && fetch_is_moe_q && (!moe_err_latched_q);
  assign moe_go_gate_c1     = barrier_moe_ok && (moe_phase_q == MOE_PHASE_GATE) &&
      (!moe_gate_c1_q) && fetch_batch_gt42_q && (!moe_evt_latched_q);
  assign moe_go_drain       = barrier_moe_ok && (moe_phase_q != MOE_PHASE_DRAIN) &&
      (!moe_go_gate_c1) && moe_evt_latched_q && moe_all_done_q;
  assign moe_go_exp         = barrier_moe_ok && (moe_phase_q != MOE_PHASE_DRAIN) &&
      (!moe_go_gate_c1) && moe_evt_latched_q && (!moe_all_done_q) &&
      (moe_chunk_rows_q != 7'd0);
  assign desc_done_trigger  =
      ((state_q == S_FETCH) && fetch_prep_s2_q && fetch_is_nop_q) ||
      ((state_q == S_BOOT_LD) && (boot_rem_beats_q == 32'd0) && (!ps_rd_req_valid_q) &&
       (boot_submode_q != BOOT_SUB_DESC_DMA) && (boot_submode_q != BOOT_SUB_GAMMA_C) &&
       (!boot_post_barrier_q) &&
       (boot_is_moe_bias_q ? (boot_bias_done_q || i_moe_route_evt[30]) : nq_wait_done)) ||
      (barrier_ok && (fetch_is_moe_q ?
          ((!moe_err_latched_q) && (moe_phase_q == MOE_PHASE_DRAIN) && moe_drain_done_q) :
          1'b1) && (!desc_q.flag_push_ocm)) ||
      ((state_q == S_OCM_SYNC) && ocm_cmd_sent_q && (!ocm_send_telem_q) &&
       i_ocm_wr_done_evt[0] && (!i_ocm_wr_done_evt[1]));

  // Unified hub_cfg_word next-value builder (2-way base on high 72b, tiny field patches).
  assign cfg_is_boot_desc = (state_q == S_IDLE) && (!i_csr_soft_rst) && csr_boot_desc_go;
  assign cfg_is_gamma_go  = (state_q == S_IDLE) && (!i_csr_soft_rst) &&
      (!csr_boot_desc_go) && csr_gamma_go;
  assign cfg_is_desc_base = (!i_csr_soft_rst) &&
      (((state_q == S_FETCH) && fetch_prep_s2_q) || moe_go_gate_c1 || moe_go_drain || moe_go_exp);
  assign hub_cfg_load_en  = i_csr_soft_rst || cfg_is_boot_desc || cfg_is_gamma_go ||
      cfg_is_desc_base;

  always_comb begin
    hub_cfg_next = cfg_is_desc_base ? desc_hub_cfg_q : 128'd0;
    if (i_csr_soft_rst) begin
      hub_cfg_next[19] = 1'b1;
    end else if (cfg_is_boot_desc) begin
      hub_cfg_next[60:59] = PS_DST_BIAS_DESC;
      hub_cfg_next[61]    = 1'b1;
    end else if (cfg_is_gamma_go) begin
      hub_cfg_next[4:0]    = airtllm_pkg::OP_LOAD_HUB_GAMMA;
      hub_cfg_next[60:59]  = PS_DST_GAMMA;
      hub_cfg_next[111:96] = csr_dma_xfer_cnt;
    end else if (moe_go_gate_c1) begin
      hub_cfg_next[15]    = 1'b1;
      hub_cfg_next[23:22] = 2'd3;
    end else if (moe_go_drain) begin
      hub_cfg_next[8:7]   = airtllm_pkg::REDUCE_MODE_NONE;
      hub_cfg_next[11:9]  = 3'b000;
      hub_cfg_next[14]    = 1'b1;
      hub_cfg_next[15]    = 1'b0;
      hub_cfg_next[16]    = 1'b0;
      hub_cfg_next[21:20] = 2'd2;
      hub_cfg_next[23:22] = 2'd2;
    end else if (moe_go_exp) begin
      hub_cfg_next[8:7]   = airtllm_pkg::REDUCE_MODE_ALLREDUCE;
      hub_cfg_next[11:9]  = desc_q.ch_mask;
      hub_cfg_next[15]    = 1'b1;
      hub_cfg_next[16]    = 1'b1;
      hub_cfg_next[23:22] = 2'd1;
      hub_cfg_next[37:30] = {1'b0, moe_chunk_rows_q};
      hub_cfg_next[58:54] = moe_expert_id_q;
    end
  end

  // Main 7-state one-hot sequencer control FSM (shared FDRE R pin; wide payloads reset-free).
  always_ff @(posedge i_clk) begin
    if (!local_rst_n_q) begin
      rst_released_q       <= 1'b0;
      state_q              <= S_IDLE;
      desc_rd_en_q         <= 1'b0;
      desc_idx_q           <= 9'd0;
      desc_rem_q           <= 10'd0;
      desc_use_cnt_q       <= 1'b0;
      fetch_prep_s1_q      <= 1'b0;
      fetch_prep_s2_q      <= 1'b0;
      fetch_s1_ce_q        <= 6'd0;
      fetch_s2_ce_q        <= 5'd0;
      seq_tag_q            <= 8'd0;
      armed_ch_mask_q      <= 3'b000;
      cmd_beat_q           <= 2'd0;
      cmd_gen_done_q       <= 1'b0;
      cmd_s1_vld_q         <= 1'b0;
      cmd_s1_vld_ch_q      <= 3'b000;
      cmd_s1_beat_q        <= 2'd0;
      cmd_ch0_valid_q      <= 1'b0;
      cmd_ch1_valid_q      <= 1'b0;
      cmd_ch2_valid_q      <= 1'b0;
      evt_rcvd_mask_q      <= 3'b000;
      evt_beat_ch0_q       <= 2'd0;
      evt_beat_ch1_q       <= 2'd0;
      evt_beat_ch2_q       <= 2'd0;
      evt_err_mask_q       <= 3'b000;
      evt_err_code_ch0_q   <= 8'd0;
      evt_err_code_ch1_q   <= 8'd0;
      evt_err_code_ch2_q   <= 8'd0;
      evt_perf_captured_q  <= 1'b0;
      perf_push_phase_q    <= 2'd0;
      hub_cfg_valid_q      <= 1'b0;
      boot_desc_done_q     <= 1'b0;
      boot_is_moe_bias_q   <= 1'b0;
      boot_bias_done_q     <= 1'b0;
      ps_rd_req_valid_q    <= 1'b0;
      nq_wait_armed_q      <= 1'b0;
      nq_busy_seen_q       <= 1'b0;
      nq_guard_cnt_q       <= 4'd0;
      moe_phase_q          <= MOE_PHASE_GATE;
      moe_gate_c1_q        <= 1'b0;
      moe_evt_latched_q    <= 1'b0;
      moe_all_done_q       <= 1'b0;
      moe_drain_done_q     <= 1'b0;
      moe_err_latched_q    <= 1'b0;
      ocm_cmd_sent_q       <= 1'b0;
      ocm_send_telem_q     <= 1'b0;
      ocm_cmd_valid_q      <= 1'b0;
      done_pulse_q         <= 1'b0;
      err_flag_q           <= 1'b0;
      ocm_err_flag_q       <= 1'b0;
      err_code_q           <= 8'd0;
      stat_evt_valid_q     <= 1'b0;
    end else if (i_csr_soft_rst) begin
      rst_released_q       <= 1'b0;
      state_q              <= S_IDLE;
      desc_rd_en_q         <= 1'b0;
      desc_idx_q           <= 9'd0;
      desc_rem_q           <= 10'd0;
      desc_use_cnt_q       <= 1'b0;
      fetch_prep_s1_q      <= 1'b0;
      fetch_prep_s2_q      <= 1'b0;
      fetch_s1_ce_q        <= 6'd0;
      fetch_s2_ce_q        <= 5'd0;
      armed_ch_mask_q      <= 3'b000;
      cmd_beat_q           <= 2'd0;
      cmd_gen_done_q       <= 1'b0;
      cmd_s1_vld_q         <= 1'b0;
      cmd_s1_vld_ch_q      <= 3'b000;
      cmd_s1_beat_q        <= 2'd0;
      cmd_ch0_valid_q      <= 1'b0;
      cmd_ch1_valid_q      <= 1'b0;
      cmd_ch2_valid_q      <= 1'b0;
      evt_rcvd_mask_q      <= 3'b000;
      evt_beat_ch0_q       <= 2'd0;
      evt_beat_ch1_q       <= 2'd0;
      evt_beat_ch2_q       <= 2'd0;
      evt_err_mask_q       <= 3'b000;
      evt_err_code_ch0_q   <= 8'd0;
      evt_err_code_ch1_q   <= 8'd0;
      evt_err_code_ch2_q   <= 8'd0;
      evt_perf_captured_q  <= 1'b0;
      perf_push_phase_q    <= 2'd0;
      hub_cfg_valid_q      <= 1'b1;
      boot_desc_done_q     <= 1'b0;
      boot_is_moe_bias_q   <= 1'b0;
      boot_bias_done_q     <= 1'b0;
      ps_rd_req_valid_q    <= 1'b0;
      nq_wait_armed_q      <= 1'b0;
      nq_busy_seen_q       <= 1'b0;
      nq_guard_cnt_q       <= 4'd0;
      moe_phase_q          <= MOE_PHASE_GATE;
      moe_gate_c1_q        <= 1'b0;
      moe_evt_latched_q    <= 1'b0;
      moe_all_done_q       <= 1'b0;
      moe_drain_done_q     <= 1'b0;
      moe_err_latched_q    <= 1'b0;
      ocm_cmd_sent_q       <= 1'b0;
      ocm_send_telem_q     <= 1'b0;
      ocm_cmd_valid_q      <= 1'b0;
      done_pulse_q         <= 1'b0;
      err_flag_q           <= 1'b0;
      ocm_err_flag_q       <= 1'b0;
      err_code_q           <= 8'd0;
      stat_evt_valid_q     <= 1'b0;
    end else begin
      rst_released_q   <= 1'b1;
      desc_rd_en_q     <= 1'b0;
      hub_cfg_valid_q  <= 1'b0;
      done_pulse_q     <= 1'b0;
      stat_evt_valid_q <= 1'b0;

      // Drain command and OCM output slices whenever downstream accepts.
      if (cmd_ch0_valid_q && m_axis_cmd_ch0_tready) begin
        cmd_ch0_valid_q <= 1'b0;
      end
      if (cmd_ch1_valid_q && m_axis_cmd_ch1_tready) begin
        cmd_ch1_valid_q <= 1'b0;
      end
      if (cmd_ch2_valid_q && m_axis_cmd_ch2_tready) begin
        cmd_ch2_valid_q <= 1'b0;
      end
      if (ocm_cmd_valid_q && m_axis_ocm_cmd_tready) begin
        ocm_cmd_valid_q <= 1'b0;
      end
      if (ps_rd_req_valid_q && i_ps_rd_req_ready) begin
        ps_rd_req_valid_q <= 1'b0;
      end

      // Track NormQuant busy/idle completion when armed on NQ-backed ops.
      if (nq_wait_armed_q) begin
        if (i_nq_busy) begin
          nq_busy_seen_q <= 1'b1;
        end else if (nq_guard_cnt_q != 4'hF) begin
          nq_guard_cnt_q <= nq_guard_cnt_q + 4'd1;
        end
      end

      // Two-cycle perf event emitter to CSR (DSP active then DMA stall).
      if (perf_push_phase_q == 2'd1) begin
        stat_evt_valid_q  <= 1'b1;
        perf_push_phase_q <= 2'd2;
      end else if (perf_push_phase_q == 2'd2) begin
        stat_evt_valid_q  <= 1'b1;
        perf_push_phase_q <= 2'd0;
      end

      // Latch MoE router event pulses during S_BARRIER so none are missed.
      if (state_q == S_BARRIER) begin
        if (i_moe_route_evt[0]) begin
          moe_evt_latched_q <= 1'b1;
          moe_all_done_q    <= i_moe_route_evt[1];
          moe_err_latched_q <= i_moe_route_evt[3];
        end
        if (i_moe_route_evt[2]) begin
          moe_drain_done_q <= 1'b1;
        end
      end

      // 3-beat tile completion event deserializers for CH0, CH1, and CH2.
      if (evt_ch0_fire) begin
        if (evt_beat_ch0_q == 2'd0) begin
          if (s_axis_evt_ch0_tdata[10]) begin
            evt_err_mask_q[0]  <= 1'b1;
            evt_err_code_ch0_q <= s_axis_evt_ch0_tdata[18:11];
          end
        end
        if (s_axis_evt_ch0_tlast || (evt_beat_ch0_q == 2'd2)) begin
          evt_beat_ch0_q      <= 2'd0;
          evt_rcvd_mask_q[0]  <= 1'b1;
          evt_perf_captured_q <= 1'b1;
        end else begin
          evt_beat_ch0_q <= evt_beat_ch0_q + 2'd1;
        end
      end

      if (evt_ch1_fire) begin
        if (evt_beat_ch1_q == 2'd0) begin
          if (s_axis_evt_ch1_tdata[10]) begin
            evt_err_mask_q[1]  <= 1'b1;
            evt_err_code_ch1_q <= s_axis_evt_ch1_tdata[18:11];
          end
        end
        if (s_axis_evt_ch1_tlast || (evt_beat_ch1_q == 2'd2)) begin
          evt_beat_ch1_q      <= 2'd0;
          evt_rcvd_mask_q[1]  <= 1'b1;
          evt_perf_captured_q <= 1'b1;
        end else begin
          evt_beat_ch1_q <= evt_beat_ch1_q + 2'd1;
        end
      end

      if (evt_ch2_fire) begin
        if (evt_beat_ch2_q == 2'd0) begin
          if (s_axis_evt_ch2_tdata[10]) begin
            evt_err_mask_q[2]  <= 1'b1;
            evt_err_code_ch2_q <= s_axis_evt_ch2_tdata[18:11];
          end
        end
        if (s_axis_evt_ch2_tlast || (evt_beat_ch2_q == 2'd2)) begin
          evt_beat_ch2_q      <= 2'd0;
          evt_rcvd_mask_q[2]  <= 1'b1;
          evt_perf_captured_q <= 1'b1;
        end else begin
          evt_beat_ch2_q <= evt_beat_ch2_q + 2'd1;
        end
      end

      // Global watchdog timeout overrides any active state into S_ERR.
      if (wdt_abort) begin
        fetch_prep_s1_q <= 1'b0;
        fetch_prep_s2_q <= 1'b0;
        fetch_s1_ce_q   <= 6'd0;
        fetch_s2_ce_q   <= 5'd0;
        cmd_s1_vld_q    <= 1'b0;
        cmd_s1_vld_ch_q <= 3'b000;
        err_flag_q      <= 1'b1;
        err_code_q      <= ERR_CODE_WDT;
        state_q         <= S_ERR;
      end else begin
        case (state_q)
          S_IDLE: begin
            fetch_prep_s1_q   <= 1'b0;
            fetch_prep_s2_q   <= 1'b0;
            fetch_s1_ce_q     <= 6'd0;
            fetch_s2_ce_q     <= 5'd0;
            moe_phase_q       <= MOE_PHASE_GATE;
            moe_gate_c1_q     <= 1'b0;
            moe_evt_latched_q <= 1'b0;
            moe_all_done_q    <= 1'b0;
            moe_drain_done_q  <= 1'b0;
            moe_err_latched_q <= 1'b0;
            ocm_cmd_sent_q    <= 1'b0;
            ocm_send_telem_q  <= 1'b0;

            if (i_csr_start_pulse) begin
              err_flag_q     <= 1'b0;
              ocm_err_flag_q <= 1'b0;
              err_code_q     <= 8'd0;
              desc_idx_q     <= csr_desc_start;
              desc_rem_q     <= csr_desc_cnt;
              desc_use_cnt_q <= (csr_desc_cnt != 10'd0);
              desc_rd_en_q   <= 1'b1;
              state_q        <= S_FETCH;
            end else if (csr_boot_desc_go) begin
              err_flag_q         <= 1'b0;
              err_code_q         <= 8'd0;
              boot_desc_done_q   <= 1'b0;
              boot_is_moe_bias_q <= 1'b0;
              boot_bias_done_q   <= 1'b0;
              hub_cfg_valid_q    <= 1'b1;
              state_q            <= S_BOOT_LD;
            end else if (csr_gamma_go) begin
              err_flag_q         <= 1'b0;
              err_code_q         <= 8'd0;
              boot_desc_done_q   <= 1'b0;
              boot_is_moe_bias_q <= 1'b0;
              boot_bias_done_q   <= 1'b0;
              hub_cfg_valid_q    <= 1'b1;
              nq_wait_armed_q    <= 1'b1;
              nq_busy_seen_q     <= 1'b0;
              nq_guard_cnt_q     <= 4'd0;
              state_q            <= S_BOOT_LD;
            end else if (csr_spec_rollback) begin
              err_flag_q      <= 1'b0;
              err_code_q      <= 8'd0;
              desc_use_cnt_q  <= 1'b1;
              desc_rem_q      <= 10'd1;
              fetch_prep_s1_q <= 1'b1;
              fetch_s1_ce_q   <= 6'b11_1111;
              state_q         <= S_FETCH;
            end
          end

          S_FETCH: begin
            if (i_csr_cmd_valid) begin
              fetch_prep_s1_q <= 1'b1;
              fetch_s1_ce_q   <= 6'b11_1111;
            end else if (fetch_prep_s1_q) begin
              fetch_prep_s1_q <= 1'b0;
              fetch_s1_ce_q   <= 6'd0;
              fetch_prep_s2_q <= 1'b1;
              fetch_s2_ce_q   <= 5'b1_1111;
            end else if (fetch_prep_s2_q) begin
              fetch_prep_s2_q     <= 1'b0;
              fetch_s2_ce_q       <= 5'd0;
              evt_rcvd_mask_q     <= 3'b000;
              evt_err_mask_q      <= 3'b000;
              evt_beat_ch0_q      <= 2'd0;
              evt_beat_ch1_q      <= 2'd0;
              evt_beat_ch2_q      <= 2'd0;
              evt_perf_captured_q <= 1'b0;
              cmd_beat_q          <= 2'd0;
              cmd_gen_done_q      <= 1'b0;
              cmd_s1_vld_q        <= 1'b0;
              cmd_s1_vld_ch_q     <= 3'b000;
              moe_phase_q         <= MOE_PHASE_GATE;
              moe_gate_c1_q       <= 1'b0;
              moe_evt_latched_q   <= 1'b0;
              moe_all_done_q      <= 1'b0;
              moe_drain_done_q    <= 1'b0;
              moe_err_latched_q   <= 1'b0;
              ocm_cmd_sent_q      <= 1'b0;
              ocm_send_telem_q    <= 1'b0;
              seq_tag_q           <= seq_tag_next;

              if (!fetch_is_nop_q) begin
                armed_ch_mask_q <= fetch_armed_mask_q;
                hub_cfg_valid_q <= fetch_hub_cfg_vld_q;
                nq_wait_armed_q <= fetch_nq_arm_q;
                nq_busy_seen_q  <= 1'b0;
                nq_guard_cnt_q  <= 4'd0;
                if (fetch_is_boot_op_q) begin
                  boot_is_moe_bias_q <= fetch_boot_moe_bias_q;
                  boot_bias_done_q   <= 1'b0;
                end
                case (fetch_next_mode_q)
                  FETCH_NEXT_BOOT: state_q <= S_BOOT_LD;
                  FETCH_NEXT_DISP: state_q <= S_DISPATCH;
                  FETCH_NEXT_OCM:  state_q <= S_OCM_SYNC;
                  default:         state_q <= S_BARRIER;
                endcase
              end
            end
          end

          S_BOOT_LD: begin
            if (csr_desc_dma_done) begin
              boot_desc_done_q <= 1'b1;
            end
            if (i_moe_route_evt[30]) begin
              boot_bias_done_q <= 1'b1;
            end

            if (boot_rem_beats_q == 32'd0) begin
              if (!ps_rd_req_valid_q) begin
                if (boot_submode_q == BOOT_SUB_DESC_DMA) begin
                  if (boot_desc_done_q || csr_desc_dma_done) begin
                    boot_desc_done_q <= 1'b0;
                    done_pulse_q     <= 1'b1;
                    state_q          <= S_IDLE;
                  end
                end else if (boot_submode_q == BOOT_SUB_GAMMA_C) begin
                  if (nq_wait_done) begin
                    nq_wait_armed_q <= 1'b0;
                    done_pulse_q    <= 1'b1;
                    state_q         <= S_IDLE;
                  end
                end else if (boot_post_barrier_q) begin
                  state_q <= S_BARRIER;
                end else if (boot_is_moe_bias_q) begin
                  if (boot_bias_done_q || i_moe_route_evt[30]) begin
                    boot_is_moe_bias_q <= 1'b0;
                    boot_bias_done_q   <= 1'b0;
                  end
                end else if (nq_wait_done) begin
                  nq_wait_armed_q <= 1'b0;
                end
              end
            end else if ((!ps_rd_req_valid_q) || i_ps_rd_req_ready) begin
              ps_rd_req_valid_q <= 1'b1;
            end
          end

          S_DISPATCH: begin
            // Stage 1: single 512b->128b beat mux into cmd_s1_ch0_q.
            if ((!cmd_gen_done_q) && cmd_s1_can_load) begin
              cmd_s1_vld_q    <= 1'b1;
              cmd_s1_vld_ch_q <= 3'b111;
              cmd_s1_beat_q   <= cmd_beat_q;
              if (cmd_beat_q == 2'd3) begin
                cmd_beat_q     <= 2'd0;
                cmd_gen_done_q <= 1'b1;
              end else begin
                cmd_beat_q <= cmd_beat_q + 2'd1;
              end
            end else if (cmd_s1_vld_q && cmd_all_can_accept) begin
              cmd_s1_vld_q    <= 1'b0;
              cmd_s1_vld_ch_q <= 3'b000;
            end

            // Stage 2: broadcast cmd_s1_ch0_q + compact CH1/CH2 overrides to tile outputs.
            if (cmd_s1_vld_q && cmd_all_can_accept) begin
              if (armed_ch_mask_q[0]) begin
                cmd_ch0_valid_q <= 1'b1;
              end
              if (armed_ch_mask_q[1]) begin
                cmd_ch1_valid_q <= 1'b1;
              end
              if (armed_ch_mask_q[2]) begin
                cmd_ch2_valid_q <= 1'b1;
              end

              if (cmd_s1_beat_q == 2'd3) begin
                cmd_gen_done_q  <= 1'b0;
                cmd_s1_vld_q    <= 1'b0;
                cmd_s1_vld_ch_q <= 3'b000;
                if (fetch_is_boot_op_q) begin
                  state_q <= S_BOOT_LD;
                end else begin
                  state_q <= S_BARRIER;
                end
              end
            end
          end

          S_BARRIER: begin
            // Report tile errors immediately once armed events arrive (do not deadlock on tlast).
            if (barrier_tile_err) begin
              nq_wait_armed_q  <= 1'b0;
              err_flag_q       <= 1'b1;
              err_code_q       <= ERR_CODE_TILE;
              stat_evt_valid_q <= 1'b1;
              state_q          <= S_ERR;
            end else if (barrier_ok) begin
              if (fetch_is_moe_q) begin
                if (moe_err_latched_q) begin
                  nq_wait_armed_q <= 1'b0;
                  err_flag_q      <= 1'b1;
                  err_code_q      <= ERR_CODE_MOE;
                  state_q         <= S_ERR;
                end else if (moe_phase_q == MOE_PHASE_DRAIN) begin
                  if (moe_drain_done_q) begin
                    nq_wait_armed_q  <= 1'b0;
                    moe_phase_q      <= MOE_PHASE_GATE;
                    moe_gate_c1_q    <= 1'b0;
                    moe_drain_done_q <= 1'b0;
                    if (evt_perf_captured_q) begin
                      perf_push_phase_q <= 2'd1;
                    end
                    if (desc_q.flag_push_ocm) begin
                      state_q <= S_OCM_SYNC;
                    end
                  end
                end else if (moe_go_gate_c1) begin
                  moe_gate_c1_q   <= 1'b1;
                  evt_rcvd_mask_q <= 3'b000;
                  evt_err_mask_q  <= 3'b000;
                  armed_ch_mask_q <= desc_q.ch_mask;
                  cmd_beat_q      <= 2'd0;
                  cmd_gen_done_q  <= 1'b0;
                  cmd_s1_vld_q    <= 1'b0;
                  cmd_s1_vld_ch_q <= 3'b000;
                  seq_tag_q       <= seq_tag_next;
                  hub_cfg_valid_q <= 1'b1;
                  state_q         <= S_DISPATCH;
                end else if (moe_evt_latched_q) begin
                  moe_evt_latched_q <= 1'b0;
                  evt_rcvd_mask_q   <= 3'b000;
                  evt_err_mask_q    <= 3'b000;
                  if (moe_all_done_q) begin
                    moe_phase_q      <= MOE_PHASE_DRAIN;
                    armed_ch_mask_q  <= 3'b000;
                    moe_drain_done_q <= 1'b0;
                    nq_wait_armed_q  <= 1'b1;
                    nq_busy_seen_q   <= 1'b0;
                    nq_guard_cnt_q   <= 4'd0;
                    hub_cfg_valid_q  <= 1'b1;
                  end else if (moe_chunk_rows_q != 7'd0) begin
                    moe_phase_q     <= MOE_PHASE_EXP;
                    armed_ch_mask_q <= desc_q.ch_mask;
                    cmd_beat_q      <= 2'd0;
                    cmd_gen_done_q  <= 1'b0;
                    cmd_s1_vld_q    <= 1'b0;
                    cmd_s1_vld_ch_q <= 3'b000;
                    seq_tag_q       <= seq_tag_next;
                    hub_cfg_valid_q <= 1'b1;
                    state_q         <= S_DISPATCH;
                  end
                end
              end else begin
                nq_wait_armed_q <= 1'b0;
                if (evt_perf_captured_q) begin
                  perf_push_phase_q <= 2'd1;
                end
                if (desc_q.flag_push_ocm) begin
                  state_q <= S_OCM_SYNC;
                end
              end
            end
          end

          S_OCM_SYNC: begin
            if (!ocm_cmd_sent_q) begin
              if ((!ocm_cmd_valid_q) || m_axis_ocm_cmd_tready) begin
                ocm_cmd_valid_q  <= 1'b1;
                ocm_cmd_sent_q   <= 1'b1;
                ocm_send_telem_q <= ocm_hdr_flags_q[1];
              end
            end else if (ocm_send_telem_q) begin
              if ((!ocm_cmd_valid_q) || m_axis_ocm_cmd_tready) begin
                ocm_cmd_valid_q  <= 1'b1;
                ocm_send_telem_q <= 1'b0;
              end
            end else if (i_ocm_wr_done_evt[0]) begin
              ocm_cmd_sent_q <= 1'b0;
              if (i_ocm_wr_done_evt[1]) begin
                err_flag_q     <= 1'b1;
                ocm_err_flag_q <= 1'b1;
                err_code_q     <= ERR_CODE_OCM;
                state_q        <= S_ERR;
              end
            end
          end

          S_ERR: begin
            if (i_csr_start_pulse) begin
              err_flag_q     <= 1'b0;
              ocm_err_flag_q <= 1'b0;
              err_code_q     <= 8'd0;
              desc_idx_q     <= csr_desc_start;
              desc_rem_q     <= csr_desc_cnt;
              desc_use_cnt_q <= (csr_desc_cnt != 10'd0);
              desc_rd_en_q   <= 1'b1;
              state_q        <= S_FETCH;
            end
          end

          default: begin
            state_q <= S_IDLE;
          end
        endcase

        // Shared descriptor completion / next-descriptor advance (replaces 6 duplicated copies).
        if (desc_done_trigger) begin
          if (desc_is_final) begin
            done_pulse_q <= 1'b1;
            state_q      <= S_IDLE;
          end else begin
            desc_idx_q   <= desc_idx_next;
            desc_rem_q   <= desc_rem_next;
            desc_rd_en_q <= 1'b1;
            state_q      <= S_FETCH;
          end
        end
      end
    end
  end

  // Reset-free datapath registers (descriptor latch, precomputes, boot/cmd/cfg/ps/ocm payloads).
  // rtl-quality: allow sequential-block-without-reset -- reset-free sequencer payload registers
  always_ff @(posedge i_clk) begin
    if (desc_rb_lo) begin
      desc_lo_q <= desc_rb_const[127:0];
    end else if (desc_ld_lo) begin
      desc_lo_q <= i_csr_cmd_word[127:0];
    end
    if (desc_rb_hi) begin
      desc_hi_q <= desc_rb_const[255:128];
    end else if (desc_ld_hi) begin
      desc_hi_q <= i_csr_cmd_word[255:128];
    end

    // Reset-free descriptor read address, boot chunk state, MoE route payload, and stat payload.
    if (run_enabled && (!wdt_abort)) begin
      if (((state_q == S_IDLE) || (state_q == S_ERR)) && i_csr_start_pulse) begin
        desc_rd_addr_q <= csr_desc_start;
      end else if (desc_done_trigger && (!desc_is_final)) begin
        desc_rd_addr_q <= desc_idx_next;
      end

      if ((state_q == S_IDLE) && (!i_csr_start_pulse) && csr_boot_desc_go) begin
        boot_submode_q      <= BOOT_SUB_DESC_DMA;
        boot_aux_dest_q     <= airtllm_pkg::HUB_AUX_DESC;
        boot_is_mode_a_q    <= 1'b0;
        boot_post_barrier_q <= 1'b0;
        boot_rem_beats_q    <= {15'd0, csr_dma_xfer_cnt, 1'b0};
        boot_cur_addr_16b_q <= {csr_dma_src_hi4, csr_dma_src_16b};
      end else if ((state_q == S_IDLE) && (!i_csr_start_pulse) && csr_gamma_go) begin
        boot_submode_q      <= BOOT_SUB_GAMMA_C;
        boot_aux_dest_q     <= airtllm_pkg::HUB_AUX_GAMMA;
        boot_is_mode_a_q    <= 1'b0;
        boot_post_barrier_q <= 1'b0;
        boot_rem_beats_q    <= {16'd0, csr_dma_xfer_cnt};
        boot_cur_addr_16b_q <= {csr_dma_src_hi4, csr_dma_src_16b};
      end else if ((state_q == S_FETCH) && fetch_prep_s2_q &&
                   (!fetch_is_nop_q) && fetch_is_boot_op_q) begin
        boot_submode_q      <= fetch_boot_submode_q;
        boot_aux_dest_q     <= fetch_boot_aux_dst_q;
        boot_is_mode_a_q    <= fetch_boot_mode_a_q;
        boot_post_barrier_q <= fetch_boot_post_bar_q;
        boot_rem_beats_q    <= fetch_boot_rem_q;
        boot_cur_addr_16b_q <= fetch_boot_is_emb_q ? emb_addr_16b_q : fetch_boot_addr_q;
      end else if ((state_q == S_BOOT_LD) && (boot_rem_beats_q != 32'd0) &&
                   ((!ps_rd_req_valid_q) || i_ps_rd_req_ready)) begin
        if (boot_gt_32k) begin
          boot_rem_beats_q <= {boot_rem_beats_q[31:15] - 17'd1, boot_rem_beats_q[14:0]};
          boot_cur_addr_16b_q[35:15] <= boot_cur_addr_16b_q[35:15] +
              (boot_is_mode_a_q ? 21'd4 : 21'd1);
        end else begin
          boot_rem_beats_q <= 32'd0;
        end
      end

      if ((state_q == S_BARRIER) && i_moe_route_evt[0]) begin
        moe_expert_id_q  <= i_moe_route_evt[8:4];
        moe_chunk_rows_q <= (i_moe_route_evt[15:9] > TILE_MAX_ROWS_U7) ?
            TILE_MAX_ROWS_U7 : i_moe_route_evt[15:9];
      end

      if (barrier_tile_err) begin
        stat_evt_kind_q <= PERF_KIND_ERR;
        stat_evt_val_q  <= {
            evt_err_code_ch2_q,
            evt_err_code_ch1_q,
            evt_err_code_ch0_q,
            5'd0,
            evt_err_mask_q
        };
      end else if (perf_push_phase_q == 2'd1) begin
        stat_evt_kind_q <= PERF_KIND_DSP;
        stat_evt_val_q  <= evt_dsp_act_q;
      end else if (perf_push_phase_q == 2'd2) begin
        stat_evt_kind_q <= PERF_KIND_DMA;
        stat_evt_val_q  <= evt_dma_stall_q;
      end
    end

    // S_FETCH Stage-1 partitioned across 6 pure-FDRE CE leaves (max <=168 declared / <=159 live).
    if (fetch_s1_ce_q[0]) begin
      emb_addr_16b_q        <= {csr_emb_base_hi4, csr_emb_base_16b} +
          ({18'd0, csr_tok_id} * {20'd0, desc_q.aux_word_lo[15:0]});
      fetch_is_nop_q        <= fetch_is_nop_d;
      fetch_is_moe_q        <= desc_is_moe_d;
      fetch_batch_gt42_q    <= (eff_batch_m > TILE_MAX_ROWS_U8);
      fetch_armed_mask_q    <= fetch_armed_mask_d;
      fetch_hub_cfg_vld_q   <= fetch_hub_cfg_vld_d;
      fetch_nq_arm_q        <= fetch_nq_arm_d;
      fetch_is_boot_op_q    <= fetch_is_boot_op_d;
      fetch_boot_is_emb_q   <= fetch_boot_is_emb_d;
      fetch_boot_submode_q  <= fetch_boot_submode_d;
      fetch_boot_aux_dst_q  <= fetch_boot_aux_dst_d;
      fetch_boot_mode_a_q   <= fetch_boot_mode_a_d;
      fetch_boot_post_bar_q <= fetch_boot_post_bar_d;
      fetch_boot_moe_bias_q <= fetch_boot_moe_bias_d;
      fetch_boot_rem_q      <= fetch_boot_rem_d;
      fetch_boot_addr_q     <= fetch_boot_addr_d;
      fetch_next_mode_q     <= fetch_next_mode_d;
      lmh_base_ch1_q        <= ch1_base_pre;
      lmh_base_ch2_q        <= ch2_base_pre;
    end
    if (fetch_s1_ce_q[1]) begin
      fetch_cmd_opcode_q    <= desc_is_moe_d ? airtllm_pkg::OP_GEMM : desc_q.opcode;
      fetch_cmd_wgt_fmt_q   <= desc_is_moe_d ? airtllm_pkg::WGT_FMT_W_INT8 : eff_wgt_fmt;
      fetch_cmd_flags_q     <= {eff_cmd_flags_hi, desc_is_moe_d, eff_cmd_flags_lo};
      fetch_cmd_dim_n_q     <= desc_is_moe_d ? 16'd32 : desc_q.dim_n_ch0;
      fetch_cmd_batch_m_q   <= (desc_is_moe_d && (eff_batch_m > TILE_MAX_ROWS_U8)) ?
          TILE_MAX_ROWS_U8 : eff_batch_m;
      fetch_cmd_wgt_base_q  <= (desc_is_moe_d && (desc_q.aux_word_lo != 32'd0)) ?
          desc_q.aux_word_lo : desc_q.base_ch0_beat;
      fetch_cmd_tscale_q    <= desc_is_moe_d ? airtllm_pkg::FP32_ONE : eff_tscale;
      fetch_cmd_aux_base_q  <= (desc_q.opcode == airtllm_pkg::OP_FA2_ATTN) ?
          {6'd0, desc_q.aux_word_hi[15:0], 10'd0} :
          (desc_is_moe_d ? 32'd0 : desc_q.aux_word_lo);
    end
    if (fetch_s1_ce_q[2]) begin
      eff_pos_q             <= eff_pos;
      eff_kv_len_q          <= eff_kv_len;
      eff_batch_m_q         <= eff_batch_m;
      eff_fa2_sc_ch0_q      <= (desc_q.opcode == airtllm_pkg::OP_FUSED_SHORTCONV) ?
          {7'd0, (eff_pos == 20'd0), desc_q.dim_n_ch0[10:3], desc_q.dim_n_ch0} :
          desc_q.aux_word_lo;
      eff_fa2_sc_ch1_q      <= (desc_q.opcode == airtllm_pkg::OP_FUSED_SHORTCONV) ?
          {7'd0, (eff_pos == 20'd0), desc_q.dim_n_ch1[10:3], desc_q.dim_n_ch1} :
          desc_q.aux_word_lo;
      eff_fa2_sc_ch2_q      <= (desc_q.opcode == airtllm_pkg::OP_FUSED_SHORTCONV) ?
          {7'd0, (eff_pos == 20'd0), desc_q.dim_n_ch2[10:3], desc_q.dim_n_ch2} :
          desc_q.aux_word_lo;
    end
    if (fetch_s1_ce_q[3]) begin
      desc_hub_cfg_q        <= desc_hub_cfg_word;
    end
    if (fetch_s1_ce_q[4]) begin
      ch2_dim_k_q           <= ((desc_q.opcode == airtllm_pkg::OP_GEMM) &&
          desc_q.flag_moe_asym_split && (desc_q.aux_word_hi[15:0] != 16'd0)) ?
          desc_q.aux_word_hi[15:0] : desc_q.dim_k;
      ocm_hdr_flags_q       <= ocm_hdr_flags;
      ocm_use_aux_magic_q   <= (desc_q.opcode == airtllm_pkg::OP_OCM_FLUSH) &&
          (desc_q.aux_word_hi != 32'd0);
      moe_beats_nb_gu_q     <= moe_beats_nb_gu;
      moe_nblks_dn_q        <= moe_nblks_dn;
      moe_nblks_gu_ch0_q    <= moe_nblks_gu_ch0;
      moe_nblks_gu_ch1_q    <= moe_nblks_gu_ch1;
      moe_nblks_gu_ch2_q    <= moe_nblks_gu_ch2;
      moe_beats_nb_dn_ch0_q <= moe_beats_nb_dn_ch0;
      moe_beats_nb_dn_ch1_q <= moe_beats_nb_dn_ch1;
      moe_beats_nb_dn_ch2_q <= moe_beats_nb_dn_ch2;
    end
    if (fetch_s1_ce_q[5]) begin
      fetch_cmd_pf_base_q   <= (desc_q.opcode == airtllm_pkg::OP_FUSED_SHORTCONV) ?
          32'd0 : desc_q.aux_word_hi;
      fetch_cmd_pf_kblks_q  <= (desc_q.opcode == airtllm_pkg::OP_GEMM) ?
          desc_q.aux_word_hi[31:16] : 16'd0;
      eff_tscale_q          <= eff_tscale;
      eff_tile_boot_beats_q <= eff_tile_boot_beats;
      ocm_hdr_beats_q       <= ocm_hdr_beats;
      ocm_target_addr_q     <= {7'd0, csr_ocm_hi_nz, csr_ocm_base_16b, 4'd0};
    end

    // S_FETCH Stage-2 partitioned across 5 pure-FDRE CE leaves (max <=128 CE+Data loads/leaf).
    if (fetch_s2_ce_q[0]) begin
      cmd_pkt_base_q.opcode             <= airtllm_pkg::airtllm_opcode_e'(fetch_cmd_opcode_q);
      cmd_pkt_base_q.wgt_fmt            <= airtllm_pkg::airtllm_wgt_fmt_e'(fetch_cmd_wgt_fmt_q);
      cmd_pkt_base_q.act_fmt            <= desc_q.act_fmt;
      cmd_pkt_base_q.ch_id              <= 2'd0;
      cmd_pkt_base_q.cmd_seq_tag        <= seq_tag_next;
      cmd_pkt_base_q.cmd_flags          <= fetch_cmd_flags_q;
      cmd_pkt_base_q.dim_k              <= desc_q.dim_k;
      cmd_pkt_base_q.dim_n              <= fetch_cmd_dim_n_q;
      cmd_pkt_base_q.batch_m            <= fetch_cmd_batch_m_q;
      cmd_pkt_base_q.layer_idx          <= {2'd0, desc_q.layer_idx};
      cmd_pkt_base_q.pos                <= eff_pos_q[15:0];
      cmd_pkt_base_q.kv_len             <= eff_kv_len_q[15:0];
      cmd_pkt_base_q.dim_n_offset_div16 <= 16'd0;
      cmd_pkt_base_q.moe_expert_id      <= 16'd0;
    end else if (moe_go_gate_c1) begin
      cmd_pkt_base_q.batch_m     <= eff_batch_m_q - TILE_MAX_ROWS_U8;
      cmd_pkt_base_q.cmd_seq_tag <= seq_tag_next;
    end else if (moe_go_exp) begin
      cmd_pkt_base_q.opcode        <= airtllm_pkg::OP_FUSED_MLP;
      cmd_pkt_base_q.wgt_fmt       <= desc_q.wgt_fmt;
      cmd_pkt_base_q.cmd_flags[7]  <= 1'b0;
      cmd_pkt_base_q.dim_n         <= desc_q.dim_n_ch0;
      cmd_pkt_base_q.batch_m       <= {1'b0, moe_chunk_rows_q};
      cmd_pkt_base_q.moe_expert_id <= {11'd0, moe_expert_id_q};
      cmd_pkt_base_q.cmd_seq_tag   <= seq_tag_next;
    end
    if (fetch_s2_ce_q[1]) begin
      cmd_pkt_base_q.aux_base_beat      <= fetch_cmd_aux_base_q;
      cmd_pkt_base_q.prefetch_base_beat <= fetch_cmd_pf_base_q;
      cmd_pkt_base_q.fa2_or_sc_cfg      <= eff_fa2_sc_ch0_q;
      cmd_pkt_base_q.rms_eps_fp32       <= csr_rms_eps;
    end
    if (fetch_s2_ce_q[2]) begin
      cmd_pkt_base_q.vocab_valid_cnt      <= vocab_total_pre;
      cmd_pkt_base_q.vocab_base_id        <= 18'd0;
      cmd_pkt_base_q.prefetch_kblks       <= fetch_cmd_pf_kblks_q;
      cmd_pkt_base_q.boot_beats_lo        <= eff_tile_boot_beats_q[11:0];
      cmd_pkt_base_q.boot_beats_hi        <= eff_tile_boot_beats_q[31:12];
      cmd_pkt_base_q.row_base_idx         <= 16'd0;
      cmd_pkt_base_q.sub_n_blk_cnt        <= 16'd0;
      cmd_pkt_base_q.reserved_cmd         <= 20'd0;
      cmd_pkt_base_q.pos_hi               <= eff_pos_q[19:16];
      cmd_pkt_base_q.kv_len_hi            <= eff_kv_len_q[19:16];
      cmd_pkt_base_q.kv_head_stride_beats <= csr_kv_head_stride;
    end
    if (fetch_s2_ce_q[3]) begin
      ch1_wgt_base_q       <= desc_q.base_ch1_beat;
      ch2_wgt_base_q       <= desc_q.base_ch2_beat;
      ch12_gate_nop_q      <= fetch_is_moe_q;
      moe_wgu_stride_ch0_q <= {12'd0, moe_nblks_gu_ch0_q} * {10'd0, moe_beats_nb_gu_q};
      moe_wgu_stride_ch1_q <= {12'd0, moe_nblks_gu_ch1_q} * {10'd0, moe_beats_nb_gu_q};
      moe_wgu_stride_ch2_q <= {12'd0, moe_nblks_gu_ch2_q} * {10'd0, moe_beats_nb_gu_q};
    end else if (moe_go_exp) begin
      ch1_wgt_base_q  <= moe_exp_base_ch1_q;
      ch2_wgt_base_q  <= moe_exp_base_ch2_q;
      ch12_gate_nop_q <= 1'b0;
    end
    if (fetch_s2_ce_q[4]) begin
      cmd_pkt_base_q.wgt_base_beat <= fetch_cmd_wgt_base_q;
      cmd_pkt_base_q.tscale_fp32   <= fetch_cmd_tscale_q;
    end else if (moe_go_exp) begin
      cmd_pkt_base_q.wgt_base_beat <= moe_exp_base_ch0_q;
      cmd_pkt_base_q.tscale_fp32   <= eff_tscale_q;
    end

    // Fold Wdn multiply + Wgu stride add into 3 DSP48E2 MACCs (0 fabric 26b adders).
    if ((state_q == S_DISPATCH) && ch12_gate_nop_q) begin
      moe_exp_stride_ch0_q <= moe_wgu_stride_ch0_q +
          ({13'd0, moe_nblks_dn_q} * {10'd0, moe_beats_nb_dn_ch0_q});
      moe_exp_stride_ch1_q <= moe_wgu_stride_ch1_q +
          ({13'd0, moe_nblks_dn_q} * {10'd0, moe_beats_nb_dn_ch1_q});
      moe_exp_stride_ch2_q <= moe_wgu_stride_ch2_q +
          ({13'd0, moe_nblks_dn_q} * {10'd0, moe_beats_nb_dn_ch2_q});
    end

    // 26b x 5b + 32b unsigned MACC -> 1 single DSP48E2 per channel (0 fabric 32b base adders).
    if ((state_q == S_BARRIER) && i_moe_route_evt[0]) begin
      moe_exp_base_ch0_q <= desc_q.base_ch0_beat +
          ({27'd0, i_moe_route_evt[8:4]} * {6'd0, moe_exp_stride_ch0_q});
      moe_exp_base_ch1_q <= desc_q.base_ch1_beat +
          ({27'd0, i_moe_route_evt[8:4]} * {6'd0, moe_exp_stride_ch1_q});
      moe_exp_base_ch2_q <= desc_q.base_ch2_beat +
          ({27'd0, i_moe_route_evt[8:4]} * {6'd0, moe_exp_stride_ch2_q});
    end

    // Event perf telemetry capture (beat 1 carries cyc_dsp_active & cyc_dma_stall).
    if (evt_ch0_fire && (evt_beat_ch0_q == 2'd1)) begin
      evt_dsp_act_q   <= s_axis_evt_ch0_tdata[31:0];
      evt_dma_stall_q <= s_axis_evt_ch0_tdata[63:32];
    end else if (evt_ch1_fire && (evt_beat_ch1_q == 2'd1) && (!armed_ch_mask_q[0])) begin
      evt_dsp_act_q   <= s_axis_evt_ch1_tdata[31:0];
      evt_dma_stall_q <= s_axis_evt_ch1_tdata[63:32];
    end else if (evt_ch2_fire && (evt_beat_ch2_q == 2'd1) &&
                 (!armed_ch_mask_q[0]) && (!armed_ch_mask_q[1])) begin
      evt_dsp_act_q   <= s_axis_evt_ch2_tdata[31:0];
      evt_dma_stall_q <= s_axis_evt_ch2_tdata[63:32];
    end

    // Registered 128-bit hub_cfg_word update (shared next-value builder).
    if (hub_cfg_load_en) begin
      hub_cfg_word_q <= hub_cfg_next;
    end

    // Registered 128-bit command beat pipeline (Stage 1 beat select -> Stage 2 CH0/1/2 outputs).
    if ((state_q == S_DISPATCH) && (!cmd_gen_done_q) && cmd_s1_can_load) begin
      cmd_s1_ch0_q    <= cmd_beat_word_ch0;
      cmd_s1_ch1_lo_q <= cmd_beat_lo_ch1;
      cmd_s1_ch2_lo_q <= cmd_beat_lo_ch2;
    end
    if (cmd_out_load_ch0) begin
      cmd_ch0_data_q <= cmd_s1_ch0_q;
      cmd_ch0_last_q <= (cmd_s1_beat_q == 2'd3);
    end
    if (cmd_out_load_ch1) begin
      cmd_ch1_data_q <= cmd_beat_word_ch1;
      cmd_ch1_last_q <= (cmd_s1_beat_q == 2'd3);
    end
    if (cmd_out_load_ch2) begin
      cmd_ch2_data_q <= cmd_beat_word_ch2;
      cmd_ch2_last_q <= (cmd_s1_beat_q == 2'd3);
    end

    // Registered 96-bit PS-HP read request packet.
    if ((state_q == S_BOOT_LD) && (boot_rem_beats_q != 32'd0) &&
        ((!ps_rd_req_valid_q) || i_ps_rd_req_ready)) begin
      ps_rd_req_pkt_q <= ps_req_next;
    end

    // Registered 128-bit OCM write command / telemetry payload.
    if (state_q == S_OCM_SYNC) begin
      if ((!ocm_cmd_sent_q) && ((!ocm_cmd_valid_q) || m_axis_ocm_cmd_tready)) begin
        ocm_cmd_data_q <= {
            ocm_hdr_flags_q,
            ocm_hdr_beats_q,
            ocm_target_addr_q,
            ocm_hdr_magic,
            24'd0
        };
        ocm_cmd_last_q <= !ocm_hdr_flags_q[1];
      end else if (ocm_send_telem_q && ((!ocm_cmd_valid_q) || m_axis_ocm_cmd_tready)) begin
        ocm_cmd_data_q <= {32'd0, evt_dma_stall_q, evt_dsp_act_q, 24'd0, seq_tag_q};
        ocm_cmd_last_q <= 1'b1;
      end
    end
  end

  // Pure registered outputs.
  assign o_desc_rd_en   = desc_rd_en_q;
  assign o_desc_rd_addr = desc_rd_addr_q;

  assign o_seq_stat_word = {
      seq_moe_act_q,
      ocm_err_flag_q,
      stat_evt_val_q,
      stat_evt_kind_q,
      1'b0,
      1'b0,
      stat_evt_valid_q,
      desc_idx_q,
      err_code_q,
      dbg_state_q,
      seq_boot_act_q,
      err_flag_q,
      done_pulse_q,
      seq_busy_q
  };

  assign m_axis_cmd_ch0_tvalid = cmd_ch0_valid_q;
  assign m_axis_cmd_ch0_tdata  = cmd_ch0_data_q;
  assign m_axis_cmd_ch0_tlast  = cmd_ch0_last_q;

  assign m_axis_cmd_ch1_tvalid = cmd_ch1_valid_q;
  assign m_axis_cmd_ch1_tdata  = cmd_ch1_data_q;
  assign m_axis_cmd_ch1_tlast  = cmd_ch1_last_q;

  assign m_axis_cmd_ch2_tvalid = cmd_ch2_valid_q;
  assign m_axis_cmd_ch2_tdata  = cmd_ch2_data_q;
  assign m_axis_cmd_ch2_tlast  = cmd_ch2_last_q;

  assign o_hub_cfg_valid       = hub_cfg_valid_q;
  assign o_hub_cfg_word        = hub_cfg_word_q;

  assign o_ps_rd_req_valid     = ps_rd_req_valid_q;
  assign o_ps_rd_req_pkt       = ps_rd_req_pkt_q;

  assign m_axis_ocm_cmd_tvalid = ocm_cmd_valid_q;
  assign m_axis_ocm_cmd_tdata  = ocm_cmd_data_q;
  assign m_axis_ocm_cmd_tlast  = ocm_cmd_last_q;
endmodule
