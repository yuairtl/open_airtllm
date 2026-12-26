// Wiring-only Stage-3 FP32 operator bank (1x scale mul_p2, 8x quant mul_p2 = 18 DSP).
// RTL_STRUCTURE: wiring
// RTL_CHILD_INSTANCE_SITES: 9
module airtllm_nq_s3_ops (
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic         i_clk,
  // Scale multiply: sc_fp32 = amax * q_inv (2c)
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic         i_sc_valid,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic [31:0]  i_amax_fp32,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic [31:0]  i_q_inv_fp32,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  output logic         o_sc_valid_q,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  output logic [31:0]  o_sc_fp32_q,
  // 8-lane quantize multiply: scaled = y * inv_sc (2c, II=1 -> 8 FP32/cyc matching Stage-2)
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic         i_q_valid,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic [255:0] i_y_vec,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic [31:0]  i_inv_sc,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  output logic         o_q_valid_q,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  output logic [255:0] o_scaled_vec_q
);
  /* verilator lint_off UNUSEDSIGNAL */
  logic [6:0] q_valid_hi_q;
  /* verilator lint_on UNUSEDSIGNAL */

  airtllm_fp32_mul_p2 u_mul_scale (
    .i_clk          (i_clk),
    .i_op_valid     (i_sc_valid),
    .i_op_a         (i_amax_fp32),
    .i_op_b         (i_q_inv_fp32),
    .o_prod_valid_q (o_sc_valid_q),
    .o_prod_fp32_q  (o_sc_fp32_q)
  );

  airtllm_fp32_mul_p2 u_qmul_a (
    .i_clk          (i_clk),
    .i_op_valid     (i_q_valid),
    .i_op_a         (i_y_vec[31:0]),
    .i_op_b         (i_inv_sc),
    .o_prod_valid_q (o_q_valid_q),
    .o_prod_fp32_q  (o_scaled_vec_q[31:0])
  );

  airtllm_fp32_mul_p2 u_qmul_b (
    .i_clk          (i_clk),
    .i_op_valid     (i_q_valid),
    .i_op_a         (i_y_vec[63:32]),
    .i_op_b         (i_inv_sc),
    .o_prod_valid_q (q_valid_hi_q[0]),
    .o_prod_fp32_q  (o_scaled_vec_q[63:32])
  );

  airtllm_fp32_mul_p2 u_qmul_c (
    .i_clk          (i_clk),
    .i_op_valid     (i_q_valid),
    .i_op_a         (i_y_vec[95:64]),
    .i_op_b         (i_inv_sc),
    .o_prod_valid_q (q_valid_hi_q[1]),
    .o_prod_fp32_q  (o_scaled_vec_q[95:64])
  );

  airtllm_fp32_mul_p2 u_qmul_d (
    .i_clk          (i_clk),
    .i_op_valid     (i_q_valid),
    .i_op_a         (i_y_vec[127:96]),
    .i_op_b         (i_inv_sc),
    .o_prod_valid_q (q_valid_hi_q[2]),
    .o_prod_fp32_q  (o_scaled_vec_q[127:96])
  );

  airtllm_fp32_mul_p2 u_qmul_e (
    .i_clk          (i_clk),
    .i_op_valid     (i_q_valid),
    .i_op_a         (i_y_vec[159:128]),
    .i_op_b         (i_inv_sc),
    .o_prod_valid_q (q_valid_hi_q[3]),
    .o_prod_fp32_q  (o_scaled_vec_q[159:128])
  );

  airtllm_fp32_mul_p2 u_qmul_f (
    .i_clk          (i_clk),
    .i_op_valid     (i_q_valid),
    .i_op_a         (i_y_vec[191:160]),
    .i_op_b         (i_inv_sc),
    .o_prod_valid_q (q_valid_hi_q[4]),
    .o_prod_fp32_q  (o_scaled_vec_q[191:160])
  );

  airtllm_fp32_mul_p2 u_qmul_g (
    .i_clk          (i_clk),
    .i_op_valid     (i_q_valid),
    .i_op_a         (i_y_vec[223:192]),
    .i_op_b         (i_inv_sc),
    .o_prod_valid_q (q_valid_hi_q[5]),
    .o_prod_fp32_q  (o_scaled_vec_q[223:192])
  );

  airtllm_fp32_mul_p2 u_qmul_h (
    .i_clk          (i_clk),
    .i_op_valid     (i_q_valid),
    .i_op_a         (i_y_vec[255:224]),
    .i_op_b         (i_inv_sc),
    .o_prod_valid_q (q_valid_hi_q[6]),
    .o_prod_fp32_q  (o_scaled_vec_q[255:224])
  );
endmodule
