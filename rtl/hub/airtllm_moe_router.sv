// Pure structural 16-URAM MoE Router top: cfg/demux core + 6-state gate/top4 + 4-state scatter.
// RTL_STRUCTURE: wiring
// RTL_CHILD_INSTANCE_SITES: 3
module airtllm_moe_router (
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic         i_clk,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic         i_rst_n,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         i_hub_cfg_valid,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic [127:0] i_hub_cfg_word,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         s_axis_tok_in_tvalid,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         s_axis_tok_in_tready,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic [127:0] s_axis_tok_in_tdata,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic [3:0]   s_axis_tok_in_tuser,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         s_axis_tok_in_tlast,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         m_axis_tok_out_tvalid,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         m_axis_tok_out_tready,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [127:0] m_axis_tok_out_tdata,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [3:0]   m_axis_tok_out_tuser,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         m_axis_tok_out_tlast,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [31:0]  o_moe_route_evt,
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
  output logic         m_axis_res_drain_tvalid,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         m_axis_res_drain_tready,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [127:0] m_axis_res_drain_tdata,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [3:0]   m_axis_res_drain_tuser,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         m_axis_res_drain_tlast,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         o_gather_slot_valid,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [15:0]  o_gather_slot_id,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         s_axis_bias_rd_tvalid,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         s_axis_bias_rd_tready,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic [127:0] s_axis_bias_rd_tdata,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         s_axis_bias_rd_tlast
);
  logic         cfg_valid_q;
  logic [127:0] cfg_word_q;
  logic         s_gate_axis_tvalid;
  logic         s_gate_axis_tready;
  logic         s_exp_axis_tvalid;
  logic         s_exp_axis_tready;
  logic         layer_clear_q;
  logic         chunk_wr_en_q;
  logic [5:0]   chunk_wr_idx_q;
  logic [5:0]   chunk_wr_row_q;
  logic [31:0]  chunk_wr_wgt_q;
  logic         scat_start_q;
  logic [6:0]   scat_rows_q;
  logic         drain_start_q;
  logic         scat_chunk_done_q;
  logic         drain_done_q;
  logic         scat_err_q;

  // Child 1: Behavioral core (Stage-2 local reset, 1-stage hub_cfg shadow, AR tuser demux).
  airtllm_moe_router_core u_core (
    .i_clk               (i_clk),
    .i_rst_n             (i_rst_n),
    .i_hub_cfg_valid     (i_hub_cfg_valid),
    .i_hub_cfg_word      (i_hub_cfg_word),
    .o_cfg_valid_q       (cfg_valid_q),
    .o_cfg_word_q        (cfg_word_q),
    .s_axis_ar_in_tvalid (s_axis_ar_in_tvalid),
    .s_axis_ar_in_tready (s_axis_ar_in_tready),
    .s_axis_ar_in_tuser  (s_axis_ar_in_tuser),
    .s_axis_ar_in_tlast  (s_axis_ar_in_tlast),
    .m_axis_gate_tvalid  (s_gate_axis_tvalid),
    .m_axis_gate_tready  (s_gate_axis_tready),
    .m_axis_exp_tvalid   (s_exp_axis_tvalid),
    .m_axis_exp_tready   (s_exp_axis_tready)
  );

  // Child 2: 6-state Gate Sigmoid + 1-expert/cyc Top-4 + 1-cyc empty skip + 42-row chunker.
  airtllm_moe_gate_topk u_moe_gate_topk (
    .i_clk                 (i_clk),
    .i_rst_n               (i_rst_n),
    .i_cfg_valid           (cfg_valid_q),
    .i_cfg_word            (cfg_word_q),
    .s_axis_gate_tvalid    (s_gate_axis_tvalid),
    .s_axis_gate_tready    (s_gate_axis_tready),
    .s_axis_gate_tdata     (s_axis_ar_in_tdata),
    .s_axis_bias_rd_tvalid (s_axis_bias_rd_tvalid),
    .s_axis_bias_rd_tready (s_axis_bias_rd_tready),
    .s_axis_bias_rd_tdata  (s_axis_bias_rd_tdata),
    .s_axis_bias_rd_tlast  (s_axis_bias_rd_tlast),
    .o_moe_route_evt       (o_moe_route_evt),
    .o_gather_slot_valid_q (o_gather_slot_valid),
    .o_gather_slot_id_q    (o_gather_slot_id),
    .o_layer_clear_q       (layer_clear_q),
    .o_chunk_wr_en_q       (chunk_wr_en_q),
    .o_chunk_wr_idx_q      (chunk_wr_idx_q),
    .o_chunk_wr_row_q      (chunk_wr_row_q),
    .o_chunk_wr_wgt_q      (chunk_wr_wgt_q),
    .o_scat_start_q        (scat_start_q),
    .o_scat_rows_q         (scat_rows_q),
    .o_drain_start_q       (drain_start_q),
    .i_scat_chunk_done     (scat_chunk_done_q),
    .i_drain_done          (drain_done_q),
    .i_scat_err            (scat_err_q)
  );

  // Child 3: 4-state 16-URAM CH=4+OREG Scatter-Add (8c SRL16E RMW) + Drain + Token slice.
  airtllm_moe_scat_drain u_moe_scat_drain (
    .i_clk                   (i_clk),
    .i_rst_n                 (i_rst_n),
    .i_cfg_valid             (cfg_valid_q),
    .i_cfg_word              (cfg_word_q),
    .i_layer_clear           (layer_clear_q),
    .i_chunk_wr_en           (chunk_wr_en_q),
    .i_chunk_wr_idx          (chunk_wr_idx_q),
    .i_chunk_wr_row          (chunk_wr_row_q),
    .i_chunk_wr_wgt          (chunk_wr_wgt_q),
    .i_scat_start            (scat_start_q),
    .i_scat_rows             (scat_rows_q),
    .i_drain_start           (drain_start_q),
    .o_scat_chunk_done_q     (scat_chunk_done_q),
    .o_drain_done_q          (drain_done_q),
    .o_scat_err_q            (scat_err_q),
    .s_axis_exp_tvalid       (s_exp_axis_tvalid),
    .s_axis_exp_tready       (s_exp_axis_tready),
    .s_axis_exp_tdata        (s_axis_ar_in_tdata),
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
    .m_axis_res_drain_tlast  (m_axis_res_drain_tlast)
  );
endmodule
