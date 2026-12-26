// Pure wiring wrapper housing 8 parallel FP32 adders for 256-bit row-buffer RMW accumulation.
// RTL_STRUCTURE: wiring
// RTL_CHILD_INSTANCE_SITES: 8
module airtllm_pf_rmw_add8 (
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic         i_clk,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic         i_op_valid,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic [255:0] i_op_a_vec,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic [255:0] i_op_b_vec,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  output logic [255:0] o_sum_vec_q
);
  /* verilator lint_off UNUSEDSIGNAL */
  logic [7:0] unused_sum_valid;
  /* verilator lint_on UNUSEDSIGNAL */

  airtllm_fp32_add_p8 u_rmw_add_lane_a (
    .i_clk         (i_clk),
    .i_op_valid    (i_op_valid),
    .i_op_a        (i_op_a_vec[31:0]),
    .i_op_b        (i_op_b_vec[31:0]),
    .o_sum_valid_q (unused_sum_valid[0]),
    .o_sum_fp32_q  (o_sum_vec_q[31:0])
  );

  airtllm_fp32_add_p8 u_rmw_add_lane_b (
    .i_clk         (i_clk),
    .i_op_valid    (i_op_valid),
    .i_op_a        (i_op_a_vec[63:32]),
    .i_op_b        (i_op_b_vec[63:32]),
    .o_sum_valid_q (unused_sum_valid[1]),
    .o_sum_fp32_q  (o_sum_vec_q[63:32])
  );

  airtllm_fp32_add_p8 u_rmw_add_lane_c (
    .i_clk         (i_clk),
    .i_op_valid    (i_op_valid),
    .i_op_a        (i_op_a_vec[95:64]),
    .i_op_b        (i_op_b_vec[95:64]),
    .o_sum_valid_q (unused_sum_valid[2]),
    .o_sum_fp32_q  (o_sum_vec_q[95:64])
  );

  airtllm_fp32_add_p8 u_rmw_add_lane_d (
    .i_clk         (i_clk),
    .i_op_valid    (i_op_valid),
    .i_op_a        (i_op_a_vec[127:96]),
    .i_op_b        (i_op_b_vec[127:96]),
    .o_sum_valid_q (unused_sum_valid[3]),
    .o_sum_fp32_q  (o_sum_vec_q[127:96])
  );

  airtllm_fp32_add_p8 u_rmw_add_lane_e (
    .i_clk         (i_clk),
    .i_op_valid    (i_op_valid),
    .i_op_a        (i_op_a_vec[159:128]),
    .i_op_b        (i_op_b_vec[159:128]),
    .o_sum_valid_q (unused_sum_valid[4]),
    .o_sum_fp32_q  (o_sum_vec_q[159:128])
  );

  airtllm_fp32_add_p8 u_rmw_add_lane_f (
    .i_clk         (i_clk),
    .i_op_valid    (i_op_valid),
    .i_op_a        (i_op_a_vec[191:160]),
    .i_op_b        (i_op_b_vec[191:160]),
    .o_sum_valid_q (unused_sum_valid[5]),
    .o_sum_fp32_q  (o_sum_vec_q[191:160])
  );

  airtllm_fp32_add_p8 u_rmw_add_lane_g (
    .i_clk         (i_clk),
    .i_op_valid    (i_op_valid),
    .i_op_a        (i_op_a_vec[223:192]),
    .i_op_b        (i_op_b_vec[223:192]),
    .o_sum_valid_q (unused_sum_valid[6]),
    .o_sum_fp32_q  (o_sum_vec_q[223:192])
  );

  airtllm_fp32_add_p8 u_rmw_add_lane_h (
    .i_clk         (i_clk),
    .i_op_valid    (i_op_valid),
    .i_op_a        (i_op_a_vec[255:224]),
    .i_op_b        (i_op_b_vec[255:224]),
    .o_sum_valid_q (unused_sum_valid[7]),
    .o_sum_fp32_q  (o_sum_vec_q[255:224])
  );
endmodule
