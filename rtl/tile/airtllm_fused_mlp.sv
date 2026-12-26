// Pure wiring wrapper for Fused SwiGLU MLP and LFM2.5 ShortConv k=3 (3 submodules).
// RTL_STRUCTURE: wiring
// RTL_CHILD_INSTANCE_SITES: 3
module airtllm_fused_mlp (
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic         i_clk,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic         i_rst_n,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         i_sw_soft_rst,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         i_fu_cmd_valid,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         o_fu_cmd_ready,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic [95:0]  i_fu_cmd_word,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         o_fu_cmd_done,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         o_fu_cmd_err,
  // Sub-GEMM requests to u_tile_gemm_sched
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         o_fu_sub_valid,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         i_fu_sub_ready,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [95:0]  o_fu_sub_word,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         i_fu_sub_done,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         i_fu_sub_err,
  // Post-Fuse row_buf read
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         o_pf_row_rd_en,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [12:0]  o_pf_row_rd_addr,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic [63:0]  i_pf_row_rd_data,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         i_pf_row_rd_valid,
  // Quantized SwiGLU scratch row write to u_act_ram (132b)
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         m_axis_scratch_wr_tvalid,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         m_axis_scratch_wr_tready,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [127:0] m_axis_scratch_wr_tdata,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [3:0]   m_axis_scratch_wr_tuser,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         m_axis_scratch_wr_tlast,
  // Shared u_fp32_pipe (96b req -> 64b res)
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
  // FA-2 local attn_o PURE_A8 quantization control & 128b stream (reusing u_fu_qwr)
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         i_fa_qwr_start,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic [7:0]   i_fa_qwr_row_base,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic [7:0]   i_fa_qwr_rows,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic [15:0]  i_fa_qwr_dim_k,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         o_fa_qwr_done,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         o_fa_qwr_err,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         s_axis_fa_tvalid,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         s_axis_fa_tready,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic [127:0] s_axis_fa_tdata,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic [3:0]   s_axis_fa_tuser,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         s_axis_fa_tlast,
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
  output logic         o_sc_wr_last
);
  logic        fu_ctrl_math_start;
  logic        fu_ctrl_math_is_sc;
  logic [2:0]  fu_ctrl_math_row_slot;
  logic [9:0]  fu_ctrl_math_gate_pair;
  logic [9:0]  fu_ctrl_math_up_pair;
  logic [10:0] fu_ctrl_math_elem_cnt;
  logic [15:0] fu_ctrl_sc_h_tile;
  logic [15:0] fu_ctrl_sc_c_base;
  logic [31:0] fu_ctrl_sc_aux_base;
  logic [7:0]  fu_ctrl_sc_w_off;
  logic        fu_ctrl_sc_clr_state;
  logic        fu_math_done;
  logic        fu_math_err;

  logic        fu_ctrl_qwr_start;
  logic [7:0]  fu_ctrl_qwr_row_idx;
  logic [15:0] fu_ctrl_qwr_dim_k;
  logic [7:0]  fu_ctrl_qwr_k_grp_base;
  logic [15:0] fu_ctrl_qwr_total_dim_k;
  logic        fu_qwr_done;
  logic        fu_qwr_err;

  logic        m_fu_math_axis_tvalid;
  logic        m_fu_math_axis_tready;
  logic [31:0] m_fu_math_axis_tdata;
  logic        m_fu_math_axis_tlast;

  airtllm_fu_ctrl u_fu_ctrl (
    .i_clk              (i_clk),
    .i_rst_n            (i_rst_n),
    .i_sw_soft_rst      (i_sw_soft_rst),
    .i_fu_cmd_valid     (i_fu_cmd_valid),
    .o_fu_cmd_ready     (o_fu_cmd_ready),
    .i_fu_cmd_word      (i_fu_cmd_word),
    .o_fu_cmd_done      (o_fu_cmd_done),
    .o_fu_cmd_err       (o_fu_cmd_err),
    .o_fu_sub_valid     (o_fu_sub_valid),
    .i_fu_sub_ready     (i_fu_sub_ready),
    .o_fu_sub_word      (o_fu_sub_word),
    .i_fu_sub_done      (i_fu_sub_done),
    .i_fu_sub_err       (i_fu_sub_err),
    .o_math_start       (fu_ctrl_math_start),
    .o_math_is_sc       (fu_ctrl_math_is_sc),
    .o_math_row_slot    (fu_ctrl_math_row_slot),
    .o_math_gate_pair   (fu_ctrl_math_gate_pair),
    .o_math_up_pair     (fu_ctrl_math_up_pair),
    .o_math_elem_cnt    (fu_ctrl_math_elem_cnt),
    .o_sc_h_tile        (fu_ctrl_sc_h_tile),
    .o_sc_c_base        (fu_ctrl_sc_c_base),
    .o_sc_aux_base_beat (fu_ctrl_sc_aux_base),
    .o_sc_conv_w_off    (fu_ctrl_sc_w_off),
    .o_sc_clear_state   (fu_ctrl_sc_clr_state),
    .i_math_done        (fu_math_done),
    .i_math_err         (fu_math_err),
    .o_qwr_start        (fu_ctrl_qwr_start),
    .o_qwr_row_idx      (fu_ctrl_qwr_row_idx),
    .o_qwr_dim_k        (fu_ctrl_qwr_dim_k),
    .o_qwr_k_grp_base   (fu_ctrl_qwr_k_grp_base),
    .o_qwr_total_dim_k  (fu_ctrl_qwr_total_dim_k),
    .i_qwr_done         (fu_qwr_done),
    .i_qwr_err          (fu_qwr_err)
  );

  airtllm_fu_math_stage u_fu_math (
    .i_clk                  (i_clk),
    .i_rst_n                (i_rst_n),
    .i_sw_soft_rst          (i_sw_soft_rst),
    .i_math_start           (fu_ctrl_math_start),
    .i_math_is_sc           (fu_ctrl_math_is_sc),
    .i_math_row_slot        (fu_ctrl_math_row_slot),
    .i_math_gate_pair       (fu_ctrl_math_gate_pair),
    .i_math_up_pair         (fu_ctrl_math_up_pair),
    .i_math_elem_cnt        (fu_ctrl_math_elem_cnt),
    .i_sc_h_tile            (fu_ctrl_sc_h_tile),
    .i_sc_c_base            (fu_ctrl_sc_c_base),
    .i_sc_aux_base_beat     (fu_ctrl_sc_aux_base),
    .i_sc_conv_w_off        (fu_ctrl_sc_w_off),
    .i_sc_clear_state       (fu_ctrl_sc_clr_state),
    .o_math_done            (fu_math_done),
    .o_math_err             (fu_math_err),
    .o_pf_row_rd_en         (o_pf_row_rd_en),
    .o_pf_row_rd_addr       (o_pf_row_rd_addr),
    .i_pf_row_rd_data       (i_pf_row_rd_data),
    .i_pf_row_rd_valid      (i_pf_row_rd_valid),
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
    .m_axis_fp32_tvalid     (m_fu_math_axis_tvalid),
    .m_axis_fp32_tready     (m_fu_math_axis_tready),
    .m_axis_fp32_tdata      (m_fu_math_axis_tdata),
    .m_axis_fp32_tlast      (m_fu_math_axis_tlast)
  );

  airtllm_fu_quant_wr u_fu_qwr (
    .i_clk                    (i_clk),
    .i_rst_n                  (i_rst_n),
    .i_sw_soft_rst            (i_sw_soft_rst),
    .i_qwr_start              (fu_ctrl_qwr_start),
    .i_qwr_row_idx            (fu_ctrl_qwr_row_idx),
    .i_qwr_dim_k              (fu_ctrl_qwr_dim_k),
    .i_qwr_k_grp_base         (fu_ctrl_qwr_k_grp_base),
    .i_qwr_total_dim_k        (fu_ctrl_qwr_total_dim_k),
    .o_qwr_done               (fu_qwr_done),
    .o_qwr_err                (fu_qwr_err),
    .i_fa_qwr_start           (i_fa_qwr_start),
    .i_fa_qwr_row_base        (i_fa_qwr_row_base),
    .i_fa_qwr_rows            (i_fa_qwr_rows),
    .i_fa_qwr_dim_k           (i_fa_qwr_dim_k),
    .o_fa_qwr_done            (o_fa_qwr_done),
    .o_fa_qwr_err             (o_fa_qwr_err),
    .s_axis_fp32_tvalid       (m_fu_math_axis_tvalid),
    .s_axis_fp32_tready       (m_fu_math_axis_tready),
    .s_axis_fp32_tdata        (m_fu_math_axis_tdata),
    .s_axis_fp32_tlast        (m_fu_math_axis_tlast),
    .s_axis_fa_tvalid         (s_axis_fa_tvalid),
    .s_axis_fa_tready         (s_axis_fa_tready),
    .s_axis_fa_tdata          (s_axis_fa_tdata),
    .s_axis_fa_tuser          (s_axis_fa_tuser),
    .s_axis_fa_tlast          (s_axis_fa_tlast),
    .m_axis_scratch_wr_tvalid (m_axis_scratch_wr_tvalid),
    .m_axis_scratch_wr_tready (m_axis_scratch_wr_tready),
    .m_axis_scratch_wr_tdata  (m_axis_scratch_wr_tdata),
    .m_axis_scratch_wr_tuser  (m_axis_scratch_wr_tuser),
    .m_axis_scratch_wr_tlast  (m_axis_scratch_wr_tlast)
  );
endmodule
