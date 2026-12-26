// 4-head (2 dual-head pairs = 16 DSP48E2, 32 MACs/cyc) wiring bank for FA-2 QK and PV.
// RTL_STRUCTURE: wiring
// RTL_CHILD_INSTANCE_SITES: 2
module airtllm_fa2_da_mac_quad #(
  parameter bit OP_A_UNSIGNED = 1'b0
) (
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic               i_clk,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic               i_mac_valid,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic [63:0]        i_a_h0,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic [63:0]        i_a_h1,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic [63:0]        i_a_h2,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic [63:0]        i_a_h3,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic [71:0]        i_b_s9,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic [71:0]        i_b_s9_hi,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  output logic               o_mac_valid_q,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  output logic signed [20:0] o_dot_h0_q,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  output logic signed [20:0] o_dot_h1_q,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  output logic signed [20:0] o_dot_h2_q,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  output logic signed [20:0] o_dot_h3_q
);
  /* verilator lint_off UNUSEDSIGNAL */
  logic pair_hi_valid_unused_q;
  /* verilator lint_on UNUSEDSIGNAL */

  airtllm_fa2_da_mac_pair #(
    .OP_A_UNSIGNED (OP_A_UNSIGNED)
  ) u_pair_lo (
    .i_clk         (i_clk),
    .i_mac_valid   (i_mac_valid),
    .i_a_h0        (i_a_h0),
    .i_a_h1        (i_a_h1),
    .i_b_s9        (i_b_s9),
    .o_mac_valid_q (o_mac_valid_q),
    .o_dot_h0_q (o_dot_h0_q),
    .o_dot_h1_q (o_dot_h1_q)
  );

  airtllm_fa2_da_mac_pair #(
    .OP_A_UNSIGNED (OP_A_UNSIGNED)
  ) u_pair_hi (
    .i_clk         (i_clk),
    .i_mac_valid   (i_mac_valid),
    .i_a_h0        (i_a_h2),
    .i_a_h1        (i_a_h3),
    .i_b_s9        (i_b_s9_hi),
    .o_mac_valid_q (pair_hi_valid_unused_q),
    .o_dot_h0_q (o_dot_h2_q),
    .o_dot_h1_q (o_dot_h3_q)
  );
endmodule
