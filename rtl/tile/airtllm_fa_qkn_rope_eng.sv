// Pure wiring wrapper for FA-2 QK-Norm + NeoX RoPE engine (core + SoS add_p8 + mul_p2).
// RTL_STRUCTURE: wiring
// RTL_CHILD_INSTANCE_SITES: 3
module airtllm_fa_qkn_rope_eng (
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic         i_clk,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic         i_rst_n,
  // Registered 64b start command and static config from u_fa_macro_fsm
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         i_qkn_start_valid,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic [63:0]  i_qkn_start_word,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic [31:0]  i_rms_eps_fp32,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         i_sw_soft_rst,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         o_qkn_done_q,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         o_qkn_err_q,
  // Boot QKN-gamma 128b stream forwarded from u_fa2_kv_bfp
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         i_gamma_valid,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         o_gamma_ready,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic [127:0] i_gamma_data,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         i_gamma_last,
  // Row-buffer 64b (2xFP32) read port from u_post_fuse (2-cycle DOA_REG=1 latency)
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         o_pf_row_rd_en,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [12:0]  o_pf_row_rd_addr,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic [63:0]  i_pf_row_rd_data,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         i_pf_row_rd_valid,
  // BF16 Q/K/V 128b (8xBF16) write port to u_act_ram
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         o_bf16_wr_en,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [11:0]  o_bf16_wr_addr,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [127:0] o_bf16_wr_data,
  // Dedicated 256b QKN+RoPE client interface to u_fp32_pipe
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         m_axis_qkn_req_tvalid,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         m_axis_qkn_req_tready,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [255:0] m_axis_qkn_req_tdata,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         m_axis_qkn_req_tlast,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         s_axis_qkn_res_tvalid,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         s_axis_qkn_res_tready,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic [63:0]  s_axis_qkn_res_tdata,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         s_axis_qkn_res_tlast
);
  logic        add_vld_q;
  logic [31:0] add_a_q;
  logic [31:0] add_b_q;
  logic        add_out_valid_q;
  logic [31:0] add_out_sum_q;

  logic        mul_vld_q;
  logic [31:0] mul_a_q;
  logic [31:0] mul_b_q;
  logic        mul_out_valid_q;
  logic [31:0] mul_out_prod_q;

  // Child 1: Behavioral 5-state one-hot QK-Norm + NeoX RoPE + boot gamma core.
  airtllm_fa_qkn_rope_eng_core u_core (
    .i_clk                 (i_clk),
    .i_rst_n               (i_rst_n),
    .i_qkn_start_valid     (i_qkn_start_valid),
    .i_qkn_start_word      (i_qkn_start_word),
    .i_rms_eps_fp32        (i_rms_eps_fp32),
    .i_sw_soft_rst         (i_sw_soft_rst),
    .o_qkn_done_q          (o_qkn_done_q),
    .o_qkn_err_q           (o_qkn_err_q),
    .i_gamma_valid         (i_gamma_valid),
    .o_gamma_ready         (o_gamma_ready),
    .i_gamma_data          (i_gamma_data),
    .i_gamma_last          (i_gamma_last),
    .o_pf_row_rd_en        (o_pf_row_rd_en),
    .o_pf_row_rd_addr      (o_pf_row_rd_addr),
    .i_pf_row_rd_data      (i_pf_row_rd_data),
    .i_pf_row_rd_valid     (i_pf_row_rd_valid),
    .o_bf16_wr_en          (o_bf16_wr_en),
    .o_bf16_wr_addr        (o_bf16_wr_addr),
    .o_bf16_wr_data        (o_bf16_wr_data),
    .m_axis_qkn_req_tvalid (m_axis_qkn_req_tvalid),
    .m_axis_qkn_req_tready (m_axis_qkn_req_tready),
    .m_axis_qkn_req_tdata  (m_axis_qkn_req_tdata),
    .m_axis_qkn_req_tlast  (m_axis_qkn_req_tlast),
    .s_axis_qkn_res_tvalid (s_axis_qkn_res_tvalid),
    .s_axis_qkn_res_tready (s_axis_qkn_res_tready),
    .s_axis_qkn_res_tdata  (s_axis_qkn_res_tdata),
    .s_axis_qkn_res_tlast  (s_axis_qkn_res_tlast),
    .o_add_valid_q         (add_vld_q),
    .o_add_a_q             (add_a_q),
    .o_add_b_q             (add_b_q),
    .i_add_valid_q         (add_out_valid_q),
    .i_add_sum_q           (add_out_sum_q),
    .o_mul_valid_q         (mul_vld_q),
    .o_mul_a_q             (mul_a_q),
    .o_mul_b_q             (mul_b_q),
    .i_mul_valid_q         (mul_out_valid_q),
    .i_mul_prod_q          (mul_out_prod_q)
  );

  // Child 2: 8-cycle IEEE-754 RNE FP32 adder for Rule-1 8-way SoS + tree + eps.
  airtllm_fp32_add_p8 u_add_sos (
    .i_clk         (i_clk),
    .i_op_valid    (add_vld_q),
    .i_op_a        (add_a_q),
    .i_op_b        (add_b_q),
    .o_sum_valid_q (add_out_valid_q),
    .o_sum_fp32_q  (add_out_sum_q)
  );

  // Child 3: 2-cycle IEEE-754 RNE FP32 multiplier for x^2 and sum * inv_d.
  airtllm_fp32_mul_p2 u_mul_sos (
    .i_clk          (i_clk),
    .i_op_valid     (mul_vld_q),
    .i_op_a         (mul_a_q),
    .i_op_b         (mul_b_q),
    .o_prod_valid_q (mul_out_valid_q),
    .o_prod_fp32_q  (mul_out_prod_q)
  );
endmodule
