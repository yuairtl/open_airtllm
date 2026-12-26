// Pure wiring wrapper for 48-lane BFP41 Post-Fuse, folded 4-lane deq, RowBuf, and TopK-16.
// RTL_STRUCTURE: wiring
// RTL_CHILD_INSTANCE_SITES: 5
module airtllm_post_fuse #(
  parameter bit PF_DSP_ALU_EN = 1'b1
) (
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic          i_clk,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic          i_rst_n,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic          i_pf_ctrl_valid,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic [63:0]   i_pf_ctrl_word,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic          o_pf_drain_idle,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic          o_pf_deq_drain_busy,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic          o_pf_err,
  // Inputs from DSP bank, Act RAM, and Wbuf Replay
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic [3071:0] i_dsp_acc_bus,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic [95:0]   i_ascale_bus,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic [767:0]  i_wscale_bus,
  // FA-2 2:1 direct bypass stream
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic          s_axis_fa_in_tvalid,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic          s_axis_fa_in_tready,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic [127:0]  s_axis_fa_in_tdata,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic [3:0]    s_axis_fa_in_tuser,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic          s_axis_fa_in_tlast,
  // Row-buffer read ports for Fused-MLP and FA-2 QK-Norm
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic          i_fu_row_rd_en,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic [12:0]   i_fu_row_rd_addr,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [63:0]   o_fu_row_rd_data,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic          o_fu_row_rd_valid,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic          i_fa2_row_rd_en,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic [12:0]   i_fa2_row_rd_addr,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [63:0]   o_fa2_row_rd_data,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic          o_fa2_row_rd_valid,
  // Result stream out to Tile -> CDC / CH2 FIFO -> VecHub AllReduce
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic          m_axis_res_tvalid,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic          m_axis_res_tready,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [127:0]  m_axis_res_tdata,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [3:0]    m_axis_res_tuser,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic          m_axis_res_tlast
);
  // Shared low-fanout broadcast controls to both 24-lane BFP41 banks.
  logic [5:0]   lane_soft_clr;
  logic [5:0]   lane_step_valid;
  logic [5:0]   lane_step_first_k;
  logic [5:0]   lane_step_k_last;
  logic [44:0]  lane_ascale_mag;

  // Bank-localized control, scale, and narrowed 208b snapshot links (lo: 0..7, hi: 8..15).
  logic [5:0]   lo_w8_lo_we;
  logic [5:0]   lo_cap_we;
  logic [5:0]   lo_step_sel_rb;
  logic [5:0]   lo_step_w8;
  logic [87:0]  lo_wscale_ef;
  logic [5:0]   lo_snap_pop;
  logic [2:0]   lo_drain_half_sel;
  logic [1:0]   lo_drain_band_sel;
  logic [163:0] lo_snap_mant;
  logic [39:0]  lo_snap_exp;
  logic [3:0]   lo_snap_valid;

  logic [5:0]   hi_w8_lo_we;
  logic [5:0]   hi_cap_we;
  logic [5:0]   hi_step_sel_rb;
  logic [5:0]   hi_step_w8;
  logic [87:0]  hi_wscale_ef;
  logic [5:0]   hi_snap_pop;
  logic [2:0]   hi_drain_half_sel;
  logic [1:0]   hi_drain_band_sel;
  logic [163:0] hi_snap_mant;
  logic [39:0]  hi_snap_exp;
  logic [3:0]   hi_snap_valid;

  // Single folded dequantizer-to-row-buffer and dequantizer-to-direct 128-bit streams.
  logic         deq_row_valid;
  logic [127:0] deq_row_data;
  logic [2:0]   deq_row_slot;
  logic [8:0]   deq_row_word;
  logic         deq_row_half;
  logic         deq_row_rmw;
  logic         deq_row_op_last;
  logic         deq_direct_valid;
  logic [127:0] deq_direct_data;
  logic         deq_direct_last;
  logic         deq_busy;
  logic         deq_err;

  // Row-buffer to drain-engine internal read and status links.
  logic         drain_row_rd_en;
  logic [11:0]  drain_row_rd_addr;
  logic [127:0] row_buf_drain_rd_data;
  logic         row_buf_drain_rd_valid;
  logic         row_buf_store_done;
  logic         row_buf_busy;
  logic         row_buf_err;

  // Low 8 columns (cols 0..7) x 3 bands = 24 point-to-point BFP41 accumulator lanes.
  airtllm_pf_bfp_bank #(
    .PF_DSP_ALU_EN (PF_DSP_ALU_EN)
  ) u_pf_bfp_lo (
    .i_clk                (i_clk),
    .i_soft_clr_bus       (lane_soft_clr),
    .i_w8_lo_we_bus       (lo_w8_lo_we),
    .i_cap_we_bus         (lo_cap_we),
    .i_step_valid_bus     (lane_step_valid),
    .i_step_sel_rb_bus    (lo_step_sel_rb),
    .i_step_w8_bus        (lo_step_w8),
    .i_step_first_k_bus   (lane_step_first_k),
    .i_step_k_last_bus    (lane_step_k_last),
    .i_dsp_acc_half_bus   (i_dsp_acc_bus[1535:0]),
    .i_ascale_mag_bus     (lane_ascale_mag),
    .i_wscale_ef_bus      (lo_wscale_ef),
    .i_snap_pop_bus       (lo_snap_pop),
    .i_drain_half_sel_bus (lo_drain_half_sel),
    .i_drain_band_sel     (lo_drain_band_sel),
    .o_snap_mant_q        (lo_snap_mant),
    .o_snap_exp_q         (lo_snap_exp),
    .o_snap_valid_q       (lo_snap_valid)
  );

  // High 8 columns (cols 8..15) x 3 bands = 24 point-to-point BFP41 accumulator lanes.
  airtllm_pf_bfp_bank #(
    .PF_DSP_ALU_EN (PF_DSP_ALU_EN)
  ) u_pf_bfp_hi (
    .i_clk                (i_clk),
    .i_soft_clr_bus       (lane_soft_clr),
    .i_w8_lo_we_bus       (hi_w8_lo_we),
    .i_cap_we_bus         (hi_cap_we),
    .i_step_valid_bus     (lane_step_valid),
    .i_step_sel_rb_bus    (hi_step_sel_rb),
    .i_step_w8_bus        (hi_step_w8),
    .i_step_first_k_bus   (lane_step_first_k),
    .i_step_k_last_bus    (lane_step_k_last),
    .i_dsp_acc_half_bus   (i_dsp_acc_bus[3071:1536]),
    .i_ascale_mag_bus     (lane_ascale_mag),
    .i_wscale_ef_bus      (hi_wscale_ef),
    .i_snap_pop_bus       (hi_snap_pop),
    .i_drain_half_sel_bus (hi_drain_half_sel),
    .i_drain_band_sel     (hi_drain_band_sel),
    .o_snap_mant_q        (hi_snap_mant),
    .o_snap_exp_q         (hi_snap_exp),
    .o_snap_valid_q       (hi_snap_valid)
  );

  // Folded 16-column (4-lane/cycle) K-end BFP41->FP32 drain & scale dequantizer.
  airtllm_pf_drain_deq u_pf_deq (
    .i_clk                   (i_clk),
    .i_rst_n                 (i_rst_n),
    .i_pf_ctrl_valid         (i_pf_ctrl_valid),
    .i_pf_ctrl_word          (i_pf_ctrl_word),
    .i_ascale_bus            (i_ascale_bus),
    .i_wscale_bus            (i_wscale_bus),
    .o_lane_soft_clr_q       (lane_soft_clr),
    .o_lane_w8_lo_we_lo_q    (lo_w8_lo_we),
    .o_lane_w8_lo_we_hi_q    (hi_w8_lo_we),
    .o_lane_cap_we_lo_q      (lo_cap_we),
    .o_lane_cap_we_hi_q      (hi_cap_we),
    .o_lane_step_valid_q     (lane_step_valid),
    .o_lane_step_sel_rb_lo_q (lo_step_sel_rb),
    .o_lane_step_sel_rb_hi_q (hi_step_sel_rb),
    .o_lane_step_w8_lo_q     (lo_step_w8),
    .o_lane_step_w8_hi_q     (hi_step_w8),
    .o_lane_step_first_k_q   (lane_step_first_k),
    .o_lane_step_k_last_q    (lane_step_k_last),
    .o_lane_ascale_mag_q     (lane_ascale_mag),
    .o_lane_wscale_ef_lo_q   (lo_wscale_ef),
    .o_lane_wscale_ef_hi_q   (hi_wscale_ef),
    .o_snap_pop_lo_bus       (lo_snap_pop),
    .o_snap_pop_hi_bus       (hi_snap_pop),
    .o_drain_half_sel_lo_q   (lo_drain_half_sel),
    .o_drain_half_sel_hi_q   (hi_drain_half_sel),
    .o_drain_band_sel_lo_q   (lo_drain_band_sel),
    .o_drain_band_sel_hi_q   (hi_drain_band_sel),
    .i_snap_lo_mant_vec      (lo_snap_mant),
    .i_snap_lo_exp_vec       (lo_snap_exp),
    .i_snap_lo_valid_vec     (lo_snap_valid),
    .i_snap_hi_mant_vec      (hi_snap_mant),
    .i_snap_hi_exp_vec       (hi_snap_exp),
    .i_snap_hi_valid_vec     (hi_snap_valid),
    .o_row_blk_valid_q       (deq_row_valid),
    .o_row_blk_data_q        (deq_row_data),
    .o_row_blk_row_q         (deq_row_slot),
    .o_row_blk_word_q        (deq_row_word),
    .o_row_blk_half_q        (deq_row_half),
    .o_row_blk_rmw_q         (deq_row_rmw),
    .o_row_blk_op_last_q     (deq_row_op_last),
    .o_direct_valid_q        (deq_direct_valid),
    .o_direct_data_q         (deq_direct_data),
    .o_direct_last_q         (deq_direct_last),
    .o_deq_busy_q            (deq_busy),
    .o_deq_drain_busy_q      (o_pf_deq_drain_busy),
    .o_deq_err_q             (deq_err)
  );

  // 12-BRAM (3 banks x 4 RAMB36E2) 256-bit wide row buffer with RMW.
  airtllm_pf_row_buf u_pf_row_buf (
    .i_clk                (i_clk),
    .i_rst_n              (i_rst_n),
    .i_pf_ctrl_valid      (i_pf_ctrl_valid),
    .i_pf_ctrl_word       (i_pf_ctrl_word),
    .i_deq_valid          (deq_row_valid),
    .i_deq_data           (deq_row_data),
    .i_deq_row            (deq_row_slot),
    .i_deq_word           (deq_row_word),
    .i_deq_half           (deq_row_half),
    .i_deq_rmw            (deq_row_rmw),
    .i_deq_op_last        (deq_row_op_last),
    .i_fu_row_rd_en       (i_fu_row_rd_en),
    .i_fu_row_rd_addr     (i_fu_row_rd_addr),
    .o_fu_row_rd_data_q   (o_fu_row_rd_data),
    .o_fu_row_rd_valid_q  (o_fu_row_rd_valid),
    .i_fa2_row_rd_en      (i_fa2_row_rd_en),
    .i_fa2_row_rd_addr    (i_fa2_row_rd_addr),
    .o_fa2_row_rd_data_q  (o_fa2_row_rd_data),
    .o_fa2_row_rd_valid_q (o_fa2_row_rd_valid),
    .i_drain_rd_en        (drain_row_rd_en),
    .i_drain_rd_addr      (drain_row_rd_addr),
    .o_drain_rd_data_q    (row_buf_drain_rd_data),
    .o_drain_rd_valid_q   (row_buf_drain_rd_valid),
    .o_row_store_done_q   (row_buf_store_done),
    .o_row_buf_busy_q     (row_buf_busy),
    .o_row_buf_err_q      (row_buf_err)
  );

  // Drain engine, FA-2 2:1 bypass, unified 32x129b Skid FIFO, and 1-comp TopK-16.
  airtllm_pf_drain_topk u_pf_drain_topk (
    .i_clk               (i_clk),
    .i_rst_n             (i_rst_n),
    .i_pf_ctrl_valid     (i_pf_ctrl_valid),
    .i_pf_ctrl_word      (i_pf_ctrl_word),
    .i_direct_valid      (deq_direct_valid),
    .i_direct_data       (deq_direct_data),
    .i_direct_last       (deq_direct_last),
    .i_row_store_done    (row_buf_store_done),
    .o_drain_rd_en_q     (drain_row_rd_en),
    .o_drain_rd_addr_q   (drain_row_rd_addr),
    .i_drain_rd_data     (row_buf_drain_rd_data),
    .i_drain_rd_valid    (row_buf_drain_rd_valid),
    .s_axis_fa_in_tvalid (s_axis_fa_in_tvalid),
    .s_axis_fa_in_tready (s_axis_fa_in_tready),
    .s_axis_fa_in_tdata  (s_axis_fa_in_tdata),
    .s_axis_fa_in_tuser  (s_axis_fa_in_tuser),
    .s_axis_fa_in_tlast  (s_axis_fa_in_tlast),
    .i_deq_busy          (deq_busy),
    .i_row_buf_busy      (row_buf_busy),
    .i_deq_err           (deq_err),
    .i_row_buf_err       (row_buf_err),
    .m_axis_res_tvalid   (m_axis_res_tvalid),
    .m_axis_res_tready   (m_axis_res_tready),
    .m_axis_res_tdata    (m_axis_res_tdata),
    .m_axis_res_tuser    (m_axis_res_tuser),
    .m_axis_res_tlast    (m_axis_res_tlast),
    .o_pf_drain_idle_q   (o_pf_drain_idle),
    .o_pf_err_q          (o_pf_err)
  );
endmodule
