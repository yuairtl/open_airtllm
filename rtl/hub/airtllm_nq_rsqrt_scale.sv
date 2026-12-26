// Pure-wiring Stage-2 NormQuant wrapper (core + 8U BF16 gamma + FP32 s2_ops).
// RTL_STRUCTURE: wiring
// RTL_CHILD_INSTANCE_SITES: 4
module airtllm_nq_rsqrt_scale (
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic         i_clk,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic         i_rst_n,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         i_hub_cfg_valid,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic [127:0] i_hub_cfg_word,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         o_s2_busy_q,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         o_s2_err_q,
  // Boot-resident BF16 gamma load stream (8xBF16 = 128b/cyc)
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         s_axis_gamma_rd_tvalid,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         s_axis_gamma_rd_tready,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic [127:0] s_axis_gamma_rd_tdata,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         s_axis_gamma_rd_tlast,
  // Stage-1 SoS handshake and 4-BRAM ping-pong h_buf read interface
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         i_sos_valid,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         o_sos_ready,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic [31:0]  i_sos_fp32,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic [5:0]   i_sos_row_idx,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         i_sos_bank,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         o_h_bank_done_q,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         o_h_rd_bank_q,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         o_h_rd_en_q,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [8:0]   o_h_rd_addr_q,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         i_h_rd_valid,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic [255:0] i_h_rd_data,
  // Normalized 8xFP32 output stream to Stage-3
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         o_norm_valid_q,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         i_norm_ready,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [255:0] o_norm_data_q,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [5:0]   o_norm_row_idx_q,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         o_norm_last_q,
  // Optional 4xFP32 normalized token stream to MoE router
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         m_axis_moe_in_tvalid,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         m_axis_moe_in_tready,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [127:0] m_axis_moe_in_tdata,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [3:0]   m_axis_moe_in_tuser,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         m_axis_moe_in_tlast
);
  logic         gm_wr_en_q;
  logic [13:0]  gm_wr_addr_q;
  logic [127:0] gm_wr_data_q;
  logic         gm_rd_en_q;
  logic [13:0]  gm_rd_addr_q;
  /* verilator lint_off UNUSEDSIGNAL */
  logic         gm_rd_valid_q;
  /* verilator lint_on UNUSEDSIGNAL */
  logic [127:0] gm_rd_data_q;

  logic         var_valid_q;
  logic [31:0]  mean_sq_in_q;
  logic [31:0]  rms_eps_fp32_q;
  logic         var_out_valid_q;
  logic [31:0]  var_fp32_q;
  logic         rom_soft_clr;
  logic         rom_valid_q;
  logic [6:0]   rom_idx_q;
  logic [8:0]   rom_q_half_q;
  logic [31:0]  rom_in_half_x_q;
  logic         rom_nr_valid_q;
  logic [31:0]  rom_y_seed_q;
  logic [31:0]  rom_half_x_q;
  logic         nr_in_valid_q;
  logic [31:0]  nr_y_in_q;
  logic [31:0]  nr_hx_in_q;
  logic         nr_out_valid_q;
  logic [31:0]  nr_y_out_q;
  logic [31:0]  nr_hx_out_q;
  logic         h_valid_q;
  logic [255:0] h_vec_q;
  logic [31:0]  inv_rms_q;
  logic         hnorm_valid_q;
  logic [255:0] hnorm_vec_q;
  logic         y_valid_q;
  logic [255:0] y_vec_q;

  // Child 1: Behavioral Stage-2 control, NR prep, and single-write output FIFO core.
  airtllm_nq_rsqrt_scale_core u_core (
    .i_clk                  (i_clk),
    .i_rst_n                (i_rst_n),
    .i_hub_cfg_valid        (i_hub_cfg_valid),
    .i_hub_cfg_word         (i_hub_cfg_word),
    .o_s2_busy_q            (o_s2_busy_q),
    .o_s2_err_q             (o_s2_err_q),
    .s_axis_gamma_rd_tvalid (s_axis_gamma_rd_tvalid),
    .s_axis_gamma_rd_tready (s_axis_gamma_rd_tready),
    .s_axis_gamma_rd_tdata  (s_axis_gamma_rd_tdata),
    .s_axis_gamma_rd_tlast  (s_axis_gamma_rd_tlast),
    .i_sos_valid            (i_sos_valid),
    .o_sos_ready            (o_sos_ready),
    .i_sos_fp32             (i_sos_fp32),
    .i_sos_row_idx          (i_sos_row_idx),
    .i_sos_bank             (i_sos_bank),
    .o_h_bank_done_q        (o_h_bank_done_q),
    .o_h_rd_bank_q          (o_h_rd_bank_q),
    .o_h_rd_en_q            (o_h_rd_en_q),
    .o_h_rd_addr_q          (o_h_rd_addr_q),
    .i_h_rd_valid           (i_h_rd_valid),
    .i_h_rd_data            (i_h_rd_data),
    .o_norm_valid_q         (o_norm_valid_q),
    .i_norm_ready           (i_norm_ready),
    .o_norm_data_q          (o_norm_data_q),
    .o_norm_row_idx_q       (o_norm_row_idx_q),
    .o_norm_last_q          (o_norm_last_q),
    .m_axis_moe_in_tvalid   (m_axis_moe_in_tvalid),
    .m_axis_moe_in_tready   (m_axis_moe_in_tready),
    .m_axis_moe_in_tdata    (m_axis_moe_in_tdata),
    .m_axis_moe_in_tuser    (m_axis_moe_in_tuser),
    .m_axis_moe_in_tlast    (m_axis_moe_in_tlast),
    .o_gm_wr_en_q           (gm_wr_en_q),
    .o_gm_wr_addr_q         (gm_wr_addr_q),
    .o_gm_wr_data_q         (gm_wr_data_q),
    .o_gm_rd_en_q           (gm_rd_en_q),
    .o_gm_rd_addr_q         (gm_rd_addr_q),
    .i_mean_valid_q         (hnorm_valid_q),
    .i_mean_sq_q            (hnorm_vec_q[31:0]),
    .o_var_valid_q          (var_valid_q),
    .o_mean_sq_in_q         (mean_sq_in_q),
    .o_rms_eps_fp32_q       (rms_eps_fp32_q),
    .i_var_valid_q          (var_out_valid_q),
    .i_var_fp32_q           (var_fp32_q),
    .o_rom_soft_clr         (rom_soft_clr),
    .o_rom_valid_q          (rom_valid_q),
    .o_rom_idx_q            (rom_idx_q),
    .o_rom_q_half_q         (rom_q_half_q),
    .o_rom_half_x_q         (rom_in_half_x_q),
    .i_rom_nr_valid_q       (rom_nr_valid_q),
    .i_rom_y_seed_q         (rom_y_seed_q),
    .i_rom_half_x_q         (rom_half_x_q),
    .o_nr_valid_q           (nr_in_valid_q),
    .o_nr_y_in_q            (nr_y_in_q),
    .o_nr_hx_in_q           (nr_hx_in_q),
    .i_nr_valid_q           (nr_out_valid_q),
    .i_nr_y_out_q           (nr_y_out_q),
    .i_nr_hx_out_q          (nr_hx_out_q),
    .o_h_valid_q            (h_valid_q),
    .o_h_vec_q              (h_vec_q),
    .o_inv_rms_q            (inv_rms_q),
    .i_y_valid_q            (y_valid_q),
    .i_y_vec_q              (y_vec_q)
  );

  // Child 2: 8-URAM288 (16384x128b) CH=4+OREG resident BF16 gamma table.
  airtllm_nq_rsqrt_scale_gamma u_gamma_mem (
    .i_clk        (i_clk),
    .i_wr_en      (gm_wr_en_q),
    .i_wr_addr    (gm_wr_addr_q),
    .i_wr_data    (gm_wr_data_q),
    .i_rd_en      (gm_rd_en_q),
    .i_rd_addr    (gm_rd_addr_q),
    .o_rd_valid_q (gm_rd_valid_q),
    .o_rd_data_q  (gm_rd_data_q)
  );

  // Child 3: 3-cycle RAMB18E2 RSQRT_SEED_LUT ROM (DOA_REG=1, 0 comb LUTROM / MUXF8).
  airtllm_nq_rsqrt_seed_rom u_rsqrt_rom (
    .i_clk        (i_clk),
    .i_rst_n      (i_rst_n),
    .i_soft_clr   (rom_soft_clr),
    .i_rom_valid  (rom_valid_q),
    .i_rom_idx    (rom_idx_q),
    .i_rom_q_half (rom_q_half_q),
    .i_rom_half_x (rom_in_half_x_q),
    .o_nr_valid_q (rom_nr_valid_q),
    .o_y_seed_q   (rom_y_seed_q),
    .o_half_x_q   (rom_half_x_q)
  );

  // Child 4: Stage-2 FP32 operator bank (hnorm_vec_q aligns 5c directly with gm_rd_data_q).
  airtllm_nq_s2_ops u_s2_ops (
    .i_clk           (i_clk),
    .i_var_valid     (var_valid_q),
    .i_mean_sq_in    (mean_sq_in_q),
    .i_rms_eps_fp32  (rms_eps_fp32_q),
    .o_var_valid_q   (var_out_valid_q),
    .o_var_fp32_q    (var_fp32_q),
    .i_nr_valid      (nr_in_valid_q),
    .i_y_in          (nr_y_in_q),
    .i_half_x_in     (nr_hx_in_q),
    .o_nr_valid_q    (nr_out_valid_q),
    .o_y_out_q       (nr_y_out_q),
    .o_half_x_out_q  (nr_hx_out_q),
    .i_h_valid       (h_valid_q),
    .i_h_vec         (h_vec_q),
    .i_inv_rms       (inv_rms_q),
    .o_hnorm_valid_q (hnorm_valid_q),
    .o_hnorm_vec_q   (hnorm_vec_q),
    .i_y_valid       (hnorm_valid_q),
    .i_hnorm_in      (hnorm_vec_q),
    .i_gamma_bf16    (gm_rd_data_q),
    .o_y_valid_q     (y_valid_q),
    .o_y_vec_q       (y_vec_q)
  );
endmodule
