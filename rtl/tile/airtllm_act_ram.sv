// Slim 44-BRAM36 activation RAM wrapper (MaxRows=48 qbank, asym scale bank, skew tree, BF16 buf).
// RTL_STRUCTURE: wiring
// RTL_CHILD_INSTANCE_SITES: 5
module airtllm_act_ram (
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic          i_clk,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic          i_rst_n,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic          i_act_ctrl_valid,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic [63:0]   i_act_ctrl_word,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [7:0]    o_act_rows_loaded,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic          o_act_err,
  // Hub broadcast 133b stream
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic          s_axis_act_tvalid,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic          s_axis_act_tready,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic [127:0]  s_axis_act_tdata,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic [3:0]    s_axis_act_tuser,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic          s_axis_act_tlast,
  // Internal Fused-MLP SwiGLU scratch 132b stream
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic          s_axis_int_wr_tvalid,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic          s_axis_int_wr_tready,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic [127:0]  s_axis_int_wr_tdata,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic [3:0]    s_axis_int_wr_tuser,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic          s_axis_int_wr_tlast,
  // Outputs to DSP bank & Post-Fuse
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [1535:0] o_dsp_act_bus,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [95:0]   o_ascale_bus,
  // BF16 Q/K/V buffer ports for FA-2
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic          i_bf16_rd_en,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic [11:0]   i_bf16_rd_addr,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [127:0]  o_bf16_rd_data,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic          o_bf16_rd_valid,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic          i_fa2_bf16_wr_en,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic [11:0]   i_fa2_bf16_wr_addr,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic [127:0]  i_fa2_bf16_wr_data
);
  logic [5:0]   ar_ing_q_wr_we_p0;
  logic [5:0]   ar_ing_q_wr_we_p1;
  logic [8:0]   ar_ing_q_wr_addr;
  logic [127:0] ar_ing_q_wr_data;
  logic [5:0]   ar_ing_scl_wr_we;
  logic [8:0]   ar_ing_scl_wr_addr;
  logic [71:0]  ar_ing_scl_wr_data_lo;
  logic [71:0]  ar_ing_scl_wr_data_hi;
  logic         ar_ing_bf16_wr_en;
  logic [11:0]  ar_ing_bf16_wr_addr;
  logic [127:0] ar_ing_bf16_wr_data;
  logic         ar_ing_op_wide_k;
  logic         ar_ing_scratch_wide_k;

  logic         ar_qbank_beat_valid_ba_d2;
  logic         ar_qbank_beat_valid_bb_d2;
  logic         ar_qbank_beat_valid_bc_d2;
  logic [5:0]   ar_qbank_row_en_d2;
  logic [2:0]   ar_qbank_row_mod6_ba_d2;
  logic [2:0]   ar_qbank_row_mod6_bb_d2;
  logic [2:0]   ar_qbank_row_mod6_bc_d2;
  logic [383:0] ar_qbank_bank_data_bus;

  airtllm_act_ingress u_ar_ing (
    .i_clk                (i_clk),
    .i_rst_n              (i_rst_n),
    .i_act_ctrl_valid     (i_act_ctrl_valid),
    .i_act_ctrl_word      (i_act_ctrl_word),
    .o_act_rows_loaded    (o_act_rows_loaded),
    .o_act_err            (o_act_err),
    .s_axis_act_tvalid    (s_axis_act_tvalid),
    .s_axis_act_tready    (s_axis_act_tready),
    .s_axis_act_tdata     (s_axis_act_tdata),
    .s_axis_act_tuser     (s_axis_act_tuser),
    .s_axis_act_tlast     (s_axis_act_tlast),
    .s_axis_int_wr_tvalid (s_axis_int_wr_tvalid),
    .s_axis_int_wr_tready (s_axis_int_wr_tready),
    .s_axis_int_wr_tdata  (s_axis_int_wr_tdata),
    .s_axis_int_wr_tuser  (s_axis_int_wr_tuser),
    .s_axis_int_wr_tlast  (s_axis_int_wr_tlast),
    .o_q_wr_we_p0         (ar_ing_q_wr_we_p0),
    .o_q_wr_we_p1         (ar_ing_q_wr_we_p1),
    .o_q_wr_addr          (ar_ing_q_wr_addr),
    .o_q_wr_data          (ar_ing_q_wr_data),
    .o_scl_wr_we          (ar_ing_scl_wr_we),
    .o_scl_wr_addr        (ar_ing_scl_wr_addr),
    .o_scl_wr_data_lo     (ar_ing_scl_wr_data_lo),
    .o_scl_wr_data_hi     (ar_ing_scl_wr_data_hi),
    .o_bf16_wr_en         (ar_ing_bf16_wr_en),
    .o_bf16_wr_addr       (ar_ing_bf16_wr_addr),
    .o_bf16_wr_data       (ar_ing_bf16_wr_data),
    .o_op_wide_k          (ar_ing_op_wide_k),
    .o_scratch_wide_k     (ar_ing_scratch_wide_k)
  );

  airtllm_act_qbank u_ar_qbank (
    .i_clk              (i_clk),
    .i_rst_n            (i_rst_n),
    .i_act_ctrl_valid   (i_act_ctrl_valid),
    .i_act_ctrl_word    (i_act_ctrl_word),
    .i_op_wide_k        (ar_ing_op_wide_k),
    .i_scratch_wide_k   (ar_ing_scratch_wide_k),
    .i_q_wr_we_p0       (ar_ing_q_wr_we_p0),
    .i_q_wr_we_p1       (ar_ing_q_wr_we_p1),
    .i_q_wr_addr        (ar_ing_q_wr_addr),
    .i_q_wr_data        (ar_ing_q_wr_data),
    .o_beat_valid_ba_d2 (ar_qbank_beat_valid_ba_d2),
    .o_beat_valid_bb_d2 (ar_qbank_beat_valid_bb_d2),
    .o_beat_valid_bc_d2 (ar_qbank_beat_valid_bc_d2),
    .o_row_en_d2        (ar_qbank_row_en_d2),
    .o_row_mod6_ba_d2   (ar_qbank_row_mod6_ba_d2),
    .o_row_mod6_bb_d2   (ar_qbank_row_mod6_bb_d2),
    .o_row_mod6_bc_d2   (ar_qbank_row_mod6_bc_d2),
    .o_bank_data_bus    (ar_qbank_bank_data_bus)
  );

  airtllm_act_scale_bank u_ar_scl (
    .i_clk            (i_clk),
    .i_rst_n          (i_rst_n),
    .i_act_ctrl_valid (i_act_ctrl_valid),
    .i_act_ctrl_word  (i_act_ctrl_word),
    .i_scl_wr_we      (ar_ing_scl_wr_we),
    .i_scl_wr_addr    (ar_ing_scl_wr_addr),
    .i_scl_wr_data_lo (ar_ing_scl_wr_data_lo),
    .i_scl_wr_data_hi (ar_ing_scl_wr_data_hi),
    .o_ascale_bus     (o_ascale_bus)
  );

  airtllm_act_skew_tree u_ar_skew (
    .i_clk           (i_clk),
    .i_beat_valid_ba (ar_qbank_beat_valid_ba_d2),
    .i_beat_valid_bb (ar_qbank_beat_valid_bb_d2),
    .i_beat_valid_bc (ar_qbank_beat_valid_bc_d2),
    .i_row_en        (ar_qbank_row_en_d2),
    .i_row_mod6_ba   (ar_qbank_row_mod6_ba_d2),
    .i_row_mod6_bb   (ar_qbank_row_mod6_bb_d2),
    .i_row_mod6_bc   (ar_qbank_row_mod6_bc_d2),
    .i_bank_data_bus (ar_qbank_bank_data_bus),
    .o_dsp_act_bus   (o_dsp_act_bus)
  );

  airtllm_act_bf16_buf u_ar_bf16 (
    .i_clk           (i_clk),
    .i_rst_n         (i_rst_n),
    .i_ing_wr_en     (ar_ing_bf16_wr_en),
    .i_ing_wr_addr   (ar_ing_bf16_wr_addr),
    .i_ing_wr_data   (ar_ing_bf16_wr_data),
    .i_fa2_wr_en     (i_fa2_bf16_wr_en),
    .i_fa2_wr_addr   (i_fa2_bf16_wr_addr),
    .i_fa2_wr_data   (i_fa2_bf16_wr_data),
    .i_bf16_rd_en    (i_bf16_rd_en),
    .i_bf16_rd_addr  (i_bf16_rd_addr),
    .o_bf16_rd_data  (o_bf16_rd_data),
    .o_bf16_rd_valid (o_bf16_rd_valid)
  );
endmodule
