// Pure-wiring NormQuant Stage-3 quantizer/broadcaster top (frozen boundary).
// RTL_STRUCTURE: wiring
// RTL_CHILD_INSTANCE_SITES: 7
module airtllm_nq_quant_bcast (
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic         i_clk,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         i_rst_n,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         i_hub_cfg_valid,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic [127:0] i_hub_cfg_word,
  // Upstream status aggregation for pure-wiring top wrapper
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         i_s1_busy,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         i_s2_busy,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         i_s1_err,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         i_s2_err,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         o_nq_busy,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         o_nq_err,
  // Stage-2 normalized 8xFP32 input stream
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         i_norm_valid,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         o_norm_ready,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic [255:0] i_norm_data,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic [5:0]   i_norm_row_idx,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         i_norm_last,
  // LFM2.5 MoE 64-row random gather slot interface
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         i_gather_slot_valid,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic [15:0]  i_gather_slot_id,
  // Quantized activation broadcast output to u_hub_xbar
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         m_axis_act_out_tvalid,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         m_axis_act_out_tready,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  output logic [127:0] m_axis_act_out_tdata,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  output logic [3:0]   m_axis_act_out_tuser,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  output logic         m_axis_act_out_tlast
);
  logic         row_wr_en_q;
  logic [13:0]  row_wr_addr_q;
  logic [255:0] row_wr_data_q;
  logic         row_rd_en_q;
  logic [13:0]  row_rd_addr_q;
  logic         row_rd_valid_q;
  logic [255:0] row_rd_data_q;

  logic         soft_clr;
  logic         in_is_gather_q;
  logic         amax_norm_valid;
  logic         amax_norm_bf16;
  logic         amax_norm_half_q;
  logic [16:0]  amax_norm_meta_q;
  logic         amax_gath_valid;
  logic         amax_gath_bf16;
  logic         amax_gath_half_q;
  logic [16:0]  amax_gath_meta_q;
  logic         s0_valid_q;
  logic         s0_bf16_valid_q;
  logic [9:0]   s0_bf16_meta_q;
  logic [255:0] s0_vec_q;
  logic [6:0]   s0_y_wr_addr_q;
  logic         amax16_valid_q;
  logic [31:0]  amax16_fp32_q;
  logic [16:0]  amax16_meta_q;

  logic         y_rd_en_q;
  logic [6:0]   y_rd_addr_q;
  logic         y_rd_valid_q;
  logic [255:0] y_rd_data_q;
  logic         sc_wr_en_q;
  logic [5:0]   sc_wr_addr_q;
  logic [127:0] sc_wr_data_q;
  logic         sc_rd_en_q;
  logic [5:0]   sc_rd_addr_q;
  logic         sc_rd_valid_q;
  logic [127:0] sc_rd_data_q;
  logic         q_wr_en_q;
  logic [8:0]   q_wr_addr_q;
  logic [128:0] q_wr_data_q;
  logic         q_rd_en_q;
  logic [8:0]   q_rd_addr_q;
  logic         q_rd_valid_q;
  logic [128:0] q_rd_data_q;

  logic         sc_valid_q;
  logic [31:0]  amax_fp32_q;
  logic [31:0]  q_inv_fp32_q;
  logic         sc_out_valid_q;
  logic [31:0]  sc_out_fp32_q;
  logic         rom_valid_q;
  logic [8:0]   rom_addr_q;
  logic [7:0]   rom_exp_q;
  logic         rom_zero_q;
  logic         rom_direct_q;
  logic         rcp_out_valid_q;
  logic [31:0]  rcp_out_fp32_q;
  logic         qmul_valid_q;
  logic [255:0] qmul_y_vec_q;
  logic [31:0]  q_inv_sc_q;
  logic         q_out_valid_q;
  logic [255:0] scaled_vec_q;
  logic [10:0]  qmul_meta_q;
  logic         qrne_valid_q;
  logic [63:0]  qrne_i8_q;
  logic [31:0]  qrne_i4_q;
  logic [10:0]  qrne_meta_q;

  airtllm_nq_quant_bcast_core u_core (
    .i_clk                 (i_clk),
    .i_rst_n               (i_rst_n),
    .i_hub_cfg_valid       (i_hub_cfg_valid),
    .i_hub_cfg_word        (i_hub_cfg_word),
    .i_s1_busy             (i_s1_busy),
    .i_s2_busy             (i_s2_busy),
    .i_s1_err              (i_s1_err),
    .i_s2_err              (i_s2_err),
    .o_nq_busy_q           (o_nq_busy),
    .o_nq_err_q            (o_nq_err),
    .i_norm_valid          (i_norm_valid),
    .o_norm_ready          (o_norm_ready),
    .i_norm_data           (i_norm_data),
    .i_norm_row_idx        (i_norm_row_idx),
    .i_norm_last           (i_norm_last),
    .i_gather_slot_valid   (i_gather_slot_valid),
    .i_gather_slot_id      (i_gather_slot_id),
    .m_axis_act_out_tvalid (m_axis_act_out_tvalid),
    .m_axis_act_out_tready (m_axis_act_out_tready),
    .m_axis_act_out_tdata  (m_axis_act_out_tdata),
    .m_axis_act_out_tuser  (m_axis_act_out_tuser),
    .m_axis_act_out_tlast  (m_axis_act_out_tlast),
    .o_row_wr_en_q         (row_wr_en_q),
    .o_row_wr_addr_q       (row_wr_addr_q),
    .o_row_wr_data_q       (row_wr_data_q),
    .o_row_rd_en_q         (row_rd_en_q),
    .o_row_rd_addr_q       (row_rd_addr_q),
    .i_row_rd_valid_q      (row_rd_valid_q),
    .o_amax_soft_clr       (soft_clr),
    .o_in_is_gather_q      (in_is_gather_q),
    .o_amax_norm_valid     (amax_norm_valid),
    .o_amax_norm_bf16      (amax_norm_bf16),
    .o_amax_norm_half_q    (amax_norm_half_q),
    .o_amax_norm_meta_q    (amax_norm_meta_q),
    .o_amax_gath_valid     (amax_gath_valid),
    .o_amax_gath_bf16      (amax_gath_bf16),
    .o_amax_gath_half_q    (amax_gath_half_q),
    .o_amax_gath_meta_q    (amax_gath_meta_q),
    .i_s0_bf16_valid_q     (s0_bf16_valid_q),
    .i_s0_bf16_meta_q      (s0_bf16_meta_q),
    .i_s0_vec_q            (s0_vec_q),
    .i_amax16_valid_q      (amax16_valid_q),
    .i_amax16_fp32_q       (amax16_fp32_q),
    .i_amax16_meta_q       (amax16_meta_q),
    .o_y_rd_en_q           (y_rd_en_q),
    .o_y_rd_addr_q         (y_rd_addr_q),
    .i_y_rd_valid_q        (y_rd_valid_q),
    .i_y_rd_data_q         (y_rd_data_q),
    .o_sc_wr_en_q          (sc_wr_en_q),
    .o_sc_wr_addr_q        (sc_wr_addr_q),
    .o_sc_wr_data_q        (sc_wr_data_q),
    .o_sc_rd_en_q          (sc_rd_en_q),
    .o_sc_rd_addr_q        (sc_rd_addr_q),
    .i_sc_rd_valid_q       (sc_rd_valid_q),
    .i_sc_rd_data_q        (sc_rd_data_q),
    .o_q_wr_en_q           (q_wr_en_q),
    .o_q_wr_addr_q         (q_wr_addr_q),
    .o_q_wr_data_q         (q_wr_data_q),
    .o_q_rd_en_q           (q_rd_en_q),
    .o_q_rd_addr_q         (q_rd_addr_q),
    .i_q_rd_valid_q        (q_rd_valid_q),
    .i_q_rd_data_q         (q_rd_data_q),
    .o_sc_valid_q          (sc_valid_q),
    .o_amax_fp32_q         (amax_fp32_q),
    .o_q_inv_fp32_q        (q_inv_fp32_q),
    .i_sc_valid_q          (sc_out_valid_q),
    .i_sc_fp32_q           (sc_out_fp32_q),
    .o_rom_valid_q         (rom_valid_q),
    .o_rom_addr_q          (rom_addr_q),
    .o_rom_exp_q           (rom_exp_q),
    .o_rom_zero_q          (rom_zero_q),
    .o_rom_direct_q        (rom_direct_q),
    .i_rcp_valid_q         (rcp_out_valid_q),
    .i_rcp_fp32_q          (rcp_out_fp32_q),
    .o_qmul_valid_q        (qmul_valid_q),
    .o_qmul_y_vec_q        (qmul_y_vec_q),
    .o_q_inv_sc_q          (q_inv_sc_q),
    .o_qmul_meta_q         (qmul_meta_q),
    .i_qrne_valid_q        (qrne_valid_q),
    .i_qrne_i8_q           (qrne_i8_q),
    .i_qrne_i4_q           (qrne_i4_q),
    .i_qrne_meta_q         (qrne_meta_q)
  );

  airtllm_nq_amax_pipe u_amax_pipe (
    .i_clk             (i_clk),
    .i_rst_n           (i_rst_n),
    .i_soft_clr        (soft_clr),
    .i_in_is_gather    (in_is_gather_q),
    .i_norm_valid      (amax_norm_valid),
    .i_norm_bf16       (amax_norm_bf16),
    .i_norm_vec        (i_norm_data),
    .i_norm_half       (amax_norm_half_q),
    .i_norm_meta       (amax_norm_meta_q),
    .i_gath_valid      (amax_gath_valid),
    .i_gath_bf16       (amax_gath_bf16),
    .i_gath_vec        (row_rd_data_q),
    .i_gath_half       (amax_gath_half_q),
    .i_gath_meta       (amax_gath_meta_q),
    .o_s0_valid_q      (s0_valid_q),
    .o_s0_bf16_valid_q (s0_bf16_valid_q),
    .o_s0_bf16_meta_q  (s0_bf16_meta_q),
    .o_s0_vec_q        (s0_vec_q),
    .o_s0_y_wr_addr_q  (s0_y_wr_addr_q),
    .o_amax16_valid_q  (amax16_valid_q),
    .o_amax16_fp32_q   (amax16_fp32_q),
    .o_amax16_meta_q   (amax16_meta_q)
  );

  airtllm_nq_s3_bram_bufs u_s3_bram (
    .i_clk           (i_clk),
    .i_rst_n         (i_rst_n),
    .i_y_wr_en       (s0_valid_q),
    .i_y_wr_addr     (s0_y_wr_addr_q),
    .i_y_wr_data     (s0_vec_q),
    .i_y_rd_en       (y_rd_en_q),
    .i_y_rd_addr     (y_rd_addr_q),
    .o_y_rd_valid_q  (y_rd_valid_q),
    .o_y_rd_data_q   (y_rd_data_q),
    .i_sc_wr_en      (sc_wr_en_q),
    .i_sc_wr_addr    (sc_wr_addr_q),
    .i_sc_wr_data    (sc_wr_data_q),
    .i_sc_rd_en      (sc_rd_en_q),
    .i_sc_rd_addr    (sc_rd_addr_q),
    .o_sc_rd_valid_q (sc_rd_valid_q),
    .o_sc_rd_data_q  (sc_rd_data_q),
    .i_q_wr_en       (q_wr_en_q),
    .i_q_wr_addr     (q_wr_addr_q),
    .i_q_wr_data     (q_wr_data_q),
    .i_q_rd_en       (q_rd_en_q),
    .i_q_rd_addr     (q_rd_addr_q),
    .o_q_rd_valid_q  (q_rd_valid_q),
    .o_q_rd_data_q   (q_rd_data_q)
  );

  airtllm_nq_row_uram_16u u_row_uram (
    .i_clk        (i_clk),
    .i_wr_en      (row_wr_en_q),
    .i_wr_addr    (row_wr_addr_q),
    .i_wr_data    (row_wr_data_q),
    .i_rd_en      (row_rd_en_q),
    .i_rd_addr    (row_rd_addr_q),
    .o_rd_valid_q (row_rd_valid_q),
    .o_rd_data_q  (row_rd_data_q)
  );

  airtllm_nq_bf16_rcp_rom u_bf16_rcp_rom (
    .i_clk         (i_clk),
    .i_rst_n       (i_rst_n),
    .i_soft_clr    (soft_clr),
    .i_rom_valid   (rom_valid_q),
    .i_rom_addr    (rom_addr_q),
    .i_sc_exp      (rom_exp_q),
    .i_sc_zero     (rom_zero_q),
    .i_sc_direct   (rom_direct_q),
    .o_rcp_valid_q (rcp_out_valid_q),
    .o_rcp_fp32_q  (rcp_out_fp32_q)
  );

  airtllm_nq_s3_ops u_s3_ops (
    .i_clk          (i_clk),
    .i_sc_valid     (sc_valid_q),
    .i_amax_fp32    (amax_fp32_q),
    .i_q_inv_fp32   (q_inv_fp32_q),
    .o_sc_valid_q   (sc_out_valid_q),
    .o_sc_fp32_q    (sc_out_fp32_q),
    .i_q_valid      (qmul_valid_q),
    .i_y_vec        (qmul_y_vec_q),
    .i_inv_sc       (q_inv_sc_q),
    .o_q_valid_q    (q_out_valid_q),
    .o_scaled_vec_q (scaled_vec_q)
  );

  airtllm_nq_q_rne_pipe u_q_rne_pipe (
    .i_clk          (i_clk),
    .i_rst_n        (i_rst_n),
    .i_soft_clr     (soft_clr),
    .i_q_valid      (q_out_valid_q),
    .i_scaled_vec   (scaled_vec_q),
    .i_meta         (qmul_meta_q),
    .o_qrne_valid_q (qrne_valid_q),
    .o_q_i8_q       (qrne_i8_q),
    .o_q_i4_q       (qrne_i4_q),
    .o_meta_q       (qrne_meta_q)
  );
endmodule
