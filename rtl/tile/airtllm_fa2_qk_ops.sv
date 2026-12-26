// Pure-wiring F-Compact 1x QK ops: 1x da_mac_quad (16 DSP) + 4x add_p8 (8 DSP) + 1x mul_p2 (2 DSP).
// RTL_STRUCTURE: wiring
// RTL_CHILD_INSTANCE_SITES: 6
module airtllm_fa2_qk_ops (
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic               i_clk,
  // 16-DSP single-quad BFP8xBFP9 MAC inputs (all driven by registered _q outputs)
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic               i_mac_valid,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic [63:0]        i_mac_q0,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic [63:0]        i_mac_q1,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic [63:0]        i_mac_q2,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic [63:0]        i_mac_q3,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic [71:0]        i_mac_k_lo,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic [71:0]        i_mac_k_hi,
  // 4x signed 21-bit dot-product outputs (7-cycle fixed latency)
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  output logic               o_mac_valid_q,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  output logic signed [20:0] o_dot_0_q,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  output logic signed [20:0] o_dot_1_q,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  output logic signed [20:0] o_dot_2_q,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  output logic signed [20:0] o_dot_3_q,
  // 4-lane FP32 adder inputs & outputs (8-cycle fixed latency)
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic               i_add_valid,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic [31:0]        i_add_a_l0,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic [31:0]        i_add_a_l1,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic [31:0]        i_add_a_l2,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic [31:0]        i_add_a_l3,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic [31:0]        i_add_b_l0,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic [31:0]        i_add_b_l1,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic [31:0]        i_add_b_l2,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic [31:0]        i_add_b_l3,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  output logic               o_add_valid_q,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  output logic [31:0]        o_add_sum_l0_q,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  output logic [31:0]        o_add_sum_l1_q,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  output logic [31:0]        o_add_sum_l2_q,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  output logic [31:0]        o_add_sum_l3_q,
  // Single shared FP32 multiplier (* 1/sqrt(D), 2-cycle fixed latency, 4c serialized/slot)
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic               i_mul_valid,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic [31:0]        i_mul_a,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic [31:0]        i_mul_b,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  output logic               o_mul_valid_q,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  output logic [31:0]        o_mul_prod_q
);
  /* verilator lint_off UNUSEDSIGNAL */
  logic add_vld_l1_unused_q;
  logic add_vld_l2_unused_q;
  logic add_vld_l3_unused_q;
  /* verilator lint_on UNUSEDSIGNAL */

  airtllm_fa2_da_mac_quad #(
    .OP_A_UNSIGNED (1'b0)
  ) u_mac_a (
    .i_clk        (i_clk),
    .i_mac_valid  (i_mac_valid),
    .i_a_h0       (i_mac_q0),
    .i_a_h1       (i_mac_q1),
    .i_a_h2       (i_mac_q2),
    .i_a_h3       (i_mac_q3),
    .i_b_s9       (i_mac_k_lo),
    .i_b_s9_hi    (i_mac_k_hi),
    .o_mac_valid_q(o_mac_valid_q),
    .o_dot_h0_q   (o_dot_0_q),
    .o_dot_h1_q   (o_dot_1_q),
    .o_dot_h2_q   (o_dot_2_q),
    .o_dot_h3_q   (o_dot_3_q)
  );

  airtllm_fp32_add_p8 u_add_l0 (
    .i_clk        (i_clk),
    .i_op_valid   (i_add_valid),
    .i_op_a       (i_add_a_l0),
    .i_op_b       (i_add_b_l0),
    .o_sum_valid_q(o_add_valid_q),
    .o_sum_fp32_q (o_add_sum_l0_q)
  );

  airtllm_fp32_add_p8 u_add_l1 (
    .i_clk        (i_clk),
    .i_op_valid   (i_add_valid),
    .i_op_a       (i_add_a_l1),
    .i_op_b       (i_add_b_l1),
    .o_sum_valid_q(add_vld_l1_unused_q),
    .o_sum_fp32_q (o_add_sum_l1_q)
  );

  airtllm_fp32_add_p8 u_add_l2 (
    .i_clk        (i_clk),
    .i_op_valid   (i_add_valid),
    .i_op_a       (i_add_a_l2),
    .i_op_b       (i_add_b_l2),
    .o_sum_valid_q(add_vld_l2_unused_q),
    .o_sum_fp32_q (o_add_sum_l2_q)
  );

  airtllm_fp32_add_p8 u_add_l3 (
    .i_clk        (i_clk),
    .i_op_valid   (i_add_valid),
    .i_op_a       (i_add_a_l3),
    .i_op_b       (i_add_b_l3),
    .o_sum_valid_q(add_vld_l3_unused_q),
    .o_sum_fp32_q (o_add_sum_l3_q)
  );

  airtllm_fp32_mul_p2 u_mul_s0 (
    .i_clk         (i_clk),
    .i_op_valid    (i_mul_valid),
    .i_op_a        (i_mul_a),
    .i_op_b        (i_mul_b),
    .o_prod_valid_q(o_mul_valid_q),
    .o_prod_fp32_q (o_mul_prod_q)
  );
endmodule
