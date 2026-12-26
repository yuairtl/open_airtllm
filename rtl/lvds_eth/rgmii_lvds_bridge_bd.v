// Verilog-2001 Vivado Block Design facade wrapping rgmii_lvds_bridge_core.
// RTL_STRUCTURE: wiring
// RTL_CHILD_INSTANCE_SITES: 1
module rgmii_lvds_bridge_bd #(
  parameter GateCycles   = 10000000,
  parameter FreqScale    = 10,
  parameter PayloadBytes = 64,
  parameter IfgBytes     = 12
) (
  (* airtl_clk = "s_axi_aclk", airtl_rst = "none" *)
  input  wire        s_axi_aclk,
  (* airtl_clk = "s_axi_aclk", airtl_rst = "none" *)
  input  wire        s_axi_aresetn,
  (* airtl_clk = "i_clk_tx", airtl_rst = "none" *)
  input  wire        i_clk_tx,
  (* airtl_clk = "i_clk_tx_quad", airtl_rst = "none" *)
  input  wire        i_clk_tx_quad,
  (* airtl_clk = "i_clk_tx", airtl_rst = "none" *)
  input  wire        i_rst_tx_n,
  (* airtl_clk = "i_clk_tx", airtl_rst = "none" *)
  input  wire        i_mmcm_locked,
  (* airtl_clk = "o_clk_rx", airtl_rst = "none" *)
  output wire        o_clk_rx,
  (* airtl_clk = "i_clk_tx", airtl_rstn = "i_rst_tx_n" *)
  input  wire [7:0]  i_ps_gmii_txd,
  (* airtl_clk = "i_clk_tx", airtl_rstn = "i_rst_tx_n" *)
  input  wire        i_ps_gmii_tx_en,
  (* airtl_clk = "i_clk_tx", airtl_rstn = "i_rst_tx_n" *)
  input  wire        i_ps_gmii_tx_er,
  (* airtl_clk = "o_clk_rx", airtl_rst = "none" *)
  output wire [7:0]  o_ps_gmii_rxd,
  (* airtl_clk = "o_clk_rx", airtl_rst = "none" *)
  output wire        o_ps_gmii_rx_dv,
  (* airtl_clk = "o_clk_rx", airtl_rst = "none" *)
  output wire        o_ps_gmii_rx_er,
  (* airtl_clk = "o_clk_rx", airtl_rst = "none" *)
  output wire        o_ps_gmii_col,
  (* airtl_clk = "o_clk_rx", airtl_rst = "none" *)
  output wire        o_ps_gmii_crs,
  (* airtl_clk = "i_clk_tx_quad", airtl_rst = "none" *)
  output wire        o_rgmii_txc_p,
  (* airtl_clk = "i_clk_tx_quad", airtl_rst = "none" *)
  output wire        o_rgmii_txc_n,
  (* airtl_clk = "i_clk_tx", airtl_rst = "none" *)
  output wire        o_rgmii_tx_ctl_p,
  (* airtl_clk = "i_clk_tx", airtl_rst = "none" *)
  output wire        o_rgmii_tx_ctl_n,
  (* airtl_clk = "i_clk_tx", airtl_rst = "none" *)
  output wire [3:0]  o_rgmii_txd_p,
  (* airtl_clk = "i_clk_tx", airtl_rst = "none" *)
  output wire [3:0]  o_rgmii_txd_n,
  (* airtl_clk = "o_clk_rx", airtl_rst = "none" *)
  input  wire        i_rgmii_rxc_p,
  (* airtl_clk = "o_clk_rx", airtl_rst = "none" *)
  input  wire        i_rgmii_rxc_n,
  (* airtl_clk = "o_clk_rx", airtl_rst = "none" *)
  input  wire        i_rgmii_rx_ctl_p,
  (* airtl_clk = "o_clk_rx", airtl_rst = "none" *)
  input  wire        i_rgmii_rx_ctl_n,
  (* airtl_clk = "o_clk_rx", airtl_rst = "none" *)
  input  wire [3:0]  i_rgmii_rxd_p,
  (* airtl_clk = "o_clk_rx", airtl_rst = "none" *)
  input  wire [3:0]  i_rgmii_rxd_n,
  (* airtl_clk = "s_axi_aclk", airtl_rstn = "s_axi_aresetn" *)
  input  wire [7:0]  s_axi_awaddr,
  (* airtl_clk = "s_axi_aclk", airtl_rstn = "s_axi_aresetn" *)
  input  wire [2:0]  s_axi_awprot,
  (* airtl_clk = "s_axi_aclk", airtl_rstn = "s_axi_aresetn" *)
  input  wire        s_axi_awvalid,
  (* airtl_clk = "s_axi_aclk", airtl_rstn = "s_axi_aresetn" *)
  output wire        s_axi_awready,
  (* airtl_clk = "s_axi_aclk", airtl_rstn = "s_axi_aresetn" *)
  input  wire [31:0] s_axi_wdata,
  (* airtl_clk = "s_axi_aclk", airtl_rstn = "s_axi_aresetn" *)
  input  wire [3:0]  s_axi_wstrb,
  (* airtl_clk = "s_axi_aclk", airtl_rstn = "s_axi_aresetn" *)
  input  wire        s_axi_wvalid,
  (* airtl_clk = "s_axi_aclk", airtl_rstn = "s_axi_aresetn" *)
  output wire        s_axi_wready,
  (* airtl_clk = "s_axi_aclk", airtl_rstn = "s_axi_aresetn" *)
  output wire [1:0]  s_axi_bresp,
  (* airtl_clk = "s_axi_aclk", airtl_rstn = "s_axi_aresetn" *)
  output wire        s_axi_bvalid,
  (* airtl_clk = "s_axi_aclk", airtl_rstn = "s_axi_aresetn" *)
  input  wire        s_axi_bready,
  (* airtl_clk = "s_axi_aclk", airtl_rstn = "s_axi_aresetn" *)
  input  wire [7:0]  s_axi_araddr,
  (* airtl_clk = "s_axi_aclk", airtl_rstn = "s_axi_aresetn" *)
  input  wire [2:0]  s_axi_arprot,
  (* airtl_clk = "s_axi_aclk", airtl_rstn = "s_axi_aresetn" *)
  input  wire        s_axi_arvalid,
  (* airtl_clk = "s_axi_aclk", airtl_rstn = "s_axi_aresetn" *)
  output wire        s_axi_arready,
  (* airtl_clk = "s_axi_aclk", airtl_rstn = "s_axi_aresetn" *)
  output wire [31:0] s_axi_rdata,
  (* airtl_clk = "s_axi_aclk", airtl_rstn = "s_axi_aresetn" *)
  output wire [1:0]  s_axi_rresp,
  (* airtl_clk = "s_axi_aclk", airtl_rstn = "s_axi_aresetn" *)
  output wire        s_axi_rvalid,
  (* airtl_clk = "s_axi_aclk", airtl_rstn = "s_axi_aresetn" *)
  input  wire        s_axi_rready
);
  rgmii_lvds_bridge_core #(
    .GateCycles   (GateCycles),
    .FreqScale    (FreqScale),
    .PayloadBytes (PayloadBytes),
    .IfgBytes     (IfgBytes)
  ) u_bridge_core (
    .s_axi_aclk       (s_axi_aclk),
    .s_axi_aresetn    (s_axi_aresetn),
    .i_clk_tx         (i_clk_tx),
    .i_clk_tx_quad    (i_clk_tx_quad),
    .i_rst_tx_n       (i_rst_tx_n),
    .i_mmcm_locked    (i_mmcm_locked),
    .o_clk_rx         (o_clk_rx),
    .i_ps_gmii_txd    (i_ps_gmii_txd),
    .i_ps_gmii_tx_en  (i_ps_gmii_tx_en),
    .i_ps_gmii_tx_er  (i_ps_gmii_tx_er),
    .o_ps_gmii_rxd    (o_ps_gmii_rxd),
    .o_ps_gmii_rx_dv  (o_ps_gmii_rx_dv),
    .o_ps_gmii_rx_er  (o_ps_gmii_rx_er),
    .o_ps_gmii_col    (o_ps_gmii_col),
    .o_ps_gmii_crs    (o_ps_gmii_crs),
    .o_rgmii_txc_p    (o_rgmii_txc_p),
    .o_rgmii_txc_n    (o_rgmii_txc_n),
    .o_rgmii_tx_ctl_p (o_rgmii_tx_ctl_p),
    .o_rgmii_tx_ctl_n (o_rgmii_tx_ctl_n),
    .o_rgmii_txd_p    (o_rgmii_txd_p),
    .o_rgmii_txd_n    (o_rgmii_txd_n),
    .i_rgmii_rxc_p    (i_rgmii_rxc_p),
    .i_rgmii_rxc_n    (i_rgmii_rxc_n),
    .i_rgmii_rx_ctl_p (i_rgmii_rx_ctl_p),
    .i_rgmii_rx_ctl_n (i_rgmii_rx_ctl_n),
    .i_rgmii_rxd_p    (i_rgmii_rxd_p),
    .i_rgmii_rxd_n    (i_rgmii_rxd_n),
    .s_axi_awaddr     (s_axi_awaddr),
    .s_axi_awprot     (s_axi_awprot),
    .s_axi_awvalid    (s_axi_awvalid),
    .s_axi_awready    (s_axi_awready),
    .s_axi_wdata      (s_axi_wdata),
    .s_axi_wstrb      (s_axi_wstrb),
    .s_axi_wvalid     (s_axi_wvalid),
    .s_axi_wready     (s_axi_wready),
    .s_axi_bresp      (s_axi_bresp),
    .s_axi_bvalid     (s_axi_bvalid),
    .s_axi_bready     (s_axi_bready),
    .s_axi_araddr     (s_axi_araddr),
    .s_axi_arprot     (s_axi_arprot),
    .s_axi_arvalid    (s_axi_arvalid),
    .s_axi_arready    (s_axi_arready),
    .s_axi_rdata      (s_axi_rdata),
    .s_axi_rresp      (s_axi_rresp),
    .s_axi_rvalid     (s_axi_rvalid),
    .s_axi_rready     (s_axi_rready)
  );
endmodule
