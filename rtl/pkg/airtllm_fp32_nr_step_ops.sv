// Wiring-only operator bank for one 14-cycle Newton-Raphson rsqrt iteration (3 mul + 1 add_p8).
// RTL_STRUCTURE: wiring
// RTL_CHILD_INSTANCE_SITES: 4
module airtllm_fp32_nr_step_ops (
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic        i_clk,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic        i_nr_valid,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic [31:0] i_y_in,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic [31:0] i_half_x_dly2,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic [31:0] i_y_dly12,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic [31:0] i_neg_hxyy,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  output logic [31:0] o_hxyy_q,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  output logic        o_nr_valid_q,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  output logic [31:0] o_y_out_q
);
  logic        yy_valid_q;
  logic [31:0] yy_fp32_q;
  logic        hxyy_valid_q;
  logic        diff_valid_q;
  logic [31:0] diff_fp32_q;

  airtllm_fp32_mul_p2 u_mul_yy (
    .i_clk          (i_clk),
    .i_op_valid     (i_nr_valid),
    .i_op_a         (i_y_in),
    .i_op_b         (i_y_in),
    .o_prod_valid_q (yy_valid_q),
    .o_prod_fp32_q  (yy_fp32_q)
  );

  airtllm_fp32_mul_p2 u_mul_hxyy (
    .i_clk          (i_clk),
    .i_op_valid     (yy_valid_q),
    .i_op_a         (i_half_x_dly2),
    .i_op_b         (yy_fp32_q),
    .o_prod_valid_q (hxyy_valid_q),
    .o_prod_fp32_q  (o_hxyy_q)
  );

  airtllm_fp32_add_p8 u_add_diff (
    .i_clk         (i_clk),
    .i_op_valid    (hxyy_valid_q),
    .i_op_a        (airtllm_pkg::FP32_THREE_HALVES),
    .i_op_b        (i_neg_hxyy),
    .o_sum_valid_q (diff_valid_q),
    .o_sum_fp32_q  (diff_fp32_q)
  );

  airtllm_fp32_mul_p2 u_mul_ynext (
    .i_clk          (i_clk),
    .i_op_valid     (diff_valid_q),
    .i_op_a         (i_y_dly12),
    .i_op_b         (diff_fp32_q),
    .o_prod_valid_q (o_nr_valid_q),
    .o_prod_fp32_q  (o_y_out_q)
  );
endmodule
