// Wiring-only FP32 operator bank for fast math stage (3 add_p8, 6 mul_p2, 2 bf16_mul_1dsp).
// RTL_STRUCTURE: wiring
// RTL_CHILD_INSTANCE_SITES: 11
module airtllm_fp32_fast_ops (
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic        i_clk,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic        i_sub_valid,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic [31:0] i_sub_a,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic [31:0] i_sub_b,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  output logic [31:0] o_sub_sum_q,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic        i_m0_valid,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic [31:0] i_m0_a,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic [31:0] i_m0_b,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  output logic [31:0] o_m0_prod_q,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic        i_m0b_valid,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic [31:0] i_m0b_a,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic [31:0] i_m0b_b,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  output logic [31:0] o_m0b_prod_q,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic        i_bf16_ge_valid,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic [31:0] i_bf16_ge_fp32,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic [15:0] i_bf16_ge_bf16,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  output logic [31:0] o_bf16_ge_prod_q,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic        i_bf16_go_valid,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic [31:0] i_bf16_go_fp32,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic [15:0] i_bf16_go_bf16,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  output logic [31:0] o_bf16_go_prod_q,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic        i_h1_valid,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic [31:0] i_h1_a,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic [31:0] i_h1_b,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  output logic [31:0] o_h1_prod_q,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic        i_q1_valid,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic [31:0] i_q1_a,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic [31:0] i_q1_b,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  output logic [31:0] o_q1_prod_q,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic        i_a1_valid,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic [31:0] i_a1_a,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic [31:0] i_a1_b,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  output logic [31:0] o_a1_sum_q,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic        i_h2_valid,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic [31:0] i_h2_a,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic [31:0] i_h2_b,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  output logic [31:0] o_h2_prod_q,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic        i_q2_valid,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic [31:0] i_q2_a,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic [31:0] i_q2_b,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  output logic [31:0] o_q2_prod_q,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic        i_a2_valid,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic [31:0] i_a2_a,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic [31:0] i_a2_b,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  output logic [31:0] o_a2_sum_q
);
  /* verilator lint_off UNUSEDSIGNAL */
  logic sub_valid_unused_q;
  logic m0_valid_unused_q;
  logic m0b_valid_unused_q;
  logic bf16_ge_valid_unused_q;
  logic bf16_go_valid_unused_q;
  logic h1_valid_unused_q;
  logic q1_valid_unused_q;
  logic a1_valid_unused_q;
  logic h2_valid_unused_q;
  logic q2_valid_unused_q;
  logic a2_valid_unused_q;
  /* verilator lint_on UNUSEDSIGNAL */

  airtllm_fp32_add_p8 u_add_sub (
    .i_clk         (i_clk),
    .i_op_valid    (i_sub_valid),
    .i_op_a        (i_sub_a),
    .i_op_b        (i_sub_b),
    .o_sum_valid_q (sub_valid_unused_q),
    .o_sum_fp32_q  (o_sub_sum_q)
  );

  airtllm_fp32_mul_p2 u_mul_scale (
    .i_clk          (i_clk),
    .i_op_valid     (i_m0_valid),
    .i_op_a         (i_m0_a),
    .i_op_b         (i_m0_b),
    .o_prod_valid_q (m0_valid_unused_q),
    .o_prod_fp32_q  (o_m0_prod_q)
  );

  airtllm_fp32_mul_p2 u_mul_qkn_odd (
    .i_clk          (i_clk),
    .i_op_valid     (i_m0b_valid),
    .i_op_a         (i_m0b_a),
    .i_op_b         (i_m0b_b),
    .o_prod_valid_q (m0b_valid_unused_q),
    .o_prod_fp32_q  (o_m0b_prod_q)
  );

  airtllm_fp32_bf16_mul_1dsp u_bf16_ge (
    .i_clk          (i_clk),
    .i_op_valid     (i_bf16_ge_valid),
    .i_fp32_val     (i_bf16_ge_fp32),
    .i_bf16_val     (i_bf16_ge_bf16),
    .o_prod_valid_q (bf16_ge_valid_unused_q),
    .o_prod_fp32_q  (o_bf16_ge_prod_q)
  );

  airtllm_fp32_bf16_mul_1dsp u_bf16_go (
    .i_clk          (i_clk),
    .i_op_valid     (i_bf16_go_valid),
    .i_fp32_val     (i_bf16_go_fp32),
    .i_bf16_val     (i_bf16_go_bf16),
    .o_prod_valid_q (bf16_go_valid_unused_q),
    .o_prod_fp32_q  (o_bf16_go_prod_q)
  );

  airtllm_fp32_mul_p2 u_mul_horner_a (
    .i_clk          (i_clk),
    .i_op_valid     (i_h1_valid),
    .i_op_a         (i_h1_a),
    .i_op_b         (i_h1_b),
    .o_prod_valid_q (h1_valid_unused_q),
    .o_prod_fp32_q  (o_h1_prod_q)
  );

  airtllm_fp32_mul_p2 u_mul_rope_sin_o (
    .i_clk          (i_clk),
    .i_op_valid     (i_q1_valid),
    .i_op_a         (i_q1_a),
    .i_op_b         (i_q1_b),
    .o_prod_valid_q (q1_valid_unused_q),
    .o_prod_fp32_q  (o_q1_prod_q)
  );

  airtllm_fp32_add_p8 u_add_horner_a (
    .i_clk         (i_clk),
    .i_op_valid    (i_a1_valid),
    .i_op_a        (i_a1_a),
    .i_op_b        (i_a1_b),
    .o_sum_valid_q (a1_valid_unused_q),
    .o_sum_fp32_q  (o_a1_sum_q)
  );

  airtllm_fp32_mul_p2 u_mul_horner_b (
    .i_clk          (i_clk),
    .i_op_valid     (i_h2_valid),
    .i_op_a         (i_h2_a),
    .i_op_b         (i_h2_b),
    .o_prod_valid_q (h2_valid_unused_q),
    .o_prod_fp32_q  (o_h2_prod_q)
  );

  airtllm_fp32_mul_p2 u_mul_rope_sin_e (
    .i_clk          (i_clk),
    .i_op_valid     (i_q2_valid),
    .i_op_a         (i_q2_a),
    .i_op_b         (i_q2_b),
    .o_prod_valid_q (q2_valid_unused_q),
    .o_prod_fp32_q  (o_q2_prod_q)
  );

  airtllm_fp32_add_p8 u_add_horner_b (
    .i_clk         (i_clk),
    .i_op_valid    (i_a2_valid),
    .i_op_a        (i_a2_a),
    .i_op_b        (i_a2_b),
    .o_sum_valid_q (a2_valid_unused_q),
    .o_sum_fp32_q  (o_a2_sum_q)
  );
endmodule
