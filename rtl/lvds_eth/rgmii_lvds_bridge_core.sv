// Wires TX/RX RGMII-over-LVDS bridges, IOB primitives, PRBS self-test, and AXI-Lite diagnostics.
// RTL_STRUCTURE: wiring
// RTL_CHILD_INSTANCE_SITES: 7
module rgmii_lvds_bridge_core #(
  parameter int unsigned GateCycles   = 10_000_000,
  parameter int unsigned FreqScale    = 10,
  parameter int unsigned PayloadBytes = 64,
  parameter int unsigned IfgBytes     = 12
) (
  (* airtl_clk = "s_axi_aclk", airtl_rst = "none" *)
  input  logic        s_axi_aclk,
  (* airtl_clk = "s_axi_aclk", airtl_rst = "none" *)
  input  logic        s_axi_aresetn,
  (* airtl_clk = "i_clk_tx", airtl_rst = "none" *)
  input  logic        i_clk_tx,
  (* airtl_clk = "i_clk_tx_quad", airtl_rst = "none" *)
  input  logic        i_clk_tx_quad,
  (* airtl_clk = "i_clk_tx", airtl_rst = "none" *)
  input  logic        i_rst_tx_n,
  (* airtl_clk = "i_clk_tx", airtl_rst = "none" *)
  input  logic        i_mmcm_locked,
  (* airtl_clk = "o_clk_rx", airtl_rst = "none" *)
  output logic        o_clk_rx,
  (* airtl_clk = "i_clk_tx", airtl_rstn = "i_rst_tx_n" *)
  input  logic [7:0]  i_ps_gmii_txd,
  (* airtl_clk = "i_clk_tx", airtl_rstn = "i_rst_tx_n" *)
  input  logic        i_ps_gmii_tx_en,
  (* airtl_clk = "i_clk_tx", airtl_rstn = "i_rst_tx_n" *)
  input  logic        i_ps_gmii_tx_er,
  (* airtl_clk = "o_clk_rx", airtl_rst = "none" *)
  output logic [7:0]  o_ps_gmii_rxd,
  (* airtl_clk = "o_clk_rx", airtl_rst = "none" *)
  output logic        o_ps_gmii_rx_dv,
  (* airtl_clk = "o_clk_rx", airtl_rst = "none" *)
  output logic        o_ps_gmii_rx_er,
  (* airtl_clk = "o_clk_rx", airtl_rst = "none" *)
  output logic        o_ps_gmii_col,
  (* airtl_clk = "o_clk_rx", airtl_rst = "none" *)
  output logic        o_ps_gmii_crs,
  (* airtl_clk = "i_clk_tx_quad", airtl_rst = "none" *)
  output logic        o_rgmii_txc_p,
  (* airtl_clk = "i_clk_tx_quad", airtl_rst = "none" *)
  output logic        o_rgmii_txc_n,
  (* airtl_clk = "i_clk_tx", airtl_rst = "none" *)
  output logic        o_rgmii_tx_ctl_p,
  (* airtl_clk = "i_clk_tx", airtl_rst = "none" *)
  output logic        o_rgmii_tx_ctl_n,
  (* airtl_clk = "i_clk_tx", airtl_rst = "none" *)
  output logic [3:0]  o_rgmii_txd_p,
  (* airtl_clk = "i_clk_tx", airtl_rst = "none" *)
  output logic [3:0]  o_rgmii_txd_n,
  (* airtl_clk = "o_clk_rx", airtl_rst = "none" *)
  input  logic        i_rgmii_rxc_p,
  (* airtl_clk = "o_clk_rx", airtl_rst = "none" *)
  input  logic        i_rgmii_rxc_n,
  (* airtl_clk = "o_clk_rx", airtl_rst = "none" *)
  input  logic        i_rgmii_rx_ctl_p,
  (* airtl_clk = "o_clk_rx", airtl_rst = "none" *)
  input  logic        i_rgmii_rx_ctl_n,
  (* airtl_clk = "o_clk_rx", airtl_rst = "none" *)
  input  logic [3:0]  i_rgmii_rxd_p,
  (* airtl_clk = "o_clk_rx", airtl_rst = "none" *)
  input  logic [3:0]  i_rgmii_rxd_n,
  (* airtl_clk = "s_axi_aclk", airtl_rstn = "s_axi_aresetn" *)
  input  logic [7:0]  s_axi_awaddr,
  (* airtl_clk = "s_axi_aclk", airtl_rstn = "s_axi_aresetn" *)
  input  logic [2:0]  s_axi_awprot,
  (* airtl_clk = "s_axi_aclk", airtl_rstn = "s_axi_aresetn" *)
  input  logic        s_axi_awvalid,
  (* airtl_clk = "s_axi_aclk", airtl_rstn = "s_axi_aresetn" *)
  output logic        s_axi_awready,
  (* airtl_clk = "s_axi_aclk", airtl_rstn = "s_axi_aresetn" *)
  input  logic [31:0] s_axi_wdata,
  (* airtl_clk = "s_axi_aclk", airtl_rstn = "s_axi_aresetn" *)
  input  logic [3:0]  s_axi_wstrb,
  (* airtl_clk = "s_axi_aclk", airtl_rstn = "s_axi_aresetn" *)
  input  logic        s_axi_wvalid,
  (* airtl_clk = "s_axi_aclk", airtl_rstn = "s_axi_aresetn" *)
  output logic        s_axi_wready,
  (* airtl_clk = "s_axi_aclk", airtl_rstn = "s_axi_aresetn" *)
  output logic [1:0]  s_axi_bresp,
  (* airtl_clk = "s_axi_aclk", airtl_rstn = "s_axi_aresetn" *)
  output logic        s_axi_bvalid,
  (* airtl_clk = "s_axi_aclk", airtl_rstn = "s_axi_aresetn" *)
  input  logic        s_axi_bready,
  (* airtl_clk = "s_axi_aclk", airtl_rstn = "s_axi_aresetn" *)
  input  logic [7:0]  s_axi_araddr,
  (* airtl_clk = "s_axi_aclk", airtl_rstn = "s_axi_aresetn" *)
  input  logic [2:0]  s_axi_arprot,
  (* airtl_clk = "s_axi_aclk", airtl_rstn = "s_axi_aresetn" *)
  input  logic        s_axi_arvalid,
  (* airtl_clk = "s_axi_aclk", airtl_rstn = "s_axi_aresetn" *)
  output logic        s_axi_arready,
  (* airtl_clk = "s_axi_aclk", airtl_rstn = "s_axi_aresetn" *)
  output logic [31:0] s_axi_rdata,
  (* airtl_clk = "s_axi_aclk", airtl_rstn = "s_axi_aresetn" *)
  output logic [1:0]  s_axi_rresp,
  (* airtl_clk = "s_axi_aclk", airtl_rstn = "s_axi_aresetn" *)
  output logic        s_axi_rvalid,
  (* airtl_clk = "s_axi_aclk", airtl_rstn = "s_axi_aresetn" *)
  input  logic        s_axi_rready
);
  logic        clk_rx;
  logic        rst_rx_n;
  logic        diag_tx_cnt_clear;
  logic        diag_rx_cnt_clear;
  logic        diag_tx_test_gen_en;
  logic        diag_rx_test_chk_en;
  logic        diag_txc_rise;
  logic        diag_txc_fall;
  logic [7:0]  prbs_tx_gmii_txd;
  logic        prbs_tx_gmii_tx_en;
  logic        prbs_tx_gmii_tx_er;
  logic [31:0] prbs_tx_frame_cnt;
  logic [27:0] prbs_tx_cycle_cnt;
  logic [3:0]  tx_data_rise;
  logic [3:0]  tx_data_fall;
  logic        tx_ctl_rise;
  logic        tx_ctl_fall;
  logic [3:0]  rx_data_rise;
  logic [3:0]  rx_data_fall;
  logic        rx_ctl_rise;
  logic        rx_ctl_fall;
  logic [7:0]  rx_gmii_rxd;
  logic        rx_gmii_rx_dv;
  logic        rx_gmii_rx_er;
  logic        chk_rx_dv_seen;
  logic        chk_test_synced;
  logic [31:0] chk_rx_frame_cnt;
  logic [31:0] chk_rx_err_cnt;
  logic [31:0] chk_test_ok_cnt;
  logic [31:0] chk_test_err_cnt;
  logic [27:0] chk_rx_cycle_cnt;

  rgmii_lvds_prbs_gen #(
    .PayloadBytes (PayloadBytes),
    .IfgBytes     (IfgBytes)
  ) u_prbs_gen (
    .i_clk_tx         (i_clk_tx),
    .i_rst_tx_n       (i_rst_tx_n),
    .i_test_gen_en    (diag_tx_test_gen_en),
    .i_cnt_clear      (diag_tx_cnt_clear),
    .i_ps_gmii_txd    (i_ps_gmii_txd),
    .i_ps_gmii_tx_en  (i_ps_gmii_tx_en),
    .i_ps_gmii_tx_er  (i_ps_gmii_tx_er),
    .o_tx_gmii_txd    (prbs_tx_gmii_txd),
    .o_tx_gmii_tx_en  (prbs_tx_gmii_tx_en),
    .o_tx_gmii_tx_er  (prbs_tx_gmii_tx_er),
    .o_tx_frame_cnt_q (prbs_tx_frame_cnt),
    .o_tx_cycle_cnt_q (prbs_tx_cycle_cnt)
  );

  rgmii_lvds_tx u_lvds_tx (
    .i_clk_tx         (i_clk_tx),
    .i_rst_tx_n       (i_rst_tx_n),
    .i_gmii_txd       (prbs_tx_gmii_txd),
    .i_gmii_tx_en     (prbs_tx_gmii_tx_en),
    .i_gmii_tx_er     (prbs_tx_gmii_tx_er),
    .o_tx_data_rise_q (tx_data_rise),
    .o_tx_data_fall_q (tx_data_fall),
    .o_tx_ctl_rise_q  (tx_ctl_rise),
    .o_tx_ctl_fall_q  (tx_ctl_fall)
  );

  rgmii_lvds_tx_iob u_lvds_tx_iob (
    .i_clk_tx         (i_clk_tx),
    .i_clk_tx_quad    (i_clk_tx_quad),
    .i_txc_rise       (diag_txc_rise),
    .i_txc_fall       (diag_txc_fall),
    .i_tx_data_rise   (tx_data_rise),
    .i_tx_data_fall   (tx_data_fall),
    .i_tx_ctl_rise    (tx_ctl_rise),
    .i_tx_ctl_fall    (tx_ctl_fall),
    .o_rgmii_txc_p    (o_rgmii_txc_p),
    .o_rgmii_txc_n    (o_rgmii_txc_n),
    .o_rgmii_tx_ctl_p (o_rgmii_tx_ctl_p),
    .o_rgmii_tx_ctl_n (o_rgmii_tx_ctl_n),
    .o_rgmii_txd_p    (o_rgmii_txd_p),
    .o_rgmii_txd_n    (o_rgmii_txd_n)
  );

  rgmii_lvds_rx_iob u_lvds_rx_iob (
    .i_rst_sys_n      (i_rst_tx_n),
    .i_rgmii_rxc_p    (i_rgmii_rxc_p),
    .i_rgmii_rxc_n    (i_rgmii_rxc_n),
    .i_rgmii_rx_ctl_p (i_rgmii_rx_ctl_p),
    .i_rgmii_rx_ctl_n (i_rgmii_rx_ctl_n),
    .i_rgmii_rxd_p    (i_rgmii_rxd_p),
    .i_rgmii_rxd_n    (i_rgmii_rxd_n),
    .o_clk_rx         (clk_rx),
    .o_rst_rx_n       (rst_rx_n),
    .o_rx_data_rise   (rx_data_rise),
    .o_rx_data_fall   (rx_data_fall),
    .o_rx_ctl_rise    (rx_ctl_rise),
    .o_rx_ctl_fall    (rx_ctl_fall)
  );

  rgmii_lvds_rx u_lvds_rx (
    .i_clk_rx       (clk_rx),
    .i_rst_rx_n     (rst_rx_n),
    .i_rx_data_rise (rx_data_rise),
    .i_rx_data_fall (rx_data_fall),
    .i_rx_ctl_rise  (rx_ctl_rise),
    .i_rx_ctl_fall  (rx_ctl_fall),
    .o_gmii_rxd_q   (rx_gmii_rxd),
    .o_gmii_rx_dv_q (rx_gmii_rx_dv),
    .o_gmii_rx_er_q (rx_gmii_rx_er)
  );

  rgmii_lvds_prbs_chk u_prbs_chk (
    .i_clk_rx         (clk_rx),
    .i_rst_rx_n       (rst_rx_n),
    .i_test_chk_en    (diag_rx_test_chk_en),
    .i_cnt_clear      (diag_rx_cnt_clear),
    .i_gmii_rxd       (rx_gmii_rxd),
    .i_gmii_rx_dv     (rx_gmii_rx_dv),
    .i_gmii_rx_er     (rx_gmii_rx_er),
    .o_rx_dv_seen_q   (chk_rx_dv_seen),
    .o_test_synced_q  (chk_test_synced),
    .o_rx_frame_cnt_q (chk_rx_frame_cnt),
    .o_rx_err_cnt_q   (chk_rx_err_cnt),
    .o_test_ok_cnt_q  (chk_test_ok_cnt),
    .o_test_err_cnt_q (chk_test_err_cnt),
    .o_rx_cycle_cnt_q (chk_rx_cycle_cnt)
  );

  rgmii_lvds_diag_axil #(
    .GateCycles (GateCycles),
    .FreqScale  (FreqScale)
  ) u_diag_axil (
    .s_axi_aclk       (s_axi_aclk),
    .s_axi_aresetn    (s_axi_aresetn),
    .i_clk_tx         (i_clk_tx),
    .i_clk_tx_quad    (i_clk_tx_quad),
    .i_clk_rx         (clk_rx),
    .i_mmcm_locked    (i_mmcm_locked),
    .i_rx_dv_seen     (chk_rx_dv_seen),
    .i_test_synced    (chk_test_synced),
    .i_tx_cycle_cnt   (prbs_tx_cycle_cnt),
    .i_rx_cycle_cnt   (chk_rx_cycle_cnt),
    .i_tx_frame_cnt   (prbs_tx_frame_cnt),
    .i_rx_frame_cnt   (chk_rx_frame_cnt),
    .i_rx_err_cnt     (chk_rx_err_cnt),
    .i_test_ok_cnt    (chk_test_ok_cnt),
    .i_test_err_cnt   (chk_test_err_cnt),
    .o_tx_cnt_clear   (diag_tx_cnt_clear),
    .o_rx_cnt_clear   (diag_rx_cnt_clear),
    .o_tx_test_gen_en (diag_tx_test_gen_en),
    .o_rx_test_chk_en (diag_rx_test_chk_en),
    .o_txc_rise       (diag_txc_rise),
    .o_txc_fall       (diag_txc_fall),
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

  assign o_clk_rx        = clk_rx;
  assign o_ps_gmii_rxd   = rx_gmii_rxd;
  assign o_ps_gmii_rx_dv = rx_gmii_rx_dv;
  assign o_ps_gmii_rx_er = rx_gmii_rx_er;
  assign o_ps_gmii_col   = 1'b0;
  assign o_ps_gmii_crs   = 1'b0;
endmodule
