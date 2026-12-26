// Wiring-only MoE Scatter-Add FP32 4-lane MAC bank (4x mul_p2 = 8 DSP, 4x add_p8).
// RTL_STRUCTURE: wiring
// RTL_CHILD_INSTANCE_SITES: 8
module airtllm_moe_scat_ops (
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic         i_clk,
  // 4-lane weight multiply: weighted = exp_out * top4_w (2c, 8 DSP48E2)
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic         i_mul_valid,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic [127:0] i_exp_vec,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic [31:0]  i_wgt_fp32,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  output logic         o_mul_valid_q,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  output logic [127:0] o_wgt_vec_q,
  // 4-lane scatter-add accumulate: acc_new = acc_old + weighted (8c, add_p8)
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic         i_add_valid,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic [127:0] i_acc_old,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic [127:0] i_wgt_in,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  output logic         o_add_valid_q,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  output logic [127:0] o_acc_new_q
);
  /* verilator lint_off UNUSEDSIGNAL */
  logic [2:0] mul_valid_hi_q;
  logic [2:0] add_valid_hi_q;
  /* verilator lint_on UNUSEDSIGNAL */

  airtllm_fp32_mul_p2 u_mul_a (
    .i_clk          (i_clk),
    .i_op_valid     (i_mul_valid),
    .i_op_a         (i_exp_vec[31:0]),
    .i_op_b         (i_wgt_fp32),
    .o_prod_valid_q (o_mul_valid_q),
    .o_prod_fp32_q  (o_wgt_vec_q[31:0])
  );

  airtllm_fp32_mul_p2 u_mul_b (
    .i_clk          (i_clk),
    .i_op_valid     (i_mul_valid),
    .i_op_a         (i_exp_vec[63:32]),
    .i_op_b         (i_wgt_fp32),
    .o_prod_valid_q (mul_valid_hi_q[0]),
    .o_prod_fp32_q  (o_wgt_vec_q[63:32])
  );

  airtllm_fp32_mul_p2 u_mul_c (
    .i_clk          (i_clk),
    .i_op_valid     (i_mul_valid),
    .i_op_a         (i_exp_vec[95:64]),
    .i_op_b         (i_wgt_fp32),
    .o_prod_valid_q (mul_valid_hi_q[1]),
    .o_prod_fp32_q  (o_wgt_vec_q[95:64])
  );

  airtllm_fp32_mul_p2 u_mul_d (
    .i_clk          (i_clk),
    .i_op_valid     (i_mul_valid),
    .i_op_a         (i_exp_vec[127:96]),
    .i_op_b         (i_wgt_fp32),
    .o_prod_valid_q (mul_valid_hi_q[2]),
    .o_prod_fp32_q  (o_wgt_vec_q[127:96])
  );

  airtllm_fp32_add_p8 u_add_a (
    .i_clk         (i_clk),
    .i_op_valid    (i_add_valid),
    .i_op_a        (i_acc_old[31:0]),
    .i_op_b        (i_wgt_in[31:0]),
    .o_sum_valid_q (o_add_valid_q),
    .o_sum_fp32_q  (o_acc_new_q[31:0])
  );

  airtllm_fp32_add_p8 u_add_b (
    .i_clk         (i_clk),
    .i_op_valid    (i_add_valid),
    .i_op_a        (i_acc_old[63:32]),
    .i_op_b        (i_wgt_in[63:32]),
    .o_sum_valid_q (add_valid_hi_q[0]),
    .o_sum_fp32_q  (o_acc_new_q[63:32])
  );

  airtllm_fp32_add_p8 u_add_c (
    .i_clk         (i_clk),
    .i_op_valid    (i_add_valid),
    .i_op_a        (i_acc_old[95:64]),
    .i_op_b        (i_wgt_in[95:64]),
    .o_sum_valid_q (add_valid_hi_q[1]),
    .o_sum_fp32_q  (o_acc_new_q[95:64])
  );

  airtllm_fp32_add_p8 u_add_d (
    .i_clk         (i_clk),
    .i_op_valid    (i_add_valid),
    .i_op_a        (i_acc_old[127:96]),
    .i_op_b        (i_wgt_in[127:96]),
    .o_sum_valid_q (add_valid_hi_q[2]),
    .o_sum_fp32_q  (o_acc_new_q[127:96])
  );
endmodule
