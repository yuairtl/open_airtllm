// Pure-wiring MoE Scatter-Add & Drain wrapper (frozen boundary: u_core + 16U URAM + u_scat_ops).
// RTL_STRUCTURE: wiring
// RTL_CHILD_INSTANCE_SITES: 3
module airtllm_moe_scat_drain (
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic         i_clk,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         i_rst_n,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         i_cfg_valid,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic [127:0] i_cfg_word,
  // Control & chunk table from u_moe_gate_topk
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         i_layer_clear,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         i_chunk_wr_en,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic [5:0]   i_chunk_wr_idx,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic [5:0]   i_chunk_wr_row,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic [31:0]  i_chunk_wr_wgt,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         i_scat_start,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic [6:0]   i_scat_rows,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         i_drain_start,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         o_scat_chunk_done_q,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         o_drain_done_q,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         o_scat_err_q,
  // Expert AllReduce FP32 result stream (TUSER_RES_FP32)
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         s_axis_exp_tvalid,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         s_axis_exp_tready,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic [127:0] s_axis_exp_tdata,
  // Token pass-through slice (m_axis_moe_in -> u_hub_xbar)
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         s_axis_tok_in_tvalid,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         s_axis_tok_in_tready,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic [127:0] s_axis_tok_in_tdata,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic [3:0]   s_axis_tok_in_tuser,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic         s_axis_tok_in_tlast,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         m_axis_tok_out_tvalid,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         m_axis_tok_out_tready,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  output logic [127:0] m_axis_tok_out_tdata,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  output logic [3:0]   m_axis_tok_out_tuser,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  output logic         m_axis_tok_out_tlast,
  // Accumulated MoE delta drain to u_norm_quant.s_axis_moe_drain
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         m_axis_res_drain_tvalid,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         m_axis_res_drain_tready,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  output logic [127:0] m_axis_res_drain_tdata,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  output logic [3:0]   m_axis_res_drain_tuser,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  output logic         m_axis_res_drain_tlast
);
  logic         uram_wr_en_q;
  logic [14:0]  uram_wr_addr_q;
  logic [127:0] uram_wr_data_q;
  logic         uram_rd_en_q;
  logic [14:0]  uram_rd_addr_q;
  logic         uram_rd_valid_q;
  logic [127:0] uram_rd_data_q;

  logic         mul_valid_q;
  logic [127:0] exp_vec_q;
  logic [31:0]  wgt_fp32_q;
  /* verilator lint_off UNUSEDSIGNAL */
  logic         mul_out_valid_q;
  /* verilator lint_on UNUSEDSIGNAL */
  logic [127:0] wgt_vec_q;
  logic         add_valid_q;
  logic [127:0] acc_old_q;
  logic [127:0] wgt_in_q;
  logic         add_out_valid_q;
  logic [127:0] acc_new_q;

  airtllm_moe_scat_drain_core u_core (
    .i_clk                   (i_clk),
    .i_rst_n                 (i_rst_n),
    .i_cfg_valid             (i_cfg_valid),
    .i_cfg_word              (i_cfg_word),
    .i_layer_clear           (i_layer_clear),
    .i_chunk_wr_en           (i_chunk_wr_en),
    .i_chunk_wr_idx          (i_chunk_wr_idx),
    .i_chunk_wr_row          (i_chunk_wr_row),
    .i_chunk_wr_wgt          (i_chunk_wr_wgt),
    .i_scat_start            (i_scat_start),
    .i_scat_rows             (i_scat_rows),
    .i_drain_start           (i_drain_start),
    .o_scat_chunk_done_q     (o_scat_chunk_done_q),
    .o_drain_done_q          (o_drain_done_q),
    .o_scat_err_q            (o_scat_err_q),
    .s_axis_exp_tvalid       (s_axis_exp_tvalid),
    .s_axis_exp_tready       (s_axis_exp_tready),
    .s_axis_exp_tdata        (s_axis_exp_tdata),
    .s_axis_tok_in_tvalid    (s_axis_tok_in_tvalid),
    .s_axis_tok_in_tready    (s_axis_tok_in_tready),
    .s_axis_tok_in_tdata     (s_axis_tok_in_tdata),
    .s_axis_tok_in_tuser     (s_axis_tok_in_tuser),
    .s_axis_tok_in_tlast     (s_axis_tok_in_tlast),
    .m_axis_tok_out_tvalid   (m_axis_tok_out_tvalid),
    .m_axis_tok_out_tready   (m_axis_tok_out_tready),
    .m_axis_tok_out_tdata    (m_axis_tok_out_tdata),
    .m_axis_tok_out_tuser    (m_axis_tok_out_tuser),
    .m_axis_tok_out_tlast    (m_axis_tok_out_tlast),
    .m_axis_res_drain_tvalid (m_axis_res_drain_tvalid),
    .m_axis_res_drain_tready (m_axis_res_drain_tready),
    .m_axis_res_drain_tdata  (m_axis_res_drain_tdata),
    .m_axis_res_drain_tuser  (m_axis_res_drain_tuser),
    .m_axis_res_drain_tlast  (m_axis_res_drain_tlast),
    .o_uram_wr_en_q          (uram_wr_en_q),
    .o_uram_wr_addr_q        (uram_wr_addr_q),
    .o_uram_wr_data_q        (uram_wr_data_q),
    .o_uram_rd_en_q          (uram_rd_en_q),
    .o_uram_rd_addr_q        (uram_rd_addr_q),
    .i_uram_rd_valid_q       (uram_rd_valid_q),
    .i_uram_rd_data_q        (uram_rd_data_q),
    .o_mul_valid_q           (mul_valid_q),
    .o_exp_vec_q             (exp_vec_q),
    .o_wgt_fp32_q            (wgt_fp32_q),
    .i_wgt_vec_q             (wgt_vec_q),
    .o_add_valid_q           (add_valid_q),
    .o_acc_old_q             (acc_old_q),
    .o_wgt_in_q              (wgt_in_q),
    .i_add_valid_q           (add_out_valid_q),
    .i_acc_new_q             (acc_new_q)
  );

  airtllm_nq_uram_16u u_scat_uram (
    .i_clk        (i_clk),
    .i_wr_en      (uram_wr_en_q),
    .i_wr_addr    (uram_wr_addr_q),
    .i_wr_data    (uram_wr_data_q),
    .i_rd_en      (uram_rd_en_q),
    .i_rd_addr    (uram_rd_addr_q),
    .o_rd_valid_q (uram_rd_valid_q),
    .o_rd_data_q  (uram_rd_data_q)
  );

  airtllm_moe_scat_ops u_scat_ops (
    .i_clk         (i_clk),
    .i_mul_valid   (mul_valid_q),
    .i_exp_vec     (exp_vec_q),
    .i_wgt_fp32    (wgt_fp32_q),
    .o_mul_valid_q (mul_out_valid_q),
    .o_wgt_vec_q   (wgt_vec_q),
    .i_add_valid   (add_valid_q),
    .i_acc_old     (acc_old_q),
    .i_wgt_in      (wgt_in_q),
    .o_add_valid_q (add_out_valid_q),
    .o_acc_new_q   (acc_new_q)
  );
endmodule
