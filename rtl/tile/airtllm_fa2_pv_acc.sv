// Pure wiring F-Compact 16-DSP FA-2 PV accumulator wrapper (core + 2-bank O-RAM + ops + FIFO).
// RTL_STRUCTURE: wiring
// RTL_CHILD_INSTANCE_SITES: 4
module airtllm_fa2_pv_acc (
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic         i_clk,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic         i_rst_n,
  // 1-cycle static pipe configuration broadcast from u_fa_macro_fsm
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         i_pipe_cfg_valid,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic [95:0]  i_pipe_cfg_word,
  // 128b {alpha_fp32, p_bfp8} (+ inv_l beat on tile_last) stream from u_fa2_softmax
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         s_axis_p_bfp8_tvalid,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         s_axis_p_bfp8_tready,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic [127:0] s_axis_p_bfp8_tdata,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         s_axis_p_bfp8_tlast,
  // 160b (2 BFP9 V-dims/cyc) VT stream from u_fa2_kv_bfp
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         s_axis_vt_bfp9_tvalid,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         s_axis_vt_bfp9_tready,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic [159:0] s_axis_vt_bfp9_tdata,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic [15:0]  s_axis_vt_bfp9_tuser,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         s_axis_vt_bfp9_tlast,
  // Attention output 133b stream to u_post_fuse (2:1 bypass to m_res)
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         m_axis_fa_out_tvalid,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         m_axis_fa_out_tready,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [127:0] m_axis_fa_out_tdata,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [3:0]   m_axis_fa_out_tuser,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         m_axis_fa_out_tlast,
  // Pass completion event to u_fa_macro_fsm ({valid, err, gqa_pass[1:0], kv_head[3:0]})
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [7:0]   o_pv_done_evt_q
);
  logic               o_wr_en_q;
  logic [6:0]         o_wr_addr_q;
  logic [63:0]        o_wr_b0_q;
  logic [63:0]        o_wr_b1_q;
  logic [6:0]         o_rd_addr_q;
  logic [63:0]        o_rd_b0_q;
  logic [63:0]        o_rd_b1_q;

  logic               mac_valid_q;
  logic [63:0]        mac_a_h0_q;
  logic [63:0]        mac_a_h1_q;
  logic [63:0]        mac_a_h2_q;
  logic [63:0]        mac_a_h3_q;
  logic [71:0]        mac_b0_q;
  logic [71:0]        mac_b1_q;
  logic               mac_out_valid_q;
  logic signed [20:0] dot_h0_q;
  logic signed [20:0] dot_h1_q;
  logic signed [20:0] dot_h2_q;
  logic signed [20:0] dot_h3_q;

  logic               add_valid_q;
  logic [31:0]        add_a0_q;
  logic [31:0]        add_a1_q;
  logic [31:0]        add_a2_q;
  logic [31:0]        add_a3_q;
  logic [31:0]        add_b0_q;
  logic [31:0]        add_b1_q;
  logic [31:0]        add_b2_q;
  logic [31:0]        add_b3_q;
  logic [31:0]        add_sum0_q;
  logic [31:0]        add_sum1_q;
  logic [31:0]        add_sum2_q;
  logic [31:0]        add_sum3_q;

  logic               mul_valid_q;
  logic [31:0]        mul_a0_q;
  logic [31:0]        mul_a1_q;
  logic [31:0]        mul_a2_q;
  logic [31:0]        mul_a3_q;
  logic [31:0]        mul_b0_q;
  logic [31:0]        mul_b1_q;
  logic [31:0]        mul_b2_q;
  logic [31:0]        mul_b3_q;
  logic [31:0]        mul_prod0_q;
  logic [31:0]        mul_prod1_q;
  logic [31:0]        mul_prod2_q;
  logic [31:0]        mul_prod3_q;

  logic               fifo_clear_q;
  logic               fifo_wr_en_q;
  logic [127:0]       fifo_wr_data_q;
  logic               fifo_wr_last_q;
  logic               fifo_pop_q;
  logic               fifo_empty_q;

  airtllm_fa2_pv_acc_core u_core (
    .i_clk                 (i_clk),
    .i_rst_n               (i_rst_n),
    .i_pipe_cfg_valid      (i_pipe_cfg_valid),
    .i_pipe_cfg_word       (i_pipe_cfg_word),
    .s_axis_p_bfp8_tvalid  (s_axis_p_bfp8_tvalid),
    .s_axis_p_bfp8_tready  (s_axis_p_bfp8_tready),
    .s_axis_p_bfp8_tdata   (s_axis_p_bfp8_tdata),
    .s_axis_p_bfp8_tlast   (s_axis_p_bfp8_tlast),
    .s_axis_vt_bfp9_tvalid (s_axis_vt_bfp9_tvalid),
    .s_axis_vt_bfp9_tready (s_axis_vt_bfp9_tready),
    .s_axis_vt_bfp9_tdata  (s_axis_vt_bfp9_tdata),
    .s_axis_vt_bfp9_tuser  (s_axis_vt_bfp9_tuser),
    .s_axis_vt_bfp9_tlast  (s_axis_vt_bfp9_tlast),
    .o_pv_done_evt_q       (o_pv_done_evt_q),
    .o_fa_out_tuser_q      (m_axis_fa_out_tuser),
    .o_o_wr_en_q           (o_wr_en_q),
    .o_o_wr_addr_q         (o_wr_addr_q),
    .o_o_wr_b0_q           (o_wr_b0_q),
    .o_o_wr_b1_q           (o_wr_b1_q),
    .o_o_rd_addr_q         (o_rd_addr_q),
    .i_o_rd_b0_q           (o_rd_b0_q),
    .i_o_rd_b1_q           (o_rd_b1_q),
    .o_mac_valid_q         (mac_valid_q),
    .o_mac_a_h0_q          (mac_a_h0_q),
    .o_mac_a_h1_q          (mac_a_h1_q),
    .o_mac_a_h2_q          (mac_a_h2_q),
    .o_mac_a_h3_q          (mac_a_h3_q),
    .o_mac_b0_q            (mac_b0_q),
    .o_mac_b1_q            (mac_b1_q),
    .i_mac_valid_q         (mac_out_valid_q),
    .i_dot_h0_q            (dot_h0_q),
    .i_dot_h1_q            (dot_h1_q),
    .i_dot_h2_q            (dot_h2_q),
    .i_dot_h3_q            (dot_h3_q),
    .o_add_valid_q         (add_valid_q),
    .o_add_a0_q            (add_a0_q),
    .o_add_a1_q            (add_a1_q),
    .o_add_a2_q            (add_a2_q),
    .o_add_a3_q            (add_a3_q),
    .o_add_b0_q            (add_b0_q),
    .o_add_b1_q            (add_b1_q),
    .o_add_b2_q            (add_b2_q),
    .o_add_b3_q            (add_b3_q),
    .i_add_sum0_q          (add_sum0_q),
    .i_add_sum1_q          (add_sum1_q),
    .i_add_sum2_q          (add_sum2_q),
    .i_add_sum3_q          (add_sum3_q),
    .o_mul_valid_q         (mul_valid_q),
    .o_mul_a0_q            (mul_a0_q),
    .o_mul_a1_q            (mul_a1_q),
    .o_mul_a2_q            (mul_a2_q),
    .o_mul_a3_q            (mul_a3_q),
    .o_mul_b0_q            (mul_b0_q),
    .o_mul_b1_q            (mul_b1_q),
    .o_mul_b2_q            (mul_b2_q),
    .o_mul_b3_q            (mul_b3_q),
    .i_mul_prod0_q         (mul_prod0_q),
    .i_mul_prod1_q         (mul_prod1_q),
    .i_mul_prod2_q         (mul_prod2_q),
    .i_mul_prod3_q         (mul_prod3_q),
    .o_fifo_clear_q        (fifo_clear_q),
    .o_fifo_wr_en_q        (fifo_wr_en_q),
    .o_fifo_wr_data_q      (fifo_wr_data_q),
    .o_fifo_wr_last_q      (fifo_wr_last_q),
    .i_fifo_pop_q          (fifo_pop_q),
    .i_fifo_empty_q        (fifo_empty_q)
  );

  airtllm_fa2_pv_o_ram u_o_ram (
    .i_clk     (i_clk),
    .i_wr_en   (o_wr_en_q),
    .i_wr_addr (o_wr_addr_q),
    .i_wr_b0   (o_wr_b0_q),
    .i_wr_b1   (o_wr_b1_q),
    .i_rd_addr (o_rd_addr_q),
    .o_rd_b0_q (o_rd_b0_q),
    .o_rd_b1_q (o_rd_b1_q)
  );

  airtllm_fa2_pv_ops u_pv_ops (
    .i_clk         (i_clk),
    .i_mac_valid   (mac_valid_q),
    .i_mac_a_h0    (mac_a_h0_q),
    .i_mac_a_h1    (mac_a_h1_q),
    .i_mac_a_h2    (mac_a_h2_q),
    .i_mac_a_h3    (mac_a_h3_q),
    .i_mac_b0      (mac_b0_q),
    .i_mac_b1      (mac_b1_q),
    .o_mac_valid_q (mac_out_valid_q),
    .o_dot_h0_q    (dot_h0_q),
    .o_dot_h1_q    (dot_h1_q),
    .o_dot_h2_q    (dot_h2_q),
    .o_dot_h3_q    (dot_h3_q),
    .i_add_valid   (add_valid_q),
    .i_add_a0      (add_a0_q),
    .i_add_a1      (add_a1_q),
    .i_add_a2      (add_a2_q),
    .i_add_a3      (add_a3_q),
    .i_add_b0      (add_b0_q),
    .i_add_b1      (add_b1_q),
    .i_add_b2      (add_b2_q),
    .i_add_b3      (add_b3_q),
    .o_add_sum0_q  (add_sum0_q),
    .o_add_sum1_q  (add_sum1_q),
    .o_add_sum2_q  (add_sum2_q),
    .o_add_sum3_q  (add_sum3_q),
    .i_mul_valid   (mul_valid_q),
    .i_mul_a0      (mul_a0_q),
    .i_mul_a1      (mul_a1_q),
    .i_mul_a2      (mul_a2_q),
    .i_mul_a3      (mul_a3_q),
    .i_mul_b0      (mul_b0_q),
    .i_mul_b1      (mul_b1_q),
    .i_mul_b2      (mul_b2_q),
    .i_mul_b3      (mul_b3_q),
    .o_mul_prod0_q (mul_prod0_q),
    .o_mul_prod1_q (mul_prod1_q),
    .o_mul_prod2_q (mul_prod2_q),
    .o_mul_prod3_q (mul_prod3_q)
  );

  airtllm_fp32_out_fifo #(
    .DATA_W   (128),
    .DEPTH    (16),
    .USE_BRAM (1'b0)
  ) u_out_fifo (
    .i_clk         (i_clk),
    .i_rst_n       (i_rst_n),
    .i_clear       (fifo_clear_q),
    .i_wr_en       (fifo_wr_en_q),
    .i_wr_data     (fifo_wr_data_q),
    .i_wr_last     (fifo_wr_last_q),
    .o_pop_q       (fifo_pop_q),
    .o_empty_q     (fifo_empty_q),
    .m_axis_tvalid (m_axis_fa_out_tvalid),
    .m_axis_tready (m_axis_fa_out_tready),
    .m_axis_tdata  (m_axis_fa_out_tdata),
    .m_axis_tlast  (m_axis_fa_out_tlast)
  );
endmodule
