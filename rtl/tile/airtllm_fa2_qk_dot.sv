// Pure-wiring F-Compact 1x 16-DSP FA-2 QK dot-product top wrapper.
// RTL_STRUCTURE: wiring
// RTL_CHILD_INSTANCE_SITES: 6
module airtllm_fa2_qk_dot (
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic         i_clk,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic         i_rst_n,
  // 1-cycle static pipe configuration broadcast from u_fa_macro_fsm
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         i_pipe_cfg_valid,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic [95:0]  i_pipe_cfg_word,
  // Q-load trigger & completion pulse with u_fa_macro_fsm
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         i_q_load_start,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         o_q_load_done_q,
  // Subordinate BF16 Q read port (muxed to u_act_bf16_buf via u_fa_kv_writer)
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         o_q_bf16_rd_en,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [11:0]  o_q_bf16_rd_addr,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic [127:0] i_q_bf16_rd_data,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         i_q_bf16_rd_valid,
  // 160b (2 K groups/cyc) BFP9 stream from u_fa2_kv_bfp
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         s_axis_qk_bfp_tvalid,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         s_axis_qk_bfp_tready,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic [159:0] s_axis_qk_bfp_tdata,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic [15:0]  s_axis_qk_bfp_tuser,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         s_axis_qk_bfp_tlast,
  // 128b (4-head FP32) score stream to u_fa2_softmax
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         m_axis_qk_score_tvalid,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         m_axis_qk_score_tready,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [127:0] m_axis_qk_score_tdata,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [15:0]  m_axis_qk_score_tuser,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         m_axis_qk_score_tlast
);
  logic               soft_clr_q;
  logic               cfg_gqa_hi_q;
  logic [2:0]         cfg_active_heads_q;

  logic               q_wr_en_q;
  logic [1:0]         q_wr_head_q;
  logic [3:0]         q_wr_grp_b0_q;
  logic [3:0]         q_wr_grp_b1_q;
  logic [3:0]         q_wr_grp_b2_q;
  logic [3:0]         q_wr_grp_b3_q;
  logic               q_wr_g0_b0_q;
  logic               q_wr_g0_b2_q;
  logic [71:0]        q_wr_word_q;
  logic               q_rd_sub_hi_q;
  logic [2:0]         q_rd_pair_q;
  logic [63:0]        mac_q0_q;
  logic [63:0]        mac_q1_q;
  logic [63:0]        mac_q2_q;
  logic [63:0]        mac_q3_q;
  logic [31:0]        mac_q_em_q;

  logic               mac_valid_q;
  logic [71:0]        mac_k_lo_q;
  logic [71:0]        mac_k_hi_q;
  logic               mac_out_valid_q;
  logic signed [20:0] dot_0_q;
  logic signed [20:0] dot_1_q;
  logic signed [20:0] dot_2_q;
  logic signed [20:0] dot_3_q;

  logic               mac_dly_valid_q;
  logic [9:0]         mac_dly_tag_q;
  logic [39:0]        mac_dly_sh_q;
  logic               i21_valid_q;
  logic               i21_slot_last_q;
  logic [3:0]         i21_slot_q;
  logic               i21_tsub_q;
  logic [2:0]         i21_pair_q;
  logic               i21_sub_hi_q;
  logic [63:0]        i21_fp_p0_q;
  logic [63:0]        i21_fp_p1_q;

  logic               gb_rd_en;
  logic [3:0]         gb_rd_slot;
  logic [3:0]         gb_rd_g;
  logic [63:0]        gbank0_s2_q;
  logic [63:0]        gbank1_s2_q;

  logic               add_valid_q;
  logic [31:0]        add_a_l0_q;
  logic [31:0]        add_a_l1_q;
  logic [31:0]        add_a_l2_q;
  logic [31:0]        add_a_l3_q;
  logic [31:0]        add_b_l0_q;
  logic [31:0]        add_b_l1_q;
  logic [31:0]        add_b_l2_q;
  logic [31:0]        add_b_l3_q;
  logic               add_out_valid_q;
  logic [31:0]        add_sum_l0_q;
  logic [31:0]        add_sum_l1_q;
  logic [31:0]        add_sum_l2_q;
  logic [31:0]        add_sum_l3_q;

  logic               mul_valid_q;
  logic [31:0]        mul_a_q;
  logic [31:0]        mul_b_q;
  logic               mul_out_valid_q;
  logic [31:0]        mul_prod_q;

  logic               sc_in_valid_q;
  logic [1:0]         sc_in_lane_q;
  logic [12:0]        sc_in_meta_q;
  logic               sc_pop_q;

  airtllm_fa2_q_bfp8_ram u_q_ram (
    .i_clk            (i_clk),
    .i_wr_en          (q_wr_en_q),
    .i_wr_head        (q_wr_head_q),
    .i_wr_grp_b0      (q_wr_grp_b0_q),
    .i_wr_grp_b1      (q_wr_grp_b1_q),
    .i_wr_grp_b2      (q_wr_grp_b2_q),
    .i_wr_grp_b3      (q_wr_grp_b3_q),
    .i_wr_g0_b0       (q_wr_g0_b0_q),
    .i_wr_g0_b2       (q_wr_g0_b2_q),
    .i_wr_active_heads(cfg_active_heads_q),
    .i_wr_word        (q_wr_word_q),
    .i_rd_gqa_hi      (cfg_gqa_hi_q),
    .i_rd_sub_hi      (q_rd_sub_hi_q),
    .i_rd_pair_idx    (q_rd_pair_q),
    .o_mac_q0_q       (mac_q0_q),
    .o_mac_q1_q       (mac_q1_q),
    .o_mac_q2_q       (mac_q2_q),
    .o_mac_q3_q       (mac_q3_q),
    .o_mac_q_em_q     (mac_q_em_q)
  );

  airtllm_fa2_qk_dot_core u_core (
    .i_clk                (i_clk),
    .i_rst_n              (i_rst_n),
    .i_pipe_cfg_valid     (i_pipe_cfg_valid),
    .i_pipe_cfg_word      (i_pipe_cfg_word),
    .i_q_load_start       (i_q_load_start),
    .o_q_load_done_q      (o_q_load_done_q),
    .o_q_bf16_rd_en       (o_q_bf16_rd_en),
    .o_q_bf16_rd_addr     (o_q_bf16_rd_addr),
    .i_q_bf16_rd_data     (i_q_bf16_rd_data),
    .i_q_bf16_rd_valid    (i_q_bf16_rd_valid),
    .s_axis_qk_bfp_tvalid (s_axis_qk_bfp_tvalid),
    .s_axis_qk_bfp_tready (s_axis_qk_bfp_tready),
    .s_axis_qk_bfp_tdata  (s_axis_qk_bfp_tdata),
    .s_axis_qk_bfp_tuser  (s_axis_qk_bfp_tuser),
    .s_axis_qk_bfp_tlast  (s_axis_qk_bfp_tlast),
    .o_soft_clr_q         (soft_clr_q),
    .o_cfg_gqa_hi_q       (cfg_gqa_hi_q),
    .o_cfg_active_heads_q (cfg_active_heads_q),
    .o_q_wr_en_q          (q_wr_en_q),
    .o_q_wr_head_q        (q_wr_head_q),
    .o_q_wr_grp_b0_q      (q_wr_grp_b0_q),
    .o_q_wr_grp_b1_q      (q_wr_grp_b1_q),
    .o_q_wr_grp_b2_q      (q_wr_grp_b2_q),
    .o_q_wr_grp_b3_q      (q_wr_grp_b3_q),
    .o_q_wr_g0_b0_q       (q_wr_g0_b0_q),
    .o_q_wr_g0_b2_q       (q_wr_g0_b2_q),
    .o_q_wr_word_q        (q_wr_word_q),
    .o_q_rd_sub_hi_q      (q_rd_sub_hi_q),
    .o_q_rd_pair_q        (q_rd_pair_q),
    .i_mac_q_em           (mac_q_em_q),
    .o_mac_valid_q        (mac_valid_q),
    .o_mac_k_lo_q         (mac_k_lo_q),
    .o_mac_k_hi_q         (mac_k_hi_q),
    .o_add_valid_q        (add_valid_q),
    .o_add_a_l0_q         (add_a_l0_q),
    .o_add_a_l1_q         (add_a_l1_q),
    .o_add_a_l2_q         (add_a_l2_q),
    .o_add_a_l3_q         (add_a_l3_q),
    .o_add_b_l0_q         (add_b_l0_q),
    .o_add_b_l1_q         (add_b_l1_q),
    .o_add_b_l2_q         (add_b_l2_q),
    .o_add_b_l3_q         (add_b_l3_q),
    .i_add_valid          (add_out_valid_q),
    .i_add_sum_l0         (add_sum_l0_q),
    .i_add_sum_l1         (add_sum_l1_q),
    .i_add_sum_l2         (add_sum_l2_q),
    .i_add_sum_l3         (add_sum_l3_q),
    .o_mul_valid_q        (mul_valid_q),
    .o_mul_a_q            (mul_a_q),
    .o_mul_b_q            (mul_b_q),
    .o_mac_dly_valid_q    (mac_dly_valid_q),
    .o_mac_dly_tag_q      (mac_dly_tag_q),
    .o_mac_dly_sh_q       (mac_dly_sh_q),
    .i_i21_valid          (i21_valid_q),
    .i_i21_slot_last      (i21_slot_last_q),
    .i_i21_slot           (i21_slot_q),
    .o_gb_rd_en           (gb_rd_en),
    .o_gb_rd_slot         (gb_rd_slot),
    .o_gb_rd_g            (gb_rd_g),
    .i_gbank0_s2          (gbank0_s2_q),
    .i_gbank1_s2          (gbank1_s2_q),
    .o_sc_in_valid_q      (sc_in_valid_q),
    .o_sc_in_lane_q       (sc_in_lane_q),
    .o_sc_in_meta_q       (sc_in_meta_q),
    .i_sc_pop             (sc_pop_q)
  );

  airtllm_fa2_qk_ops u_qk_ops (
    .i_clk          (i_clk),
    .i_mac_valid    (mac_valid_q),
    .i_mac_q0       (mac_q0_q),
    .i_mac_q1       (mac_q1_q),
    .i_mac_q2       (mac_q2_q),
    .i_mac_q3       (mac_q3_q),
    .i_mac_k_lo     (mac_k_lo_q),
    .i_mac_k_hi     (mac_k_hi_q),
    .o_mac_valid_q  (mac_out_valid_q),
    .o_dot_0_q      (dot_0_q),
    .o_dot_1_q      (dot_1_q),
    .o_dot_2_q      (dot_2_q),
    .o_dot_3_q      (dot_3_q),
    .i_add_valid    (add_valid_q),
    .i_add_a_l0     (add_a_l0_q),
    .i_add_a_l1     (add_a_l1_q),
    .i_add_a_l2     (add_a_l2_q),
    .i_add_a_l3     (add_a_l3_q),
    .i_add_b_l0     (add_b_l0_q),
    .i_add_b_l1     (add_b_l1_q),
    .i_add_b_l2     (add_b_l2_q),
    .i_add_b_l3     (add_b_l3_q),
    .o_add_valid_q  (add_out_valid_q),
    .o_add_sum_l0_q (add_sum_l0_q),
    .o_add_sum_l1_q (add_sum_l1_q),
    .o_add_sum_l2_q (add_sum_l2_q),
    .o_add_sum_l3_q (add_sum_l3_q),
    .i_mul_valid    (mul_valid_q),
    .i_mul_a        (mul_a_q),
    .i_mul_b        (mul_b_q),
    .o_mul_valid_q  (mul_out_valid_q),
    .o_mul_prod_q   (mul_prod_q)
  );

  airtllm_fa2_qk_i21_fp32 u_i21_fp32 (
    .i_clk        (i_clk),
    .i_rst_n      (i_rst_n),
    .i_soft_clr   (soft_clr_q),
    .i_mac_valid  (mac_out_valid_q),
    .i_dly_valid  (mac_dly_valid_q),
    .i_tag        (mac_dly_tag_q),
    .i_sh_pack    (mac_dly_sh_q),
    .i_dot_l0     (dot_0_q),
    .i_dot_l1     (dot_1_q),
    .i_dot_l2     (dot_2_q),
    .i_dot_l3     (dot_3_q),
    .o_fp_valid_q (i21_valid_q),
    .o_slot_last_q(i21_slot_last_q),
    .o_slot_q     (i21_slot_q),
    .o_tsub_q     (i21_tsub_q),
    .o_pair_q     (i21_pair_q),
    .o_sub_hi_q   (i21_sub_hi_q),
    .o_fp_p0_q    (i21_fp_p0_q),
    .o_fp_p1_q    (i21_fp_p1_q)
  );

  airtllm_fa2_qk_gbank_ram u_gbank_ram (
    .i_clk        (i_clk),
    .i_cfg_gqa_hi (cfg_gqa_hi_q),
    .i_wr_en      (i21_valid_q),
    .i_wr_slot    (i21_slot_q),
    .i_wr_tsub    (i21_tsub_q),
    .i_wr_pair    (i21_pair_q),
    .i_wr_sub_hi  (i21_sub_hi_q),
    .i_wr_p0      (i21_fp_p0_q),
    .i_wr_p1      (i21_fp_p1_q),
    .i_rd_en      (gb_rd_en),
    .i_rd_slot    (gb_rd_slot),
    .i_rd_g       (gb_rd_g),
    .o_gbank0_s2_q(gbank0_s2_q),
    .o_gbank1_s2_q(gbank1_s2_q)
  );

  airtllm_fa2_qk_sc_fifo u_sc_fifo (
    .i_clk                 (i_clk),
    .i_rst_n               (i_rst_n),
    .i_soft_clr            (soft_clr_q),
    .i_cfg_gqa_hi          (cfg_gqa_hi_q),
    .i_cfg_active_heads    (cfg_active_heads_q),
    .i_mul_valid           (sc_in_valid_q),
    .i_ops_mul_valid       (mul_out_valid_q),
    .i_mul_lane            (sc_in_lane_q),
    .i_mul_meta            (sc_in_meta_q),
    .i_mul_prod            (mul_prod_q),
    .o_sc_pop_q            (sc_pop_q),
    .m_axis_qk_score_tvalid(m_axis_qk_score_tvalid),
    .m_axis_qk_score_tready(m_axis_qk_score_tready),
    .m_axis_qk_score_tdata (m_axis_qk_score_tdata),
    .m_axis_qk_score_tuser (m_axis_qk_score_tuser),
    .m_axis_qk_score_tlast (m_axis_qk_score_tlast)
  );
endmodule
