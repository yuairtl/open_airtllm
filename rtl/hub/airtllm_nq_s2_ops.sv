// Wiring-only Stage-2 FP32 operator bank (eps add, 1x looped nr_step, 8x mul_p2, 8x bf16_mul).
// RTL_STRUCTURE: wiring
// RTL_CHILD_INSTANCE_SITES: 18
module airtllm_nq_s2_ops (
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic         i_clk,
  // Scalar rsqrt path: var = mean_sq + eps; iterative 1x NR step (14c x 2 passes)
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic         i_var_valid,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic [31:0]  i_mean_sq_in,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic [31:0]  i_rms_eps_fp32,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  output logic         o_var_valid_q,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  output logic [31:0]  o_var_fp32_q,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic         i_nr_valid,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic [31:0]  i_y_in,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic [31:0]  i_half_x_in,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  output logic         o_nr_valid_q,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  output logic [31:0]  o_y_out_q,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  output logic [31:0]  o_half_x_out_q,
  // 8-lane vector scale path: h_norm = h * inv_rms; y = h_norm * gamma_bf16
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic         i_h_valid,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic [255:0] i_h_vec,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic [31:0]  i_inv_rms,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  output logic         o_hnorm_valid_q,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  output logic [255:0] o_hnorm_vec_q,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic         i_y_valid,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic [255:0] i_hnorm_in,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic [127:0] i_gamma_bf16,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  output logic         o_y_valid_q,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  output logic [255:0] o_y_vec_q
);
  /* verilator lint_off UNUSEDSIGNAL */
  logic [6:0] hnorm_valid_hi_q;
  logic [6:0] y_valid_hi_q;
  /* verilator lint_on UNUSEDSIGNAL */

  // Scalar var = mean_sq + eps (2c) and single iterative NR step (14c x 2 passes; -10 DSP).
  airtllm_nq_pos_add_p2 u_add_eps (
    .i_clk         (i_clk),
    .i_op_valid    (i_var_valid),
    .i_op_a        (i_mean_sq_in),
    .i_op_b        (i_rms_eps_fp32),
    .o_sum_valid_q (o_var_valid_q),
    .o_sum_fp32_q  (o_var_fp32_q)
  );

  airtllm_fp32_nr_step u_nr_step (
    .i_clk          (i_clk),
    .i_nr_valid     (i_nr_valid),
    .i_y_in         (i_y_in),
    .i_half_x_in    (i_half_x_in),
    .o_nr_valid_q   (o_nr_valid_q),
    .o_y_out_q      (o_y_out_q),
    .o_half_x_out_q (o_half_x_out_q)
  );

  // 8-lane FP32 h * inv_rms multipliers (2c).
  airtllm_fp32_mul_p2 u_hnorm_a (
    .i_clk          (i_clk),
    .i_op_valid     (i_h_valid),
    .i_op_a         (i_h_vec[31:0]),
    .i_op_b         (i_inv_rms),
    .o_prod_valid_q (o_hnorm_valid_q),
    .o_prod_fp32_q  (o_hnorm_vec_q[31:0])
  );

  airtllm_fp32_mul_p2 u_hnorm_b (
    .i_clk          (i_clk),
    .i_op_valid     (i_h_valid),
    .i_op_a         (i_h_vec[63:32]),
    .i_op_b         (i_inv_rms),
    .o_prod_valid_q (hnorm_valid_hi_q[0]),
    .o_prod_fp32_q  (o_hnorm_vec_q[63:32])
  );

  airtllm_fp32_mul_p2 u_hnorm_c (
    .i_clk          (i_clk),
    .i_op_valid     (i_h_valid),
    .i_op_a         (i_h_vec[95:64]),
    .i_op_b         (i_inv_rms),
    .o_prod_valid_q (hnorm_valid_hi_q[1]),
    .o_prod_fp32_q  (o_hnorm_vec_q[95:64])
  );

  airtllm_fp32_mul_p2 u_hnorm_d (
    .i_clk          (i_clk),
    .i_op_valid     (i_h_valid),
    .i_op_a         (i_h_vec[127:96]),
    .i_op_b         (i_inv_rms),
    .o_prod_valid_q (hnorm_valid_hi_q[2]),
    .o_prod_fp32_q  (o_hnorm_vec_q[127:96])
  );

  airtllm_fp32_mul_p2 u_hnorm_e (
    .i_clk          (i_clk),
    .i_op_valid     (i_h_valid),
    .i_op_a         (i_h_vec[159:128]),
    .i_op_b         (i_inv_rms),
    .o_prod_valid_q (hnorm_valid_hi_q[3]),
    .o_prod_fp32_q  (o_hnorm_vec_q[159:128])
  );

  airtllm_fp32_mul_p2 u_hnorm_f (
    .i_clk          (i_clk),
    .i_op_valid     (i_h_valid),
    .i_op_a         (i_h_vec[191:160]),
    .i_op_b         (i_inv_rms),
    .o_prod_valid_q (hnorm_valid_hi_q[4]),
    .o_prod_fp32_q  (o_hnorm_vec_q[191:160])
  );

  airtllm_fp32_mul_p2 u_hnorm_g (
    .i_clk          (i_clk),
    .i_op_valid     (i_h_valid),
    .i_op_a         (i_h_vec[223:192]),
    .i_op_b         (i_inv_rms),
    .o_prod_valid_q (hnorm_valid_hi_q[5]),
    .o_prod_fp32_q  (o_hnorm_vec_q[223:192])
  );

  airtllm_fp32_mul_p2 u_hnorm_h (
    .i_clk          (i_clk),
    .i_op_valid     (i_h_valid),
    .i_op_a         (i_h_vec[255:224]),
    .i_op_b         (i_inv_rms),
    .o_prod_valid_q (hnorm_valid_hi_q[6]),
    .o_prod_fp32_q  (o_hnorm_vec_q[255:224])
  );

  // 8-lane 1-DSP FP32 x BF16 gamma multipliers (2c, bit-exact to {gamma_bf16, 16'h0}).
  airtllm_fp32_bf16_mul_1dsp u_gamma_mul_a (
    .i_clk          (i_clk),
    .i_op_valid     (i_y_valid),
    .i_fp32_val     (i_hnorm_in[31:0]),
    .i_bf16_val     (i_gamma_bf16[15:0]),
    .o_prod_valid_q (o_y_valid_q),
    .o_prod_fp32_q  (o_y_vec_q[31:0])
  );

  airtllm_fp32_bf16_mul_1dsp u_gamma_mul_b (
    .i_clk          (i_clk),
    .i_op_valid     (i_y_valid),
    .i_fp32_val     (i_hnorm_in[63:32]),
    .i_bf16_val     (i_gamma_bf16[31:16]),
    .o_prod_valid_q (y_valid_hi_q[0]),
    .o_prod_fp32_q  (o_y_vec_q[63:32])
  );

  airtllm_fp32_bf16_mul_1dsp u_gamma_mul_c (
    .i_clk          (i_clk),
    .i_op_valid     (i_y_valid),
    .i_fp32_val     (i_hnorm_in[95:64]),
    .i_bf16_val     (i_gamma_bf16[47:32]),
    .o_prod_valid_q (y_valid_hi_q[1]),
    .o_prod_fp32_q  (o_y_vec_q[95:64])
  );

  airtllm_fp32_bf16_mul_1dsp u_gamma_mul_d (
    .i_clk          (i_clk),
    .i_op_valid     (i_y_valid),
    .i_fp32_val     (i_hnorm_in[127:96]),
    .i_bf16_val     (i_gamma_bf16[63:48]),
    .o_prod_valid_q (y_valid_hi_q[2]),
    .o_prod_fp32_q  (o_y_vec_q[127:96])
  );

  airtllm_fp32_bf16_mul_1dsp u_gamma_mul_e (
    .i_clk          (i_clk),
    .i_op_valid     (i_y_valid),
    .i_fp32_val     (i_hnorm_in[159:128]),
    .i_bf16_val     (i_gamma_bf16[79:64]),
    .o_prod_valid_q (y_valid_hi_q[3]),
    .o_prod_fp32_q  (o_y_vec_q[159:128])
  );

  airtllm_fp32_bf16_mul_1dsp u_gamma_mul_f (
    .i_clk          (i_clk),
    .i_op_valid     (i_y_valid),
    .i_fp32_val     (i_hnorm_in[191:160]),
    .i_bf16_val     (i_gamma_bf16[95:80]),
    .o_prod_valid_q (y_valid_hi_q[4]),
    .o_prod_fp32_q  (o_y_vec_q[191:160])
  );

  airtllm_fp32_bf16_mul_1dsp u_gamma_mul_g (
    .i_clk          (i_clk),
    .i_op_valid     (i_y_valid),
    .i_fp32_val     (i_hnorm_in[223:192]),
    .i_bf16_val     (i_gamma_bf16[111:96]),
    .o_prod_valid_q (y_valid_hi_q[5]),
    .o_prod_fp32_q  (o_y_vec_q[223:192])
  );

  airtllm_fp32_bf16_mul_1dsp u_gamma_mul_h (
    .i_clk          (i_clk),
    .i_op_valid     (i_y_valid),
    .i_fp32_val     (i_hnorm_in[255:224]),
    .i_bf16_val     (i_gamma_bf16[127:112]),
    .o_prod_valid_q (y_valid_hi_q[6]),
    .o_prod_fp32_q  (o_y_vec_q[255:224])
  );
endmodule
