// Pure wiring slim 1-lane shared FP32 stream pipeline (core + fast + slow + 3 out FIFOs).
// RTL_STRUCTURE: wiring
// RTL_CHILD_INSTANCE_SITES: 6
module airtllm_fp32_stream_pipe (
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic         i_clk,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic         i_rst_n,
  // Client 0: FA-2 Softmax 1-lane (96b req -> 64b res)
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         s_axis_fa2_tvalid,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         s_axis_fa2_tready,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic [95:0]  s_axis_fa2_tdata,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         s_axis_fa2_tlast,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         m_axis_fa2_tvalid,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         m_axis_fa2_tready,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [63:0]  m_axis_fa2_tdata,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         m_axis_fa2_tlast,
  // Client 1: Fused MLP / ShortConv (96b req -> 64b res)
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         s_axis_fu_tvalid,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         s_axis_fu_tready,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic [95:0]  s_axis_fu_tdata,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         s_axis_fu_tlast,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         m_axis_fu_tvalid,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         m_axis_fu_tready,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [63:0]  m_axis_fu_tdata,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         m_axis_fu_tlast,
  // Client 2: FA-2 QK-Norm + RoPE (256b req -> 64b res, includes boot QKN-gamma load op)
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         s_axis_qkn_tvalid,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         s_axis_qkn_tready,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic [255:0] s_axis_qkn_tdata,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         s_axis_qkn_tlast,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         m_axis_qkn_tvalid,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         m_axis_qkn_tready,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [63:0]  m_axis_qkn_tdata,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         m_axis_qkn_tlast
);
  logic         s0_valid_q;
  logic [1:0]   s0_client_q;
  logic         s0_last_q;
  logic [95:0]  s0_req0_q;
  logic [159:0] s0_qkn_hi_q;
  logic         s0_gwr_en_q;
  logic [10:0]  s0_gwr_addr_q;
  logic [63:0]  s0_gwr_data_q;

  logic         fast_valid_q;
  logic [1:0]   fast_client_q;
  logic         fast_last_q;
  logic [63:0]  fast_res_q;

  logic         f2s_valid_q;
  logic [1:0]   f2s_client_q;
  logic [2:0]   f2s_op_q;
  logic [12:0]  f2s_tag_q;
  logic         f2s_last_q;
  logic [31:0]  f2s_a_q;
  logic [31:0]  f2s_gate_q;
  logic [31:0]  f2s_up_q;

  logic         slow_valid_q;
  logic [1:0]   slow_client_q;
  logic [12:0]  slow_tag_q;
  logic         slow_last_q;
  logic [31:0]  slow_res_q;

  logic         fifo_fa2_wr_en_q;
  logic [63:0]  fifo_fa2_wr_data_q;
  logic         fifo_fa2_wr_last_q;
  logic         fifo_fa2_pop_q;
  logic         fifo_fu_wr_en_q;
  logic [63:0]  fifo_fu_wr_data_q;
  logic         fifo_fu_wr_last_q;
  logic         fifo_fu_pop_q;
  logic         fifo_qkn_wr_en_q;
  logic [63:0]  fifo_qkn_wr_data_q;
  logic         fifo_qkn_wr_last_q;
  logic         fifo_qkn_pop_q;

  /* verilator lint_off UNUSEDSIGNAL */
  logic         fifo_fa2_empty_unused_q;
  logic         fifo_fu_empty_unused_q;
  logic         fifo_qkn_empty_unused_q;
  /* verilator lint_on UNUSEDSIGNAL */

  airtllm_fp32_stream_pipe_core u_core (
    .i_clk                (i_clk),
    .i_rst_n              (i_rst_n),
    .s_axis_fa2_tvalid    (s_axis_fa2_tvalid),
    .s_axis_fa2_tready    (s_axis_fa2_tready),
    .s_axis_fa2_tdata     (s_axis_fa2_tdata),
    .s_axis_fa2_tlast     (s_axis_fa2_tlast),
    .s_axis_fu_tvalid     (s_axis_fu_tvalid),
    .s_axis_fu_tready     (s_axis_fu_tready),
    .s_axis_fu_tdata      (s_axis_fu_tdata),
    .s_axis_fu_tlast      (s_axis_fu_tlast),
    .s_axis_qkn_tvalid    (s_axis_qkn_tvalid),
    .s_axis_qkn_tready    (s_axis_qkn_tready),
    .s_axis_qkn_tdata     (s_axis_qkn_tdata),
    .s_axis_qkn_tlast     (s_axis_qkn_tlast),
    .o_s0_valid_q         (s0_valid_q),
    .o_s0_client_q        (s0_client_q),
    .o_s0_last_q          (s0_last_q),
    .o_s0_req0_q          (s0_req0_q),
    .o_s0_qkn_hi_q        (s0_qkn_hi_q),
    .o_s0_gwr_en_q        (s0_gwr_en_q),
    .o_s0_gwr_addr_q      (s0_gwr_addr_q),
    .o_s0_gwr_data_q      (s0_gwr_data_q),
    .i_fast_valid_q       (fast_valid_q),
    .i_fast_client_q      (fast_client_q),
    .i_fast_last_q        (fast_last_q),
    .i_fast_res_q         (fast_res_q),
    .i_slow_valid_q       (slow_valid_q),
    .i_slow_client_q      (slow_client_q),
    .i_slow_tag_q         (slow_tag_q),
    .i_slow_last_q        (slow_last_q),
    .i_slow_res_q         (slow_res_q),
    .o_fifo_fa2_wr_en_q   (fifo_fa2_wr_en_q),
    .o_fifo_fa2_wr_data_q (fifo_fa2_wr_data_q),
    .o_fifo_fa2_wr_last_q (fifo_fa2_wr_last_q),
    .i_fifo_fa2_pop_q     (fifo_fa2_pop_q),
    .o_fifo_fu_wr_en_q    (fifo_fu_wr_en_q),
    .o_fifo_fu_wr_data_q  (fifo_fu_wr_data_q),
    .o_fifo_fu_wr_last_q  (fifo_fu_wr_last_q),
    .i_fifo_fu_pop_q      (fifo_fu_pop_q),
    .o_fifo_qkn_wr_en_q   (fifo_qkn_wr_en_q),
    .o_fifo_qkn_wr_data_q (fifo_qkn_wr_data_q),
    .o_fifo_qkn_wr_last_q (fifo_qkn_wr_last_q),
    .i_fifo_qkn_pop_q     (fifo_qkn_pop_q)
  );

  airtllm_fp32_fast_stage u_fast_stage (
    .i_clk           (i_clk),
    .i_rst_n         (i_rst_n),
    .i_s0_valid      (s0_valid_q),
    .i_s0_client     (s0_client_q),
    .i_s0_last       (s0_last_q),
    .i_s0_req0       (s0_req0_q),
    .i_s0_qkn_hi     (s0_qkn_hi_q),
    .i_s0_gwr_en     (s0_gwr_en_q),
    .i_s0_gwr_addr   (s0_gwr_addr_q),
    .i_s0_gwr_data   (s0_gwr_data_q),
    .o_fast_valid_q  (fast_valid_q),
    .o_fast_client_q (fast_client_q),
    .o_fast_last_q   (fast_last_q),
    .o_fast_res_q    (fast_res_q),
    .o_slow_valid_q  (f2s_valid_q),
    .o_slow_client_q (f2s_client_q),
    .o_slow_op_q     (f2s_op_q),
    .o_slow_tag_q    (f2s_tag_q),
    .o_slow_last_q   (f2s_last_q),
    .o_slow_a_q      (f2s_a_q),
    .o_slow_gate_q   (f2s_gate_q),
    .o_slow_up_q     (f2s_up_q)
  );

  airtllm_fp32_slow_stage u_slow_stage (
    .i_clk           (i_clk),
    .i_rst_n         (i_rst_n),
    .i_slow_valid    (f2s_valid_q),
    .i_slow_client   (f2s_client_q),
    .i_slow_op       (f2s_op_q),
    .i_slow_tag      (f2s_tag_q),
    .i_slow_last     (f2s_last_q),
    .i_slow_a        (f2s_a_q),
    .i_slow_gate     (f2s_gate_q),
    .i_slow_up       (f2s_up_q),
    .o_slow_valid_q  (slow_valid_q),
    .o_slow_client_q (slow_client_q),
    .o_slow_tag_q    (slow_tag_q),
    .o_slow_last_q   (slow_last_q),
    .o_slow_res_q    (slow_res_q)
  );

  airtllm_fp32_out_fifo #(
    .DATA_W   (64),
    .DEPTH    (64),
    .USE_BRAM (1'b1)
  ) u_fifo_fa2 (
    .i_clk         (i_clk),
    .i_rst_n       (i_rst_n),
    .i_clear       (1'b0),
    .i_wr_en       (fifo_fa2_wr_en_q),
    .i_wr_data     (fifo_fa2_wr_data_q),
    .i_wr_last     (fifo_fa2_wr_last_q),
    .o_pop_q       (fifo_fa2_pop_q),
    .o_empty_q     (fifo_fa2_empty_unused_q),
    .m_axis_tvalid (m_axis_fa2_tvalid),
    .m_axis_tready (m_axis_fa2_tready),
    .m_axis_tdata  (m_axis_fa2_tdata),
    .m_axis_tlast  (m_axis_fa2_tlast)
  );

  airtllm_fp32_out_fifo #(
    .DATA_W   (64),
    .DEPTH    (128),
    .USE_BRAM (1'b1)
  ) u_fifo_fu (
    .i_clk         (i_clk),
    .i_rst_n       (i_rst_n),
    .i_clear       (1'b0),
    .i_wr_en       (fifo_fu_wr_en_q),
    .i_wr_data     (fifo_fu_wr_data_q),
    .i_wr_last     (fifo_fu_wr_last_q),
    .o_pop_q       (fifo_fu_pop_q),
    .o_empty_q     (fifo_fu_empty_unused_q),
    .m_axis_tvalid (m_axis_fu_tvalid),
    .m_axis_tready (m_axis_fu_tready),
    .m_axis_tdata  (m_axis_fu_tdata),
    .m_axis_tlast  (m_axis_fu_tlast)
  );

  airtllm_fp32_out_fifo #(
    .DATA_W   (64),
    .DEPTH    (64),
    .USE_BRAM (1'b1)
  ) u_fifo_qkn (
    .i_clk         (i_clk),
    .i_rst_n       (i_rst_n),
    .i_clear       (1'b0),
    .i_wr_en       (fifo_qkn_wr_en_q),
    .i_wr_data     (fifo_qkn_wr_data_q),
    .i_wr_last     (fifo_qkn_wr_last_q),
    .o_pop_q       (fifo_qkn_pop_q),
    .o_empty_q     (fifo_qkn_empty_unused_q),
    .m_axis_tvalid (m_axis_qkn_tvalid),
    .m_axis_tready (m_axis_qkn_tready),
    .m_axis_tdata  (m_axis_qkn_tdata),
    .m_axis_tlast  (m_axis_qkn_tlast)
  );
endmodule
