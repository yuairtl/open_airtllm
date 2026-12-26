// Wiring-only MoE Gate/Top-4 FP32 operator bank (exp2, NR2 rcp, bias/sum add, norm mul).
// RTL_STRUCTURE: wiring
// RTL_CHILD_INSTANCE_SITES: 11
module airtllm_moe_gate_ops (
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic        i_clk,
  // Sigmoid stage 1: x_l2e = (-logit) * log2(e) (2c)
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic        i_l2e_valid,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic [31:0] i_neg_logit,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  output logic        o_l2e_valid_q,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  output logic [31:0] o_x_l2e_q,
  // Sigmoid stage 2: 2c exp2 prep + Horner 2x mul_p2 + 2x add_p8
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic        i_prep_valid,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic [31:0] i_prep_x,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  output logic        o_prep_valid_q,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  output logic [31:0] o_c0_q,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  output logic [31:0] o_c1_q,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  output logic [31:0] o_c2_q,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  output logic [31:0] o_df_q,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  output logic [8:0]  o_int_k_q,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  output logic [1:0]  o_clamp_q,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic        i_h1_valid,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic [31:0] i_h1_df,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic [31:0] i_h1_c2,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  output logic        o_h1_valid_q,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  output logic [31:0] o_h1_prod_q,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic        i_a1_valid,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic [31:0] i_a1_c1,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic [31:0] i_a1_prod,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  output logic        o_a1_valid_q,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  output logic [31:0] o_a1_sum_q,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic        i_h2_valid,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic [31:0] i_h2_df,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic [31:0] i_h2_a1,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  output logic        o_h2_valid_q,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  output logic [31:0] o_h2_prod_q,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic        i_a2_valid,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic [31:0] i_a2_c0,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic [31:0] i_a2_prod,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  output logic        o_a2_valid_q,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  output logic [31:0] o_a2_poly_q,
  // Sigmoid denom: 1.0 + exp2 (8c, add_p8)
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic        i_den_valid,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic [31:0] i_exp2_val,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  output logic        o_den_valid_q,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  output logic [31:0] o_den_sum_q,
  // Shared exact RCP = rsqrt_nr2^2 (30c: 28c nr_pair + 2c square)
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic        i_nr_valid,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic [31:0] i_y_seed,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic [31:0] i_half_x,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  output logic        o_rcp_valid_q,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  output logic [31:0] o_rcp_raw_q,
  // Shared adder (bias add in S_SIG_TOPK, top4 sum in S_NORM_WGT, 8c add_p8)
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic        i_add_valid,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic [31:0] i_add_a,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic [31:0] i_add_b,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  output logic        o_add_valid_q,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  output logic [31:0] o_add_sum_q,
  // Shared multiplier (weight norm and scaling factor in S_NORM_WGT, 2c)
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic        i_mul_valid,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic [31:0] i_mul_a,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic [31:0] i_mul_b,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  output logic        o_mul_valid_q,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  output logic [31:0] o_mul_prod_q
);
  logic        nr_out_valid_q;
  logic [31:0] nr_y2_q;

  airtllm_fp32_mul_p2 u_mul_l2e (
    .i_clk          (i_clk),
    .i_op_valid     (i_l2e_valid),
    .i_op_a         (i_neg_logit),
    .i_op_b         (airtllm_pkg::FP32_LOG2E),
    .o_prod_valid_q (o_l2e_valid_q),
    .o_prod_fp32_q  (o_x_l2e_q)
  );

  airtllm_fp32_exp2_prep u_exp2_prep (
    .i_clk          (i_clk),
    .i_op_valid     (i_prep_valid),
    .i_x_fp32       (i_prep_x),
    .o_prep_valid_q (o_prep_valid_q),
    .o_c0_fp32_q    (o_c0_q),
    .o_c1_fp32_q    (o_c1_q),
    .o_c2_fp32_q    (o_c2_q),
    .o_df_fp32_q    (o_df_q),
    .o_int_k_q      (o_int_k_q),
    .o_clamp_mode_q (o_clamp_q)
  );

  airtllm_fp32_mul_p2 u_mul_h1 (
    .i_clk          (i_clk),
    .i_op_valid     (i_h1_valid),
    .i_op_a         (i_h1_df),
    .i_op_b         (i_h1_c2),
    .o_prod_valid_q (o_h1_valid_q),
    .o_prod_fp32_q  (o_h1_prod_q)
  );

  airtllm_fp32_add_p8 u_add_a1 (
    .i_clk         (i_clk),
    .i_op_valid    (i_a1_valid),
    .i_op_a        (i_a1_c1),
    .i_op_b        (i_a1_prod),
    .o_sum_valid_q (o_a1_valid_q),
    .o_sum_fp32_q  (o_a1_sum_q)
  );

  airtllm_fp32_mul_p2 u_mul_h2 (
    .i_clk          (i_clk),
    .i_op_valid     (i_h2_valid),
    .i_op_a         (i_h2_df),
    .i_op_b         (i_h2_a1),
    .o_prod_valid_q (o_h2_valid_q),
    .o_prod_fp32_q  (o_h2_prod_q)
  );

  airtllm_fp32_add_p8 u_add_a2 (
    .i_clk         (i_clk),
    .i_op_valid    (i_a2_valid),
    .i_op_a        (i_a2_c0),
    .i_op_b        (i_a2_prod),
    .o_sum_valid_q (o_a2_valid_q),
    .o_sum_fp32_q  (o_a2_poly_q)
  );

  airtllm_fp32_add_p8 u_add_den (
    .i_clk         (i_clk),
    .i_op_valid    (i_den_valid),
    .i_op_a        (airtllm_pkg::FP32_ONE),
    .i_op_b        (i_exp2_val),
    .o_sum_valid_q (o_den_valid_q),
    .o_sum_fp32_q  (o_den_sum_q)
  );

  airtllm_fp32_nr_pair u_nr_pair (
    .i_clk        (i_clk),
    .i_nr_valid   (i_nr_valid),
    .i_y_seed     (i_y_seed),
    .i_half_x     (i_half_x),
    .o_nr_valid_q (nr_out_valid_q),
    .o_y_final_q  (nr_y2_q)
  );

  airtllm_fp32_mul_p2 u_mul_rcp_sq (
    .i_clk          (i_clk),
    .i_op_valid     (nr_out_valid_q),
    .i_op_a         (nr_y2_q),
    .i_op_b         (nr_y2_q),
    .o_prod_valid_q (o_rcp_valid_q),
    .o_prod_fp32_q  (o_rcp_raw_q)
  );

  airtllm_fp32_add_p8 u_add_shared (
    .i_clk         (i_clk),
    .i_op_valid    (i_add_valid),
    .i_op_a        (i_add_a),
    .i_op_b        (i_add_b),
    .o_sum_valid_q (o_add_valid_q),
    .o_sum_fp32_q  (o_add_sum_q)
  );

  airtllm_fp32_mul_p2 u_mul_shared (
    .i_clk          (i_clk),
    .i_op_valid     (i_mul_valid),
    .i_op_a         (i_mul_a),
    .i_op_b         (i_mul_b),
    .o_prod_valid_q (o_mul_valid_q),
    .o_prod_fp32_q  (o_mul_prod_q)
  );
endmodule
