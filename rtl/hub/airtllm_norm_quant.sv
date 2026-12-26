// Pure-wiring 3-stage zero-conflict NormQuant top (40 URAM + 4 BRAM, CH=4+OREG, II=1).
// RTL_STRUCTURE: wiring
// RTL_CHILD_INSTANCE_SITES: 3
module airtllm_norm_quant (
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic         i_clk,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic         i_rst_n,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         i_hub_cfg_valid,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic [127:0] i_hub_cfg_word,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         o_nq_busy,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         o_nq_err,
  // Stage-1 3:1 inputs: AllReduce, PS-Emb, MoE-drain
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         s_axis_ar_in_tvalid,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         s_axis_ar_in_tready,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic [127:0] s_axis_ar_in_tdata,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic [3:0]   s_axis_ar_in_tuser,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         s_axis_ar_in_tlast,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         s_axis_emb_in_tvalid,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         s_axis_emb_in_tready,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic [127:0] s_axis_emb_in_tdata,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic [3:0]   s_axis_emb_in_tuser,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         s_axis_emb_in_tlast,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         s_axis_moe_drain_tvalid,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         s_axis_moe_drain_tready,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic [127:0] s_axis_moe_drain_tdata,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic [3:0]   s_axis_moe_drain_tuser,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         s_axis_moe_drain_tlast,
  // Stage-2 boot resident BF16 gamma load
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         s_axis_gamma_rd_tvalid,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         s_axis_gamma_rd_tready,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic [127:0] s_axis_gamma_rd_tdata,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         s_axis_gamma_rd_tlast,
  // Stage-2 -> MoE router normalized token stream
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         m_axis_moe_in_tvalid,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         m_axis_moe_in_tready,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [127:0] m_axis_moe_in_tdata,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [3:0]   m_axis_moe_in_tuser,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         m_axis_moe_in_tlast,
  // Stage-3 MoE 64-row random gather slot & quantized broadcast output to u_hub_xbar
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         i_gather_slot_valid,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic [15:0]  i_gather_slot_id,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         m_axis_act_out_tvalid,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         m_axis_act_out_tready,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [127:0] m_axis_act_out_tdata,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [3:0]   m_axis_act_out_tuser,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         m_axis_act_out_tlast
);
  // Stage-1 -> Stage-2 internal wires.
  logic         s1_busy_q;
  logic         s1_err_q;
  logic         s1_sos_valid_q;
  logic         s2_sos_ready;
  logic [31:0]  s1_sos_fp32_q;
  logic [5:0]   s1_sos_row_idx_q;
  logic         s1_sos_bank_q;
  logic         s2_h_bank_done_q;
  logic         s2_h_rd_bank_q;
  logic         s2_h_rd_en_q;
  logic [8:0]   s2_h_rd_addr_q;
  logic         s1_h_rd_valid_q;
  logic [255:0] s1_h_rd_data_q;

  // Stage-2 -> Stage-3 internal wires.
  logic         s2_busy_q;
  logic         s2_err_q;
  logic         s2_norm_valid_q;
  logic         s3_norm_ready;
  logic [255:0] s2_norm_data_q;
  logic [5:0]   s2_norm_row_idx_q;
  logic         s2_norm_last_q;

  airtllm_nq_res_sos u_nq_res_sos (
    .i_clk                   (i_clk),
    .i_rst_n                 (i_rst_n),
    .i_hub_cfg_valid         (i_hub_cfg_valid),
    .i_hub_cfg_word          (i_hub_cfg_word),
    .o_s1_busy_q             (s1_busy_q),
    .o_s1_err_q              (s1_err_q),
    .s_axis_ar_in_tvalid     (s_axis_ar_in_tvalid),
    .s_axis_ar_in_tready     (s_axis_ar_in_tready),
    .s_axis_ar_in_tdata      (s_axis_ar_in_tdata),
    .s_axis_ar_in_tuser      (s_axis_ar_in_tuser),
    .s_axis_ar_in_tlast      (s_axis_ar_in_tlast),
    .s_axis_emb_in_tvalid    (s_axis_emb_in_tvalid),
    .s_axis_emb_in_tready    (s_axis_emb_in_tready),
    .s_axis_emb_in_tdata     (s_axis_emb_in_tdata),
    .s_axis_emb_in_tuser     (s_axis_emb_in_tuser),
    .s_axis_emb_in_tlast     (s_axis_emb_in_tlast),
    .s_axis_moe_drain_tvalid (s_axis_moe_drain_tvalid),
    .s_axis_moe_drain_tready (s_axis_moe_drain_tready),
    .s_axis_moe_drain_tdata  (s_axis_moe_drain_tdata),
    .s_axis_moe_drain_tuser  (s_axis_moe_drain_tuser),
    .s_axis_moe_drain_tlast  (s_axis_moe_drain_tlast),
    .o_sos_valid_q           (s1_sos_valid_q),
    .i_sos_ready             (s2_sos_ready),
    .o_sos_fp32_q            (s1_sos_fp32_q),
    .o_sos_row_idx_q         (s1_sos_row_idx_q),
    .o_sos_bank_q            (s1_sos_bank_q),
    .i_h_bank_done           (s2_h_bank_done_q),
    .i_h_rd_bank             (s2_h_rd_bank_q),
    .i_h_rd_en               (s2_h_rd_en_q),
    .i_h_rd_addr             (s2_h_rd_addr_q),
    .o_h_rd_valid_q          (s1_h_rd_valid_q),
    .o_h_rd_data_q           (s1_h_rd_data_q)
  );

  airtllm_nq_rsqrt_scale u_nq_rsqrt_scale (
    .i_clk                  (i_clk),
    .i_rst_n                (i_rst_n),
    .i_hub_cfg_valid        (i_hub_cfg_valid),
    .i_hub_cfg_word         (i_hub_cfg_word),
    .o_s2_busy_q            (s2_busy_q),
    .o_s2_err_q             (s2_err_q),
    .s_axis_gamma_rd_tvalid (s_axis_gamma_rd_tvalid),
    .s_axis_gamma_rd_tready (s_axis_gamma_rd_tready),
    .s_axis_gamma_rd_tdata  (s_axis_gamma_rd_tdata),
    .s_axis_gamma_rd_tlast  (s_axis_gamma_rd_tlast),
    .i_sos_valid            (s1_sos_valid_q),
    .o_sos_ready            (s2_sos_ready),
    .i_sos_fp32             (s1_sos_fp32_q),
    .i_sos_row_idx          (s1_sos_row_idx_q),
    .i_sos_bank             (s1_sos_bank_q),
    .o_h_bank_done_q        (s2_h_bank_done_q),
    .o_h_rd_bank_q          (s2_h_rd_bank_q),
    .o_h_rd_en_q            (s2_h_rd_en_q),
    .o_h_rd_addr_q          (s2_h_rd_addr_q),
    .i_h_rd_valid           (s1_h_rd_valid_q),
    .i_h_rd_data            (s1_h_rd_data_q),
    .o_norm_valid_q         (s2_norm_valid_q),
    .i_norm_ready           (s3_norm_ready),
    .o_norm_data_q          (s2_norm_data_q),
    .o_norm_row_idx_q       (s2_norm_row_idx_q),
    .o_norm_last_q          (s2_norm_last_q),
    .m_axis_moe_in_tvalid   (m_axis_moe_in_tvalid),
    .m_axis_moe_in_tready   (m_axis_moe_in_tready),
    .m_axis_moe_in_tdata    (m_axis_moe_in_tdata),
    .m_axis_moe_in_tuser    (m_axis_moe_in_tuser),
    .m_axis_moe_in_tlast    (m_axis_moe_in_tlast)
  );

  airtllm_nq_quant_bcast u_nq_quant_bcast (
    .i_clk                 (i_clk),
    .i_rst_n               (i_rst_n),
    .i_hub_cfg_valid       (i_hub_cfg_valid),
    .i_hub_cfg_word        (i_hub_cfg_word),
    .i_s1_busy             (s1_busy_q),
    .i_s2_busy             (s2_busy_q),
    .i_s1_err              (s1_err_q),
    .i_s2_err              (s2_err_q),
    .o_nq_busy             (o_nq_busy),
    .o_nq_err              (o_nq_err),
    .i_norm_valid          (s2_norm_valid_q),
    .o_norm_ready          (s3_norm_ready),
    .i_norm_data           (s2_norm_data_q),
    .i_norm_row_idx        (s2_norm_row_idx_q),
    .i_norm_last           (s2_norm_last_q),
    .i_gather_slot_valid   (i_gather_slot_valid),
    .i_gather_slot_id      (i_gather_slot_id),
    .m_axis_act_out_tvalid (m_axis_act_out_tvalid),
    .m_axis_act_out_tready (m_axis_act_out_tready),
    .m_axis_act_out_tdata  (m_axis_act_out_tdata),
    .m_axis_act_out_tuser  (m_axis_act_out_tuser),
    .m_axis_act_out_tlast  (m_axis_act_out_tlast)
  );
endmodule
