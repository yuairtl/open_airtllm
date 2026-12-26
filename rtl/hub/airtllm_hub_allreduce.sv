// Pure-wiring 3-way FP32 AllReduce, Concat, and Global TopK-16 container.
// RTL_STRUCTURE: wiring
// RTL_CHILD_INSTANCE_SITES: 2
module airtllm_hub_allreduce (
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic         i_clk,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic         i_rst_n,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         i_hub_cfg_valid,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic [127:0] i_hub_cfg_word,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         o_ar_tlast_idle,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         o_ch2_align_wait,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         s_axis_res_ch0_tvalid,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         s_axis_res_ch0_tready,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic [127:0] s_axis_res_ch0_tdata,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic [3:0]   s_axis_res_ch0_tuser,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         s_axis_res_ch0_tlast,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         s_axis_res_ch1_tvalid,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         s_axis_res_ch1_tready,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic [127:0] s_axis_res_ch1_tdata,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic [3:0]   s_axis_res_ch1_tuser,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         s_axis_res_ch1_tlast,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         s_axis_res_ch2_tvalid,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         s_axis_res_ch2_tready,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic [127:0] s_axis_res_ch2_tdata,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic [3:0]   s_axis_res_ch2_tuser,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         s_axis_res_ch2_tlast,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         m_axis_red_out_tvalid,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         m_axis_red_out_tready,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [127:0] m_axis_red_out_tdata,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [3:0]   m_axis_red_out_tuser,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         m_axis_red_out_tlast,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         m_axis_topk_out_tvalid,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         m_axis_topk_out_tready,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [127:0] m_axis_topk_out_tdata,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         m_axis_topk_out_tlast,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         m_axis_moe_out_tvalid,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         m_axis_moe_out_tready,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [127:0] m_axis_moe_out_tdata,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [3:0]   m_axis_moe_out_tuser,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         m_axis_moe_out_tlast
);
  logic         ar_s0_valid_q;
  logic [127:0] ar_s0_ch0_q;
  logic [127:0] ar_s0_ch1_q;
  logic [127:0] ar_ch2_d3_q;
  logic [3:0]   ar_bank_valid_q;
  logic [127:0] ar_bank_sum_q;

  // Child 1: Behavioral AllReduce / Concat / TopK-16 control and merge core.
  airtllm_hub_allreduce_core u_core (
    .i_clk                  (i_clk),
    .i_rst_n                (i_rst_n),
    .i_hub_cfg_valid        (i_hub_cfg_valid),
    .i_hub_cfg_word         (i_hub_cfg_word),
    .o_ar_tlast_idle        (o_ar_tlast_idle),
    .o_ch2_align_wait       (o_ch2_align_wait),
    .s_axis_res_ch0_tvalid  (s_axis_res_ch0_tvalid),
    .s_axis_res_ch0_tready  (s_axis_res_ch0_tready),
    .s_axis_res_ch0_tdata   (s_axis_res_ch0_tdata),
    .s_axis_res_ch0_tuser   (s_axis_res_ch0_tuser),
    .s_axis_res_ch0_tlast   (s_axis_res_ch0_tlast),
    .s_axis_res_ch1_tvalid  (s_axis_res_ch1_tvalid),
    .s_axis_res_ch1_tready  (s_axis_res_ch1_tready),
    .s_axis_res_ch1_tdata   (s_axis_res_ch1_tdata),
    .s_axis_res_ch1_tuser   (s_axis_res_ch1_tuser),
    .s_axis_res_ch1_tlast   (s_axis_res_ch1_tlast),
    .s_axis_res_ch2_tvalid  (s_axis_res_ch2_tvalid),
    .s_axis_res_ch2_tready  (s_axis_res_ch2_tready),
    .s_axis_res_ch2_tdata   (s_axis_res_ch2_tdata),
    .s_axis_res_ch2_tuser   (s_axis_res_ch2_tuser),
    .s_axis_res_ch2_tlast   (s_axis_res_ch2_tlast),
    .m_axis_red_out_tvalid  (m_axis_red_out_tvalid),
    .m_axis_red_out_tready  (m_axis_red_out_tready),
    .m_axis_red_out_tdata   (m_axis_red_out_tdata),
    .m_axis_red_out_tuser   (m_axis_red_out_tuser),
    .m_axis_red_out_tlast   (m_axis_red_out_tlast),
    .m_axis_topk_out_tvalid (m_axis_topk_out_tvalid),
    .m_axis_topk_out_tready (m_axis_topk_out_tready),
    .m_axis_topk_out_tdata  (m_axis_topk_out_tdata),
    .m_axis_topk_out_tlast  (m_axis_topk_out_tlast),
    .m_axis_moe_out_tvalid  (m_axis_moe_out_tvalid),
    .m_axis_moe_out_tready  (m_axis_moe_out_tready),
    .m_axis_moe_out_tdata   (m_axis_moe_out_tdata),
    .m_axis_moe_out_tuser   (m_axis_moe_out_tuser),
    .m_axis_moe_out_tlast   (m_axis_moe_out_tlast),
    .o_ar_s0_valid_q        (ar_s0_valid_q),
    .o_ar_s0_ch0_q          (ar_s0_ch0_q),
    .o_ar_s0_ch1_q          (ar_s0_ch1_q),
    .o_ar_ch2_d3_q          (ar_ch2_d3_q),
    .i_ar_bank_valid_q      (ar_bank_valid_q),
    .i_ar_bank_sum_q        (ar_bank_sum_q)
  );

  // Child 2: Pure-wiring bank of 8x airtllm_fp32_add_p8 computing ((ch0 + ch1) + ch2_d8).
  airtllm_ar_fp32_bank u_ar_fp32_bank (
    .i_clk         (i_clk),
    .i_s0_valid    (ar_s0_valid_q),
    .i_ch0_data    (ar_s0_ch0_q),
    .i_ch1_data    (ar_s0_ch1_q),
    .i_ch2_d3_data (ar_ch2_d3_q),
    .o_sum_valid_q (ar_bank_valid_q),
    .o_sum_data_q  (ar_bank_sum_q)
  );
endmodule
