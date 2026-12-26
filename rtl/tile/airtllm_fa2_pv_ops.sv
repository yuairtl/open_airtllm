// Pure wiring F-Compact 16-DSP (1x da_mac_quad) + 4-lane FP32 (1x lane4) bank for PV Acc.
// RTL_STRUCTURE: wiring
// RTL_CHILD_INSTANCE_SITES: 2
module airtllm_fa2_pv_ops (
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic               i_clk,
  // Single 16-DSP DA MAC quad (32 MACs/cyc, unsigned P_bfp8 x signed V_bfp9)
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic               i_mac_valid,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic [63:0]        i_mac_a_h0,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic [63:0]        i_mac_a_h1,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic [63:0]        i_mac_a_h2,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic [63:0]        i_mac_a_h3,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic [71:0]        i_mac_b0,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic [71:0]        i_mac_b1,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  output logic               o_mac_valid_q,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  output logic signed [20:0] o_dot_h0_q,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  output logic signed [20:0] o_dot_h1_q,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  output logic signed [20:0] o_dot_h2_q,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  output logic signed [20:0] o_dot_h3_q,
  // 4-lane FP32 adder bank (1x airtllm_fa2_fp32_lane4: 4x add_p8 + 4x mul_p2 = 16 DSPs)
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic               i_add_valid,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic [31:0]        i_add_a0,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic [31:0]        i_add_a1,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic [31:0]        i_add_a2,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic [31:0]        i_add_a3,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic [31:0]        i_add_b0,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic [31:0]        i_add_b1,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic [31:0]        i_add_b2,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic [31:0]        i_add_b3,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  output logic [31:0]        o_add_sum0_q,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  output logic [31:0]        o_add_sum1_q,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  output logic [31:0]        o_add_sum2_q,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  output logic [31:0]        o_add_sum3_q,
  // 4-lane FP32 multiplier bank
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic               i_mul_valid,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic [31:0]        i_mul_a0,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic [31:0]        i_mul_a1,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic [31:0]        i_mul_a2,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic [31:0]        i_mul_a3,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic [31:0]        i_mul_b0,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic [31:0]        i_mul_b1,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic [31:0]        i_mul_b2,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic [31:0]        i_mul_b3,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  output logic [31:0]        o_mul_prod0_q,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  output logic [31:0]        o_mul_prod1_q,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  output logic [31:0]        o_mul_prod2_q,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  output logic [31:0]        o_mul_prod3_q
);
  /* verilator lint_off UNUSEDSIGNAL */
  logic add_vld_unused_q;
  logic mul_vld_unused_q;
  /* verilator lint_on UNUSEDSIGNAL */

  airtllm_fa2_da_mac_quad #(
    .OP_A_UNSIGNED (1'b1)
  ) u_mac_quad (
    .i_clk         (i_clk),
    .i_mac_valid   (i_mac_valid),
    .i_a_h0        (i_mac_a_h0),
    .i_a_h1        (i_mac_a_h1),
    .i_a_h2        (i_mac_a_h2),
    .i_a_h3        (i_mac_a_h3),
    .i_b_s9        (i_mac_b0),
    .i_b_s9_hi     (i_mac_b1),
    .o_mac_valid_q (o_mac_valid_q),
    .o_dot_h0_q    (o_dot_h0_q),
    .o_dot_h1_q    (o_dot_h1_q),
    .o_dot_h2_q    (o_dot_h2_q),
    .o_dot_h3_q    (o_dot_h3_q)
  );

  airtllm_fa2_fp32_lane4 u_fp32_lane4 (
    .i_clk           (i_clk),
    .i_add_valid     (i_add_valid),
    .i_add_a_h0      (i_add_a0),
    .i_add_a_h1      (i_add_a1),
    .i_add_a_h2      (i_add_a2),
    .i_add_a_h3      (i_add_a3),
    .i_add_b_h0      (i_add_b0),
    .i_add_b_h1      (i_add_b1),
    .i_add_b_h2      (i_add_b2),
    .i_add_b_h3      (i_add_b3),
    .o_add_valid_q   (add_vld_unused_q),
    .o_add_sum_h0_q  (o_add_sum0_q),
    .o_add_sum_h1_q  (o_add_sum1_q),
    .o_add_sum_h2_q  (o_add_sum2_q),
    .o_add_sum_h3_q  (o_add_sum3_q),
    .i_mul_valid     (i_mul_valid),
    .i_mul_a_h0      (i_mul_a0),
    .i_mul_a_h1      (i_mul_a1),
    .i_mul_a_h2      (i_mul_a2),
    .i_mul_a_h3      (i_mul_a3),
    .i_mul_b_h0      (i_mul_b0),
    .i_mul_b_h1      (i_mul_b1),
    .i_mul_b_h2      (i_mul_b2),
    .i_mul_b_h3      (i_mul_b3),
    .o_mul_valid_q   (mul_vld_unused_q),
    .o_mul_prod_h0_q (o_mul_prod0_q),
    .o_mul_prod_h1_q (o_mul_prod1_q),
    .o_mul_prod_h2_q (o_mul_prod2_q),
    .o_mul_prod_h3_q (o_mul_prod3_q)
  );
endmodule
