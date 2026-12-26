// Wiring-only UltraScale+ HP LVDS output DDR primitives for RGMII transmit pairs.
// RTL_STRUCTURE: wiring
// RTL_CHILD_INSTANCE_SITES: 3
module rgmii_lvds_tx_iob (
  (* airtl_clk = "i_clk_tx", airtl_rst = "none" *)
  input  logic       i_clk_tx,
  (* airtl_clk = "i_clk_tx_quad", airtl_rst = "none" *)
  input  logic       i_clk_tx_quad,
  (* airtl_clk = "i_clk_tx_quad", airtl_rst = "none" *)
  input  logic       i_txc_rise,
  (* airtl_clk = "i_clk_tx_quad", airtl_rst = "none" *)
  input  logic       i_txc_fall,
  (* airtl_clk = "i_clk_tx", airtl_rst = "none" *)
  input  logic [3:0] i_tx_data_rise,
  (* airtl_clk = "i_clk_tx", airtl_rst = "none" *)
  input  logic [3:0] i_tx_data_fall,
  (* airtl_clk = "i_clk_tx", airtl_rst = "none" *)
  input  logic       i_tx_ctl_rise,
  (* airtl_clk = "i_clk_tx", airtl_rst = "none" *)
  input  logic       i_tx_ctl_fall,
  (* airtl_clk = "i_clk_tx_quad", airtl_rst = "none" *)
  output logic       o_rgmii_txc_p,
  (* airtl_clk = "i_clk_tx_quad", airtl_rst = "none" *)
  output logic       o_rgmii_txc_n,
  (* airtl_clk = "i_clk_tx", airtl_rst = "none" *)
  output logic       o_rgmii_tx_ctl_p,
  (* airtl_clk = "i_clk_tx", airtl_rst = "none" *)
  output logic       o_rgmii_tx_ctl_n,
  (* airtl_clk = "i_clk_tx", airtl_rst = "none" *)
  output logic [3:0] o_rgmii_txd_p,
  (* airtl_clk = "i_clk_tx", airtl_rst = "none" *)
  output logic [3:0] o_rgmii_txd_n
);
  localparam int unsigned RGMII_DATA_WIDTH = 4;

  logic                        clk_tx_out_se;
  logic                        tx_ctl_se;
  logic [RGMII_DATA_WIDTH-1:0] tx_data_se;

  // Forward center-aligned 125 MHz source-synchronous RGMII TX clock on LVDS pair.
  ODDRE1 #(
    .IS_C_INVERTED  (1'b0),
    .IS_D1_INVERTED (1'b0),
    .IS_D2_INVERTED (1'b0),
    .SIM_DEVICE     ("ULTRASCALE_PLUS"),
    .SRVAL          (1'b0)
  ) u_oddre1_txc (
    .Q  (clk_tx_out_se),
    .C  (i_clk_tx_quad),
    .D1 (i_txc_rise),
    .D2 (i_txc_fall),
    .SR (1'b0)
  );

  OBUFDS #(
    .IOSTANDARD ("LVDS")
  ) u_obufds_txc (
    .O  (o_rgmii_txc_p),
    .OB (o_rgmii_txc_n),
    .I  (clk_tx_out_se)
  );

  // Forward DDR TX_CTL (rising = tx_en, falling = tx_en ^ tx_er).
  ODDRE1 #(
    .IS_C_INVERTED  (1'b0),
    .IS_D1_INVERTED (1'b0),
    .IS_D2_INVERTED (1'b0),
    .SIM_DEVICE     ("ULTRASCALE_PLUS"),
    .SRVAL          (1'b0)
  ) u_oddre1_tx_ctl (
    .Q  (tx_ctl_se),
    .C  (i_clk_tx),
    .D1 (i_tx_ctl_rise),
    .D2 (i_tx_ctl_fall),
    .SR (1'b0)
  );

  OBUFDS #(
    .IOSTANDARD ("LVDS")
  ) u_obufds_tx_ctl (
    .O  (o_rgmii_tx_ctl_p),
    .OB (o_rgmii_tx_ctl_n),
    .I  (tx_ctl_se)
  );

  // Forward 4-bit DDR TXD pairs (rising = low nibble, falling = high nibble).
  genvar lane_idx;
  generate
    for (lane_idx = 0; lane_idx < RGMII_DATA_WIDTH; lane_idx = lane_idx + 1) begin : g_txd_lane
      ODDRE1 #(
        .IS_C_INVERTED  (1'b0),
        .IS_D1_INVERTED (1'b0),
        .IS_D2_INVERTED (1'b0),
        .SIM_DEVICE     ("ULTRASCALE_PLUS"),
        .SRVAL          (1'b0)
      ) u_oddre1_txd (
        .Q  (tx_data_se[lane_idx]),
        .C  (i_clk_tx),
        .D1 (i_tx_data_rise[lane_idx]),
        .D2 (i_tx_data_fall[lane_idx]),
        .SR (1'b0)
      );

      OBUFDS #(
        .IOSTANDARD ("LVDS")
      ) u_obufds_txd (
        .O  (o_rgmii_txd_p[lane_idx]),
        .OB (o_rgmii_txd_n[lane_idx]),
        .I  (tx_data_se[lane_idx])
      );
    end
  endgenerate
endmodule
