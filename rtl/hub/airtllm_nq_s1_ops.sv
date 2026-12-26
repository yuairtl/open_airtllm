// Wiring-only Stage-1 FP32 operator bank (4x res add_p8, 4x sq mul_p2, 5x pos_add_p2).
// RTL_STRUCTURE: wiring
// RTL_CHILD_INSTANCE_SITES: 13
module airtllm_nq_s1_ops (
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic         i_clk,
  // 4-lane residual FP32 add (8-cycle latency, add_p8)
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic         i_res_valid,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic [127:0] i_res_a,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic [127:0] i_res_b,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  output logic         o_res_valid_q,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  output logic [127:0] o_res_sum_q,
  // 4-lane square FP32 mul (2-cycle latency)
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic         i_sq_valid,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic [127:0] i_sq_h,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  output logic         o_sq_valid_q,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  output logic [127:0] o_sq_prod_q,
  // 4-lane 8-way interleaved non-negative FP32 accumulator (2-cycle latency, II=1)
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic         i_acc_valid,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic [127:0] i_acc_prev,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic [127:0] i_acc_sq,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  output logic         o_acc_valid_q,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  output logic [127:0] o_acc_sum_q,
  // Shared time-multiplexed binary tree adder for exact ((a0+a1)+(a2+a3)) + ((a4+a5)+(a6+a7))
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic         i_tree_valid,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic [31:0]  i_tree_a,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic [31:0]  i_tree_b,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  output logic         o_tree_valid_q,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  output logic [31:0]  o_tree_sum_q
);
  /* verilator lint_off UNUSEDSIGNAL */
  logic res_valid_b_q;
  logic res_valid_c_q;
  logic res_valid_d_q;
  logic sq_valid_b_q;
  logic sq_valid_c_q;
  logic sq_valid_d_q;
  logic acc_valid_b_q;
  logic acc_valid_c_q;
  logic acc_valid_d_q;
  /* verilator lint_on UNUSEDSIGNAL */

  // 4-lane residual FP32 adders (8-cycle add_p8).
  airtllm_fp32_add_p8 u_res_add_a (
    .i_clk         (i_clk),
    .i_op_valid    (i_res_valid),
    .i_op_a        (i_res_a[31:0]),
    .i_op_b        (i_res_b[31:0]),
    .o_sum_valid_q (o_res_valid_q),
    .o_sum_fp32_q  (o_res_sum_q[31:0])
  );

  airtllm_fp32_add_p8 u_res_add_b (
    .i_clk         (i_clk),
    .i_op_valid    (i_res_valid),
    .i_op_a        (i_res_a[63:32]),
    .i_op_b        (i_res_b[63:32]),
    .o_sum_valid_q (res_valid_b_q),
    .o_sum_fp32_q  (o_res_sum_q[63:32])
  );

  airtllm_fp32_add_p8 u_res_add_c (
    .i_clk         (i_clk),
    .i_op_valid    (i_res_valid),
    .i_op_a        (i_res_a[95:64]),
    .i_op_b        (i_res_b[95:64]),
    .o_sum_valid_q (res_valid_c_q),
    .o_sum_fp32_q  (o_res_sum_q[95:64])
  );

  airtllm_fp32_add_p8 u_res_add_d (
    .i_clk         (i_clk),
    .i_op_valid    (i_res_valid),
    .i_op_a        (i_res_a[127:96]),
    .i_op_b        (i_res_b[127:96]),
    .o_sum_valid_q (res_valid_d_q),
    .o_sum_fp32_q  (o_res_sum_q[127:96])
  );

  // 4-lane square multipliers.
  airtllm_fp32_mul_p2 u_sq_mul_a (
    .i_clk          (i_clk),
    .i_op_valid     (i_sq_valid),
    .i_op_a         (i_sq_h[31:0]),
    .i_op_b         (i_sq_h[31:0]),
    .o_prod_valid_q (o_sq_valid_q),
    .o_prod_fp32_q  (o_sq_prod_q[31:0])
  );

  airtllm_fp32_mul_p2 u_sq_mul_b (
    .i_clk          (i_clk),
    .i_op_valid     (i_sq_valid),
    .i_op_a         (i_sq_h[63:32]),
    .i_op_b         (i_sq_h[63:32]),
    .o_prod_valid_q (sq_valid_b_q),
    .o_prod_fp32_q  (o_sq_prod_q[63:32])
  );

  airtllm_fp32_mul_p2 u_sq_mul_c (
    .i_clk          (i_clk),
    .i_op_valid     (i_sq_valid),
    .i_op_a         (i_sq_h[95:64]),
    .i_op_b         (i_sq_h[95:64]),
    .o_prod_valid_q (sq_valid_c_q),
    .o_prod_fp32_q  (o_sq_prod_q[95:64])
  );

  airtllm_fp32_mul_p2 u_sq_mul_d (
    .i_clk          (i_clk),
    .i_op_valid     (i_sq_valid),
    .i_op_a         (i_sq_h[127:96]),
    .i_op_b         (i_sq_h[127:96]),
    .o_prod_valid_q (sq_valid_d_q),
    .o_prod_fp32_q  (o_sq_prod_q[127:96])
  );

  // 4-lane 8-way interleaved non-negative SoS accumulators (2-cycle II=1 feedback).
  airtllm_nq_pos_add_p2 u_acc_add_a (
    .i_clk         (i_clk),
    .i_op_valid    (i_acc_valid),
    .i_op_a        (i_acc_prev[31:0]),
    .i_op_b        (i_acc_sq[31:0]),
    .o_sum_valid_q (o_acc_valid_q),
    .o_sum_fp32_q  (o_acc_sum_q[31:0])
  );

  airtllm_nq_pos_add_p2 u_acc_add_b (
    .i_clk         (i_clk),
    .i_op_valid    (i_acc_valid),
    .i_op_a        (i_acc_prev[63:32]),
    .i_op_b        (i_acc_sq[63:32]),
    .o_sum_valid_q (acc_valid_b_q),
    .o_sum_fp32_q  (o_acc_sum_q[63:32])
  );

  airtllm_nq_pos_add_p2 u_acc_add_c (
    .i_clk         (i_clk),
    .i_op_valid    (i_acc_valid),
    .i_op_a        (i_acc_prev[95:64]),
    .i_op_b        (i_acc_sq[95:64]),
    .o_sum_valid_q (acc_valid_c_q),
    .o_sum_fp32_q  (o_acc_sum_q[95:64])
  );

  airtllm_nq_pos_add_p2 u_acc_add_d (
    .i_clk         (i_clk),
    .i_op_valid    (i_acc_valid),
    .i_op_a        (i_acc_prev[127:96]),
    .i_op_b        (i_acc_sq[127:96]),
    .o_sum_valid_q (acc_valid_d_q),
    .o_sum_fp32_q  (o_acc_sum_q[127:96])
  );

  // Single time-shared binary tree adder for exact ((a0+a1)+(a2+a3)) + ((a4+a5)+(a6+a7)).
  airtllm_nq_pos_add_p2 u_tree_add (
    .i_clk         (i_clk),
    .i_op_valid    (i_tree_valid),
    .i_op_a        (i_tree_a),
    .i_op_b        (i_tree_b),
    .o_sum_valid_q (o_tree_valid_q),
    .o_sum_fp32_q  (o_tree_sum_q)
  );
endmodule
