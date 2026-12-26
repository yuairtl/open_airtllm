// (c) Copyright 1986-2022 Xilinx, Inc. All Rights Reserved.
// (c) Copyright 2022-2026 Advanced Micro Devices, Inc. All rights reserved.
// 
// This file contains confidential and proprietary information
// of AMD and is protected under U.S. and international copyright
// and other intellectual property laws.
// 
// DISCLAIMER
// This disclaimer is not a license and does not grant any
// rights to the materials distributed herewith. Except as
// otherwise provided in a valid license issued to you by
// AMD, and to the maximum extent permitted by applicable
// law: (1) THESE MATERIALS ARE MADE AVAILABLE "AS IS" AND
// WITH ALL FAULTS, AND AMD HEREBY DISCLAIMS ALL WARRANTIES
// AND CONDITIONS, EXPRESS, IMPLIED, OR STATUTORY, INCLUDING
// BUT NOT LIMITED TO WARRANTIES OF MERCHANTABILITY, NON-
// INFRINGEMENT, OR FITNESS FOR ANY PARTICULAR PURPOSE; and
// (2) AMD shall not be liable (whether in contract or tort,
// including negligence, or under any other theory of
// liability) for any loss or damage of any kind or nature
// related to, arising under or in connection with these
// materials, including for any direct, or any indirect,
// special, incidental, or consequential loss or damage
// (including loss of data, profits, goodwill, or any type of
// loss or damage suffered as a result of any action brought
// by a third party) even if such damage or loss was
// reasonably foreseeable or AMD had been advised of the
// possibility of the same.
// 
// CRITICAL APPLICATIONS
// AMD products are not designed or intended to be fail-
// safe, or for use in any application requiring fail-safe
// performance, such as life-support or safety devices or
// systems, Class III medical devices, nuclear facilities,
// applications related to the deployment of airbags, or any
// other applications that could lead to death, personal
// injury, or severe property or environmental damage
// (individually and collectively, "Critical
// Applications"). Customer assumes the sole risk and
// liability of any use of AMD products in Critical
// Applications, subject only to applicable laws and
// regulations governing limitations on product liability.
// 
// THIS COPYRIGHT NOTICE AND DISCLAIMER MUST BE RETAINED AS
// PART OF THIS FILE AT ALL TIMES.
// 
// DO NOT MODIFY THIS FILE.


// IP VLNV: xilinx.com:module_ref:rgmii_lvds_bridge_bd:1.0
// IP Revision: 1

(* X_CORE_INFO = "rgmii_lvds_bridge_bd,Vivado 2025.2" *)
(* CHECK_LICENSE_TYPE = "system_rgmii_lvds_bridge_0_0,rgmii_lvds_bridge_bd,{}" *)
(* CORE_GENERATION_INFO = "system_rgmii_lvds_bridge_0_0,rgmii_lvds_bridge_bd,{x_ipProduct=Vivado 2025.2,x_ipVendor=xilinx.com,x_ipLibrary=module_ref,x_ipName=rgmii_lvds_bridge_bd,x_ipVersion=1.0,x_ipCoreRevision=1,x_ipLanguage=VERILOG,x_ipSimLanguage=MIXED,GateCycles=10000000,FreqScale=10,PayloadBytes=64,IfgBytes=12}" *)
(* IP_DEFINITION_SOURCE = "module_ref" *)
(* DowngradeIPIdentifiedWarnings = "yes" *)
module system_rgmii_lvds_bridge_0_0 (
  s_axi_aclk,
  s_axi_aresetn,
  i_clk_tx,
  i_clk_tx_quad,
  i_rst_tx_n,
  i_mmcm_locked,
  o_clk_rx,
  i_ps_gmii_txd,
  i_ps_gmii_tx_en,
  i_ps_gmii_tx_er,
  o_ps_gmii_rxd,
  o_ps_gmii_rx_dv,
  o_ps_gmii_rx_er,
  o_ps_gmii_col,
  o_ps_gmii_crs,
  o_rgmii_txc_p,
  o_rgmii_txc_n,
  o_rgmii_tx_ctl_p,
  o_rgmii_tx_ctl_n,
  o_rgmii_txd_p,
  o_rgmii_txd_n,
  i_rgmii_rxc_p,
  i_rgmii_rxc_n,
  i_rgmii_rx_ctl_p,
  i_rgmii_rx_ctl_n,
  i_rgmii_rxd_p,
  i_rgmii_rxd_n,
  s_axi_awaddr,
  s_axi_awprot,
  s_axi_awvalid,
  s_axi_awready,
  s_axi_wdata,
  s_axi_wstrb,
  s_axi_wvalid,
  s_axi_wready,
  s_axi_bresp,
  s_axi_bvalid,
  s_axi_bready,
  s_axi_araddr,
  s_axi_arprot,
  s_axi_arvalid,
  s_axi_arready,
  s_axi_rdata,
  s_axi_rresp,
  s_axi_rvalid,
  s_axi_rready
);

(* X_INTERFACE_INFO = "xilinx.com:signal:clock:1.0 s_axi_aclk CLK" *)
(* X_INTERFACE_MODE = "slave" *)
(* X_INTERFACE_PARAMETER = "XIL_INTERFACENAME s_axi_aclk, ASSOCIATED_BUSIF s_axi, ASSOCIATED_RESET s_axi_aresetn, FREQ_HZ 100000000, FREQ_TOLERANCE_HZ 0, PHASE 0.0, CLK_DOMAIN system_zynq_ultra_ps_e_0_0_pl_clk0, INSERT_VIP 0" *)
input wire s_axi_aclk;
(* X_INTERFACE_INFO = "xilinx.com:signal:reset:1.0 s_axi_aresetn RST" *)
(* X_INTERFACE_MODE = "slave" *)
(* X_INTERFACE_PARAMETER = "XIL_INTERFACENAME s_axi_aresetn, POLARITY ACTIVE_LOW, INSERT_VIP 0" *)
input wire s_axi_aresetn;
input wire i_clk_tx;
input wire i_clk_tx_quad;
input wire i_rst_tx_n;
input wire i_mmcm_locked;
output wire o_clk_rx;
input wire [7 : 0] i_ps_gmii_txd;
input wire i_ps_gmii_tx_en;
input wire i_ps_gmii_tx_er;
output wire [7 : 0] o_ps_gmii_rxd;
output wire o_ps_gmii_rx_dv;
output wire o_ps_gmii_rx_er;
output wire o_ps_gmii_col;
output wire o_ps_gmii_crs;
output wire o_rgmii_txc_p;
output wire o_rgmii_txc_n;
output wire o_rgmii_tx_ctl_p;
output wire o_rgmii_tx_ctl_n;
output wire [3 : 0] o_rgmii_txd_p;
output wire [3 : 0] o_rgmii_txd_n;
input wire i_rgmii_rxc_p;
input wire i_rgmii_rxc_n;
input wire i_rgmii_rx_ctl_p;
input wire i_rgmii_rx_ctl_n;
input wire [3 : 0] i_rgmii_rxd_p;
input wire [3 : 0] i_rgmii_rxd_n;
(* X_INTERFACE_INFO = "xilinx.com:interface:aximm:1.0 s_axi AWADDR" *)
(* X_INTERFACE_MODE = "slave" *)
(* X_INTERFACE_PARAMETER = "XIL_INTERFACENAME s_axi, DATA_WIDTH 32, PROTOCOL AXI4LITE, FREQ_HZ 100000000, ID_WIDTH 0, ADDR_WIDTH 8, AWUSER_WIDTH 0, ARUSER_WIDTH 0, WUSER_WIDTH 0, RUSER_WIDTH 0, BUSER_WIDTH 0, READ_WRITE_MODE READ_WRITE, HAS_BURST 0, HAS_LOCK 0, HAS_PROT 1, HAS_CACHE 0, HAS_QOS 0, HAS_REGION 0, HAS_WSTRB 1, HAS_BRESP 1, HAS_RRESP 1, SUPPORTS_NARROW_BURST 0, NUM_READ_OUTSTANDING 1, NUM_WRITE_OUTSTANDING 1, MAX_BURST_LENGTH 1, PHASE 0.0, CLK_DOMAIN system_zynq_ultra_ps_e_0_0_pl_clk0, NUM_READ_THREADS 1, NUM_W\
RITE_THREADS 1, RUSER_BITS_PER_BYTE 0, WUSER_BITS_PER_BYTE 0, INSERT_VIP 0" *)
input wire [7 : 0] s_axi_awaddr;
(* X_INTERFACE_INFO = "xilinx.com:interface:aximm:1.0 s_axi AWPROT" *)
input wire [2 : 0] s_axi_awprot;
(* X_INTERFACE_INFO = "xilinx.com:interface:aximm:1.0 s_axi AWVALID" *)
input wire s_axi_awvalid;
(* X_INTERFACE_INFO = "xilinx.com:interface:aximm:1.0 s_axi AWREADY" *)
output wire s_axi_awready;
(* X_INTERFACE_INFO = "xilinx.com:interface:aximm:1.0 s_axi WDATA" *)
input wire [31 : 0] s_axi_wdata;
(* X_INTERFACE_INFO = "xilinx.com:interface:aximm:1.0 s_axi WSTRB" *)
input wire [3 : 0] s_axi_wstrb;
(* X_INTERFACE_INFO = "xilinx.com:interface:aximm:1.0 s_axi WVALID" *)
input wire s_axi_wvalid;
(* X_INTERFACE_INFO = "xilinx.com:interface:aximm:1.0 s_axi WREADY" *)
output wire s_axi_wready;
(* X_INTERFACE_INFO = "xilinx.com:interface:aximm:1.0 s_axi BRESP" *)
output wire [1 : 0] s_axi_bresp;
(* X_INTERFACE_INFO = "xilinx.com:interface:aximm:1.0 s_axi BVALID" *)
output wire s_axi_bvalid;
(* X_INTERFACE_INFO = "xilinx.com:interface:aximm:1.0 s_axi BREADY" *)
input wire s_axi_bready;
(* X_INTERFACE_INFO = "xilinx.com:interface:aximm:1.0 s_axi ARADDR" *)
input wire [7 : 0] s_axi_araddr;
(* X_INTERFACE_INFO = "xilinx.com:interface:aximm:1.0 s_axi ARPROT" *)
input wire [2 : 0] s_axi_arprot;
(* X_INTERFACE_INFO = "xilinx.com:interface:aximm:1.0 s_axi ARVALID" *)
input wire s_axi_arvalid;
(* X_INTERFACE_INFO = "xilinx.com:interface:aximm:1.0 s_axi ARREADY" *)
output wire s_axi_arready;
(* X_INTERFACE_INFO = "xilinx.com:interface:aximm:1.0 s_axi RDATA" *)
output wire [31 : 0] s_axi_rdata;
(* X_INTERFACE_INFO = "xilinx.com:interface:aximm:1.0 s_axi RRESP" *)
output wire [1 : 0] s_axi_rresp;
(* X_INTERFACE_INFO = "xilinx.com:interface:aximm:1.0 s_axi RVALID" *)
output wire s_axi_rvalid;
(* X_INTERFACE_INFO = "xilinx.com:interface:aximm:1.0 s_axi RREADY" *)
input wire s_axi_rready;

  rgmii_lvds_bridge_bd #(
    .GateCycles(10000000),
    .FreqScale(10),
    .PayloadBytes(64),
    .IfgBytes(12)
  ) inst (
    .s_axi_aclk(s_axi_aclk),
    .s_axi_aresetn(s_axi_aresetn),
    .i_clk_tx(i_clk_tx),
    .i_clk_tx_quad(i_clk_tx_quad),
    .i_rst_tx_n(i_rst_tx_n),
    .i_mmcm_locked(i_mmcm_locked),
    .o_clk_rx(o_clk_rx),
    .i_ps_gmii_txd(i_ps_gmii_txd),
    .i_ps_gmii_tx_en(i_ps_gmii_tx_en),
    .i_ps_gmii_tx_er(i_ps_gmii_tx_er),
    .o_ps_gmii_rxd(o_ps_gmii_rxd),
    .o_ps_gmii_rx_dv(o_ps_gmii_rx_dv),
    .o_ps_gmii_rx_er(o_ps_gmii_rx_er),
    .o_ps_gmii_col(o_ps_gmii_col),
    .o_ps_gmii_crs(o_ps_gmii_crs),
    .o_rgmii_txc_p(o_rgmii_txc_p),
    .o_rgmii_txc_n(o_rgmii_txc_n),
    .o_rgmii_tx_ctl_p(o_rgmii_tx_ctl_p),
    .o_rgmii_tx_ctl_n(o_rgmii_tx_ctl_n),
    .o_rgmii_txd_p(o_rgmii_txd_p),
    .o_rgmii_txd_n(o_rgmii_txd_n),
    .i_rgmii_rxc_p(i_rgmii_rxc_p),
    .i_rgmii_rxc_n(i_rgmii_rxc_n),
    .i_rgmii_rx_ctl_p(i_rgmii_rx_ctl_p),
    .i_rgmii_rx_ctl_n(i_rgmii_rx_ctl_n),
    .i_rgmii_rxd_p(i_rgmii_rxd_p),
    .i_rgmii_rxd_n(i_rgmii_rxd_n),
    .s_axi_awaddr(s_axi_awaddr),
    .s_axi_awprot(s_axi_awprot),
    .s_axi_awvalid(s_axi_awvalid),
    .s_axi_awready(s_axi_awready),
    .s_axi_wdata(s_axi_wdata),
    .s_axi_wstrb(s_axi_wstrb),
    .s_axi_wvalid(s_axi_wvalid),
    .s_axi_wready(s_axi_wready),
    .s_axi_bresp(s_axi_bresp),
    .s_axi_bvalid(s_axi_bvalid),
    .s_axi_bready(s_axi_bready),
    .s_axi_araddr(s_axi_araddr),
    .s_axi_arprot(s_axi_arprot),
    .s_axi_arvalid(s_axi_arvalid),
    .s_axi_arready(s_axi_arready),
    .s_axi_rdata(s_axi_rdata),
    .s_axi_rresp(s_axi_rresp),
    .s_axi_rvalid(s_axi_rvalid),
    .s_axi_rready(s_axi_rready)
  );
endmodule
