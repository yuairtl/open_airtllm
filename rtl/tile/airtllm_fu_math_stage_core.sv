// II=1 streaming SwiGLU and ShortConv k=3 stage-overlap math core with registered boundaries.
// RTL_STRUCTURE: behavioral
// RTL_CHILD_INSTANCE_SITES: 0
module airtllm_fu_math_stage_core (
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic         i_clk,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic         i_rst_n,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         i_sw_soft_rst,
  // Control interface from u_fu_ctrl (gate_pair[0]=SC_PREFETCH, up_pair[0]=SC_FLUSH when SC)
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
  output logic         o_math_done_q,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         o_math_err_q,
  // Post-Fuse row_buf 64-bit read port (fixed 2-cycle latency)
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         o_pf_row_rd_en_q,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [12:0]  o_pf_row_rd_addr_q,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic [63:0]  i_pf_row_rd_data,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         i_pf_row_rd_valid,
  // Strictly registered interfaces to u_ram_banks
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         o_st_a_wr_en_q,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [9:0]   o_st_a_wr_addr_q,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [31:0]  o_st_a_wr_data_q,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [9:0]   o_st_a_rd_addr_q,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic [31:0]  i_st_a_rd_data,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         o_st_b_wr_en_q,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [9:0]   o_st_b_wr_addr_q,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [31:0]  o_st_b_wr_data_q,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [9:0]   o_st_b_rd_addr_q,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic [31:0]  i_st_b_rd_data,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         o_w0_wr_en_q,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [9:0]   o_w0_wr_addr_q,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [15:0]  o_w0_wr_data_q,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         o_w1_wr_en_q,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [9:0]   o_w1_wr_addr_q,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [15:0]  o_w1_wr_data_q,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         o_w2_wr_en_q,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [9:0]   o_w2_wr_addr_q,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [15:0]  o_w2_wr_data_q,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [9:0]   o_w_rd_addr_q,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic [15:0]  i_w0_rd_data,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic [15:0]  i_w1_rd_data,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic [15:0]  i_w2_rd_data,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         o_sc_c_wr_en_q,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [4:0]   o_sc_c_wr_pair_q,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [63:0]  o_sc_c_wr_pair_data_q,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [5:0]   o_sc_c_rd_idx_q,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic [31:0]  i_sc_c_rd_data,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         o_sw_g_wr_en_q,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [4:0]   o_sw_g_wr_pair_q,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [63:0]  o_sw_g_wr_pair_data_q,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [5:0]   o_sw_g_rd_idx_q,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic [31:0]  i_sw_g_rd_data,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         o_sc_bx_wr_en_q,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [5:0]   o_sc_bx_wr_addr_q,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [31:0]  o_sc_bx_wr_data_q,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [5:0]   o_sc_bx_rd_addr_q,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic [31:0]  i_sc_bx_rd_data,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         o_sc_acc_wr_en_q,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [5:0]   o_sc_acc_wr_addr_q,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [31:0]  o_sc_acc_wr_data_q,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [5:0]   o_sc_acc_rd_addr_q,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic [31:0]  i_sc_acc_rd_data,
  // Strictly registered operand interface to u_sc_mul (airtllm_fp32_mul_p2)
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         o_mul_valid_q,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [31:0]  o_mul_a_q,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [31:0]  o_mul_b_q,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         i_mul_valid,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic [31:0]  i_mul_prod,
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
  localparam bit [31:0] FP32_ZERO_VAL = airtllm_pkg::FP32_ZERO;
  localparam int unsigned FIFO_DEPTH  = 8;

  typedef enum logic [3:0] {
    M_IDLE      = 4'd0,
    M_SW_LD_G   = 4'd1,
    M_SW_LD_U   = 4'd2,
    M_SW_STREAM = 4'd3,
    M_SC_PF_REQ = 4'd4,
    M_SC_PF_RX  = 4'd5,
    M_SC_LD_C   = 4'd6,
    M_SC_LD_B   = 4'd7,
    M_SC_MUL_BX = 4'd8,
    M_SC_TAP0   = 4'd9,
    M_SC_TAP1   = 4'd10,
    M_SC_TAP2   = 4'd11,
    M_SC_FLUSH  = 4'd12,
    M_ERR       = 4'd13
  } fu_math_state_e;

  // Stage-2 local synchronous reset leaf.
  (* CLOCK_BUFFER_TYPE = "NONE", equivalent_register_removal = "no", shreg_extract = "no",
     keep = "true" *)
  logic local_rst_n_q;

  fu_math_state_e state_q;

  // Persistent ShortConv BRAM ping-pong state tracking across rows and chunks.
  logic        s0_is_bank_b_q;
  logic        st_a_zero_q;
  logic        st_b_zero_q;

  // Latched command geometry.
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [2:0]  cfg_row_slot_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [9:0]  cfg_gate_pair_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [9:0]  cfg_up_pair_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [6:0]  cfg_elem_cnt_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [10:0] cfg_h_tile_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [31:0] cfg_aux_base_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [7:0]  cfg_conv_w_off_q;

  // Tile, issue, receive, and DDR unpack/pack counters.
  logic [10:0] tile_base_q;
  logic [6:0]  tile_len_q;
  logic [6:0]  iss_cnt_q;
  logic [6:0]  rx_cnt_q;
  logic [2:0]  pf_seg_q;
  logic [10:0] pf_elem_q;
  logic [2:0]  pf_unpack_rem_q;
  logic        pf_req_step_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [127:0] pf_unpack_buf_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [15:0] sc_req_id_q;

  // II=1 B*X unpack alignment pipeline (2c aligned to u_ram_banks sw_g_rd_out_q).
  logic        bx_pace_q;
  logic        bx_hi_pend_q;
  logic        bx_v_d1_ev_q;
  logic        bx_v_d1_od_q;
  logic        bx_v_d2_ev_q;
  logic        bx_v_d2_od_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [5:0]  bx_rd_idx_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [31:0] bx_x_ev_d1_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [31:0] bx_x_od_d1_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [31:0] bx_x_d2_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [31:0] bx_x_od_d2_q;

  // II=1 BRAM36/LUTRAM read-to-req_fifo pipeline (3-stage aligned for BRAM DOA_REG=1).
  logic        rd_p0_v_q;
  logic        rd_p1_v_q;
  logic        rd_p2_v_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [5:0]  rd_p0_idx_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [5:0]  rd_p1_idx_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [5:0]  rd_p2_idx_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic        rd_p0_last_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic        rd_p1_last_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic        rd_p2_last_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [31:0] bx_rd_d2_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [31:0] acc_rd_d2_q;

  // Single-write-port distributed LUTRAM FIFO (8x97b) feeding m_axis_math_req at II=1.
  (* ram_style = "distributed" *)
  logic [96:0] req_fifo_mem [0:FIFO_DEPTH-1];
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [96:0] req_fifo_dout_q;
  logic [2:0]  req_wr_ptr_q;
  logic [2:0]  req_rd_ptr_q;
  logic [3:0]  req_cnt_q;

  // II=1 Tap-2 C * conv_out alignment pipeline (2c matching sc_c_rd_out_q + 2c u_sc_mul).
  logic        t2_res_d1_v_q;
  logic        t2_res_d2_v_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [31:0] t2_res_d1_val_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [31:0] t2_res_d2_val_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic        t2_res_d1_last_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic        t2_res_d2_last_q;
  logic        t2_mul_d1_v_q;
  logic        t2_mul_d2_v_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic        t2_mul_d0_last_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic        t2_mul_d1_last_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic        t2_mul_d2_last_q;

  // Single-write-port distributed LUTRAM FIFO (8x33b) feeding m_axis_fp32 at II=1.
  (* ram_style = "distributed" *)
  logic [32:0] out_fifo_mem [0:FIFO_DEPTH-1];
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [32:0] out_fifo_dout_q;
  logic [2:0]  out_wr_ptr_q;
  logic [2:0]  out_rd_ptr_q;
  logic [3:0]  out_cnt_q;

  // II=1 ShortConv state DDR flush pipeline + 8x129b distributed LUTRAM skid FIFO.
  (* ram_style = "distributed" *)
  logic [128:0] fl_fifo_mem [0:FIFO_DEPTH-1];
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [128:0] fl_fifo_dout_q;
  logic [2:0]   fl_wr_ptr_q;
  logic [2:0]   fl_rd_ptr_q;
  logic [3:0]   fl_cnt_q;
  logic         fl_rd_done_q;
  logic         fl_bank_idx_q;
  logic [10:0]  fl_elem_q;
  logic         fl_p0_v_q;
  logic         fl_p1_v_q;
  logic         fl_p2_v_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic         fl_p0_bank_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic         fl_p1_bank_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic         fl_p2_bank_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic         fl_p0_last_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic         fl_p1_last_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic         fl_p2_last_q;
  logic [1:0]   fl_pack_sub_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [95:0]  fl_pack_shift_q;

  // Strictly registered outputs to RAMs, u_sc_mul, row_buf, fp32_pipe, DDR, and u_fu_qwr.
  logic        math_done_q;
  logic        math_err_q;
  logic        pf_row_rd_en_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [12:0] pf_row_rd_addr_q;

  logic        st_a_wr_en_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [9:0]  st_a_wr_addr_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [31:0] st_a_wr_data_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [9:0]  st_a_rd_addr_q;
  logic        st_b_wr_en_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [9:0]  st_b_wr_addr_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [31:0] st_b_wr_data_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [9:0]  st_b_rd_addr_q;
  logic        w0_wr_en_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [9:0]  w0_wr_addr_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [15:0] w0_wr_data_q;
  logic        w1_wr_en_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [9:0]  w1_wr_addr_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [15:0] w1_wr_data_q;
  logic        w2_wr_en_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [9:0]  w2_wr_addr_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [15:0] w2_wr_data_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [9:0]  w_rd_addr_q;

  logic        sc_c_wr_en_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [4:0]  sc_c_wr_pair_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [63:0] sc_c_wr_pair_data_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [5:0]  sc_c_rd_idx_q;
  logic        sw_g_wr_en_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [4:0]  sw_g_wr_pair_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [63:0] sw_g_wr_pair_data_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [5:0]  sw_g_rd_idx_q;
  logic        sc_bx_wr_en_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [5:0]  sc_bx_wr_addr_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [31:0] sc_bx_wr_data_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [5:0]  sc_bx_rd_addr_q;
  logic        sc_acc_wr_en_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [5:0]  sc_acc_wr_addr_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [31:0] sc_acc_wr_data_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [5:0]  sc_acc_rd_addr_q;

  (* shreg_extract = "no" *)
  logic        mul_valid_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [31:0] mul_a_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [31:0] mul_b_q;

  logic        math_req_valid_q;

  logic        sc_rd_req_valid_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [95:0] sc_rd_req_pkt_q;

  logic        sc_wr_valid_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [39:0] sc_wr_addr_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [15:0] sc_wr_len_q;

  logic        fp32_out_valid_q;

  // Combinational intermediates.
  logic [10:0] cur_pair_addr;
  logic [2:0]  cur_eff_row;
  logic [5:0]  sw_pair_cnt;
  logic [5:0]  sc_tile_pairs;
  logic        req_can_load;
  logic        req_hs;
  logic        req_pipe_issue;
  logic [3:0]  req_pipe_used;
  logic        req_fifo_push;
  logic [96:0] req_fifo_din;
  logic        req_fifo_pop;

  logic        out_fifo_push;
  logic [32:0] out_fifo_din;
  logic        out_fifo_pop;
  logic        fp32_can_load;
  logic        fp32_hs;

  logic        fl_rd_issue;
  logic        fl_fifo_push;
  logic [128:0] fl_fifo_din;
  logic        fl_fifo_pop;
  logic        sc_wr_hs;
  logic        sc_wr_can_load;

  logic [31:0] cur_s0_val;
  logic [31:0] cur_s1_val;
  logic [31:0] cur_flush_val;
  logic        is_last_tile;
  logic [10:0] next_tile_rem;
  logic [6:0]  next_tile_len;
  logic [3:0]  tap2_out_used;
  logic        sw_res_fire;
  logic        tap01_res_fire;
  logic        tap2_res_fire;
  logic        sc_rd_fire;
  logic [15:0] sc_st_beats64;
  logic [15:0] sc_w_beats64;
  logic [31:0] sc_w_base_beat;

  /* verilator lint_off UNUSEDSIGNAL */
  logic unused_sig_sink;
  assign unused_sig_sink = (^i_math_elem_cnt[10:7]) ^ (^i_sc_h_tile[15:11]) ^
      (^i_sc_c_base) ^ (^s_axis_math_res_tdata[63:32]) ^ s_axis_math_res_tlast ^ i_sc_rd_last;
  /* verilator lint_on UNUSEDSIGNAL */

  // Registered output port assignments.
  assign o_math_done_q          = math_done_q;
  assign o_math_err_q           = math_err_q;
  assign o_pf_row_rd_en_q       = pf_row_rd_en_q;
  assign o_pf_row_rd_addr_q     = pf_row_rd_addr_q;

  assign o_st_a_wr_en_q         = st_a_wr_en_q;
  assign o_st_a_wr_addr_q       = st_a_wr_addr_q;
  assign o_st_a_wr_data_q       = st_a_wr_data_q;
  assign o_st_a_rd_addr_q       = st_a_rd_addr_q;
  assign o_st_b_wr_en_q         = st_b_wr_en_q;
  assign o_st_b_wr_addr_q       = st_b_wr_addr_q;
  assign o_st_b_wr_data_q       = st_b_wr_data_q;
  assign o_st_b_rd_addr_q       = st_b_rd_addr_q;
  assign o_w0_wr_en_q           = w0_wr_en_q;
  assign o_w0_wr_addr_q         = w0_wr_addr_q;
  assign o_w0_wr_data_q         = w0_wr_data_q;
  assign o_w1_wr_en_q           = w1_wr_en_q;
  assign o_w1_wr_addr_q         = w1_wr_addr_q;
  assign o_w1_wr_data_q         = w1_wr_data_q;
  assign o_w2_wr_en_q           = w2_wr_en_q;
  assign o_w2_wr_addr_q         = w2_wr_addr_q;
  assign o_w2_wr_data_q         = w2_wr_data_q;
  assign o_w_rd_addr_q          = w_rd_addr_q;
  assign o_sc_c_wr_en_q         = sc_c_wr_en_q;
  assign o_sc_c_wr_pair_q       = sc_c_wr_pair_q;
  assign o_sc_c_wr_pair_data_q  = sc_c_wr_pair_data_q;
  assign o_sc_c_rd_idx_q        = sc_c_rd_idx_q;
  assign o_sw_g_wr_en_q         = sw_g_wr_en_q;
  assign o_sw_g_wr_pair_q       = sw_g_wr_pair_q;
  assign o_sw_g_wr_pair_data_q  = sw_g_wr_pair_data_q;
  assign o_sw_g_rd_idx_q        = sw_g_rd_idx_q;
  assign o_sc_bx_wr_en_q        = sc_bx_wr_en_q;
  assign o_sc_bx_wr_addr_q      = sc_bx_wr_addr_q;
  assign o_sc_bx_wr_data_q      = sc_bx_wr_data_q;
  assign o_sc_bx_rd_addr_q      = sc_bx_rd_addr_q;
  assign o_sc_acc_wr_en_q       = sc_acc_wr_en_q;
  assign o_sc_acc_wr_addr_q     = sc_acc_wr_addr_q;
  assign o_sc_acc_wr_data_q     = sc_acc_wr_data_q;
  assign o_sc_acc_rd_addr_q     = sc_acc_rd_addr_q;

  assign o_mul_valid_q          = mul_valid_q;
  assign o_mul_a_q              = mul_a_q;
  assign o_mul_b_q              = mul_b_q;

  assign m_axis_math_req_tvalid = math_req_valid_q;
  assign m_axis_math_req_tdata  = req_fifo_dout_q[95:0];
  assign m_axis_math_req_tlast  = req_fifo_dout_q[96];
  assign o_sc_rd_req_valid      = sc_rd_req_valid_q;
  assign o_sc_rd_req_pkt        = sc_rd_req_pkt_q;
  assign o_sc_wr_valid          = sc_wr_valid_q;
  assign o_sc_wr_addr           = sc_wr_addr_q;
  assign o_sc_wr_len            = sc_wr_len_q;
  assign o_sc_wr_data           = fl_fifo_dout_q[127:0];
  assign o_sc_wr_last           = fl_fifo_dout_q[128];
  assign m_axis_fp32_tvalid     = fp32_out_valid_q;
  assign m_axis_fp32_tdata      = out_fifo_dout_q[31:0];
  assign m_axis_fp32_tlast      = out_fifo_dout_q[32];

  // Stage-2 local reset FF.
  // rtl-quality: allow sequential-block-without-reset -- Stage-2 local reset pipeline FF
  always_ff @(posedge i_clk) begin
    local_rst_n_q <= i_rst_n;
  end

  // Combinational geometry and backpressure credits.
  assign sw_pair_cnt   = cfg_elem_cnt_q[6:1];
  assign sc_tile_pairs = tile_len_q[6:1];
  assign req_hs        = math_req_valid_q && m_axis_math_req_tready;
  assign req_can_load  = (!math_req_valid_q) || m_axis_math_req_tready;
  assign fp32_hs       = fp32_out_valid_q && m_axis_fp32_tready;
  assign fp32_can_load = (!fp32_out_valid_q) || m_axis_fp32_tready;
  assign sc_wr_hs      = sc_wr_valid_q && i_sc_wr_ready;
  assign sc_wr_can_load = (!sc_wr_valid_q) || i_sc_wr_ready;
  assign is_last_tile  = ({4'd0, tile_len_q} + tile_base_q >= cfg_h_tile_q);
  assign next_tile_rem = cfg_h_tile_q - (tile_base_q + {4'd0, tile_len_q});
  assign next_tile_len = (next_tile_rem >= 11'd64) ? 7'd64 : next_tile_rem[6:0];

  assign sc_st_beats64  = {8'd0, cfg_h_tile_q[10:3]};
  assign sc_w_beats64   = {8'd0, cfg_h_tile_q[10:3]} + {9'd0, cfg_h_tile_q[10:4]};
  assign sc_w_base_beat = cfg_aux_base_q + {24'd0, cfg_conv_w_off_q};

  assign cur_s0_val = s0_is_bank_b_q ?
      (st_b_zero_q ? FP32_ZERO_VAL : i_st_b_rd_data) :
      (st_a_zero_q ? FP32_ZERO_VAL : i_st_a_rd_data);
  assign cur_s1_val = s0_is_bank_b_q ?
      (st_a_zero_q ? FP32_ZERO_VAL : i_st_a_rd_data) :
      (st_b_zero_q ? FP32_ZERO_VAL : i_st_b_rd_data);
  assign cur_flush_val = fl_p2_bank_q ? cur_s1_val : cur_s0_val;

  // Row-buffer address calculation with exact >2048 column overflow (row_slot + 3).
  always_comb begin
    cur_pair_addr = 11'd0;
    case (state_q)
      M_SW_LD_G:   cur_pair_addr = {1'b0, cfg_gate_pair_q} + {4'd0, iss_cnt_q};
      M_SW_LD_U:   cur_pair_addr = {1'b0, cfg_up_pair_q} + {4'd0, iss_cnt_q};
      M_SC_LD_C:   cur_pair_addr = {1'b0, cfg_h_tile_q[10:1]} + {1'b0, tile_base_q[10:1]} +
          {4'd0, iss_cnt_q};
      M_SC_LD_B:   cur_pair_addr = {1'b0, tile_base_q[10:1]} + {4'd0, iss_cnt_q};
      M_SC_MUL_BX: cur_pair_addr = cfg_h_tile_q + {1'b0, tile_base_q[10:1]} + {4'd0, iss_cnt_q};
      default:     cur_pair_addr = 11'd0;
    endcase
    cur_eff_row = cur_pair_addr[10] ? (cfg_row_slot_q + 3'd3) : cfg_row_slot_q;
  end

  // II=1 request FIFO credit check, payload build, and pop into m_axis_math_req.
  assign req_pipe_used = req_cnt_q + {3'd0, rd_p0_v_q} + {3'd0, rd_p1_v_q} + {3'd0, rd_p2_v_q};
  assign req_pipe_issue = (req_pipe_used < 4'd6) && (
      ((state_q == M_SW_STREAM) && (iss_cnt_q < cfg_elem_cnt_q)) ||
      (((state_q == M_SC_TAP0) || (state_q == M_SC_TAP1) || (state_q == M_SC_TAP2)) &&
       (iss_cnt_q < tile_len_q))
  );

  // SwiGLU LUTRAM arrives at rd_p1_v_q (2c); ShortConv BRAM36 arrives at rd_p2_v_q (3c).
  assign req_fifo_push = ((state_q == M_SW_STREAM) && rd_p1_v_q) ||
      (((state_q == M_SC_TAP0) || (state_q == M_SC_TAP1) || (state_q == M_SC_TAP2)) && rd_p2_v_q);

  always_comb begin
    req_fifo_din = 97'd0;
    case (state_q)
      M_SW_STREAM: begin
        req_fifo_din = {
          rd_p1_last_q,
          i_sc_c_rd_data,
          i_sw_g_rd_data,
          16'd0,
          {7'd0, rd_p1_idx_q},
          airtllm_pkg::MATH_OP_SILU_MUL
        };
      end
      M_SC_TAP0: begin
        req_fifo_din = {
          rd_p2_last_q,
          FP32_ZERO_VAL,
          cur_s0_val,
          i_w0_rd_data,
          {7'd0, rd_p2_idx_q},
          airtllm_pkg::MATH_OP_SC_MAC
        };
      end
      M_SC_TAP1: begin
        req_fifo_din = {
          rd_p2_last_q,
          acc_rd_d2_q,
          cur_s1_val,
          i_w1_rd_data,
          {7'd0, rd_p2_idx_q},
          airtllm_pkg::MATH_OP_SC_MAC
        };
      end
      default: begin
        req_fifo_din = {
          rd_p2_last_q,
          acc_rd_d2_q,
          bx_rd_d2_q,
          i_w2_rd_data,
          {7'd0, rd_p2_idx_q},
          airtllm_pkg::MATH_OP_SC_MAC
        };
      end
    endcase
  end

  assign req_fifo_pop  = (req_cnt_q != 4'd0) && req_can_load;

  // Math response ready & II=1 output FIFO push/pop control.
  assign tap2_out_used = out_cnt_q + {3'd0, t2_res_d1_v_q} + {3'd0, t2_res_d2_v_q} +
      {3'd0, mul_valid_q} + {3'd0, t2_mul_d1_v_q} + {3'd0, t2_mul_d2_v_q};

  always_comb begin
    s_axis_math_res_tready = 1'b0;
    case (state_q)
      M_SW_STREAM: s_axis_math_res_tready = (out_cnt_q < 4'd7);
      M_SC_TAP0,
      M_SC_TAP1:   s_axis_math_res_tready = 1'b1;
      M_SC_TAP2:   s_axis_math_res_tready = (tap2_out_used < 4'd6);
      default:     s_axis_math_res_tready = 1'b0;
    endcase
  end

  assign sw_res_fire    = (state_q == M_SW_STREAM) && s_axis_math_res_tvalid &&
      s_axis_math_res_tready;
  assign tap01_res_fire = ((state_q == M_SC_TAP0) || (state_q == M_SC_TAP1)) &&
      s_axis_math_res_tvalid && s_axis_math_res_tready;
  assign tap2_res_fire  = (state_q == M_SC_TAP2) && s_axis_math_res_tvalid &&
      s_axis_math_res_tready;

  assign out_fifo_push  = sw_res_fire || ((state_q == M_SC_TAP2) && i_mul_valid);
  assign out_fifo_din   = sw_res_fire ?
      {(rx_cnt_q + 7'd1 >= cfg_elem_cnt_q), s_axis_math_res_tdata[31:0]} :
      {t2_mul_d2_last_q, i_mul_prod};
  assign out_fifo_pop   = (out_cnt_q != 4'd0) && fp32_can_load;

  // II=1 ShortConv DDR state flush FIFO credit check (max 1 beat per 4 reads).
  assign fl_rd_issue   = (state_q == M_SC_FLUSH) && (!fl_rd_done_q) && (fl_cnt_q < 4'd6);
  assign fl_fifo_push  = (state_q == M_SC_FLUSH) && fl_p2_v_q && (fl_pack_sub_q == 2'd3);
  assign fl_fifo_din   = {fl_p2_last_q, cur_flush_val, fl_pack_shift_q};
  assign fl_fifo_pop   = (state_q == M_SC_FLUSH) && (fl_cnt_q != 4'd0) && sc_wr_can_load;

  assign o_sc_rd_ready = (state_q == M_SC_PF_RX) && (pf_unpack_rem_q == 3'd0);
  assign sc_rd_fire    = i_sc_rd_valid && o_sc_rd_ready;

  // Dedicated single-write-port distributed LUTRAM FIFOs (req, out, flush; 1c sync read).
  // rtl-quality: allow sequential-block-without-reset -- distributed LUTRAM request skid FIFO
  always_ff @(posedge i_clk) begin
    if (req_fifo_push) begin
      req_fifo_mem[req_wr_ptr_q] <= req_fifo_din;
    end
    if (req_fifo_pop) begin
      req_fifo_dout_q <= req_fifo_mem[req_rd_ptr_q];
    end
  end

  // rtl-quality: allow sequential-block-without-reset -- distributed LUTRAM output skid FIFO
  always_ff @(posedge i_clk) begin
    if (out_fifo_push) begin
      out_fifo_mem[out_wr_ptr_q] <= out_fifo_din;
    end
    if (out_fifo_pop) begin
      out_fifo_dout_q <= out_fifo_mem[out_rd_ptr_q];
    end
  end

  // rtl-quality: allow sequential-block-without-reset -- distributed LUTRAM flush skid FIFO
  always_ff @(posedge i_clk) begin
    if (fl_fifo_push) begin
      fl_fifo_mem[fl_wr_ptr_q] <= fl_fifo_din;
    end
    if (fl_fifo_pop) begin
      fl_fifo_dout_q <= fl_fifo_mem[fl_rd_ptr_q];
    end
  end

  // Control sequential block with Stage-2 local reset and synchronous software soft reset.
  always_ff @(posedge i_clk) begin
    if (!local_rst_n_q) begin
      state_q           <= M_IDLE;
      s0_is_bank_b_q    <= 1'b0;
      st_a_zero_q       <= 1'b1;
      st_b_zero_q       <= 1'b1;
      tile_base_q       <= 11'd0;
      tile_len_q        <= 7'd0;
      iss_cnt_q         <= 7'd0;
      rx_cnt_q          <= 7'd0;
      pf_seg_q          <= 3'd0;
      pf_elem_q         <= 11'd0;
      pf_unpack_rem_q   <= 3'd0;
      pf_req_step_q     <= 1'b0;
      bx_pace_q         <= 1'b0;
      bx_hi_pend_q      <= 1'b0;
      bx_v_d1_ev_q      <= 1'b0;
      bx_v_d1_od_q      <= 1'b0;
      bx_v_d2_ev_q      <= 1'b0;
      bx_v_d2_od_q      <= 1'b0;
      rd_p0_v_q         <= 1'b0;
      rd_p1_v_q         <= 1'b0;
      rd_p2_v_q         <= 1'b0;
      req_wr_ptr_q      <= 3'd0;
      req_rd_ptr_q      <= 3'd0;
      req_cnt_q         <= 4'd0;
      t2_res_d1_v_q     <= 1'b0;
      t2_res_d2_v_q     <= 1'b0;
      t2_mul_d1_v_q     <= 1'b0;
      t2_mul_d2_v_q     <= 1'b0;
      out_wr_ptr_q      <= 3'd0;
      out_rd_ptr_q      <= 3'd0;
      out_cnt_q         <= 4'd0;
      fl_wr_ptr_q       <= 3'd0;
      fl_rd_ptr_q       <= 3'd0;
      fl_cnt_q          <= 4'd0;
      fl_rd_done_q      <= 1'b0;
      fl_bank_idx_q     <= 1'b0;
      fl_elem_q         <= 11'd0;
      fl_p0_v_q         <= 1'b0;
      fl_p1_v_q         <= 1'b0;
      fl_p2_v_q         <= 1'b0;
      fl_pack_sub_q     <= 2'd0;
      math_done_q       <= 1'b0;
      math_err_q        <= 1'b0;
      pf_row_rd_en_q    <= 1'b0;
      st_a_wr_en_q      <= 1'b0;
      st_b_wr_en_q      <= 1'b0;
      w0_wr_en_q        <= 1'b0;
      w1_wr_en_q        <= 1'b0;
      w2_wr_en_q        <= 1'b0;
      sc_c_wr_en_q      <= 1'b0;
      sw_g_wr_en_q      <= 1'b0;
      sc_bx_wr_en_q     <= 1'b0;
      sc_acc_wr_en_q    <= 1'b0;
      mul_valid_q       <= 1'b0;
      math_req_valid_q  <= 1'b0;
      sc_rd_req_valid_q <= 1'b0;
      sc_wr_valid_q     <= 1'b0;
      fp32_out_valid_q  <= 1'b0;
    end else if (i_sw_soft_rst) begin
      state_q           <= M_IDLE;
      s0_is_bank_b_q    <= 1'b0;
      st_a_zero_q       <= 1'b1;
      st_b_zero_q       <= 1'b1;
      tile_base_q       <= 11'd0;
      tile_len_q        <= 7'd0;
      iss_cnt_q         <= 7'd0;
      rx_cnt_q          <= 7'd0;
      pf_seg_q          <= 3'd0;
      pf_elem_q         <= 11'd0;
      pf_unpack_rem_q   <= 3'd0;
      pf_req_step_q     <= 1'b0;
      bx_pace_q         <= 1'b0;
      bx_hi_pend_q      <= 1'b0;
      bx_v_d1_ev_q      <= 1'b0;
      bx_v_d1_od_q      <= 1'b0;
      bx_v_d2_ev_q      <= 1'b0;
      bx_v_d2_od_q      <= 1'b0;
      rd_p0_v_q         <= 1'b0;
      rd_p1_v_q         <= 1'b0;
      rd_p2_v_q         <= 1'b0;
      req_wr_ptr_q      <= 3'd0;
      req_rd_ptr_q      <= 3'd0;
      req_cnt_q         <= 4'd0;
      t2_res_d1_v_q     <= 1'b0;
      t2_res_d2_v_q     <= 1'b0;
      t2_mul_d1_v_q     <= 1'b0;
      t2_mul_d2_v_q     <= 1'b0;
      out_wr_ptr_q      <= 3'd0;
      out_rd_ptr_q      <= 3'd0;
      out_cnt_q         <= 4'd0;
      fl_wr_ptr_q       <= 3'd0;
      fl_rd_ptr_q       <= 3'd0;
      fl_cnt_q          <= 4'd0;
      fl_rd_done_q      <= 1'b0;
      fl_bank_idx_q     <= 1'b0;
      fl_elem_q         <= 11'd0;
      fl_p0_v_q         <= 1'b0;
      fl_p1_v_q         <= 1'b0;
      fl_p2_v_q         <= 1'b0;
      fl_pack_sub_q     <= 2'd0;
      math_done_q       <= 1'b0;
      math_err_q        <= 1'b0;
      pf_row_rd_en_q    <= 1'b0;
      st_a_wr_en_q      <= 1'b0;
      st_b_wr_en_q      <= 1'b0;
      w0_wr_en_q        <= 1'b0;
      w1_wr_en_q        <= 1'b0;
      w2_wr_en_q        <= 1'b0;
      sc_c_wr_en_q      <= 1'b0;
      sw_g_wr_en_q      <= 1'b0;
      sc_bx_wr_en_q     <= 1'b0;
      sc_acc_wr_en_q    <= 1'b0;
      mul_valid_q       <= 1'b0;
      math_req_valid_q  <= 1'b0;
      sc_rd_req_valid_q <= 1'b0;
      sc_wr_valid_q     <= 1'b0;
      fp32_out_valid_q  <= 1'b0;
    end else begin
      math_done_q    <= 1'b0;
      math_err_q     <= 1'b0;
      pf_row_rd_en_q <= 1'b0;
      st_a_wr_en_q   <= 1'b0;
      st_b_wr_en_q   <= 1'b0;
      w0_wr_en_q     <= 1'b0;
      w1_wr_en_q     <= 1'b0;
      w2_wr_en_q     <= 1'b0;
      sc_c_wr_en_q   <= 1'b0;
      sw_g_wr_en_q   <= 1'b0;
      sc_bx_wr_en_q  <= 1'b0;
      sc_acc_wr_en_q <= 1'b0;
      mul_valid_q    <= 1'b0;

      // Global request FIFO and m_axis_math_req handshake.
      if (req_fifo_push) begin
        req_wr_ptr_q <= req_wr_ptr_q + 3'd1;
      end
      if (req_fifo_pop) begin
        req_rd_ptr_q     <= req_rd_ptr_q + 3'd1;
        math_req_valid_q <= 1'b1;
      end else if (req_hs) begin
        math_req_valid_q <= 1'b0;
      end
      case ({req_fifo_push, req_fifo_pop})
        2'b10:   req_cnt_q <= req_cnt_q + 4'd1;
        2'b01:   req_cnt_q <= req_cnt_q - 4'd1;
        default: req_cnt_q <= req_cnt_q;
      endcase

      // Global output FIFO and m_axis_fp32 handshake.
      if (out_fifo_push) begin
        out_wr_ptr_q <= out_wr_ptr_q + 3'd1;
      end
      if (out_fifo_pop) begin
        out_rd_ptr_q     <= out_rd_ptr_q + 3'd1;
        fp32_out_valid_q <= 1'b1;
      end else if (fp32_hs) begin
        fp32_out_valid_q <= 1'b0;
      end
      case ({out_fifo_push, out_fifo_pop})
        2'b10:   out_cnt_q <= out_cnt_q + 4'd1;
        2'b01:   out_cnt_q <= out_cnt_q - 4'd1;
        default: out_cnt_q <= out_cnt_q;
      endcase

      // Shared read-to-request valid pipeline (cleared on state transitions below).
      rd_p0_v_q <= req_pipe_issue;
      rd_p1_v_q <= rd_p0_v_q;
      rd_p2_v_q <= rd_p1_v_q;

      t2_mul_d1_v_q <= mul_valid_q;
      t2_mul_d2_v_q <= t2_mul_d1_v_q;

      case (state_q)
        M_IDLE: begin
          rd_p0_v_q <= 1'b0;
          rd_p1_v_q <= 1'b0;
          rd_p2_v_q <= 1'b0;
          if (i_math_start) begin
            iss_cnt_q     <= 7'd0;
            rx_cnt_q      <= 7'd0;
            req_wr_ptr_q  <= 3'd0;
            req_rd_ptr_q  <= 3'd0;
            req_cnt_q     <= 4'd0;
            out_wr_ptr_q  <= 3'd0;
            out_rd_ptr_q  <= 3'd0;
            out_cnt_q     <= 4'd0;
            t2_res_d1_v_q <= 1'b0;
            t2_res_d2_v_q <= 1'b0;
            if (!i_math_is_sc) begin
              state_q <= M_SW_LD_G;
            end else if (i_math_gate_pair[0]) begin
              s0_is_bank_b_q  <= 1'b0;
              st_a_zero_q     <= i_sc_clear_state;
              st_b_zero_q     <= i_sc_clear_state;
              pf_req_step_q   <= i_sc_clear_state;
              pf_seg_q        <= i_sc_clear_state ? 3'd2 : 3'd0;
              pf_elem_q       <= 11'd0;
              pf_unpack_rem_q <= 3'd0;
              state_q         <= M_SC_PF_REQ;
            end else if (i_math_up_pair[0]) begin
              fl_wr_ptr_q   <= 3'd0;
              fl_rd_ptr_q   <= 3'd0;
              fl_cnt_q      <= 4'd0;
              fl_rd_done_q  <= 1'b0;
              fl_bank_idx_q <= 1'b0;
              fl_elem_q     <= 11'd0;
              fl_p0_v_q     <= 1'b0;
              fl_p1_v_q     <= 1'b0;
              fl_p2_v_q     <= 1'b0;
              fl_pack_sub_q <= 2'd0;
              state_q       <= M_SC_FLUSH;
            end else begin
              tile_base_q <= 11'd0;
              tile_len_q  <= (i_sc_h_tile[10:0] >= 11'd64) ? 7'd64 : i_sc_h_tile[6:0];
              state_q     <= M_SC_LD_C;
            end
          end
        end

        M_SW_LD_G: begin
          if (iss_cnt_q < {1'b0, sw_pair_cnt}) begin
            pf_row_rd_en_q <= 1'b1;
            iss_cnt_q      <= iss_cnt_q + 7'd1;
          end
          if (i_pf_row_rd_valid) begin
            sw_g_wr_en_q <= 1'b1;
            if (rx_cnt_q + 7'd1 >= {1'b0, sw_pair_cnt}) begin
              iss_cnt_q <= 7'd0;
              rx_cnt_q  <= 7'd0;
              state_q   <= M_SW_LD_U;
            end else begin
              rx_cnt_q <= rx_cnt_q + 7'd1;
            end
          end
        end

        M_SW_LD_U: begin
          if (iss_cnt_q < {1'b0, sw_pair_cnt}) begin
            pf_row_rd_en_q <= 1'b1;
            iss_cnt_q      <= iss_cnt_q + 7'd1;
          end
          if (i_pf_row_rd_valid) begin
            sc_c_wr_en_q <= 1'b1;
            if (rx_cnt_q + 7'd1 >= {1'b0, sw_pair_cnt}) begin
              iss_cnt_q <= 7'd0;
              rx_cnt_q  <= 7'd0;
              state_q   <= M_SW_STREAM;
            end else begin
              rx_cnt_q <= rx_cnt_q + 7'd1;
            end
          end
        end

        M_SW_STREAM: begin
          if (req_pipe_issue) begin
            iss_cnt_q <= iss_cnt_q + 7'd1;
          end
          if (sw_res_fire) begin
            rx_cnt_q <= rx_cnt_q + 7'd1;
          end
          if ((rx_cnt_q >= cfg_elem_cnt_q) && (out_cnt_q == 4'd0) && (!fp32_out_valid_q)) begin
            rd_p0_v_q   <= 1'b0;
            rd_p1_v_q   <= 1'b0;
            rd_p2_v_q   <= 1'b0;
            math_done_q <= 1'b1;
            state_q     <= M_IDLE;
          end
        end

        M_SC_PF_REQ: begin
          if (!sc_rd_req_valid_q) begin
            sc_rd_req_valid_q <= 1'b1;
          end else if (i_sc_rd_req_ready) begin
            sc_rd_req_valid_q <= 1'b0;
            state_q           <= M_SC_PF_RX;
          end
        end

        M_SC_PF_RX: begin
          if (sc_rd_fire) begin
            pf_unpack_rem_q <= 3'd4;
          end else if (pf_unpack_rem_q != 3'd0) begin
            pf_unpack_rem_q <= pf_unpack_rem_q - 3'd1;
            case (pf_seg_q)
              3'd0: st_a_wr_en_q <= 1'b1;
              3'd1: st_b_wr_en_q <= 1'b1;
              3'd2: w0_wr_en_q   <= 1'b1;
              3'd3: w1_wr_en_q   <= 1'b1;
              default: w2_wr_en_q <= 1'b1;
            endcase
            if (pf_elem_q + 11'd1 >= cfg_h_tile_q) begin
              pf_elem_q <= 11'd0;
              if (pf_seg_q == 3'd4) begin
                math_done_q <= 1'b1;
                state_q     <= M_IDLE;
              end else if (pf_seg_q == 3'd1) begin
                pf_seg_q      <= 3'd2;
                pf_req_step_q <= 1'b1;
                state_q       <= M_SC_PF_REQ;
              end else begin
                pf_seg_q <= pf_seg_q + 3'd1;
              end
            end else begin
              pf_elem_q <= pf_elem_q + 11'd1;
            end
          end
        end

        M_SC_LD_C: begin
          if (iss_cnt_q < {1'b0, sc_tile_pairs}) begin
            pf_row_rd_en_q <= 1'b1;
            iss_cnt_q      <= iss_cnt_q + 7'd1;
          end
          if (i_pf_row_rd_valid) begin
            sc_c_wr_en_q <= 1'b1;
            if (rx_cnt_q + 7'd1 >= {1'b0, sc_tile_pairs}) begin
              iss_cnt_q <= 7'd0;
              rx_cnt_q  <= 7'd0;
              state_q   <= M_SC_LD_B;
            end else begin
              rx_cnt_q <= rx_cnt_q + 7'd1;
            end
          end
        end

        M_SC_LD_B: begin
          if (iss_cnt_q < {1'b0, sc_tile_pairs}) begin
            pf_row_rd_en_q <= 1'b1;
            iss_cnt_q      <= iss_cnt_q + 7'd1;
          end
          if (i_pf_row_rd_valid) begin
            sw_g_wr_en_q <= 1'b1;
            if (rx_cnt_q + 7'd1 >= {1'b0, sc_tile_pairs}) begin
              iss_cnt_q    <= 7'd0;
              rx_cnt_q     <= 7'd0;
              bx_pace_q    <= 1'b0;
              bx_hi_pend_q <= 1'b0;
              bx_v_d1_ev_q <= 1'b0;
              bx_v_d1_od_q <= 1'b0;
              bx_v_d2_ev_q <= 1'b0;
              bx_v_d2_od_q <= 1'b0;
              state_q      <= M_SC_MUL_BX;
            end else begin
              rx_cnt_q <= rx_cnt_q + 7'd1;
            end
          end
        end

        M_SC_MUL_BX: begin
          if (iss_cnt_q < {1'b0, sc_tile_pairs}) begin
            if (!bx_pace_q) begin
              pf_row_rd_en_q <= 1'b1;
              iss_cnt_q      <= iss_cnt_q + 7'd1;
              bx_pace_q      <= 1'b1;
            end else begin
              bx_pace_q <= 1'b0;
            end
          end

          bx_hi_pend_q <= i_pf_row_rd_valid;
          bx_v_d1_ev_q <= i_pf_row_rd_valid;
          bx_v_d1_od_q <= bx_hi_pend_q;
          bx_v_d2_ev_q <= bx_v_d1_ev_q;
          bx_v_d2_od_q <= bx_v_d1_od_q;
          if (bx_v_d2_ev_q || bx_v_d2_od_q) begin
            mul_valid_q <= 1'b1;
          end

          if (i_mul_valid) begin
            sc_bx_wr_en_q <= 1'b1;
            if (rx_cnt_q + 7'd1 >= tile_len_q) begin
              iss_cnt_q <= 7'd0;
              rx_cnt_q  <= 7'd0;
              rd_p0_v_q <= 1'b0;
              rd_p1_v_q <= 1'b0;
              rd_p2_v_q <= 1'b0;
              state_q   <= M_SC_TAP0;
            end else begin
              rx_cnt_q <= rx_cnt_q + 7'd1;
            end
          end
        end

        M_SC_TAP0: begin
          if (req_pipe_issue) begin
            iss_cnt_q <= iss_cnt_q + 7'd1;
          end
          if (tap01_res_fire) begin
            sc_acc_wr_en_q <= 1'b1;
            if (rx_cnt_q + 7'd1 >= tile_len_q) begin
              iss_cnt_q <= 7'd0;
              rx_cnt_q  <= 7'd0;
              rd_p0_v_q <= 1'b0;
              rd_p1_v_q <= 1'b0;
              rd_p2_v_q <= 1'b0;
              state_q   <= M_SC_TAP1;
            end else begin
              rx_cnt_q <= rx_cnt_q + 7'd1;
            end
          end
        end

        M_SC_TAP1: begin
          if (req_pipe_issue) begin
            iss_cnt_q <= iss_cnt_q + 7'd1;
          end
          if (tap01_res_fire) begin
            sc_acc_wr_en_q <= 1'b1;
            if (rx_cnt_q + 7'd1 >= tile_len_q) begin
              iss_cnt_q     <= 7'd0;
              rx_cnt_q      <= 7'd0;
              rd_p0_v_q     <= 1'b0;
              rd_p1_v_q     <= 1'b0;
              rd_p2_v_q     <= 1'b0;
              t2_res_d1_v_q <= 1'b0;
              t2_res_d2_v_q <= 1'b0;
              state_q       <= M_SC_TAP2;
            end else begin
              rx_cnt_q <= rx_cnt_q + 7'd1;
            end
          end
        end

        M_SC_TAP2: begin
          if (req_pipe_issue) begin
            iss_cnt_q <= iss_cnt_q + 7'd1;
          end
          if (rd_p2_v_q) begin
            if (s0_is_bank_b_q) begin
              st_b_wr_en_q <= 1'b1;
            end else begin
              st_a_wr_en_q <= 1'b1;
            end
          end

          t2_res_d1_v_q <= tap2_res_fire;
          t2_res_d2_v_q <= t2_res_d1_v_q;
          if (tap2_res_fire) begin
            rx_cnt_q <= rx_cnt_q + 7'd1;
          end
          if (t2_res_d2_v_q) begin
            mul_valid_q <= 1'b1;
          end

          if ((rx_cnt_q >= tile_len_q) && (!t2_res_d1_v_q) && (!t2_res_d2_v_q) &&
              (!mul_valid_q) && (!t2_mul_d1_v_q) && (!t2_mul_d2_v_q) &&
              (out_cnt_q == 4'd0) && (!fp32_out_valid_q)) begin
            rd_p0_v_q <= 1'b0;
            rd_p1_v_q <= 1'b0;
            rd_p2_v_q <= 1'b0;
            if (is_last_tile) begin
              if (s0_is_bank_b_q) begin
                st_b_zero_q <= 1'b0;
              end else begin
                st_a_zero_q <= 1'b0;
              end
              s0_is_bank_b_q <= ~s0_is_bank_b_q;
              math_done_q    <= 1'b1;
              state_q        <= M_IDLE;
            end else begin
              tile_base_q <= tile_base_q + {4'd0, tile_len_q};
              tile_len_q  <= next_tile_len;
              iss_cnt_q   <= 7'd0;
              rx_cnt_q    <= 7'd0;
              state_q     <= M_SC_LD_C;
            end
          end
        end

        M_SC_FLUSH: begin
          fl_p0_v_q <= fl_rd_issue;
          fl_p1_v_q <= fl_p0_v_q;
          fl_p2_v_q <= fl_p1_v_q;

          if (fl_rd_issue) begin
            if (fl_elem_q + 11'd1 >= cfg_h_tile_q) begin
              fl_elem_q <= 11'd0;
              if (fl_bank_idx_q) begin
                fl_rd_done_q <= 1'b1;
              end else begin
                fl_bank_idx_q <= 1'b1;
              end
            end else begin
              fl_elem_q <= fl_elem_q + 11'd1;
            end
          end

          if (fl_p2_v_q) begin
            fl_pack_sub_q <= fl_pack_sub_q + 2'd1;
          end

          if (fl_fifo_push) begin
            fl_wr_ptr_q <= fl_wr_ptr_q + 3'd1;
          end
          if (fl_fifo_pop) begin
            fl_rd_ptr_q   <= fl_rd_ptr_q + 3'd1;
            sc_wr_valid_q <= 1'b1;
          end else if (sc_wr_hs) begin
            sc_wr_valid_q <= 1'b0;
            if (fl_fifo_dout_q[128]) begin
              math_done_q <= 1'b1;
              state_q     <= M_IDLE;
            end
          end
          case ({fl_fifo_push, fl_fifo_pop})
            2'b10:   fl_cnt_q <= fl_cnt_q + 4'd1;
            2'b01:   fl_cnt_q <= fl_cnt_q - 4'd1;
            default: fl_cnt_q <= fl_cnt_q;
          endcase
        end

        default: begin
          math_err_q <= 1'b1;
          state_q    <= M_IDLE;
        end
      endcase
    end
  end

  // Reset-free datapath, address, operand, and packet payload registers.
  // rtl-quality: allow sequential-block-without-reset -- reset-free math datapath registers
  always_ff @(posedge i_clk) begin
    if ((state_q == M_IDLE) && i_math_start) begin
      cfg_row_slot_q   <= i_math_row_slot;
      cfg_gate_pair_q  <= i_math_gate_pair;
      cfg_up_pair_q    <= i_math_up_pair;
      cfg_elem_cnt_q   <= i_math_elem_cnt[6:0];
      cfg_h_tile_q     <= i_sc_h_tile[10:0];
      cfg_aux_base_q   <= i_sc_aux_base_beat;
      cfg_conv_w_off_q <= i_sc_conv_w_off;
      bx_rd_idx_q      <= 6'd0;
    end

    // Row-buffer read address output register.
    if (((state_q == M_SW_LD_G) && (iss_cnt_q < {1'b0, sw_pair_cnt})) ||
        ((state_q == M_SW_LD_U) && (iss_cnt_q < {1'b0, sw_pair_cnt})) ||
        ((state_q == M_SC_LD_C) && (iss_cnt_q < {1'b0, sc_tile_pairs})) ||
        ((state_q == M_SC_LD_B) && (iss_cnt_q < {1'b0, sc_tile_pairs})) ||
        ((state_q == M_SC_MUL_BX) && (iss_cnt_q < {1'b0, sc_tile_pairs}) && (!bx_pace_q))) begin
      pf_row_rd_addr_q <= {cur_eff_row, cur_pair_addr[9:0]};
    end

    // LUTRAM write addresses/data for Gate/B and Up/C loads.
    if ((state_q == M_SW_LD_G) || (state_q == M_SC_LD_B)) begin
      if (i_pf_row_rd_valid) begin
        sw_g_wr_pair_q      <= rx_cnt_q[4:0];
        sw_g_wr_pair_data_q <= i_pf_row_rd_data;
      end
    end
    if ((state_q == M_SW_LD_U) || (state_q == M_SC_LD_C)) begin
      if (i_pf_row_rd_valid) begin
        sc_c_wr_pair_q      <= rx_cnt_q[4:0];
        sc_c_wr_pair_data_q <= i_pf_row_rd_data;
      end
    end

    // Reset bx_rd_idx_q upon transitioning into M_SC_MUL_BX.
    if ((state_q == M_SC_LD_B) && i_pf_row_rd_valid &&
        (rx_cnt_q + 7'd1 >= {1'b0, sc_tile_pairs})) begin
      bx_rd_idx_q <= 6'd0;
    end

    // ShortConv DDR read request packet build.
    if ((state_q == M_SC_PF_REQ) && (!sc_rd_req_valid_q)) begin
      sc_req_id_q <= sc_req_id_q + 16'd1;
      if (!pf_req_step_q) begin
        sc_rd_req_pkt_q <= {
          16'd0,
          sc_req_id_q,
          1'b0,
          1'b0,
          airtllm_pkg::HUB_AUX_EMB,
          airtllm_pkg::PS_MODE_A_CH2,
          airtllm_pkg::MEM_TAG_SC,
          sc_st_beats64,
          {2'd0, cfg_aux_base_q, 6'd0}
        };
      end else begin
        sc_rd_req_pkt_q <= {
          16'd0,
          sc_req_id_q,
          1'b0,
          1'b0,
          airtllm_pkg::HUB_AUX_EMB,
          airtllm_pkg::PS_MODE_A_CH2,
          airtllm_pkg::MEM_TAG_SC,
          sc_w_beats64,
          {2'd0, sc_w_base_beat, 6'd0}
        };
      end
    end

    // ShortConv DDR prefetch 128b -> 4x32b unpack into state & weight BRAMs.
    if (state_q == M_SC_PF_RX) begin
      if (sc_rd_fire) begin
        pf_unpack_buf_q <= i_sc_rd_data;
      end else if (pf_unpack_rem_q != 3'd0) begin
        pf_unpack_buf_q <= {32'd0, pf_unpack_buf_q[127:32]};
        case (pf_seg_q)
          3'd0: begin
            st_a_wr_addr_q <= pf_elem_q[9:0];
            st_a_wr_data_q <= pf_unpack_buf_q[31:0];
          end
          3'd1: begin
            st_b_wr_addr_q <= pf_elem_q[9:0];
            st_b_wr_data_q <= pf_unpack_buf_q[31:0];
          end
          3'd2: begin
            w0_wr_addr_q <= pf_elem_q[9:0];
            w0_wr_data_q <= pf_unpack_buf_q[31:16];
          end
          3'd3: begin
            w1_wr_addr_q <= pf_elem_q[9:0];
            w1_wr_data_q <= pf_unpack_buf_q[31:16];
          end
          default: begin
            w2_wr_addr_q <= pf_elem_q[9:0];
            w2_wr_data_q <= pf_unpack_buf_q[31:16];
          end
        endcase
      end
    end

    // II=1 B * X alignment and multiply pipeline -> sc_bx_mem.
    if (state_q == M_SC_MUL_BX) begin
      if (i_pf_row_rd_valid) begin
        sw_g_rd_idx_q <= bx_rd_idx_q;
        bx_rd_idx_q   <= bx_rd_idx_q + 6'd1;
        bx_x_ev_d1_q  <= i_pf_row_rd_data[31:0];
        bx_x_od_d1_q  <= i_pf_row_rd_data[63:32];
      end else if (bx_hi_pend_q) begin
        sw_g_rd_idx_q <= bx_rd_idx_q;
        bx_rd_idx_q   <= bx_rd_idx_q + 6'd1;
      end

      if (bx_v_d1_ev_q) begin
        bx_x_d2_q    <= bx_x_ev_d1_q;
        bx_x_od_d2_q <= bx_x_od_d1_q;
      end else if (bx_v_d1_od_q) begin
        bx_x_d2_q <= bx_x_od_d2_q;
      end

      if (bx_v_d2_ev_q || bx_v_d2_od_q) begin
        mul_a_q <= i_sw_g_rd_data;
        mul_b_q <= bx_x_d2_q;
      end

      if (i_mul_valid) begin
        sc_bx_wr_addr_q <= rx_cnt_q[5:0];
        sc_bx_wr_data_q <= i_mul_prod;
      end
    end

    // II=1 SwiGLU and ShortConv Tap 0/1/2 read address & alignment pipeline.
    if (req_pipe_issue) begin
      rd_p0_idx_q  <= iss_cnt_q[5:0];
      rd_p0_last_q <= (state_q == M_SW_STREAM) ?
          (iss_cnt_q + 7'd1 >= cfg_elem_cnt_q) : (iss_cnt_q + 7'd1 >= tile_len_q);
      if (state_q == M_SW_STREAM) begin
        sw_g_rd_idx_q <= iss_cnt_q[5:0];
        sc_c_rd_idx_q <= iss_cnt_q[5:0];
      end else begin
        st_a_rd_addr_q   <= tile_base_q[9:0] + {4'd0, iss_cnt_q[5:0]};
        st_b_rd_addr_q   <= tile_base_q[9:0] + {4'd0, iss_cnt_q[5:0]};
        w_rd_addr_q      <= tile_base_q[9:0] + {4'd0, iss_cnt_q[5:0]};
        sc_bx_rd_addr_q  <= iss_cnt_q[5:0];
        sc_acc_rd_addr_q <= iss_cnt_q[5:0];
      end
    end
    rd_p1_idx_q  <= rd_p0_idx_q;
    rd_p2_idx_q  <= rd_p1_idx_q;
    rd_p1_last_q <= rd_p0_last_q;
    rd_p2_last_q <= rd_p1_last_q;
    bx_rd_d2_q   <= i_sc_bx_rd_data;
    acc_rd_d2_q  <= i_sc_acc_rd_data;

    // Tap 2 writes bx into old s0 BRAM36 bank at full II=1.
    if ((state_q == M_SC_TAP2) && rd_p2_v_q) begin
      if (s0_is_bank_b_q) begin
        st_b_wr_addr_q <= tile_base_q[9:0] + {4'd0, rd_p2_idx_q};
        st_b_wr_data_q <= bx_rd_d2_q;
      end else begin
        st_a_wr_addr_q <= tile_base_q[9:0] + {4'd0, rd_p2_idx_q};
        st_a_wr_data_q <= bx_rd_d2_q;
      end
    end

    if (tap01_res_fire) begin
      sc_acc_wr_addr_q <= rx_cnt_q[5:0];
      sc_acc_wr_data_q <= s_axis_math_res_tdata[31:0];
    end

    // II=1 Tap 2 C * conv_out pipeline (2-cycle aligned with u_ram_banks sc_c_rd_out_q).
    if (state_q == M_SC_TAP2) begin
      if (tap2_res_fire) begin
        sc_c_rd_idx_q    <= rx_cnt_q[5:0];
        t2_res_d1_val_q  <= s_axis_math_res_tdata[31:0];
        t2_res_d1_last_q <= is_last_tile && (rx_cnt_q + 7'd1 >= tile_len_q);
      end
      t2_res_d2_val_q  <= t2_res_d1_val_q;
      t2_res_d2_last_q <= t2_res_d1_last_q;
      if (t2_res_d2_v_q) begin
        mul_a_q          <= i_sc_c_rd_data;
        mul_b_q          <= t2_res_d2_val_q;
        t2_mul_d0_last_q <= t2_res_d2_last_q;
      end
    end
    t2_mul_d1_last_q <= t2_mul_d0_last_q;
    t2_mul_d2_last_q <= t2_mul_d1_last_q;

    // II=1 ShortConv DDR state flush reads, 4x32b pack, and address/length launch.
    if (state_q == M_SC_FLUSH) begin
      if (fl_rd_issue) begin
        st_a_rd_addr_q <= fl_elem_q[9:0];
        st_b_rd_addr_q <= fl_elem_q[9:0];
        fl_p0_bank_q   <= fl_bank_idx_q;
        fl_p0_last_q   <= fl_bank_idx_q && (fl_elem_q + 11'd1 >= cfg_h_tile_q);
      end
      fl_p1_bank_q <= fl_p0_bank_q;
      fl_p2_bank_q <= fl_p1_bank_q;
      fl_p1_last_q <= fl_p0_last_q;
      fl_p2_last_q <= fl_p1_last_q;

      if (fl_p2_v_q && (fl_pack_sub_q != 2'd3)) begin
        fl_pack_shift_q <= {cur_flush_val, fl_pack_shift_q[95:32]};
      end

      if (fl_fifo_pop) begin
        sc_wr_addr_q <= {2'd0, cfg_aux_base_q, 6'd0};
        sc_wr_len_q  <= {6'd0, cfg_h_tile_q[10:1]};
      end
    end
  end
endmodule
