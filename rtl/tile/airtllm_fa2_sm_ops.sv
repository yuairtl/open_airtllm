// Pure wiring F-Compact 1-lane FP32 arithmetic bank for FA-2 Softmax (1x add_p3 + 1x mul_p2).
// RTL_STRUCTURE: wiring
// RTL_CHILD_INSTANCE_SITES: 2
module airtllm_fa2_sm_ops (
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic        i_clk,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic        i_add_valid,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic [31:0] i_add_a,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic [31:0] i_add_b,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  output logic [31:0] o_add_sum_q,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic        i_mul_valid,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic [31:0] i_mul_a,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic [31:0] i_mul_b,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  output logic [31:0] o_mul_prod_q
);
  /* verilator lint_off UNUSEDSIGNAL */
  logic add_vld_unused_q;
  logic mul_vld_unused_q;
  /* verilator lint_on UNUSEDSIGNAL */

  airtllm_fp32_add_p3 u_add_l (
    .i_clk         (i_clk),
    .i_op_valid    (i_add_valid),
    .i_op_a        (i_add_a),
    .i_op_b        (i_add_b),
    .o_sum_valid_q (add_vld_unused_q),
    .o_sum_fp32_q  (o_add_sum_q)
  );

  airtllm_fp32_mul_p2 u_mul_l (
    .i_clk          (i_clk),
    .i_op_valid     (i_mul_valid),
    .i_op_a         (i_mul_a),
    .i_op_b         (i_mul_b),
    .o_prod_valid_q (mul_vld_unused_q),
    .o_prod_fp32_q  (o_mul_prod_q)
  );
endmodule
