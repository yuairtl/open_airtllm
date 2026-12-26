// Pure wiring container for ping-pong PURE_A8 quantizer (core + 2 Wave 1 FP32 multipliers).
// RTL_STRUCTURE: wiring
// RTL_CHILD_INSTANCE_SITES: 3
module airtllm_fu_quant_wr (
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic         i_clk,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic         i_rst_n,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         i_sw_soft_rst,
  // Row quantization control from u_fu_ctrl (SwiGLU/ShortConv scratch rows 42..47)
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         i_qwr_start,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic [7:0]   i_qwr_row_idx,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic [15:0]  i_qwr_dim_k,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic [7:0]   i_qwr_k_grp_base,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic [15:0]  i_qwr_total_dim_k,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         o_qwr_done,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         o_qwr_err,
  // FA-2 local attn_o multi-row PURE_A8 quantization control from u_tile_cmd_fsm (rows 0..41)
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         i_fa_qwr_start,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic [7:0]   i_fa_qwr_row_base,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic [7:0]   i_fa_qwr_rows,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic [15:0]  i_fa_qwr_dim_k,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         o_fa_qwr_done,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         o_fa_qwr_err,
  // 1-elem/cyc FP32 input stream from u_fu_math_stage
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         s_axis_fp32_tvalid,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         s_axis_fp32_tready,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic [31:0]  s_axis_fp32_tdata,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         s_axis_fp32_tlast,
  // 4xFP32/beat 128b attention output stream from u_fa2_pipe (via u_tile_mem_mux)
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         s_axis_fa_tvalid,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         s_axis_fa_tready,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic [127:0] s_axis_fa_tdata,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic [3:0]   s_axis_fa_tuser,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         s_axis_fa_tlast,
  // Quantized PURE_A8 132b scratch row write stream to u_act_ram
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         m_axis_scratch_wr_tvalid,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         m_axis_scratch_wr_tready,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [127:0] m_axis_scratch_wr_tdata,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [3:0]   m_axis_scratch_wr_tuser,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         m_axis_scratch_wr_tlast
);
  logic        core_mul_scl_valid;
  logic [31:0] core_mul_scl_a;
  logic        mul_scl_prod_valid;
  logic [31:0] mul_scl_prod_fp32;

  logic        core_mul_q_valid;
  logic [31:0] core_mul_q_a;
  logic [31:0] core_mul_q_b;
  logic        mul_q_prod_valid;
  logic [31:0] mul_q_prod_fp32;

  airtllm_fu_quant_wr_core u_core (
    .i_clk                    (i_clk),
    .i_rst_n                  (i_rst_n),
    .i_sw_soft_rst            (i_sw_soft_rst),
    .i_qwr_start              (i_qwr_start),
    .i_qwr_row_idx            (i_qwr_row_idx),
    .i_qwr_dim_k              (i_qwr_dim_k),
    .i_qwr_k_grp_base         (i_qwr_k_grp_base),
    .i_qwr_total_dim_k        (i_qwr_total_dim_k),
    .o_qwr_done               (o_qwr_done),
    .o_qwr_err                (o_qwr_err),
    .i_fa_qwr_start           (i_fa_qwr_start),
    .i_fa_qwr_row_base        (i_fa_qwr_row_base),
    .i_fa_qwr_rows            (i_fa_qwr_rows),
    .i_fa_qwr_dim_k           (i_fa_qwr_dim_k),
    .o_fa_qwr_done            (o_fa_qwr_done),
    .o_fa_qwr_err             (o_fa_qwr_err),
    .s_axis_fp32_tvalid       (s_axis_fp32_tvalid),
    .s_axis_fp32_tready       (s_axis_fp32_tready),
    .s_axis_fp32_tdata        (s_axis_fp32_tdata),
    .s_axis_fp32_tlast        (s_axis_fp32_tlast),
    .s_axis_fa_tvalid         (s_axis_fa_tvalid),
    .s_axis_fa_tready         (s_axis_fa_tready),
    .s_axis_fa_tdata          (s_axis_fa_tdata),
    .s_axis_fa_tuser          (s_axis_fa_tuser),
    .s_axis_fa_tlast          (s_axis_fa_tlast),
    .m_axis_scratch_wr_tvalid (m_axis_scratch_wr_tvalid),
    .m_axis_scratch_wr_tready (m_axis_scratch_wr_tready),
    .m_axis_scratch_wr_tdata  (m_axis_scratch_wr_tdata),
    .m_axis_scratch_wr_tuser  (m_axis_scratch_wr_tuser),
    .m_axis_scratch_wr_tlast  (m_axis_scratch_wr_tlast),
    .o_mul_scl_valid          (core_mul_scl_valid),
    .o_mul_scl_a              (core_mul_scl_a),
    .i_mul_scl_valid          (mul_scl_prod_valid),
    .i_mul_scl_prod           (mul_scl_prod_fp32),
    .o_mul_q_valid            (core_mul_q_valid),
    .o_mul_q_a                (core_mul_q_a),
    .o_mul_q_b                (core_mul_q_b),
    .i_mul_q_valid            (mul_q_prod_valid),
    .i_mul_q_prod             (mul_q_prod_fp32)
  );

  airtllm_fp32_mul_p2 u_mul_scale (
    .i_clk          (i_clk),
    .i_op_valid     (core_mul_scl_valid),
    .i_op_a         (core_mul_scl_a),
    .i_op_b         (airtllm_pkg::FP32_Q_INV_A8),
    .o_prod_valid_q (mul_scl_prod_valid),
    .o_prod_fp32_q  (mul_scl_prod_fp32)
  );

  airtllm_fp32_mul_p2 u_mul_quant (
    .i_clk          (i_clk),
    .i_op_valid     (core_mul_q_valid),
    .i_op_a         (core_mul_q_a),
    .i_op_b         (core_mul_q_b),
    .o_prod_valid_q (mul_q_prod_valid),
    .o_prod_fp32_q  (mul_q_prod_fp32)
  );
endmodule
