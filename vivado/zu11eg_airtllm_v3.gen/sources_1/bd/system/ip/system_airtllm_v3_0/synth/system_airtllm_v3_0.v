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


// IP VLNV: xilinx.com:module_ref:airtllm_3ch_bd_v:1.0
// IP Revision: 1

(* X_CORE_INFO = "airtllm_3ch_bd_v,Vivado 2025.2" *)
(* CHECK_LICENSE_TYPE = "system_airtllm_v3_0,airtllm_3ch_bd_v,{}" *)
(* CORE_GENERATION_INFO = "system_airtllm_v3_0,airtllm_3ch_bd_v,{x_ipProduct=Vivado 2025.2,x_ipVendor=xilinx.com,x_ipLibrary=module_ref,x_ipName=airtllm_3ch_bd_v,x_ipVersion=1.0,x_ipCoreRevision=1,x_ipLanguage=VERILOG,x_ipSimLanguage=MIXED}" *)
(* IP_DEFINITION_SOURCE = "module_ref" *)
(* DowngradeIPIdentifiedWarnings = "yes" *)
module system_airtllm_v3_0 (
  i_clk_hp,
  i_clk_mig0,
  i_clk_mig1,
  i_clk_100m,
  i_rst_hp_n,
  i_rst_mig0_n,
  i_rst_mig1_n,
  i_rst_100m_n,
  o_irq_q,
  s_axi_ctrl_awaddr,
  s_axi_ctrl_awprot,
  s_axi_ctrl_awvalid,
  s_axi_ctrl_awready,
  s_axi_ctrl_wdata,
  s_axi_ctrl_wstrb,
  s_axi_ctrl_wvalid,
  s_axi_ctrl_wready,
  s_axi_ctrl_bresp,
  s_axi_ctrl_bvalid,
  s_axi_ctrl_bready,
  s_axi_ctrl_araddr,
  s_axi_ctrl_arprot,
  s_axi_ctrl_arvalid,
  s_axi_ctrl_arready,
  s_axi_ctrl_rdata,
  s_axi_ctrl_rresp,
  s_axi_ctrl_rvalid,
  s_axi_ctrl_rready,
  m_axi_mig0_awid,
  m_axi_mig0_awaddr,
  m_axi_mig0_awlen,
  m_axi_mig0_awsize,
  m_axi_mig0_awburst,
  m_axi_mig0_awlock,
  m_axi_mig0_awcache,
  m_axi_mig0_awprot,
  m_axi_mig0_awqos,
  m_axi_mig0_awvalid,
  m_axi_mig0_awready,
  m_axi_mig0_wdata,
  m_axi_mig0_wstrb,
  m_axi_mig0_wlast,
  m_axi_mig0_wvalid,
  m_axi_mig0_wready,
  m_axi_mig0_bid,
  m_axi_mig0_bresp,
  m_axi_mig0_bvalid,
  m_axi_mig0_bready,
  m_axi_mig0_arid,
  m_axi_mig0_araddr,
  m_axi_mig0_arlen,
  m_axi_mig0_arsize,
  m_axi_mig0_arburst,
  m_axi_mig0_arlock,
  m_axi_mig0_arcache,
  m_axi_mig0_arprot,
  m_axi_mig0_arqos,
  m_axi_mig0_arvalid,
  m_axi_mig0_arready,
  m_axi_mig0_rid,
  m_axi_mig0_rdata,
  m_axi_mig0_rresp,
  m_axi_mig0_rlast,
  m_axi_mig0_rvalid,
  m_axi_mig0_rready,
  m_axi_mig1_awid,
  m_axi_mig1_awaddr,
  m_axi_mig1_awlen,
  m_axi_mig1_awsize,
  m_axi_mig1_awburst,
  m_axi_mig1_awlock,
  m_axi_mig1_awcache,
  m_axi_mig1_awprot,
  m_axi_mig1_awqos,
  m_axi_mig1_awvalid,
  m_axi_mig1_awready,
  m_axi_mig1_wdata,
  m_axi_mig1_wstrb,
  m_axi_mig1_wlast,
  m_axi_mig1_wvalid,
  m_axi_mig1_wready,
  m_axi_mig1_bid,
  m_axi_mig1_bresp,
  m_axi_mig1_bvalid,
  m_axi_mig1_bready,
  m_axi_mig1_arid,
  m_axi_mig1_araddr,
  m_axi_mig1_arlen,
  m_axi_mig1_arsize,
  m_axi_mig1_arburst,
  m_axi_mig1_arlock,
  m_axi_mig1_arcache,
  m_axi_mig1_arprot,
  m_axi_mig1_arqos,
  m_axi_mig1_arvalid,
  m_axi_mig1_arready,
  m_axi_mig1_rid,
  m_axi_mig1_rdata,
  m_axi_mig1_rresp,
  m_axi_mig1_rlast,
  m_axi_mig1_rvalid,
  m_axi_mig1_rready,
  m_axi_hp0_awid,
  m_axi_hp0_awaddr,
  m_axi_hp0_awlen,
  m_axi_hp0_awsize,
  m_axi_hp0_awburst,
  m_axi_hp0_awlock,
  m_axi_hp0_awcache,
  m_axi_hp0_awprot,
  m_axi_hp0_awqos,
  m_axi_hp0_awvalid,
  m_axi_hp0_awready,
  m_axi_hp0_wdata,
  m_axi_hp0_wstrb,
  m_axi_hp0_wlast,
  m_axi_hp0_wvalid,
  m_axi_hp0_wready,
  m_axi_hp0_bid,
  m_axi_hp0_bresp,
  m_axi_hp0_bvalid,
  m_axi_hp0_bready,
  m_axi_hp0_arid,
  m_axi_hp0_araddr,
  m_axi_hp0_arlen,
  m_axi_hp0_arsize,
  m_axi_hp0_arburst,
  m_axi_hp0_arlock,
  m_axi_hp0_arcache,
  m_axi_hp0_arprot,
  m_axi_hp0_arqos,
  m_axi_hp0_arvalid,
  m_axi_hp0_arready,
  m_axi_hp0_rid,
  m_axi_hp0_rdata,
  m_axi_hp0_rresp,
  m_axi_hp0_rlast,
  m_axi_hp0_rvalid,
  m_axi_hp0_rready,
  m_axi_hp1_awid,
  m_axi_hp1_awaddr,
  m_axi_hp1_awlen,
  m_axi_hp1_awsize,
  m_axi_hp1_awburst,
  m_axi_hp1_awlock,
  m_axi_hp1_awcache,
  m_axi_hp1_awprot,
  m_axi_hp1_awqos,
  m_axi_hp1_awvalid,
  m_axi_hp1_awready,
  m_axi_hp1_wdata,
  m_axi_hp1_wstrb,
  m_axi_hp1_wlast,
  m_axi_hp1_wvalid,
  m_axi_hp1_wready,
  m_axi_hp1_bid,
  m_axi_hp1_bresp,
  m_axi_hp1_bvalid,
  m_axi_hp1_bready,
  m_axi_hp1_arid,
  m_axi_hp1_araddr,
  m_axi_hp1_arlen,
  m_axi_hp1_arsize,
  m_axi_hp1_arburst,
  m_axi_hp1_arlock,
  m_axi_hp1_arcache,
  m_axi_hp1_arprot,
  m_axi_hp1_arqos,
  m_axi_hp1_arvalid,
  m_axi_hp1_arready,
  m_axi_hp1_rid,
  m_axi_hp1_rdata,
  m_axi_hp1_rresp,
  m_axi_hp1_rlast,
  m_axi_hp1_rvalid,
  m_axi_hp1_rready,
  m_axi_hp2_awid,
  m_axi_hp2_awaddr,
  m_axi_hp2_awlen,
  m_axi_hp2_awsize,
  m_axi_hp2_awburst,
  m_axi_hp2_awlock,
  m_axi_hp2_awcache,
  m_axi_hp2_awprot,
  m_axi_hp2_awqos,
  m_axi_hp2_awvalid,
  m_axi_hp2_awready,
  m_axi_hp2_wdata,
  m_axi_hp2_wstrb,
  m_axi_hp2_wlast,
  m_axi_hp2_wvalid,
  m_axi_hp2_wready,
  m_axi_hp2_bid,
  m_axi_hp2_bresp,
  m_axi_hp2_bvalid,
  m_axi_hp2_bready,
  m_axi_hp2_arid,
  m_axi_hp2_araddr,
  m_axi_hp2_arlen,
  m_axi_hp2_arsize,
  m_axi_hp2_arburst,
  m_axi_hp2_arlock,
  m_axi_hp2_arcache,
  m_axi_hp2_arprot,
  m_axi_hp2_arqos,
  m_axi_hp2_arvalid,
  m_axi_hp2_arready,
  m_axi_hp2_rid,
  m_axi_hp2_rdata,
  m_axi_hp2_rresp,
  m_axi_hp2_rlast,
  m_axi_hp2_rvalid,
  m_axi_hp2_rready,
  m_axi_hp3_awid,
  m_axi_hp3_awaddr,
  m_axi_hp3_awlen,
  m_axi_hp3_awsize,
  m_axi_hp3_awburst,
  m_axi_hp3_awlock,
  m_axi_hp3_awcache,
  m_axi_hp3_awprot,
  m_axi_hp3_awqos,
  m_axi_hp3_awvalid,
  m_axi_hp3_awready,
  m_axi_hp3_wdata,
  m_axi_hp3_wstrb,
  m_axi_hp3_wlast,
  m_axi_hp3_wvalid,
  m_axi_hp3_wready,
  m_axi_hp3_bid,
  m_axi_hp3_bresp,
  m_axi_hp3_bvalid,
  m_axi_hp3_bready,
  m_axi_hp3_arid,
  m_axi_hp3_araddr,
  m_axi_hp3_arlen,
  m_axi_hp3_arsize,
  m_axi_hp3_arburst,
  m_axi_hp3_arlock,
  m_axi_hp3_arcache,
  m_axi_hp3_arprot,
  m_axi_hp3_arqos,
  m_axi_hp3_arvalid,
  m_axi_hp3_arready,
  m_axi_hp3_rid,
  m_axi_hp3_rdata,
  m_axi_hp3_rresp,
  m_axi_hp3_rlast,
  m_axi_hp3_rvalid,
  m_axi_hp3_rready
);

(* X_INTERFACE_INFO = "xilinx.com:signal:clock:1.0 i_clk_hp CLK" *)
(* X_INTERFACE_MODE = "slave" *)
(* X_INTERFACE_PARAMETER = "XIL_INTERFACENAME i_clk_hp, ASSOCIATED_BUSIF s_axi_ctrl:m_axi_hp0:m_axi_hp1:m_axi_hp2:m_axi_hp3, ASSOCIATED_RESET i_rst_hp_n, FREQ_HZ 225000000, FREQ_TOLERANCE_HZ 0, PHASE 0.0, CLK_DOMAIN system_clk_wiz_hp_0_clk_hp, INSERT_VIP 0" *)
input wire i_clk_hp;
(* X_INTERFACE_INFO = "xilinx.com:signal:clock:1.0 i_clk_mig0 CLK" *)
(* X_INTERFACE_MODE = "slave" *)
(* X_INTERFACE_PARAMETER = "XIL_INTERFACENAME i_clk_mig0, ASSOCIATED_BUSIF m_axi_mig0, ASSOCIATED_RESET i_rst_mig0_n, FREQ_HZ 300000000, FREQ_TOLERANCE_HZ 0, PHASE 0.00, CLK_DOMAIN system_ddr4_0_0_c0_ddr4_ui_clk, INSERT_VIP 0" *)
input wire i_clk_mig0;
(* X_INTERFACE_INFO = "xilinx.com:signal:clock:1.0 i_clk_mig1 CLK" *)
(* X_INTERFACE_MODE = "slave" *)
(* X_INTERFACE_PARAMETER = "XIL_INTERFACENAME i_clk_mig1, ASSOCIATED_BUSIF m_axi_mig1, ASSOCIATED_RESET i_rst_mig1_n, FREQ_HZ 300000000, FREQ_TOLERANCE_HZ 0, PHASE 0.00, CLK_DOMAIN system_ddr4_1_0_c0_ddr4_ui_clk, INSERT_VIP 0" *)
input wire i_clk_mig1;
(* X_INTERFACE_INFO = "xilinx.com:signal:clock:1.0 i_clk_100m CLK" *)
(* X_INTERFACE_MODE = "slave" *)
(* X_INTERFACE_PARAMETER = "XIL_INTERFACENAME i_clk_100m, ASSOCIATED_RESET i_rst_100m_n, FREQ_HZ 100000000, FREQ_TOLERANCE_HZ 0, PHASE 0.0, CLK_DOMAIN system_zynq_ultra_ps_e_0_0_pl_clk0, INSERT_VIP 0" *)
input wire i_clk_100m;
(* X_INTERFACE_INFO = "xilinx.com:signal:reset:1.0 i_rst_hp_n RST" *)
(* X_INTERFACE_MODE = "slave" *)
(* X_INTERFACE_PARAMETER = "XIL_INTERFACENAME i_rst_hp_n, POLARITY ACTIVE_LOW, INSERT_VIP 0" *)
input wire i_rst_hp_n;
(* X_INTERFACE_INFO = "xilinx.com:signal:reset:1.0 i_rst_mig0_n RST" *)
(* X_INTERFACE_MODE = "slave" *)
(* X_INTERFACE_PARAMETER = "XIL_INTERFACENAME i_rst_mig0_n, POLARITY ACTIVE_LOW, INSERT_VIP 0" *)
input wire i_rst_mig0_n;
(* X_INTERFACE_INFO = "xilinx.com:signal:reset:1.0 i_rst_mig1_n RST" *)
(* X_INTERFACE_MODE = "slave" *)
(* X_INTERFACE_PARAMETER = "XIL_INTERFACENAME i_rst_mig1_n, POLARITY ACTIVE_LOW, INSERT_VIP 0" *)
input wire i_rst_mig1_n;
(* X_INTERFACE_INFO = "xilinx.com:signal:reset:1.0 i_rst_100m_n RST" *)
(* X_INTERFACE_MODE = "slave" *)
(* X_INTERFACE_PARAMETER = "XIL_INTERFACENAME i_rst_100m_n, POLARITY ACTIVE_LOW, INSERT_VIP 0" *)
input wire i_rst_100m_n;
(* X_INTERFACE_INFO = "xilinx.com:signal:interrupt:1.0 o_irq_q INTERRUPT" *)
(* X_INTERFACE_MODE = "master" *)
(* X_INTERFACE_PARAMETER = "XIL_INTERFACENAME o_irq_q, SENSITIVITY LEVEL_HIGH, PortWidth 1" *)
output wire o_irq_q;
(* X_INTERFACE_INFO = "xilinx.com:interface:aximm:1.0 s_axi_ctrl AWADDR" *)
(* X_INTERFACE_MODE = "slave" *)
(* X_INTERFACE_PARAMETER = "XIL_INTERFACENAME s_axi_ctrl, DATA_WIDTH 32, PROTOCOL AXI4LITE, FREQ_HZ 225000000, ID_WIDTH 0, ADDR_WIDTH 16, AWUSER_WIDTH 0, ARUSER_WIDTH 0, WUSER_WIDTH 0, RUSER_WIDTH 0, BUSER_WIDTH 0, READ_WRITE_MODE READ_WRITE, HAS_BURST 0, HAS_LOCK 0, HAS_PROT 1, HAS_CACHE 0, HAS_QOS 0, HAS_REGION 0, HAS_WSTRB 1, HAS_BRESP 1, HAS_RRESP 1, SUPPORTS_NARROW_BURST 0, NUM_READ_OUTSTANDING 1, NUM_WRITE_OUTSTANDING 1, MAX_BURST_LENGTH 1, PHASE 0.0, CLK_DOMAIN system_clk_wiz_hp_0_clk_hp, NUM_READ_THREADS 1, NUM_WRI\
TE_THREADS 1, RUSER_BITS_PER_BYTE 0, WUSER_BITS_PER_BYTE 0, INSERT_VIP 0" *)
input wire [15 : 0] s_axi_ctrl_awaddr;
(* X_INTERFACE_INFO = "xilinx.com:interface:aximm:1.0 s_axi_ctrl AWPROT" *)
input wire [2 : 0] s_axi_ctrl_awprot;
(* X_INTERFACE_INFO = "xilinx.com:interface:aximm:1.0 s_axi_ctrl AWVALID" *)
input wire s_axi_ctrl_awvalid;
(* X_INTERFACE_INFO = "xilinx.com:interface:aximm:1.0 s_axi_ctrl AWREADY" *)
output wire s_axi_ctrl_awready;
(* X_INTERFACE_INFO = "xilinx.com:interface:aximm:1.0 s_axi_ctrl WDATA" *)
input wire [31 : 0] s_axi_ctrl_wdata;
(* X_INTERFACE_INFO = "xilinx.com:interface:aximm:1.0 s_axi_ctrl WSTRB" *)
input wire [3 : 0] s_axi_ctrl_wstrb;
(* X_INTERFACE_INFO = "xilinx.com:interface:aximm:1.0 s_axi_ctrl WVALID" *)
input wire s_axi_ctrl_wvalid;
(* X_INTERFACE_INFO = "xilinx.com:interface:aximm:1.0 s_axi_ctrl WREADY" *)
output wire s_axi_ctrl_wready;
(* X_INTERFACE_INFO = "xilinx.com:interface:aximm:1.0 s_axi_ctrl BRESP" *)
output wire [1 : 0] s_axi_ctrl_bresp;
(* X_INTERFACE_INFO = "xilinx.com:interface:aximm:1.0 s_axi_ctrl BVALID" *)
output wire s_axi_ctrl_bvalid;
(* X_INTERFACE_INFO = "xilinx.com:interface:aximm:1.0 s_axi_ctrl BREADY" *)
input wire s_axi_ctrl_bready;
(* X_INTERFACE_INFO = "xilinx.com:interface:aximm:1.0 s_axi_ctrl ARADDR" *)
input wire [15 : 0] s_axi_ctrl_araddr;
(* X_INTERFACE_INFO = "xilinx.com:interface:aximm:1.0 s_axi_ctrl ARPROT" *)
input wire [2 : 0] s_axi_ctrl_arprot;
(* X_INTERFACE_INFO = "xilinx.com:interface:aximm:1.0 s_axi_ctrl ARVALID" *)
input wire s_axi_ctrl_arvalid;
(* X_INTERFACE_INFO = "xilinx.com:interface:aximm:1.0 s_axi_ctrl ARREADY" *)
output wire s_axi_ctrl_arready;
(* X_INTERFACE_INFO = "xilinx.com:interface:aximm:1.0 s_axi_ctrl RDATA" *)
output wire [31 : 0] s_axi_ctrl_rdata;
(* X_INTERFACE_INFO = "xilinx.com:interface:aximm:1.0 s_axi_ctrl RRESP" *)
output wire [1 : 0] s_axi_ctrl_rresp;
(* X_INTERFACE_INFO = "xilinx.com:interface:aximm:1.0 s_axi_ctrl RVALID" *)
output wire s_axi_ctrl_rvalid;
(* X_INTERFACE_INFO = "xilinx.com:interface:aximm:1.0 s_axi_ctrl RREADY" *)
input wire s_axi_ctrl_rready;
(* X_INTERFACE_INFO = "xilinx.com:interface:aximm:1.0 m_axi_mig0 AWID" *)
(* X_INTERFACE_MODE = "master" *)
(* X_INTERFACE_PARAMETER = "XIL_INTERFACENAME m_axi_mig0, DATA_WIDTH 512, PROTOCOL AXI4, FREQ_HZ 300000000, ID_WIDTH 4, ADDR_WIDTH 33, AWUSER_WIDTH 0, ARUSER_WIDTH 0, WUSER_WIDTH 0, RUSER_WIDTH 0, BUSER_WIDTH 0, READ_WRITE_MODE READ_WRITE, HAS_BURST 1, HAS_LOCK 1, HAS_PROT 1, HAS_CACHE 1, HAS_QOS 1, HAS_REGION 0, HAS_WSTRB 1, HAS_BRESP 1, HAS_RRESP 1, SUPPORTS_NARROW_BURST 1, NUM_READ_OUTSTANDING 2, NUM_WRITE_OUTSTANDING 2, MAX_BURST_LENGTH 256, PHASE 0.00, CLK_DOMAIN system_ddr4_0_0_c0_ddr4_ui_clk, NUM_READ_THREADS 1, NUM\
_WRITE_THREADS 1, RUSER_BITS_PER_BYTE 0, WUSER_BITS_PER_BYTE 0, INSERT_VIP 0" *)
output wire [3 : 0] m_axi_mig0_awid;
(* X_INTERFACE_INFO = "xilinx.com:interface:aximm:1.0 m_axi_mig0 AWADDR" *)
output wire [32 : 0] m_axi_mig0_awaddr;
(* X_INTERFACE_INFO = "xilinx.com:interface:aximm:1.0 m_axi_mig0 AWLEN" *)
output wire [7 : 0] m_axi_mig0_awlen;
(* X_INTERFACE_INFO = "xilinx.com:interface:aximm:1.0 m_axi_mig0 AWSIZE" *)
output wire [2 : 0] m_axi_mig0_awsize;
(* X_INTERFACE_INFO = "xilinx.com:interface:aximm:1.0 m_axi_mig0 AWBURST" *)
output wire [1 : 0] m_axi_mig0_awburst;
(* X_INTERFACE_INFO = "xilinx.com:interface:aximm:1.0 m_axi_mig0 AWLOCK" *)
output wire m_axi_mig0_awlock;
(* X_INTERFACE_INFO = "xilinx.com:interface:aximm:1.0 m_axi_mig0 AWCACHE" *)
output wire [3 : 0] m_axi_mig0_awcache;
(* X_INTERFACE_INFO = "xilinx.com:interface:aximm:1.0 m_axi_mig0 AWPROT" *)
output wire [2 : 0] m_axi_mig0_awprot;
(* X_INTERFACE_INFO = "xilinx.com:interface:aximm:1.0 m_axi_mig0 AWQOS" *)
output wire [3 : 0] m_axi_mig0_awqos;
(* X_INTERFACE_INFO = "xilinx.com:interface:aximm:1.0 m_axi_mig0 AWVALID" *)
output wire m_axi_mig0_awvalid;
(* X_INTERFACE_INFO = "xilinx.com:interface:aximm:1.0 m_axi_mig0 AWREADY" *)
input wire m_axi_mig0_awready;
(* X_INTERFACE_INFO = "xilinx.com:interface:aximm:1.0 m_axi_mig0 WDATA" *)
output wire [511 : 0] m_axi_mig0_wdata;
(* X_INTERFACE_INFO = "xilinx.com:interface:aximm:1.0 m_axi_mig0 WSTRB" *)
output wire [63 : 0] m_axi_mig0_wstrb;
(* X_INTERFACE_INFO = "xilinx.com:interface:aximm:1.0 m_axi_mig0 WLAST" *)
output wire m_axi_mig0_wlast;
(* X_INTERFACE_INFO = "xilinx.com:interface:aximm:1.0 m_axi_mig0 WVALID" *)
output wire m_axi_mig0_wvalid;
(* X_INTERFACE_INFO = "xilinx.com:interface:aximm:1.0 m_axi_mig0 WREADY" *)
input wire m_axi_mig0_wready;
(* X_INTERFACE_INFO = "xilinx.com:interface:aximm:1.0 m_axi_mig0 BID" *)
input wire [3 : 0] m_axi_mig0_bid;
(* X_INTERFACE_INFO = "xilinx.com:interface:aximm:1.0 m_axi_mig0 BRESP" *)
input wire [1 : 0] m_axi_mig0_bresp;
(* X_INTERFACE_INFO = "xilinx.com:interface:aximm:1.0 m_axi_mig0 BVALID" *)
input wire m_axi_mig0_bvalid;
(* X_INTERFACE_INFO = "xilinx.com:interface:aximm:1.0 m_axi_mig0 BREADY" *)
output wire m_axi_mig0_bready;
(* X_INTERFACE_INFO = "xilinx.com:interface:aximm:1.0 m_axi_mig0 ARID" *)
output wire [3 : 0] m_axi_mig0_arid;
(* X_INTERFACE_INFO = "xilinx.com:interface:aximm:1.0 m_axi_mig0 ARADDR" *)
output wire [32 : 0] m_axi_mig0_araddr;
(* X_INTERFACE_INFO = "xilinx.com:interface:aximm:1.0 m_axi_mig0 ARLEN" *)
output wire [7 : 0] m_axi_mig0_arlen;
(* X_INTERFACE_INFO = "xilinx.com:interface:aximm:1.0 m_axi_mig0 ARSIZE" *)
output wire [2 : 0] m_axi_mig0_arsize;
(* X_INTERFACE_INFO = "xilinx.com:interface:aximm:1.0 m_axi_mig0 ARBURST" *)
output wire [1 : 0] m_axi_mig0_arburst;
(* X_INTERFACE_INFO = "xilinx.com:interface:aximm:1.0 m_axi_mig0 ARLOCK" *)
output wire m_axi_mig0_arlock;
(* X_INTERFACE_INFO = "xilinx.com:interface:aximm:1.0 m_axi_mig0 ARCACHE" *)
output wire [3 : 0] m_axi_mig0_arcache;
(* X_INTERFACE_INFO = "xilinx.com:interface:aximm:1.0 m_axi_mig0 ARPROT" *)
output wire [2 : 0] m_axi_mig0_arprot;
(* X_INTERFACE_INFO = "xilinx.com:interface:aximm:1.0 m_axi_mig0 ARQOS" *)
output wire [3 : 0] m_axi_mig0_arqos;
(* X_INTERFACE_INFO = "xilinx.com:interface:aximm:1.0 m_axi_mig0 ARVALID" *)
output wire m_axi_mig0_arvalid;
(* X_INTERFACE_INFO = "xilinx.com:interface:aximm:1.0 m_axi_mig0 ARREADY" *)
input wire m_axi_mig0_arready;
(* X_INTERFACE_INFO = "xilinx.com:interface:aximm:1.0 m_axi_mig0 RID" *)
input wire [3 : 0] m_axi_mig0_rid;
(* X_INTERFACE_INFO = "xilinx.com:interface:aximm:1.0 m_axi_mig0 RDATA" *)
input wire [511 : 0] m_axi_mig0_rdata;
(* X_INTERFACE_INFO = "xilinx.com:interface:aximm:1.0 m_axi_mig0 RRESP" *)
input wire [1 : 0] m_axi_mig0_rresp;
(* X_INTERFACE_INFO = "xilinx.com:interface:aximm:1.0 m_axi_mig0 RLAST" *)
input wire m_axi_mig0_rlast;
(* X_INTERFACE_INFO = "xilinx.com:interface:aximm:1.0 m_axi_mig0 RVALID" *)
input wire m_axi_mig0_rvalid;
(* X_INTERFACE_INFO = "xilinx.com:interface:aximm:1.0 m_axi_mig0 RREADY" *)
output wire m_axi_mig0_rready;
(* X_INTERFACE_INFO = "xilinx.com:interface:aximm:1.0 m_axi_mig1 AWID" *)
(* X_INTERFACE_MODE = "master" *)
(* X_INTERFACE_PARAMETER = "XIL_INTERFACENAME m_axi_mig1, DATA_WIDTH 512, PROTOCOL AXI4, FREQ_HZ 300000000, ID_WIDTH 4, ADDR_WIDTH 33, AWUSER_WIDTH 0, ARUSER_WIDTH 0, WUSER_WIDTH 0, RUSER_WIDTH 0, BUSER_WIDTH 0, READ_WRITE_MODE READ_WRITE, HAS_BURST 1, HAS_LOCK 1, HAS_PROT 1, HAS_CACHE 1, HAS_QOS 1, HAS_REGION 0, HAS_WSTRB 1, HAS_BRESP 1, HAS_RRESP 1, SUPPORTS_NARROW_BURST 1, NUM_READ_OUTSTANDING 2, NUM_WRITE_OUTSTANDING 2, MAX_BURST_LENGTH 256, PHASE 0.00, CLK_DOMAIN system_ddr4_1_0_c0_ddr4_ui_clk, NUM_READ_THREADS 1, NUM\
_WRITE_THREADS 1, RUSER_BITS_PER_BYTE 0, WUSER_BITS_PER_BYTE 0, INSERT_VIP 0" *)
output wire [3 : 0] m_axi_mig1_awid;
(* X_INTERFACE_INFO = "xilinx.com:interface:aximm:1.0 m_axi_mig1 AWADDR" *)
output wire [32 : 0] m_axi_mig1_awaddr;
(* X_INTERFACE_INFO = "xilinx.com:interface:aximm:1.0 m_axi_mig1 AWLEN" *)
output wire [7 : 0] m_axi_mig1_awlen;
(* X_INTERFACE_INFO = "xilinx.com:interface:aximm:1.0 m_axi_mig1 AWSIZE" *)
output wire [2 : 0] m_axi_mig1_awsize;
(* X_INTERFACE_INFO = "xilinx.com:interface:aximm:1.0 m_axi_mig1 AWBURST" *)
output wire [1 : 0] m_axi_mig1_awburst;
(* X_INTERFACE_INFO = "xilinx.com:interface:aximm:1.0 m_axi_mig1 AWLOCK" *)
output wire m_axi_mig1_awlock;
(* X_INTERFACE_INFO = "xilinx.com:interface:aximm:1.0 m_axi_mig1 AWCACHE" *)
output wire [3 : 0] m_axi_mig1_awcache;
(* X_INTERFACE_INFO = "xilinx.com:interface:aximm:1.0 m_axi_mig1 AWPROT" *)
output wire [2 : 0] m_axi_mig1_awprot;
(* X_INTERFACE_INFO = "xilinx.com:interface:aximm:1.0 m_axi_mig1 AWQOS" *)
output wire [3 : 0] m_axi_mig1_awqos;
(* X_INTERFACE_INFO = "xilinx.com:interface:aximm:1.0 m_axi_mig1 AWVALID" *)
output wire m_axi_mig1_awvalid;
(* X_INTERFACE_INFO = "xilinx.com:interface:aximm:1.0 m_axi_mig1 AWREADY" *)
input wire m_axi_mig1_awready;
(* X_INTERFACE_INFO = "xilinx.com:interface:aximm:1.0 m_axi_mig1 WDATA" *)
output wire [511 : 0] m_axi_mig1_wdata;
(* X_INTERFACE_INFO = "xilinx.com:interface:aximm:1.0 m_axi_mig1 WSTRB" *)
output wire [63 : 0] m_axi_mig1_wstrb;
(* X_INTERFACE_INFO = "xilinx.com:interface:aximm:1.0 m_axi_mig1 WLAST" *)
output wire m_axi_mig1_wlast;
(* X_INTERFACE_INFO = "xilinx.com:interface:aximm:1.0 m_axi_mig1 WVALID" *)
output wire m_axi_mig1_wvalid;
(* X_INTERFACE_INFO = "xilinx.com:interface:aximm:1.0 m_axi_mig1 WREADY" *)
input wire m_axi_mig1_wready;
(* X_INTERFACE_INFO = "xilinx.com:interface:aximm:1.0 m_axi_mig1 BID" *)
input wire [3 : 0] m_axi_mig1_bid;
(* X_INTERFACE_INFO = "xilinx.com:interface:aximm:1.0 m_axi_mig1 BRESP" *)
input wire [1 : 0] m_axi_mig1_bresp;
(* X_INTERFACE_INFO = "xilinx.com:interface:aximm:1.0 m_axi_mig1 BVALID" *)
input wire m_axi_mig1_bvalid;
(* X_INTERFACE_INFO = "xilinx.com:interface:aximm:1.0 m_axi_mig1 BREADY" *)
output wire m_axi_mig1_bready;
(* X_INTERFACE_INFO = "xilinx.com:interface:aximm:1.0 m_axi_mig1 ARID" *)
output wire [3 : 0] m_axi_mig1_arid;
(* X_INTERFACE_INFO = "xilinx.com:interface:aximm:1.0 m_axi_mig1 ARADDR" *)
output wire [32 : 0] m_axi_mig1_araddr;
(* X_INTERFACE_INFO = "xilinx.com:interface:aximm:1.0 m_axi_mig1 ARLEN" *)
output wire [7 : 0] m_axi_mig1_arlen;
(* X_INTERFACE_INFO = "xilinx.com:interface:aximm:1.0 m_axi_mig1 ARSIZE" *)
output wire [2 : 0] m_axi_mig1_arsize;
(* X_INTERFACE_INFO = "xilinx.com:interface:aximm:1.0 m_axi_mig1 ARBURST" *)
output wire [1 : 0] m_axi_mig1_arburst;
(* X_INTERFACE_INFO = "xilinx.com:interface:aximm:1.0 m_axi_mig1 ARLOCK" *)
output wire m_axi_mig1_arlock;
(* X_INTERFACE_INFO = "xilinx.com:interface:aximm:1.0 m_axi_mig1 ARCACHE" *)
output wire [3 : 0] m_axi_mig1_arcache;
(* X_INTERFACE_INFO = "xilinx.com:interface:aximm:1.0 m_axi_mig1 ARPROT" *)
output wire [2 : 0] m_axi_mig1_arprot;
(* X_INTERFACE_INFO = "xilinx.com:interface:aximm:1.0 m_axi_mig1 ARQOS" *)
output wire [3 : 0] m_axi_mig1_arqos;
(* X_INTERFACE_INFO = "xilinx.com:interface:aximm:1.0 m_axi_mig1 ARVALID" *)
output wire m_axi_mig1_arvalid;
(* X_INTERFACE_INFO = "xilinx.com:interface:aximm:1.0 m_axi_mig1 ARREADY" *)
input wire m_axi_mig1_arready;
(* X_INTERFACE_INFO = "xilinx.com:interface:aximm:1.0 m_axi_mig1 RID" *)
input wire [3 : 0] m_axi_mig1_rid;
(* X_INTERFACE_INFO = "xilinx.com:interface:aximm:1.0 m_axi_mig1 RDATA" *)
input wire [511 : 0] m_axi_mig1_rdata;
(* X_INTERFACE_INFO = "xilinx.com:interface:aximm:1.0 m_axi_mig1 RRESP" *)
input wire [1 : 0] m_axi_mig1_rresp;
(* X_INTERFACE_INFO = "xilinx.com:interface:aximm:1.0 m_axi_mig1 RLAST" *)
input wire m_axi_mig1_rlast;
(* X_INTERFACE_INFO = "xilinx.com:interface:aximm:1.0 m_axi_mig1 RVALID" *)
input wire m_axi_mig1_rvalid;
(* X_INTERFACE_INFO = "xilinx.com:interface:aximm:1.0 m_axi_mig1 RREADY" *)
output wire m_axi_mig1_rready;
(* X_INTERFACE_INFO = "xilinx.com:interface:aximm:1.0 m_axi_hp0 AWID" *)
(* X_INTERFACE_MODE = "master" *)
(* X_INTERFACE_PARAMETER = "XIL_INTERFACENAME m_axi_hp0, DATA_WIDTH 128, PROTOCOL AXI4, FREQ_HZ 225000000, ID_WIDTH 6, ADDR_WIDTH 40, AWUSER_WIDTH 0, ARUSER_WIDTH 0, WUSER_WIDTH 0, RUSER_WIDTH 0, BUSER_WIDTH 0, READ_WRITE_MODE READ_WRITE, HAS_BURST 1, HAS_LOCK 1, HAS_PROT 1, HAS_CACHE 1, HAS_QOS 1, HAS_REGION 0, HAS_WSTRB 1, HAS_BRESP 1, HAS_RRESP 1, SUPPORTS_NARROW_BURST 1, NUM_READ_OUTSTANDING 2, NUM_WRITE_OUTSTANDING 2, MAX_BURST_LENGTH 256, PHASE 0.0, CLK_DOMAIN system_clk_wiz_hp_0_clk_hp, NUM_READ_THREADS 1, NUM_WRITE\
_THREADS 1, RUSER_BITS_PER_BYTE 0, WUSER_BITS_PER_BYTE 0, INSERT_VIP 0" *)
output wire [5 : 0] m_axi_hp0_awid;
(* X_INTERFACE_INFO = "xilinx.com:interface:aximm:1.0 m_axi_hp0 AWADDR" *)
output wire [39 : 0] m_axi_hp0_awaddr;
(* X_INTERFACE_INFO = "xilinx.com:interface:aximm:1.0 m_axi_hp0 AWLEN" *)
output wire [7 : 0] m_axi_hp0_awlen;
(* X_INTERFACE_INFO = "xilinx.com:interface:aximm:1.0 m_axi_hp0 AWSIZE" *)
output wire [2 : 0] m_axi_hp0_awsize;
(* X_INTERFACE_INFO = "xilinx.com:interface:aximm:1.0 m_axi_hp0 AWBURST" *)
output wire [1 : 0] m_axi_hp0_awburst;
(* X_INTERFACE_INFO = "xilinx.com:interface:aximm:1.0 m_axi_hp0 AWLOCK" *)
output wire m_axi_hp0_awlock;
(* X_INTERFACE_INFO = "xilinx.com:interface:aximm:1.0 m_axi_hp0 AWCACHE" *)
output wire [3 : 0] m_axi_hp0_awcache;
(* X_INTERFACE_INFO = "xilinx.com:interface:aximm:1.0 m_axi_hp0 AWPROT" *)
output wire [2 : 0] m_axi_hp0_awprot;
(* X_INTERFACE_INFO = "xilinx.com:interface:aximm:1.0 m_axi_hp0 AWQOS" *)
output wire [3 : 0] m_axi_hp0_awqos;
(* X_INTERFACE_INFO = "xilinx.com:interface:aximm:1.0 m_axi_hp0 AWVALID" *)
output wire m_axi_hp0_awvalid;
(* X_INTERFACE_INFO = "xilinx.com:interface:aximm:1.0 m_axi_hp0 AWREADY" *)
input wire m_axi_hp0_awready;
(* X_INTERFACE_INFO = "xilinx.com:interface:aximm:1.0 m_axi_hp0 WDATA" *)
output wire [127 : 0] m_axi_hp0_wdata;
(* X_INTERFACE_INFO = "xilinx.com:interface:aximm:1.0 m_axi_hp0 WSTRB" *)
output wire [15 : 0] m_axi_hp0_wstrb;
(* X_INTERFACE_INFO = "xilinx.com:interface:aximm:1.0 m_axi_hp0 WLAST" *)
output wire m_axi_hp0_wlast;
(* X_INTERFACE_INFO = "xilinx.com:interface:aximm:1.0 m_axi_hp0 WVALID" *)
output wire m_axi_hp0_wvalid;
(* X_INTERFACE_INFO = "xilinx.com:interface:aximm:1.0 m_axi_hp0 WREADY" *)
input wire m_axi_hp0_wready;
(* X_INTERFACE_INFO = "xilinx.com:interface:aximm:1.0 m_axi_hp0 BID" *)
input wire [5 : 0] m_axi_hp0_bid;
(* X_INTERFACE_INFO = "xilinx.com:interface:aximm:1.0 m_axi_hp0 BRESP" *)
input wire [1 : 0] m_axi_hp0_bresp;
(* X_INTERFACE_INFO = "xilinx.com:interface:aximm:1.0 m_axi_hp0 BVALID" *)
input wire m_axi_hp0_bvalid;
(* X_INTERFACE_INFO = "xilinx.com:interface:aximm:1.0 m_axi_hp0 BREADY" *)
output wire m_axi_hp0_bready;
(* X_INTERFACE_INFO = "xilinx.com:interface:aximm:1.0 m_axi_hp0 ARID" *)
output wire [5 : 0] m_axi_hp0_arid;
(* X_INTERFACE_INFO = "xilinx.com:interface:aximm:1.0 m_axi_hp0 ARADDR" *)
output wire [39 : 0] m_axi_hp0_araddr;
(* X_INTERFACE_INFO = "xilinx.com:interface:aximm:1.0 m_axi_hp0 ARLEN" *)
output wire [7 : 0] m_axi_hp0_arlen;
(* X_INTERFACE_INFO = "xilinx.com:interface:aximm:1.0 m_axi_hp0 ARSIZE" *)
output wire [2 : 0] m_axi_hp0_arsize;
(* X_INTERFACE_INFO = "xilinx.com:interface:aximm:1.0 m_axi_hp0 ARBURST" *)
output wire [1 : 0] m_axi_hp0_arburst;
(* X_INTERFACE_INFO = "xilinx.com:interface:aximm:1.0 m_axi_hp0 ARLOCK" *)
output wire m_axi_hp0_arlock;
(* X_INTERFACE_INFO = "xilinx.com:interface:aximm:1.0 m_axi_hp0 ARCACHE" *)
output wire [3 : 0] m_axi_hp0_arcache;
(* X_INTERFACE_INFO = "xilinx.com:interface:aximm:1.0 m_axi_hp0 ARPROT" *)
output wire [2 : 0] m_axi_hp0_arprot;
(* X_INTERFACE_INFO = "xilinx.com:interface:aximm:1.0 m_axi_hp0 ARQOS" *)
output wire [3 : 0] m_axi_hp0_arqos;
(* X_INTERFACE_INFO = "xilinx.com:interface:aximm:1.0 m_axi_hp0 ARVALID" *)
output wire m_axi_hp0_arvalid;
(* X_INTERFACE_INFO = "xilinx.com:interface:aximm:1.0 m_axi_hp0 ARREADY" *)
input wire m_axi_hp0_arready;
(* X_INTERFACE_INFO = "xilinx.com:interface:aximm:1.0 m_axi_hp0 RID" *)
input wire [5 : 0] m_axi_hp0_rid;
(* X_INTERFACE_INFO = "xilinx.com:interface:aximm:1.0 m_axi_hp0 RDATA" *)
input wire [127 : 0] m_axi_hp0_rdata;
(* X_INTERFACE_INFO = "xilinx.com:interface:aximm:1.0 m_axi_hp0 RRESP" *)
input wire [1 : 0] m_axi_hp0_rresp;
(* X_INTERFACE_INFO = "xilinx.com:interface:aximm:1.0 m_axi_hp0 RLAST" *)
input wire m_axi_hp0_rlast;
(* X_INTERFACE_INFO = "xilinx.com:interface:aximm:1.0 m_axi_hp0 RVALID" *)
input wire m_axi_hp0_rvalid;
(* X_INTERFACE_INFO = "xilinx.com:interface:aximm:1.0 m_axi_hp0 RREADY" *)
output wire m_axi_hp0_rready;
(* X_INTERFACE_INFO = "xilinx.com:interface:aximm:1.0 m_axi_hp1 AWID" *)
(* X_INTERFACE_MODE = "master" *)
(* X_INTERFACE_PARAMETER = "XIL_INTERFACENAME m_axi_hp1, DATA_WIDTH 128, PROTOCOL AXI4, FREQ_HZ 225000000, ID_WIDTH 6, ADDR_WIDTH 40, AWUSER_WIDTH 0, ARUSER_WIDTH 0, WUSER_WIDTH 0, RUSER_WIDTH 0, BUSER_WIDTH 0, READ_WRITE_MODE READ_WRITE, HAS_BURST 1, HAS_LOCK 1, HAS_PROT 1, HAS_CACHE 1, HAS_QOS 1, HAS_REGION 0, HAS_WSTRB 1, HAS_BRESP 1, HAS_RRESP 1, SUPPORTS_NARROW_BURST 1, NUM_READ_OUTSTANDING 2, NUM_WRITE_OUTSTANDING 2, MAX_BURST_LENGTH 256, PHASE 0.0, CLK_DOMAIN system_clk_wiz_hp_0_clk_hp, NUM_READ_THREADS 1, NUM_WRITE\
_THREADS 1, RUSER_BITS_PER_BYTE 0, WUSER_BITS_PER_BYTE 0, INSERT_VIP 0" *)
output wire [5 : 0] m_axi_hp1_awid;
(* X_INTERFACE_INFO = "xilinx.com:interface:aximm:1.0 m_axi_hp1 AWADDR" *)
output wire [39 : 0] m_axi_hp1_awaddr;
(* X_INTERFACE_INFO = "xilinx.com:interface:aximm:1.0 m_axi_hp1 AWLEN" *)
output wire [7 : 0] m_axi_hp1_awlen;
(* X_INTERFACE_INFO = "xilinx.com:interface:aximm:1.0 m_axi_hp1 AWSIZE" *)
output wire [2 : 0] m_axi_hp1_awsize;
(* X_INTERFACE_INFO = "xilinx.com:interface:aximm:1.0 m_axi_hp1 AWBURST" *)
output wire [1 : 0] m_axi_hp1_awburst;
(* X_INTERFACE_INFO = "xilinx.com:interface:aximm:1.0 m_axi_hp1 AWLOCK" *)
output wire m_axi_hp1_awlock;
(* X_INTERFACE_INFO = "xilinx.com:interface:aximm:1.0 m_axi_hp1 AWCACHE" *)
output wire [3 : 0] m_axi_hp1_awcache;
(* X_INTERFACE_INFO = "xilinx.com:interface:aximm:1.0 m_axi_hp1 AWPROT" *)
output wire [2 : 0] m_axi_hp1_awprot;
(* X_INTERFACE_INFO = "xilinx.com:interface:aximm:1.0 m_axi_hp1 AWQOS" *)
output wire [3 : 0] m_axi_hp1_awqos;
(* X_INTERFACE_INFO = "xilinx.com:interface:aximm:1.0 m_axi_hp1 AWVALID" *)
output wire m_axi_hp1_awvalid;
(* X_INTERFACE_INFO = "xilinx.com:interface:aximm:1.0 m_axi_hp1 AWREADY" *)
input wire m_axi_hp1_awready;
(* X_INTERFACE_INFO = "xilinx.com:interface:aximm:1.0 m_axi_hp1 WDATA" *)
output wire [127 : 0] m_axi_hp1_wdata;
(* X_INTERFACE_INFO = "xilinx.com:interface:aximm:1.0 m_axi_hp1 WSTRB" *)
output wire [15 : 0] m_axi_hp1_wstrb;
(* X_INTERFACE_INFO = "xilinx.com:interface:aximm:1.0 m_axi_hp1 WLAST" *)
output wire m_axi_hp1_wlast;
(* X_INTERFACE_INFO = "xilinx.com:interface:aximm:1.0 m_axi_hp1 WVALID" *)
output wire m_axi_hp1_wvalid;
(* X_INTERFACE_INFO = "xilinx.com:interface:aximm:1.0 m_axi_hp1 WREADY" *)
input wire m_axi_hp1_wready;
(* X_INTERFACE_INFO = "xilinx.com:interface:aximm:1.0 m_axi_hp1 BID" *)
input wire [5 : 0] m_axi_hp1_bid;
(* X_INTERFACE_INFO = "xilinx.com:interface:aximm:1.0 m_axi_hp1 BRESP" *)
input wire [1 : 0] m_axi_hp1_bresp;
(* X_INTERFACE_INFO = "xilinx.com:interface:aximm:1.0 m_axi_hp1 BVALID" *)
input wire m_axi_hp1_bvalid;
(* X_INTERFACE_INFO = "xilinx.com:interface:aximm:1.0 m_axi_hp1 BREADY" *)
output wire m_axi_hp1_bready;
(* X_INTERFACE_INFO = "xilinx.com:interface:aximm:1.0 m_axi_hp1 ARID" *)
output wire [5 : 0] m_axi_hp1_arid;
(* X_INTERFACE_INFO = "xilinx.com:interface:aximm:1.0 m_axi_hp1 ARADDR" *)
output wire [39 : 0] m_axi_hp1_araddr;
(* X_INTERFACE_INFO = "xilinx.com:interface:aximm:1.0 m_axi_hp1 ARLEN" *)
output wire [7 : 0] m_axi_hp1_arlen;
(* X_INTERFACE_INFO = "xilinx.com:interface:aximm:1.0 m_axi_hp1 ARSIZE" *)
output wire [2 : 0] m_axi_hp1_arsize;
(* X_INTERFACE_INFO = "xilinx.com:interface:aximm:1.0 m_axi_hp1 ARBURST" *)
output wire [1 : 0] m_axi_hp1_arburst;
(* X_INTERFACE_INFO = "xilinx.com:interface:aximm:1.0 m_axi_hp1 ARLOCK" *)
output wire m_axi_hp1_arlock;
(* X_INTERFACE_INFO = "xilinx.com:interface:aximm:1.0 m_axi_hp1 ARCACHE" *)
output wire [3 : 0] m_axi_hp1_arcache;
(* X_INTERFACE_INFO = "xilinx.com:interface:aximm:1.0 m_axi_hp1 ARPROT" *)
output wire [2 : 0] m_axi_hp1_arprot;
(* X_INTERFACE_INFO = "xilinx.com:interface:aximm:1.0 m_axi_hp1 ARQOS" *)
output wire [3 : 0] m_axi_hp1_arqos;
(* X_INTERFACE_INFO = "xilinx.com:interface:aximm:1.0 m_axi_hp1 ARVALID" *)
output wire m_axi_hp1_arvalid;
(* X_INTERFACE_INFO = "xilinx.com:interface:aximm:1.0 m_axi_hp1 ARREADY" *)
input wire m_axi_hp1_arready;
(* X_INTERFACE_INFO = "xilinx.com:interface:aximm:1.0 m_axi_hp1 RID" *)
input wire [5 : 0] m_axi_hp1_rid;
(* X_INTERFACE_INFO = "xilinx.com:interface:aximm:1.0 m_axi_hp1 RDATA" *)
input wire [127 : 0] m_axi_hp1_rdata;
(* X_INTERFACE_INFO = "xilinx.com:interface:aximm:1.0 m_axi_hp1 RRESP" *)
input wire [1 : 0] m_axi_hp1_rresp;
(* X_INTERFACE_INFO = "xilinx.com:interface:aximm:1.0 m_axi_hp1 RLAST" *)
input wire m_axi_hp1_rlast;
(* X_INTERFACE_INFO = "xilinx.com:interface:aximm:1.0 m_axi_hp1 RVALID" *)
input wire m_axi_hp1_rvalid;
(* X_INTERFACE_INFO = "xilinx.com:interface:aximm:1.0 m_axi_hp1 RREADY" *)
output wire m_axi_hp1_rready;
(* X_INTERFACE_INFO = "xilinx.com:interface:aximm:1.0 m_axi_hp2 AWID" *)
(* X_INTERFACE_MODE = "master" *)
(* X_INTERFACE_PARAMETER = "XIL_INTERFACENAME m_axi_hp2, DATA_WIDTH 128, PROTOCOL AXI4, FREQ_HZ 225000000, ID_WIDTH 6, ADDR_WIDTH 40, AWUSER_WIDTH 0, ARUSER_WIDTH 0, WUSER_WIDTH 0, RUSER_WIDTH 0, BUSER_WIDTH 0, READ_WRITE_MODE READ_WRITE, HAS_BURST 1, HAS_LOCK 1, HAS_PROT 1, HAS_CACHE 1, HAS_QOS 1, HAS_REGION 0, HAS_WSTRB 1, HAS_BRESP 1, HAS_RRESP 1, SUPPORTS_NARROW_BURST 1, NUM_READ_OUTSTANDING 2, NUM_WRITE_OUTSTANDING 2, MAX_BURST_LENGTH 256, PHASE 0.0, CLK_DOMAIN system_clk_wiz_hp_0_clk_hp, NUM_READ_THREADS 1, NUM_WRITE\
_THREADS 1, RUSER_BITS_PER_BYTE 0, WUSER_BITS_PER_BYTE 0, INSERT_VIP 0" *)
output wire [5 : 0] m_axi_hp2_awid;
(* X_INTERFACE_INFO = "xilinx.com:interface:aximm:1.0 m_axi_hp2 AWADDR" *)
output wire [39 : 0] m_axi_hp2_awaddr;
(* X_INTERFACE_INFO = "xilinx.com:interface:aximm:1.0 m_axi_hp2 AWLEN" *)
output wire [7 : 0] m_axi_hp2_awlen;
(* X_INTERFACE_INFO = "xilinx.com:interface:aximm:1.0 m_axi_hp2 AWSIZE" *)
output wire [2 : 0] m_axi_hp2_awsize;
(* X_INTERFACE_INFO = "xilinx.com:interface:aximm:1.0 m_axi_hp2 AWBURST" *)
output wire [1 : 0] m_axi_hp2_awburst;
(* X_INTERFACE_INFO = "xilinx.com:interface:aximm:1.0 m_axi_hp2 AWLOCK" *)
output wire m_axi_hp2_awlock;
(* X_INTERFACE_INFO = "xilinx.com:interface:aximm:1.0 m_axi_hp2 AWCACHE" *)
output wire [3 : 0] m_axi_hp2_awcache;
(* X_INTERFACE_INFO = "xilinx.com:interface:aximm:1.0 m_axi_hp2 AWPROT" *)
output wire [2 : 0] m_axi_hp2_awprot;
(* X_INTERFACE_INFO = "xilinx.com:interface:aximm:1.0 m_axi_hp2 AWQOS" *)
output wire [3 : 0] m_axi_hp2_awqos;
(* X_INTERFACE_INFO = "xilinx.com:interface:aximm:1.0 m_axi_hp2 AWVALID" *)
output wire m_axi_hp2_awvalid;
(* X_INTERFACE_INFO = "xilinx.com:interface:aximm:1.0 m_axi_hp2 AWREADY" *)
input wire m_axi_hp2_awready;
(* X_INTERFACE_INFO = "xilinx.com:interface:aximm:1.0 m_axi_hp2 WDATA" *)
output wire [127 : 0] m_axi_hp2_wdata;
(* X_INTERFACE_INFO = "xilinx.com:interface:aximm:1.0 m_axi_hp2 WSTRB" *)
output wire [15 : 0] m_axi_hp2_wstrb;
(* X_INTERFACE_INFO = "xilinx.com:interface:aximm:1.0 m_axi_hp2 WLAST" *)
output wire m_axi_hp2_wlast;
(* X_INTERFACE_INFO = "xilinx.com:interface:aximm:1.0 m_axi_hp2 WVALID" *)
output wire m_axi_hp2_wvalid;
(* X_INTERFACE_INFO = "xilinx.com:interface:aximm:1.0 m_axi_hp2 WREADY" *)
input wire m_axi_hp2_wready;
(* X_INTERFACE_INFO = "xilinx.com:interface:aximm:1.0 m_axi_hp2 BID" *)
input wire [5 : 0] m_axi_hp2_bid;
(* X_INTERFACE_INFO = "xilinx.com:interface:aximm:1.0 m_axi_hp2 BRESP" *)
input wire [1 : 0] m_axi_hp2_bresp;
(* X_INTERFACE_INFO = "xilinx.com:interface:aximm:1.0 m_axi_hp2 BVALID" *)
input wire m_axi_hp2_bvalid;
(* X_INTERFACE_INFO = "xilinx.com:interface:aximm:1.0 m_axi_hp2 BREADY" *)
output wire m_axi_hp2_bready;
(* X_INTERFACE_INFO = "xilinx.com:interface:aximm:1.0 m_axi_hp2 ARID" *)
output wire [5 : 0] m_axi_hp2_arid;
(* X_INTERFACE_INFO = "xilinx.com:interface:aximm:1.0 m_axi_hp2 ARADDR" *)
output wire [39 : 0] m_axi_hp2_araddr;
(* X_INTERFACE_INFO = "xilinx.com:interface:aximm:1.0 m_axi_hp2 ARLEN" *)
output wire [7 : 0] m_axi_hp2_arlen;
(* X_INTERFACE_INFO = "xilinx.com:interface:aximm:1.0 m_axi_hp2 ARSIZE" *)
output wire [2 : 0] m_axi_hp2_arsize;
(* X_INTERFACE_INFO = "xilinx.com:interface:aximm:1.0 m_axi_hp2 ARBURST" *)
output wire [1 : 0] m_axi_hp2_arburst;
(* X_INTERFACE_INFO = "xilinx.com:interface:aximm:1.0 m_axi_hp2 ARLOCK" *)
output wire m_axi_hp2_arlock;
(* X_INTERFACE_INFO = "xilinx.com:interface:aximm:1.0 m_axi_hp2 ARCACHE" *)
output wire [3 : 0] m_axi_hp2_arcache;
(* X_INTERFACE_INFO = "xilinx.com:interface:aximm:1.0 m_axi_hp2 ARPROT" *)
output wire [2 : 0] m_axi_hp2_arprot;
(* X_INTERFACE_INFO = "xilinx.com:interface:aximm:1.0 m_axi_hp2 ARQOS" *)
output wire [3 : 0] m_axi_hp2_arqos;
(* X_INTERFACE_INFO = "xilinx.com:interface:aximm:1.0 m_axi_hp2 ARVALID" *)
output wire m_axi_hp2_arvalid;
(* X_INTERFACE_INFO = "xilinx.com:interface:aximm:1.0 m_axi_hp2 ARREADY" *)
input wire m_axi_hp2_arready;
(* X_INTERFACE_INFO = "xilinx.com:interface:aximm:1.0 m_axi_hp2 RID" *)
input wire [5 : 0] m_axi_hp2_rid;
(* X_INTERFACE_INFO = "xilinx.com:interface:aximm:1.0 m_axi_hp2 RDATA" *)
input wire [127 : 0] m_axi_hp2_rdata;
(* X_INTERFACE_INFO = "xilinx.com:interface:aximm:1.0 m_axi_hp2 RRESP" *)
input wire [1 : 0] m_axi_hp2_rresp;
(* X_INTERFACE_INFO = "xilinx.com:interface:aximm:1.0 m_axi_hp2 RLAST" *)
input wire m_axi_hp2_rlast;
(* X_INTERFACE_INFO = "xilinx.com:interface:aximm:1.0 m_axi_hp2 RVALID" *)
input wire m_axi_hp2_rvalid;
(* X_INTERFACE_INFO = "xilinx.com:interface:aximm:1.0 m_axi_hp2 RREADY" *)
output wire m_axi_hp2_rready;
(* X_INTERFACE_INFO = "xilinx.com:interface:aximm:1.0 m_axi_hp3 AWID" *)
(* X_INTERFACE_MODE = "master" *)
(* X_INTERFACE_PARAMETER = "XIL_INTERFACENAME m_axi_hp3, DATA_WIDTH 128, PROTOCOL AXI4, FREQ_HZ 225000000, ID_WIDTH 6, ADDR_WIDTH 40, AWUSER_WIDTH 0, ARUSER_WIDTH 0, WUSER_WIDTH 0, RUSER_WIDTH 0, BUSER_WIDTH 0, READ_WRITE_MODE READ_WRITE, HAS_BURST 1, HAS_LOCK 1, HAS_PROT 1, HAS_CACHE 1, HAS_QOS 1, HAS_REGION 0, HAS_WSTRB 1, HAS_BRESP 1, HAS_RRESP 1, SUPPORTS_NARROW_BURST 1, NUM_READ_OUTSTANDING 2, NUM_WRITE_OUTSTANDING 2, MAX_BURST_LENGTH 256, PHASE 0.0, CLK_DOMAIN system_clk_wiz_hp_0_clk_hp, NUM_READ_THREADS 1, NUM_WRITE\
_THREADS 1, RUSER_BITS_PER_BYTE 0, WUSER_BITS_PER_BYTE 0, INSERT_VIP 0" *)
output wire [5 : 0] m_axi_hp3_awid;
(* X_INTERFACE_INFO = "xilinx.com:interface:aximm:1.0 m_axi_hp3 AWADDR" *)
output wire [39 : 0] m_axi_hp3_awaddr;
(* X_INTERFACE_INFO = "xilinx.com:interface:aximm:1.0 m_axi_hp3 AWLEN" *)
output wire [7 : 0] m_axi_hp3_awlen;
(* X_INTERFACE_INFO = "xilinx.com:interface:aximm:1.0 m_axi_hp3 AWSIZE" *)
output wire [2 : 0] m_axi_hp3_awsize;
(* X_INTERFACE_INFO = "xilinx.com:interface:aximm:1.0 m_axi_hp3 AWBURST" *)
output wire [1 : 0] m_axi_hp3_awburst;
(* X_INTERFACE_INFO = "xilinx.com:interface:aximm:1.0 m_axi_hp3 AWLOCK" *)
output wire m_axi_hp3_awlock;
(* X_INTERFACE_INFO = "xilinx.com:interface:aximm:1.0 m_axi_hp3 AWCACHE" *)
output wire [3 : 0] m_axi_hp3_awcache;
(* X_INTERFACE_INFO = "xilinx.com:interface:aximm:1.0 m_axi_hp3 AWPROT" *)
output wire [2 : 0] m_axi_hp3_awprot;
(* X_INTERFACE_INFO = "xilinx.com:interface:aximm:1.0 m_axi_hp3 AWQOS" *)
output wire [3 : 0] m_axi_hp3_awqos;
(* X_INTERFACE_INFO = "xilinx.com:interface:aximm:1.0 m_axi_hp3 AWVALID" *)
output wire m_axi_hp3_awvalid;
(* X_INTERFACE_INFO = "xilinx.com:interface:aximm:1.0 m_axi_hp3 AWREADY" *)
input wire m_axi_hp3_awready;
(* X_INTERFACE_INFO = "xilinx.com:interface:aximm:1.0 m_axi_hp3 WDATA" *)
output wire [127 : 0] m_axi_hp3_wdata;
(* X_INTERFACE_INFO = "xilinx.com:interface:aximm:1.0 m_axi_hp3 WSTRB" *)
output wire [15 : 0] m_axi_hp3_wstrb;
(* X_INTERFACE_INFO = "xilinx.com:interface:aximm:1.0 m_axi_hp3 WLAST" *)
output wire m_axi_hp3_wlast;
(* X_INTERFACE_INFO = "xilinx.com:interface:aximm:1.0 m_axi_hp3 WVALID" *)
output wire m_axi_hp3_wvalid;
(* X_INTERFACE_INFO = "xilinx.com:interface:aximm:1.0 m_axi_hp3 WREADY" *)
input wire m_axi_hp3_wready;
(* X_INTERFACE_INFO = "xilinx.com:interface:aximm:1.0 m_axi_hp3 BID" *)
input wire [5 : 0] m_axi_hp3_bid;
(* X_INTERFACE_INFO = "xilinx.com:interface:aximm:1.0 m_axi_hp3 BRESP" *)
input wire [1 : 0] m_axi_hp3_bresp;
(* X_INTERFACE_INFO = "xilinx.com:interface:aximm:1.0 m_axi_hp3 BVALID" *)
input wire m_axi_hp3_bvalid;
(* X_INTERFACE_INFO = "xilinx.com:interface:aximm:1.0 m_axi_hp3 BREADY" *)
output wire m_axi_hp3_bready;
(* X_INTERFACE_INFO = "xilinx.com:interface:aximm:1.0 m_axi_hp3 ARID" *)
output wire [5 : 0] m_axi_hp3_arid;
(* X_INTERFACE_INFO = "xilinx.com:interface:aximm:1.0 m_axi_hp3 ARADDR" *)
output wire [39 : 0] m_axi_hp3_araddr;
(* X_INTERFACE_INFO = "xilinx.com:interface:aximm:1.0 m_axi_hp3 ARLEN" *)
output wire [7 : 0] m_axi_hp3_arlen;
(* X_INTERFACE_INFO = "xilinx.com:interface:aximm:1.0 m_axi_hp3 ARSIZE" *)
output wire [2 : 0] m_axi_hp3_arsize;
(* X_INTERFACE_INFO = "xilinx.com:interface:aximm:1.0 m_axi_hp3 ARBURST" *)
output wire [1 : 0] m_axi_hp3_arburst;
(* X_INTERFACE_INFO = "xilinx.com:interface:aximm:1.0 m_axi_hp3 ARLOCK" *)
output wire m_axi_hp3_arlock;
(* X_INTERFACE_INFO = "xilinx.com:interface:aximm:1.0 m_axi_hp3 ARCACHE" *)
output wire [3 : 0] m_axi_hp3_arcache;
(* X_INTERFACE_INFO = "xilinx.com:interface:aximm:1.0 m_axi_hp3 ARPROT" *)
output wire [2 : 0] m_axi_hp3_arprot;
(* X_INTERFACE_INFO = "xilinx.com:interface:aximm:1.0 m_axi_hp3 ARQOS" *)
output wire [3 : 0] m_axi_hp3_arqos;
(* X_INTERFACE_INFO = "xilinx.com:interface:aximm:1.0 m_axi_hp3 ARVALID" *)
output wire m_axi_hp3_arvalid;
(* X_INTERFACE_INFO = "xilinx.com:interface:aximm:1.0 m_axi_hp3 ARREADY" *)
input wire m_axi_hp3_arready;
(* X_INTERFACE_INFO = "xilinx.com:interface:aximm:1.0 m_axi_hp3 RID" *)
input wire [5 : 0] m_axi_hp3_rid;
(* X_INTERFACE_INFO = "xilinx.com:interface:aximm:1.0 m_axi_hp3 RDATA" *)
input wire [127 : 0] m_axi_hp3_rdata;
(* X_INTERFACE_INFO = "xilinx.com:interface:aximm:1.0 m_axi_hp3 RRESP" *)
input wire [1 : 0] m_axi_hp3_rresp;
(* X_INTERFACE_INFO = "xilinx.com:interface:aximm:1.0 m_axi_hp3 RLAST" *)
input wire m_axi_hp3_rlast;
(* X_INTERFACE_INFO = "xilinx.com:interface:aximm:1.0 m_axi_hp3 RVALID" *)
input wire m_axi_hp3_rvalid;
(* X_INTERFACE_INFO = "xilinx.com:interface:aximm:1.0 m_axi_hp3 RREADY" *)
output wire m_axi_hp3_rready;

  airtllm_3ch_bd_v inst (
    .i_clk_hp(i_clk_hp),
    .i_clk_mig0(i_clk_mig0),
    .i_clk_mig1(i_clk_mig1),
    .i_clk_100m(i_clk_100m),
    .i_rst_hp_n(i_rst_hp_n),
    .i_rst_mig0_n(i_rst_mig0_n),
    .i_rst_mig1_n(i_rst_mig1_n),
    .i_rst_100m_n(i_rst_100m_n),
    .o_irq_q(o_irq_q),
    .s_axi_ctrl_awaddr(s_axi_ctrl_awaddr),
    .s_axi_ctrl_awprot(s_axi_ctrl_awprot),
    .s_axi_ctrl_awvalid(s_axi_ctrl_awvalid),
    .s_axi_ctrl_awready(s_axi_ctrl_awready),
    .s_axi_ctrl_wdata(s_axi_ctrl_wdata),
    .s_axi_ctrl_wstrb(s_axi_ctrl_wstrb),
    .s_axi_ctrl_wvalid(s_axi_ctrl_wvalid),
    .s_axi_ctrl_wready(s_axi_ctrl_wready),
    .s_axi_ctrl_bresp(s_axi_ctrl_bresp),
    .s_axi_ctrl_bvalid(s_axi_ctrl_bvalid),
    .s_axi_ctrl_bready(s_axi_ctrl_bready),
    .s_axi_ctrl_araddr(s_axi_ctrl_araddr),
    .s_axi_ctrl_arprot(s_axi_ctrl_arprot),
    .s_axi_ctrl_arvalid(s_axi_ctrl_arvalid),
    .s_axi_ctrl_arready(s_axi_ctrl_arready),
    .s_axi_ctrl_rdata(s_axi_ctrl_rdata),
    .s_axi_ctrl_rresp(s_axi_ctrl_rresp),
    .s_axi_ctrl_rvalid(s_axi_ctrl_rvalid),
    .s_axi_ctrl_rready(s_axi_ctrl_rready),
    .m_axi_mig0_awid(m_axi_mig0_awid),
    .m_axi_mig0_awaddr(m_axi_mig0_awaddr),
    .m_axi_mig0_awlen(m_axi_mig0_awlen),
    .m_axi_mig0_awsize(m_axi_mig0_awsize),
    .m_axi_mig0_awburst(m_axi_mig0_awburst),
    .m_axi_mig0_awlock(m_axi_mig0_awlock),
    .m_axi_mig0_awcache(m_axi_mig0_awcache),
    .m_axi_mig0_awprot(m_axi_mig0_awprot),
    .m_axi_mig0_awqos(m_axi_mig0_awqos),
    .m_axi_mig0_awvalid(m_axi_mig0_awvalid),
    .m_axi_mig0_awready(m_axi_mig0_awready),
    .m_axi_mig0_wdata(m_axi_mig0_wdata),
    .m_axi_mig0_wstrb(m_axi_mig0_wstrb),
    .m_axi_mig0_wlast(m_axi_mig0_wlast),
    .m_axi_mig0_wvalid(m_axi_mig0_wvalid),
    .m_axi_mig0_wready(m_axi_mig0_wready),
    .m_axi_mig0_bid(m_axi_mig0_bid),
    .m_axi_mig0_bresp(m_axi_mig0_bresp),
    .m_axi_mig0_bvalid(m_axi_mig0_bvalid),
    .m_axi_mig0_bready(m_axi_mig0_bready),
    .m_axi_mig0_arid(m_axi_mig0_arid),
    .m_axi_mig0_araddr(m_axi_mig0_araddr),
    .m_axi_mig0_arlen(m_axi_mig0_arlen),
    .m_axi_mig0_arsize(m_axi_mig0_arsize),
    .m_axi_mig0_arburst(m_axi_mig0_arburst),
    .m_axi_mig0_arlock(m_axi_mig0_arlock),
    .m_axi_mig0_arcache(m_axi_mig0_arcache),
    .m_axi_mig0_arprot(m_axi_mig0_arprot),
    .m_axi_mig0_arqos(m_axi_mig0_arqos),
    .m_axi_mig0_arvalid(m_axi_mig0_arvalid),
    .m_axi_mig0_arready(m_axi_mig0_arready),
    .m_axi_mig0_rid(m_axi_mig0_rid),
    .m_axi_mig0_rdata(m_axi_mig0_rdata),
    .m_axi_mig0_rresp(m_axi_mig0_rresp),
    .m_axi_mig0_rlast(m_axi_mig0_rlast),
    .m_axi_mig0_rvalid(m_axi_mig0_rvalid),
    .m_axi_mig0_rready(m_axi_mig0_rready),
    .m_axi_mig1_awid(m_axi_mig1_awid),
    .m_axi_mig1_awaddr(m_axi_mig1_awaddr),
    .m_axi_mig1_awlen(m_axi_mig1_awlen),
    .m_axi_mig1_awsize(m_axi_mig1_awsize),
    .m_axi_mig1_awburst(m_axi_mig1_awburst),
    .m_axi_mig1_awlock(m_axi_mig1_awlock),
    .m_axi_mig1_awcache(m_axi_mig1_awcache),
    .m_axi_mig1_awprot(m_axi_mig1_awprot),
    .m_axi_mig1_awqos(m_axi_mig1_awqos),
    .m_axi_mig1_awvalid(m_axi_mig1_awvalid),
    .m_axi_mig1_awready(m_axi_mig1_awready),
    .m_axi_mig1_wdata(m_axi_mig1_wdata),
    .m_axi_mig1_wstrb(m_axi_mig1_wstrb),
    .m_axi_mig1_wlast(m_axi_mig1_wlast),
    .m_axi_mig1_wvalid(m_axi_mig1_wvalid),
    .m_axi_mig1_wready(m_axi_mig1_wready),
    .m_axi_mig1_bid(m_axi_mig1_bid),
    .m_axi_mig1_bresp(m_axi_mig1_bresp),
    .m_axi_mig1_bvalid(m_axi_mig1_bvalid),
    .m_axi_mig1_bready(m_axi_mig1_bready),
    .m_axi_mig1_arid(m_axi_mig1_arid),
    .m_axi_mig1_araddr(m_axi_mig1_araddr),
    .m_axi_mig1_arlen(m_axi_mig1_arlen),
    .m_axi_mig1_arsize(m_axi_mig1_arsize),
    .m_axi_mig1_arburst(m_axi_mig1_arburst),
    .m_axi_mig1_arlock(m_axi_mig1_arlock),
    .m_axi_mig1_arcache(m_axi_mig1_arcache),
    .m_axi_mig1_arprot(m_axi_mig1_arprot),
    .m_axi_mig1_arqos(m_axi_mig1_arqos),
    .m_axi_mig1_arvalid(m_axi_mig1_arvalid),
    .m_axi_mig1_arready(m_axi_mig1_arready),
    .m_axi_mig1_rid(m_axi_mig1_rid),
    .m_axi_mig1_rdata(m_axi_mig1_rdata),
    .m_axi_mig1_rresp(m_axi_mig1_rresp),
    .m_axi_mig1_rlast(m_axi_mig1_rlast),
    .m_axi_mig1_rvalid(m_axi_mig1_rvalid),
    .m_axi_mig1_rready(m_axi_mig1_rready),
    .m_axi_hp0_awid(m_axi_hp0_awid),
    .m_axi_hp0_awaddr(m_axi_hp0_awaddr),
    .m_axi_hp0_awlen(m_axi_hp0_awlen),
    .m_axi_hp0_awsize(m_axi_hp0_awsize),
    .m_axi_hp0_awburst(m_axi_hp0_awburst),
    .m_axi_hp0_awlock(m_axi_hp0_awlock),
    .m_axi_hp0_awcache(m_axi_hp0_awcache),
    .m_axi_hp0_awprot(m_axi_hp0_awprot),
    .m_axi_hp0_awqos(m_axi_hp0_awqos),
    .m_axi_hp0_awvalid(m_axi_hp0_awvalid),
    .m_axi_hp0_awready(m_axi_hp0_awready),
    .m_axi_hp0_wdata(m_axi_hp0_wdata),
    .m_axi_hp0_wstrb(m_axi_hp0_wstrb),
    .m_axi_hp0_wlast(m_axi_hp0_wlast),
    .m_axi_hp0_wvalid(m_axi_hp0_wvalid),
    .m_axi_hp0_wready(m_axi_hp0_wready),
    .m_axi_hp0_bid(m_axi_hp0_bid),
    .m_axi_hp0_bresp(m_axi_hp0_bresp),
    .m_axi_hp0_bvalid(m_axi_hp0_bvalid),
    .m_axi_hp0_bready(m_axi_hp0_bready),
    .m_axi_hp0_arid(m_axi_hp0_arid),
    .m_axi_hp0_araddr(m_axi_hp0_araddr),
    .m_axi_hp0_arlen(m_axi_hp0_arlen),
    .m_axi_hp0_arsize(m_axi_hp0_arsize),
    .m_axi_hp0_arburst(m_axi_hp0_arburst),
    .m_axi_hp0_arlock(m_axi_hp0_arlock),
    .m_axi_hp0_arcache(m_axi_hp0_arcache),
    .m_axi_hp0_arprot(m_axi_hp0_arprot),
    .m_axi_hp0_arqos(m_axi_hp0_arqos),
    .m_axi_hp0_arvalid(m_axi_hp0_arvalid),
    .m_axi_hp0_arready(m_axi_hp0_arready),
    .m_axi_hp0_rid(m_axi_hp0_rid),
    .m_axi_hp0_rdata(m_axi_hp0_rdata),
    .m_axi_hp0_rresp(m_axi_hp0_rresp),
    .m_axi_hp0_rlast(m_axi_hp0_rlast),
    .m_axi_hp0_rvalid(m_axi_hp0_rvalid),
    .m_axi_hp0_rready(m_axi_hp0_rready),
    .m_axi_hp1_awid(m_axi_hp1_awid),
    .m_axi_hp1_awaddr(m_axi_hp1_awaddr),
    .m_axi_hp1_awlen(m_axi_hp1_awlen),
    .m_axi_hp1_awsize(m_axi_hp1_awsize),
    .m_axi_hp1_awburst(m_axi_hp1_awburst),
    .m_axi_hp1_awlock(m_axi_hp1_awlock),
    .m_axi_hp1_awcache(m_axi_hp1_awcache),
    .m_axi_hp1_awprot(m_axi_hp1_awprot),
    .m_axi_hp1_awqos(m_axi_hp1_awqos),
    .m_axi_hp1_awvalid(m_axi_hp1_awvalid),
    .m_axi_hp1_awready(m_axi_hp1_awready),
    .m_axi_hp1_wdata(m_axi_hp1_wdata),
    .m_axi_hp1_wstrb(m_axi_hp1_wstrb),
    .m_axi_hp1_wlast(m_axi_hp1_wlast),
    .m_axi_hp1_wvalid(m_axi_hp1_wvalid),
    .m_axi_hp1_wready(m_axi_hp1_wready),
    .m_axi_hp1_bid(m_axi_hp1_bid),
    .m_axi_hp1_bresp(m_axi_hp1_bresp),
    .m_axi_hp1_bvalid(m_axi_hp1_bvalid),
    .m_axi_hp1_bready(m_axi_hp1_bready),
    .m_axi_hp1_arid(m_axi_hp1_arid),
    .m_axi_hp1_araddr(m_axi_hp1_araddr),
    .m_axi_hp1_arlen(m_axi_hp1_arlen),
    .m_axi_hp1_arsize(m_axi_hp1_arsize),
    .m_axi_hp1_arburst(m_axi_hp1_arburst),
    .m_axi_hp1_arlock(m_axi_hp1_arlock),
    .m_axi_hp1_arcache(m_axi_hp1_arcache),
    .m_axi_hp1_arprot(m_axi_hp1_arprot),
    .m_axi_hp1_arqos(m_axi_hp1_arqos),
    .m_axi_hp1_arvalid(m_axi_hp1_arvalid),
    .m_axi_hp1_arready(m_axi_hp1_arready),
    .m_axi_hp1_rid(m_axi_hp1_rid),
    .m_axi_hp1_rdata(m_axi_hp1_rdata),
    .m_axi_hp1_rresp(m_axi_hp1_rresp),
    .m_axi_hp1_rlast(m_axi_hp1_rlast),
    .m_axi_hp1_rvalid(m_axi_hp1_rvalid),
    .m_axi_hp1_rready(m_axi_hp1_rready),
    .m_axi_hp2_awid(m_axi_hp2_awid),
    .m_axi_hp2_awaddr(m_axi_hp2_awaddr),
    .m_axi_hp2_awlen(m_axi_hp2_awlen),
    .m_axi_hp2_awsize(m_axi_hp2_awsize),
    .m_axi_hp2_awburst(m_axi_hp2_awburst),
    .m_axi_hp2_awlock(m_axi_hp2_awlock),
    .m_axi_hp2_awcache(m_axi_hp2_awcache),
    .m_axi_hp2_awprot(m_axi_hp2_awprot),
    .m_axi_hp2_awqos(m_axi_hp2_awqos),
    .m_axi_hp2_awvalid(m_axi_hp2_awvalid),
    .m_axi_hp2_awready(m_axi_hp2_awready),
    .m_axi_hp2_wdata(m_axi_hp2_wdata),
    .m_axi_hp2_wstrb(m_axi_hp2_wstrb),
    .m_axi_hp2_wlast(m_axi_hp2_wlast),
    .m_axi_hp2_wvalid(m_axi_hp2_wvalid),
    .m_axi_hp2_wready(m_axi_hp2_wready),
    .m_axi_hp2_bid(m_axi_hp2_bid),
    .m_axi_hp2_bresp(m_axi_hp2_bresp),
    .m_axi_hp2_bvalid(m_axi_hp2_bvalid),
    .m_axi_hp2_bready(m_axi_hp2_bready),
    .m_axi_hp2_arid(m_axi_hp2_arid),
    .m_axi_hp2_araddr(m_axi_hp2_araddr),
    .m_axi_hp2_arlen(m_axi_hp2_arlen),
    .m_axi_hp2_arsize(m_axi_hp2_arsize),
    .m_axi_hp2_arburst(m_axi_hp2_arburst),
    .m_axi_hp2_arlock(m_axi_hp2_arlock),
    .m_axi_hp2_arcache(m_axi_hp2_arcache),
    .m_axi_hp2_arprot(m_axi_hp2_arprot),
    .m_axi_hp2_arqos(m_axi_hp2_arqos),
    .m_axi_hp2_arvalid(m_axi_hp2_arvalid),
    .m_axi_hp2_arready(m_axi_hp2_arready),
    .m_axi_hp2_rid(m_axi_hp2_rid),
    .m_axi_hp2_rdata(m_axi_hp2_rdata),
    .m_axi_hp2_rresp(m_axi_hp2_rresp),
    .m_axi_hp2_rlast(m_axi_hp2_rlast),
    .m_axi_hp2_rvalid(m_axi_hp2_rvalid),
    .m_axi_hp2_rready(m_axi_hp2_rready),
    .m_axi_hp3_awid(m_axi_hp3_awid),
    .m_axi_hp3_awaddr(m_axi_hp3_awaddr),
    .m_axi_hp3_awlen(m_axi_hp3_awlen),
    .m_axi_hp3_awsize(m_axi_hp3_awsize),
    .m_axi_hp3_awburst(m_axi_hp3_awburst),
    .m_axi_hp3_awlock(m_axi_hp3_awlock),
    .m_axi_hp3_awcache(m_axi_hp3_awcache),
    .m_axi_hp3_awprot(m_axi_hp3_awprot),
    .m_axi_hp3_awqos(m_axi_hp3_awqos),
    .m_axi_hp3_awvalid(m_axi_hp3_awvalid),
    .m_axi_hp3_awready(m_axi_hp3_awready),
    .m_axi_hp3_wdata(m_axi_hp3_wdata),
    .m_axi_hp3_wstrb(m_axi_hp3_wstrb),
    .m_axi_hp3_wlast(m_axi_hp3_wlast),
    .m_axi_hp3_wvalid(m_axi_hp3_wvalid),
    .m_axi_hp3_wready(m_axi_hp3_wready),
    .m_axi_hp3_bid(m_axi_hp3_bid),
    .m_axi_hp3_bresp(m_axi_hp3_bresp),
    .m_axi_hp3_bvalid(m_axi_hp3_bvalid),
    .m_axi_hp3_bready(m_axi_hp3_bready),
    .m_axi_hp3_arid(m_axi_hp3_arid),
    .m_axi_hp3_araddr(m_axi_hp3_araddr),
    .m_axi_hp3_arlen(m_axi_hp3_arlen),
    .m_axi_hp3_arsize(m_axi_hp3_arsize),
    .m_axi_hp3_arburst(m_axi_hp3_arburst),
    .m_axi_hp3_arlock(m_axi_hp3_arlock),
    .m_axi_hp3_arcache(m_axi_hp3_arcache),
    .m_axi_hp3_arprot(m_axi_hp3_arprot),
    .m_axi_hp3_arqos(m_axi_hp3_arqos),
    .m_axi_hp3_arvalid(m_axi_hp3_arvalid),
    .m_axi_hp3_arready(m_axi_hp3_arready),
    .m_axi_hp3_rid(m_axi_hp3_rid),
    .m_axi_hp3_rdata(m_axi_hp3_rdata),
    .m_axi_hp3_rresp(m_axi_hp3_rresp),
    .m_axi_hp3_rlast(m_axi_hp3_rlast),
    .m_axi_hp3_rvalid(m_axi_hp3_rvalid),
    .m_axi_hp3_rready(m_axi_hp3_rready)
  );
endmodule
