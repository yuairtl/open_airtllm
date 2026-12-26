// Clean-room MoE Gate/Top-4 core (1-exp/cyc Top-4, 1-cyc empty skip, 42-row chunk, registered ops).
// RTL_STRUCTURE: behavioral
// RTL_CHILD_INSTANCE_SITES: 0
module airtllm_moe_gate_topk_core (
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic         i_clk,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         i_rst_n,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         i_cfg_valid,
  /* verilator lint_off UNUSEDSIGNAL */
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic [127:0] i_cfg_word,
  /* verilator lint_on UNUSEDSIGNAL */
  // Router logit stream (TUSER_MOE_GATE, 8 beats x 4xFP32 per row)
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         s_axis_gate_tvalid,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         s_axis_gate_tready,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic [127:0] s_axis_gate_tdata,
  // Expert bias preload stream (8 beats x 4xFP32 = 32 experts)
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         s_axis_bias_rd_tvalid,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         s_axis_bias_rd_tready,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic [127:0] s_axis_bias_rd_tdata,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         s_axis_bias_rd_tlast,
  // Registered route event word to u_desc_seq
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [31:0]  o_moe_route_evt_q,
  // Gather slot stream to u_norm_quant
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         o_gather_slot_valid_q,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  output logic [15:0]  o_gather_slot_id_q,
  // Handshake and chunk table load to u_moe_scat_drain
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         o_layer_clear_q,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         o_chunk_wr_en_q,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  output logic [5:0]   o_chunk_wr_idx_q,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  output logic [5:0]   o_chunk_wr_row_q,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  output logic [31:0]  o_chunk_wr_wgt_q,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         o_scat_start_q,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  output logic [6:0]   o_scat_rows_q,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         o_drain_start_q,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         i_scat_chunk_done,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         i_drain_done,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         i_scat_err,
  // Single-write memory leaf interface (u_mem)
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         o_bias_wr_en_q,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  output logic [2:0]   o_bias_wr_addr_q,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  output logic [127:0] o_bias_wr_data_q,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  output logic [4:0]   o_bias_rd_exp_q,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic [31:0]  i_bias_rd_q,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         o_cnt_wr_en_q,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  output logic [4:0]   o_cnt_wr_addr_q,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  output logic [6:0]   o_cnt_wr_data_q,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  output logic [4:0]   o_cnt_rd_addr_q,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic [6:0]   i_cnt_rd_q,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         o_bkt_wr_en_q,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  output logic [10:0]  o_bkt_wr_addr_q,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  output logic [7:0]   o_bkt_wr_data_q,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  output logic [10:0]  o_bkt_rd_addr_q,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic [7:0]   i_bkt_rd_q,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         o_wgt_wr_en_q,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  output logic [7:0]   o_wgt_wr_addr_q,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  output logic [31:0]  o_wgt_wr_data_q,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  output logic [7:0]   o_wgt_rd_addr_q,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic [31:0]  i_wgt_rd_q,
  // Strictly registered FP32 operator bank interface (u_gate_ops)
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         o_l2e_valid_q,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  output logic [31:0]  o_neg_logit_q,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic [31:0]  i_c0_q,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic [31:0]  i_c1_q,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic [31:0]  i_df_q,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic [8:0]   i_int_k_q,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic [1:0]   i_clamp_q,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  output logic [31:0]  o_a1_c1_q,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  output logic [31:0]  o_h2_df_q,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  output logic [31:0]  o_a2_c0_q,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         i_a2_valid_q,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic [31:0]  i_a2_poly_q,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         o_den_valid_q,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  output logic [31:0]  o_exp2_val_q,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         i_den_valid_q,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic [31:0]  i_den_sum_q,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         o_rom_soft_clr,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         o_rom_valid_q,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  output logic [30:0]  o_rom_mag_q,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         i_rcp_valid_q,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic [31:0]  i_rcp_raw_q,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         o_add_valid_q,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  output logic [31:0]  o_add_a_q,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  output logic [31:0]  o_add_b_q,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         i_add_valid_q,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic [31:0]  i_add_sum_q,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         o_mul_valid_q,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  output logic [31:0]  o_mul_a_q,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  output logic [31:0]  o_mul_b_q,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         i_mul_valid_q,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic [31:0]  i_mul_prod_q
);
  localparam bit [31:0] FP32_QNAN       = 32'h7FC0_0000;
  localparam bit [31:0] NEG_INF_KEY     = 32'h007F_FFFF;
  localparam bit [6:0]  TILE_MAX_ROW_U7 = 7'd42;
  localparam bit [5:0]  GATE_C1_BASE_U6 = 6'd42;
  localparam bit [1:0]  CLAMP_NONE      = 2'd0;
  localparam bit [1:0]  CLAMP_ZERO      = 2'd1;
  localparam bit [1:0]  CLAMP_INF       = 2'd2;
  localparam bit [1:0]  RCP_SPEC_NORM   = 2'd0;
  localparam bit [1:0]  RCP_SPEC_ZERO   = 2'd1;
  localparam bit [1:0]  RCP_SPEC_INF    = 2'd2;
  localparam bit [1:0]  RCP_SPEC_NAN    = 2'd3;
  localparam int unsigned EXP2_PIPE_LEN = 33;
  localparam int unsigned RCP_PIPE_LEN  = 35;

  // 6-state one-hot MoE Gate/Top-4/Chunking FSM.
  typedef enum logic [5:0] {
    S_IDLE       = 6'b000001,
    S_LOAD_BIAS  = 6'b000010,
    S_SIG_TOPK   = 6'b000100,
    S_NORM_WGT   = 6'b001000,
    S_SCAN_BKT   = 6'b010000,
    S_EMIT_CHUNK = 6'b100000
  } gate_state_e;

  // Sub-phase encoding within S_NORM_WGT.
  localparam bit [3:0] NW_ADD01   = 4'd0;
  localparam bit [3:0] NW_ADD23   = 4'd1;
  localparam bit [3:0] NW_WAIT1   = 4'd2;
  localparam bit [3:0] NW_WAIT2   = 4'd3;
  localparam bit [3:0] NW_WAITSUM = 4'd4;
  localparam bit [3:0] NW_WAITRCP = 4'd5;
  localparam bit [3:0] NW_MULNORM = 4'd6;
  localparam bit [3:0] NW_WAITWN  = 4'd7;
  localparam bit [3:0] NW_MULSCL  = 4'd8;
  localparam bit [3:0] NW_WAITSC  = 4'd9;
  localparam bit [3:0] NW_BKT_RD  = 4'd10;
  localparam bit [3:0] NW_BKT_RD2 = 4'd11;
  localparam bit [3:0] NW_BKT_WR  = 4'd12;

  // Exact hardware sortable uint32 key matching Golden fp32_to_sortable_u32 (-0.0 == +0.0).
  function automatic logic [31:0] fp32_to_sortable_u32(input logic [31:0] u);
    logic [31:0] canon;
    canon = (u == 32'h8000_0000) ? 32'h0000_0000 : u;
    fp32_to_sortable_u32 = canon[31] ? (~canon) : (canon ^ 32'h8000_0000);
  endfunction

  // Exact FP32 power-of-2 shift preserving sign bit (matches Golden fp32_ldexp_u32).
  function automatic logic [31:0] fp32_ldexp_s(
    input logic [31:0]       x_in,
    input logic signed [8:0] shift_val
  );
    logic signed [9:0] new_exp;
    if ((x_in[30:23] == 8'h00) || (x_in[30:23] == 8'hFF)) begin
      fp32_ldexp_s = x_in;
    end else begin
      new_exp = $signed({2'b00, x_in[30:23]}) + $signed({shift_val[8], shift_val});
      if (new_exp >= 10'sd255) begin
        fp32_ldexp_s = {x_in[31], airtllm_pkg::FP32_POS_INF[30:0]};
      end else if (new_exp <= 10'sd0) begin
        fp32_ldexp_s = {x_in[31], 31'd0};
      end else begin
        fp32_ldexp_s = {x_in[31], new_exp[7:0], x_in[22:0]};
      end
    end
  endfunction

  // Resolve RCP special case from FP32 input (sign-aware for NaN/Inf/Zero).
  function automatic logic [1:0] rcp_classify(input logic [31:0] x_in);
    if (x_in[30:23] == 8'hFF) begin
      rcp_classify = (x_in[22:0] != 23'd0) ? RCP_SPEC_NAN : RCP_SPEC_INF;
    end else if (x_in[30:23] == 8'h00) begin
      rcp_classify = RCP_SPEC_ZERO;
    end else if (x_in[31]) begin
      rcp_classify = RCP_SPEC_NAN;
    end else begin
      rcp_classify = RCP_SPEC_NORM;
    end
  endfunction

  // Stage-2 local synchronous reset.
  (* CLOCK_BUFFER_TYPE = "NONE", equivalent_register_removal = "no",
     shreg_extract = "no", keep = "true" *)
  logic local_rst_n_q;
  logic        rst_released_q;
  gate_state_e state_q;

  // Layer configuration shadow registers (overwritten on cfg_cmd_gate).
  (* direct_reset = "no", extract_reset = "no" *)
  logic        cfg_use_bias_q;
  (* direct_reset = "no", extract_reset = "no" *)
  logic        cfg_norm_prob_q;
  (* direct_reset = "no", extract_reset = "no" *)
  logic [5:0]  cfg_rows_m1_q;
  (* direct_reset = "no", extract_reset = "no" *)
  logic [31:0] cfg_scale_fp32_q;

  // Bias loader and bucket-count clear counters.
  logic [2:0]  bias_beat_q;
  logic        clr_bkt_active_q;
  logic [4:0]  clr_bkt_idx_q;
  logic        drain_wait_q;

  // Independent background Gate Chunk-1 Gather emitter (M > 42).
  logic        gate_gath_active_q;
  (* direct_reset = "no", extract_reset = "no" *)
  logic [5:0]  gate_gath_src_q;
  (* direct_reset = "no", extract_reset = "no" *)
  logic [5:0]  gate_gath_dst_q;

  // S_SIG_TOPK row/beat/lane unpacker and 4-slot Top-4 sorter registers.
  logic [5:0]  cur_row_q;
  logic [2:0]  logit_beat_q;
  logic [1:0]  logit_lane_q;
  logic        logit_buf_vld_q;
  logic        logit_row_sent_q;
  (* direct_reset = "no", extract_reset = "no" *)
  logic [127:0] logit_buf_q;
  (* direct_reset = "no", extract_reset = "no" *)
  logic [31:0] top_key_q [0:3];
  (* direct_reset = "no", extract_reset = "no" *)
  logic [4:0]  top_id_q [0:3];
  (* direct_reset = "no", extract_reset = "no" *)
  logic [31:0] top_prob_q [0:3];
  // 1-stage score register isolating u_add_shared from the 4-slot Top-4 sorter.
  logic        score_vld_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [31:0] score_key_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [4:0]  score_exp_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [31:0] score_prob_q;

  // S_NORM_WGT normalization, scaling, and bucket append registers (explicit scalars -> 0 LUTRAM).
  logic [3:0]  nw_step_q;
  logic [1:0]  nw_idx_q;
  logic [1:0]  nw_rx_cnt_q;
  (* direct_reset = "no", extract_reset = "no" *)
  logic [31:0] nw_w01_q;
  (* direct_reset = "no", extract_reset = "no" *)
  logic [31:0] nw_inv_sum_q;
  (* direct_reset = "no", extract_reset = "no" *)
  logic [31:0] nw_wn0_q;
  (* direct_reset = "no", extract_reset = "no" *)
  logic [31:0] nw_wn1_q;
  (* direct_reset = "no", extract_reset = "no" *)
  logic [31:0] nw_wn2_q;
  (* direct_reset = "no", extract_reset = "no" *)
  logic [31:0] nw_wn3_q;

  // 32-expert non-empty bitmap + scan/chunking state.
  logic [31:0] exp_nonempty_q;
  logic [5:0]  empty_skipped_q;
  logic [5:0]  scan_exp_q;
  logic [1:0]  scan_cnt_pend_q;
  logic        scan_wait_ack_q;
  (* direct_reset = "no", extract_reset = "no" *)
  logic [6:0]  bkt_total_q;
  (* direct_reset = "no", extract_reset = "no" *)
  logic [6:0]  chunk_base_q;
  (* direct_reset = "no", extract_reset = "no" *)
  logic [6:0]  chunk_rows_q;
  (* direct_reset = "no", extract_reset = "no" *)
  logic        chunk_is_last_q;

  // S_EMIT_CHUNK BRAM reader pipeline (2c bkt_entry_mem -> 2c top4_w_mem -> emit, 0 SRL LUTs).
  logic [6:0]  emit_rd_idx_q;
  logic        emit_rd_done_q;
  logic        emit_wait_scat_q;
  (* shreg_extract = "no" *)
  logic [2:0]  bkt_rd_vpipe_q;
  (* shreg_extract = "no" *)
  logic [2:0]  wgt_rd_vpipe_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [5:0]  bkt_rd_dst_pipe_q [0:2];
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [11:0] wgt_rd_meta_pipe_q [0:2];

  // Registered outputs to u_desc_seq, u_norm_quant, u_moe_scat_drain, and u_mem.
  logic [31:0] moe_route_evt_q;
  logic        gather_slot_valid_q;
  (* direct_reset = "no", extract_reset = "no" *)
  logic [15:0] gather_slot_id_q;
  logic        layer_clear_q;
  logic        chunk_wr_en_q;
  (* direct_reset = "no", extract_reset = "no" *)
  logic [5:0]  chunk_wr_idx_q;
  (* direct_reset = "no", extract_reset = "no" *)
  logic [5:0]  chunk_wr_row_q;
  (* direct_reset = "no", extract_reset = "no" *)
  logic [31:0] chunk_wr_wgt_q;
  logic        scat_start_q;
  (* direct_reset = "no", extract_reset = "no" *)
  logic [6:0]  scat_rows_q;
  logic        drain_start_q;

  logic        bias_wr_en_q;
  (* direct_reset = "no", extract_reset = "no" *)
  logic [2:0]  bias_wr_addr_q;
  (* direct_reset = "no", extract_reset = "no" *)
  logic [127:0] bias_wr_data_q;
  (* direct_reset = "no", extract_reset = "no" *)
  logic [4:0]  bias_rd_exp_q;
  logic        cnt_wr_en_q;
  (* direct_reset = "no", extract_reset = "no" *)
  logic [4:0]  cnt_wr_addr_q;
  (* direct_reset = "no", extract_reset = "no" *)
  logic [6:0]  cnt_wr_data_q;
  (* direct_reset = "no", extract_reset = "no" *)
  logic [4:0]  cnt_rd_addr_q;
  logic        bkt_wr_en_q;
  (* direct_reset = "no", extract_reset = "no" *)
  logic [10:0] bkt_wr_addr_q;
  (* direct_reset = "no", extract_reset = "no" *)
  logic [7:0]  bkt_wr_data_q;
  (* direct_reset = "no", extract_reset = "no" *)
  logic [10:0] bkt_rd_addr_q;
  logic        wgt_wr_en_q;
  (* direct_reset = "no", extract_reset = "no" *)
  logic [7:0]  wgt_wr_addr_q;
  (* direct_reset = "no", extract_reset = "no" *)
  logic [31:0] wgt_wr_data_q;
  (* direct_reset = "no", extract_reset = "no" *)
  logic [7:0]  wgt_rd_addr_q;

  // Strictly registered FP32 operator inputs (plain FDREs; SRL on fixed align chains >= 8).
  logic        l2e_valid_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [31:0] neg_logit_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [31:0] c1_dly0_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [31:0] c1_dly1_q;
  (* direct_reset = "no", extract_reset = "no", srl_style = "srl_reg" *)
  logic [31:0] df_dly_q [0:8];
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [31:0] df_dly_out_q;
  (* direct_reset = "no", extract_reset = "no", srl_style = "srl_reg" *)
  logic [31:0] c0_dly_q [0:10];
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [31:0] c0_dly_out_q;
  (* direct_reset = "no", extract_reset = "no", srl_style = "srl_reg" *)
  logic [10:0] kc_dly_srl_q [0:18];
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [10:0] kc_dly_out_q;
  // 34-stage exp_id delay from l2e_valid_q(1) + l2e(2) + prep(2) + h1(2) + a1(8) + h2(2) +
  // a2(8) + den_q(1) + den(8) = 34 cycles -> den_exp_out_q aligns with i_den_valid_q!
  (* direct_reset = "no", extract_reset = "no", srl_style = "srl_reg" *)
  logic [4:0]  den_exp_srl_q [0:EXP2_PIPE_LEN-1];
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [4:0]  den_exp_out_q;
  logic        den_valid_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [31:0] exp2_val_q;

  logic        rom_valid_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [30:0] rom_mag_q;
  // 35-stage RCP sideband (30c SRL + tap[30] FDRE + 4c tail FFs): {is_norm[7], spec[6:5], exp}.
  (* direct_reset = "no", extract_reset = "no", srl_style = "srl_reg" *)
  logic [7:0]  rcp_sb_srl_q [0:RCP_PIPE_LEN-6];
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [7:0]  rcp_sb_tap_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [7:0]  rcp_sb_tail_q [0:3];

  logic        add_valid_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [31:0] add_a_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [31:0] add_b_q;
  // 9-stage bias-add sideband (8c SRL + 1c output FDRE): aligns with i_add_valid_q.
  (* direct_reset = "no", extract_reset = "no", srl_style = "srl_reg" *)
  logic [36:0] bias_sb_srl_q [0:7];
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [36:0] bias_sb_out_q;

  logic        mul_valid_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [31:0] mul_a_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [31:0] mul_b_q;

  // Combinational wires.
  logic        cfg_soft_clr;
  logic        cfg_is_moe;
  logic [1:0]  cfg_moe_cmd;
  logic        cfg_cmd_bias;
  logic        cfg_cmd_gate_gath;
  logic        cfg_cmd_gate;
  logic        cfg_cmd_run_chunk;
  logic        cfg_cmd_drain;
  logic [7:0]  cfg_in_batch_m;
  logic [5:0]  cfg_in_rows_m1;
  logic        bias_hs_fire;
  logic        gate_hs_fire;
  logic        logit_issue;
  logic [31:0] logit_cur_val;
  logic [31:0] exp2_resolved;
  logic [1:0]  den_spec;
  logic [30:0] den_safe_mag;
  logic [31:0] rcp_resolved;
  logic [31:0] nw_wn_cur;
  logic        top_gt0;
  logic        top_gt1;
  logic        top_gt2;
  logic        top_gt3;
  logic [1:0]  wsum_spec;
  logic [30:0] wsum_safe_mag;
  logic [6:0]  next_chunk_base;
  logic [6:0]  next_chunk_rem;
  logic [6:0]  next_chunk_rows;
  logic        next_chunk_last;

  // Stage-2 local synchronous reset FF.
  // rtl-quality: allow sequential-block-without-reset -- Stage-2 synchronous reset register
  always_ff @(posedge i_clk) begin
    local_rst_n_q <= i_rst_n;
  end

  // Config decode.
  assign cfg_soft_clr      = i_cfg_valid && i_cfg_word[19];
  assign cfg_is_moe        = i_cfg_valid && (!cfg_soft_clr) &&
      (i_cfg_word[4:0] == airtllm_pkg::OP_MOE_LAYER);
  assign cfg_moe_cmd       = i_cfg_word[23:22];
  assign cfg_cmd_bias      = cfg_is_moe && (cfg_moe_cmd == 2'd3) && (!i_cfg_word[15]);
  assign cfg_cmd_gate_gath = cfg_is_moe && (cfg_moe_cmd == 2'd3) && i_cfg_word[15];
  assign cfg_cmd_gate      = cfg_is_moe && (cfg_moe_cmd == 2'd0);
  assign cfg_cmd_run_chunk = cfg_is_moe && (cfg_moe_cmd == 2'd1);
  assign cfg_cmd_drain     = cfg_is_moe && (cfg_moe_cmd == 2'd2);

  assign cfg_in_batch_m = (i_cfg_word[37:30] == 8'd0) ? 8'd1 : i_cfg_word[37:30];
  assign cfg_in_rows_m1 = (cfg_in_batch_m > 8'd64) ? 6'd63 : 6'(cfg_in_batch_m - 8'd1);

  assign s_axis_bias_rd_tready = rst_released_q && (state_q == S_LOAD_BIAS);
  assign bias_hs_fire          = s_axis_bias_rd_tvalid && s_axis_bias_rd_tready;

  // Accept next 4-logit beat only in S_SIG_TOPK after bkt clear when beat buffer is empty.
  assign s_axis_gate_tready = rst_released_q && (state_q == S_SIG_TOPK) &&
      (!clr_bkt_active_q) && (!logit_row_sent_q) &&
      ((!logit_buf_vld_q) || ((logit_lane_q == 2'd3) && (logit_beat_q != 3'd7)));
  assign gate_hs_fire = s_axis_gate_tvalid && s_axis_gate_tready;
  assign logit_issue  = (state_q == S_SIG_TOPK) && (!clr_bkt_active_q) && logit_buf_vld_q;

  always_comb begin
    case (logit_lane_q)
      2'd0:    logit_cur_val = logit_buf_q[31:0];
      2'd1:    logit_cur_val = logit_buf_q[63:32];
      2'd2:    logit_cur_val = logit_buf_q[95:64];
      default: logit_cur_val = logit_buf_q[127:96];
    endcase

    case (kc_dly_out_q[1:0])
      CLAMP_ZERO: exp2_resolved = airtllm_pkg::FP32_ZERO;
      CLAMP_INF:  exp2_resolved = airtllm_pkg::FP32_POS_INF;
      CLAMP_NONE: exp2_resolved = fp32_ldexp_s(i_a2_poly_q, $signed(kc_dly_out_q[10:2]));
      default:    exp2_resolved = FP32_QNAN;
    endcase

    den_spec     = rcp_classify(i_den_sum_q);
    den_safe_mag = (den_spec == RCP_SPEC_NORM) ? i_den_sum_q[30:0] : airtllm_pkg::FP32_ONE[30:0];

    wsum_spec     = rcp_classify(i_add_sum_q);
    wsum_safe_mag = (wsum_spec == RCP_SPEC_NORM) ? i_add_sum_q[30:0] : airtllm_pkg::FP32_ONE[30:0];

    case (rcp_sb_tail_q[3][6:5])
      RCP_SPEC_INF:  rcp_resolved = airtllm_pkg::FP32_ZERO;
      RCP_SPEC_ZERO: rcp_resolved = airtllm_pkg::FP32_POS_INF;
      RCP_SPEC_NAN:  rcp_resolved = FP32_QNAN;
      default:       rcp_resolved = i_rcp_raw_q;
    endcase
    case (nw_idx_q)
      2'd0:    nw_wn_cur = nw_wn0_q;
      2'd1:    nw_wn_cur = nw_wn1_q;
      2'd2:    nw_wn_cur = nw_wn2_q;
      default: nw_wn_cur = nw_wn3_q;
    endcase
  end

  // Top-4 strict '>' key comparisons from registered score_key_q (smaller ID wins on tie).
  assign top_gt0   = (score_key_q > top_key_q[0]);
  assign top_gt1   = (score_key_q > top_key_q[1]);
  assign top_gt2   = (score_key_q > top_key_q[2]);
  assign top_gt3   = (score_key_q > top_key_q[3]);

  // Next chunk calculation for multi-chunk experts (bkt_total > 42).
  assign next_chunk_base = chunk_base_q + chunk_rows_q;
  assign next_chunk_rem  = bkt_total_q - next_chunk_base;
  assign next_chunk_rows = (next_chunk_rem > TILE_MAX_ROW_U7) ? TILE_MAX_ROW_U7 : next_chunk_rem;
  assign next_chunk_last = (next_chunk_rem <= TILE_MAX_ROW_U7);

  // Control FSM and resettable control/valid registers (Stage-2 local reset).
  always_ff @(posedge i_clk) begin
    if (!local_rst_n_q) begin
      rst_released_q      <= 1'b0;
      state_q             <= S_IDLE;
      bias_beat_q         <= 3'd0;
      clr_bkt_active_q    <= 1'b0;
      clr_bkt_idx_q       <= 5'd0;
      drain_wait_q        <= 1'b0;
      gate_gath_active_q  <= 1'b0;
      cur_row_q           <= 6'd0;
      logit_beat_q        <= 3'd0;
      logit_lane_q        <= 2'd0;
      logit_buf_vld_q     <= 1'b0;
      logit_row_sent_q    <= 1'b0;
      score_vld_q         <= 1'b0;
      nw_step_q           <= NW_ADD01;
      nw_idx_q            <= 2'd0;
      nw_rx_cnt_q         <= 2'd0;
      exp_nonempty_q      <= 32'd0;
      empty_skipped_q     <= 6'd0;
      scan_exp_q          <= 6'd0;
      scan_cnt_pend_q     <= 2'd0;
      scan_wait_ack_q     <= 1'b0;
      emit_rd_idx_q       <= 7'd0;
      emit_rd_done_q      <= 1'b0;
      emit_wait_scat_q    <= 1'b0;
      bkt_rd_vpipe_q      <= 3'b000;
      wgt_rd_vpipe_q      <= 3'b000;
      moe_route_evt_q     <= 32'd0;
      gather_slot_valid_q <= 1'b0;
      layer_clear_q       <= 1'b0;
      chunk_wr_en_q       <= 1'b0;
      scat_start_q        <= 1'b0;
      drain_start_q       <= 1'b0;
      bias_wr_en_q        <= 1'b0;
      cnt_wr_en_q         <= 1'b0;
      bkt_wr_en_q         <= 1'b0;
      wgt_wr_en_q         <= 1'b0;
      l2e_valid_q         <= 1'b0;
      den_valid_q         <= 1'b0;
      rom_valid_q         <= 1'b0;
      add_valid_q         <= 1'b0;
      mul_valid_q         <= 1'b0;
    end else if (cfg_soft_clr) begin
      rst_released_q      <= 1'b0;
      state_q             <= S_IDLE;
      bias_beat_q         <= 3'd0;
      clr_bkt_active_q    <= 1'b0;
      clr_bkt_idx_q       <= 5'd0;
      drain_wait_q        <= 1'b0;
      gate_gath_active_q  <= 1'b0;
      cur_row_q           <= 6'd0;
      logit_beat_q        <= 3'd0;
      logit_lane_q        <= 2'd0;
      logit_buf_vld_q     <= 1'b0;
      logit_row_sent_q    <= 1'b0;
      score_vld_q         <= 1'b0;
      nw_step_q           <= NW_ADD01;
      nw_idx_q            <= 2'd0;
      nw_rx_cnt_q         <= 2'd0;
      exp_nonempty_q      <= 32'd0;
      empty_skipped_q     <= 6'd0;
      scan_exp_q          <= 6'd0;
      scan_cnt_pend_q     <= 2'd0;
      scan_wait_ack_q     <= 1'b0;
      emit_rd_idx_q       <= 7'd0;
      emit_rd_done_q      <= 1'b0;
      emit_wait_scat_q    <= 1'b0;
      bkt_rd_vpipe_q      <= 3'b000;
      wgt_rd_vpipe_q      <= 3'b000;
      moe_route_evt_q     <= 32'd0;
      gather_slot_valid_q <= 1'b0;
      layer_clear_q       <= 1'b0;
      chunk_wr_en_q       <= 1'b0;
      scat_start_q        <= 1'b0;
      drain_start_q       <= 1'b0;
      bias_wr_en_q        <= 1'b0;
      cnt_wr_en_q         <= 1'b0;
      bkt_wr_en_q         <= 1'b0;
      wgt_wr_en_q         <= 1'b0;
      l2e_valid_q         <= 1'b0;
      den_valid_q         <= 1'b0;
      rom_valid_q         <= 1'b0;
      add_valid_q         <= 1'b0;
      mul_valid_q         <= 1'b0;
    end else begin
      rst_released_q      <= 1'b1;
      moe_route_evt_q     <= 32'd0;
      gather_slot_valid_q <= 1'b0;
      layer_clear_q       <= 1'b0;
      chunk_wr_en_q       <= 1'b0;
      scat_start_q        <= 1'b0;
      drain_start_q       <= 1'b0;
      bias_wr_en_q        <= 1'b0;
      cnt_wr_en_q         <= 1'b0;
      bkt_wr_en_q         <= 1'b0;
      wgt_wr_en_q         <= 1'b0;
      l2e_valid_q         <= 1'b0;
      den_valid_q         <= i_a2_valid_q;
      rom_valid_q         <= 1'b0;
      add_valid_q         <= 1'b0;
      mul_valid_q         <= 1'b0;
      score_vld_q         <= 1'b0;
      bkt_rd_vpipe_q      <= {bkt_rd_vpipe_q[1:0], 1'b0};
      wgt_rd_vpipe_q      <= {wgt_rd_vpipe_q[1:0], bkt_rd_vpipe_q[2]};

      // Independent background Gate Chunk-1 Gather emitter (M > 42, does not disturb Gate FSM).
      if (cfg_cmd_gate_gath && (cfg_rows_m1_q >= GATE_C1_BASE_U6)) begin
        gate_gath_active_q <= 1'b1;
      end else if (gate_gath_active_q) begin
        gather_slot_valid_q <= 1'b1;
        if (gate_gath_src_q == cfg_rows_m1_q) begin
          gate_gath_active_q <= 1'b0;
        end
      end

      // Independent DRAIN_RES handshake.
      if (cfg_cmd_drain) begin
        drain_start_q <= 1'b1;
        drain_wait_q  <= 1'b1;
      end else if (drain_wait_q && i_drain_done) begin
        drain_wait_q    <= 1'b0;
        moe_route_evt_q <= {28'd0, i_scat_err, 1'b1, 1'b0, 1'b1};
      end

      // Command overrides for LOAD_BIAS and GATE start.
      if (cfg_cmd_bias) begin
        bias_beat_q <= 3'd0;
        state_q     <= S_LOAD_BIAS;
      end else if (cfg_cmd_gate) begin
        layer_clear_q    <= 1'b1;
        clr_bkt_active_q <= 1'b1;
        clr_bkt_idx_q    <= 5'd0;
        exp_nonempty_q   <= 32'd0;
        empty_skipped_q  <= 6'd0;
        cur_row_q        <= 6'd0;
        logit_beat_q     <= 3'd0;
        logit_lane_q     <= 2'd0;
        logit_buf_vld_q  <= 1'b0;
        logit_row_sent_q <= 1'b0;
        scan_cnt_pend_q  <= 2'd0;
        scan_wait_ack_q  <= 1'b0;
        state_q          <= S_SIG_TOPK;
      end else begin
        case (state_q)
          S_IDLE: begin
            // Wait for LOAD_BIAS, GATE, or DRAIN_RES command.
          end

          S_LOAD_BIAS: begin
            if (bias_hs_fire) begin
              bias_wr_en_q <= 1'b1;
              if (s_axis_bias_rd_tlast || (bias_beat_q == 3'd7)) begin
                bias_beat_q         <= 3'd0;
                moe_route_evt_q[30] <= 1'b1;
                state_q             <= S_IDLE;
              end else begin
                bias_beat_q <= bias_beat_q + 3'd1;
              end
            end
          end

          S_SIG_TOPK: begin
            if (clr_bkt_active_q) begin
              cnt_wr_en_q <= 1'b1;
              if (clr_bkt_idx_q == 5'd31) begin
                clr_bkt_active_q <= 1'b0;
                clr_bkt_idx_q    <= 5'd0;
              end else begin
                clr_bkt_idx_q <= clr_bkt_idx_q + 5'd1;
              end
            end else begin
              // Unpack 4-logit beats at 1 expert/cyc into u_mul_l2e.
              if (logit_issue) begin
                l2e_valid_q <= 1'b1;
                if (logit_lane_q == 2'd3) begin
                  logit_lane_q <= 2'd0;
                  if (logit_beat_q == 3'd7) begin
                    logit_beat_q     <= 3'd0;
                    logit_buf_vld_q  <= 1'b0;
                    logit_row_sent_q <= 1'b1;
                  end else begin
                    logit_beat_q    <= logit_beat_q + 3'd1;
                    logit_buf_vld_q <= gate_hs_fire;
                  end
                end else begin
                  logit_lane_q <= logit_lane_q + 2'd1;
                end
              end else if (gate_hs_fire) begin
                logit_buf_vld_q <= 1'b1;
                logit_lane_q    <= 2'd0;
              end

              // Sigmoid denominator -> shared RAMB18E2 rsqrt seed ROM + NR2 RCP.
              if (i_den_valid_q) begin
                rom_valid_q <= 1'b1;
              end

              // RCP output -> bias add via shared adder.
              if (i_rcp_valid_q && (!rcp_sb_tail_q[3][7])) begin
                add_valid_q <= 1'b1;
              end

              // Register sortable score key 1 cycle ahead of Top-4 sorter.
              score_vld_q <= i_add_valid_q;

              // Bias-added score arrives in ascending e = 0..31 order.
              if (score_vld_q && (score_exp_q == 5'd31)) begin
                nw_step_q   <= cfg_norm_prob_q ? NW_ADD01 : NW_MULSCL;
                nw_idx_q    <= 2'd0;
                nw_rx_cnt_q <= 2'd0;
                state_q     <= S_NORM_WGT;
              end
            end
          end

          S_NORM_WGT: begin
            case (nw_step_q)
              NW_ADD01: begin
                add_valid_q <= 1'b1;
                nw_step_q   <= NW_ADD23;
              end

              NW_ADD23: begin
                add_valid_q <= 1'b1;
                nw_step_q   <= NW_WAIT1;
              end

              NW_WAIT1: begin
                if (i_add_valid_q) begin
                  nw_step_q <= NW_WAIT2;
                end
              end

              NW_WAIT2: begin
                if (i_add_valid_q) begin
                  add_valid_q <= 1'b1;
                  nw_step_q   <= NW_WAITSUM;
                end
              end

              NW_WAITSUM: begin
                if (i_add_valid_q) begin
                  if (i_add_sum_q[30:23] == 8'h00) begin
                    nw_idx_q    <= 2'd0;
                    nw_rx_cnt_q <= 2'd0;
                    nw_step_q   <= NW_MULNORM;
                  end else begin
                    rom_valid_q <= 1'b1;
                    nw_step_q   <= NW_WAITRCP;
                  end
                end
              end

              NW_WAITRCP: begin
                if (i_rcp_valid_q && rcp_sb_tail_q[3][7]) begin
                  nw_idx_q    <= 2'd0;
                  nw_rx_cnt_q <= 2'd0;
                  nw_step_q   <= NW_MULNORM;
                end
              end

              NW_MULNORM: begin
                mul_valid_q <= 1'b1;
                if (i_mul_valid_q) begin
                  nw_rx_cnt_q <= nw_rx_cnt_q + 2'd1;
                end
                if (nw_idx_q == 2'd3) begin
                  nw_idx_q  <= 2'd0;
                  nw_step_q <= NW_WAITWN;
                end else begin
                  nw_idx_q <= nw_idx_q + 2'd1;
                end
              end

              NW_WAITWN: begin
                if (i_mul_valid_q) begin
                  if (nw_rx_cnt_q == 2'd3) begin
                    nw_idx_q    <= 2'd0;
                    nw_rx_cnt_q <= 2'd0;
                    nw_step_q   <= NW_MULSCL;
                  end else begin
                    nw_rx_cnt_q <= nw_rx_cnt_q + 2'd1;
                  end
                end
              end

              NW_MULSCL: begin
                mul_valid_q <= 1'b1;
                if (i_mul_valid_q) begin
                  wgt_wr_en_q <= 1'b1;
                  nw_rx_cnt_q <= nw_rx_cnt_q + 2'd1;
                end
                if (nw_idx_q == 2'd3) begin
                  nw_idx_q  <= 2'd0;
                  nw_step_q <= NW_WAITSC;
                end else begin
                  nw_idx_q <= nw_idx_q + 2'd1;
                end
              end

              NW_WAITSC: begin
                if (i_mul_valid_q) begin
                  wgt_wr_en_q <= 1'b1;
                  if (nw_rx_cnt_q == 2'd3) begin
                    nw_idx_q    <= 2'd0;
                    nw_rx_cnt_q <= 2'd0;
                    nw_step_q   <= NW_BKT_RD;
                  end else begin
                    nw_rx_cnt_q <= nw_rx_cnt_q + 2'd1;
                  end
                end
              end

              NW_BKT_RD: begin
                nw_step_q <= NW_BKT_RD2;
              end

              NW_BKT_RD2: begin
                nw_step_q <= NW_BKT_WR;
              end

              NW_BKT_WR: begin
                bkt_wr_en_q                   <= 1'b1;
                cnt_wr_en_q                   <= 1'b1;
                exp_nonempty_q[top_id_q[nw_idx_q]] <= 1'b1;
                if (nw_idx_q == 2'd3) begin
                  if (cur_row_q == cfg_rows_m1_q) begin
                    scan_exp_q      <= 6'd0;
                    scan_cnt_pend_q <= 2'd0;
                    scan_wait_ack_q <= 1'b0;
                    state_q         <= S_SCAN_BKT;
                  end else begin
                    cur_row_q        <= cur_row_q + 6'd1;
                    logit_beat_q     <= 3'd0;
                    logit_lane_q     <= 2'd0;
                    logit_buf_vld_q  <= 1'b0;
                    logit_row_sent_q <= 1'b0;
                    state_q          <= S_SIG_TOPK;
                  end
                end else begin
                  nw_idx_q  <= nw_idx_q + 2'd1;
                  nw_step_q <= NW_BKT_RD;
                end
              end

              default: begin
                nw_step_q <= NW_ADD01;
              end
            endcase
          end

          S_SCAN_BKT: begin
            if (scan_wait_ack_q) begin
              if (cfg_cmd_run_chunk) begin
                scan_wait_ack_q  <= 1'b0;
                emit_rd_idx_q    <= 7'd0;
                emit_rd_done_q   <= 1'b0;
                emit_wait_scat_q <= 1'b0;
                state_q          <= S_EMIT_CHUNK;
              end
            end else if (scan_cnt_pend_q == 2'd1) begin
              scan_cnt_pend_q <= 2'd2;
            end else if (scan_cnt_pend_q == 2'd2) begin
              scan_cnt_pend_q <= 2'd3;
            end else if (scan_cnt_pend_q == 2'd3) begin
              scan_cnt_pend_q <= 2'd0;
              scan_wait_ack_q <= 1'b1;
              moe_route_evt_q <= {
                  2'd0,
                  empty_skipped_q,
                  (i_cnt_rd_q <= TILE_MAX_ROW_U7),
                  7'd0,
                  ((i_cnt_rd_q > TILE_MAX_ROW_U7) ? TILE_MAX_ROW_U7 : i_cnt_rd_q),
                  scan_exp_q[4:0],
                  i_scat_err,
                  1'b0,
                  1'b0,
                  1'b1
              };
            end else if (scan_exp_q == 6'd32) begin
              moe_route_evt_q <= {
                  2'd0,
                  empty_skipped_q,
                  1'b1,
                  7'd0,
                  7'd0,
                  5'd0,
                  i_scat_err,
                  1'b0,
                  1'b1,
                  1'b1
              };
              state_q <= S_IDLE;
            end else if (!exp_nonempty_q[0]) begin
              // 1-cycle empty expert skip via shift-right bitmap (0 MUXF8).
              empty_skipped_q <= empty_skipped_q + 6'd1;
              scan_exp_q      <= scan_exp_q + 6'd1;
              exp_nonempty_q  <= {1'b0, exp_nonempty_q[31:1]};
            end else begin
              scan_cnt_pend_q <= 2'd1;
            end
          end

          S_EMIT_CHUNK: begin
            if (!emit_rd_done_q) begin
              bkt_rd_vpipe_q[0] <= 1'b1;
              if ((emit_rd_idx_q + 7'd1) >= chunk_rows_q) begin
                emit_rd_done_q <= 1'b1;
              end else begin
                emit_rd_idx_q <= emit_rd_idx_q + 7'd1;
              end
            end

            if (wgt_rd_vpipe_q[2]) begin
              gather_slot_valid_q <= 1'b1;
              chunk_wr_en_q       <= 1'b1;
            end

            if (emit_rd_done_q && (!emit_wait_scat_q) &&
                (bkt_rd_vpipe_q == 3'b000) && (wgt_rd_vpipe_q == 3'b000)) begin
              scat_start_q     <= 1'b1;
              emit_wait_scat_q <= 1'b1;
            end else if (emit_wait_scat_q && i_scat_chunk_done) begin
              emit_wait_scat_q <= 1'b0;
              if (!chunk_is_last_q) begin
                scan_wait_ack_q <= 1'b1;
                moe_route_evt_q <= {
                    2'd0,
                    empty_skipped_q,
                    next_chunk_last,
                    next_chunk_base,
                    next_chunk_rows,
                    scan_exp_q[4:0],
                    i_scat_err,
                    1'b0,
                    1'b0,
                    1'b1
                };
                state_q <= S_SCAN_BKT;
              end else begin
                scan_exp_q      <= scan_exp_q + 6'd1;
                exp_nonempty_q  <= {1'b0, exp_nonempty_q[31:1]};
                scan_cnt_pend_q <= 2'd0;
                scan_wait_ack_q <= 1'b0;
                state_q         <= S_SCAN_BKT;
              end
            end
          end

          default: begin
            state_q <= S_IDLE;
          end
        endcase
      end
    end
  end

  // Reset-free datapath, pipeline sidebands, sorter slots, and registered operator operands.
  // rtl-quality: allow sequential-block-without-reset -- reset-free MoE Gate/Top-4 datapath FFs
  always_ff @(posedge i_clk) begin
    if (cfg_cmd_gate) begin
      cfg_use_bias_q   <= i_cfg_word[17];
      cfg_norm_prob_q  <= i_cfg_word[18];
      cfg_rows_m1_q    <= cfg_in_rows_m1;
      cfg_scale_fp32_q <= (i_cfg_word[95:64] == 32'd0) ?
          airtllm_pkg::FP32_ONE : i_cfg_word[95:64];
      for (int s = 0; s < 4; s = s + 1) begin
        top_key_q[s]  <= NEG_INF_KEY;
        top_id_q[s]   <= 5'd0;
        top_prob_q[s] <= airtllm_pkg::FP32_ZERO;
      end
    end

    if (cfg_cmd_gate_gath && (cfg_rows_m1_q >= GATE_C1_BASE_U6)) begin
      gate_gath_src_q <= GATE_C1_BASE_U6;
      gate_gath_dst_q <= 6'd0;
    end else if (gate_gath_active_q && (!cfg_soft_clr) && (gate_gath_src_q != cfg_rows_m1_q)) begin
      gate_gath_src_q <= gate_gath_src_q + 6'd1;
      gate_gath_dst_q <= gate_gath_dst_q + 6'd1;
    end

    if ((!cfg_soft_clr) && (!cfg_cmd_bias) && (!cfg_cmd_gate)) begin
      if ((state_q == S_SCAN_BKT) && (!scan_wait_ack_q) && (scan_cnt_pend_q == 2'd3)) begin
        bkt_total_q     <= i_cnt_rd_q;
        chunk_base_q    <= 7'd0;
        chunk_rows_q    <= (i_cnt_rd_q > TILE_MAX_ROW_U7) ? TILE_MAX_ROW_U7 : i_cnt_rd_q;
        chunk_is_last_q <= (i_cnt_rd_q <= TILE_MAX_ROW_U7);
      end else if ((state_q == S_EMIT_CHUNK) && emit_wait_scat_q && i_scat_chunk_done &&
                   (!chunk_is_last_q)) begin
        chunk_base_q    <= next_chunk_base;
        chunk_rows_q    <= next_chunk_rows;
        chunk_is_last_q <= next_chunk_last;
      end
    end

    // Bias memory write registers.
    if ((state_q == S_LOAD_BIAS) && bias_hs_fire) begin
      bias_wr_addr_q <= bias_beat_q;
      bias_wr_data_q <= s_axis_bias_rd_tdata;
    end

    // Logit 4-word input buffer and negated logit operand FF for u_mul_l2e.
    if (gate_hs_fire) begin
      logit_buf_q <= s_axis_gate_tdata;
    end
    if (logit_issue) begin
      neg_logit_q <= {~logit_cur_val[31], logit_cur_val[30:0]};
    end

    // Horner sideband delay pipes aligned to u_gate_ops (plain FDREs at outputs).
    c1_dly0_q <= i_c1_q;
    c1_dly1_q <= c1_dly0_q;

    df_dly_q[0] <= i_df_q;
    for (int st = 1; st < 9; st = st + 1) begin
      df_dly_q[st] <= df_dly_q[st - 1];
    end
    df_dly_out_q <= df_dly_q[8];

    c0_dly_q[0] <= i_c0_q;
    for (int st = 1; st < 11; st = st + 1) begin
      c0_dly_q[st] <= c0_dly_q[st - 1];
    end
    c0_dly_out_q <= c0_dly_q[10];

    kc_dly_srl_q[0] <= {i_int_k_q, i_clamp_q};
    for (int st = 1; st < 19; st = st + 1) begin
      kc_dly_srl_q[st] <= kc_dly_srl_q[st - 1];
    end
    kc_dly_out_q <= kc_dly_srl_q[18];

    // 34-stage exp_id delay from logit_issue to i_den_valid_q (33c SRL + 1c output FDRE).
    den_exp_srl_q[0] <= {logit_beat_q, logit_lane_q};
    for (int st = 1; st < EXP2_PIPE_LEN; st = st + 1) begin
      den_exp_srl_q[st] <= den_exp_srl_q[st - 1];
    end
    den_exp_out_q <= den_exp_srl_q[EXP2_PIPE_LEN-1];

    // Registered exp2 value for u_add_den.
    if (i_a2_valid_q) begin
      exp2_val_q <= exp2_resolved;
    end

    // Shared RAMB18E2 rsqrt seed ROM input FF (disjoint phases: S_SIG_TOPK vs S_NORM_WGT).
    if ((state_q == S_SIG_TOPK) && i_den_valid_q) begin
      rom_mag_q       <= den_safe_mag;
      rcp_sb_srl_q[0] <= {1'b0, den_spec, den_exp_out_q};
    end else if ((state_q == S_NORM_WGT) && (nw_step_q == NW_WAITSUM) && i_add_valid_q) begin
      rom_mag_q       <= wsum_safe_mag;
      rcp_sb_srl_q[0] <= {1'b1, wsum_spec, 5'd0};
    end else begin
      rcp_sb_srl_q[0] <= 8'd0;
    end
    for (int st = 1; st < (RCP_PIPE_LEN - 5); st = st + 1) begin
      rcp_sb_srl_q[st] <= rcp_sb_srl_q[st - 1];
    end
    rcp_sb_tap_q     <= rcp_sb_srl_q[RCP_PIPE_LEN-6];
    rcp_sb_tail_q[0] <= rcp_sb_tap_q;
    rcp_sb_tail_q[1] <= rcp_sb_tail_q[0];
    rcp_sb_tail_q[2] <= rcp_sb_tail_q[1];
    rcp_sb_tail_q[3] <= rcp_sb_tail_q[2];

    // Issue bias_mem BRAM read 4 cycles ahead of i_rcp_valid_q (1c addr + 2c BRAM + 1c lane FF).
    bias_rd_exp_q <= rcp_sb_tap_q[4:0];

    // Shared adder operand FFs (S_SIG_TOPK bias add vs S_NORM_WGT w01/w23/w_sum).
    if ((state_q == S_SIG_TOPK) && i_rcp_valid_q && (!rcp_sb_tail_q[3][7])) begin
      add_a_q          <= rcp_resolved;
      add_b_q          <= cfg_use_bias_q ? i_bias_rd_q : airtllm_pkg::FP32_ZERO;
      bias_sb_srl_q[0] <= {rcp_sb_tail_q[3][4:0], rcp_resolved};
    end else if (state_q == S_NORM_WGT) begin
      if (nw_step_q == NW_ADD01) begin
        add_a_q <= top_prob_q[0];
        add_b_q <= top_prob_q[1];
      end else if (nw_step_q == NW_ADD23) begin
        add_a_q <= top_prob_q[2];
        add_b_q <= top_prob_q[3];
      end else if ((nw_step_q == NW_WAIT2) && i_add_valid_q) begin
        add_a_q <= nw_w01_q;
        add_b_q <= i_add_sum_q;
      end
      bias_sb_srl_q[0] <= 37'd0;
    end else begin
      bias_sb_srl_q[0] <= 37'd0;
    end
    for (int st = 1; st < 8; st = st + 1) begin
      bias_sb_srl_q[st] <= bias_sb_srl_q[st - 1];
    end
    bias_sb_out_q <= bias_sb_srl_q[7];

    // 1-stage score register isolating u_add_shared output from the 4-slot Top-4 sorter.
    if ((state_q == S_SIG_TOPK) && (!clr_bkt_active_q) && i_add_valid_q) begin
      score_key_q  <= fp32_to_sortable_u32(i_add_sum_q);
      score_exp_q  <= bias_sb_out_q[36:32];
      score_prob_q <= bias_sb_out_q[31:0];
    end

    // Sequential 4-slot strict '>' Top-4 insertion in S_SIG_TOPK from registered score_key_q.
    if (score_vld_q) begin
      if (top_gt0) begin
        top_key_q[3]  <= top_key_q[2];
        top_id_q[3]   <= top_id_q[2];
        top_prob_q[3] <= top_prob_q[2];
        top_key_q[2]  <= top_key_q[1];
        top_id_q[2]   <= top_id_q[1];
        top_prob_q[2] <= top_prob_q[1];
        top_key_q[1]  <= top_key_q[0];
        top_id_q[1]   <= top_id_q[0];
        top_prob_q[1] <= top_prob_q[0];
        top_key_q[0]  <= score_key_q;
        top_id_q[0]   <= score_exp_q;
        top_prob_q[0] <= score_prob_q;
      end else if (top_gt1) begin
        top_key_q[3]  <= top_key_q[2];
        top_id_q[3]   <= top_id_q[2];
        top_prob_q[3] <= top_prob_q[2];
        top_key_q[2]  <= top_key_q[1];
        top_id_q[2]   <= top_id_q[1];
        top_prob_q[2] <= top_prob_q[1];
        top_key_q[1]  <= score_key_q;
        top_id_q[1]   <= score_exp_q;
        top_prob_q[1] <= score_prob_q;
      end else if (top_gt2) begin
        top_key_q[3]  <= top_key_q[2];
        top_id_q[3]   <= top_id_q[2];
        top_prob_q[3] <= top_prob_q[2];
        top_key_q[2]  <= score_key_q;
        top_id_q[2]   <= score_exp_q;
        top_prob_q[2] <= score_prob_q;
      end else if (top_gt3) begin
        top_key_q[3]  <= score_key_q;
        top_id_q[3]   <= score_exp_q;
        top_prob_q[3] <= score_prob_q;
      end
    end

    // Re-init Top-4 slots on advancing to the next token row.
    if ((state_q == S_NORM_WGT) && (nw_step_q == NW_BKT_WR) &&
        (nw_idx_q == 2'd3) && (cur_row_q != cfg_rows_m1_q)) begin
      for (int s = 0; s < 4; s = s + 1) begin
        top_key_q[s]  <= NEG_INF_KEY;
        top_id_q[s]   <= 5'd0;
        top_prob_q[s] <= airtllm_pkg::FP32_ZERO;
      end
    end

    // Weight normalization intermediates & shared multiplier operand FFs.
    if (state_q == S_NORM_WGT) begin
      if ((nw_step_q == NW_WAIT1) && i_add_valid_q) begin
        nw_w01_q <= i_add_sum_q;
      end
      if ((nw_step_q == NW_WAITSUM) && i_add_valid_q && (i_add_sum_q[30:23] == 8'h00)) begin
        nw_inv_sum_q <= airtllm_pkg::FP32_ZERO;
      end else if ((nw_step_q == NW_WAITRCP) && i_rcp_valid_q &&
                   rcp_sb_tail_q[3][7]) begin
        nw_inv_sum_q <= rcp_resolved;
      end

      if (nw_step_q == NW_MULNORM) begin
        mul_a_q <= top_prob_q[nw_idx_q];
        mul_b_q <= nw_inv_sum_q;
      end else if (nw_step_q == NW_MULSCL) begin
        mul_a_q <= cfg_norm_prob_q ? nw_wn_cur : top_prob_q[nw_idx_q];
        mul_b_q <= cfg_scale_fp32_q;
      end

      if (((nw_step_q == NW_MULNORM) || (nw_step_q == NW_WAITWN)) && i_mul_valid_q) begin
        case (nw_rx_cnt_q)
          2'd0:    nw_wn0_q <= i_mul_prod_q;
          2'd1:    nw_wn1_q <= i_mul_prod_q;
          2'd2:    nw_wn2_q <= i_mul_prod_q;
          default: nw_wn3_q <= i_mul_prod_q;
        endcase
      end
      if (((nw_step_q == NW_MULSCL) || (nw_step_q == NW_WAITSC)) && i_mul_valid_q) begin
        wgt_wr_addr_q <= {cur_row_q, nw_rx_cnt_q};
        wgt_wr_data_q <= i_mul_prod_q;
      end
    end

    // Unified single-write bkt_cnt_mem & bkt_entry_mem address/data registers.
    if ((state_q == S_SIG_TOPK) && clr_bkt_active_q) begin
      cnt_wr_addr_q <= clr_bkt_idx_q;
      cnt_wr_data_q <= 7'd0;
    end else if ((state_q == S_NORM_WGT) && (nw_step_q == NW_BKT_WR)) begin
      cnt_wr_addr_q <= top_id_q[nw_idx_q];
      cnt_wr_data_q <= i_cnt_rd_q + 7'd1;
      bkt_wr_addr_q <= {top_id_q[nw_idx_q], i_cnt_rd_q[5:0]};
      bkt_wr_data_q <= {cur_row_q, nw_idx_q};
    end

    // bkt_cnt_mem read address (NW_BKT_RD/RD2 vs S_SCAN_BKT).
    if ((state_q == S_NORM_WGT) && ((nw_step_q == NW_WAITSC) || (nw_step_q == NW_BKT_WR))) begin
      cnt_rd_addr_q <= (nw_step_q == NW_WAITSC) ? top_id_q[0] : top_id_q[nw_idx_q + 2'd1];
    end else if ((state_q == S_NORM_WGT) &&
                 ((nw_step_q == NW_BKT_RD) || (nw_step_q == NW_BKT_RD2))) begin
      cnt_rd_addr_q <= top_id_q[nw_idx_q];
    end else if (state_q == S_SCAN_BKT) begin
      cnt_rd_addr_q <= scan_exp_q[4:0];
    end

    // S_EMIT_CHUNK 2-stage BRAM read chain: bkt_entry_mem (2c) -> top4_w_mem (2c) -> outputs.
    if ((state_q == S_EMIT_CHUNK) && (!emit_rd_done_q)) begin
      bkt_rd_addr_q        <= {scan_exp_q[4:0], 6'(chunk_base_q[5:0] + emit_rd_idx_q[5:0])};
      bkt_rd_dst_pipe_q[0] <= emit_rd_idx_q[5:0];
    end
    bkt_rd_dst_pipe_q[1] <= bkt_rd_dst_pipe_q[0];
    bkt_rd_dst_pipe_q[2] <= bkt_rd_dst_pipe_q[1];

    if (bkt_rd_vpipe_q[2]) begin
      wgt_rd_addr_q         <= i_bkt_rd_q;
      wgt_rd_meta_pipe_q[0] <= {bkt_rd_dst_pipe_q[2], i_bkt_rd_q[7:2]};
    end
    wgt_rd_meta_pipe_q[1] <= wgt_rd_meta_pipe_q[0];
    wgt_rd_meta_pipe_q[2] <= wgt_rd_meta_pipe_q[1];

    // Registered gather slot and chunk table payload outputs.
    if (gate_gath_active_q) begin
      gather_slot_id_q <= {2'd0, gate_gath_dst_q, 2'd0, gate_gath_src_q};
    end else if ((state_q == S_EMIT_CHUNK) && wgt_rd_vpipe_q[2]) begin
      gather_slot_id_q <= {
          2'd0, wgt_rd_meta_pipe_q[2][11:6], 2'd0, wgt_rd_meta_pipe_q[2][5:0]
      };
      chunk_wr_idx_q   <= wgt_rd_meta_pipe_q[2][11:6];
      chunk_wr_row_q   <= wgt_rd_meta_pipe_q[2][5:0];
      chunk_wr_wgt_q   <= i_wgt_rd_q;
    end

    if ((state_q == S_EMIT_CHUNK) && emit_rd_done_q && (!emit_wait_scat_q) &&
        (bkt_rd_vpipe_q == 3'b000) && (wgt_rd_vpipe_q == 3'b000)) begin
      scat_rows_q <= chunk_rows_q;
    end
  end

  // Pure registered outputs.
  assign o_moe_route_evt_q     = moe_route_evt_q;
  assign o_gather_slot_valid_q = gather_slot_valid_q;
  assign o_gather_slot_id_q    = gather_slot_id_q;
  assign o_layer_clear_q       = layer_clear_q;
  assign o_chunk_wr_en_q       = chunk_wr_en_q;
  assign o_chunk_wr_idx_q      = chunk_wr_idx_q;
  assign o_chunk_wr_row_q      = chunk_wr_row_q;
  assign o_chunk_wr_wgt_q      = chunk_wr_wgt_q;
  assign o_scat_start_q        = scat_start_q;
  assign o_scat_rows_q         = scat_rows_q;
  assign o_drain_start_q       = drain_start_q;

  assign o_bias_wr_en_q        = bias_wr_en_q;
  assign o_bias_wr_addr_q      = bias_wr_addr_q;
  assign o_bias_wr_data_q      = bias_wr_data_q;
  assign o_bias_rd_exp_q       = bias_rd_exp_q;
  assign o_cnt_wr_en_q         = cnt_wr_en_q;
  assign o_cnt_wr_addr_q       = cnt_wr_addr_q;
  assign o_cnt_wr_data_q       = cnt_wr_data_q;
  assign o_cnt_rd_addr_q       = cnt_rd_addr_q;
  assign o_bkt_wr_en_q         = bkt_wr_en_q;
  assign o_bkt_wr_addr_q       = bkt_wr_addr_q;
  assign o_bkt_wr_data_q       = bkt_wr_data_q;
  assign o_bkt_rd_addr_q       = bkt_rd_addr_q;
  assign o_wgt_wr_en_q         = wgt_wr_en_q;
  assign o_wgt_wr_addr_q       = wgt_wr_addr_q;
  assign o_wgt_wr_data_q       = wgt_wr_data_q;
  assign o_wgt_rd_addr_q       = wgt_rd_addr_q;

  assign o_l2e_valid_q         = l2e_valid_q;
  assign o_neg_logit_q         = neg_logit_q;
  assign o_a1_c1_q             = c1_dly1_q;
  assign o_h2_df_q             = df_dly_out_q;
  assign o_a2_c0_q             = c0_dly_out_q;
  assign o_den_valid_q         = den_valid_q;
  assign o_exp2_val_q          = exp2_val_q;
  assign o_rom_soft_clr        = cfg_soft_clr;
  assign o_rom_valid_q         = rom_valid_q;
  assign o_rom_mag_q           = rom_mag_q;
  assign o_add_valid_q         = add_valid_q;
  assign o_add_a_q             = add_a_q;
  assign o_add_b_q             = add_b_q;
  assign o_mul_valid_q         = mul_valid_q;
  assign o_mul_a_q             = mul_a_q;
  assign o_mul_b_q             = mul_b_q;
endmodule
