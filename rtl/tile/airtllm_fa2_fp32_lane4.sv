// 4-lane FP32 adder (8c) and multiplier (2c) wiring bank shared by FA-2 QK dot and PV accumulator.
// RTL_STRUCTURE: wiring
// RTL_CHILD_INSTANCE_SITES: 8
module airtllm_fa2_fp32_lane4 (
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic        i_clk,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic        i_add_valid,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic [31:0] i_add_a_h0,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic [31:0] i_add_a_h1,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic [31:0] i_add_a_h2,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic [31:0] i_add_a_h3,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic [31:0] i_add_b_h0,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic [31:0] i_add_b_h1,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic [31:0] i_add_b_h2,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic [31:0] i_add_b_h3,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  output logic        o_add_valid_q,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  output logic [31:0] o_add_sum_h0_q,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  output logic [31:0] o_add_sum_h1_q,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  output logic [31:0] o_add_sum_h2_q,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  output logic [31:0] o_add_sum_h3_q,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic        i_mul_valid,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic [31:0] i_mul_a_h0,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic [31:0] i_mul_a_h1,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic [31:0] i_mul_a_h2,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic [31:0] i_mul_a_h3,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic [31:0] i_mul_b_h0,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic [31:0] i_mul_b_h1,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic [31:0] i_mul_b_h2,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic [31:0] i_mul_b_h3,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  output logic        o_mul_valid_q,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  output logic [31:0] o_mul_prod_h0_q,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  output logic [31:0] o_mul_prod_h1_q,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  output logic [31:0] o_mul_prod_h2_q,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  output logic [31:0] o_mul_prod_h3_q
);
  /* verilator lint_off UNUSEDSIGNAL */
  logic add_vld_h1_unused_q;
  logic add_vld_h2_unused_q;
  logic add_vld_h3_unused_q;
  logic mul_vld_h1_unused_q;
  logic mul_vld_h2_unused_q;
  logic mul_vld_h3_unused_q;
  /* verilator lint_on UNUSEDSIGNAL */

  airtllm_fp32_add_p8 u_add_h0 (
    .i_clk         (i_clk),
    .i_op_valid    (i_add_valid),
    .i_op_a        (i_add_a_h0),
    .i_op_b        (i_add_b_h0),
    .o_sum_valid_q (o_add_valid_q),
    .o_sum_fp32_q  (o_add_sum_h0_q)
  );

  airtllm_fp32_add_p8 u_add_h1 (
    .i_clk         (i_clk),
    .i_op_valid    (i_add_valid),
    .i_op_a        (i_add_a_h1),
    .i_op_b        (i_add_b_h1),
    .o_sum_valid_q (add_vld_h1_unused_q),
    .o_sum_fp32_q  (o_add_sum_h1_q)
  );

  airtllm_fp32_add_p8 u_add_h2 (
    .i_clk         (i_clk),
    .i_op_valid    (i_add_valid),
    .i_op_a        (i_add_a_h2),
    .i_op_b        (i_add_b_h2),
    .o_sum_valid_q (add_vld_h2_unused_q),
    .o_sum_fp32_q  (o_add_sum_h2_q)
  );

  airtllm_fp32_add_p8 u_add_h3 (
    .i_clk         (i_clk),
    .i_op_valid    (i_add_valid),
    .i_op_a        (i_add_a_h3),
    .i_op_b        (i_add_b_h3),
    .o_sum_valid_q (add_vld_h3_unused_q),
    .o_sum_fp32_q  (o_add_sum_h3_q)
  );

  airtllm_fp32_mul_p2 u_mul_h0 (
    .i_clk          (i_clk),
    .i_op_valid     (i_mul_valid),
    .i_op_a         (i_mul_a_h0),
    .i_op_b         (i_mul_b_h0),
    .o_prod_valid_q (o_mul_valid_q),
    .o_prod_fp32_q  (o_mul_prod_h0_q)
  );

  airtllm_fp32_mul_p2 u_mul_h1 (
    .i_clk          (i_clk),
    .i_op_valid     (i_mul_valid),
    .i_op_a         (i_mul_a_h1),
    .i_op_b         (i_mul_b_h1),
    .o_prod_valid_q (mul_vld_h1_unused_q),
    .o_prod_fp32_q  (o_mul_prod_h1_q)
  );

  airtllm_fp32_mul_p2 u_mul_h2 (
    .i_clk          (i_clk),
    .i_op_valid     (i_mul_valid),
    .i_op_a         (i_mul_a_h2),
    .i_op_b         (i_mul_b_h2),
    .o_prod_valid_q (mul_vld_h2_unused_q),
    .o_prod_fp32_q  (o_mul_prod_h2_q)
  );

  airtllm_fp32_mul_p2 u_mul_h3 (
    .i_clk          (i_clk),
    .i_op_valid     (i_mul_valid),
    .i_op_a         (i_mul_a_h3),
    .i_op_b         (i_mul_b_h3),
    .o_prod_valid_q (mul_vld_h3_unused_q),
    .o_prod_fp32_q  (o_mul_prod_h3_q)
  );
endmodule
