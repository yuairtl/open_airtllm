// Bridges cmd, evt, act, and res AXIS channels between clk_hp and clk_mig.
// RTL_STRUCTURE: behavioral
// RTL_CHILD_INSTANCE_SITES: 0
// rtl-quality: allow multi-clock-cdc-review -- dedicated clk_hp <-> clk_mig XPM async FIFO bridge
module airtllm_ch_cdc (
  (* airtl_clk = "i_clk_hp", airtl_rst = "none" *)
  input  logic         i_clk_hp,
  (* airtl_clk = "i_clk_hp", airtl_rst = "none" *)
  input  logic         i_rst_hp_n,
  (* airtl_clk = "i_clk_mig", airtl_rst = "none" *)
  input  logic         i_clk_mig,
  (* airtl_clk = "i_clk_mig", airtl_rst = "none" *)
  input  logic         i_rst_mig_n,
  (* airtl_clk = "i_clk_hp", airtl_rstn = "i_rst_hp_n" *)
  input  logic         s_axis_cmd_hp_tvalid,
  (* airtl_clk = "i_clk_hp", airtl_rstn = "i_rst_hp_n" *)
  output logic         s_axis_cmd_hp_tready,
  (* airtl_clk = "i_clk_hp", airtl_rstn = "i_rst_hp_n" *)
  input  logic [127:0] s_axis_cmd_hp_tdata,
  (* airtl_clk = "i_clk_hp", airtl_rstn = "i_rst_hp_n" *)
  input  logic         s_axis_cmd_hp_tlast,
  (* airtl_clk = "i_clk_hp", airtl_rstn = "i_rst_hp_n" *)
  output logic         m_axis_evt_hp_tvalid,
  (* airtl_clk = "i_clk_hp", airtl_rstn = "i_rst_hp_n" *)
  input  logic         m_axis_evt_hp_tready,
  (* airtl_clk = "i_clk_hp", airtl_rstn = "i_rst_hp_n" *)
  output logic [63:0]  m_axis_evt_hp_tdata,
  (* airtl_clk = "i_clk_hp", airtl_rstn = "i_rst_hp_n" *)
  output logic         m_axis_evt_hp_tlast,
  (* airtl_clk = "i_clk_hp", airtl_rstn = "i_rst_hp_n" *)
  input  logic         s_axis_act_hp_tvalid,
  (* airtl_clk = "i_clk_hp", airtl_rstn = "i_rst_hp_n" *)
  output logic         s_axis_act_hp_tready,
  (* airtl_clk = "i_clk_hp", airtl_rstn = "i_rst_hp_n" *)
  input  logic [127:0] s_axis_act_hp_tdata,
  (* airtl_clk = "i_clk_hp", airtl_rstn = "i_rst_hp_n" *)
  input  logic [3:0]   s_axis_act_hp_tuser,
  (* airtl_clk = "i_clk_hp", airtl_rstn = "i_rst_hp_n" *)
  input  logic         s_axis_act_hp_tlast,
  (* airtl_clk = "i_clk_hp", airtl_rstn = "i_rst_hp_n" *)
  output logic         m_axis_res_hp_tvalid,
  (* airtl_clk = "i_clk_hp", airtl_rstn = "i_rst_hp_n" *)
  input  logic         m_axis_res_hp_tready,
  (* airtl_clk = "i_clk_hp", airtl_rstn = "i_rst_hp_n" *)
  output logic [127:0] m_axis_res_hp_tdata,
  (* airtl_clk = "i_clk_hp", airtl_rstn = "i_rst_hp_n" *)
  output logic [3:0]   m_axis_res_hp_tuser,
  (* airtl_clk = "i_clk_hp", airtl_rstn = "i_rst_hp_n" *)
  output logic         m_axis_res_hp_tlast,
  (* airtl_clk = "i_clk_mig", airtl_rstn = "i_rst_mig_n" *)
  output logic         m_axis_cmd_mig_tvalid,
  (* airtl_clk = "i_clk_mig", airtl_rstn = "i_rst_mig_n" *)
  input  logic         m_axis_cmd_mig_tready,
  (* airtl_clk = "i_clk_mig", airtl_rstn = "i_rst_mig_n" *)
  output logic [127:0] m_axis_cmd_mig_tdata,
  (* airtl_clk = "i_clk_mig", airtl_rstn = "i_rst_mig_n" *)
  output logic         m_axis_cmd_mig_tlast,
  (* airtl_clk = "i_clk_mig", airtl_rstn = "i_rst_mig_n" *)
  input  logic         s_axis_evt_mig_tvalid,
  (* airtl_clk = "i_clk_mig", airtl_rstn = "i_rst_mig_n" *)
  output logic         s_axis_evt_mig_tready,
  (* airtl_clk = "i_clk_mig", airtl_rstn = "i_rst_mig_n" *)
  input  logic [63:0]  s_axis_evt_mig_tdata,
  (* airtl_clk = "i_clk_mig", airtl_rstn = "i_rst_mig_n" *)
  input  logic         s_axis_evt_mig_tlast,
  (* airtl_clk = "i_clk_mig", airtl_rstn = "i_rst_mig_n" *)
  output logic         m_axis_act_mig_tvalid,
  (* airtl_clk = "i_clk_mig", airtl_rstn = "i_rst_mig_n" *)
  input  logic         m_axis_act_mig_tready,
  (* airtl_clk = "i_clk_mig", airtl_rstn = "i_rst_mig_n" *)
  output logic [127:0] m_axis_act_mig_tdata,
  (* airtl_clk = "i_clk_mig", airtl_rstn = "i_rst_mig_n" *)
  output logic [3:0]   m_axis_act_mig_tuser,
  (* airtl_clk = "i_clk_mig", airtl_rstn = "i_rst_mig_n" *)
  output logic         m_axis_act_mig_tlast,
  (* airtl_clk = "i_clk_mig", airtl_rstn = "i_rst_mig_n" *)
  input  logic         s_axis_res_mig_tvalid,
  (* airtl_clk = "i_clk_mig", airtl_rstn = "i_rst_mig_n" *)
  output logic         s_axis_res_mig_tready,
  (* airtl_clk = "i_clk_mig", airtl_rstn = "i_rst_mig_n" *)
  input  logic [127:0] s_axis_res_mig_tdata,
  (* airtl_clk = "i_clk_mig", airtl_rstn = "i_rst_mig_n" *)
  input  logic [3:0]   s_axis_res_mig_tuser,
  (* airtl_clk = "i_clk_mig", airtl_rstn = "i_rst_mig_n" *)
  input  logic         s_axis_res_mig_tlast
);
  localparam int unsigned CDC_SYNC_STAGES  = 3;
  localparam int unsigned ACT_DEPTH        = 512;
  localparam int unsigned ACT_PTR_W        = 10;
  localparam int unsigned ACT_PACK_W       = 133;
  localparam int unsigned ACT_DATA_HI      = 127;
  localparam int unsigned ACT_USER_LO      = 128;
  localparam int unsigned ACT_USER_HI      = 131;
  localparam int unsigned ACT_LAST_BIT     = 132;
  localparam int unsigned CMD_DEPTH        = 16;
  localparam int unsigned CMD_PTR_W        = 5;
  localparam int unsigned CMD_PACK_W       = 129;
  localparam int unsigned CMD_DATA_HI      = 127;
  localparam int unsigned CMD_LAST_BIT     = 128;
  localparam int unsigned EVT_DEPTH        = 16;
  localparam int unsigned EVT_PTR_W        = 5;
  localparam int unsigned EVT_PACK_W       = 65;
  localparam int unsigned EVT_DATA_HI      = 63;
  localparam int unsigned EVT_LAST_BIT     = 64;

  // Domain active qualifiers ensure tready and FIFO reads stay gated during reset.
  logic hp_active_q;
  logic mig_active_q;

`ifdef SYNTHESIS
  localparam int unsigned BLK_PROG_EMPTY   = 10;
  localparam int unsigned BLK_PROG_FULL    = 500;
  localparam int unsigned DIST_PROG_EMPTY  = 6;
  localparam int unsigned DIST_PROG_FULL   = 10;

  logic rst_hp_hi_q;
  logic rst_mig_hi_q;

  always_ff @(posedge i_clk_hp) begin
    if (!i_rst_hp_n) begin
      hp_active_q <= 1'b0;
      rst_hp_hi_q <= 1'b1;
    end else begin
      hp_active_q <= 1'b1;
      rst_hp_hi_q <= 1'b0;
    end
  end

  always_ff @(posedge i_clk_mig) begin
    if (!i_rst_mig_n) begin
      mig_active_q <= 1'b0;
      rst_mig_hi_q <= 1'b1;
    end else begin
      mig_active_q <= 1'b1;
      rst_mig_hi_q <= 1'b0;
    end
  end
`else
  localparam int unsigned        SYNC_LAST   = CDC_SYNC_STAGES - 1;
  localparam int unsigned        ACT_ADDR_W  = 9;
  localparam int unsigned        CMD_ADDR_W  = 4;
  localparam int unsigned        EVT_ADDR_W  = 4;
  localparam bit [ACT_PTR_W-1:0] ACT_PTR_ONE = ACT_PTR_W'(1);
  localparam bit [CMD_PTR_W-1:0] CMD_PTR_ONE = CMD_PTR_W'(1);
  localparam bit [EVT_PTR_W-1:0] EVT_PTR_ONE = EVT_PTR_W'(1);

  always_ff @(posedge i_clk_hp) begin
    if (!i_rst_hp_n) begin
      hp_active_q <= 1'b0;
    end else begin
      hp_active_q <= 1'b1;
    end
  end

  always_ff @(posedge i_clk_mig) begin
    if (!i_rst_mig_n) begin
      mig_active_q <= 1'b0;
    end else begin
      mig_active_q <= 1'b1;
    end
  end
`endif

  // Shared FIFO boundary wires for all four async lanes.
  logic [ACT_PACK_W-1:0] act_fifo_din;
  logic [ACT_PACK_W-1:0] act_fifo_dout;
  logic                  act_fifo_wr_en;
  logic                  act_fifo_rd_en;
  logic                  act_fifo_full;
  logic                  act_fifo_empty;
  logic                  act_fifo_wr_busy;
  logic                  act_fifo_rd_busy;
  logic                  act_fifo_valid;
  logic                  act_out_fire;
  logic                  act_out_ce;
  logic                  act_skid_ce;
  logic                  act_out_valid_q;
  logic                  act_skid_valid_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [ACT_PACK_W-1:0] act_out_data_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [ACT_PACK_W-1:0] act_skid_data_q;

  logic [ACT_PACK_W-1:0] res_fifo_din;
  logic [ACT_PACK_W-1:0] res_fifo_dout;
  logic                  res_fifo_wr_en;
  logic                  res_fifo_rd_en;
  logic                  res_fifo_full;
  logic                  res_fifo_empty;
  logic                  res_fifo_wr_busy;
  logic                  res_fifo_rd_busy;
  logic                  res_fifo_valid;
  logic                  res_out_fire;
  logic                  res_out_ce;
  logic                  res_skid_ce;
  logic                  res_out_valid_q;
  logic                  res_skid_valid_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [ACT_PACK_W-1:0] res_out_data_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [ACT_PACK_W-1:0] res_skid_data_q;

  logic [CMD_PACK_W-1:0] cmd_fifo_din;
  logic [CMD_PACK_W-1:0] cmd_fifo_dout;
  logic                  cmd_fifo_wr_en;
  logic                  cmd_fifo_rd_en;
  logic                  cmd_fifo_full;
  logic                  cmd_fifo_empty;
  logic                  cmd_fifo_wr_busy;
  logic                  cmd_fifo_rd_busy;
  logic                  cmd_fifo_valid;
  logic                  cmd_out_slice_ready;
  logic                  cmd_out_valid_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [CMD_PACK_W-1:0] cmd_out_data_q;

  logic [EVT_PACK_W-1:0] evt_fifo_din;
  logic [EVT_PACK_W-1:0] evt_fifo_dout;
  logic                  evt_fifo_wr_en;
  logic                  evt_fifo_rd_en;
  logic                  evt_fifo_full;
  logic                  evt_fifo_empty;
  logic                  evt_fifo_wr_busy;
  logic                  evt_fifo_rd_busy;
  logic                  evt_fifo_valid;
  logic                  evt_out_slice_ready;
  logic                  evt_out_valid_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [EVT_PACK_W-1:0] evt_out_data_q;

  // Slave AXIS ingress pack and write-enable gating.
  assign act_fifo_din          = {s_axis_act_hp_tlast, s_axis_act_hp_tuser, s_axis_act_hp_tdata};
  assign s_axis_act_hp_tready  = hp_active_q && !act_fifo_full && !act_fifo_wr_busy;
  assign act_fifo_wr_en        = s_axis_act_hp_tvalid && s_axis_act_hp_tready;

  assign res_fifo_din          = {s_axis_res_mig_tlast, s_axis_res_mig_tuser, s_axis_res_mig_tdata};
  assign s_axis_res_mig_tready = mig_active_q && !res_fifo_full && !res_fifo_wr_busy;
  assign res_fifo_wr_en        = s_axis_res_mig_tvalid && s_axis_res_mig_tready;

  assign cmd_fifo_din          = {s_axis_cmd_hp_tlast, s_axis_cmd_hp_tdata};
  assign s_axis_cmd_hp_tready  = hp_active_q && !cmd_fifo_full && !cmd_fifo_wr_busy;
  assign cmd_fifo_wr_en        = s_axis_cmd_hp_tvalid && s_axis_cmd_hp_tready;

  assign evt_fifo_din          = {s_axis_evt_mig_tlast, s_axis_evt_mig_tdata};
  assign s_axis_evt_mig_tready = mig_active_q && !evt_fifo_full && !evt_fifo_wr_busy;
  assign evt_fifo_wr_en        = s_axis_evt_mig_tvalid && s_axis_evt_mig_tready;

`ifdef SYNTHESIS
  // Lane 1: act (clk_hp -> clk_mig), 512 x 133b block RAM async FIFO (2.0 BRAM36).
  xpm_fifo_async #(
    .CASCADE_HEIGHT      (0),
    .CDC_SYNC_STAGES     (CDC_SYNC_STAGES),
    .DOUT_RESET_VALUE    ("0"),
    .ECC_MODE            ("no_ecc"),
    .FIFO_MEMORY_TYPE    ("block"),
    .FIFO_READ_LATENCY   (0),
    .FIFO_WRITE_DEPTH    (ACT_DEPTH),
    .FULL_RESET_VALUE    (1),
    .PROG_EMPTY_THRESH   (BLK_PROG_EMPTY),
    .PROG_FULL_THRESH    (BLK_PROG_FULL),
    .RD_DATA_COUNT_WIDTH (ACT_PTR_W),
    .READ_DATA_WIDTH     (ACT_PACK_W),
    .READ_MODE           ("fwft"),
    .RELATED_CLOCKS      (0),
    .SIM_ASSERT_CHK      (0),
    .USE_ADV_FEATURES    ("0000"),
    .WAKEUP_TIME         (0),
    .WRITE_DATA_WIDTH    (ACT_PACK_W),
    .WR_DATA_COUNT_WIDTH (ACT_PTR_W)
  ) u_xpm_act_fifo (
    .sleep         (1'b0),
    .rst           (rst_hp_hi_q),
    .wr_clk        (i_clk_hp),
    .wr_en         (act_fifo_wr_en),
    .din           (act_fifo_din),
    .full          (act_fifo_full),
    .prog_full     (),
    .wr_data_count (),
    .overflow      (),
    .wr_rst_busy   (act_fifo_wr_busy),
    .almost_full   (),
    .wr_ack        (),
    .rd_clk        (i_clk_mig),
    .rd_en         (act_fifo_rd_en),
    .dout          (act_fifo_dout),
    .empty         (act_fifo_empty),
    .prog_empty    (),
    .rd_data_count (),
    .underflow     (),
    .rd_rst_busy   (act_fifo_rd_busy),
    .almost_empty  (),
    .data_valid    (),
    .injectsbiterr (1'b0),
    .injectdbiterr (1'b0),
    .sbiterr       (),
    .dbiterr       ()
  );

  // Lane 2: res (clk_mig -> clk_hp), 512 x 133b block RAM async FIFO (2.0 BRAM36).
  xpm_fifo_async #(
    .CASCADE_HEIGHT      (0),
    .CDC_SYNC_STAGES     (CDC_SYNC_STAGES),
    .DOUT_RESET_VALUE    ("0"),
    .ECC_MODE            ("no_ecc"),
    .FIFO_MEMORY_TYPE    ("block"),
    .FIFO_READ_LATENCY   (0),
    .FIFO_WRITE_DEPTH    (ACT_DEPTH),
    .FULL_RESET_VALUE    (1),
    .PROG_EMPTY_THRESH   (BLK_PROG_EMPTY),
    .PROG_FULL_THRESH    (BLK_PROG_FULL),
    .RD_DATA_COUNT_WIDTH (ACT_PTR_W),
    .READ_DATA_WIDTH     (ACT_PACK_W),
    .READ_MODE           ("fwft"),
    .RELATED_CLOCKS      (0),
    .SIM_ASSERT_CHK      (0),
    .USE_ADV_FEATURES    ("0000"),
    .WAKEUP_TIME         (0),
    .WRITE_DATA_WIDTH    (ACT_PACK_W),
    .WR_DATA_COUNT_WIDTH (ACT_PTR_W)
  ) u_xpm_res_fifo (
    .sleep         (1'b0),
    .rst           (rst_mig_hi_q),
    .wr_clk        (i_clk_mig),
    .wr_en         (res_fifo_wr_en),
    .din           (res_fifo_din),
    .full          (res_fifo_full),
    .prog_full     (),
    .wr_data_count (),
    .overflow      (),
    .wr_rst_busy   (res_fifo_wr_busy),
    .almost_full   (),
    .wr_ack        (),
    .rd_clk        (i_clk_hp),
    .rd_en         (res_fifo_rd_en),
    .dout          (res_fifo_dout),
    .empty         (res_fifo_empty),
    .prog_empty    (),
    .rd_data_count (),
    .underflow     (),
    .rd_rst_busy   (res_fifo_rd_busy),
    .almost_empty  (),
    .data_valid    (),
    .injectsbiterr (1'b0),
    .injectdbiterr (1'b0),
    .sbiterr       (),
    .dbiterr       ()
  );

  // Lane 3: cmd (clk_hp -> clk_mig), 16 x 129b distributed RAM async FIFO (0 BRAM).
  xpm_fifo_async #(
    .CASCADE_HEIGHT      (0),
    .CDC_SYNC_STAGES     (CDC_SYNC_STAGES),
    .DOUT_RESET_VALUE    ("0"),
    .ECC_MODE            ("no_ecc"),
    .FIFO_MEMORY_TYPE    ("distributed"),
    .FIFO_READ_LATENCY   (0),
    .FIFO_WRITE_DEPTH    (CMD_DEPTH),
    .FULL_RESET_VALUE    (1),
    .PROG_EMPTY_THRESH   (DIST_PROG_EMPTY),
    .PROG_FULL_THRESH    (DIST_PROG_FULL),
    .RD_DATA_COUNT_WIDTH (CMD_PTR_W),
    .READ_DATA_WIDTH     (CMD_PACK_W),
    .READ_MODE           ("fwft"),
    .RELATED_CLOCKS      (0),
    .SIM_ASSERT_CHK      (0),
    .USE_ADV_FEATURES    ("0000"),
    .WAKEUP_TIME         (0),
    .WRITE_DATA_WIDTH    (CMD_PACK_W),
    .WR_DATA_COUNT_WIDTH (CMD_PTR_W)
  ) u_xpm_cmd_fifo (
    .sleep         (1'b0),
    .rst           (rst_hp_hi_q),
    .wr_clk        (i_clk_hp),
    .wr_en         (cmd_fifo_wr_en),
    .din           (cmd_fifo_din),
    .full          (cmd_fifo_full),
    .prog_full     (),
    .wr_data_count (),
    .overflow      (),
    .wr_rst_busy   (cmd_fifo_wr_busy),
    .almost_full   (),
    .wr_ack        (),
    .rd_clk        (i_clk_mig),
    .rd_en         (cmd_fifo_rd_en),
    .dout          (cmd_fifo_dout),
    .empty         (cmd_fifo_empty),
    .prog_empty    (),
    .rd_data_count (),
    .underflow     (),
    .rd_rst_busy   (cmd_fifo_rd_busy),
    .almost_empty  (),
    .data_valid    (),
    .injectsbiterr (1'b0),
    .injectdbiterr (1'b0),
    .sbiterr       (),
    .dbiterr       ()
  );

  // Lane 4: evt (clk_mig -> clk_hp), 16 x 65b distributed RAM async FIFO (0 BRAM).
  xpm_fifo_async #(
    .CASCADE_HEIGHT      (0),
    .CDC_SYNC_STAGES     (CDC_SYNC_STAGES),
    .DOUT_RESET_VALUE    ("0"),
    .ECC_MODE            ("no_ecc"),
    .FIFO_MEMORY_TYPE    ("distributed"),
    .FIFO_READ_LATENCY   (0),
    .FIFO_WRITE_DEPTH    (EVT_DEPTH),
    .FULL_RESET_VALUE    (1),
    .PROG_EMPTY_THRESH   (DIST_PROG_EMPTY),
    .PROG_FULL_THRESH    (DIST_PROG_FULL),
    .RD_DATA_COUNT_WIDTH (EVT_PTR_W),
    .READ_DATA_WIDTH     (EVT_PACK_W),
    .READ_MODE           ("fwft"),
    .RELATED_CLOCKS      (0),
    .SIM_ASSERT_CHK      (0),
    .USE_ADV_FEATURES    ("0000"),
    .WAKEUP_TIME         (0),
    .WRITE_DATA_WIDTH    (EVT_PACK_W),
    .WR_DATA_COUNT_WIDTH (EVT_PTR_W)
  ) u_xpm_evt_fifo (
    .sleep         (1'b0),
    .rst           (rst_mig_hi_q),
    .wr_clk        (i_clk_mig),
    .wr_en         (evt_fifo_wr_en),
    .din           (evt_fifo_din),
    .full          (evt_fifo_full),
    .prog_full     (),
    .wr_data_count (),
    .overflow      (),
    .wr_rst_busy   (evt_fifo_wr_busy),
    .almost_full   (),
    .wr_ack        (),
    .rd_clk        (i_clk_hp),
    .rd_en         (evt_fifo_rd_en),
    .dout          (evt_fifo_dout),
    .empty         (evt_fifo_empty),
    .prog_empty    (),
    .rd_data_count (),
    .underflow     (),
    .rd_rst_busy   (evt_fifo_rd_busy),
    .almost_empty  (),
    .data_valid    (),
    .injectsbiterr (1'b0),
    .injectdbiterr (1'b0),
    .sbiterr       (),
    .dbiterr       ()
  );
`else
  // Behavioral dual-clock Gray-pointer FWFT FIFO models for Verilator simulation.
  // Lane 1 behavioral: act (clk_hp -> clk_mig, 512 x 133b).
  logic [ACT_PACK_W-1:0] act_mem [0:ACT_DEPTH-1];
  logic [ACT_PACK_W-1:0] act_ram_dout_q;
  logic [ACT_PACK_W-1:0] act_fwft_data_q;
  logic [ACT_PTR_W-1:0]  act_wr_bin_q;
  logic [ACT_PTR_W-1:0]  act_wr_gray_q;
  logic [ACT_PTR_W-1:0]  act_wr_bin_next;
  logic [ACT_PTR_W-1:0]  act_wr_gray_next;
  (* ASYNC_REG = "TRUE", shreg_extract = "no" *)
  logic [ACT_PTR_W-1:0]  act_rd_gray_sync_q [0:CDC_SYNC_STAGES-1];
  logic [ACT_PTR_W-1:0]  act_full_gray;
  logic                  act_wr_rst_req_q;
  (* ASYNC_REG = "TRUE", shreg_extract = "no" *)
  logic [SYNC_LAST:0]    act_wr_rst_echo_q;
  (* ASYNC_REG = "TRUE", shreg_extract = "no" *)
  logic                  act_rd_rst_s0_q;
  (* ASYNC_REG = "TRUE", shreg_extract = "no" *)
  logic                  act_rd_rst_s1_q;
  (* ASYNC_REG = "TRUE", shreg_extract = "no" *)
  logic                  act_rd_rst_s2_q;
  logic [ACT_PTR_W-1:0]  act_rd_bin_q;
  logic [ACT_PTR_W-1:0]  act_rd_gray_q;
  logic [ACT_PTR_W-1:0]  act_rd_bin_next;
  logic [ACT_PTR_W-1:0]  act_rd_gray_next;
  (* ASYNC_REG = "TRUE", shreg_extract = "no" *)
  logic [ACT_PTR_W-1:0]  act_wr_gray_sync_q [0:CDC_SYNC_STAGES-1];
  logic                  act_core_empty;
  logic                  act_ram_valid_q;
  logic                  act_fwft_valid_q;
  logic                  act_fwft_can_load;
  logic                  act_fwft_load;
  logic                  act_ram_can_read;
  logic                  act_ram_rd_en;

  assign act_wr_bin_next      = act_wr_bin_q + ACT_PTR_ONE;
  assign act_wr_gray_next     = act_wr_bin_next ^ {1'b0, act_wr_bin_next[ACT_PTR_W-1:1]};
  assign act_full_gray        = {
      ~act_rd_gray_sync_q[SYNC_LAST][ACT_PTR_W-1:ACT_PTR_W-2],
      act_rd_gray_sync_q[SYNC_LAST][ACT_PTR_W-3:0]
  };
  assign act_fifo_full        = (act_wr_gray_q == act_full_gray);
  assign act_fifo_wr_busy     = act_wr_rst_req_q || act_wr_rst_echo_q[SYNC_LAST];

  always_ff @(posedge i_clk_hp) begin
    if (!i_rst_hp_n) begin
      act_wr_rst_req_q      <= 1'b1;
      act_wr_bin_q          <= '0;
      act_wr_gray_q         <= '0;
      act_rd_gray_sync_q[0] <= '0;
      act_rd_gray_sync_q[1] <= '0;
      act_rd_gray_sync_q[2] <= '0;
    end else begin
      if (act_wr_rst_echo_q[SYNC_LAST]) begin
        act_wr_rst_req_q <= 1'b0;
      end
      act_rd_gray_sync_q[0] <= act_rd_gray_q;
      act_rd_gray_sync_q[1] <= act_rd_gray_sync_q[0];
      act_rd_gray_sync_q[2] <= act_rd_gray_sync_q[1];
      if (act_fifo_wr_en) begin
        act_wr_bin_q  <= act_wr_bin_next;
        act_wr_gray_q <= act_wr_gray_next;
      end
    end
  end

  // rtl-quality: allow sequential-block-without-reset -- 3-FF CDC reset echo synchronizer
  always_ff @(posedge i_clk_hp) begin
    act_wr_rst_echo_q <= {act_wr_rst_echo_q[SYNC_LAST-1:0], act_rd_rst_s2_q};
  end

  // rtl-quality: allow sequential-block-without-reset -- dual-clock FIFO storage write port
  always_ff @(posedge i_clk_hp) begin
    if (act_fifo_wr_en) begin
      act_mem[act_wr_bin_q[ACT_ADDR_W-1:0]] <= act_fifo_din;
    end
  end

  // rtl-quality: allow sequential-block-without-reset -- 3-FF CDC reset request synchronizer
  always_ff @(posedge i_clk_mig) begin
    act_rd_rst_s0_q <= act_wr_rst_req_q;
    act_rd_rst_s1_q <= act_rd_rst_s0_q;
    act_rd_rst_s2_q <= act_rd_rst_s1_q;
  end

  assign act_rd_bin_next      = act_rd_bin_q + ACT_PTR_ONE;
  assign act_rd_gray_next     = act_rd_bin_next ^ {1'b0, act_rd_bin_next[ACT_PTR_W-1:1]};
  assign act_core_empty       = (act_rd_gray_q == act_wr_gray_sync_q[SYNC_LAST]);
  assign act_fwft_can_load    = !act_fwft_valid_q || act_fifo_rd_en;
  assign act_fwft_load        = act_fwft_can_load && act_ram_valid_q;
  assign act_ram_can_read     = !act_ram_valid_q || act_fwft_can_load;
  assign act_ram_rd_en        = !act_rd_rst_s2_q && !act_core_empty && act_ram_can_read;
  assign act_fifo_rd_busy     = act_rd_rst_s2_q;
  assign act_fifo_empty       = !act_fwft_valid_q;
  assign act_fifo_dout        = act_fwft_data_q;

  always_ff @(posedge i_clk_mig) begin
    if (act_rd_rst_s2_q) begin
      act_rd_bin_q          <= '0;
      act_rd_gray_q         <= '0;
      act_ram_valid_q       <= 1'b0;
      act_fwft_valid_q      <= 1'b0;
      act_wr_gray_sync_q[0] <= '0;
      act_wr_gray_sync_q[1] <= '0;
      act_wr_gray_sync_q[2] <= '0;
    end else begin
      act_wr_gray_sync_q[0] <= act_wr_gray_q;
      act_wr_gray_sync_q[1] <= act_wr_gray_sync_q[0];
      act_wr_gray_sync_q[2] <= act_wr_gray_sync_q[1];
      if (act_ram_rd_en) begin
        act_rd_bin_q  <= act_rd_bin_next;
        act_rd_gray_q <= act_rd_gray_next;
      end
      if (act_ram_can_read) begin
        act_ram_valid_q <= !act_core_empty;
      end
      if (act_fwft_can_load) begin
        act_fwft_valid_q <= act_ram_valid_q;
      end
    end
  end

  // rtl-quality: allow sequential-block-without-reset -- dual-clock FIFO registered RAM read
  always_ff @(posedge i_clk_mig) begin
    if (act_ram_rd_en) begin
      act_ram_dout_q <= act_mem[act_rd_bin_q[ACT_ADDR_W-1:0]];
    end
    if (act_fwft_load) begin
      act_fwft_data_q <= act_ram_dout_q;
    end
  end

  // Lane 2 behavioral: res (clk_mig -> clk_hp, 512 x 133b).
  logic [ACT_PACK_W-1:0] res_mem [0:ACT_DEPTH-1];
  logic [ACT_PACK_W-1:0] res_ram_dout_q;
  logic [ACT_PACK_W-1:0] res_fwft_data_q;
  logic [ACT_PTR_W-1:0]  res_wr_bin_q;
  logic [ACT_PTR_W-1:0]  res_wr_gray_q;
  logic [ACT_PTR_W-1:0]  res_wr_bin_next;
  logic [ACT_PTR_W-1:0]  res_wr_gray_next;
  (* ASYNC_REG = "TRUE", shreg_extract = "no" *)
  logic [ACT_PTR_W-1:0]  res_rd_gray_sync_q [0:CDC_SYNC_STAGES-1];
  logic [ACT_PTR_W-1:0]  res_full_gray;
  logic                  res_wr_rst_req_q;
  (* ASYNC_REG = "TRUE", shreg_extract = "no" *)
  logic [SYNC_LAST:0]    res_wr_rst_echo_q;
  (* ASYNC_REG = "TRUE", shreg_extract = "no" *)
  logic                  res_rd_rst_s0_q;
  (* ASYNC_REG = "TRUE", shreg_extract = "no" *)
  logic                  res_rd_rst_s1_q;
  (* ASYNC_REG = "TRUE", shreg_extract = "no" *)
  logic                  res_rd_rst_s2_q;
  logic [ACT_PTR_W-1:0]  res_rd_bin_q;
  logic [ACT_PTR_W-1:0]  res_rd_gray_q;
  logic [ACT_PTR_W-1:0]  res_rd_bin_next;
  logic [ACT_PTR_W-1:0]  res_rd_gray_next;
  (* ASYNC_REG = "TRUE", shreg_extract = "no" *)
  logic [ACT_PTR_W-1:0]  res_wr_gray_sync_q [0:CDC_SYNC_STAGES-1];
  logic                  res_core_empty;
  logic                  res_ram_valid_q;
  logic                  res_fwft_valid_q;
  logic                  res_fwft_can_load;
  logic                  res_fwft_load;
  logic                  res_ram_can_read;
  logic                  res_ram_rd_en;

  assign res_wr_bin_next      = res_wr_bin_q + ACT_PTR_ONE;
  assign res_wr_gray_next     = res_wr_bin_next ^ {1'b0, res_wr_bin_next[ACT_PTR_W-1:1]};
  assign res_full_gray        = {
      ~res_rd_gray_sync_q[SYNC_LAST][ACT_PTR_W-1:ACT_PTR_W-2],
      res_rd_gray_sync_q[SYNC_LAST][ACT_PTR_W-3:0]
  };
  assign res_fifo_full        = (res_wr_gray_q == res_full_gray);
  assign res_fifo_wr_busy     = res_wr_rst_req_q || res_wr_rst_echo_q[SYNC_LAST];

  always_ff @(posedge i_clk_mig) begin
    if (!i_rst_mig_n) begin
      res_wr_rst_req_q      <= 1'b1;
      res_wr_bin_q          <= '0;
      res_wr_gray_q         <= '0;
      res_rd_gray_sync_q[0] <= '0;
      res_rd_gray_sync_q[1] <= '0;
      res_rd_gray_sync_q[2] <= '0;
    end else begin
      if (res_wr_rst_echo_q[SYNC_LAST]) begin
        res_wr_rst_req_q <= 1'b0;
      end
      res_rd_gray_sync_q[0] <= res_rd_gray_q;
      res_rd_gray_sync_q[1] <= res_rd_gray_sync_q[0];
      res_rd_gray_sync_q[2] <= res_rd_gray_sync_q[1];
      if (res_fifo_wr_en) begin
        res_wr_bin_q  <= res_wr_bin_next;
        res_wr_gray_q <= res_wr_gray_next;
      end
    end
  end

  // rtl-quality: allow sequential-block-without-reset -- 3-FF CDC reset echo synchronizer
  always_ff @(posedge i_clk_mig) begin
    res_wr_rst_echo_q <= {res_wr_rst_echo_q[SYNC_LAST-1:0], res_rd_rst_s2_q};
  end

  // rtl-quality: allow sequential-block-without-reset -- dual-clock FIFO storage write port
  always_ff @(posedge i_clk_mig) begin
    if (res_fifo_wr_en) begin
      res_mem[res_wr_bin_q[ACT_ADDR_W-1:0]] <= res_fifo_din;
    end
  end

  // rtl-quality: allow sequential-block-without-reset -- 3-FF CDC reset request synchronizer
  always_ff @(posedge i_clk_hp) begin
    res_rd_rst_s0_q <= res_wr_rst_req_q;
    res_rd_rst_s1_q <= res_rd_rst_s0_q;
    res_rd_rst_s2_q <= res_rd_rst_s1_q;
  end

  assign res_rd_bin_next      = res_rd_bin_q + ACT_PTR_ONE;
  assign res_rd_gray_next     = res_rd_bin_next ^ {1'b0, res_rd_bin_next[ACT_PTR_W-1:1]};
  assign res_core_empty       = (res_rd_gray_q == res_wr_gray_sync_q[SYNC_LAST]);
  assign res_fwft_can_load    = !res_fwft_valid_q || res_fifo_rd_en;
  assign res_fwft_load        = res_fwft_can_load && res_ram_valid_q;
  assign res_ram_can_read     = !res_ram_valid_q || res_fwft_can_load;
  assign res_ram_rd_en        = !res_rd_rst_s2_q && !res_core_empty && res_ram_can_read;
  assign res_fifo_rd_busy     = res_rd_rst_s2_q;
  assign res_fifo_empty       = !res_fwft_valid_q;
  assign res_fifo_dout        = res_fwft_data_q;

  always_ff @(posedge i_clk_hp) begin
    if (res_rd_rst_s2_q) begin
      res_rd_bin_q          <= '0;
      res_rd_gray_q         <= '0;
      res_ram_valid_q       <= 1'b0;
      res_fwft_valid_q      <= 1'b0;
      res_wr_gray_sync_q[0] <= '0;
      res_wr_gray_sync_q[1] <= '0;
      res_wr_gray_sync_q[2] <= '0;
    end else begin
      res_wr_gray_sync_q[0] <= res_wr_gray_q;
      res_wr_gray_sync_q[1] <= res_wr_gray_sync_q[0];
      res_wr_gray_sync_q[2] <= res_wr_gray_sync_q[1];
      if (res_ram_rd_en) begin
        res_rd_bin_q  <= res_rd_bin_next;
        res_rd_gray_q <= res_rd_gray_next;
      end
      if (res_ram_can_read) begin
        res_ram_valid_q <= !res_core_empty;
      end
      if (res_fwft_can_load) begin
        res_fwft_valid_q <= res_ram_valid_q;
      end
    end
  end

  // rtl-quality: allow sequential-block-without-reset -- dual-clock FIFO registered RAM read
  always_ff @(posedge i_clk_hp) begin
    if (res_ram_rd_en) begin
      res_ram_dout_q <= res_mem[res_rd_bin_q[ACT_ADDR_W-1:0]];
    end
    if (res_fwft_load) begin
      res_fwft_data_q <= res_ram_dout_q;
    end
  end

  // Lane 3 behavioral: cmd (clk_hp -> clk_mig, 16 x 129b).
  logic [CMD_PACK_W-1:0] cmd_mem [0:CMD_DEPTH-1];
  logic [CMD_PACK_W-1:0] cmd_ram_dout_q;
  logic [CMD_PACK_W-1:0] cmd_fwft_data_q;
  logic [CMD_PTR_W-1:0]  cmd_wr_bin_q;
  logic [CMD_PTR_W-1:0]  cmd_wr_gray_q;
  logic [CMD_PTR_W-1:0]  cmd_wr_bin_next;
  logic [CMD_PTR_W-1:0]  cmd_wr_gray_next;
  (* ASYNC_REG = "TRUE", shreg_extract = "no" *)
  logic [CMD_PTR_W-1:0]  cmd_rd_gray_sync_q [0:CDC_SYNC_STAGES-1];
  logic [CMD_PTR_W-1:0]  cmd_full_gray;
  logic                  cmd_wr_rst_req_q;
  (* ASYNC_REG = "TRUE", shreg_extract = "no" *)
  logic [SYNC_LAST:0]    cmd_wr_rst_echo_q;
  (* ASYNC_REG = "TRUE", shreg_extract = "no" *)
  logic                  cmd_rd_rst_s0_q;
  (* ASYNC_REG = "TRUE", shreg_extract = "no" *)
  logic                  cmd_rd_rst_s1_q;
  (* ASYNC_REG = "TRUE", shreg_extract = "no" *)
  logic                  cmd_rd_rst_s2_q;
  logic [CMD_PTR_W-1:0]  cmd_rd_bin_q;
  logic [CMD_PTR_W-1:0]  cmd_rd_gray_q;
  logic [CMD_PTR_W-1:0]  cmd_rd_bin_next;
  logic [CMD_PTR_W-1:0]  cmd_rd_gray_next;
  (* ASYNC_REG = "TRUE", shreg_extract = "no" *)
  logic [CMD_PTR_W-1:0]  cmd_wr_gray_sync_q [0:CDC_SYNC_STAGES-1];
  logic                  cmd_core_empty;
  logic                  cmd_ram_valid_q;
  logic                  cmd_fwft_valid_q;
  logic                  cmd_fwft_can_load;
  logic                  cmd_fwft_load;
  logic                  cmd_ram_can_read;
  logic                  cmd_ram_rd_en;

  assign cmd_wr_bin_next      = cmd_wr_bin_q + CMD_PTR_ONE;
  assign cmd_wr_gray_next     = cmd_wr_bin_next ^ {1'b0, cmd_wr_bin_next[CMD_PTR_W-1:1]};
  assign cmd_full_gray        = {
      ~cmd_rd_gray_sync_q[SYNC_LAST][CMD_PTR_W-1:CMD_PTR_W-2],
      cmd_rd_gray_sync_q[SYNC_LAST][CMD_PTR_W-3:0]
  };
  assign cmd_fifo_full        = (cmd_wr_gray_q == cmd_full_gray);
  assign cmd_fifo_wr_busy     = cmd_wr_rst_req_q || cmd_wr_rst_echo_q[SYNC_LAST];

  always_ff @(posedge i_clk_hp) begin
    if (!i_rst_hp_n) begin
      cmd_wr_rst_req_q      <= 1'b1;
      cmd_wr_bin_q          <= '0;
      cmd_wr_gray_q         <= '0;
      cmd_rd_gray_sync_q[0] <= '0;
      cmd_rd_gray_sync_q[1] <= '0;
      cmd_rd_gray_sync_q[2] <= '0;
    end else begin
      if (cmd_wr_rst_echo_q[SYNC_LAST]) begin
        cmd_wr_rst_req_q <= 1'b0;
      end
      cmd_rd_gray_sync_q[0] <= cmd_rd_gray_q;
      cmd_rd_gray_sync_q[1] <= cmd_rd_gray_sync_q[0];
      cmd_rd_gray_sync_q[2] <= cmd_rd_gray_sync_q[1];
      if (cmd_fifo_wr_en) begin
        cmd_wr_bin_q  <= cmd_wr_bin_next;
        cmd_wr_gray_q <= cmd_wr_gray_next;
      end
    end
  end

  // rtl-quality: allow sequential-block-without-reset -- 3-FF CDC reset echo synchronizer
  always_ff @(posedge i_clk_hp) begin
    cmd_wr_rst_echo_q <= {cmd_wr_rst_echo_q[SYNC_LAST-1:0], cmd_rd_rst_s2_q};
  end

  // rtl-quality: allow sequential-block-without-reset -- dual-clock FIFO storage write port
  always_ff @(posedge i_clk_hp) begin
    if (cmd_fifo_wr_en) begin
      cmd_mem[cmd_wr_bin_q[CMD_ADDR_W-1:0]] <= cmd_fifo_din;
    end
  end

  // rtl-quality: allow sequential-block-without-reset -- 3-FF CDC reset request synchronizer
  always_ff @(posedge i_clk_mig) begin
    cmd_rd_rst_s0_q <= cmd_wr_rst_req_q;
    cmd_rd_rst_s1_q <= cmd_rd_rst_s0_q;
    cmd_rd_rst_s2_q <= cmd_rd_rst_s1_q;
  end

  assign cmd_rd_bin_next      = cmd_rd_bin_q + CMD_PTR_ONE;
  assign cmd_rd_gray_next     = cmd_rd_bin_next ^ {1'b0, cmd_rd_bin_next[CMD_PTR_W-1:1]};
  assign cmd_core_empty       = (cmd_rd_gray_q == cmd_wr_gray_sync_q[SYNC_LAST]);
  assign cmd_fwft_can_load    = !cmd_fwft_valid_q || cmd_fifo_rd_en;
  assign cmd_fwft_load        = cmd_fwft_can_load && cmd_ram_valid_q;
  assign cmd_ram_can_read     = !cmd_ram_valid_q || cmd_fwft_can_load;
  assign cmd_ram_rd_en        = !cmd_rd_rst_s2_q && !cmd_core_empty && cmd_ram_can_read;
  assign cmd_fifo_rd_busy     = cmd_rd_rst_s2_q;
  assign cmd_fifo_empty       = !cmd_fwft_valid_q;
  assign cmd_fifo_dout        = cmd_fwft_data_q;

  always_ff @(posedge i_clk_mig) begin
    if (cmd_rd_rst_s2_q) begin
      cmd_rd_bin_q          <= '0;
      cmd_rd_gray_q         <= '0;
      cmd_ram_valid_q       <= 1'b0;
      cmd_fwft_valid_q      <= 1'b0;
      cmd_wr_gray_sync_q[0] <= '0;
      cmd_wr_gray_sync_q[1] <= '0;
      cmd_wr_gray_sync_q[2] <= '0;
    end else begin
      cmd_wr_gray_sync_q[0] <= cmd_wr_gray_q;
      cmd_wr_gray_sync_q[1] <= cmd_wr_gray_sync_q[0];
      cmd_wr_gray_sync_q[2] <= cmd_wr_gray_sync_q[1];
      if (cmd_ram_rd_en) begin
        cmd_rd_bin_q  <= cmd_rd_bin_next;
        cmd_rd_gray_q <= cmd_rd_gray_next;
      end
      if (cmd_ram_can_read) begin
        cmd_ram_valid_q <= !cmd_core_empty;
      end
      if (cmd_fwft_can_load) begin
        cmd_fwft_valid_q <= cmd_ram_valid_q;
      end
    end
  end

  // rtl-quality: allow sequential-block-without-reset -- dual-clock FIFO registered RAM read
  always_ff @(posedge i_clk_mig) begin
    if (cmd_ram_rd_en) begin
      cmd_ram_dout_q <= cmd_mem[cmd_rd_bin_q[CMD_ADDR_W-1:0]];
    end
    if (cmd_fwft_load) begin
      cmd_fwft_data_q <= cmd_ram_dout_q;
    end
  end

  // Lane 4 behavioral: evt (clk_mig -> clk_hp, 16 x 65b).
  logic [EVT_PACK_W-1:0] evt_mem [0:EVT_DEPTH-1];
  logic [EVT_PACK_W-1:0] evt_ram_dout_q;
  logic [EVT_PACK_W-1:0] evt_fwft_data_q;
  logic [EVT_PTR_W-1:0]  evt_wr_bin_q;
  logic [EVT_PTR_W-1:0]  evt_wr_gray_q;
  logic [EVT_PTR_W-1:0]  evt_wr_bin_next;
  logic [EVT_PTR_W-1:0]  evt_wr_gray_next;
  (* ASYNC_REG = "TRUE", shreg_extract = "no" *)
  logic [EVT_PTR_W-1:0]  evt_rd_gray_sync_q [0:CDC_SYNC_STAGES-1];
  logic [EVT_PTR_W-1:0]  evt_full_gray;
  logic                  evt_wr_rst_req_q;
  (* ASYNC_REG = "TRUE", shreg_extract = "no" *)
  logic [SYNC_LAST:0]    evt_wr_rst_echo_q;
  (* ASYNC_REG = "TRUE", shreg_extract = "no" *)
  logic                  evt_rd_rst_s0_q;
  (* ASYNC_REG = "TRUE", shreg_extract = "no" *)
  logic                  evt_rd_rst_s1_q;
  (* ASYNC_REG = "TRUE", shreg_extract = "no" *)
  logic                  evt_rd_rst_s2_q;
  logic [EVT_PTR_W-1:0]  evt_rd_bin_q;
  logic [EVT_PTR_W-1:0]  evt_rd_gray_q;
  logic [EVT_PTR_W-1:0]  evt_rd_bin_next;
  logic [EVT_PTR_W-1:0]  evt_rd_gray_next;
  (* ASYNC_REG = "TRUE", shreg_extract = "no" *)
  logic [EVT_PTR_W-1:0]  evt_wr_gray_sync_q [0:CDC_SYNC_STAGES-1];
  logic                  evt_core_empty;
  logic                  evt_ram_valid_q;
  logic                  evt_fwft_valid_q;
  logic                  evt_fwft_can_load;
  logic                  evt_fwft_load;
  logic                  evt_ram_can_read;
  logic                  evt_ram_rd_en;

  assign evt_wr_bin_next      = evt_wr_bin_q + EVT_PTR_ONE;
  assign evt_wr_gray_next     = evt_wr_bin_next ^ {1'b0, evt_wr_bin_next[EVT_PTR_W-1:1]};
  assign evt_full_gray        = {
      ~evt_rd_gray_sync_q[SYNC_LAST][EVT_PTR_W-1:EVT_PTR_W-2],
      evt_rd_gray_sync_q[SYNC_LAST][EVT_PTR_W-3:0]
  };
  assign evt_fifo_full        = (evt_wr_gray_q == evt_full_gray);
  assign evt_fifo_wr_busy     = evt_wr_rst_req_q || evt_wr_rst_echo_q[SYNC_LAST];

  always_ff @(posedge i_clk_mig) begin
    if (!i_rst_mig_n) begin
      evt_wr_rst_req_q      <= 1'b1;
      evt_wr_bin_q          <= '0;
      evt_wr_gray_q         <= '0;
      evt_rd_gray_sync_q[0] <= '0;
      evt_rd_gray_sync_q[1] <= '0;
      evt_rd_gray_sync_q[2] <= '0;
    end else begin
      if (evt_wr_rst_echo_q[SYNC_LAST]) begin
        evt_wr_rst_req_q <= 1'b0;
      end
      evt_rd_gray_sync_q[0] <= evt_rd_gray_q;
      evt_rd_gray_sync_q[1] <= evt_rd_gray_sync_q[0];
      evt_rd_gray_sync_q[2] <= evt_rd_gray_sync_q[1];
      if (evt_fifo_wr_en) begin
        evt_wr_bin_q  <= evt_wr_bin_next;
        evt_wr_gray_q <= evt_wr_gray_next;
      end
    end
  end

  // rtl-quality: allow sequential-block-without-reset -- 3-FF CDC reset echo synchronizer
  always_ff @(posedge i_clk_mig) begin
    evt_wr_rst_echo_q <= {evt_wr_rst_echo_q[SYNC_LAST-1:0], evt_rd_rst_s2_q};
  end

  // rtl-quality: allow sequential-block-without-reset -- dual-clock FIFO storage write port
  always_ff @(posedge i_clk_mig) begin
    if (evt_fifo_wr_en) begin
      evt_mem[evt_wr_bin_q[EVT_ADDR_W-1:0]] <= evt_fifo_din;
    end
  end

  // rtl-quality: allow sequential-block-without-reset -- 3-FF CDC reset request synchronizer
  always_ff @(posedge i_clk_hp) begin
    evt_rd_rst_s0_q <= evt_wr_rst_req_q;
    evt_rd_rst_s1_q <= evt_rd_rst_s0_q;
    evt_rd_rst_s2_q <= evt_rd_rst_s1_q;
  end

  assign evt_rd_bin_next      = evt_rd_bin_q + EVT_PTR_ONE;
  assign evt_rd_gray_next     = evt_rd_bin_next ^ {1'b0, evt_rd_bin_next[EVT_PTR_W-1:1]};
  assign evt_core_empty       = (evt_rd_gray_q == evt_wr_gray_sync_q[SYNC_LAST]);
  assign evt_fwft_can_load    = !evt_fwft_valid_q || evt_fifo_rd_en;
  assign evt_fwft_load        = evt_fwft_can_load && evt_ram_valid_q;
  assign evt_ram_can_read     = !evt_ram_valid_q || evt_fwft_can_load;
  assign evt_ram_rd_en        = !evt_rd_rst_s2_q && !evt_core_empty && evt_ram_can_read;
  assign evt_fifo_rd_busy     = evt_rd_rst_s2_q;
  assign evt_fifo_empty       = !evt_fwft_valid_q;
  assign evt_fifo_dout        = evt_fwft_data_q;

  always_ff @(posedge i_clk_hp) begin
    if (evt_rd_rst_s2_q) begin
      evt_rd_bin_q          <= '0;
      evt_rd_gray_q         <= '0;
      evt_ram_valid_q       <= 1'b0;
      evt_fwft_valid_q      <= 1'b0;
      evt_wr_gray_sync_q[0] <= '0;
      evt_wr_gray_sync_q[1] <= '0;
      evt_wr_gray_sync_q[2] <= '0;
    end else begin
      evt_wr_gray_sync_q[0] <= evt_wr_gray_q;
      evt_wr_gray_sync_q[1] <= evt_wr_gray_sync_q[0];
      evt_wr_gray_sync_q[2] <= evt_wr_gray_sync_q[1];
      if (evt_ram_rd_en) begin
        evt_rd_bin_q  <= evt_rd_bin_next;
        evt_rd_gray_q <= evt_rd_gray_next;
      end
      if (evt_ram_can_read) begin
        evt_ram_valid_q <= !evt_core_empty;
      end
      if (evt_fwft_can_load) begin
        evt_fwft_valid_q <= evt_ram_valid_q;
      end
    end
  end

  // rtl-quality: allow sequential-block-without-reset -- dual-clock FIFO registered RAM read
  always_ff @(posedge i_clk_hp) begin
    if (evt_ram_rd_en) begin
      evt_ram_dout_q <= evt_mem[evt_rd_bin_q[EVT_ADDR_W-1:0]];
    end
    if (evt_fwft_load) begin
      evt_fwft_data_q <= evt_ram_dout_q;
    end
  end
`endif

  // Output slice 1: act (clk_mig) 2-entry registered skid isolates BRAM ENARDEN from tready.
  assign act_fifo_valid = !act_fifo_empty && !act_fifo_rd_busy;
  assign act_fifo_rd_en = mig_active_q && act_fifo_valid && (!act_skid_valid_q);
  assign act_out_fire   = act_out_valid_q && m_axis_act_mig_tready;
  assign act_out_ce     = (act_fifo_rd_en && ((!act_out_valid_q) || m_axis_act_mig_tready)) ||
      (act_skid_valid_q && act_out_fire);
  assign act_skid_ce    = act_fifo_rd_en && act_out_valid_q && (!m_axis_act_mig_tready);

  always_ff @(posedge i_clk_mig) begin
    if (!i_rst_mig_n) begin
      act_out_valid_q  <= 1'b0;
      act_skid_valid_q <= 1'b0;
    end else if (act_fifo_rd_en) begin
      if ((!act_out_valid_q) || m_axis_act_mig_tready) begin
        act_out_valid_q <= 1'b1;
      end else begin
        act_skid_valid_q <= 1'b1;
      end
    end else if (act_out_fire) begin
      if (act_skid_valid_q) begin
        act_out_valid_q  <= 1'b1;
        act_skid_valid_q <= 1'b0;
      end else begin
        act_out_valid_q <= 1'b0;
      end
    end
  end

  // rtl-quality: allow sequential-block-without-reset -- reset-free 2-entry AXIS skid payload
  always_ff @(posedge i_clk_mig) begin
    if (act_out_ce) begin
      act_out_data_q <= act_skid_valid_q ? act_skid_data_q : act_fifo_dout;
    end
    if (act_skid_ce) begin
      act_skid_data_q <= act_fifo_dout;
    end
  end

  assign m_axis_act_mig_tvalid = act_out_valid_q;
  assign m_axis_act_mig_tdata  = act_out_data_q[ACT_DATA_HI:0];
  assign m_axis_act_mig_tuser  = act_out_data_q[ACT_USER_HI:ACT_USER_LO];
  assign m_axis_act_mig_tlast  = act_out_data_q[ACT_LAST_BIT];

  // Output slice 2: res (clk_hp) 2-entry registered skid isolates BRAM ENARDEN from tready.
  assign res_fifo_valid = !res_fifo_empty && !res_fifo_rd_busy;
  assign res_fifo_rd_en = hp_active_q && res_fifo_valid && (!res_skid_valid_q);
  assign res_out_fire   = res_out_valid_q && m_axis_res_hp_tready;
  assign res_out_ce     = (res_fifo_rd_en && ((!res_out_valid_q) || m_axis_res_hp_tready)) ||
      (res_skid_valid_q && res_out_fire);
  assign res_skid_ce    = res_fifo_rd_en && res_out_valid_q && (!m_axis_res_hp_tready);

  always_ff @(posedge i_clk_hp) begin
    if (!i_rst_hp_n) begin
      res_out_valid_q  <= 1'b0;
      res_skid_valid_q <= 1'b0;
    end else if (res_fifo_rd_en) begin
      if ((!res_out_valid_q) || m_axis_res_hp_tready) begin
        res_out_valid_q <= 1'b1;
      end else begin
        res_skid_valid_q <= 1'b1;
      end
    end else if (res_out_fire) begin
      if (res_skid_valid_q) begin
        res_out_valid_q  <= 1'b1;
        res_skid_valid_q <= 1'b0;
      end else begin
        res_out_valid_q <= 1'b0;
      end
    end
  end

  // rtl-quality: allow sequential-block-without-reset -- reset-free 2-entry AXIS skid payload
  always_ff @(posedge i_clk_hp) begin
    if (res_out_ce) begin
      res_out_data_q <= res_skid_valid_q ? res_skid_data_q : res_fifo_dout;
    end
    if (res_skid_ce) begin
      res_skid_data_q <= res_fifo_dout;
    end
  end

  assign m_axis_res_hp_tvalid = res_out_valid_q;
  assign m_axis_res_hp_tdata  = res_out_data_q[ACT_DATA_HI:0];
  assign m_axis_res_hp_tuser  = res_out_data_q[ACT_USER_HI:ACT_USER_LO];
  assign m_axis_res_hp_tlast  = res_out_data_q[ACT_LAST_BIT];

  // Output slice 3: cmd (clk_mig) registers 128b command beats across domain boundary.
  assign cmd_fifo_valid      = !cmd_fifo_empty && !cmd_fifo_rd_busy;
  assign cmd_out_slice_ready = !cmd_out_valid_q || m_axis_cmd_mig_tready;
  assign cmd_fifo_rd_en      = mig_active_q && cmd_fifo_valid && cmd_out_slice_ready;

  always_ff @(posedge i_clk_mig) begin
    if (!i_rst_mig_n) begin
      cmd_out_valid_q <= 1'b0;
    end else if (cmd_out_slice_ready) begin
      cmd_out_valid_q <= mig_active_q && cmd_fifo_valid;
    end
  end

  // rtl-quality: allow sequential-block-without-reset -- reset-free AXIS output slice payload
  always_ff @(posedge i_clk_mig) begin
    if (cmd_fifo_rd_en) begin
      cmd_out_data_q <= cmd_fifo_dout;
    end
  end

  assign m_axis_cmd_mig_tvalid = cmd_out_valid_q;
  assign m_axis_cmd_mig_tdata  = cmd_out_data_q[CMD_DATA_HI:0];
  assign m_axis_cmd_mig_tlast  = cmd_out_data_q[CMD_LAST_BIT];

  // Output slice 4: evt (clk_hp) registers 64b event beats across domain boundary.
  assign evt_fifo_valid      = !evt_fifo_empty && !evt_fifo_rd_busy;
  assign evt_out_slice_ready = !evt_out_valid_q || m_axis_evt_hp_tready;
  assign evt_fifo_rd_en      = hp_active_q && evt_fifo_valid && evt_out_slice_ready;

  always_ff @(posedge i_clk_hp) begin
    if (!i_rst_hp_n) begin
      evt_out_valid_q <= 1'b0;
    end else if (evt_out_slice_ready) begin
      evt_out_valid_q <= hp_active_q && evt_fifo_valid;
    end
  end

  // rtl-quality: allow sequential-block-without-reset -- reset-free AXIS output slice payload
  always_ff @(posedge i_clk_hp) begin
    if (evt_fifo_rd_en) begin
      evt_out_data_q <= evt_fifo_dout;
    end
  end

  assign m_axis_evt_hp_tvalid = evt_out_valid_q;
  assign m_axis_evt_hp_tdata  = evt_out_data_q[EVT_DATA_HI:0];
  assign m_axis_evt_hp_tlast  = evt_out_data_q[EVT_LAST_BIT];
endmodule
