// Pure wiring wrapper connecting Fused-MLP/ShortConv math core, RAM banks, and FP32 mul.
// RTL_STRUCTURE: wiring
// RTL_CHILD_INSTANCE_SITES: 3
module airtllm_fu_math_stage (
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic         i_clk,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic         i_rst_n,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         i_sw_soft_rst,
  // Control interface from u_fu_ctrl
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         i_math_start,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         i_math_is_sc,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic [2:0]   i_math_row_slot,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic [9:0]   i_math_gate_pair,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic [9:0]   i_math_up_pair,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic [10:0]  i_math_elem_cnt,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic [15:0]  i_sc_h_tile,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic [15:0]  i_sc_c_base,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic [31:0]  i_sc_aux_base_beat,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic [7:0]   i_sc_conv_w_off,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         i_sc_clear_state,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         o_math_done,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         o_math_err,
  // Post-Fuse row_buf read (64b = 2xFP32, 2-cycle latency)
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         o_pf_row_rd_en,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [12:0]  o_pf_row_rd_addr,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic [63:0]  i_pf_row_rd_data,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         i_pf_row_rd_valid,
  // Shared u_fp32_pipe Client 1 (96b req -> 64b res)
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         m_axis_math_req_tvalid,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         m_axis_math_req_tready,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [95:0]  m_axis_math_req_tdata,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         m_axis_math_req_tlast,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         s_axis_math_res_tvalid,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         s_axis_math_res_tready,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic [63:0]  s_axis_math_res_tdata,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         s_axis_math_res_tlast,
  // 128b ShortConv DDR ports via u_tile_mem_mux
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         o_sc_rd_req_valid,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         i_sc_rd_req_ready,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [95:0]  o_sc_rd_req_pkt,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         i_sc_rd_valid,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         o_sc_rd_ready,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic [127:0] i_sc_rd_data,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         i_sc_rd_last,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         o_sc_wr_valid,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         i_sc_wr_ready,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [39:0]  o_sc_wr_addr,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [15:0]  o_sc_wr_len,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [127:0] o_sc_wr_data,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         o_sc_wr_last,
  // 1-elem/cyc FP32 output stream to u_fu_quant_wr
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         m_axis_fp32_tvalid,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         m_axis_fp32_tready,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [31:0]  m_axis_fp32_tdata,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         m_axis_fp32_tlast
);
  // Registered RAM bank interconnect wires.
  logic        st_a_wr_en;
  logic [9:0]  st_a_wr_addr;
  logic [31:0] st_a_wr_data;
  logic [9:0]  st_a_rd_addr;
  logic [31:0] st_a_rd_data;
  logic        st_b_wr_en;
  logic [9:0]  st_b_wr_addr;
  logic [31:0] st_b_wr_data;
  logic [9:0]  st_b_rd_addr;
  logic [31:0] st_b_rd_data;
  logic        w0_wr_en;
  logic [9:0]  w0_wr_addr;
  logic [15:0] w0_wr_data;
  logic        w1_wr_en;
  logic [9:0]  w1_wr_addr;
  logic [15:0] w1_wr_data;
  logic        w2_wr_en;
  logic [9:0]  w2_wr_addr;
  logic [15:0] w2_wr_data;
  logic [9:0]  w_rd_addr;
  logic [15:0] w0_rd_data;
  logic [15:0] w1_rd_data;
  logic [15:0] w2_rd_data;
  logic        sc_c_wr_en;
  logic [4:0]  sc_c_wr_pair;
  logic [63:0] sc_c_wr_pair_data;
  logic [5:0]  sc_c_rd_idx;
  logic [31:0] sc_c_rd_data;
  logic        sw_g_wr_en;
  logic [4:0]  sw_g_wr_pair;
  logic [63:0] sw_g_wr_pair_data;
  logic [5:0]  sw_g_rd_idx;
  logic [31:0] sw_g_rd_data;
  logic        sc_bx_wr_en;
  logic [5:0]  sc_bx_wr_addr;
  logic [31:0] sc_bx_wr_data;
  logic [5:0]  sc_bx_rd_addr;
  logic [31:0] sc_bx_rd_data;
  logic        sc_acc_wr_en;
  logic [5:0]  sc_acc_wr_addr;
  logic [31:0] sc_acc_wr_data;
  logic [5:0]  sc_acc_rd_addr;
  logic [31:0] sc_acc_rd_data;

  // Registered FP32 multiplier wires between u_core and u_sc_mul.
  logic        mul_valid;
  logic [31:0] mul_a;
  logic [31:0] mul_b;
  logic        mul_prod_valid;
  logic [31:0] mul_prod_fp32;

  airtllm_fu_math_stage_core u_core (
    .i_clk                  (i_clk),
    .i_rst_n                (i_rst_n),
    .i_sw_soft_rst          (i_sw_soft_rst),
    .i_math_start           (i_math_start),
    .i_math_is_sc           (i_math_is_sc),
    .i_math_row_slot        (i_math_row_slot),
    .i_math_gate_pair       (i_math_gate_pair),
    .i_math_up_pair         (i_math_up_pair),
    .i_math_elem_cnt        (i_math_elem_cnt),
    .i_sc_h_tile            (i_sc_h_tile),
    .i_sc_c_base            (i_sc_c_base),
    .i_sc_aux_base_beat     (i_sc_aux_base_beat),
    .i_sc_conv_w_off        (i_sc_conv_w_off),
    .i_sc_clear_state       (i_sc_clear_state),
    .o_math_done_q          (o_math_done),
    .o_math_err_q           (o_math_err),
    .o_pf_row_rd_en_q       (o_pf_row_rd_en),
    .o_pf_row_rd_addr_q     (o_pf_row_rd_addr),
    .i_pf_row_rd_data       (i_pf_row_rd_data),
    .i_pf_row_rd_valid      (i_pf_row_rd_valid),
    .o_st_a_wr_en_q         (st_a_wr_en),
    .o_st_a_wr_addr_q       (st_a_wr_addr),
    .o_st_a_wr_data_q       (st_a_wr_data),
    .o_st_a_rd_addr_q       (st_a_rd_addr),
    .i_st_a_rd_data         (st_a_rd_data),
    .o_st_b_wr_en_q         (st_b_wr_en),
    .o_st_b_wr_addr_q       (st_b_wr_addr),
    .o_st_b_wr_data_q       (st_b_wr_data),
    .o_st_b_rd_addr_q       (st_b_rd_addr),
    .i_st_b_rd_data         (st_b_rd_data),
    .o_w0_wr_en_q           (w0_wr_en),
    .o_w0_wr_addr_q         (w0_wr_addr),
    .o_w0_wr_data_q         (w0_wr_data),
    .o_w1_wr_en_q           (w1_wr_en),
    .o_w1_wr_addr_q         (w1_wr_addr),
    .o_w1_wr_data_q         (w1_wr_data),
    .o_w2_wr_en_q           (w2_wr_en),
    .o_w2_wr_addr_q         (w2_wr_addr),
    .o_w2_wr_data_q         (w2_wr_data),
    .o_w_rd_addr_q          (w_rd_addr),
    .i_w0_rd_data           (w0_rd_data),
    .i_w1_rd_data           (w1_rd_data),
    .i_w2_rd_data           (w2_rd_data),
    .o_sc_c_wr_en_q         (sc_c_wr_en),
    .o_sc_c_wr_pair_q       (sc_c_wr_pair),
    .o_sc_c_wr_pair_data_q  (sc_c_wr_pair_data),
    .o_sc_c_rd_idx_q        (sc_c_rd_idx),
    .i_sc_c_rd_data         (sc_c_rd_data),
    .o_sw_g_wr_en_q         (sw_g_wr_en),
    .o_sw_g_wr_pair_q       (sw_g_wr_pair),
    .o_sw_g_wr_pair_data_q  (sw_g_wr_pair_data),
    .o_sw_g_rd_idx_q        (sw_g_rd_idx),
    .i_sw_g_rd_data         (sw_g_rd_data),
    .o_sc_bx_wr_en_q        (sc_bx_wr_en),
    .o_sc_bx_wr_addr_q      (sc_bx_wr_addr),
    .o_sc_bx_wr_data_q      (sc_bx_wr_data),
    .o_sc_bx_rd_addr_q      (sc_bx_rd_addr),
    .i_sc_bx_rd_data        (sc_bx_rd_data),
    .o_sc_acc_wr_en_q       (sc_acc_wr_en),
    .o_sc_acc_wr_addr_q     (sc_acc_wr_addr),
    .o_sc_acc_wr_data_q     (sc_acc_wr_data),
    .o_sc_acc_rd_addr_q     (sc_acc_rd_addr),
    .i_sc_acc_rd_data       (sc_acc_rd_data),
    .o_mul_valid_q          (mul_valid),
    .o_mul_a_q              (mul_a),
    .o_mul_b_q              (mul_b),
    .i_mul_valid            (mul_prod_valid),
    .i_mul_prod             (mul_prod_fp32),
    .m_axis_math_req_tvalid (m_axis_math_req_tvalid),
    .m_axis_math_req_tready (m_axis_math_req_tready),
    .m_axis_math_req_tdata  (m_axis_math_req_tdata),
    .m_axis_math_req_tlast  (m_axis_math_req_tlast),
    .s_axis_math_res_tvalid (s_axis_math_res_tvalid),
    .s_axis_math_res_tready (s_axis_math_res_tready),
    .s_axis_math_res_tdata  (s_axis_math_res_tdata),
    .s_axis_math_res_tlast  (s_axis_math_res_tlast),
    .o_sc_rd_req_valid      (o_sc_rd_req_valid),
    .i_sc_rd_req_ready      (i_sc_rd_req_ready),
    .o_sc_rd_req_pkt        (o_sc_rd_req_pkt),
    .i_sc_rd_valid          (i_sc_rd_valid),
    .o_sc_rd_ready          (o_sc_rd_ready),
    .i_sc_rd_data           (i_sc_rd_data),
    .i_sc_rd_last           (i_sc_rd_last),
    .o_sc_wr_valid          (o_sc_wr_valid),
    .i_sc_wr_ready          (i_sc_wr_ready),
    .o_sc_wr_addr           (o_sc_wr_addr),
    .o_sc_wr_len            (o_sc_wr_len),
    .o_sc_wr_data           (o_sc_wr_data),
    .o_sc_wr_last           (o_sc_wr_last),
    .m_axis_fp32_tvalid     (m_axis_fp32_tvalid),
    .m_axis_fp32_tready     (m_axis_fp32_tready),
    .m_axis_fp32_tdata      (m_axis_fp32_tdata),
    .m_axis_fp32_tlast      (m_axis_fp32_tlast)
  );

  airtllm_fu_ram_banks u_ram_banks (
    .i_clk               (i_clk),
    .i_st_a_wr_en        (st_a_wr_en),
    .i_st_a_wr_addr      (st_a_wr_addr),
    .i_st_a_wr_data      (st_a_wr_data),
    .i_st_a_rd_addr      (st_a_rd_addr),
    .o_st_a_rd_data_q    (st_a_rd_data),
    .i_st_b_wr_en        (st_b_wr_en),
    .i_st_b_wr_addr      (st_b_wr_addr),
    .i_st_b_wr_data      (st_b_wr_data),
    .i_st_b_rd_addr      (st_b_rd_addr),
    .o_st_b_rd_data_q    (st_b_rd_data),
    .i_w0_wr_en          (w0_wr_en),
    .i_w0_wr_addr        (w0_wr_addr),
    .i_w0_wr_data        (w0_wr_data),
    .i_w1_wr_en          (w1_wr_en),
    .i_w1_wr_addr        (w1_wr_addr),
    .i_w1_wr_data        (w1_wr_data),
    .i_w2_wr_en          (w2_wr_en),
    .i_w2_wr_addr        (w2_wr_addr),
    .i_w2_wr_data        (w2_wr_data),
    .i_w_rd_addr         (w_rd_addr),
    .o_w0_rd_data_q      (w0_rd_data),
    .o_w1_rd_data_q      (w1_rd_data),
    .o_w2_rd_data_q      (w2_rd_data),
    .i_sc_c_wr_en        (sc_c_wr_en),
    .i_sc_c_wr_pair      (sc_c_wr_pair),
    .i_sc_c_wr_pair_data (sc_c_wr_pair_data),
    .i_sc_c_rd_idx       (sc_c_rd_idx),
    .o_sc_c_rd_data_q    (sc_c_rd_data),
    .i_sw_g_wr_en        (sw_g_wr_en),
    .i_sw_g_wr_pair      (sw_g_wr_pair),
    .i_sw_g_wr_pair_data (sw_g_wr_pair_data),
    .i_sw_g_rd_idx       (sw_g_rd_idx),
    .o_sw_g_rd_data_q    (sw_g_rd_data),
    .i_sc_bx_wr_en       (sc_bx_wr_en),
    .i_sc_bx_wr_addr     (sc_bx_wr_addr),
    .i_sc_bx_wr_data     (sc_bx_wr_data),
    .i_sc_bx_rd_addr     (sc_bx_rd_addr),
    .o_sc_bx_rd_data_q   (sc_bx_rd_data),
    .i_sc_acc_wr_en      (sc_acc_wr_en),
    .i_sc_acc_wr_addr    (sc_acc_wr_addr),
    .i_sc_acc_wr_data    (sc_acc_wr_data),
    .i_sc_acc_rd_addr    (sc_acc_rd_addr),
    .o_sc_acc_rd_data_q  (sc_acc_rd_data)
  );

  airtllm_fp32_mul_p2 u_sc_mul (
    .i_clk          (i_clk),
    .i_op_valid     (mul_valid),
    .i_op_a         (mul_a),
    .i_op_b         (mul_b),
    .o_prod_valid_q (mul_prod_valid),
    .o_prod_fp32_q  (mul_prod_fp32)
  );
endmodule
