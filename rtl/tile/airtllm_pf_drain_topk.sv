// Pure wiring wrapper connecting Post-Fuse drain core to 1-comparator TopK-16 engine.
// RTL_STRUCTURE: wiring
// RTL_CHILD_INSTANCE_SITES: 2
module airtllm_pf_drain_topk (
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic         i_clk,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic         i_rst_n,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         i_pf_ctrl_valid,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic [63:0]  i_pf_ctrl_word,
  // Single monotonic 128-bit direct stream from folded u_pf_deq
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         i_direct_valid,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic [127:0] i_direct_data,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         i_direct_last,
  // Row-buffer 128-bit read interface (fixed 2-cycle read latency)
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         i_row_store_done,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         o_drain_rd_en_q,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [11:0]  o_drain_rd_addr_q,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic [127:0] i_drain_rd_data,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         i_drain_rd_valid,
  // FA-2 2:1 direct bypass AXI-Stream input
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         s_axis_fa_in_tvalid,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         s_axis_fa_in_tready,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic [127:0] s_axis_fa_in_tdata,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic [3:0]   s_axis_fa_in_tuser,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         s_axis_fa_in_tlast,
  // Upstream submodule busy and error aggregation
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         i_deq_busy,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         i_row_buf_busy,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         i_deq_err,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         i_row_buf_err,
  // Result AXI-Stream output
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         m_axis_res_tvalid,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         m_axis_res_tready,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [127:0] m_axis_res_tdata,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [3:0]   m_axis_res_tuser,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         m_axis_res_tlast,
  // Top-level status outputs
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         o_pf_drain_idle_q,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         o_pf_err_q
);
  logic         tk_clear;
  logic         tk_cand_valid;
  logic         tk_cand_ready;
  logic [31:0]  tk_cand_key;
  logic         tk_cand_nz;
  logic [17:0]  tk_cand_id;
  logic         tk_cand_last;
  logic         tk_out_valid;
  logic         tk_out_ready;
  logic [127:0] tk_out_data;
  logic         tk_out_last;
  logic         tk_busy;

  airtllm_pf_drain_core u_drain_core (
    .i_clk               (i_clk),
    .i_rst_n             (i_rst_n),
    .i_pf_ctrl_valid     (i_pf_ctrl_valid),
    .i_pf_ctrl_word      (i_pf_ctrl_word),
    .i_direct_valid      (i_direct_valid),
    .i_direct_data       (i_direct_data),
    .i_direct_last       (i_direct_last),
    .i_row_store_done    (i_row_store_done),
    .o_drain_rd_en_q     (o_drain_rd_en_q),
    .o_drain_rd_addr_q   (o_drain_rd_addr_q),
    .i_drain_rd_data     (i_drain_rd_data),
    .i_drain_rd_valid    (i_drain_rd_valid),
    .s_axis_fa_in_tvalid (s_axis_fa_in_tvalid),
    .s_axis_fa_in_tready (s_axis_fa_in_tready),
    .s_axis_fa_in_tdata  (s_axis_fa_in_tdata),
    .s_axis_fa_in_tuser  (s_axis_fa_in_tuser),
    .s_axis_fa_in_tlast  (s_axis_fa_in_tlast),
    .o_tk_clear_q        (tk_clear),
    .o_tk_cand_valid_q   (tk_cand_valid),
    .i_tk_cand_ready     (tk_cand_ready),
    .o_tk_cand_key_q     (tk_cand_key),
    .o_tk_cand_nz_q      (tk_cand_nz),
    .o_tk_cand_id_q      (tk_cand_id),
    .o_tk_cand_last_q    (tk_cand_last),
    .i_tk_out_valid      (tk_out_valid),
    .o_tk_out_ready      (tk_out_ready),
    .i_tk_out_data       (tk_out_data),
    .i_tk_out_last       (tk_out_last),
    .i_tk_busy           (tk_busy),
    .i_deq_busy          (i_deq_busy),
    .i_row_buf_busy      (i_row_buf_busy),
    .i_deq_err           (i_deq_err),
    .i_row_buf_err       (i_row_buf_err),
    .m_axis_res_tvalid   (m_axis_res_tvalid),
    .m_axis_res_tready   (m_axis_res_tready),
    .m_axis_res_tdata    (m_axis_res_tdata),
    .m_axis_res_tuser    (m_axis_res_tuser),
    .m_axis_res_tlast    (m_axis_res_tlast),
    .o_pf_drain_idle_q   (o_pf_drain_idle_q),
    .o_pf_err_q          (o_pf_err_q)
  );

  airtllm_pf_topk16_eng u_topk16_eng (
    .i_clk         (i_clk),
    .i_rst_n       (i_rst_n),
    .i_tk_clear    (tk_clear),
    .i_cand_valid  (tk_cand_valid),
    .o_cand_ready  (tk_cand_ready),
    .i_cand_key    (tk_cand_key),
    .i_cand_nz     (tk_cand_nz),
    .i_cand_id     (tk_cand_id),
    .i_cand_last   (tk_cand_last),
    .o_out_valid_q (tk_out_valid),
    .i_out_ready   (tk_out_ready),
    .o_out_data_q  (tk_out_data),
    .o_out_last_q  (tk_out_last),
    .o_tk_busy_q   (tk_busy)
  );
endmodule
