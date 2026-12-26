// DirectPackMode=1 32-slot weight buffer replay wrapper (16 BRAM36/tile, 3 submodules).
// RTL_STRUCTURE: wiring
// RTL_CHILD_INSTANCE_SITES: 3
module airtllm_wbuf_replay (
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic          i_clk,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic          i_rst_n,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic          i_wbuf_ctrl_valid,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic [63:0]   i_wbuf_ctrl_word,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic          o_wbuf_slot_ready,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic          o_wbuf_err,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic          i_dma_wgt_valid,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic          o_dma_wgt_ready,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic [511:0]  i_dma_wgt_data,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic          i_dma_wgt_last,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [1791:0] o_dsp_wgt_bus,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [767:0]  o_wscale_bus
);
  logic [511:0]  wb_ctrl_dma_slice_data;
  logic [3:0]    wb_ctrl_wr_wgt_we_fg;
  logic [35:0]   wb_ctrl_wr_wgt_addr_fg;
  logic [3:0]    wb_ctrl_wr_wsc_we_fg;
  logic [3:0]    wb_ctrl_wr_wsc_w8_fg;
  logic [19:0]   wb_ctrl_wr_wsc_slot_fg;
  logic [3:0]    wb_ctrl_wr_wsc_ghalf_fg;
  logic [3:0]    wb_ctrl_rd_en_fg;
  logic [35:0]   wb_ctrl_rd_addr_fg;
  logic          wb_ctrl_rd_valid_d1;
  logic          wb_ctrl_rd_w8_d1;
  logic          wb_ctrl_rd_pass_d1;
  logic          wb_ctrl_rd_kb_is_zero_d1;
  logic [2:0]    wb_ctrl_rd_band_en_d1;
  logic [3:0]    wb_ctrl_rd_k_beat_d1;

  logic [1023:0] wb_slot_wgt_dout_bus;
  logic [511:0]  wb_slot_wsc_rdata_bus;
  logic          wb_slot_wsc_pass_d12;
  logic          wb_slot_wsc_k_beat1_d12;
  logic [3:0]    wb_slot_wsc_w8_latch_fg_d12;
  logic [3:0]    wb_slot_wsc_w8_fg_d12;
  logic [3:0]    wb_slot_wsc_kbz_fg_d12;

  airtllm_wbuf_prefetch_ctrl u_wb_ctrl (
    .i_clk              (i_clk),
    .i_rst_n            (i_rst_n),
    .i_wbuf_ctrl_valid  (i_wbuf_ctrl_valid),
    .i_wbuf_ctrl_word   (i_wbuf_ctrl_word),
    .o_wbuf_slot_ready  (o_wbuf_slot_ready),
    .o_wbuf_err         (o_wbuf_err),
    .i_dma_wgt_valid    (i_dma_wgt_valid),
    .o_dma_wgt_ready    (o_dma_wgt_ready),
    .i_dma_wgt_data     (i_dma_wgt_data),
    .i_dma_wgt_last     (i_dma_wgt_last),
    .o_dma_slice_data   (wb_ctrl_dma_slice_data),
    .o_wr_wgt_we_fg     (wb_ctrl_wr_wgt_we_fg),
    .o_wr_wgt_addr_fg   (wb_ctrl_wr_wgt_addr_fg),
    .o_wr_wsc_we_fg     (wb_ctrl_wr_wsc_we_fg),
    .o_wr_wsc_w8_fg     (wb_ctrl_wr_wsc_w8_fg),
    .o_wr_wsc_slot_fg   (wb_ctrl_wr_wsc_slot_fg),
    .o_wr_wsc_ghalf_fg  (wb_ctrl_wr_wsc_ghalf_fg),
    .o_rd_en_fg         (wb_ctrl_rd_en_fg),
    .o_rd_addr_fg       (wb_ctrl_rd_addr_fg),
    .o_rd_valid_d1      (wb_ctrl_rd_valid_d1),
    .o_rd_w8_d1         (wb_ctrl_rd_w8_d1),
    .o_rd_pass_d1       (wb_ctrl_rd_pass_d1),
    .o_rd_kb_is_zero_d1 (wb_ctrl_rd_kb_is_zero_d1),
    .o_rd_band_en_d1    (wb_ctrl_rd_band_en_d1),
    .o_rd_k_beat_d1     (wb_ctrl_rd_k_beat_d1)
  );

  airtllm_wbuf_slot_bram u_wb_slot0 (
    .i_clk                (i_clk),
    .i_dma_slice_data     (wb_ctrl_dma_slice_data),
    .i_wr_wgt_we_fg       (wb_ctrl_wr_wgt_we_fg),
    .i_wr_wgt_addr_fg     (wb_ctrl_wr_wgt_addr_fg),
    .i_wr_wsc_we_fg       (wb_ctrl_wr_wsc_we_fg),
    .i_wr_wsc_w8_fg       (wb_ctrl_wr_wsc_w8_fg),
    .i_wr_wsc_slot_fg     (wb_ctrl_wr_wsc_slot_fg),
    .i_wr_wsc_ghalf_fg    (wb_ctrl_wr_wsc_ghalf_fg),
    .i_rd_en_fg           (wb_ctrl_rd_en_fg),
    .i_rd_addr_fg         (wb_ctrl_rd_addr_fg),
    .i_rd_valid_d1        (wb_ctrl_rd_valid_d1),
    .i_rd_w8_d1           (wb_ctrl_rd_w8_d1),
    .i_rd_pass_d1         (wb_ctrl_rd_pass_d1),
    .i_rd_kb_is_zero_d1   (wb_ctrl_rd_kb_is_zero_d1),
    .i_rd_k_beat_d1       (wb_ctrl_rd_k_beat_d1),
    .o_wgt_dout_bus       (wb_slot_wgt_dout_bus),
    .o_wsc_rdata_bus      (wb_slot_wsc_rdata_bus),
    .o_wsc_pass_d12       (wb_slot_wsc_pass_d12),
    .o_wsc_k_beat1_d12    (wb_slot_wsc_k_beat1_d12),
    .o_wsc_w8_latch_fg_d12 (wb_slot_wsc_w8_latch_fg_d12),
    .o_wsc_w8_fg_d12       (wb_slot_wsc_w8_fg_d12),
    .o_wsc_kbz_fg_d12      (wb_slot_wsc_kbz_fg_d12)
  );

  airtllm_wbuf_col_dec u_wb_dec (
    .i_clk                 (i_clk),
    .i_rst_n               (i_rst_n),
    .i_wgt_dout_bus        (wb_slot_wgt_dout_bus),
    .i_rd_valid_d1         (wb_ctrl_rd_valid_d1),
    .i_rd_w8_d1            (wb_ctrl_rd_w8_d1),
    .i_rd_pass_d1          (wb_ctrl_rd_pass_d1),
    .i_rd_band_en_d1       (wb_ctrl_rd_band_en_d1),
    .i_rd_k_beat_d1        (wb_ctrl_rd_k_beat_d1),
    .i_wsc_rdata_bus       (wb_slot_wsc_rdata_bus),
    .i_wsc_pass_d12        (wb_slot_wsc_pass_d12),
    .i_wsc_k_beat1_d12     (wb_slot_wsc_k_beat1_d12),
    .i_wsc_w8_latch_fg_d12 (wb_slot_wsc_w8_latch_fg_d12),
    .i_wsc_w8_fg_d12       (wb_slot_wsc_w8_fg_d12),
    .i_wsc_kbz_fg_d12      (wb_slot_wsc_kbz_fg_d12),
    .o_dsp_wgt_bus         (o_dsp_wgt_bus),
    .o_wscale_bus          (o_wscale_bus)
  );
endmodule
