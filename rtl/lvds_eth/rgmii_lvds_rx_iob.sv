// Wiring-only UltraScale+ HP LVDS input DDR primitives and RX clock/reset recovery.
// RTL_STRUCTURE: wiring
// RTL_CHILD_INSTANCE_SITES: 2
module rgmii_lvds_rx_iob (
  (* airtl_clk = "async", airtl_rst = "none" *)
  input  logic       i_rst_sys_n,
  (* airtl_clk = "o_clk_rx", airtl_rst = "none" *)
  input  logic       i_rgmii_rxc_p,
  (* airtl_clk = "o_clk_rx", airtl_rst = "none" *)
  input  logic       i_rgmii_rxc_n,
  (* airtl_clk = "o_clk_rx", airtl_rst = "none" *)
  input  logic       i_rgmii_rx_ctl_p,
  (* airtl_clk = "o_clk_rx", airtl_rst = "none" *)
  input  logic       i_rgmii_rx_ctl_n,
  (* airtl_clk = "o_clk_rx", airtl_rst = "none" *)
  input  logic [3:0] i_rgmii_rxd_p,
  (* airtl_clk = "o_clk_rx", airtl_rst = "none" *)
  input  logic [3:0] i_rgmii_rxd_n,
  (* airtl_clk = "o_clk_rx", airtl_rst = "none" *)
  output logic       o_clk_rx,
  (* airtl_clk = "o_clk_rx", airtl_rst = "none" *)
  output logic       o_rst_rx_n,
  (* airtl_clk = "o_clk_rx", airtl_rst = "none" *)
  output logic [3:0] o_rx_data_rise,
  (* airtl_clk = "o_clk_rx", airtl_rst = "none" *)
  output logic [3:0] o_rx_data_fall,
  (* airtl_clk = "o_clk_rx", airtl_rst = "none" *)
  output logic       o_rx_ctl_rise,
  (* airtl_clk = "o_clk_rx", airtl_rst = "none" *)
  output logic       o_rx_ctl_fall
);
  localparam int unsigned RGMII_DATA_WIDTH = 4;

  logic                        clk_rx_ibuf;
  logic                        clk_rx_bufg;
  logic                        rst_rx_sync_n;
  logic                        rx_ctl_ibuf;
  logic [RGMII_DATA_WIDTH-1:0] rx_data_ibuf;

  // Receive source-synchronous 125 MHz RGMII clock on GC LVDS pair (TERM_100 set in XDC).
  IBUFDS #(
    .IOSTANDARD ("LVDS")
  ) u_ibufds_rxc (
    .O  (clk_rx_ibuf),
    .I  (i_rgmii_rxc_p),
    .IB (i_rgmii_rxc_n)
  );

  BUFG u_bufg_rxc (
    .O (clk_rx_bufg),
    .I (clk_rx_ibuf)
  );

  // Synchronize reset deassertion into the remote-sourced RX clock domain.
  xpm_cdc_async_rst #(
    .DEST_SYNC_FF    (4),
    .INIT_SYNC_FF    (0),
    .RST_ACTIVE_HIGH (0)
  ) u_rst_sync_rx (
    .dest_arst (rst_rx_sync_n),
    .dest_clk  (clk_rx_bufg),
    .src_arst  (i_rst_sys_n)
  );

  // Receive DDR RX_CTL (Q1 = rx_dv, Q2 = rx_dv ^ rx_er; TERM_100 set in XDC).
  IBUFDS #(
    .IOSTANDARD ("LVDS")
  ) u_ibufds_rx_ctl (
    .O  (rx_ctl_ibuf),
    .I  (i_rgmii_rx_ctl_p),
    .IB (i_rgmii_rx_ctl_n)
  );

  IDDRE1 #(
    .DDR_CLK_EDGE   ("SAME_EDGE_PIPELINED"),
    .IS_CB_INVERTED (1'b1),
    .IS_C_INVERTED  (1'b0)
  ) u_iddre1_rx_ctl (
    .Q1 (o_rx_ctl_rise),
    .Q2 (o_rx_ctl_fall),
    .C  (clk_rx_bufg),
    .CB (clk_rx_bufg),
    .D  (rx_ctl_ibuf),
    .R  (1'b0)
  );

  // Receive 4-bit DDR RXD pairs (Q1 = low nibble, Q2 = high nibble).
  genvar lane_idx;
  generate
    for (lane_idx = 0; lane_idx < RGMII_DATA_WIDTH; lane_idx = lane_idx + 1) begin : g_rxd_lane
      IBUFDS #(
        .IOSTANDARD ("LVDS")
      ) u_ibufds_rxd (
        .O  (rx_data_ibuf[lane_idx]),
        .I  (i_rgmii_rxd_p[lane_idx]),
        .IB (i_rgmii_rxd_n[lane_idx])
      );

      IDDRE1 #(
        .DDR_CLK_EDGE   ("SAME_EDGE_PIPELINED"),
        .IS_CB_INVERTED (1'b1),
        .IS_C_INVERTED  (1'b0)
      ) u_iddre1_rxd (
        .Q1 (o_rx_data_rise[lane_idx]),
        .Q2 (o_rx_data_fall[lane_idx]),
        .C  (clk_rx_bufg),
        .CB (clk_rx_bufg),
        .D  (rx_data_ibuf[lane_idx]),
        .R  (1'b0)
      );
    end
  endgenerate

  assign o_clk_rx   = clk_rx_bufg;
  assign o_rst_rx_n = rst_rx_sync_n;
endmodule
