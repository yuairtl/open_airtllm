// Pure wiring wrapper combining folded 16-col BFP41 drain-dequantizer core with 4x FP32 mul.
// RTL_STRUCTURE: wiring
// RTL_CHILD_INSTANCE_SITES: 2
module airtllm_pf_drain_deq (
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic         i_clk,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic         i_rst_n,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         i_pf_ctrl_valid,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic [63:0]  i_pf_ctrl_word,
  // Direct activation and full 16-col weight scale buses (aligned to t0+13 DSP arrival)
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic [95:0]  i_ascale_bus,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic [767:0] i_wscale_bus,
  // Registered broadcast & bank-localized control/scales to u_pf_bfp_lo & u_pf_bfp_hi
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [5:0]   o_lane_soft_clr_q,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [5:0]   o_lane_w8_lo_we_lo_q,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [5:0]   o_lane_w8_lo_we_hi_q,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [5:0]   o_lane_cap_we_lo_q,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [5:0]   o_lane_cap_we_hi_q,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [5:0]   o_lane_step_valid_q,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [5:0]   o_lane_step_sel_rb_lo_q,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [5:0]   o_lane_step_sel_rb_hi_q,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [5:0]   o_lane_step_w8_lo_q,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [5:0]   o_lane_step_w8_hi_q,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [5:0]   o_lane_step_first_k_q,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [5:0]   o_lane_step_k_last_q,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [44:0]  o_lane_ascale_mag_q,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [87:0]  o_lane_wscale_ef_lo_q,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [87:0]  o_lane_wscale_ef_hi_q,
  // Per-bank snapshot pop strobes, spatial mux selects, and narrowed 208b snapshot buses
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [5:0]   o_snap_pop_lo_bus,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [5:0]   o_snap_pop_hi_bus,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [2:0]   o_drain_half_sel_lo_q,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [2:0]   o_drain_half_sel_hi_q,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [1:0]   o_drain_band_sel_lo_q,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [1:0]   o_drain_band_sel_hi_q,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic [163:0] i_snap_lo_mant_vec,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic [39:0]  i_snap_lo_exp_vec,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic [3:0]   i_snap_lo_valid_vec,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic [163:0] i_snap_hi_mant_vec,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic [39:0]  i_snap_hi_exp_vec,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic [3:0]   i_snap_hi_valid_vec,
  // Single monotonic 128-bit output stream to airtllm_pf_row_buf (drain_mode == ROW_BUF_STORE)
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         o_row_blk_valid_q,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [127:0] o_row_blk_data_q,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [2:0]   o_row_blk_row_q,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [8:0]   o_row_blk_word_q,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         o_row_blk_half_q,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         o_row_blk_rmw_q,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         o_row_blk_op_last_q,
  // Single monotonic 128-bit direct-bypass stream to airtllm_pf_drain_topk (DIRECT / LMH_TOPK)
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         o_direct_valid_q,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [127:0] o_direct_data_q,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         o_direct_last_q,
  // Status and short-K backpressure guard outputs
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         o_deq_busy_q,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         o_deq_drain_busy_q,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         o_deq_err_q
);
  logic         mul_valid;
  logic [127:0] mul_a_vec;
  logic [127:0] mul_b_vec;
  /* verilator lint_off UNUSEDSIGNAL */
  logic [3:0]   mul_out_valid;
  /* verilator lint_on UNUSEDSIGNAL */
  logic [127:0] mul_prod_vec;

  airtllm_pf_drain_deq_core u_core (
    .i_clk                   (i_clk),
    .i_rst_n                 (i_rst_n),
    .i_pf_ctrl_valid         (i_pf_ctrl_valid),
    .i_pf_ctrl_word          (i_pf_ctrl_word),
    .i_ascale_bus            (i_ascale_bus),
    .i_wscale_bus            (i_wscale_bus),
    .o_lane_soft_clr_q       (o_lane_soft_clr_q),
    .o_lane_w8_lo_we_lo_q    (o_lane_w8_lo_we_lo_q),
    .o_lane_w8_lo_we_hi_q    (o_lane_w8_lo_we_hi_q),
    .o_lane_cap_we_lo_q      (o_lane_cap_we_lo_q),
    .o_lane_cap_we_hi_q      (o_lane_cap_we_hi_q),
    .o_lane_step_valid_q     (o_lane_step_valid_q),
    .o_lane_step_sel_rb_lo_q (o_lane_step_sel_rb_lo_q),
    .o_lane_step_sel_rb_hi_q (o_lane_step_sel_rb_hi_q),
    .o_lane_step_w8_lo_q     (o_lane_step_w8_lo_q),
    .o_lane_step_w8_hi_q     (o_lane_step_w8_hi_q),
    .o_lane_step_first_k_q   (o_lane_step_first_k_q),
    .o_lane_step_k_last_q    (o_lane_step_k_last_q),
    .o_lane_ascale_mag_q     (o_lane_ascale_mag_q),
    .o_lane_wscale_ef_lo_q   (o_lane_wscale_ef_lo_q),
    .o_lane_wscale_ef_hi_q   (o_lane_wscale_ef_hi_q),
    .o_snap_pop_lo_bus       (o_snap_pop_lo_bus),
    .o_snap_pop_hi_bus       (o_snap_pop_hi_bus),
    .o_drain_half_sel_lo_q   (o_drain_half_sel_lo_q),
    .o_drain_half_sel_hi_q   (o_drain_half_sel_hi_q),
    .o_drain_band_sel_lo_q   (o_drain_band_sel_lo_q),
    .o_drain_band_sel_hi_q   (o_drain_band_sel_hi_q),
    .i_snap_lo_mant_vec      (i_snap_lo_mant_vec),
    .i_snap_lo_exp_vec       (i_snap_lo_exp_vec),
    .i_snap_lo_valid_vec     (i_snap_lo_valid_vec),
    .i_snap_hi_mant_vec      (i_snap_hi_mant_vec),
    .i_snap_hi_exp_vec       (i_snap_hi_exp_vec),
    .i_snap_hi_valid_vec     (i_snap_hi_valid_vec),
    .o_mul_valid_q           (mul_valid),
    .o_mul_a_vec_q           (mul_a_vec),
    .o_mul_b_vec_q           (mul_b_vec),
    .i_mul_valid             (mul_out_valid[0]),
    .i_mul_prod_vec          (mul_prod_vec),
    .o_row_blk_valid_q       (o_row_blk_valid_q),
    .o_row_blk_data_q        (o_row_blk_data_q),
    .o_row_blk_row_q         (o_row_blk_row_q),
    .o_row_blk_word_q        (o_row_blk_word_q),
    .o_row_blk_half_q        (o_row_blk_half_q),
    .o_row_blk_rmw_q         (o_row_blk_rmw_q),
    .o_row_blk_op_last_q     (o_row_blk_op_last_q),
    .o_direct_valid_q        (o_direct_valid_q),
    .o_direct_data_q         (o_direct_data_q),
    .o_direct_last_q         (o_direct_last_q),
    .o_deq_busy_q            (o_deq_busy_q),
    .o_deq_drain_busy_q      (o_deq_drain_busy_q),
    .o_deq_err_q             (o_deq_err_q)
  );

  genvar lane_idx;
  generate
    for (lane_idx = 0; lane_idx < 4; lane_idx++) begin : gen_mul_p2
      airtllm_fp32_mul_p2 u_mul_p2 (
        .i_clk          (i_clk),
        .i_op_valid     (mul_valid),
        .i_op_a         (mul_a_vec[lane_idx * 32 +: 32]),
        .i_op_b         (mul_b_vec[lane_idx * 32 +: 32]),
        .o_prod_valid_q (mul_out_valid[lane_idx]),
        .o_prod_fp32_q  (mul_prod_vec[lane_idx * 32 +: 32])
      );
    end
  endgenerate
endmodule
