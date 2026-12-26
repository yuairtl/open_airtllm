// Pure-wiring MoE Gate/Top-4 wrapper (frozen boundary: u_core + u_mem + u_rsqrt_rom + u_gate_ops).
// RTL_STRUCTURE: wiring
// RTL_CHILD_INSTANCE_SITES: 4
module airtllm_moe_gate_topk (
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic         i_clk,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         i_rst_n,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         i_cfg_valid,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic [127:0] i_cfg_word,
  // Router logit stream (TUSER_MOE_GATE, 8 beats x 4xFP32 per row)
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         s_axis_gate_tvalid,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         s_axis_gate_tready,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic [127:0] s_axis_gate_tdata,
  // Expert bias preload stream (8 beats x 4xFP32 = 32 experts)
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         s_axis_bias_rd_tvalid,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         s_axis_bias_rd_tready,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic [127:0] s_axis_bias_rd_tdata,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         s_axis_bias_rd_tlast,
  // Route event word to u_desc_seq
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [31:0]  o_moe_route_evt,
  // Gather slot stream to u_norm_quant
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         o_gather_slot_valid_q,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  output logic [15:0]  o_gather_slot_id_q,
  // Handshake and chunk table load to u_moe_scat_drain
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         o_layer_clear_q,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         o_chunk_wr_en_q,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  output logic [5:0]   o_chunk_wr_idx_q,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  output logic [5:0]   o_chunk_wr_row_q,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  output logic [31:0]  o_chunk_wr_wgt_q,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         o_scat_start_q,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  output logic [6:0]   o_scat_rows_q,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         o_drain_start_q,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         i_scat_chunk_done,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         i_drain_done,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         i_scat_err
);
  logic         bias_wr_en_q;
  logic [2:0]   bias_wr_addr_q;
  logic [127:0] bias_wr_data_q;
  logic [4:0]   bias_rd_exp_q;
  logic [31:0]  bias_rd_q;
  logic         cnt_wr_en_q;
  logic [4:0]   cnt_wr_addr_q;
  logic [6:0]   cnt_wr_data_q;
  logic [4:0]   cnt_rd_addr_q;
  logic [6:0]   cnt_rd_q;
  logic         bkt_wr_en_q;
  logic [10:0]  bkt_wr_addr_q;
  logic [7:0]   bkt_wr_data_q;
  logic [10:0]  bkt_rd_addr_q;
  logic [7:0]   bkt_rd_q;
  logic         wgt_wr_en_q;
  logic [7:0]   wgt_wr_addr_q;
  logic [31:0]  wgt_wr_data_q;
  logic [7:0]   wgt_rd_addr_q;
  logic [31:0]  wgt_rd_q;

  logic         l2e_valid_q;
  logic [31:0]  neg_logit_q;
  logic         l2e_out_valid_q;
  logic [31:0]  x_l2e_q;
  logic         prep_valid_q;
  logic [31:0]  c0_q;
  logic [31:0]  c1_q;
  logic [31:0]  c2_q;
  logic [31:0]  df_q;
  logic [8:0]   int_k_q;
  logic [1:0]   clamp_q;
  logic         h1_valid_q;
  logic [31:0]  h1_prod_q;
  logic [31:0]  a1_c1_q;
  logic         a1_valid_q;
  logic [31:0]  a1_sum_q;
  logic [31:0]  h2_df_q;
  logic         h2_valid_q;
  logic [31:0]  h2_prod_q;
  logic [31:0]  a2_c0_q;
  logic         a2_valid_q;
  logic [31:0]  a2_poly_q;
  logic         den_valid_q;
  logic [31:0]  exp2_val_q;
  logic         den_out_valid_q;
  logic [31:0]  den_sum_q;
  logic         rom_soft_clr;
  logic         rom_valid_q;
  logic [30:0]  rom_mag_q;
  logic         nr_valid_q;
  logic [31:0]  y_seed_q;
  logic [31:0]  half_x_q;
  logic         rcp_out_valid_q;
  logic [31:0]  rcp_raw_q;
  logic         add_valid_q;
  logic [31:0]  add_a_q;
  logic [31:0]  add_b_q;
  logic         add_out_valid_q;
  logic [31:0]  add_sum_q;
  logic         mul_valid_q;
  logic [31:0]  mul_a_q;
  logic [31:0]  mul_b_q;
  logic         mul_out_valid_q;
  logic [31:0]  mul_prod_q;

  airtllm_moe_gate_topk_core u_core (
    .i_clk                 (i_clk),
    .i_rst_n               (i_rst_n),
    .i_cfg_valid           (i_cfg_valid),
    .i_cfg_word            (i_cfg_word),
    .s_axis_gate_tvalid    (s_axis_gate_tvalid),
    .s_axis_gate_tready    (s_axis_gate_tready),
    .s_axis_gate_tdata     (s_axis_gate_tdata),
    .s_axis_bias_rd_tvalid (s_axis_bias_rd_tvalid),
    .s_axis_bias_rd_tready (s_axis_bias_rd_tready),
    .s_axis_bias_rd_tdata  (s_axis_bias_rd_tdata),
    .s_axis_bias_rd_tlast  (s_axis_bias_rd_tlast),
    .o_moe_route_evt_q     (o_moe_route_evt),
    .o_gather_slot_valid_q (o_gather_slot_valid_q),
    .o_gather_slot_id_q    (o_gather_slot_id_q),
    .o_layer_clear_q       (o_layer_clear_q),
    .o_chunk_wr_en_q       (o_chunk_wr_en_q),
    .o_chunk_wr_idx_q      (o_chunk_wr_idx_q),
    .o_chunk_wr_row_q      (o_chunk_wr_row_q),
    .o_chunk_wr_wgt_q      (o_chunk_wr_wgt_q),
    .o_scat_start_q        (o_scat_start_q),
    .o_scat_rows_q         (o_scat_rows_q),
    .o_drain_start_q       (o_drain_start_q),
    .i_scat_chunk_done     (i_scat_chunk_done),
    .i_drain_done          (i_drain_done),
    .i_scat_err            (i_scat_err),
    .o_bias_wr_en_q        (bias_wr_en_q),
    .o_bias_wr_addr_q      (bias_wr_addr_q),
    .o_bias_wr_data_q      (bias_wr_data_q),
    .o_bias_rd_exp_q       (bias_rd_exp_q),
    .i_bias_rd_q           (bias_rd_q),
    .o_cnt_wr_en_q         (cnt_wr_en_q),
    .o_cnt_wr_addr_q       (cnt_wr_addr_q),
    .o_cnt_wr_data_q       (cnt_wr_data_q),
    .o_cnt_rd_addr_q       (cnt_rd_addr_q),
    .i_cnt_rd_q            (cnt_rd_q),
    .o_bkt_wr_en_q         (bkt_wr_en_q),
    .o_bkt_wr_addr_q       (bkt_wr_addr_q),
    .o_bkt_wr_data_q       (bkt_wr_data_q),
    .o_bkt_rd_addr_q       (bkt_rd_addr_q),
    .i_bkt_rd_q            (bkt_rd_q),
    .o_wgt_wr_en_q         (wgt_wr_en_q),
    .o_wgt_wr_addr_q       (wgt_wr_addr_q),
    .o_wgt_wr_data_q       (wgt_wr_data_q),
    .o_wgt_rd_addr_q       (wgt_rd_addr_q),
    .i_wgt_rd_q            (wgt_rd_q),
    .o_l2e_valid_q         (l2e_valid_q),
    .o_neg_logit_q         (neg_logit_q),
    .i_c0_q                (c0_q),
    .i_c1_q                (c1_q),
    .i_df_q                (df_q),
    .i_int_k_q             (int_k_q),
    .i_clamp_q             (clamp_q),
    .o_a1_c1_q             (a1_c1_q),
    .o_h2_df_q             (h2_df_q),
    .o_a2_c0_q             (a2_c0_q),
    .i_a2_valid_q          (a2_valid_q),
    .i_a2_poly_q           (a2_poly_q),
    .o_den_valid_q         (den_valid_q),
    .o_exp2_val_q          (exp2_val_q),
    .i_den_valid_q         (den_out_valid_q),
    .i_den_sum_q           (den_sum_q),
    .o_rom_soft_clr        (rom_soft_clr),
    .o_rom_valid_q         (rom_valid_q),
    .o_rom_mag_q           (rom_mag_q),
    .i_rcp_valid_q         (rcp_out_valid_q),
    .i_rcp_raw_q           (rcp_raw_q),
    .o_add_valid_q         (add_valid_q),
    .o_add_a_q             (add_a_q),
    .o_add_b_q             (add_b_q),
    .i_add_valid_q         (add_out_valid_q),
    .i_add_sum_q           (add_sum_q),
    .o_mul_valid_q         (mul_valid_q),
    .o_mul_a_q             (mul_a_q),
    .o_mul_b_q             (mul_b_q),
    .i_mul_valid_q         (mul_out_valid_q),
    .i_mul_prod_q          (mul_prod_q)
  );

  airtllm_moe_gate_mem u_mem (
    .i_clk          (i_clk),
    .i_bias_wr_en   (bias_wr_en_q),
    .i_bias_wr_addr (bias_wr_addr_q),
    .i_bias_wr_data (bias_wr_data_q),
    .i_bias_rd_exp  (bias_rd_exp_q),
    .o_bias_rd_q    (bias_rd_q),
    .i_cnt_wr_en    (cnt_wr_en_q),
    .i_cnt_wr_addr  (cnt_wr_addr_q),
    .i_cnt_wr_data  (cnt_wr_data_q),
    .i_cnt_rd_addr  (cnt_rd_addr_q),
    .o_cnt_rd_q     (cnt_rd_q),
    .i_bkt_wr_en    (bkt_wr_en_q),
    .i_bkt_wr_addr  (bkt_wr_addr_q),
    .i_bkt_wr_data  (bkt_wr_data_q),
    .i_bkt_rd_addr  (bkt_rd_addr_q),
    .o_bkt_rd_q     (bkt_rd_q),
    .i_wgt_wr_en    (wgt_wr_en_q),
    .i_wgt_wr_addr  (wgt_wr_addr_q),
    .i_wgt_wr_data  (wgt_wr_data_q),
    .i_wgt_rd_addr  (wgt_rd_addr_q),
    .o_wgt_rd_q     (wgt_rd_q)
  );

  airtllm_moe_rsqrt_seed_rom u_rsqrt_rom (
    .i_clk        (i_clk),
    .i_rst_n      (i_rst_n),
    .i_soft_clr   (rom_soft_clr),
    .i_rom_valid  (rom_valid_q),
    .i_safe_mag   (rom_mag_q),
    .o_nr_valid_q (nr_valid_q),
    .o_y_seed_q   (y_seed_q),
    .o_half_x_q   (half_x_q)
  );

  airtllm_moe_gate_ops u_gate_ops (
    .i_clk          (i_clk),
    .i_l2e_valid    (l2e_valid_q),
    .i_neg_logit    (neg_logit_q),
    .o_l2e_valid_q  (l2e_out_valid_q),
    .o_x_l2e_q      (x_l2e_q),
    .i_prep_valid   (l2e_out_valid_q),
    .i_prep_x       (x_l2e_q),
    .o_prep_valid_q (prep_valid_q),
    .o_c0_q         (c0_q),
    .o_c1_q         (c1_q),
    .o_c2_q         (c2_q),
    .o_df_q         (df_q),
    .o_int_k_q      (int_k_q),
    .o_clamp_q      (clamp_q),
    .i_h1_valid     (prep_valid_q),
    .i_h1_df        (df_q),
    .i_h1_c2        (c2_q),
    .o_h1_valid_q   (h1_valid_q),
    .o_h1_prod_q    (h1_prod_q),
    .i_a1_valid     (h1_valid_q),
    .i_a1_c1        (a1_c1_q),
    .i_a1_prod      (h1_prod_q),
    .o_a1_valid_q   (a1_valid_q),
    .o_a1_sum_q     (a1_sum_q),
    .i_h2_valid     (a1_valid_q),
    .i_h2_df        (h2_df_q),
    .i_h2_a1        (a1_sum_q),
    .o_h2_valid_q   (h2_valid_q),
    .o_h2_prod_q    (h2_prod_q),
    .i_a2_valid     (h2_valid_q),
    .i_a2_c0        (a2_c0_q),
    .i_a2_prod      (h2_prod_q),
    .o_a2_valid_q   (a2_valid_q),
    .o_a2_poly_q    (a2_poly_q),
    .i_den_valid    (den_valid_q),
    .i_exp2_val     (exp2_val_q),
    .o_den_valid_q  (den_out_valid_q),
    .o_den_sum_q    (den_sum_q),
    .i_nr_valid     (nr_valid_q),
    .i_y_seed       (y_seed_q),
    .i_half_x       (half_x_q),
    .o_rcp_valid_q  (rcp_out_valid_q),
    .o_rcp_raw_q    (rcp_raw_q),
    .i_add_valid    (add_valid_q),
    .i_add_a        (add_a_q),
    .i_add_b        (add_b_q),
    .o_add_valid_q  (add_out_valid_q),
    .o_add_sum_q    (add_sum_q),
    .i_mul_valid    (mul_valid_q),
    .i_mul_a        (mul_a_q),
    .i_mul_b        (mul_b_q),
    .o_mul_valid_q  (mul_out_valid_q),
    .o_mul_prod_q   (mul_prod_q)
  );
endmodule
