// Stage-2 NormQuant behavioral core: 2-step NR rsqrt, 8xBF16 gamma scale, single-write FIFO.
// RTL_STRUCTURE: behavioral
// RTL_CHILD_INSTANCE_SITES: 0
module airtllm_nq_rsqrt_scale_core (
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic         i_clk,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic         i_rst_n,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         i_hub_cfg_valid,
  /* verilator lint_off UNUSEDSIGNAL */
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic [127:0] i_hub_cfg_word,
  /* verilator lint_on UNUSEDSIGNAL */
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         o_s2_busy_q,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         o_s2_err_q,
  // Boot-resident BF16 gamma load stream (8xBF16 = 128b/cyc)
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         s_axis_gamma_rd_tvalid,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         s_axis_gamma_rd_tready,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic [127:0] s_axis_gamma_rd_tdata,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         s_axis_gamma_rd_tlast,
  // Stage-1 SoS handshake and 4-BRAM ping-pong h_buf read interface
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         i_sos_valid,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         o_sos_ready,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic [31:0]  i_sos_fp32,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic [5:0]   i_sos_row_idx,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         i_sos_bank,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         o_h_bank_done_q,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         o_h_rd_bank_q,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         o_h_rd_en_q,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [8:0]   o_h_rd_addr_q,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         i_h_rd_valid,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic [255:0] i_h_rd_data,
  // Normalized 8xFP32 output stream to Stage-3
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         o_norm_valid_q,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         i_norm_ready,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [255:0] o_norm_data_q,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [5:0]   o_norm_row_idx_q,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         o_norm_last_q,
  // Optional 4xFP32 normalized token stream to MoE router (registered outputs)
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         m_axis_moe_in_tvalid,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         m_axis_moe_in_tready,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [127:0] m_axis_moe_in_tdata,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [3:0]   m_axis_moe_in_tuser,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         m_axis_moe_in_tlast,
  // Registered interface to 8-URAM gamma memory
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         o_gm_wr_en_q,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [13:0]  o_gm_wr_addr_q,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [127:0] o_gm_wr_data_q,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         o_gm_rd_en_q,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [13:0]  o_gm_rd_addr_q,
  // Strictly registered operand boundaries to u_s2_ops (u_hnorm_a reused for sos * inv_k)
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         i_mean_valid_q,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic [31:0]  i_mean_sq_q,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         o_var_valid_q,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [31:0]  o_mean_sq_in_q,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [31:0]  o_rms_eps_fp32_q,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         i_var_valid_q,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic [31:0]  i_var_fp32_q,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         o_rom_soft_clr,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         o_rom_valid_q,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  output logic [6:0]   o_rom_idx_q,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  output logic [8:0]   o_rom_q_half_q,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  output logic [31:0]  o_rom_half_x_q,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         i_rom_nr_valid_q,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic [31:0]  i_rom_y_seed_q,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic [31:0]  i_rom_half_x_q,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         o_nr_valid_q,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  output logic [31:0]  o_nr_y_in_q,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  output logic [31:0]  o_nr_hx_in_q,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         i_nr_valid_q,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic [31:0]  i_nr_y_out_q,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic [31:0]  i_nr_hx_out_q,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         o_h_valid_q,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [255:0] o_h_vec_q,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [31:0]  o_inv_rms_q,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         i_y_valid_q,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic [255:0] i_y_vec_q
);
  localparam bit [4:0]  OUT_FIFO_DEPTH_U5 = 5'd16;
  localparam bit [31:0] FP32_QNAN         = 32'h7FC0_0000;
  localparam bit [1:0]  RSQRT_NORM        = 2'd0;
  localparam bit [1:0]  RSQRT_POS_INF     = 2'd1;
  localparam bit [1:0]  RSQRT_ZERO        = 2'd2;
  localparam bit [1:0]  RSQRT_NAN         = 2'd3;

  typedef enum logic [3:0] {
    S_IDLE       = 4'b0001,
    S_LOAD_GAMMA = 4'b0010,
    S_RSQRT      = 4'b0100,
    S_VEC_SCALE  = 4'b1000
  } nq_s2_state_e;

  // Stage-2 local synchronous reset register.
  (* CLOCK_BUFFER_TYPE = "NONE", equivalent_register_removal = "no",
     shreg_extract = "no", keep = "true" *)
  logic local_rst_n_q;

  // Control FSM and config shadow registers.
  logic         rst_released_q;
  (* fsm_encoding = "one_hot" *)
  nq_s2_state_e state_q;
  logic         s2_busy_q;
  logic         s2_err_q;
  (* direct_reset = "no", extract_reset = "no" *)
  logic [5:0]   cfg_gamma_slot_q;
  (* direct_reset = "no", extract_reset = "no" *)
  logic [7:0]   cfg_vec_beats_m1_q;
  (* direct_reset = "no", extract_reset = "no" *)
  logic         cfg_route_moe_q;
  (* direct_reset = "no", extract_reset = "no" *)
  logic [31:0]  cfg_rms_eps_q;
  (* direct_reset = "no", extract_reset = "no" *)
  logic [5:0]   cfg_invk_idx_q;
  (* rom_style = "block", direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [31:0]  invk_rom_s1_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [31:0]  cfg_inv_k_fp32_q;

  // Boot gamma loader pointers and registered URAM write outputs.
  (* direct_reset = "no", extract_reset = "no" *)
  logic [5:0]   gm_wr_slot_q;
  (* direct_reset = "no", extract_reset = "no" *)
  logic [8:0]   gm_wr_beat_q;
  (* direct_reset = "no", extract_reset = "no" *)
  logic [8:0]   gm_slot_beats_q;
  (* direct_reset = "no", extract_reset = "no" *)
  logic [31:0]  gm_rem_beats_q;
  logic         gm_wr_en_q;
  (* direct_reset = "no", extract_reset = "no" *)
  logic [13:0]  gm_wr_addr_q;
  (* direct_reset = "no", extract_reset = "no" *)
  logic [127:0] gm_wr_data_q;

  // Active row scalar rsqrt and vector scale control registers.
  (* direct_reset = "no", extract_reset = "no" *)
  logic [5:0]   cur_row_q;
  (* direct_reset = "no", extract_reset = "no" *)
  logic         cur_bank_q;
  (* direct_reset = "no", extract_reset = "no" *)
  logic [1:0]   rsqrt_spec_q;
  (* direct_reset = "no", extract_reset = "no" *)
  logic         rsqrt_sign_q;
  logic [7:0]   vec_beat_q;
  logic         vec_done_q;
  logic [3:0]   vec_inflight_q;
  logic         h_bank_done_q;
  logic         h_rd_en_q;
  (* direct_reset = "no", extract_reset = "no" *)
  logic [8:0]   h_rd_addr_q;
  (* direct_reset = "no", extract_reset = "no" *)
  logic [13:0]  gm_rd_addr_q;

  // Strictly registered operand FFs driving u_s2_ops and u_rsqrt_rom (0 keep LUT1s).
  logic         var_valid_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [31:0]  mean_sq_in_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [31:0]  rms_eps_fp32_q;
  logic         rom_valid_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [6:0]   rom_idx_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [8:0]   rom_q_half_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [31:0]  rom_half_x_q;
  logic         nr_iter_q;
  logic         nr_valid_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [31:0]  nr_y_in_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [31:0]  nr_hx_in_q;
  logic         h_valid_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [255:0] h_vec_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [31:0]  inv_rms_q;

  // 8-stage vector sideband ({last, row[5:0]}): plain FF chain (0 short SRLs).
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [6:0]   vec_sb_early_q [0:2];
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [6:0]   vec_sb_pipe_q [0:3];
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [6:0]   vec_sb_out_q;

  // Single-write-port 16x263b distributed LUTRAM decoupling FIFO + 1-stage read register.
  (* ram_style = "distributed" *)
  logic [262:0] out_fifo_mem [0:15];
  logic [4:0]   out_credit_q;
  logic [3:0]   out_wr_ptr_q;
  logic [3:0]   out_rd_ptr_q;
  logic [4:0]   out_cnt_q;
  logic         out_s1_valid_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [262:0] out_rd_s1_q;
  logic         moe_half_q;

  // Registered output slices for Stage-3 norm stream and MoE router stream.
  logic         norm_valid_q;
  (* direct_reset = "no", extract_reset = "no" *)
  logic [255:0] norm_data_q;
  (* direct_reset = "no", extract_reset = "no" *)
  logic [5:0]   norm_row_idx_q;
  (* direct_reset = "no", extract_reset = "no" *)
  logic         norm_last_q;

  logic         moe_valid_q;
  (* direct_reset = "no", extract_reset = "no" *)
  logic [127:0] moe_data_q;
  (* direct_reset = "no", extract_reset = "no" *)
  logic [3:0]   moe_user_q;
  (* direct_reset = "no", extract_reset = "no" *)
  logic         moe_last_q;

  // Combinational wires.
  logic         cfg_soft_clr;
  logic [4:0]   cfg_in_opcode;
  logic [8:0]   cfg_in_k_vbeats;
  logic [6:0]   cfg_in_invk_raw;
  logic [5:0]   cfg_in_invk_idx;
  logic [7:0]   cfg_in_vbeats_m1;
  logic         gm_hs_fire;
  logic         sos_fire;
  logic         vec_issue;
  logic         y_vec_valid;
  logic         out_has_data;
  logic [262:0] out_fifo_rd_word;
  logic         norm_can_accept;
  logic         moe_can_accept;
  logic         out_s1_pop;
  logic         out_fifo_pop;
  logic         moe_emit_lo;
  logic         moe_emit_hi;
  logic         var_is_nan;
  logic         var_is_neg;
  logic         var_is_zero;
  logic         var_is_pos_inf;
  logic [30:0]  var_safe_mag;
  logic signed [8:0] var_e_unbiased;
  logic [31:0]  var_half_x;
  logic [31:0]  inv_rms_resolved;

  // Stage-2 local synchronous reset register.
  // rtl-quality: allow sequential-block-without-reset -- Stage-2 synchronous reset register
  always_ff @(posedge i_clk) begin
    local_rst_n_q <= i_rst_n;
  end

  assign cfg_soft_clr     = i_hub_cfg_valid && i_hub_cfg_word[19];
  assign cfg_in_opcode    = i_hub_cfg_word[4:0];
  assign cfg_in_k_vbeats  = i_hub_cfg_word[49:41];
  assign cfg_in_invk_raw  = i_hub_cfg_word[50:44];
  assign cfg_in_invk_idx  = (cfg_in_invk_raw == 7'd0) ? 6'd0 : 6'(cfg_in_invk_raw - 7'd1);
  assign cfg_in_vbeats_m1 = (cfg_in_k_vbeats == 9'd0) ? 8'd7 : 8'(cfg_in_k_vbeats - 9'd1);

  assign s_axis_gamma_rd_tready = rst_released_q && (state_q == S_LOAD_GAMMA);
  assign gm_hs_fire = s_axis_gamma_rd_tvalid && s_axis_gamma_rd_tready;

  assign o_sos_ready = rst_released_q && (state_q == S_IDLE);
  assign sos_fire    = i_sos_valid && o_sos_ready;

  assign vec_issue = (state_q == S_VEC_SCALE) && (!vec_done_q) && (out_credit_q != 5'd0);

  // Special-case decode for rsqrt(var).
  assign var_is_nan     = (i_var_fp32_q[30:23] == 8'hFF) && (i_var_fp32_q[22:0] != 23'd0);
  assign var_is_zero    = (i_var_fp32_q[30:23] == 8'h00);
  assign var_is_neg     = i_var_fp32_q[31] && (!var_is_zero);
  assign var_is_pos_inf = (!i_var_fp32_q[31]) && (i_var_fp32_q[30:23] == 8'hFF) &&
      (i_var_fp32_q[22:0] == 23'd0);
  assign var_safe_mag   = (var_is_nan || var_is_neg || var_is_zero || var_is_pos_inf) ?
      airtllm_pkg::FP32_ONE[30:0] : i_var_fp32_q[30:0];
  assign var_e_unbiased = $signed({1'b0, var_safe_mag[30:23]}) - 9'sd127;
  assign var_half_x     = (var_safe_mag[30:23] <= 8'd1) ?
      airtllm_pkg::FP32_ZERO :
      {1'b0, (var_safe_mag[30:23] - 8'd1), var_safe_mag[22:0]};

  always_comb begin
    case (rsqrt_spec_q)
      RSQRT_POS_INF: inv_rms_resolved = airtllm_pkg::FP32_ZERO;
      RSQRT_ZERO:    inv_rms_resolved = rsqrt_sign_q ? airtllm_pkg::FP32_NEG_INF
                                                     : airtllm_pkg::FP32_POS_INF;
      RSQRT_NAN:     inv_rms_resolved = FP32_QNAN;
      default:       inv_rms_resolved = i_nr_y_out_q;
    endcase
  end

  // Gate vector FIFO writes strictly to S_VEC_SCALE (ignores 1 dummy beat from sos*inv_k).
  assign y_vec_valid = i_y_valid_q && (state_q == S_VEC_SCALE);

  // Output decoupling distributed LUTRAM FIFO -> 1-stage read FF -> downstream output slices.
  assign out_fifo_rd_word = out_fifo_mem[out_rd_ptr_q];
  assign out_has_data     = (out_cnt_q != 5'd0);
  assign norm_can_accept  = (!norm_valid_q) || i_norm_ready;
  assign moe_can_accept   = (!moe_valid_q) || m_axis_moe_in_tready;

  assign moe_emit_lo  = cfg_route_moe_q && out_s1_valid_q && (!moe_half_q) && moe_can_accept;
  assign moe_emit_hi  = cfg_route_moe_q && out_s1_valid_q && moe_half_q &&
      moe_can_accept && norm_can_accept;
  assign out_s1_pop   = out_s1_valid_q &&
      (cfg_route_moe_q ? (moe_half_q && moe_can_accept && norm_can_accept) : norm_can_accept);
  assign out_fifo_pop = out_has_data && ((!out_s1_valid_q) || out_s1_pop);

  // Stage-2 control FSM, pointers, credits, and output valid registers (Stage-2 local reset).
  always_ff @(posedge i_clk) begin
    if (!local_rst_n_q) begin
      rst_released_q <= 1'b0;
      state_q        <= S_IDLE;
      s2_busy_q      <= 1'b0;
      s2_err_q       <= 1'b0;
      gm_wr_en_q     <= 1'b0;
      vec_beat_q     <= 8'd0;
      vec_done_q     <= 1'b0;
      vec_inflight_q <= 4'd0;
      h_bank_done_q  <= 1'b0;
      h_rd_en_q      <= 1'b0;
      var_valid_q    <= 1'b0;
      rom_valid_q    <= 1'b0;
      nr_iter_q      <= 1'b0;
      nr_valid_q     <= 1'b0;
      h_valid_q      <= 1'b0;
      out_credit_q   <= OUT_FIFO_DEPTH_U5;
      out_wr_ptr_q   <= 4'd0;
      out_rd_ptr_q   <= 4'd0;
      out_cnt_q      <= 5'd0;
      out_s1_valid_q <= 1'b0;
      moe_half_q     <= 1'b0;
      norm_valid_q   <= 1'b0;
      moe_valid_q    <= 1'b0;
    end else if (cfg_soft_clr) begin
      rst_released_q <= 1'b0;
      state_q        <= S_IDLE;
      s2_busy_q      <= 1'b0;
      s2_err_q       <= 1'b0;
      gm_wr_en_q     <= 1'b0;
      vec_beat_q     <= 8'd0;
      vec_done_q     <= 1'b0;
      vec_inflight_q <= 4'd0;
      h_bank_done_q  <= 1'b0;
      h_rd_en_q      <= 1'b0;
      var_valid_q    <= 1'b0;
      rom_valid_q    <= 1'b0;
      nr_iter_q      <= 1'b0;
      nr_valid_q     <= 1'b0;
      h_valid_q      <= 1'b0;
      out_credit_q   <= OUT_FIFO_DEPTH_U5;
      out_wr_ptr_q   <= 4'd0;
      out_rd_ptr_q   <= 4'd0;
      out_cnt_q      <= 5'd0;
      out_s1_valid_q <= 1'b0;
      moe_half_q     <= 1'b0;
      norm_valid_q   <= 1'b0;
      moe_valid_q    <= 1'b0;
    end else begin
      rst_released_q <= 1'b1;
      gm_wr_en_q     <= gm_hs_fire;
      h_rd_en_q      <= vec_issue;
      var_valid_q    <= i_mean_valid_q && (state_q == S_RSQRT);
      rom_valid_q    <= i_var_valid_q && (state_q == S_RSQRT);
      nr_valid_q     <= (state_q == S_RSQRT) &&
          (i_rom_nr_valid_q || (i_nr_valid_q && (!nr_iter_q)));
      h_valid_q      <= sos_fire || i_h_rd_valid;
      h_bank_done_q  <= i_h_rd_valid && vec_sb_early_q[2][6];

      // Output distributed LUTRAM FIFO credits, pointers, and count.
      case ({vec_issue, out_fifo_pop})
        2'b10:   out_credit_q <= out_credit_q - 5'd1;
        2'b01:   out_credit_q <= out_credit_q + 5'd1;
        default: out_credit_q <= out_credit_q;
      endcase

      case ({vec_issue, y_vec_valid})
        2'b10:   vec_inflight_q <= vec_inflight_q + 4'd1;
        2'b01:   vec_inflight_q <= vec_inflight_q - 4'd1;
        default: vec_inflight_q <= vec_inflight_q;
      endcase

      if (y_vec_valid) begin
        out_wr_ptr_q <= out_wr_ptr_q + 4'd1;
      end
      if (out_fifo_pop) begin
        out_rd_ptr_q <= out_rd_ptr_q + 4'd1;
      end
      case ({y_vec_valid, out_fifo_pop})
        2'b10:   out_cnt_q <= out_cnt_q + 5'd1;
        2'b01:   out_cnt_q <= out_cnt_q - 5'd1;
        default: out_cnt_q <= out_cnt_q;
      endcase

      // Stage-1 FIFO read slice and downstream output slice valids.
      if (out_fifo_pop) begin
        out_s1_valid_q <= 1'b1;
      end else if (out_s1_pop) begin
        out_s1_valid_q <= 1'b0;
      end

      if (out_s1_pop) begin
        norm_valid_q <= 1'b1;
      end else if (i_norm_ready) begin
        norm_valid_q <= 1'b0;
      end

      if (moe_emit_lo) begin
        moe_valid_q <= 1'b1;
        moe_half_q  <= 1'b1;
      end else if (moe_emit_hi) begin
        moe_valid_q <= 1'b1;
        moe_half_q  <= 1'b0;
      end else if (m_axis_moe_in_tready) begin
        moe_valid_q <= 1'b0;
      end

      // Config shadow update.
      if (i_hub_cfg_valid && (cfg_in_opcode == airtllm_pkg::OP_LOAD_HUB_GAMMA)) begin
        s2_busy_q <= 1'b1;
        state_q   <= S_LOAD_GAMMA;
      end else begin
        if (i_hub_cfg_valid && (cfg_in_opcode == airtllm_pkg::OP_RMSNORM_QUANT) &&
            (!i_hub_cfg_word[14])) begin
          moe_half_q <= 1'b0;
        end

        case (state_q)
          S_IDLE: begin
            if (sos_fire) begin
              nr_iter_q <= 1'b0;
              s2_busy_q <= 1'b1;
              state_q   <= S_RSQRT;
            end else begin
              s2_busy_q <= (out_cnt_q != 5'd0) || out_s1_valid_q || norm_valid_q ||
                  moe_valid_q || (vec_inflight_q != 4'd0) || gm_wr_en_q;
            end
          end

          S_LOAD_GAMMA: begin
            s2_busy_q <= 1'b1;
            if (gm_hs_fire && ((gm_rem_beats_q == 32'd1) ||
                ((gm_rem_beats_q == 32'd0) && s_axis_gamma_rd_tlast))) begin
              state_q <= S_IDLE;
            end
          end

          S_RSQRT: begin
            s2_busy_q <= 1'b1;
            if (i_nr_valid_q) begin
              if (!nr_iter_q) begin
                nr_iter_q <= 1'b1;
              end else begin
                nr_iter_q  <= 1'b0;
                vec_beat_q <= 8'd0;
                vec_done_q <= 1'b0;
                state_q    <= S_VEC_SCALE;
              end
            end
          end

          S_VEC_SCALE: begin
            s2_busy_q <= 1'b1;
            if (vec_issue) begin
              if (vec_beat_q == cfg_vec_beats_m1_q) begin
                vec_done_q <= 1'b1;
              end else begin
                vec_beat_q <= vec_beat_q + 8'd1;
              end
            end else if (vec_done_q && (vec_inflight_q == 4'd0)) begin
              state_q <= S_IDLE;
            end
          end

          default: begin
            state_q <= S_IDLE;
          end
        endcase
      end
    end
  end

  // Isolated single-write-port 16x263b distributed LUTRAM Stage-2 output FIFO.
  // rtl-quality: allow sequential-block-without-reset -- distributed LUTRAM Stage-2 output FIFO
  always_ff @(posedge i_clk) begin
    if (y_vec_valid) begin
      out_fifo_mem[out_wr_ptr_q] <= {vec_sb_out_q, i_y_vec_q};
    end
  end

  // Isolated RAMB18E2 INV_K_LUT ROM with DOA_REG=1 (reset-free).
  // rtl-quality: allow sequential-block-without-reset -- reset-free RAMB18E2 INV_K_LUT ROM
  always_ff @(posedge i_clk) begin
    invk_rom_s1_q    <= airtllm_pkg::INV_K_LUT[cfg_invk_idx_q];
    cfg_inv_k_fp32_q <= invk_rom_s1_q;
  end

  // Reset-free datapath: config scalars, operand FFs, URAM addresses, and output slices.
  // rtl-quality: allow sequential-block-without-reset -- reset-free Stage-2 datapath pipelines
  always_ff @(posedge i_clk) begin
    if (i_hub_cfg_valid && (!cfg_soft_clr) &&
        (cfg_in_opcode == airtllm_pkg::OP_LOAD_HUB_GAMMA)) begin
      gm_wr_slot_q    <= i_hub_cfg_word[29:24];
      gm_wr_beat_q    <= 9'd0;
      gm_slot_beats_q <= (cfg_in_k_vbeats == 9'd0) ? 9'd256 : cfg_in_k_vbeats;
      gm_rem_beats_q  <= i_hub_cfg_word[127:96];
    end else if ((!cfg_soft_clr) && (state_q == S_LOAD_GAMMA) && gm_hs_fire) begin
      if ((gm_wr_beat_q + 9'd1) >= gm_slot_beats_q) begin
        gm_wr_beat_q <= 9'd0;
        gm_wr_slot_q <= gm_wr_slot_q + 6'd1;
      end else begin
        gm_wr_beat_q <= gm_wr_beat_q + 9'd1;
      end
      if ((gm_rem_beats_q == 32'd1) ||
          ((gm_rem_beats_q == 32'd0) && s_axis_gamma_rd_tlast)) begin
        gm_rem_beats_q <= 32'd0;
      end else if (gm_rem_beats_q != 32'd0) begin
        gm_rem_beats_q <= gm_rem_beats_q - 32'd1;
      end
    end

    if (i_hub_cfg_valid && (!cfg_soft_clr) &&
        (cfg_in_opcode == airtllm_pkg::OP_RMSNORM_QUANT) && (!i_hub_cfg_word[14])) begin
      cfg_gamma_slot_q   <= i_hub_cfg_word[29:24];
      cfg_vec_beats_m1_q <= cfg_in_vbeats_m1;
      cfg_route_moe_q    <= i_hub_cfg_word[16];
      cfg_rms_eps_q      <= i_hub_cfg_word[95:64];
      cfg_invk_idx_q     <= cfg_in_invk_idx;
    end

    if (i_var_valid_q) begin
      rsqrt_sign_q <= i_var_fp32_q[31];
      if (var_is_nan || var_is_neg) begin
        rsqrt_spec_q <= RSQRT_NAN;
      end else if (var_is_zero) begin
        rsqrt_spec_q <= RSQRT_ZERO;
      end else if (var_is_pos_inf) begin
        rsqrt_spec_q <= RSQRT_POS_INF;
      end else begin
        rsqrt_spec_q <= RSQRT_NORM;
      end
    end

    if (gm_hs_fire) begin
      gm_wr_addr_q <= {gm_wr_slot_q, gm_wr_beat_q[7:0]};
      gm_wr_data_q <= s_axis_gamma_rd_tdata;
    end

    if (i_mean_valid_q && (state_q == S_RSQRT)) begin
      mean_sq_in_q   <= i_mean_sq_q;
      rms_eps_fp32_q <= cfg_rms_eps_q;
    end

    if (i_var_valid_q && (state_q == S_RSQRT)) begin
      rom_idx_q    <= {var_e_unbiased[0], var_safe_mag[22:17]};
      rom_q_half_q <= {var_e_unbiased[8], var_e_unbiased[8:1]};
      rom_half_x_q <= var_half_x;
    end

    if (i_rom_nr_valid_q && (state_q == S_RSQRT)) begin
      nr_y_in_q  <= i_rom_y_seed_q;
      nr_hx_in_q <= i_rom_half_x_q;
    end else if (i_nr_valid_q && (state_q == S_RSQRT) && (!nr_iter_q)) begin
      nr_y_in_q  <= i_nr_y_out_q;
      nr_hx_in_q <= i_nr_hx_out_q;
    end

    if (sos_fire) begin
      cur_row_q  <= i_sos_row_idx;
      cur_bank_q <= i_sos_bank;
      inv_rms_q  <= cfg_inv_k_fp32_q;
    end else if (i_nr_valid_q && (state_q == S_RSQRT) && nr_iter_q) begin
      inv_rms_q <= inv_rms_resolved;
    end

    if (vec_issue) begin
      h_rd_addr_q  <= {1'b0, vec_beat_q};
      gm_rd_addr_q <= {cfg_gamma_slot_q, vec_beat_q};
    end

    if (sos_fire) begin
      h_vec_q[31:0] <= i_sos_fp32;
    end else if (i_h_rd_valid) begin
      h_vec_q <= i_h_rd_data;
    end

    vec_sb_early_q[0] <= {(vec_beat_q == cfg_vec_beats_m1_q), cur_row_q};
    vec_sb_early_q[1] <= vec_sb_early_q[0];
    vec_sb_early_q[2] <= vec_sb_early_q[1];
    vec_sb_pipe_q[0]  <= vec_sb_early_q[2];
    for (int stg = 1; stg < 4; stg = stg + 1) begin
      vec_sb_pipe_q[stg] <= vec_sb_pipe_q[stg - 1];
    end
    vec_sb_out_q <= vec_sb_pipe_q[3];

    if (out_fifo_pop) begin
      out_rd_s1_q <= out_fifo_rd_word;
    end

    if (out_s1_pop) begin
      norm_data_q    <= out_rd_s1_q[255:0];
      norm_row_idx_q <= out_rd_s1_q[261:256];
      norm_last_q    <= out_rd_s1_q[262];
    end

    if (moe_emit_lo) begin
      moe_data_q <= out_rd_s1_q[127:0];
      moe_user_q <= airtllm_pkg::TUSER_RES_FP32;
      moe_last_q <= 1'b0;
    end else if (moe_emit_hi) begin
      moe_data_q <= out_rd_s1_q[255:128];
      moe_user_q <= airtllm_pkg::TUSER_RES_FP32;
      moe_last_q <= out_rd_s1_q[262];
    end
  end

  // Pure registered outputs.
  assign o_s2_busy_q          = s2_busy_q;
  assign o_s2_err_q           = s2_err_q;
  assign o_h_bank_done_q      = h_bank_done_q;
  assign o_h_rd_bank_q        = cur_bank_q;
  assign o_h_rd_en_q          = h_rd_en_q;
  assign o_h_rd_addr_q        = h_rd_addr_q;
  assign o_norm_valid_q       = norm_valid_q;
  assign o_norm_data_q        = norm_data_q;
  assign o_norm_row_idx_q     = norm_row_idx_q;
  assign o_norm_last_q        = norm_last_q;
  assign m_axis_moe_in_tvalid = moe_valid_q;
  assign m_axis_moe_in_tdata  = moe_data_q;
  assign m_axis_moe_in_tuser  = moe_user_q;
  assign m_axis_moe_in_tlast  = moe_last_q;
  assign o_gm_wr_en_q         = gm_wr_en_q;
  assign o_gm_wr_addr_q       = gm_wr_addr_q;
  assign o_gm_wr_data_q       = gm_wr_data_q;
  assign o_gm_rd_en_q         = h_rd_en_q;
  assign o_gm_rd_addr_q       = gm_rd_addr_q;
  assign o_var_valid_q        = var_valid_q;
  assign o_mean_sq_in_q       = mean_sq_in_q;
  assign o_rms_eps_fp32_q     = rms_eps_fp32_q;
  assign o_rom_soft_clr       = cfg_soft_clr;
  assign o_rom_valid_q        = rom_valid_q;
  assign o_rom_idx_q          = rom_idx_q;
  assign o_rom_q_half_q       = rom_q_half_q;
  assign o_rom_half_x_q       = rom_half_x_q;
  assign o_nr_valid_q         = nr_valid_q;
  assign o_nr_y_in_q          = nr_y_in_q;
  assign o_nr_hx_in_q         = nr_hx_in_q;
  assign o_h_valid_q          = h_valid_q;
  assign o_h_vec_q            = h_vec_q;
  assign o_inv_rms_q          = inv_rms_q;
endmodule
