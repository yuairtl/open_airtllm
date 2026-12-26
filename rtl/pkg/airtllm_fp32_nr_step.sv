// Wiring-only single 14-cycle reset-free Newton-Raphson rsqrt iteration container.
// RTL_STRUCTURE: wiring
// RTL_CHILD_INSTANCE_SITES: 2
module airtllm_fp32_nr_step (
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic        i_clk,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic        i_nr_valid,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic [31:0] i_y_in,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic [31:0] i_half_x_in,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  output logic        o_nr_valid_q,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  output logic [31:0] o_y_out_q,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  output logic [31:0] o_half_x_out_q
);
  logic [31:0] half_x_dly2_q;
  logic [31:0] y_dly12_q;
  logic [31:0] hxyy_fp32_q;
  logic [31:0] neg_hxyy_fp32;

  airtllm_fp32_nr_step_core u_nr_core (
    .i_clk           (i_clk),
    .i_y_in          (i_y_in),
    .i_half_x_in     (i_half_x_in),
    .i_hxyy_fp32     (hxyy_fp32_q),
    .o_half_x_dly2_q (half_x_dly2_q),
    .o_y_dly12_q     (y_dly12_q),
    .o_half_x_out_q  (o_half_x_out_q),
    .o_neg_hxyy      (neg_hxyy_fp32)
  );

  airtllm_fp32_nr_step_ops u_nr_ops (
    .i_clk         (i_clk),
    .i_nr_valid    (i_nr_valid),
    .i_y_in        (i_y_in),
    .i_half_x_dly2 (half_x_dly2_q),
    .i_y_dly12     (y_dly12_q),
    .i_neg_hxyy    (neg_hxyy_fp32),
    .o_hxyy_q      (hxyy_fp32_q),
    .o_nr_valid_q  (o_nr_valid_q),
    .o_y_out_q     (o_y_out_q)
  );
endmodule
