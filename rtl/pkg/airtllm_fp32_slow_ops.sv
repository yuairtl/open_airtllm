// Wiring-only FP32 operator bank for slow math stage (1 add_p8, 3 mul_p2).
// RTL_STRUCTURE: wiring
// RTL_CHILD_INSTANCE_SITES: 4
module airtllm_fp32_slow_ops (
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic        i_clk,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic        i_denom_valid,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic [31:0] i_exp2_val,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  output logic [31:0] o_denom_sum_q,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic        i_rcp_valid,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic [31:0] i_rsqrt_val,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  output logic [31:0] o_rcp_raw_q,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic        i_gs_valid,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic [31:0] i_gate_val,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic [31:0] i_sig_val,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  output logic [31:0] o_gs_prod_q,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic        i_out_valid,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic [31:0] i_up_val,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  output logic [31:0] o_silu_prod_q
);
  /* verilator lint_off UNUSEDSIGNAL */
  logic denom_valid_unused_q;
  logic rcp_valid_unused_q;
  logic gs_valid_unused_q;
  logic out_valid_unused_q;
  /* verilator lint_on UNUSEDSIGNAL */

  airtllm_fp32_add_p8 u_add_denom (
    .i_clk         (i_clk),
    .i_op_valid    (i_denom_valid),
    .i_op_a        (airtllm_pkg::FP32_ONE),
    .i_op_b        (i_exp2_val),
    .o_sum_valid_q (denom_valid_unused_q),
    .o_sum_fp32_q  (o_denom_sum_q)
  );

  airtllm_fp32_mul_p2 u_mul_rcp_sq (
    .i_clk          (i_clk),
    .i_op_valid     (i_rcp_valid),
    .i_op_a         (i_rsqrt_val),
    .i_op_b         (i_rsqrt_val),
    .o_prod_valid_q (rcp_valid_unused_q),
    .o_prod_fp32_q  (o_rcp_raw_q)
  );

  airtllm_fp32_mul_p2 u_mul_gate_sig (
    .i_clk          (i_clk),
    .i_op_valid     (i_gs_valid),
    .i_op_a         (i_gate_val),
    .i_op_b         (i_sig_val),
    .o_prod_valid_q (gs_valid_unused_q),
    .o_prod_fp32_q  (o_gs_prod_q)
  );

  airtllm_fp32_mul_p2 u_mul_silu_up (
    .i_clk          (i_clk),
    .i_op_valid     (i_out_valid),
    .i_op_a         (o_gs_prod_q),
    .i_op_b         (i_up_val),
    .o_prod_valid_q (out_valid_unused_q),
    .o_prod_fp32_q  (o_silu_prod_q)
  );
endmodule
