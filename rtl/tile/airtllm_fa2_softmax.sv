// Pure wiring F-Compact 1-lane FA-2 Softmax wrapper (core + LUTRAM sm_mem + 1-lane sm_ops).
// RTL_STRUCTURE: wiring
// RTL_CHILD_INSTANCE_SITES: 3
module airtllm_fa2_softmax (
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic         i_clk,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic         i_rst_n,
  // 1-cycle static pipe configuration broadcast from u_fa_macro_fsm
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         i_pipe_cfg_valid,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic [95:0]  i_pipe_cfg_word,
  // 128b (4-head FP32) score stream from u_fa2_qk_dot (8 beats/tile)
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         s_axis_qk_score_tvalid,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         s_axis_qk_score_tready,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic [127:0] s_axis_qk_score_tdata,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic [15:0]  s_axis_qk_score_tuser,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         s_axis_qk_score_tlast,
  // F-Compact 1-lane shared u_fp32_pipe Softmax client (96b req -> 64b res)
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         m_axis_math_req_tvalid,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         m_axis_math_req_tready,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [95:0]  m_axis_math_req_tdata,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         m_axis_math_req_tlast,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         s_axis_math_res_tvalid,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         s_axis_math_res_tready,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic [63:0]  s_axis_math_res_tdata,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         s_axis_math_res_tlast,
  // 128b {alpha_fp32, p_bfp8} (+ inv_l beat on tile_last) stream to u_fa2_pv_acc
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         m_axis_p_bfp8_tvalid,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         m_axis_p_bfp8_tready,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [127:0] m_axis_p_bfp8_tdata,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         m_axis_p_bfp8_tlast
);
  logic        sc_wr_en_q;
  logic [3:0]  sc_wr_addr_q;
  logic [31:0] sc_wr_h0_q;
  logic [31:0] sc_wr_h1_q;
  logic [31:0] sc_wr_h2_q;
  logic [31:0] sc_wr_h3_q;
  logic [3:0]  sc_rd_addr_q;
  logic [1:0]  sc_rd_head_q;
  logic [31:0] sc_rd_val_q;

  logic        alpha_wr_en_q;
  logic [3:0]  alpha_wr_addr_q;
  logic [31:0] alpha_wr_data_q;
  logic        emax_wr_en_q;
  logic [3:0]  emax_wr_addr_q;
  logic [7:0]  emax_wr_data_q;

  logic        p_wr_en_q;
  logic [1:0]  p_wr_bank_q;
  logic [1:0]  p_wr_head_q;
  logic [2:0]  p_wr_tok_q;
  logic [15:0] p_wr_q_q;
  logic [31:0] p_wr_fp_q;
  logic [5:0]  pq_rd_addr_q;
  logic [15:0] pq_even_q;
  logic [15:0] pq_odd_q;
  logic [3:0]  q_meta_rd_addr_q;
  logic [31:0] q_alpha_q;
  logic [7:0]  q_emax_q;
  logic [6:0]  pf_rd_addr_q;
  logic [31:0] pf_rd_val_q;
  logic [3:0]  l_meta_rd_addr_q;
  logic [31:0] l_alpha_q;
  logic [31:0] l_tok0_q;

  logic        add_valid_q;
  logic [31:0] add_a_q;
  logic [31:0] add_b_q;
  logic [31:0] add_sum_q;
  logic        mul_valid_q;
  logic [31:0] mul_a_q;
  logic [31:0] mul_b_q;
  logic [31:0] mul_prod_q;

  airtllm_fa2_softmax_core u_core (
    .i_clk                  (i_clk),
    .i_rst_n                (i_rst_n),
    .i_pipe_cfg_valid       (i_pipe_cfg_valid),
    .i_pipe_cfg_word        (i_pipe_cfg_word),
    .s_axis_qk_score_tvalid (s_axis_qk_score_tvalid),
    .s_axis_qk_score_tready (s_axis_qk_score_tready),
    .s_axis_qk_score_tdata  (s_axis_qk_score_tdata),
    .s_axis_qk_score_tuser  (s_axis_qk_score_tuser),
    .s_axis_qk_score_tlast  (s_axis_qk_score_tlast),
    .m_axis_math_req_tvalid (m_axis_math_req_tvalid),
    .m_axis_math_req_tready (m_axis_math_req_tready),
    .m_axis_math_req_tdata  (m_axis_math_req_tdata),
    .m_axis_math_req_tlast  (m_axis_math_req_tlast),
    .s_axis_math_res_tvalid (s_axis_math_res_tvalid),
    .s_axis_math_res_tready (s_axis_math_res_tready),
    .s_axis_math_res_tdata  (s_axis_math_res_tdata),
    .s_axis_math_res_tlast  (s_axis_math_res_tlast),
    .m_axis_p_bfp8_tvalid   (m_axis_p_bfp8_tvalid),
    .m_axis_p_bfp8_tready   (m_axis_p_bfp8_tready),
    .m_axis_p_bfp8_tdata    (m_axis_p_bfp8_tdata),
    .m_axis_p_bfp8_tlast    (m_axis_p_bfp8_tlast),
    .o_sc_wr_en_q           (sc_wr_en_q),
    .o_sc_wr_addr_q         (sc_wr_addr_q),
    .o_sc_wr_h0_q           (sc_wr_h0_q),
    .o_sc_wr_h1_q           (sc_wr_h1_q),
    .o_sc_wr_h2_q           (sc_wr_h2_q),
    .o_sc_wr_h3_q           (sc_wr_h3_q),
    .o_sc_rd_addr_q         (sc_rd_addr_q),
    .o_sc_rd_head_q         (sc_rd_head_q),
    .i_sc_rd_val_q          (sc_rd_val_q),
    .o_alpha_wr_en_q        (alpha_wr_en_q),
    .o_alpha_wr_addr_q      (alpha_wr_addr_q),
    .o_alpha_wr_data_q      (alpha_wr_data_q),
    .o_emax_wr_en_q         (emax_wr_en_q),
    .o_emax_wr_addr_q       (emax_wr_addr_q),
    .o_emax_wr_data_q       (emax_wr_data_q),
    .o_p_wr_en_q            (p_wr_en_q),
    .o_p_wr_bank_q          (p_wr_bank_q),
    .o_p_wr_head_q          (p_wr_head_q),
    .o_p_wr_tok_q           (p_wr_tok_q),
    .o_p_wr_q_q             (p_wr_q_q),
    .o_p_wr_fp_q            (p_wr_fp_q),
    .o_pq_rd_addr_q         (pq_rd_addr_q),
    .i_pq_even_q            (pq_even_q),
    .i_pq_odd_q             (pq_odd_q),
    .o_q_meta_rd_addr_q     (q_meta_rd_addr_q),
    .i_q_alpha_q            (q_alpha_q),
    .i_q_emax_q             (q_emax_q),
    .o_pf_rd_addr_q         (pf_rd_addr_q),
    .i_pf_rd_val_q          (pf_rd_val_q),
    .o_l_meta_rd_addr_q     (l_meta_rd_addr_q),
    .i_l_alpha_q            (l_alpha_q),
    .i_l_tok0_q             (l_tok0_q),
    .o_add_valid_q          (add_valid_q),
    .o_add_a_q              (add_a_q),
    .o_add_b_q              (add_b_q),
    .i_add_sum_q            (add_sum_q),
    .o_mul_valid_q          (mul_valid_q),
    .o_mul_a_q              (mul_a_q),
    .o_mul_b_q              (mul_b_q),
    .i_mul_prod_q           (mul_prod_q)
  );

  airtllm_fa2_sm_mem u_sm_mem (
    .i_clk            (i_clk),
    .i_sc_wr_en       (sc_wr_en_q),
    .i_sc_wr_addr     (sc_wr_addr_q),
    .i_sc_wr_h0       (sc_wr_h0_q),
    .i_sc_wr_h1       (sc_wr_h1_q),
    .i_sc_wr_h2       (sc_wr_h2_q),
    .i_sc_wr_h3       (sc_wr_h3_q),
    .i_sc_rd_addr     (sc_rd_addr_q),
    .i_sc_rd_head     (sc_rd_head_q),
    .o_sc_rd_val_q    (sc_rd_val_q),
    .i_alpha_wr_en    (alpha_wr_en_q),
    .i_alpha_wr_addr  (alpha_wr_addr_q),
    .i_alpha_wr_data  (alpha_wr_data_q),
    .i_emax_wr_en     (emax_wr_en_q),
    .i_emax_wr_addr   (emax_wr_addr_q),
    .i_emax_wr_data   (emax_wr_data_q),
    .i_p_wr_en        (p_wr_en_q),
    .i_p_wr_bank      (p_wr_bank_q),
    .i_p_wr_head      (p_wr_head_q),
    .i_p_wr_tok       (p_wr_tok_q),
    .i_p_wr_q         (p_wr_q_q),
    .i_p_wr_fp        (p_wr_fp_q),
    .i_pq_rd_addr     (pq_rd_addr_q),
    .o_pq_even_q      (pq_even_q),
    .o_pq_odd_q       (pq_odd_q),
    .i_q_meta_rd_addr (q_meta_rd_addr_q),
    .o_q_alpha_q      (q_alpha_q),
    .o_q_emax_q       (q_emax_q),
    .i_pf_rd_addr     (pf_rd_addr_q),
    .o_pf_rd_val_q    (pf_rd_val_q),
    .i_l_meta_rd_addr (l_meta_rd_addr_q),
    .o_l_alpha_q      (l_alpha_q),
    .o_l_tok0_q       (l_tok0_q)
  );

  airtllm_fa2_sm_ops u_sm_ops (
    .i_clk        (i_clk),
    .i_add_valid  (add_valid_q),
    .i_add_a      (add_a_q),
    .i_add_b      (add_b_q),
    .o_add_sum_q  (add_sum_q),
    .i_mul_valid  (mul_valid_q),
    .i_mul_a      (mul_a_q),
    .i_mul_b      (mul_b_q),
    .o_mul_prod_q (mul_prod_q)
  );
endmodule
