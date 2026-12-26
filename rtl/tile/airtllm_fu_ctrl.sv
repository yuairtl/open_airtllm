// Fused SwiGLU MLP and LFM2.5 ShortConv k=3 command controller with stage overlap.
// RTL_STRUCTURE: behavioral
// RTL_CHILD_INSTANCE_SITES: 0
module airtllm_fu_ctrl (
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic        i_clk,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic        i_rst_n,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic        i_sw_soft_rst,
  // 4-beat 96b command interface from u_tile_cmd_fsm
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic        i_fu_cmd_valid,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic        o_fu_cmd_ready,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic [95:0] i_fu_cmd_word,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic        o_fu_cmd_done,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic        o_fu_cmd_err,
  // 4-beat 96b sub-GEMM request interface to u_tile_gemm_sched
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic        o_fu_sub_valid,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic        i_fu_sub_ready,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [95:0] o_fu_sub_word,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic        i_fu_sub_done,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic        i_fu_sub_err,
  // Control interface to u_fu_math_stage
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic        o_math_start,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic        o_math_is_sc,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [2:0]  o_math_row_slot,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [9:0]  o_math_gate_pair,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [9:0]  o_math_up_pair,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [10:0] o_math_elem_cnt,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [15:0] o_sc_h_tile,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [15:0] o_sc_c_base,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [31:0] o_sc_aux_base_beat,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [7:0]  o_sc_conv_w_off,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic        o_sc_clear_state,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic        i_math_done,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic        i_math_err,
  // Control interface to u_fu_quant_wr
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic        o_qwr_start,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [7:0]  o_qwr_row_idx,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [15:0] o_qwr_dim_k,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [7:0]  o_qwr_k_grp_base,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [15:0] o_qwr_total_dim_k,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic        i_qwr_done,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic        i_qwr_err
);
  localparam bit [7:0]  MAX_CHUNK_ROWS = 8'd6;
  localparam bit [7:0]  SC_LOCK_ROWS   = 8'd3;
  localparam bit [9:0]  PF_MAX_KBLKS10 = 10'd16;
  localparam bit [15:0] BF16_ONE_VAL   = 16'h3F80;
  localparam bit [15:0] MODE_B_MAX_COL = 16'd1024;
  localparam bit [7:0]  MODE_B_MAX_GRP = 8'd64;

  typedef enum logic [1:0] {
    MODE_IDLE = 2'd0,
    MODE_MLP  = 2'd1,
    MODE_SC   = 2'd2
  } ctrl_mode_e;

  typedef enum logic [2:0] {
    MLP_IDLE = 3'd0,
    MLP_PREP = 3'd1,
    MLP_WGU  = 3'd2,
    MLP_MATH = 3'd3,
    MLP_WDN  = 3'd4
  } mlp_state_e;

  typedef enum logic [2:0] {
    SC_IDLE    = 3'd0,
    SC_PREP    = 3'd1,
    SC_INPROJ  = 3'd2,
    SC_ROW     = 3'd3,
    SC_OUTPROJ = 3'd4
  } sc_state_e;

  // Stage-2 local synchronous reset leaf.
  (* CLOCK_BUFFER_TYPE = "NONE", equivalent_register_removal = "no", shreg_extract = "no",
     keep = "true" *)
  logic local_rst_n_q;

  // Control state registers (Stage-2 local reset + i_sw_soft_rst).
  logic        rst_released_q;
  ctrl_mode_e  ctrl_mode_q;
  (* fsm_encoding = "one_hot" *)
  mlp_state_e  mlp_state_q;
  (* fsm_encoding = "one_hot" *)
  sc_state_e   sc_state_q;

  logic [1:0]  rx_beat_q;
  logic        sub_arg_valid_q;
  logic        sub_tx_active_q;
  logic [1:0]  sub_tx_beat_q;
  logic [2:0]  prep_step_q;
  logic        step_launched_q;
  logic        sub_done_seen_q;
  logic        math_done_seen_q;
  logic        qwr_done_seen_q;
  logic        chunk_is_first_q;
  logic        err_pend_q;

  // Registered command completion and submodule start pulses.
  logic        fu_cmd_done_q;
  logic        fu_cmd_err_q;
  logic        math_start_q;
  logic        qwr_start_q;

  // Reset-free latched command fields and precomputed geometry.
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [4:0]  cmd_opcode_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [1:0]  cmd_wgt_fmt_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [1:0]  cmd_act_fmt_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic        cmd_flag_direct_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic        cmd_flag_pf_hint_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic        cmd_flag_clear_act_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [15:0] cmd_dim_k_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [15:0] cmd_dim_n_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [7:0]  cmd_batch_m_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [7:0]  cmd_layer_idx_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [7:0]  cmd_row_base_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [31:0] cmd_wgt_base_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [31:0] cmd_aux_base_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [15:0] cmd_tscale_s1_bf16_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [15:0] cmd_tscale_s2_bf16_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [15:0] cmd_sc_h_tile_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [7:0]  cmd_sc_w_off_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic        cmd_sc_clr_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [31:0] cmd_pf_base_q;

  // Single-DSP48E2 (11b x 17b unsigned) base offset multiplier (PREG=1, 2-cycle PREP).
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [10:0] mul_a_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [16:0] mul_b_q;
  (* use_dsp = "yes", direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [27:0] mul_prod_q;

  // Precomputed MLP / ShortConv loop parameters and chunk iterators.
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic        w8_mode_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [10:0] n_blks_gu_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic        n_blks_gt1_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [9:0]  k_blks_h_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [9:0]  k_blks_s2_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [4:0]  pf_kblks_h_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic        pf_kblks_h_ok_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [4:0]  pf_kblks_s2_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic        pf_kblks_s2_ok_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [15:0] beats_per_pair_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [31:0] s2_wgt_base_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [15:0] sc_in_dim_n_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [15:0] sc_out_dim_n_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [15:0] mlp_s1_dim_n_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [15:0] mlp_ntile_rem_col_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [15:0] mlp_ntile_cols_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [10:0] mlp_ntile_nblks_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [7:0]  mlp_ntile_kgrp_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [31:0] mlp_ntile_wgt_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [31:0] mlp_ntile_stride_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic        mlp_ntile_is_last_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [7:0]  max_chunk_rows_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [7:0]  rem_rows_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [7:0]  chunk_row_base_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [7:0]  cur_row_abs_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [7:0]  chunk_rows_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [2:0]  chunk_rows_m1_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic        chunk_is_last_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic        mlp_mode_b_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [2:0]  row_iter_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [10:0] nb_rem_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic        nb_is_first_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic        nb_parity_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [31:0] wgu_base_p1_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [31:0] wgu_base_p2_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [31:0] wgu_plus1_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [31:0] wgu_plus2_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [9:0]  mode_b_gate_q;

  // 1-stage registered sub-GEMM launch arguments decoupling factored mux from sub_word_q[0..3].
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [7:0]  sub_arg_row_base_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [7:0]  sub_arg_batch_m_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [15:0] sub_arg_dim_k_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [15:0] sub_arg_dim_n_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic        sub_arg_nblk_slot1_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [31:0] sub_arg_wgt_base_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [15:0] sub_arg_tscale_bf16_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [31:0] sub_arg_pf_base_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic        sub_arg_pf_en_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [4:0]  sub_arg_pf_kblks_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic        sub_arg_clear_act_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic        sub_arg_pf_valid_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic        sub_arg_direct_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic        sub_arg_use_scratch_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [1:0]  sub_arg_drain_mode_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic        sub_arg_row_drain_en_q;

  // Registered 4-beat sub-GEMM shift buffer and math/qwr control payloads.
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [95:0] sub_word_q [0:3];
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic        math_is_sc_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [2:0]  math_row_slot_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [9:0]  math_gate_pair_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [9:0]  math_up_pair_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [10:0] math_elem_cnt_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [7:0]  qwr_row_idx_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [15:0] qwr_dim_k_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [7:0]  qwr_k_grp_base_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [15:0] qwr_total_dim_k_q;

  // Combinational intermediates.
  logic        cmd_rx_fire;
  logic        sub_tx_fire;
  logic        sub_tx_done_now;
  logic        any_child_err;
  logic        direct_en_cmd;
  logic [1:0]  s2_drain_mode;
  logic        s2_row_drain_en;
  logic [5:0]  elem_per_nb;
  logic [4:0]  pair_per_nb;
  logic [6:0]  two_elem_per_nb;
  logic [9:0]  pair_per_nb_ext;
  logic [9:0]  two_pair_per_nb;
  logic [9:0]  three_pair_per_nb;
  logic        nb_is_last;
  logic        nb_has_plus2;
  logic        row_is_last;
  logic        sub_idle_now;
  logic        in_prep;
  logic [31:0] s2_add_rhs;
  logic [31:0] addr_add_a;
  logic [31:0] addr_add_b;
  logic [31:0] addr_add_sum;
  logic [7:0]  next_chunk_rows;
  logic        next_chunk_last;
  logic        next_chunk_mode_b;
  logic        b3_is_mlp;
  logic        b3_w8;
  logic [9:0]  b3_k_h;
  logic [14:0] b3_b_nb;
  logic [15:0] b3_sc_in;
  logic [15:0] b3_s2_dim;
  logic [9:0]  b3_k_s2;
  logic [15:0] b3_n_dim;
  logic [10:0] b3_n_blks;
  logic [15:0] ntile_in_rem;
  logic [15:0] ntile_cols;
  logic [10:0] ntile_nblks;
  logic        ntile_last;
  logic [31:0] mode_b_tile_stride;
  logic        mlp_wdn_next_chunk;
  logic        sc_out_next_chunk;
  logic        chunk_adv_fire;
  logic [7:0]  chunk_adv_rem;
  logic [7:0]  chunk_adv_row_base;

  // Factored sub-GEMM packet builder intermediates (single-level LUT6 muxes).
  logic        is_mlp_wgu;
  logic        is_mlp_ov;
  logic        is_mlp_wdn;
  logic        is_sc_in;
  logic        is_sc_out;
  logic        sub_launch_en;
  logic        sub_is_s2;
  logic        sub_is_sc;
  logic        sub_single_row;
  logic [7:0]  sub_b_row_base;
  logic [7:0]  sub_b_batch_m;
  logic [15:0] sub_b_dim_k;
  logic [15:0] sub_b_dim_n;
  logic        sub_b_nblk_slot1;
  logic [31:0] sub_b_wgt_base;
  logic [15:0] sub_b_tscale_bf16;
  logic        sub_b_pf_en;
  logic        sub_b_pf_use_s2;
  logic [1:0]  sub_b_pf_sel;
  logic [31:0] sub_b_pf_base;
  logic [4:0]  sub_b_pf_kblks;
  logic        sub_b_pf_valid;
  logic        sub_b_clear_act;
  logic        sub_b_direct;
  logic        sub_b_use_scratch;
  logic [1:0]  sub_b_drain_mode;
  logic        sub_b_row_drain_en;

  /* verilator lint_off UNUSEDSIGNAL */
  logic unused_sig_sink;
  assign unused_sig_sink = (^i_fu_cmd_word[95:94]) ^ (^i_fu_cmd_word[85:70]) ^
      (^i_fu_cmd_word[21:19]) ^ (^i_fu_cmd_word[17:14]) ^ (^i_fu_cmd_word[12:10]);
  /* verilator lint_on UNUSEDSIGNAL */

  // Registered output port assignments.
  assign o_fu_cmd_ready     = (ctrl_mode_q == MODE_IDLE) && rst_released_q && (!i_sw_soft_rst);
  assign o_fu_cmd_done      = fu_cmd_done_q;
  assign o_fu_cmd_err       = fu_cmd_err_q;
  assign o_fu_sub_valid     = sub_tx_active_q;
  assign o_fu_sub_word      = sub_word_q[0];
  assign o_math_start       = math_start_q;
  assign o_math_is_sc       = math_is_sc_q;
  assign o_math_row_slot    = math_row_slot_q;
  assign o_math_gate_pair   = math_gate_pair_q;
  assign o_math_up_pair     = math_up_pair_q;
  assign o_math_elem_cnt    = math_elem_cnt_q;
  assign o_sc_h_tile        = cmd_sc_h_tile_q;
  assign o_sc_c_base        = {1'b0, cmd_sc_h_tile_q[15:1]};
  assign o_sc_aux_base_beat = cmd_aux_base_q;
  assign o_sc_conv_w_off    = cmd_sc_w_off_q;
  assign o_sc_clear_state   = cmd_sc_clr_q;
  assign o_qwr_start        = qwr_start_q;
  assign o_qwr_row_idx      = qwr_row_idx_q;
  assign o_qwr_dim_k        = qwr_dim_k_q;
  assign o_qwr_k_grp_base   = qwr_k_grp_base_q;
  assign o_qwr_total_dim_k  = qwr_total_dim_k_q;

  // Stage-2 local reset FF.
  // rtl-quality: allow sequential-block-without-reset -- Stage-2 local reset pipeline FF
  always_ff @(posedge i_clk) begin
    local_rst_n_q <= i_rst_n;
  end

  // Shared handshake and geometry intermediates.
  assign cmd_rx_fire     = i_fu_cmd_valid && o_fu_cmd_ready;
  assign sub_tx_fire     = sub_tx_active_q && i_fu_sub_ready;
  assign sub_tx_done_now = sub_tx_fire && (sub_tx_beat_q == 2'd3);
  assign any_child_err   = i_fu_sub_err || i_math_err || i_qwr_err;

  // Preserve exact R03 batch_m == 1 direct-stream gating across all chunks.
  assign direct_en_cmd     = cmd_flag_direct_q && (cmd_batch_m_q == 8'd1);
  assign s2_drain_mode     = direct_en_cmd ? 2'd1 : 2'd0;
  assign s2_row_drain_en   = !direct_en_cmd;
  assign elem_per_nb       = w8_mode_q ? 6'd16 : 6'd32;
  assign pair_per_nb       = w8_mode_q ? 5'd8 : 5'd16;
  assign two_elem_per_nb   = w8_mode_q ? 7'd32 : 7'd64;
  assign pair_per_nb_ext   = {5'd0, pair_per_nb};
  assign two_pair_per_nb   = {4'd0, pair_per_nb, 1'b0};
  assign three_pair_per_nb = two_pair_per_nb + pair_per_nb_ext;

  assign nb_is_last   = (nb_rem_q <= 11'd1);
  assign nb_has_plus2 = (nb_rem_q > 11'd2);
  assign row_is_last  = (row_iter_q == chunk_rows_m1_q);
  assign sub_idle_now = (!sub_tx_active_q) && (!sub_arg_valid_q);
  assign in_prep      = ((ctrl_mode_q == MODE_MLP) && (mlp_state_q == MLP_PREP)) ||
      ((ctrl_mode_q == MODE_SC) && (sc_state_q == SC_PREP));

  // Single shared 32-bit address adder across PREP steps 1..4 and MLP_MATH iterators.
  assign s2_add_rhs = ((ctrl_mode_q != MODE_MLP) && (cmd_pf_base_q != 32'd0)) ?
      cmd_pf_base_q : {4'd0, mul_prod_q};
  always_comb begin
    if (in_prep) begin
      addr_add_a = (prep_step_q == 3'd3) ? wgu_base_p1_q : cmd_wgt_base_q;
      if (prep_step_q == 3'd2) begin
        addr_add_b = s2_add_rhs;
      end else if (prep_step_q == 3'd4) begin
        addr_add_b = mlp_ntile_stride_q;
      end else begin
        addr_add_b = {16'd0, beats_per_pair_q};
      end
    end else if (!nb_is_last) begin
      addr_add_a = wgu_plus2_q;
      addr_add_b = {16'd0, beats_per_pair_q};
    end else begin
      addr_add_a = wgu_plus1_q;
      addr_add_b = mlp_ntile_stride_q;
    end
  end
  assign addr_add_sum = addr_add_a + addr_add_b;

  // Unified chunk sizing (used in PREP step 4 for chunk 0 and all subsequent chunks).
  assign next_chunk_rows   = (rem_rows_q > max_chunk_rows_q) ? max_chunk_rows_q : rem_rows_q;
  assign next_chunk_last   = (rem_rows_q <= max_chunk_rows_q);
  // R06-A: unlock chunked Mode-B (R=2..6) for ALL dim_n including dim_n > 1024.
  assign next_chunk_mode_b = (next_chunk_rows > 8'd1);

  // Unified Mode-B n-tile slicing helper (up to 1024 cols per slice, shared PREP + MLP_MATH).
  assign ntile_in_rem       = (mlp_state_q == MLP_MATH) ?
      (mlp_ntile_rem_col_q - mlp_ntile_cols_q) : cmd_dim_n_q;
  assign ntile_cols         = (ntile_in_rem > MODE_B_MAX_COL) ? MODE_B_MAX_COL : ntile_in_rem;
  assign ntile_last         = (ntile_in_rem <= MODE_B_MAX_COL);
  assign ntile_nblks        = w8_mode_q ?
      ({1'b0, ntile_cols[13:4]} + {10'd0, |ntile_cols[3:0]}) :
      ({1'b0, ntile_cols[14:5]} + {10'd0, |ntile_cols[4:0]});
  assign mode_b_tile_stride = w8_mode_q ?
      {10'd0, beats_per_pair_q, 6'd0} : {11'd0, beats_per_pair_q, 5'd0};

  // Shared narrow PREP-0 geometry precomputations (single 10b/11b/15b adders).
  assign b3_is_mlp = (cmd_opcode_q == airtllm_pkg::OP_FUSED_MLP);
  assign b3_w8     = (cmd_wgt_fmt_q == airtllm_pkg::WGT_FMT_W_INT8);
  assign b3_k_h    = {1'b0, cmd_dim_k_q[15:7]} + {9'd0, |cmd_dim_k_q[6:0]};
  assign b3_b_nb   = {b3_k_h, 5'd0} + (b3_w8 ? 15'd1 : {3'd0, b3_k_h, 2'd0});
  assign b3_sc_in  = {cmd_sc_h_tile_q[14:0], 1'b0} + cmd_sc_h_tile_q;
  assign b3_s2_dim = b3_is_mlp ? cmd_dim_n_q : cmd_sc_h_tile_q;
  assign b3_k_s2   = {1'b0, b3_s2_dim[15:7]} + {9'd0, |b3_s2_dim[6:0]};
  assign b3_n_dim  = b3_is_mlp ? cmd_dim_n_q : b3_sc_in;
  assign b3_n_blks = (b3_w8 ? b3_n_dim[14:4] : b3_n_dim[15:5]) +
      {10'd0, (b3_w8 ? (|b3_n_dim[3:0]) : (|b3_n_dim[4:0]))};

  assign mlp_wdn_next_chunk = (ctrl_mode_q == MODE_MLP) && (mlp_state_q == MLP_WDN) &&
      step_launched_q && sub_idle_now && (sub_done_seen_q || i_fu_sub_done) &&
      (!chunk_is_last_q);
  assign sc_out_next_chunk  = (ctrl_mode_q == MODE_SC) && (sc_state_q == SC_OUTPROJ) &&
      step_launched_q && (sub_done_seen_q || (sub_idle_now && i_fu_sub_done)) &&
      (math_done_seen_q || i_math_done) && (!chunk_is_last_q);
  assign chunk_adv_fire     = mlp_wdn_next_chunk || sc_out_next_chunk;
  assign chunk_adv_rem      = rem_rows_q - chunk_rows_q;
  assign chunk_adv_row_base = chunk_row_base_q + chunk_rows_q;

  // Factored sub-GEMM request builder (single-level LUT6 muxes per field).
  assign is_mlp_wgu     = (ctrl_mode_q == MODE_MLP) && (!step_launched_q) &&
      (mlp_state_q == MLP_WGU);
  assign is_mlp_ov      = (ctrl_mode_q == MODE_MLP) && (!step_launched_q) &&
      (mlp_state_q == MLP_MATH) && (!mlp_mode_b_q) && (!nb_is_last);
  assign is_mlp_wdn     = (ctrl_mode_q == MODE_MLP) && (!step_launched_q) &&
      (mlp_state_q == MLP_WDN);
  assign is_sc_in       = (ctrl_mode_q == MODE_SC) && (!step_launched_q) &&
      (sc_state_q == SC_INPROJ);
  assign is_sc_out      = (ctrl_mode_q == MODE_SC) && (!step_launched_q) &&
      (sc_state_q == SC_OUTPROJ);
  assign sub_launch_en  = is_mlp_wgu || is_mlp_ov || is_mlp_wdn || is_sc_in || is_sc_out;
  assign sub_is_s2      = is_mlp_wdn || is_sc_out;
  assign sub_is_sc      = (ctrl_mode_q == MODE_SC);
  assign sub_single_row = (ctrl_mode_q == MODE_MLP) && (!mlp_mode_b_q) && (!sub_is_s2);

  assign sub_b_row_base     = sub_is_s2 ? 8'd0 :
      (sub_single_row ? cur_row_abs_q : chunk_row_base_q);
  assign sub_b_batch_m      = sub_single_row ? 8'd1 : chunk_rows_q;
  assign sub_b_dim_k        = sub_is_s2 ?
      (sub_is_sc ? cmd_sc_h_tile_q : cmd_dim_n_q) : cmd_dim_k_q;
  assign sub_b_nblk_slot1   = is_mlp_ov && (!nb_parity_q);
  assign sub_b_tscale_bf16  = sub_is_s2 ? cmd_tscale_s2_bf16_q : cmd_tscale_s1_bf16_q;
  assign sub_b_use_scratch  = sub_is_s2;
  assign sub_b_drain_mode   = sub_is_s2 ? s2_drain_mode : 2'd0;
  assign sub_b_row_drain_en = sub_is_s2 && s2_row_drain_en;
  assign sub_b_clear_act    = sub_is_s2 && chunk_is_last_q && cmd_flag_clear_act_q;
  assign sub_b_direct       = sub_is_s2 && direct_en_cmd;

  always_comb begin
    if (sub_is_s2) begin
      sub_b_wgt_base = s2_wgt_base_q;
    end else if (is_mlp_ov) begin
      sub_b_wgt_base = wgu_plus1_q;
    end else if (is_mlp_wgu && mlp_mode_b_q) begin
      sub_b_wgt_base = mlp_ntile_wgt_q;
    end else begin
      sub_b_wgt_base = cmd_wgt_base_q;
    end

    case ({sub_is_sc, sub_is_s2})
      2'b00:   sub_b_dim_n = mlp_s1_dim_n_q;
      2'b01:   sub_b_dim_n = cmd_dim_k_q;
      2'b10:   sub_b_dim_n = sc_in_dim_n_q;
      default: sub_b_dim_n = sc_out_dim_n_q;
    endcase

    sub_b_pf_en     = 1'b0;
    sub_b_pf_use_s2 = 1'b0;
    sub_b_pf_sel    = 2'd0;
    if (is_mlp_wgu) begin
      sub_b_pf_en = 1'b1;
      if (mlp_mode_b_q) begin
        if (mlp_ntile_is_last_q) begin
          sub_b_pf_use_s2 = 1'b1;
          sub_b_pf_sel    = 2'd1;
        end else begin
          sub_b_pf_use_s2 = 1'b0;
          sub_b_pf_sel    = 2'd2;
        end
      end else if (n_blks_gt1_q) begin
        sub_b_pf_use_s2 = 1'b0;
        sub_b_pf_sel    = 2'd2;
      end else if (!row_is_last) begin
        sub_b_pf_use_s2 = 1'b0;
        sub_b_pf_sel    = 2'd0;
      end else begin
        sub_b_pf_use_s2 = 1'b1;
        sub_b_pf_sel    = 2'd1;
      end
    end else if (is_mlp_ov) begin
      sub_b_pf_en = 1'b1;
      if (nb_has_plus2) begin
        sub_b_pf_use_s2 = 1'b0;
        sub_b_pf_sel    = 2'd3;
      end else if (!row_is_last) begin
        sub_b_pf_use_s2 = 1'b0;
        sub_b_pf_sel    = 2'd0;
      end else begin
        sub_b_pf_use_s2 = 1'b1;
        sub_b_pf_sel    = 2'd1;
      end
    end else if (is_sc_in) begin
      sub_b_pf_en     = 1'b1;
      sub_b_pf_use_s2 = 1'b1;
      sub_b_pf_sel    = 2'd1;
    end else if (sub_is_s2 && (!chunk_is_last_q)) begin
      sub_b_pf_en     = 1'b1;
      sub_b_pf_use_s2 = 1'b0;
      sub_b_pf_sel    = 2'd0;
    end

    case (sub_b_pf_sel)
      2'd0:    sub_b_pf_base = cmd_wgt_base_q;
      2'd1:    sub_b_pf_base = s2_wgt_base_q;
      2'd2:    sub_b_pf_base = wgu_plus1_q;
      default: sub_b_pf_base = wgu_plus2_q;
    endcase

    sub_b_pf_kblks = sub_b_pf_en ? (sub_b_pf_use_s2 ? pf_kblks_s2_q : pf_kblks_h_q) : 5'd0;
    sub_b_pf_valid = sub_b_pf_en && (sub_b_pf_use_s2 ? pf_kblks_s2_ok_q : pf_kblks_h_ok_q);
  end

  // Control FSMs and handshake state registers (Stage-2 local reset + i_sw_soft_rst).
  always_ff @(posedge i_clk) begin
    if (!local_rst_n_q) begin
      rst_released_q   <= 1'b0;
      ctrl_mode_q      <= MODE_IDLE;
      mlp_state_q      <= MLP_IDLE;
      sc_state_q       <= SC_IDLE;
      rx_beat_q        <= 2'd0;
      sub_arg_valid_q  <= 1'b0;
      sub_tx_active_q  <= 1'b0;
      sub_tx_beat_q    <= 2'd0;
      prep_step_q      <= 3'd0;
      step_launched_q  <= 1'b0;
      sub_done_seen_q  <= 1'b0;
      math_done_seen_q <= 1'b0;
      qwr_done_seen_q  <= 1'b0;
      chunk_is_first_q <= 1'b0;
      err_pend_q       <= 1'b0;
      fu_cmd_done_q    <= 1'b0;
      fu_cmd_err_q     <= 1'b0;
      math_start_q     <= 1'b0;
      qwr_start_q      <= 1'b0;
    end else if (i_sw_soft_rst) begin
      rst_released_q   <= 1'b0;
      ctrl_mode_q      <= MODE_IDLE;
      mlp_state_q      <= MLP_IDLE;
      sc_state_q       <= SC_IDLE;
      rx_beat_q        <= 2'd0;
      sub_arg_valid_q  <= 1'b0;
      sub_tx_active_q  <= 1'b0;
      sub_tx_beat_q    <= 2'd0;
      prep_step_q      <= 3'd0;
      step_launched_q  <= 1'b0;
      sub_done_seen_q  <= 1'b0;
      math_done_seen_q <= 1'b0;
      qwr_done_seen_q  <= 1'b0;
      chunk_is_first_q <= 1'b0;
      err_pend_q       <= 1'b0;
      fu_cmd_done_q    <= 1'b0;
      fu_cmd_err_q     <= 1'b0;
      math_start_q     <= 1'b0;
      qwr_start_q      <= 1'b0;
    end else begin
      rst_released_q <= 1'b1;
      fu_cmd_done_q  <= 1'b0;
      fu_cmd_err_q   <= 1'b0;
      math_start_q   <= 1'b0;
      qwr_start_q    <= 1'b0;

      // 2-stage sub-GEMM 4-beat serializer control (sub_arg_valid_q -> sub_tx_active_q).
      if (sub_tx_active_q) begin
        if (sub_tx_fire) begin
          if (sub_tx_beat_q == 2'd3) begin
            sub_tx_active_q <= 1'b0;
            sub_tx_beat_q   <= 2'd0;
          end else begin
            sub_tx_beat_q <= sub_tx_beat_q + 2'd1;
          end
        end
      end else if (sub_arg_valid_q) begin
        sub_arg_valid_q <= 1'b0;
        sub_tx_active_q <= 1'b1;
        sub_tx_beat_q   <= 2'd0;
      end else if (sub_launch_en && (!err_pend_q) && (!any_child_err)) begin
        sub_arg_valid_q <= 1'b1;
      end

      // Abort cleanly once any in-flight 4-beat sub-GEMM transmit completes.
      if ((ctrl_mode_q != MODE_IDLE) && (err_pend_q || any_child_err)) begin
        if (sub_idle_now || sub_tx_done_now) begin
          fu_cmd_done_q    <= 1'b1;
          fu_cmd_err_q     <= 1'b1;
          err_pend_q       <= 1'b0;
          ctrl_mode_q      <= MODE_IDLE;
          mlp_state_q      <= MLP_IDLE;
          sc_state_q       <= SC_IDLE;
          step_launched_q  <= 1'b0;
          sub_done_seen_q  <= 1'b0;
          math_done_seen_q <= 1'b0;
          qwr_done_seen_q  <= 1'b0;
        end else begin
          err_pend_q <= 1'b1;
        end
      end else begin
        case (ctrl_mode_q)
          MODE_IDLE: begin
            if (cmd_rx_fire) begin
              if (rx_beat_q == 2'd3) begin
                rx_beat_q        <= 2'd0;
                prep_step_q      <= 3'd0;
                step_launched_q  <= 1'b0;
                sub_done_seen_q  <= 1'b0;
                math_done_seen_q <= 1'b0;
                qwr_done_seen_q  <= 1'b0;
                chunk_is_first_q <= 1'b1;
                if (cmd_opcode_q == airtllm_pkg::OP_FUSED_MLP) begin
                  ctrl_mode_q <= MODE_MLP;
                  mlp_state_q <= MLP_PREP;
                end else if (cmd_opcode_q == airtllm_pkg::OP_FUSED_SHORTCONV) begin
                  ctrl_mode_q <= MODE_SC;
                  sc_state_q  <= SC_PREP;
                end else begin
                  fu_cmd_done_q <= 1'b1;
                  fu_cmd_err_q  <= 1'b1;
                end
              end else begin
                rx_beat_q <= rx_beat_q + 2'd1;
              end
            end
          end

          MODE_MLP: begin
            case (mlp_state_q)
              MLP_PREP: begin
                if (prep_step_q == 3'd4) begin
                  prep_step_q      <= 3'd0;
                  step_launched_q  <= 1'b0;
                  sub_done_seen_q  <= 1'b0;
                  math_done_seen_q <= 1'b0;
                  qwr_done_seen_q  <= 1'b0;
                  mlp_state_q      <= MLP_WGU;
                end else begin
                  prep_step_q <= prep_step_q + 3'd1;
                end
              end

              MLP_WGU: begin
                if (!step_launched_q) begin
                  step_launched_q <= 1'b1;
                  sub_done_seen_q <= 1'b0;
                  if (!mlp_mode_b_q) begin
                    qwr_start_q     <= 1'b1;
                    qwr_done_seen_q <= 1'b0;
                  end
                end else begin
                  if (i_qwr_done) begin
                    qwr_done_seen_q <= 1'b1;
                  end
                  if (sub_idle_now && (sub_done_seen_q || i_fu_sub_done)) begin
                    step_launched_q  <= 1'b0;
                    sub_done_seen_q  <= 1'b0;
                    math_done_seen_q <= 1'b0;
                    mlp_state_q      <= MLP_MATH;
                  end
                end
              end

              MLP_MATH: begin
                if (!step_launched_q) begin
                  step_launched_q  <= 1'b1;
                  math_start_q     <= 1'b1;
                  math_done_seen_q <= 1'b0;
                  sub_done_seen_q  <= mlp_mode_b_q || nb_is_last;
                  if (mlp_mode_b_q && nb_is_first_q) begin
                    qwr_start_q     <= 1'b1;
                    qwr_done_seen_q <= 1'b0;
                  end
                end else begin
                  if (i_math_done) begin
                    math_done_seen_q <= 1'b1;
                  end
                  if (sub_idle_now && i_fu_sub_done) begin
                    sub_done_seen_q <= 1'b1;
                  end
                  if (i_qwr_done) begin
                    qwr_done_seen_q <= 1'b1;
                  end
                  if ((math_done_seen_q || i_math_done) &&
                      (sub_done_seen_q || (sub_idle_now && i_fu_sub_done)) &&
                      ((!nb_is_last) || qwr_done_seen_q || i_qwr_done)) begin
                    step_launched_q  <= 1'b0;
                    sub_done_seen_q  <= 1'b0;
                    math_done_seen_q <= 1'b0;
                    if (!nb_is_last) begin
                      mlp_state_q <= MLP_MATH;
                    end else if (!row_is_last) begin
                      qwr_done_seen_q <= 1'b0;
                      mlp_state_q     <= mlp_mode_b_q ? MLP_MATH : MLP_WGU;
                    end else if (mlp_mode_b_q && (!mlp_ntile_is_last_q)) begin
                      qwr_done_seen_q <= 1'b0;
                      mlp_state_q     <= MLP_WGU;
                    end else begin
                      qwr_done_seen_q <= 1'b0;
                      mlp_state_q     <= MLP_WDN;
                    end
                  end
                end
              end

              MLP_WDN: begin
                if (!step_launched_q) begin
                  step_launched_q <= 1'b1;
                  sub_done_seen_q <= 1'b0;
                end else if (sub_idle_now && (sub_done_seen_q || i_fu_sub_done)) begin
                  step_launched_q <= 1'b0;
                  sub_done_seen_q <= 1'b0;
                  if (chunk_is_last_q) begin
                    fu_cmd_done_q <= 1'b1;
                    ctrl_mode_q   <= MODE_IDLE;
                    mlp_state_q   <= MLP_IDLE;
                  end else begin
                    chunk_is_first_q <= 1'b0;
                    prep_step_q      <= 3'd4;
                    mlp_state_q      <= MLP_PREP;
                  end
                end
              end

              default: begin
                ctrl_mode_q <= MODE_IDLE;
                mlp_state_q <= MLP_IDLE;
              end
            endcase
          end

          MODE_SC: begin
            case (sc_state_q)
              SC_PREP: begin
                if (prep_step_q == 3'd4) begin
                  prep_step_q      <= 3'd0;
                  step_launched_q  <= 1'b0;
                  sub_done_seen_q  <= 1'b0;
                  math_done_seen_q <= 1'b0;
                  qwr_done_seen_q  <= 1'b0;
                  sc_state_q       <= SC_INPROJ;
                end else begin
                  prep_step_q <= prep_step_q + 3'd1;
                end
              end

              SC_INPROJ: begin
                if (!step_launched_q) begin
                  step_launched_q <= 1'b1;
                  sub_done_seen_q <= 1'b0;
                  if (chunk_is_first_q) begin
                    // Overlap DDR conv_state + conv_w prefetch with in_proj GEMM.
                    math_start_q     <= 1'b1;
                    math_done_seen_q <= 1'b0;
                  end else begin
                    math_done_seen_q <= 1'b1;
                  end
                end else begin
                  if (sub_idle_now && i_fu_sub_done) begin
                    sub_done_seen_q <= 1'b1;
                  end
                  if (i_math_done) begin
                    math_done_seen_q <= 1'b1;
                  end
                  if ((sub_done_seen_q || (sub_idle_now && i_fu_sub_done)) &&
                      (math_done_seen_q || i_math_done)) begin
                    step_launched_q  <= 1'b0;
                    sub_done_seen_q  <= 1'b0;
                    math_done_seen_q <= 1'b0;
                    qwr_done_seen_q  <= 1'b0;
                    sc_state_q       <= SC_ROW;
                  end
                end
              end

              SC_ROW: begin
                if (!step_launched_q) begin
                  step_launched_q  <= 1'b1;
                  math_start_q     <= 1'b1;
                  qwr_start_q      <= 1'b1;
                  math_done_seen_q <= 1'b0;
                  qwr_done_seen_q  <= 1'b0;
                end else begin
                  if (i_math_done) begin
                    math_done_seen_q <= 1'b1;
                  end
                  if (i_qwr_done) begin
                    qwr_done_seen_q <= 1'b1;
                  end
                  if ((math_done_seen_q || i_math_done) && (qwr_done_seen_q || i_qwr_done)) begin
                    step_launched_q  <= 1'b0;
                    math_done_seen_q <= 1'b0;
                    qwr_done_seen_q  <= 1'b0;
                    if (row_is_last) begin
                      sc_state_q <= SC_OUTPROJ;
                    end
                  end
                end
              end

              SC_OUTPROJ: begin
                if (!step_launched_q) begin
                  step_launched_q <= 1'b1;
                  sub_done_seen_q <= 1'b0;
                  if (chunk_is_last_q) begin
                    // Overlap final conv_state DDR flush with out_proj GEMM.
                    math_start_q     <= 1'b1;
                    math_done_seen_q <= 1'b0;
                  end else begin
                    math_done_seen_q <= 1'b1;
                  end
                end else begin
                  if (sub_idle_now && i_fu_sub_done) begin
                    sub_done_seen_q <= 1'b1;
                  end
                  if (i_math_done) begin
                    math_done_seen_q <= 1'b1;
                  end
                  if ((sub_done_seen_q || (sub_idle_now && i_fu_sub_done)) &&
                      (math_done_seen_q || i_math_done)) begin
                    step_launched_q  <= 1'b0;
                    sub_done_seen_q  <= 1'b0;
                    math_done_seen_q <= 1'b0;
                    if (chunk_is_last_q) begin
                      fu_cmd_done_q <= 1'b1;
                      ctrl_mode_q   <= MODE_IDLE;
                      sc_state_q    <= SC_IDLE;
                    end else begin
                      chunk_is_first_q <= 1'b0;
                      prep_step_q      <= 3'd4;
                      sc_state_q       <= SC_PREP;
                    end
                  end
                end
              end

              default: begin
                ctrl_mode_q <= MODE_IDLE;
                sc_state_q  <= SC_IDLE;
              end
            endcase
          end

          default: begin
            ctrl_mode_q <= MODE_IDLE;
            mlp_state_q <= MLP_IDLE;
            sc_state_q  <= SC_IDLE;
          end
        endcase
      end
    end
  end

  // Reset-free command decode, shift-add multiplier, loop indices, and registered payload FFs.
  // rtl-quality: allow sequential-block-without-reset -- reset-free control payloads and iterators
  always_ff @(posedge i_clk) begin
    // Capture 4-beat incoming 96b command in MODE_IDLE.
    if ((ctrl_mode_q == MODE_IDLE) && cmd_rx_fire) begin
      case (rx_beat_q)
        2'd0: begin
          cmd_opcode_q    <= i_fu_cmd_word[4:0];
          cmd_wgt_fmt_q   <= i_fu_cmd_word[6:5];
          cmd_act_fmt_q   <= i_fu_cmd_word[8:7];
          cmd_flag_direct_q    <= i_fu_cmd_word[9];
          cmd_flag_pf_hint_q   <= i_fu_cmd_word[13];
          cmd_flag_clear_act_q <= i_fu_cmd_word[18];
          cmd_dim_k_q     <= i_fu_cmd_word[37:22];
          cmd_dim_n_q     <= i_fu_cmd_word[53:38];
          cmd_batch_m_q   <= i_fu_cmd_word[61:54];
          cmd_layer_idx_q <= i_fu_cmd_word[69:62];
          cmd_row_base_q  <= i_fu_cmd_word[93:86];
        end
        2'd1: begin
          cmd_wgt_base_q <= i_fu_cmd_word[31:0];
          cmd_aux_base_q <= i_fu_cmd_word[63:32];
        end
        2'd2: begin
          cmd_tscale_s1_bf16_q <= (i_fu_cmd_word[15:0] == 16'd0) ?
              BF16_ONE_VAL : i_fu_cmd_word[15:0];
          cmd_tscale_s2_bf16_q <= (i_fu_cmd_word[31:16] == 16'd0) ?
              BF16_ONE_VAL : i_fu_cmd_word[31:16];
          cmd_sc_h_tile_q <= (i_fu_cmd_word[47:32] != 16'd0) ?
              i_fu_cmd_word[47:32] : cmd_dim_n_q;
          cmd_sc_w_off_q  <= i_fu_cmd_word[55:48];
          cmd_sc_clr_q    <= i_fu_cmd_word[56];
        end
        default: begin
          cmd_pf_base_q    <= i_fu_cmd_word[63:32];
          rem_rows_q       <= cmd_batch_m_q;
          chunk_row_base_q <= cmd_row_base_q;
        end
      endcase
    end

    // Shared 5-step PREP (0..3 once per op; step 4 re-entered for every subsequent chunk).
    if (in_prep) begin
      case (prep_step_q)
        3'd0: begin
          w8_mode_q        <= b3_w8;
          k_blks_h_q       <= b3_k_h;
          k_blks_s2_q      <= b3_k_s2;
          n_blks_gu_q      <= b3_n_blks;
          beats_per_pair_q <= {b3_b_nb, 1'b0};
          sc_in_dim_n_q    <= b3_sc_in;
          sc_out_dim_n_q   <= (cmd_dim_n_q == cmd_sc_h_tile_q) ? cmd_dim_k_q : cmd_dim_n_q;
          mul_a_q          <= b3_n_blks;
          if (b3_is_mlp) begin
            max_chunk_rows_q <= MAX_CHUNK_ROWS;
            mul_b_q          <= {1'b0, b3_b_nb, 1'b0};
          end else begin
            max_chunk_rows_q <= ((b3_sc_in > 16'd2048) || (cmd_dim_k_q >= 16'd2048)) ?
                SC_LOCK_ROWS : MAX_CHUNK_ROWS;
            mul_b_q          <= {2'd0, b3_b_nb};
          end
        end

        3'd1: begin
          /* verilator lint_off WIDTHEXPAND */
          mul_prod_q <= mul_a_q * mul_b_q;
          /* verilator lint_on WIDTHEXPAND */
          wgu_base_p1_q      <= addr_add_sum;
          n_blks_gt1_q       <= (n_blks_gu_q > 11'd1);
          pf_kblks_h_q       <= (k_blks_h_q > PF_MAX_KBLKS10) ? 5'd16 : k_blks_h_q[4:0];
          pf_kblks_h_ok_q    <= cmd_flag_pf_hint_q && (k_blks_h_q != 10'd0) &&
              ((!w8_mode_q) || (k_blks_h_q <= PF_MAX_KBLKS10));
          pf_kblks_s2_q      <= (k_blks_s2_q > PF_MAX_KBLKS10) ? 5'd16 : k_blks_s2_q[4:0];
          pf_kblks_s2_ok_q   <= cmd_flag_pf_hint_q && (k_blks_s2_q != 10'd0) &&
              ((!w8_mode_q) || (k_blks_s2_q <= PF_MAX_KBLKS10));
          mlp_ntile_stride_q <= mode_b_tile_stride;
        end

        3'd2: begin
          if ((ctrl_mode_q == MODE_MLP) && (cmd_aux_base_q != 32'd0)) begin
            s2_wgt_base_q <= cmd_aux_base_q;
          end else begin
            s2_wgt_base_q <= addr_add_sum;
          end
        end

        3'd3: begin
          wgu_base_p2_q <= addr_add_sum;
        end

        default: begin
          chunk_rows_q        <= next_chunk_rows;
          chunk_rows_m1_q     <= next_chunk_rows[2:0] - 3'd1;
          chunk_is_last_q     <= next_chunk_last;
          mlp_mode_b_q        <= next_chunk_mode_b;
          mlp_ntile_rem_col_q <= cmd_dim_n_q;
          mlp_ntile_cols_q    <= ntile_cols;
          mlp_ntile_nblks_q   <= ntile_nblks;
          mlp_ntile_kgrp_q    <= 8'd0;
          mlp_ntile_wgt_q     <= cmd_wgt_base_q;
          mlp_ntile_is_last_q <= ntile_last;
          mlp_s1_dim_n_q      <= next_chunk_mode_b ?
              {ntile_cols[14:0], 1'b0} : {9'd0, two_elem_per_nb};
          cur_row_abs_q       <= chunk_row_base_q;
          row_iter_q          <= 3'd0;
          nb_rem_q            <= next_chunk_mode_b ? ntile_nblks : n_blks_gu_q;
          nb_is_first_q       <= 1'b1;
          nb_parity_q         <= 1'b0;
          wgu_plus1_q         <= next_chunk_mode_b ? addr_add_sum : wgu_base_p1_q;
          wgu_plus2_q         <= wgu_base_p2_q;
          mode_b_gate_q       <= 10'd0;
        end
      endcase
    end

    // Advance remaining rows and chunk base once per chunk completion (re-enters PREP step 4).
    if (chunk_adv_fire) begin
      rem_rows_q       <= chunk_adv_rem;
      chunk_row_base_q <= chunk_adv_row_base;
    end

    // 2-stage sub-GEMM 4-beat payload latch (sub_arg_*_q -> sub_word_q[0..3]) and shift.
    if (sub_tx_active_q) begin
      if (sub_tx_fire && (sub_tx_beat_q != 2'd3)) begin
        sub_word_q[0] <= sub_word_q[1];
        sub_word_q[1] <= sub_word_q[2];
        sub_word_q[2] <= sub_word_q[3];
      end
    end else if (sub_arg_valid_q) begin
      sub_word_q[0] <= {
        2'd0,
        sub_arg_row_base_q,
        16'd0,
        cmd_layer_idx_q,
        sub_arg_batch_m_q,
        sub_arg_dim_n_q,
        sub_arg_dim_k_q,
        3'd0,
        sub_arg_clear_act_q,
        4'd0,
        sub_arg_pf_valid_q,
        3'd0,
        sub_arg_direct_q,
        cmd_act_fmt_q,
        cmd_wgt_fmt_q,
        airtllm_pkg::OP_GEMM
      };
      sub_word_q[1] <= {2'd1, 12'd0, sub_arg_nblk_slot1_q, 1'b0, 16'd0, 32'd0, sub_arg_wgt_base_q};
      sub_word_q[2] <= {2'd2, 62'd0, sub_arg_tscale_bf16_q, 16'd0};
      sub_word_q[3] <= {
        2'd3,
        3'd0,
        1'b0,
        1'b0,
        sub_arg_row_drain_en_q,
        1'b0,
        sub_arg_use_scratch_q,
        sub_arg_drain_mode_q,
        11'd0,
        sub_arg_pf_kblks_q,
        18'd0,
        18'd0,
        (sub_arg_pf_en_q ? sub_arg_pf_base_q : 32'd0)
      };
    end else if (sub_launch_en && (!err_pend_q) && (!any_child_err)) begin
      sub_arg_row_base_q     <= sub_b_row_base;
      sub_arg_batch_m_q      <= sub_b_batch_m;
      sub_arg_dim_k_q        <= sub_b_dim_k;
      sub_arg_dim_n_q        <= sub_b_dim_n;
      sub_arg_nblk_slot1_q   <= sub_b_nblk_slot1;
      sub_arg_wgt_base_q     <= sub_b_wgt_base;
      sub_arg_tscale_bf16_q  <= sub_b_tscale_bf16;
      sub_arg_pf_base_q      <= sub_b_pf_base;
      sub_arg_pf_en_q        <= sub_b_pf_en;
      sub_arg_pf_kblks_q     <= sub_b_pf_kblks;
      sub_arg_clear_act_q    <= sub_b_clear_act;
      sub_arg_pf_valid_q     <= sub_b_pf_valid;
      sub_arg_direct_q       <= sub_b_direct;
      sub_arg_use_scratch_q  <= sub_b_use_scratch;
      sub_arg_drain_mode_q   <= sub_b_drain_mode;
      sub_arg_row_drain_en_q <= sub_b_row_drain_en;
    end

    // MLP registered math/qwr arguments and loop iterators.
    if (ctrl_mode_q == MODE_MLP) begin
      if ((mlp_state_q == MLP_WGU) && (!step_launched_q) && (!mlp_mode_b_q)) begin
        qwr_row_idx_q     <= {5'd0, row_iter_q};
        qwr_dim_k_q       <= cmd_dim_n_q;
        qwr_k_grp_base_q  <= 8'd0;
        qwr_total_dim_k_q <= cmd_dim_n_q;
      end

      if ((mlp_state_q == MLP_MATH) && (!step_launched_q)) begin
        math_is_sc_q    <= 1'b0;
        math_row_slot_q <= mlp_mode_b_q ? row_iter_q : 3'd0;
        math_elem_cnt_q <= {5'd0, elem_per_nb};
        if (mlp_mode_b_q) begin
          math_gate_pair_q <= mode_b_gate_q;
          math_up_pair_q   <= mode_b_gate_q + pair_per_nb_ext;
          if (nb_is_first_q) begin
            qwr_row_idx_q     <= {5'd0, row_iter_q};
            qwr_dim_k_q       <= mlp_ntile_cols_q;
            qwr_k_grp_base_q  <= mlp_ntile_kgrp_q;
            qwr_total_dim_k_q <= cmd_dim_n_q;
          end
        end else begin
          math_gate_pair_q <= nb_parity_q ? two_pair_per_nb : 10'd0;
          math_up_pair_q   <= nb_parity_q ? three_pair_per_nb : pair_per_nb_ext;
        end
      end else if ((mlp_state_q == MLP_MATH) && step_launched_q &&
                   (math_done_seen_q || i_math_done) &&
                   (sub_done_seen_q || (sub_idle_now && i_fu_sub_done)) &&
                   ((!nb_is_last) || qwr_done_seen_q || i_qwr_done)) begin
        if (!nb_is_last) begin
          nb_rem_q      <= nb_rem_q - 11'd1;
          nb_is_first_q <= 1'b0;
          nb_parity_q   <= ~nb_parity_q;
          mode_b_gate_q <= mode_b_gate_q + two_pair_per_nb;
          if (!mlp_mode_b_q) begin
            wgu_plus1_q <= wgu_plus2_q;
            wgu_plus2_q <= addr_add_sum;
          end
        end else if (!row_is_last) begin
          row_iter_q    <= row_iter_q + 3'd1;
          cur_row_abs_q <= cur_row_abs_q + 8'd1;
          nb_rem_q      <= mlp_mode_b_q ? mlp_ntile_nblks_q : n_blks_gu_q;
          nb_is_first_q <= 1'b1;
          nb_parity_q   <= 1'b0;
          mode_b_gate_q <= 10'd0;
          if (!mlp_mode_b_q) begin
            wgu_plus1_q <= wgu_base_p1_q;
            wgu_plus2_q <= wgu_base_p2_q;
          end
        end else if (mlp_mode_b_q && (!mlp_ntile_is_last_q)) begin
          mlp_ntile_rem_col_q <= ntile_in_rem;
          mlp_ntile_cols_q    <= ntile_cols;
          mlp_ntile_nblks_q   <= ntile_nblks;
          mlp_ntile_kgrp_q    <= mlp_ntile_kgrp_q + MODE_B_MAX_GRP;
          mlp_ntile_wgt_q     <= wgu_plus1_q;
          wgu_plus1_q         <= addr_add_sum;
          mlp_ntile_is_last_q <= ntile_last;
          mlp_s1_dim_n_q      <= {ntile_cols[14:0], 1'b0};
          row_iter_q          <= 3'd0;
          cur_row_abs_q       <= chunk_row_base_q;
          nb_rem_q            <= ntile_nblks;
          nb_is_first_q       <= 1'b1;
          nb_parity_q         <= 1'b0;
          mode_b_gate_q       <= 10'd0;
        end
      end
    end

    // ShortConv registered math/qwr arguments and loop iterators.
    if (ctrl_mode_q == MODE_SC) begin
      if ((sc_state_q == SC_INPROJ) && (!step_launched_q) && chunk_is_first_q) begin
        math_is_sc_q     <= 1'b1;
        math_row_slot_q  <= 3'd0;
        math_gate_pair_q <= 10'd1;
        math_up_pair_q   <= 10'd0;
        math_elem_cnt_q  <= 11'd0;
      end

      if ((sc_state_q == SC_ROW) && (!step_launched_q)) begin
        math_is_sc_q     <= 1'b1;
        math_row_slot_q  <= row_iter_q;
        math_gate_pair_q <= 10'd0;
        math_up_pair_q   <= 10'd0;
        math_elem_cnt_q  <= 11'd0;
        qwr_row_idx_q     <= {5'd0, row_iter_q};
        qwr_dim_k_q       <= cmd_sc_h_tile_q;
        qwr_k_grp_base_q  <= 8'd0;
        qwr_total_dim_k_q <= cmd_sc_h_tile_q;
      end else if ((sc_state_q == SC_ROW) && step_launched_q &&
                   (math_done_seen_q || i_math_done) && (qwr_done_seen_q || i_qwr_done) &&
                   (!row_is_last)) begin
        row_iter_q <= row_iter_q + 3'd1;
      end

      if ((sc_state_q == SC_OUTPROJ) && (!step_launched_q) && chunk_is_last_q) begin
        math_is_sc_q     <= 1'b1;
        math_row_slot_q  <= 3'd0;
        math_gate_pair_q <= 10'd0;
        math_up_pair_q   <= 10'd1;
        math_elem_cnt_q  <= 11'd0;
      end
    end
  end
endmodule
