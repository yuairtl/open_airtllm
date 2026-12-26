//Copyright 1986-2022 Xilinx, Inc. All Rights Reserved.
//Copyright 2022-2025 Advanced Micro Devices, Inc. All Rights Reserved.
//--------------------------------------------------------------------------------
//Tool Version: Vivado v.2025.2 (lin64) Build 6299465 Fri Nov 14 12:34:56 MST 2025
//Date        : Tue Dec 22 02:25:54 2026
//Host        : vivado-build running 64-bit Ubuntu 22.04.5 LTS
//Command     : generate_target system.bd
//Design      : system
//Purpose     : IP block netlist
//--------------------------------------------------------------------------------
`timescale 1 ps / 1 ps

module m00_couplers_imp_NVHDX9
   (M_ACLK,
    M_ARESETN,
    M_AXI_araddr,
    M_AXI_arprot,
    M_AXI_arready,
    M_AXI_arvalid,
    M_AXI_awaddr,
    M_AXI_awprot,
    M_AXI_awready,
    M_AXI_awvalid,
    M_AXI_bready,
    M_AXI_bresp,
    M_AXI_bvalid,
    M_AXI_rdata,
    M_AXI_rready,
    M_AXI_rresp,
    M_AXI_rvalid,
    M_AXI_wdata,
    M_AXI_wready,
    M_AXI_wstrb,
    M_AXI_wvalid,
    S_ACLK,
    S_ARESETN,
    S_AXI_araddr,
    S_AXI_arprot,
    S_AXI_arready,
    S_AXI_arvalid,
    S_AXI_awaddr,
    S_AXI_awprot,
    S_AXI_awready,
    S_AXI_awvalid,
    S_AXI_bready,
    S_AXI_bresp,
    S_AXI_bvalid,
    S_AXI_rdata,
    S_AXI_rready,
    S_AXI_rresp,
    S_AXI_rvalid,
    S_AXI_wdata,
    S_AXI_wready,
    S_AXI_wstrb,
    S_AXI_wvalid);
  input M_ACLK;
  input M_ARESETN;
  output [15:0]M_AXI_araddr;
  output [2:0]M_AXI_arprot;
  input M_AXI_arready;
  output M_AXI_arvalid;
  output [15:0]M_AXI_awaddr;
  output [2:0]M_AXI_awprot;
  input M_AXI_awready;
  output M_AXI_awvalid;
  output M_AXI_bready;
  input [1:0]M_AXI_bresp;
  input M_AXI_bvalid;
  input [31:0]M_AXI_rdata;
  output M_AXI_rready;
  input [1:0]M_AXI_rresp;
  input M_AXI_rvalid;
  output [31:0]M_AXI_wdata;
  input M_AXI_wready;
  output [3:0]M_AXI_wstrb;
  output M_AXI_wvalid;
  input S_ACLK;
  input S_ARESETN;
  input [39:0]S_AXI_araddr;
  input [2:0]S_AXI_arprot;
  output S_AXI_arready;
  input S_AXI_arvalid;
  input [39:0]S_AXI_awaddr;
  input [2:0]S_AXI_awprot;
  output S_AXI_awready;
  input S_AXI_awvalid;
  input S_AXI_bready;
  output [1:0]S_AXI_bresp;
  output S_AXI_bvalid;
  output [31:0]S_AXI_rdata;
  input S_AXI_rready;
  output [1:0]S_AXI_rresp;
  output S_AXI_rvalid;
  input [31:0]S_AXI_wdata;
  output S_AXI_wready;
  input [3:0]S_AXI_wstrb;
  input S_AXI_wvalid;

  wire M_ACLK;
  wire M_ARESETN;
  wire [15:0]M_AXI_araddr;
  wire [2:0]M_AXI_arprot;
  wire M_AXI_arready;
  wire M_AXI_arvalid;
  wire [15:0]M_AXI_awaddr;
  wire [2:0]M_AXI_awprot;
  wire M_AXI_awready;
  wire M_AXI_awvalid;
  wire M_AXI_bready;
  wire [1:0]M_AXI_bresp;
  wire M_AXI_bvalid;
  wire [31:0]M_AXI_rdata;
  wire M_AXI_rready;
  wire [1:0]M_AXI_rresp;
  wire M_AXI_rvalid;
  wire [31:0]M_AXI_wdata;
  wire M_AXI_wready;
  wire [3:0]M_AXI_wstrb;
  wire M_AXI_wvalid;
  wire S_ACLK;
  wire S_ARESETN;
  wire [39:0]S_AXI_araddr;
  wire [2:0]S_AXI_arprot;
  wire S_AXI_arready;
  wire S_AXI_arvalid;
  wire [39:0]S_AXI_awaddr;
  wire [2:0]S_AXI_awprot;
  wire S_AXI_awready;
  wire S_AXI_awvalid;
  wire S_AXI_bready;
  wire [1:0]S_AXI_bresp;
  wire S_AXI_bvalid;
  wire [31:0]S_AXI_rdata;
  wire S_AXI_rready;
  wire [1:0]S_AXI_rresp;
  wire S_AXI_rvalid;
  wire [31:0]S_AXI_wdata;
  wire S_AXI_wready;
  wire [3:0]S_AXI_wstrb;
  wire S_AXI_wvalid;

  system_ctrl_ic_imp_auto_cc_0 auto_cc
       (.m_axi_aclk(M_ACLK),
        .m_axi_araddr(M_AXI_araddr),
        .m_axi_aresetn(M_ARESETN),
        .m_axi_arprot(M_AXI_arprot),
        .m_axi_arready(M_AXI_arready),
        .m_axi_arvalid(M_AXI_arvalid),
        .m_axi_awaddr(M_AXI_awaddr),
        .m_axi_awprot(M_AXI_awprot),
        .m_axi_awready(M_AXI_awready),
        .m_axi_awvalid(M_AXI_awvalid),
        .m_axi_bready(M_AXI_bready),
        .m_axi_bresp(M_AXI_bresp),
        .m_axi_bvalid(M_AXI_bvalid),
        .m_axi_rdata(M_AXI_rdata),
        .m_axi_rready(M_AXI_rready),
        .m_axi_rresp(M_AXI_rresp),
        .m_axi_rvalid(M_AXI_rvalid),
        .m_axi_wdata(M_AXI_wdata),
        .m_axi_wready(M_AXI_wready),
        .m_axi_wstrb(M_AXI_wstrb),
        .m_axi_wvalid(M_AXI_wvalid),
        .s_axi_aclk(S_ACLK),
        .s_axi_araddr(S_AXI_araddr[15:0]),
        .s_axi_aresetn(S_ARESETN),
        .s_axi_arprot(S_AXI_arprot),
        .s_axi_arready(S_AXI_arready),
        .s_axi_arvalid(S_AXI_arvalid),
        .s_axi_awaddr(S_AXI_awaddr[15:0]),
        .s_axi_awprot(S_AXI_awprot),
        .s_axi_awready(S_AXI_awready),
        .s_axi_awvalid(S_AXI_awvalid),
        .s_axi_bready(S_AXI_bready),
        .s_axi_bresp(S_AXI_bresp),
        .s_axi_bvalid(S_AXI_bvalid),
        .s_axi_rdata(S_AXI_rdata),
        .s_axi_rready(S_AXI_rready),
        .s_axi_rresp(S_AXI_rresp),
        .s_axi_rvalid(S_AXI_rvalid),
        .s_axi_wdata(S_AXI_wdata),
        .s_axi_wready(S_AXI_wready),
        .s_axi_wstrb(S_AXI_wstrb),
        .s_axi_wvalid(S_AXI_wvalid));
endmodule

module m01_couplers_imp_1WX2F58
   (M_ACLK,
    M_ARESETN,
    M_AXI_araddr,
    M_AXI_arready,
    M_AXI_arvalid,
    M_AXI_awaddr,
    M_AXI_awready,
    M_AXI_awvalid,
    M_AXI_bready,
    M_AXI_bresp,
    M_AXI_bvalid,
    M_AXI_rdata,
    M_AXI_rready,
    M_AXI_rresp,
    M_AXI_rvalid,
    M_AXI_wdata,
    M_AXI_wready,
    M_AXI_wstrb,
    M_AXI_wvalid,
    S_ACLK,
    S_ARESETN,
    S_AXI_araddr,
    S_AXI_arready,
    S_AXI_arvalid,
    S_AXI_awaddr,
    S_AXI_awready,
    S_AXI_awvalid,
    S_AXI_bready,
    S_AXI_bresp,
    S_AXI_bvalid,
    S_AXI_rdata,
    S_AXI_rready,
    S_AXI_rresp,
    S_AXI_rvalid,
    S_AXI_wdata,
    S_AXI_wready,
    S_AXI_wstrb,
    S_AXI_wvalid);
  input M_ACLK;
  input M_ARESETN;
  output [39:0]M_AXI_araddr;
  input [0:0]M_AXI_arready;
  output [0:0]M_AXI_arvalid;
  output [39:0]M_AXI_awaddr;
  input [0:0]M_AXI_awready;
  output [0:0]M_AXI_awvalid;
  output [0:0]M_AXI_bready;
  input [1:0]M_AXI_bresp;
  input [0:0]M_AXI_bvalid;
  input [31:0]M_AXI_rdata;
  output [0:0]M_AXI_rready;
  input [1:0]M_AXI_rresp;
  input [0:0]M_AXI_rvalid;
  output [31:0]M_AXI_wdata;
  input [0:0]M_AXI_wready;
  output [3:0]M_AXI_wstrb;
  output [0:0]M_AXI_wvalid;
  input S_ACLK;
  input S_ARESETN;
  input [39:0]S_AXI_araddr;
  output [0:0]S_AXI_arready;
  input [0:0]S_AXI_arvalid;
  input [39:0]S_AXI_awaddr;
  output [0:0]S_AXI_awready;
  input [0:0]S_AXI_awvalid;
  input [0:0]S_AXI_bready;
  output [1:0]S_AXI_bresp;
  output [0:0]S_AXI_bvalid;
  output [31:0]S_AXI_rdata;
  input [0:0]S_AXI_rready;
  output [1:0]S_AXI_rresp;
  output [0:0]S_AXI_rvalid;
  input [31:0]S_AXI_wdata;
  output [0:0]S_AXI_wready;
  input [3:0]S_AXI_wstrb;
  input [0:0]S_AXI_wvalid;

  wire [39:0]M_AXI_araddr;
  wire [0:0]M_AXI_arvalid;
  wire [39:0]M_AXI_awaddr;
  wire [0:0]M_AXI_awvalid;
  wire [0:0]M_AXI_bready;
  wire [0:0]M_AXI_rready;
  wire [31:0]M_AXI_wdata;
  wire [3:0]M_AXI_wstrb;
  wire [0:0]M_AXI_wvalid;
  wire [0:0]S_AXI_arready;
  wire [0:0]S_AXI_awready;
  wire [1:0]S_AXI_bresp;
  wire [0:0]S_AXI_bvalid;
  wire [31:0]S_AXI_rdata;
  wire [1:0]S_AXI_rresp;
  wire [0:0]S_AXI_rvalid;
  wire [0:0]S_AXI_wready;

  assign M_AXI_araddr = S_AXI_araddr[39:0];
  assign M_AXI_arvalid = S_AXI_arvalid[0];
  assign M_AXI_awaddr = S_AXI_awaddr[39:0];
  assign M_AXI_awvalid = S_AXI_awvalid[0];
  assign M_AXI_bready = S_AXI_bready[0];
  assign M_AXI_rready = S_AXI_rready[0];
  assign M_AXI_wdata = S_AXI_wdata[31:0];
  assign M_AXI_wstrb = S_AXI_wstrb[3:0];
  assign M_AXI_wvalid = S_AXI_wvalid[0];
  assign S_AXI_arready = M_AXI_arready[0];
  assign S_AXI_awready = M_AXI_awready[0];
  assign S_AXI_bresp = M_AXI_bresp[1:0];
  assign S_AXI_bvalid = M_AXI_bvalid[0];
  assign S_AXI_rdata = M_AXI_rdata[31:0];
  assign S_AXI_rresp = M_AXI_rresp[1:0];
  assign S_AXI_rvalid = M_AXI_rvalid[0];
  assign S_AXI_wready = M_AXI_wready[0];
endmodule

module m02_couplers_imp_1M6CDSU
   (M_ACLK,
    M_ARESETN,
    M_AXI_araddr,
    M_AXI_arready,
    M_AXI_arvalid,
    M_AXI_awaddr,
    M_AXI_awready,
    M_AXI_awvalid,
    M_AXI_bready,
    M_AXI_bresp,
    M_AXI_bvalid,
    M_AXI_rdata,
    M_AXI_rready,
    M_AXI_rresp,
    M_AXI_rvalid,
    M_AXI_wdata,
    M_AXI_wready,
    M_AXI_wstrb,
    M_AXI_wvalid,
    S_ACLK,
    S_ARESETN,
    S_AXI_araddr,
    S_AXI_arready,
    S_AXI_arvalid,
    S_AXI_awaddr,
    S_AXI_awready,
    S_AXI_awvalid,
    S_AXI_bready,
    S_AXI_bresp,
    S_AXI_bvalid,
    S_AXI_rdata,
    S_AXI_rready,
    S_AXI_rresp,
    S_AXI_rvalid,
    S_AXI_wdata,
    S_AXI_wready,
    S_AXI_wstrb,
    S_AXI_wvalid);
  input M_ACLK;
  input M_ARESETN;
  output [39:0]M_AXI_araddr;
  input [0:0]M_AXI_arready;
  output [0:0]M_AXI_arvalid;
  output [39:0]M_AXI_awaddr;
  input [0:0]M_AXI_awready;
  output [0:0]M_AXI_awvalid;
  output [0:0]M_AXI_bready;
  input [1:0]M_AXI_bresp;
  input [0:0]M_AXI_bvalid;
  input [31:0]M_AXI_rdata;
  output [0:0]M_AXI_rready;
  input [1:0]M_AXI_rresp;
  input [0:0]M_AXI_rvalid;
  output [31:0]M_AXI_wdata;
  input [0:0]M_AXI_wready;
  output [3:0]M_AXI_wstrb;
  output [0:0]M_AXI_wvalid;
  input S_ACLK;
  input S_ARESETN;
  input [39:0]S_AXI_araddr;
  output [0:0]S_AXI_arready;
  input [0:0]S_AXI_arvalid;
  input [39:0]S_AXI_awaddr;
  output [0:0]S_AXI_awready;
  input [0:0]S_AXI_awvalid;
  input [0:0]S_AXI_bready;
  output [1:0]S_AXI_bresp;
  output [0:0]S_AXI_bvalid;
  output [31:0]S_AXI_rdata;
  input [0:0]S_AXI_rready;
  output [1:0]S_AXI_rresp;
  output [0:0]S_AXI_rvalid;
  input [31:0]S_AXI_wdata;
  output [0:0]S_AXI_wready;
  input [3:0]S_AXI_wstrb;
  input [0:0]S_AXI_wvalid;

  wire [39:0]M_AXI_araddr;
  wire [0:0]M_AXI_arvalid;
  wire [39:0]M_AXI_awaddr;
  wire [0:0]M_AXI_awvalid;
  wire [0:0]M_AXI_bready;
  wire [0:0]M_AXI_rready;
  wire [31:0]M_AXI_wdata;
  wire [3:0]M_AXI_wstrb;
  wire [0:0]M_AXI_wvalid;
  wire [0:0]S_AXI_arready;
  wire [0:0]S_AXI_awready;
  wire [1:0]S_AXI_bresp;
  wire [0:0]S_AXI_bvalid;
  wire [31:0]S_AXI_rdata;
  wire [1:0]S_AXI_rresp;
  wire [0:0]S_AXI_rvalid;
  wire [0:0]S_AXI_wready;

  assign M_AXI_araddr = S_AXI_araddr[39:0];
  assign M_AXI_arvalid = S_AXI_arvalid[0];
  assign M_AXI_awaddr = S_AXI_awaddr[39:0];
  assign M_AXI_awvalid = S_AXI_awvalid[0];
  assign M_AXI_bready = S_AXI_bready[0];
  assign M_AXI_rready = S_AXI_rready[0];
  assign M_AXI_wdata = S_AXI_wdata[31:0];
  assign M_AXI_wstrb = S_AXI_wstrb[3:0];
  assign M_AXI_wvalid = S_AXI_wvalid[0];
  assign S_AXI_arready = M_AXI_arready[0];
  assign S_AXI_awready = M_AXI_awready[0];
  assign S_AXI_bresp = M_AXI_bresp[1:0];
  assign S_AXI_bvalid = M_AXI_bvalid[0];
  assign S_AXI_rdata = M_AXI_rdata[31:0];
  assign S_AXI_rresp = M_AXI_rresp[1:0];
  assign S_AXI_rvalid = M_AXI_rvalid[0];
  assign S_AXI_wready = M_AXI_wready[0];
endmodule

module m03_couplers_imp_ZG6LOV
   (M_ACLK,
    M_ARESETN,
    M_AXI_araddr,
    M_AXI_arready,
    M_AXI_arvalid,
    M_AXI_awaddr,
    M_AXI_awready,
    M_AXI_awvalid,
    M_AXI_bready,
    M_AXI_bresp,
    M_AXI_bvalid,
    M_AXI_rdata,
    M_AXI_rready,
    M_AXI_rresp,
    M_AXI_rvalid,
    M_AXI_wdata,
    M_AXI_wready,
    M_AXI_wstrb,
    M_AXI_wvalid,
    S_ACLK,
    S_ARESETN,
    S_AXI_araddr,
    S_AXI_arready,
    S_AXI_arvalid,
    S_AXI_awaddr,
    S_AXI_awready,
    S_AXI_awvalid,
    S_AXI_bready,
    S_AXI_bresp,
    S_AXI_bvalid,
    S_AXI_rdata,
    S_AXI_rready,
    S_AXI_rresp,
    S_AXI_rvalid,
    S_AXI_wdata,
    S_AXI_wready,
    S_AXI_wstrb,
    S_AXI_wvalid);
  input M_ACLK;
  input M_ARESETN;
  output [39:0]M_AXI_araddr;
  input [0:0]M_AXI_arready;
  output [0:0]M_AXI_arvalid;
  output [39:0]M_AXI_awaddr;
  input [0:0]M_AXI_awready;
  output [0:0]M_AXI_awvalid;
  output [0:0]M_AXI_bready;
  input [1:0]M_AXI_bresp;
  input [0:0]M_AXI_bvalid;
  input [31:0]M_AXI_rdata;
  output [0:0]M_AXI_rready;
  input [1:0]M_AXI_rresp;
  input [0:0]M_AXI_rvalid;
  output [31:0]M_AXI_wdata;
  input [0:0]M_AXI_wready;
  output [3:0]M_AXI_wstrb;
  output [0:0]M_AXI_wvalid;
  input S_ACLK;
  input S_ARESETN;
  input [39:0]S_AXI_araddr;
  output [0:0]S_AXI_arready;
  input [0:0]S_AXI_arvalid;
  input [39:0]S_AXI_awaddr;
  output [0:0]S_AXI_awready;
  input [0:0]S_AXI_awvalid;
  input [0:0]S_AXI_bready;
  output [1:0]S_AXI_bresp;
  output [0:0]S_AXI_bvalid;
  output [31:0]S_AXI_rdata;
  input [0:0]S_AXI_rready;
  output [1:0]S_AXI_rresp;
  output [0:0]S_AXI_rvalid;
  input [31:0]S_AXI_wdata;
  output [0:0]S_AXI_wready;
  input [3:0]S_AXI_wstrb;
  input [0:0]S_AXI_wvalid;

  wire [39:0]M_AXI_araddr;
  wire [0:0]M_AXI_arvalid;
  wire [39:0]M_AXI_awaddr;
  wire [0:0]M_AXI_awvalid;
  wire [0:0]M_AXI_bready;
  wire [0:0]M_AXI_rready;
  wire [31:0]M_AXI_wdata;
  wire [3:0]M_AXI_wstrb;
  wire [0:0]M_AXI_wvalid;
  wire [0:0]S_AXI_arready;
  wire [0:0]S_AXI_awready;
  wire [1:0]S_AXI_bresp;
  wire [0:0]S_AXI_bvalid;
  wire [31:0]S_AXI_rdata;
  wire [1:0]S_AXI_rresp;
  wire [0:0]S_AXI_rvalid;
  wire [0:0]S_AXI_wready;

  assign M_AXI_araddr = S_AXI_araddr[39:0];
  assign M_AXI_arvalid = S_AXI_arvalid[0];
  assign M_AXI_awaddr = S_AXI_awaddr[39:0];
  assign M_AXI_awvalid = S_AXI_awvalid[0];
  assign M_AXI_bready = S_AXI_bready[0];
  assign M_AXI_rready = S_AXI_rready[0];
  assign M_AXI_wdata = S_AXI_wdata[31:0];
  assign M_AXI_wstrb = S_AXI_wstrb[3:0];
  assign M_AXI_wvalid = S_AXI_wvalid[0];
  assign S_AXI_arready = M_AXI_arready[0];
  assign S_AXI_awready = M_AXI_awready[0];
  assign S_AXI_bresp = M_AXI_bresp[1:0];
  assign S_AXI_bvalid = M_AXI_bvalid[0];
  assign S_AXI_rdata = M_AXI_rdata[31:0];
  assign S_AXI_rresp = M_AXI_rresp[1:0];
  assign S_AXI_rvalid = M_AXI_rvalid[0];
  assign S_AXI_wready = M_AXI_wready[0];
endmodule

module m04_couplers_imp_104TV7E
   (M_ACLK,
    M_ARESETN,
    M_AXI_araddr,
    M_AXI_arprot,
    M_AXI_arready,
    M_AXI_arvalid,
    M_AXI_awaddr,
    M_AXI_awprot,
    M_AXI_awready,
    M_AXI_awvalid,
    M_AXI_bready,
    M_AXI_bresp,
    M_AXI_bvalid,
    M_AXI_rdata,
    M_AXI_rready,
    M_AXI_rresp,
    M_AXI_rvalid,
    M_AXI_wdata,
    M_AXI_wready,
    M_AXI_wstrb,
    M_AXI_wvalid,
    S_ACLK,
    S_ARESETN,
    S_AXI_araddr,
    S_AXI_arprot,
    S_AXI_arready,
    S_AXI_arvalid,
    S_AXI_awaddr,
    S_AXI_awprot,
    S_AXI_awready,
    S_AXI_awvalid,
    S_AXI_bready,
    S_AXI_bresp,
    S_AXI_bvalid,
    S_AXI_rdata,
    S_AXI_rready,
    S_AXI_rresp,
    S_AXI_rvalid,
    S_AXI_wdata,
    S_AXI_wready,
    S_AXI_wstrb,
    S_AXI_wvalid);
  input M_ACLK;
  input M_ARESETN;
  output [39:0]M_AXI_araddr;
  output [2:0]M_AXI_arprot;
  input [0:0]M_AXI_arready;
  output [0:0]M_AXI_arvalid;
  output [39:0]M_AXI_awaddr;
  output [2:0]M_AXI_awprot;
  input [0:0]M_AXI_awready;
  output [0:0]M_AXI_awvalid;
  output [0:0]M_AXI_bready;
  input [1:0]M_AXI_bresp;
  input [0:0]M_AXI_bvalid;
  input [31:0]M_AXI_rdata;
  output [0:0]M_AXI_rready;
  input [1:0]M_AXI_rresp;
  input [0:0]M_AXI_rvalid;
  output [31:0]M_AXI_wdata;
  input [0:0]M_AXI_wready;
  output [3:0]M_AXI_wstrb;
  output [0:0]M_AXI_wvalid;
  input S_ACLK;
  input S_ARESETN;
  input [39:0]S_AXI_araddr;
  input [2:0]S_AXI_arprot;
  output [0:0]S_AXI_arready;
  input [0:0]S_AXI_arvalid;
  input [39:0]S_AXI_awaddr;
  input [2:0]S_AXI_awprot;
  output [0:0]S_AXI_awready;
  input [0:0]S_AXI_awvalid;
  input [0:0]S_AXI_bready;
  output [1:0]S_AXI_bresp;
  output [0:0]S_AXI_bvalid;
  output [31:0]S_AXI_rdata;
  input [0:0]S_AXI_rready;
  output [1:0]S_AXI_rresp;
  output [0:0]S_AXI_rvalid;
  input [31:0]S_AXI_wdata;
  output [0:0]S_AXI_wready;
  input [3:0]S_AXI_wstrb;
  input [0:0]S_AXI_wvalid;

  wire [39:0]M_AXI_araddr;
  wire [2:0]M_AXI_arprot;
  wire [0:0]M_AXI_arvalid;
  wire [39:0]M_AXI_awaddr;
  wire [2:0]M_AXI_awprot;
  wire [0:0]M_AXI_awvalid;
  wire [0:0]M_AXI_bready;
  wire [0:0]M_AXI_rready;
  wire [31:0]M_AXI_wdata;
  wire [3:0]M_AXI_wstrb;
  wire [0:0]M_AXI_wvalid;
  wire [0:0]S_AXI_arready;
  wire [0:0]S_AXI_awready;
  wire [1:0]S_AXI_bresp;
  wire [0:0]S_AXI_bvalid;
  wire [31:0]S_AXI_rdata;
  wire [1:0]S_AXI_rresp;
  wire [0:0]S_AXI_rvalid;
  wire [0:0]S_AXI_wready;

  assign M_AXI_araddr = S_AXI_araddr[39:0];
  assign M_AXI_arprot = S_AXI_arprot[2:0];
  assign M_AXI_arvalid = S_AXI_arvalid[0];
  assign M_AXI_awaddr = S_AXI_awaddr[39:0];
  assign M_AXI_awprot = S_AXI_awprot[2:0];
  assign M_AXI_awvalid = S_AXI_awvalid[0];
  assign M_AXI_bready = S_AXI_bready[0];
  assign M_AXI_rready = S_AXI_rready[0];
  assign M_AXI_wdata = S_AXI_wdata[31:0];
  assign M_AXI_wstrb = S_AXI_wstrb[3:0];
  assign M_AXI_wvalid = S_AXI_wvalid[0];
  assign S_AXI_arready = M_AXI_arready[0];
  assign S_AXI_awready = M_AXI_awready[0];
  assign S_AXI_bresp = M_AXI_bresp[1:0];
  assign S_AXI_bvalid = M_AXI_bvalid[0];
  assign S_AXI_rdata = M_AXI_rdata[31:0];
  assign S_AXI_rresp = M_AXI_rresp[1:0];
  assign S_AXI_rvalid = M_AXI_rvalid[0];
  assign S_AXI_wready = M_AXI_wready[0];
endmodule

module s00_couplers_imp_R24LRG
   (M_ACLK,
    M_ARESETN,
    M_AXI_araddr,
    M_AXI_arprot,
    M_AXI_arready,
    M_AXI_arvalid,
    M_AXI_awaddr,
    M_AXI_awprot,
    M_AXI_awready,
    M_AXI_awvalid,
    M_AXI_bready,
    M_AXI_bresp,
    M_AXI_bvalid,
    M_AXI_rdata,
    M_AXI_rready,
    M_AXI_rresp,
    M_AXI_rvalid,
    M_AXI_wdata,
    M_AXI_wready,
    M_AXI_wstrb,
    M_AXI_wvalid,
    S_ACLK,
    S_ARESETN,
    S_AXI_araddr,
    S_AXI_arburst,
    S_AXI_arcache,
    S_AXI_arid,
    S_AXI_arlen,
    S_AXI_arlock,
    S_AXI_arprot,
    S_AXI_arqos,
    S_AXI_arready,
    S_AXI_arsize,
    S_AXI_arvalid,
    S_AXI_awaddr,
    S_AXI_awburst,
    S_AXI_awcache,
    S_AXI_awid,
    S_AXI_awlen,
    S_AXI_awlock,
    S_AXI_awprot,
    S_AXI_awqos,
    S_AXI_awready,
    S_AXI_awsize,
    S_AXI_awvalid,
    S_AXI_bid,
    S_AXI_bready,
    S_AXI_bresp,
    S_AXI_bvalid,
    S_AXI_rdata,
    S_AXI_rid,
    S_AXI_rlast,
    S_AXI_rready,
    S_AXI_rresp,
    S_AXI_rvalid,
    S_AXI_wdata,
    S_AXI_wlast,
    S_AXI_wready,
    S_AXI_wstrb,
    S_AXI_wvalid);
  input M_ACLK;
  input M_ARESETN;
  output [39:0]M_AXI_araddr;
  output [2:0]M_AXI_arprot;
  input M_AXI_arready;
  output M_AXI_arvalid;
  output [39:0]M_AXI_awaddr;
  output [2:0]M_AXI_awprot;
  input M_AXI_awready;
  output M_AXI_awvalid;
  output M_AXI_bready;
  input [1:0]M_AXI_bresp;
  input M_AXI_bvalid;
  input [31:0]M_AXI_rdata;
  output M_AXI_rready;
  input [1:0]M_AXI_rresp;
  input M_AXI_rvalid;
  output [31:0]M_AXI_wdata;
  input M_AXI_wready;
  output [3:0]M_AXI_wstrb;
  output M_AXI_wvalid;
  input S_ACLK;
  input S_ARESETN;
  input [39:0]S_AXI_araddr;
  input [1:0]S_AXI_arburst;
  input [3:0]S_AXI_arcache;
  input [15:0]S_AXI_arid;
  input [7:0]S_AXI_arlen;
  input [0:0]S_AXI_arlock;
  input [2:0]S_AXI_arprot;
  input [3:0]S_AXI_arqos;
  output S_AXI_arready;
  input [2:0]S_AXI_arsize;
  input S_AXI_arvalid;
  input [39:0]S_AXI_awaddr;
  input [1:0]S_AXI_awburst;
  input [3:0]S_AXI_awcache;
  input [15:0]S_AXI_awid;
  input [7:0]S_AXI_awlen;
  input [0:0]S_AXI_awlock;
  input [2:0]S_AXI_awprot;
  input [3:0]S_AXI_awqos;
  output S_AXI_awready;
  input [2:0]S_AXI_awsize;
  input S_AXI_awvalid;
  output [15:0]S_AXI_bid;
  input S_AXI_bready;
  output [1:0]S_AXI_bresp;
  output S_AXI_bvalid;
  output [127:0]S_AXI_rdata;
  output [15:0]S_AXI_rid;
  output S_AXI_rlast;
  input S_AXI_rready;
  output [1:0]S_AXI_rresp;
  output S_AXI_rvalid;
  input [127:0]S_AXI_wdata;
  input S_AXI_wlast;
  output S_AXI_wready;
  input [15:0]S_AXI_wstrb;
  input S_AXI_wvalid;

  wire [39:0]M_AXI_araddr;
  wire [2:0]M_AXI_arprot;
  wire M_AXI_arready;
  wire M_AXI_arvalid;
  wire [39:0]M_AXI_awaddr;
  wire [2:0]M_AXI_awprot;
  wire M_AXI_awready;
  wire M_AXI_awvalid;
  wire M_AXI_bready;
  wire [1:0]M_AXI_bresp;
  wire M_AXI_bvalid;
  wire [31:0]M_AXI_rdata;
  wire M_AXI_rready;
  wire [1:0]M_AXI_rresp;
  wire M_AXI_rvalid;
  wire [31:0]M_AXI_wdata;
  wire M_AXI_wready;
  wire [3:0]M_AXI_wstrb;
  wire M_AXI_wvalid;
  wire S_ACLK;
  wire S_ARESETN;
  wire [39:0]S_AXI_araddr;
  wire [1:0]S_AXI_arburst;
  wire [3:0]S_AXI_arcache;
  wire [15:0]S_AXI_arid;
  wire [7:0]S_AXI_arlen;
  wire [0:0]S_AXI_arlock;
  wire [2:0]S_AXI_arprot;
  wire [3:0]S_AXI_arqos;
  wire S_AXI_arready;
  wire [2:0]S_AXI_arsize;
  wire S_AXI_arvalid;
  wire [39:0]S_AXI_awaddr;
  wire [1:0]S_AXI_awburst;
  wire [3:0]S_AXI_awcache;
  wire [15:0]S_AXI_awid;
  wire [7:0]S_AXI_awlen;
  wire [0:0]S_AXI_awlock;
  wire [2:0]S_AXI_awprot;
  wire [3:0]S_AXI_awqos;
  wire S_AXI_awready;
  wire [2:0]S_AXI_awsize;
  wire S_AXI_awvalid;
  wire [15:0]S_AXI_bid;
  wire S_AXI_bready;
  wire [1:0]S_AXI_bresp;
  wire S_AXI_bvalid;
  wire [127:0]S_AXI_rdata;
  wire [15:0]S_AXI_rid;
  wire S_AXI_rlast;
  wire S_AXI_rready;
  wire [1:0]S_AXI_rresp;
  wire S_AXI_rvalid;
  wire [127:0]S_AXI_wdata;
  wire S_AXI_wlast;
  wire S_AXI_wready;
  wire [15:0]S_AXI_wstrb;
  wire S_AXI_wvalid;
  wire [39:0]auto_ds_to_auto_pc_ARADDR;
  wire [1:0]auto_ds_to_auto_pc_ARBURST;
  wire [3:0]auto_ds_to_auto_pc_ARCACHE;
  wire [7:0]auto_ds_to_auto_pc_ARLEN;
  wire [0:0]auto_ds_to_auto_pc_ARLOCK;
  wire [2:0]auto_ds_to_auto_pc_ARPROT;
  wire [3:0]auto_ds_to_auto_pc_ARQOS;
  wire auto_ds_to_auto_pc_ARREADY;
  wire [3:0]auto_ds_to_auto_pc_ARREGION;
  wire [2:0]auto_ds_to_auto_pc_ARSIZE;
  wire auto_ds_to_auto_pc_ARVALID;
  wire [39:0]auto_ds_to_auto_pc_AWADDR;
  wire [1:0]auto_ds_to_auto_pc_AWBURST;
  wire [3:0]auto_ds_to_auto_pc_AWCACHE;
  wire [7:0]auto_ds_to_auto_pc_AWLEN;
  wire [0:0]auto_ds_to_auto_pc_AWLOCK;
  wire [2:0]auto_ds_to_auto_pc_AWPROT;
  wire [3:0]auto_ds_to_auto_pc_AWQOS;
  wire auto_ds_to_auto_pc_AWREADY;
  wire [3:0]auto_ds_to_auto_pc_AWREGION;
  wire [2:0]auto_ds_to_auto_pc_AWSIZE;
  wire auto_ds_to_auto_pc_AWVALID;
  wire auto_ds_to_auto_pc_BREADY;
  wire [1:0]auto_ds_to_auto_pc_BRESP;
  wire auto_ds_to_auto_pc_BVALID;
  wire [31:0]auto_ds_to_auto_pc_RDATA;
  wire auto_ds_to_auto_pc_RLAST;
  wire auto_ds_to_auto_pc_RREADY;
  wire [1:0]auto_ds_to_auto_pc_RRESP;
  wire auto_ds_to_auto_pc_RVALID;
  wire [31:0]auto_ds_to_auto_pc_WDATA;
  wire auto_ds_to_auto_pc_WLAST;
  wire auto_ds_to_auto_pc_WREADY;
  wire [3:0]auto_ds_to_auto_pc_WSTRB;
  wire auto_ds_to_auto_pc_WVALID;

  system_ctrl_ic_imp_auto_ds_0 auto_ds
       (.m_axi_araddr(auto_ds_to_auto_pc_ARADDR),
        .m_axi_arburst(auto_ds_to_auto_pc_ARBURST),
        .m_axi_arcache(auto_ds_to_auto_pc_ARCACHE),
        .m_axi_arlen(auto_ds_to_auto_pc_ARLEN),
        .m_axi_arlock(auto_ds_to_auto_pc_ARLOCK),
        .m_axi_arprot(auto_ds_to_auto_pc_ARPROT),
        .m_axi_arqos(auto_ds_to_auto_pc_ARQOS),
        .m_axi_arready(auto_ds_to_auto_pc_ARREADY),
        .m_axi_arregion(auto_ds_to_auto_pc_ARREGION),
        .m_axi_arsize(auto_ds_to_auto_pc_ARSIZE),
        .m_axi_arvalid(auto_ds_to_auto_pc_ARVALID),
        .m_axi_awaddr(auto_ds_to_auto_pc_AWADDR),
        .m_axi_awburst(auto_ds_to_auto_pc_AWBURST),
        .m_axi_awcache(auto_ds_to_auto_pc_AWCACHE),
        .m_axi_awlen(auto_ds_to_auto_pc_AWLEN),
        .m_axi_awlock(auto_ds_to_auto_pc_AWLOCK),
        .m_axi_awprot(auto_ds_to_auto_pc_AWPROT),
        .m_axi_awqos(auto_ds_to_auto_pc_AWQOS),
        .m_axi_awready(auto_ds_to_auto_pc_AWREADY),
        .m_axi_awregion(auto_ds_to_auto_pc_AWREGION),
        .m_axi_awsize(auto_ds_to_auto_pc_AWSIZE),
        .m_axi_awvalid(auto_ds_to_auto_pc_AWVALID),
        .m_axi_bready(auto_ds_to_auto_pc_BREADY),
        .m_axi_bresp(auto_ds_to_auto_pc_BRESP),
        .m_axi_bvalid(auto_ds_to_auto_pc_BVALID),
        .m_axi_rdata(auto_ds_to_auto_pc_RDATA),
        .m_axi_rlast(auto_ds_to_auto_pc_RLAST),
        .m_axi_rready(auto_ds_to_auto_pc_RREADY),
        .m_axi_rresp(auto_ds_to_auto_pc_RRESP),
        .m_axi_rvalid(auto_ds_to_auto_pc_RVALID),
        .m_axi_wdata(auto_ds_to_auto_pc_WDATA),
        .m_axi_wlast(auto_ds_to_auto_pc_WLAST),
        .m_axi_wready(auto_ds_to_auto_pc_WREADY),
        .m_axi_wstrb(auto_ds_to_auto_pc_WSTRB),
        .m_axi_wvalid(auto_ds_to_auto_pc_WVALID),
        .s_axi_aclk(S_ACLK),
        .s_axi_araddr(S_AXI_araddr),
        .s_axi_arburst(S_AXI_arburst),
        .s_axi_arcache(S_AXI_arcache),
        .s_axi_aresetn(S_ARESETN),
        .s_axi_arid(S_AXI_arid),
        .s_axi_arlen(S_AXI_arlen),
        .s_axi_arlock(S_AXI_arlock),
        .s_axi_arprot(S_AXI_arprot),
        .s_axi_arqos(S_AXI_arqos),
        .s_axi_arready(S_AXI_arready),
        .s_axi_arregion({1'b0,1'b0,1'b0,1'b0}),
        .s_axi_arsize(S_AXI_arsize),
        .s_axi_arvalid(S_AXI_arvalid),
        .s_axi_awaddr(S_AXI_awaddr),
        .s_axi_awburst(S_AXI_awburst),
        .s_axi_awcache(S_AXI_awcache),
        .s_axi_awid(S_AXI_awid),
        .s_axi_awlen(S_AXI_awlen),
        .s_axi_awlock(S_AXI_awlock),
        .s_axi_awprot(S_AXI_awprot),
        .s_axi_awqos(S_AXI_awqos),
        .s_axi_awready(S_AXI_awready),
        .s_axi_awregion({1'b0,1'b0,1'b0,1'b0}),
        .s_axi_awsize(S_AXI_awsize),
        .s_axi_awvalid(S_AXI_awvalid),
        .s_axi_bid(S_AXI_bid),
        .s_axi_bready(S_AXI_bready),
        .s_axi_bresp(S_AXI_bresp),
        .s_axi_bvalid(S_AXI_bvalid),
        .s_axi_rdata(S_AXI_rdata),
        .s_axi_rid(S_AXI_rid),
        .s_axi_rlast(S_AXI_rlast),
        .s_axi_rready(S_AXI_rready),
        .s_axi_rresp(S_AXI_rresp),
        .s_axi_rvalid(S_AXI_rvalid),
        .s_axi_wdata(S_AXI_wdata),
        .s_axi_wlast(S_AXI_wlast),
        .s_axi_wready(S_AXI_wready),
        .s_axi_wstrb(S_AXI_wstrb),
        .s_axi_wvalid(S_AXI_wvalid));
  system_ctrl_ic_imp_auto_pc_0 auto_pc
       (.aclk(S_ACLK),
        .aresetn(S_ARESETN),
        .m_axi_araddr(M_AXI_araddr),
        .m_axi_arprot(M_AXI_arprot),
        .m_axi_arready(M_AXI_arready),
        .m_axi_arvalid(M_AXI_arvalid),
        .m_axi_awaddr(M_AXI_awaddr),
        .m_axi_awprot(M_AXI_awprot),
        .m_axi_awready(M_AXI_awready),
        .m_axi_awvalid(M_AXI_awvalid),
        .m_axi_bready(M_AXI_bready),
        .m_axi_bresp(M_AXI_bresp),
        .m_axi_bvalid(M_AXI_bvalid),
        .m_axi_rdata(M_AXI_rdata),
        .m_axi_rready(M_AXI_rready),
        .m_axi_rresp(M_AXI_rresp),
        .m_axi_rvalid(M_AXI_rvalid),
        .m_axi_wdata(M_AXI_wdata),
        .m_axi_wready(M_AXI_wready),
        .m_axi_wstrb(M_AXI_wstrb),
        .m_axi_wvalid(M_AXI_wvalid),
        .s_axi_araddr(auto_ds_to_auto_pc_ARADDR),
        .s_axi_arburst(auto_ds_to_auto_pc_ARBURST),
        .s_axi_arcache(auto_ds_to_auto_pc_ARCACHE),
        .s_axi_arlen(auto_ds_to_auto_pc_ARLEN),
        .s_axi_arlock(auto_ds_to_auto_pc_ARLOCK),
        .s_axi_arprot(auto_ds_to_auto_pc_ARPROT),
        .s_axi_arqos(auto_ds_to_auto_pc_ARQOS),
        .s_axi_arready(auto_ds_to_auto_pc_ARREADY),
        .s_axi_arregion(auto_ds_to_auto_pc_ARREGION),
        .s_axi_arsize(auto_ds_to_auto_pc_ARSIZE),
        .s_axi_arvalid(auto_ds_to_auto_pc_ARVALID),
        .s_axi_awaddr(auto_ds_to_auto_pc_AWADDR),
        .s_axi_awburst(auto_ds_to_auto_pc_AWBURST),
        .s_axi_awcache(auto_ds_to_auto_pc_AWCACHE),
        .s_axi_awlen(auto_ds_to_auto_pc_AWLEN),
        .s_axi_awlock(auto_ds_to_auto_pc_AWLOCK),
        .s_axi_awprot(auto_ds_to_auto_pc_AWPROT),
        .s_axi_awqos(auto_ds_to_auto_pc_AWQOS),
        .s_axi_awready(auto_ds_to_auto_pc_AWREADY),
        .s_axi_awregion(auto_ds_to_auto_pc_AWREGION),
        .s_axi_awsize(auto_ds_to_auto_pc_AWSIZE),
        .s_axi_awvalid(auto_ds_to_auto_pc_AWVALID),
        .s_axi_bready(auto_ds_to_auto_pc_BREADY),
        .s_axi_bresp(auto_ds_to_auto_pc_BRESP),
        .s_axi_bvalid(auto_ds_to_auto_pc_BVALID),
        .s_axi_rdata(auto_ds_to_auto_pc_RDATA),
        .s_axi_rlast(auto_ds_to_auto_pc_RLAST),
        .s_axi_rready(auto_ds_to_auto_pc_RREADY),
        .s_axi_rresp(auto_ds_to_auto_pc_RRESP),
        .s_axi_rvalid(auto_ds_to_auto_pc_RVALID),
        .s_axi_wdata(auto_ds_to_auto_pc_WDATA),
        .s_axi_wlast(auto_ds_to_auto_pc_WLAST),
        .s_axi_wready(auto_ds_to_auto_pc_WREADY),
        .s_axi_wstrb(auto_ds_to_auto_pc_WSTRB),
        .s_axi_wvalid(auto_ds_to_auto_pc_WVALID));
endmodule

(* CORE_GENERATION_INFO = "system,IP_Integrator,{x_ipVendor=xilinx.com,x_ipLibrary=BlockDiagram,x_ipName=system,x_ipVersion=1.00.a,x_ipLanguage=VERILOG,numBlks=32,numReposBlks=25,numNonXlnxBlks=0,numHierBlks=7,maxHierDepth=0,numSysgenBlks=0,numHlsBlks=0,numHdlrefBlks=2,numPkgbdBlks=0,bdsource=USER,synth_mode=Hierarchical}" *) (* HW_HANDOFF = "system.hwdef" *) 
module system
   (UART_0_rxd,
    UART_0_txd,
    ddr4_rtl_0_act_n,
    ddr4_rtl_0_adr,
    ddr4_rtl_0_ba,
    ddr4_rtl_0_bg,
    ddr4_rtl_0_ck_c,
    ddr4_rtl_0_ck_t,
    ddr4_rtl_0_cke,
    ddr4_rtl_0_cs_n,
    ddr4_rtl_0_dm_n,
    ddr4_rtl_0_dq,
    ddr4_rtl_0_dqs_c,
    ddr4_rtl_0_dqs_t,
    ddr4_rtl_0_odt,
    ddr4_rtl_0_reset_n,
    ddr4_rtl_1_act_n,
    ddr4_rtl_1_adr,
    ddr4_rtl_1_ba,
    ddr4_rtl_1_bg,
    ddr4_rtl_1_ck_c,
    ddr4_rtl_1_ck_t,
    ddr4_rtl_1_cke,
    ddr4_rtl_1_cs_n,
    ddr4_rtl_1_dm_n,
    ddr4_rtl_1_dq,
    ddr4_rtl_1_dqs_c,
    ddr4_rtl_1_dqs_t,
    ddr4_rtl_1_odt,
    ddr4_rtl_1_reset_n,
    ddr_clk0_clk_n,
    ddr_clk0_clk_p,
    ddr_clk1_clk_n,
    ddr_clk1_clk_p,
    i_rgmii_rx_ctl_n,
    i_rgmii_rx_ctl_p,
    i_rgmii_rxc_n,
    i_rgmii_rxc_p,
    i_rgmii_rxd_n,
    i_rgmii_rxd_p,
    o_rgmii_tx_ctl_n,
    o_rgmii_tx_ctl_p,
    o_rgmii_txc_n,
    o_rgmii_txc_p,
    o_rgmii_txd_n,
    o_rgmii_txd_p);
  (* X_INTERFACE_INFO = "xilinx.com:interface:uart:1.0 UART_0 RxD" *) (* X_INTERFACE_MODE = "Master" *) input UART_0_rxd;
  (* X_INTERFACE_INFO = "xilinx.com:interface:uart:1.0 UART_0 TxD" *) output UART_0_txd;
  (* X_INTERFACE_INFO = "xilinx.com:interface:ddr4:1.0 ddr4_rtl_0 ACT_N" *) (* X_INTERFACE_MODE = "Master" *) (* X_INTERFACE_PARAMETER = "XIL_INTERFACENAME ddr4_rtl_0, AXI_ARBITRATION_SCHEME RD_PRI_REG, BURST_LENGTH 8, CAN_DEBUG false, CAS_LATENCY 17, CAS_WRITE_LATENCY 12, CS_ENABLED true, CUSTOM_PARTS no_file_loaded, DATA_MASK_ENABLED DM_NO_DBI, DATA_WIDTH 64, MEMORY_PART MT40A1G16RC-062E, MEMORY_TYPE Components, MEM_ADDR_MAP ROW_COLUMN_BANK_INTLV, SLOT Single, TIMEPERIOD_PS 833" *) output ddr4_rtl_0_act_n;
  (* X_INTERFACE_INFO = "xilinx.com:interface:ddr4:1.0 ddr4_rtl_0 ADR" *) output [16:0]ddr4_rtl_0_adr;
  (* X_INTERFACE_INFO = "xilinx.com:interface:ddr4:1.0 ddr4_rtl_0 BA" *) output [1:0]ddr4_rtl_0_ba;
  (* X_INTERFACE_INFO = "xilinx.com:interface:ddr4:1.0 ddr4_rtl_0 BG" *) output [0:0]ddr4_rtl_0_bg;
  (* X_INTERFACE_INFO = "xilinx.com:interface:ddr4:1.0 ddr4_rtl_0 CK_C" *) output [0:0]ddr4_rtl_0_ck_c;
  (* X_INTERFACE_INFO = "xilinx.com:interface:ddr4:1.0 ddr4_rtl_0 CK_T" *) output [0:0]ddr4_rtl_0_ck_t;
  (* X_INTERFACE_INFO = "xilinx.com:interface:ddr4:1.0 ddr4_rtl_0 CKE" *) output [0:0]ddr4_rtl_0_cke;
  (* X_INTERFACE_INFO = "xilinx.com:interface:ddr4:1.0 ddr4_rtl_0 CS_N" *) output [0:0]ddr4_rtl_0_cs_n;
  (* X_INTERFACE_INFO = "xilinx.com:interface:ddr4:1.0 ddr4_rtl_0 DM_N" *) inout [7:0]ddr4_rtl_0_dm_n;
  (* X_INTERFACE_INFO = "xilinx.com:interface:ddr4:1.0 ddr4_rtl_0 DQ" *) inout [63:0]ddr4_rtl_0_dq;
  (* X_INTERFACE_INFO = "xilinx.com:interface:ddr4:1.0 ddr4_rtl_0 DQS_C" *) inout [7:0]ddr4_rtl_0_dqs_c;
  (* X_INTERFACE_INFO = "xilinx.com:interface:ddr4:1.0 ddr4_rtl_0 DQS_T" *) inout [7:0]ddr4_rtl_0_dqs_t;
  (* X_INTERFACE_INFO = "xilinx.com:interface:ddr4:1.0 ddr4_rtl_0 ODT" *) output [0:0]ddr4_rtl_0_odt;
  (* X_INTERFACE_INFO = "xilinx.com:interface:ddr4:1.0 ddr4_rtl_0 RESET_N" *) output ddr4_rtl_0_reset_n;
  (* X_INTERFACE_INFO = "xilinx.com:interface:ddr4:1.0 ddr4_rtl_1 ACT_N" *) (* X_INTERFACE_MODE = "Master" *) (* X_INTERFACE_PARAMETER = "XIL_INTERFACENAME ddr4_rtl_1, AXI_ARBITRATION_SCHEME RD_PRI_REG, BURST_LENGTH 8, CAN_DEBUG false, CAS_LATENCY 17, CAS_WRITE_LATENCY 12, CS_ENABLED true, CUSTOM_PARTS no_file_loaded, DATA_MASK_ENABLED DM_NO_DBI, DATA_WIDTH 64, MEMORY_PART MT40A1G16RC-062E, MEMORY_TYPE Components, MEM_ADDR_MAP ROW_COLUMN_BANK_INTLV, SLOT Single, TIMEPERIOD_PS 833" *) output ddr4_rtl_1_act_n;
  (* X_INTERFACE_INFO = "xilinx.com:interface:ddr4:1.0 ddr4_rtl_1 ADR" *) output [16:0]ddr4_rtl_1_adr;
  (* X_INTERFACE_INFO = "xilinx.com:interface:ddr4:1.0 ddr4_rtl_1 BA" *) output [1:0]ddr4_rtl_1_ba;
  (* X_INTERFACE_INFO = "xilinx.com:interface:ddr4:1.0 ddr4_rtl_1 BG" *) output [0:0]ddr4_rtl_1_bg;
  (* X_INTERFACE_INFO = "xilinx.com:interface:ddr4:1.0 ddr4_rtl_1 CK_C" *) output [0:0]ddr4_rtl_1_ck_c;
  (* X_INTERFACE_INFO = "xilinx.com:interface:ddr4:1.0 ddr4_rtl_1 CK_T" *) output [0:0]ddr4_rtl_1_ck_t;
  (* X_INTERFACE_INFO = "xilinx.com:interface:ddr4:1.0 ddr4_rtl_1 CKE" *) output [0:0]ddr4_rtl_1_cke;
  (* X_INTERFACE_INFO = "xilinx.com:interface:ddr4:1.0 ddr4_rtl_1 CS_N" *) output [0:0]ddr4_rtl_1_cs_n;
  (* X_INTERFACE_INFO = "xilinx.com:interface:ddr4:1.0 ddr4_rtl_1 DM_N" *) inout [7:0]ddr4_rtl_1_dm_n;
  (* X_INTERFACE_INFO = "xilinx.com:interface:ddr4:1.0 ddr4_rtl_1 DQ" *) inout [63:0]ddr4_rtl_1_dq;
  (* X_INTERFACE_INFO = "xilinx.com:interface:ddr4:1.0 ddr4_rtl_1 DQS_C" *) inout [7:0]ddr4_rtl_1_dqs_c;
  (* X_INTERFACE_INFO = "xilinx.com:interface:ddr4:1.0 ddr4_rtl_1 DQS_T" *) inout [7:0]ddr4_rtl_1_dqs_t;
  (* X_INTERFACE_INFO = "xilinx.com:interface:ddr4:1.0 ddr4_rtl_1 ODT" *) output [0:0]ddr4_rtl_1_odt;
  (* X_INTERFACE_INFO = "xilinx.com:interface:ddr4:1.0 ddr4_rtl_1 RESET_N" *) output ddr4_rtl_1_reset_n;
  (* X_INTERFACE_INFO = "xilinx.com:interface:diff_clock:1.0 ddr_clk0 CLK_N" *) (* X_INTERFACE_MODE = "Slave" *) (* X_INTERFACE_PARAMETER = "XIL_INTERFACENAME ddr_clk0, CAN_DEBUG false, FREQ_HZ 100000000" *) input ddr_clk0_clk_n;
  (* X_INTERFACE_INFO = "xilinx.com:interface:diff_clock:1.0 ddr_clk0 CLK_P" *) input ddr_clk0_clk_p;
  (* X_INTERFACE_INFO = "xilinx.com:interface:diff_clock:1.0 ddr_clk1 CLK_N" *) (* X_INTERFACE_MODE = "Slave" *) (* X_INTERFACE_PARAMETER = "XIL_INTERFACENAME ddr_clk1, CAN_DEBUG false, FREQ_HZ 100000000" *) input ddr_clk1_clk_n;
  (* X_INTERFACE_INFO = "xilinx.com:interface:diff_clock:1.0 ddr_clk1 CLK_P" *) input ddr_clk1_clk_p;
  input i_rgmii_rx_ctl_n;
  input i_rgmii_rx_ctl_p;
  input i_rgmii_rxc_n;
  input i_rgmii_rxc_p;
  input [3:0]i_rgmii_rxd_n;
  input [3:0]i_rgmii_rxd_p;
  output o_rgmii_tx_ctl_n;
  output o_rgmii_tx_ctl_p;
  output o_rgmii_txc_n;
  output o_rgmii_txc_p;
  output [3:0]o_rgmii_txd_n;
  output [3:0]o_rgmii_txd_p;

  wire UART_0_rxd;
  wire UART_0_txd;
  wire [39:0]airtllm_v3_m_axi_hp0_ARADDR;
  wire [1:0]airtllm_v3_m_axi_hp0_ARBURST;
  wire [3:0]airtllm_v3_m_axi_hp0_ARCACHE;
  wire [5:0]airtllm_v3_m_axi_hp0_ARID;
  wire [7:0]airtllm_v3_m_axi_hp0_ARLEN;
  wire airtllm_v3_m_axi_hp0_ARLOCK;
  wire [2:0]airtllm_v3_m_axi_hp0_ARPROT;
  wire [3:0]airtllm_v3_m_axi_hp0_ARQOS;
  wire airtllm_v3_m_axi_hp0_ARREADY;
  wire [2:0]airtllm_v3_m_axi_hp0_ARSIZE;
  wire airtllm_v3_m_axi_hp0_ARVALID;
  wire [39:0]airtllm_v3_m_axi_hp0_AWADDR;
  wire [1:0]airtllm_v3_m_axi_hp0_AWBURST;
  wire [3:0]airtllm_v3_m_axi_hp0_AWCACHE;
  wire [5:0]airtllm_v3_m_axi_hp0_AWID;
  wire [7:0]airtllm_v3_m_axi_hp0_AWLEN;
  wire airtllm_v3_m_axi_hp0_AWLOCK;
  wire [2:0]airtllm_v3_m_axi_hp0_AWPROT;
  wire [3:0]airtllm_v3_m_axi_hp0_AWQOS;
  wire airtllm_v3_m_axi_hp0_AWREADY;
  wire [2:0]airtllm_v3_m_axi_hp0_AWSIZE;
  wire airtllm_v3_m_axi_hp0_AWVALID;
  wire [5:0]airtllm_v3_m_axi_hp0_BID;
  wire airtllm_v3_m_axi_hp0_BREADY;
  wire [1:0]airtllm_v3_m_axi_hp0_BRESP;
  wire airtllm_v3_m_axi_hp0_BVALID;
  wire [127:0]airtllm_v3_m_axi_hp0_RDATA;
  wire [5:0]airtllm_v3_m_axi_hp0_RID;
  wire airtllm_v3_m_axi_hp0_RLAST;
  wire airtllm_v3_m_axi_hp0_RREADY;
  wire [1:0]airtllm_v3_m_axi_hp0_RRESP;
  wire airtllm_v3_m_axi_hp0_RVALID;
  wire [127:0]airtllm_v3_m_axi_hp0_WDATA;
  wire airtllm_v3_m_axi_hp0_WLAST;
  wire airtllm_v3_m_axi_hp0_WREADY;
  wire [15:0]airtllm_v3_m_axi_hp0_WSTRB;
  wire airtllm_v3_m_axi_hp0_WVALID;
  wire [39:0]airtllm_v3_m_axi_hp1_ARADDR;
  wire [1:0]airtllm_v3_m_axi_hp1_ARBURST;
  wire [3:0]airtllm_v3_m_axi_hp1_ARCACHE;
  wire [5:0]airtllm_v3_m_axi_hp1_ARID;
  wire [7:0]airtllm_v3_m_axi_hp1_ARLEN;
  wire airtllm_v3_m_axi_hp1_ARLOCK;
  wire [2:0]airtllm_v3_m_axi_hp1_ARPROT;
  wire [3:0]airtllm_v3_m_axi_hp1_ARQOS;
  wire airtllm_v3_m_axi_hp1_ARREADY;
  wire [2:0]airtllm_v3_m_axi_hp1_ARSIZE;
  wire airtllm_v3_m_axi_hp1_ARVALID;
  wire [39:0]airtllm_v3_m_axi_hp1_AWADDR;
  wire [1:0]airtllm_v3_m_axi_hp1_AWBURST;
  wire [3:0]airtllm_v3_m_axi_hp1_AWCACHE;
  wire [5:0]airtllm_v3_m_axi_hp1_AWID;
  wire [7:0]airtllm_v3_m_axi_hp1_AWLEN;
  wire airtllm_v3_m_axi_hp1_AWLOCK;
  wire [2:0]airtllm_v3_m_axi_hp1_AWPROT;
  wire [3:0]airtllm_v3_m_axi_hp1_AWQOS;
  wire airtllm_v3_m_axi_hp1_AWREADY;
  wire [2:0]airtllm_v3_m_axi_hp1_AWSIZE;
  wire airtllm_v3_m_axi_hp1_AWVALID;
  wire [5:0]airtllm_v3_m_axi_hp1_BID;
  wire airtllm_v3_m_axi_hp1_BREADY;
  wire [1:0]airtllm_v3_m_axi_hp1_BRESP;
  wire airtllm_v3_m_axi_hp1_BVALID;
  wire [127:0]airtllm_v3_m_axi_hp1_RDATA;
  wire [5:0]airtllm_v3_m_axi_hp1_RID;
  wire airtllm_v3_m_axi_hp1_RLAST;
  wire airtllm_v3_m_axi_hp1_RREADY;
  wire [1:0]airtllm_v3_m_axi_hp1_RRESP;
  wire airtllm_v3_m_axi_hp1_RVALID;
  wire [127:0]airtllm_v3_m_axi_hp1_WDATA;
  wire airtllm_v3_m_axi_hp1_WLAST;
  wire airtllm_v3_m_axi_hp1_WREADY;
  wire [15:0]airtllm_v3_m_axi_hp1_WSTRB;
  wire airtllm_v3_m_axi_hp1_WVALID;
  wire [39:0]airtllm_v3_m_axi_hp2_ARADDR;
  wire [1:0]airtllm_v3_m_axi_hp2_ARBURST;
  wire [3:0]airtllm_v3_m_axi_hp2_ARCACHE;
  wire [5:0]airtllm_v3_m_axi_hp2_ARID;
  wire [7:0]airtllm_v3_m_axi_hp2_ARLEN;
  wire airtllm_v3_m_axi_hp2_ARLOCK;
  wire [2:0]airtllm_v3_m_axi_hp2_ARPROT;
  wire [3:0]airtllm_v3_m_axi_hp2_ARQOS;
  wire airtllm_v3_m_axi_hp2_ARREADY;
  wire [2:0]airtllm_v3_m_axi_hp2_ARSIZE;
  wire airtllm_v3_m_axi_hp2_ARVALID;
  wire [39:0]airtllm_v3_m_axi_hp2_AWADDR;
  wire [1:0]airtllm_v3_m_axi_hp2_AWBURST;
  wire [3:0]airtllm_v3_m_axi_hp2_AWCACHE;
  wire [5:0]airtllm_v3_m_axi_hp2_AWID;
  wire [7:0]airtllm_v3_m_axi_hp2_AWLEN;
  wire airtllm_v3_m_axi_hp2_AWLOCK;
  wire [2:0]airtllm_v3_m_axi_hp2_AWPROT;
  wire [3:0]airtllm_v3_m_axi_hp2_AWQOS;
  wire airtllm_v3_m_axi_hp2_AWREADY;
  wire [2:0]airtllm_v3_m_axi_hp2_AWSIZE;
  wire airtllm_v3_m_axi_hp2_AWVALID;
  wire [5:0]airtllm_v3_m_axi_hp2_BID;
  wire airtllm_v3_m_axi_hp2_BREADY;
  wire [1:0]airtllm_v3_m_axi_hp2_BRESP;
  wire airtllm_v3_m_axi_hp2_BVALID;
  wire [127:0]airtllm_v3_m_axi_hp2_RDATA;
  wire [5:0]airtllm_v3_m_axi_hp2_RID;
  wire airtllm_v3_m_axi_hp2_RLAST;
  wire airtllm_v3_m_axi_hp2_RREADY;
  wire [1:0]airtllm_v3_m_axi_hp2_RRESP;
  wire airtllm_v3_m_axi_hp2_RVALID;
  wire [127:0]airtllm_v3_m_axi_hp2_WDATA;
  wire airtllm_v3_m_axi_hp2_WLAST;
  wire airtllm_v3_m_axi_hp2_WREADY;
  wire [15:0]airtllm_v3_m_axi_hp2_WSTRB;
  wire airtllm_v3_m_axi_hp2_WVALID;
  wire [39:0]airtllm_v3_m_axi_hp3_ARADDR;
  wire [1:0]airtllm_v3_m_axi_hp3_ARBURST;
  wire [3:0]airtllm_v3_m_axi_hp3_ARCACHE;
  wire [5:0]airtllm_v3_m_axi_hp3_ARID;
  wire [7:0]airtllm_v3_m_axi_hp3_ARLEN;
  wire airtllm_v3_m_axi_hp3_ARLOCK;
  wire [2:0]airtllm_v3_m_axi_hp3_ARPROT;
  wire [3:0]airtllm_v3_m_axi_hp3_ARQOS;
  wire airtllm_v3_m_axi_hp3_ARREADY;
  wire [2:0]airtllm_v3_m_axi_hp3_ARSIZE;
  wire airtllm_v3_m_axi_hp3_ARVALID;
  wire [39:0]airtllm_v3_m_axi_hp3_AWADDR;
  wire [1:0]airtllm_v3_m_axi_hp3_AWBURST;
  wire [3:0]airtllm_v3_m_axi_hp3_AWCACHE;
  wire [5:0]airtllm_v3_m_axi_hp3_AWID;
  wire [7:0]airtllm_v3_m_axi_hp3_AWLEN;
  wire airtllm_v3_m_axi_hp3_AWLOCK;
  wire [2:0]airtllm_v3_m_axi_hp3_AWPROT;
  wire [3:0]airtllm_v3_m_axi_hp3_AWQOS;
  wire airtllm_v3_m_axi_hp3_AWREADY;
  wire [2:0]airtllm_v3_m_axi_hp3_AWSIZE;
  wire airtllm_v3_m_axi_hp3_AWVALID;
  wire [5:0]airtllm_v3_m_axi_hp3_BID;
  wire airtllm_v3_m_axi_hp3_BREADY;
  wire [1:0]airtllm_v3_m_axi_hp3_BRESP;
  wire airtllm_v3_m_axi_hp3_BVALID;
  wire [127:0]airtllm_v3_m_axi_hp3_RDATA;
  wire [5:0]airtllm_v3_m_axi_hp3_RID;
  wire airtllm_v3_m_axi_hp3_RLAST;
  wire airtllm_v3_m_axi_hp3_RREADY;
  wire [1:0]airtllm_v3_m_axi_hp3_RRESP;
  wire airtllm_v3_m_axi_hp3_RVALID;
  wire [127:0]airtllm_v3_m_axi_hp3_WDATA;
  wire airtllm_v3_m_axi_hp3_WLAST;
  wire airtllm_v3_m_axi_hp3_WREADY;
  wire [15:0]airtllm_v3_m_axi_hp3_WSTRB;
  wire airtllm_v3_m_axi_hp3_WVALID;
  wire [32:0]airtllm_v3_m_axi_mig0_ARADDR;
  wire [1:0]airtllm_v3_m_axi_mig0_ARBURST;
  wire [3:0]airtllm_v3_m_axi_mig0_ARCACHE;
  wire [3:0]airtllm_v3_m_axi_mig0_ARID;
  wire [7:0]airtllm_v3_m_axi_mig0_ARLEN;
  wire airtllm_v3_m_axi_mig0_ARLOCK;
  wire [2:0]airtllm_v3_m_axi_mig0_ARPROT;
  wire [3:0]airtllm_v3_m_axi_mig0_ARQOS;
  wire airtllm_v3_m_axi_mig0_ARREADY;
  wire [2:0]airtllm_v3_m_axi_mig0_ARSIZE;
  wire airtllm_v3_m_axi_mig0_ARVALID;
  wire [32:0]airtllm_v3_m_axi_mig0_AWADDR;
  wire [1:0]airtllm_v3_m_axi_mig0_AWBURST;
  wire [3:0]airtllm_v3_m_axi_mig0_AWCACHE;
  wire [3:0]airtllm_v3_m_axi_mig0_AWID;
  wire [7:0]airtllm_v3_m_axi_mig0_AWLEN;
  wire airtllm_v3_m_axi_mig0_AWLOCK;
  wire [2:0]airtllm_v3_m_axi_mig0_AWPROT;
  wire [3:0]airtllm_v3_m_axi_mig0_AWQOS;
  wire airtllm_v3_m_axi_mig0_AWREADY;
  wire [2:0]airtllm_v3_m_axi_mig0_AWSIZE;
  wire airtllm_v3_m_axi_mig0_AWVALID;
  wire [3:0]airtllm_v3_m_axi_mig0_BID;
  wire airtllm_v3_m_axi_mig0_BREADY;
  wire [1:0]airtllm_v3_m_axi_mig0_BRESP;
  wire airtllm_v3_m_axi_mig0_BVALID;
  wire [511:0]airtllm_v3_m_axi_mig0_RDATA;
  wire [3:0]airtllm_v3_m_axi_mig0_RID;
  wire airtllm_v3_m_axi_mig0_RLAST;
  wire airtllm_v3_m_axi_mig0_RREADY;
  wire [1:0]airtllm_v3_m_axi_mig0_RRESP;
  wire airtllm_v3_m_axi_mig0_RVALID;
  wire [511:0]airtllm_v3_m_axi_mig0_WDATA;
  wire airtllm_v3_m_axi_mig0_WLAST;
  wire airtllm_v3_m_axi_mig0_WREADY;
  wire [63:0]airtllm_v3_m_axi_mig0_WSTRB;
  wire airtllm_v3_m_axi_mig0_WVALID;
  wire [32:0]airtllm_v3_m_axi_mig1_ARADDR;
  wire [1:0]airtllm_v3_m_axi_mig1_ARBURST;
  wire [3:0]airtllm_v3_m_axi_mig1_ARCACHE;
  wire [3:0]airtllm_v3_m_axi_mig1_ARID;
  wire [7:0]airtllm_v3_m_axi_mig1_ARLEN;
  wire airtllm_v3_m_axi_mig1_ARLOCK;
  wire [2:0]airtllm_v3_m_axi_mig1_ARPROT;
  wire [3:0]airtllm_v3_m_axi_mig1_ARQOS;
  wire airtllm_v3_m_axi_mig1_ARREADY;
  wire [2:0]airtllm_v3_m_axi_mig1_ARSIZE;
  wire airtllm_v3_m_axi_mig1_ARVALID;
  wire [32:0]airtllm_v3_m_axi_mig1_AWADDR;
  wire [1:0]airtllm_v3_m_axi_mig1_AWBURST;
  wire [3:0]airtllm_v3_m_axi_mig1_AWCACHE;
  wire [3:0]airtllm_v3_m_axi_mig1_AWID;
  wire [7:0]airtllm_v3_m_axi_mig1_AWLEN;
  wire airtllm_v3_m_axi_mig1_AWLOCK;
  wire [2:0]airtllm_v3_m_axi_mig1_AWPROT;
  wire [3:0]airtllm_v3_m_axi_mig1_AWQOS;
  wire airtllm_v3_m_axi_mig1_AWREADY;
  wire [2:0]airtllm_v3_m_axi_mig1_AWSIZE;
  wire airtllm_v3_m_axi_mig1_AWVALID;
  wire [3:0]airtllm_v3_m_axi_mig1_BID;
  wire airtllm_v3_m_axi_mig1_BREADY;
  wire [1:0]airtllm_v3_m_axi_mig1_BRESP;
  wire airtllm_v3_m_axi_mig1_BVALID;
  wire [511:0]airtllm_v3_m_axi_mig1_RDATA;
  wire [3:0]airtllm_v3_m_axi_mig1_RID;
  wire airtllm_v3_m_axi_mig1_RLAST;
  wire airtllm_v3_m_axi_mig1_RREADY;
  wire [1:0]airtllm_v3_m_axi_mig1_RRESP;
  wire airtllm_v3_m_axi_mig1_RVALID;
  wire [511:0]airtllm_v3_m_axi_mig1_WDATA;
  wire airtllm_v3_m_axi_mig1_WLAST;
  wire airtllm_v3_m_axi_mig1_WREADY;
  wire [63:0]airtllm_v3_m_axi_mig1_WSTRB;
  wire airtllm_v3_m_axi_mig1_WVALID;
  wire airtllm_v3_o_irq_q;
  wire axi_intc_0_irq;
  wire axi_uartlite_0_interrupt;
  wire clk_wiz_hp_clk_hp;
  wire clk_wiz_hp_locked;
  wire clk_wiz_lvds_clk_tx_125m;
  wire clk_wiz_lvds_clk_tx_125m_quad;
  wire clk_wiz_lvds_locked;
  wire [0:0]const0_dout;
  wire [1:0]const0_lvds_2b_dout;
  wire [0:0]const1_dout;
  wire [15:0]ctrl_ic_M00_AXI_ARADDR;
  wire [2:0]ctrl_ic_M00_AXI_ARPROT;
  wire ctrl_ic_M00_AXI_ARREADY;
  wire ctrl_ic_M00_AXI_ARVALID;
  wire [15:0]ctrl_ic_M00_AXI_AWADDR;
  wire [2:0]ctrl_ic_M00_AXI_AWPROT;
  wire ctrl_ic_M00_AXI_AWREADY;
  wire ctrl_ic_M00_AXI_AWVALID;
  wire ctrl_ic_M00_AXI_BREADY;
  wire [1:0]ctrl_ic_M00_AXI_BRESP;
  wire ctrl_ic_M00_AXI_BVALID;
  wire [31:0]ctrl_ic_M00_AXI_RDATA;
  wire ctrl_ic_M00_AXI_RREADY;
  wire [1:0]ctrl_ic_M00_AXI_RRESP;
  wire ctrl_ic_M00_AXI_RVALID;
  wire [31:0]ctrl_ic_M00_AXI_WDATA;
  wire ctrl_ic_M00_AXI_WREADY;
  wire [3:0]ctrl_ic_M00_AXI_WSTRB;
  wire ctrl_ic_M00_AXI_WVALID;
  wire [39:0]ctrl_ic_M01_AXI_ARADDR;
  wire ctrl_ic_M01_AXI_ARREADY;
  wire [0:0]ctrl_ic_M01_AXI_ARVALID;
  wire [39:0]ctrl_ic_M01_AXI_AWADDR;
  wire ctrl_ic_M01_AXI_AWREADY;
  wire [0:0]ctrl_ic_M01_AXI_AWVALID;
  wire [0:0]ctrl_ic_M01_AXI_BREADY;
  wire [1:0]ctrl_ic_M01_AXI_BRESP;
  wire ctrl_ic_M01_AXI_BVALID;
  wire [31:0]ctrl_ic_M01_AXI_RDATA;
  wire [0:0]ctrl_ic_M01_AXI_RREADY;
  wire [1:0]ctrl_ic_M01_AXI_RRESP;
  wire ctrl_ic_M01_AXI_RVALID;
  wire [31:0]ctrl_ic_M01_AXI_WDATA;
  wire ctrl_ic_M01_AXI_WREADY;
  wire [3:0]ctrl_ic_M01_AXI_WSTRB;
  wire [0:0]ctrl_ic_M01_AXI_WVALID;
  wire [39:0]ctrl_ic_M02_AXI_ARADDR;
  wire ctrl_ic_M02_AXI_ARREADY;
  wire [0:0]ctrl_ic_M02_AXI_ARVALID;
  wire [39:0]ctrl_ic_M02_AXI_AWADDR;
  wire ctrl_ic_M02_AXI_AWREADY;
  wire [0:0]ctrl_ic_M02_AXI_AWVALID;
  wire [0:0]ctrl_ic_M02_AXI_BREADY;
  wire [1:0]ctrl_ic_M02_AXI_BRESP;
  wire ctrl_ic_M02_AXI_BVALID;
  wire [31:0]ctrl_ic_M02_AXI_RDATA;
  wire [0:0]ctrl_ic_M02_AXI_RREADY;
  wire [1:0]ctrl_ic_M02_AXI_RRESP;
  wire ctrl_ic_M02_AXI_RVALID;
  wire [31:0]ctrl_ic_M02_AXI_WDATA;
  wire ctrl_ic_M02_AXI_WREADY;
  wire [3:0]ctrl_ic_M02_AXI_WSTRB;
  wire [0:0]ctrl_ic_M02_AXI_WVALID;
  wire [39:0]ctrl_ic_M03_AXI_ARADDR;
  wire ctrl_ic_M03_AXI_ARREADY;
  wire [0:0]ctrl_ic_M03_AXI_ARVALID;
  wire [39:0]ctrl_ic_M03_AXI_AWADDR;
  wire ctrl_ic_M03_AXI_AWREADY;
  wire [0:0]ctrl_ic_M03_AXI_AWVALID;
  wire [0:0]ctrl_ic_M03_AXI_BREADY;
  wire [1:0]ctrl_ic_M03_AXI_BRESP;
  wire ctrl_ic_M03_AXI_BVALID;
  wire [31:0]ctrl_ic_M03_AXI_RDATA;
  wire [0:0]ctrl_ic_M03_AXI_RREADY;
  wire [1:0]ctrl_ic_M03_AXI_RRESP;
  wire ctrl_ic_M03_AXI_RVALID;
  wire [31:0]ctrl_ic_M03_AXI_WDATA;
  wire ctrl_ic_M03_AXI_WREADY;
  wire [3:0]ctrl_ic_M03_AXI_WSTRB;
  wire [0:0]ctrl_ic_M03_AXI_WVALID;
  wire [39:0]ctrl_ic_M04_AXI_ARADDR;
  wire [2:0]ctrl_ic_M04_AXI_ARPROT;
  wire ctrl_ic_M04_AXI_ARREADY;
  wire [0:0]ctrl_ic_M04_AXI_ARVALID;
  wire [39:0]ctrl_ic_M04_AXI_AWADDR;
  wire [2:0]ctrl_ic_M04_AXI_AWPROT;
  wire ctrl_ic_M04_AXI_AWREADY;
  wire [0:0]ctrl_ic_M04_AXI_AWVALID;
  wire [0:0]ctrl_ic_M04_AXI_BREADY;
  wire [1:0]ctrl_ic_M04_AXI_BRESP;
  wire ctrl_ic_M04_AXI_BVALID;
  wire [31:0]ctrl_ic_M04_AXI_RDATA;
  wire [0:0]ctrl_ic_M04_AXI_RREADY;
  wire [1:0]ctrl_ic_M04_AXI_RRESP;
  wire ctrl_ic_M04_AXI_RVALID;
  wire [31:0]ctrl_ic_M04_AXI_WDATA;
  wire ctrl_ic_M04_AXI_WREADY;
  wire [3:0]ctrl_ic_M04_AXI_WSTRB;
  wire [0:0]ctrl_ic_M04_AXI_WVALID;
  wire ddr4_0_c0_ddr4_ui_clk;
  wire ddr4_0_c0_ddr4_ui_clk_sync_rst;
  wire ddr4_0_c0_init_calib_complete;
  wire ddr4_1_c0_ddr4_ui_clk;
  wire ddr4_1_c0_ddr4_ui_clk_sync_rst;
  wire ddr4_1_c0_init_calib_complete;
  wire ddr4_rtl_0_act_n;
  wire [16:0]ddr4_rtl_0_adr;
  wire [1:0]ddr4_rtl_0_ba;
  wire [0:0]ddr4_rtl_0_bg;
  wire [0:0]ddr4_rtl_0_ck_c;
  wire [0:0]ddr4_rtl_0_ck_t;
  wire [0:0]ddr4_rtl_0_cke;
  wire [0:0]ddr4_rtl_0_cs_n;
  wire [7:0]ddr4_rtl_0_dm_n;
  wire [63:0]ddr4_rtl_0_dq;
  wire [7:0]ddr4_rtl_0_dqs_c;
  wire [7:0]ddr4_rtl_0_dqs_t;
  wire [0:0]ddr4_rtl_0_odt;
  wire ddr4_rtl_0_reset_n;
  wire ddr4_rtl_1_act_n;
  wire [16:0]ddr4_rtl_1_adr;
  wire [1:0]ddr4_rtl_1_ba;
  wire [0:0]ddr4_rtl_1_bg;
  wire [0:0]ddr4_rtl_1_ck_c;
  wire [0:0]ddr4_rtl_1_ck_t;
  wire [0:0]ddr4_rtl_1_cke;
  wire [0:0]ddr4_rtl_1_cs_n;
  wire [7:0]ddr4_rtl_1_dm_n;
  wire [63:0]ddr4_rtl_1_dq;
  wire [7:0]ddr4_rtl_1_dqs_c;
  wire [7:0]ddr4_rtl_1_dqs_t;
  wire [0:0]ddr4_rtl_1_odt;
  wire ddr4_rtl_1_reset_n;
  wire ddr_clk0_clk_n;
  wire ddr_clk0_clk_p;
  wire ddr_clk1_clk_n;
  wire ddr_clk1_clk_p;
  wire i_rgmii_rx_ctl_n;
  wire i_rgmii_rx_ctl_p;
  wire i_rgmii_rxc_n;
  wire i_rgmii_rxc_p;
  wire [3:0]i_rgmii_rxd_n;
  wire [3:0]i_rgmii_rxd_p;
  wire [1:0]irq_concat_dout;
  wire o_rgmii_tx_ctl_n;
  wire o_rgmii_tx_ctl_p;
  wire o_rgmii_txc_n;
  wire o_rgmii_txc_p;
  wire [3:0]o_rgmii_txd_n;
  wire [3:0]o_rgmii_txd_p;
  wire [0:0]ps_reset_inv_Res;
  wire rgmii_lvds_bridge_0_o_clk_rx;
  wire rgmii_lvds_bridge_0_o_ps_gmii_col;
  wire rgmii_lvds_bridge_0_o_ps_gmii_crs;
  wire rgmii_lvds_bridge_0_o_ps_gmii_rx_dv;
  wire rgmii_lvds_bridge_0_o_ps_gmii_rx_er;
  wire [7:0]rgmii_lvds_bridge_0_o_ps_gmii_rxd;
  wire [0:0]rst_100_peripheral_aresetn;
  wire [0:0]rst_125_peripheral_aresetn;
  wire [0:0]rst_hp_peripheral_aresetn;
  wire [0:0]rst_mig0_peripheral_aresetn;
  wire [0:0]rst_mig1_peripheral_aresetn;
  wire [1:0]status_concat_dout;
  wire [39:0]zynq_ultra_ps_e_0_M_AXI_HPM0_FPD_ARADDR;
  wire [1:0]zynq_ultra_ps_e_0_M_AXI_HPM0_FPD_ARBURST;
  wire [3:0]zynq_ultra_ps_e_0_M_AXI_HPM0_FPD_ARCACHE;
  wire [15:0]zynq_ultra_ps_e_0_M_AXI_HPM0_FPD_ARID;
  wire [7:0]zynq_ultra_ps_e_0_M_AXI_HPM0_FPD_ARLEN;
  wire zynq_ultra_ps_e_0_M_AXI_HPM0_FPD_ARLOCK;
  wire [2:0]zynq_ultra_ps_e_0_M_AXI_HPM0_FPD_ARPROT;
  wire [3:0]zynq_ultra_ps_e_0_M_AXI_HPM0_FPD_ARQOS;
  wire zynq_ultra_ps_e_0_M_AXI_HPM0_FPD_ARREADY;
  wire [2:0]zynq_ultra_ps_e_0_M_AXI_HPM0_FPD_ARSIZE;
  wire zynq_ultra_ps_e_0_M_AXI_HPM0_FPD_ARVALID;
  wire [39:0]zynq_ultra_ps_e_0_M_AXI_HPM0_FPD_AWADDR;
  wire [1:0]zynq_ultra_ps_e_0_M_AXI_HPM0_FPD_AWBURST;
  wire [3:0]zynq_ultra_ps_e_0_M_AXI_HPM0_FPD_AWCACHE;
  wire [15:0]zynq_ultra_ps_e_0_M_AXI_HPM0_FPD_AWID;
  wire [7:0]zynq_ultra_ps_e_0_M_AXI_HPM0_FPD_AWLEN;
  wire zynq_ultra_ps_e_0_M_AXI_HPM0_FPD_AWLOCK;
  wire [2:0]zynq_ultra_ps_e_0_M_AXI_HPM0_FPD_AWPROT;
  wire [3:0]zynq_ultra_ps_e_0_M_AXI_HPM0_FPD_AWQOS;
  wire zynq_ultra_ps_e_0_M_AXI_HPM0_FPD_AWREADY;
  wire [2:0]zynq_ultra_ps_e_0_M_AXI_HPM0_FPD_AWSIZE;
  wire zynq_ultra_ps_e_0_M_AXI_HPM0_FPD_AWVALID;
  wire [15:0]zynq_ultra_ps_e_0_M_AXI_HPM0_FPD_BID;
  wire zynq_ultra_ps_e_0_M_AXI_HPM0_FPD_BREADY;
  wire [1:0]zynq_ultra_ps_e_0_M_AXI_HPM0_FPD_BRESP;
  wire zynq_ultra_ps_e_0_M_AXI_HPM0_FPD_BVALID;
  wire [127:0]zynq_ultra_ps_e_0_M_AXI_HPM0_FPD_RDATA;
  wire [15:0]zynq_ultra_ps_e_0_M_AXI_HPM0_FPD_RID;
  wire zynq_ultra_ps_e_0_M_AXI_HPM0_FPD_RLAST;
  wire zynq_ultra_ps_e_0_M_AXI_HPM0_FPD_RREADY;
  wire [1:0]zynq_ultra_ps_e_0_M_AXI_HPM0_FPD_RRESP;
  wire zynq_ultra_ps_e_0_M_AXI_HPM0_FPD_RVALID;
  wire [127:0]zynq_ultra_ps_e_0_M_AXI_HPM0_FPD_WDATA;
  wire zynq_ultra_ps_e_0_M_AXI_HPM0_FPD_WLAST;
  wire zynq_ultra_ps_e_0_M_AXI_HPM0_FPD_WREADY;
  wire [15:0]zynq_ultra_ps_e_0_M_AXI_HPM0_FPD_WSTRB;
  wire zynq_ultra_ps_e_0_M_AXI_HPM0_FPD_WVALID;
  wire zynq_ultra_ps_e_0_emio_enet0_gmii_tx_en;
  wire zynq_ultra_ps_e_0_emio_enet0_gmii_tx_er;
  wire [7:0]zynq_ultra_ps_e_0_emio_enet0_gmii_txd;
  wire zynq_ultra_ps_e_0_pl_clk0;
  wire zynq_ultra_ps_e_0_pl_resetn0;

  system_airtllm_v3_0 airtllm_v3
       (.i_clk_100m(zynq_ultra_ps_e_0_pl_clk0),
        .i_clk_hp(clk_wiz_hp_clk_hp),
        .i_clk_mig0(ddr4_0_c0_ddr4_ui_clk),
        .i_clk_mig1(ddr4_1_c0_ddr4_ui_clk),
        .i_rst_100m_n(rst_100_peripheral_aresetn),
        .i_rst_hp_n(rst_hp_peripheral_aresetn),
        .i_rst_mig0_n(rst_mig0_peripheral_aresetn),
        .i_rst_mig1_n(rst_mig1_peripheral_aresetn),
        .m_axi_hp0_araddr(airtllm_v3_m_axi_hp0_ARADDR),
        .m_axi_hp0_arburst(airtllm_v3_m_axi_hp0_ARBURST),
        .m_axi_hp0_arcache(airtllm_v3_m_axi_hp0_ARCACHE),
        .m_axi_hp0_arid(airtllm_v3_m_axi_hp0_ARID),
        .m_axi_hp0_arlen(airtllm_v3_m_axi_hp0_ARLEN),
        .m_axi_hp0_arlock(airtllm_v3_m_axi_hp0_ARLOCK),
        .m_axi_hp0_arprot(airtllm_v3_m_axi_hp0_ARPROT),
        .m_axi_hp0_arqos(airtllm_v3_m_axi_hp0_ARQOS),
        .m_axi_hp0_arready(airtllm_v3_m_axi_hp0_ARREADY),
        .m_axi_hp0_arsize(airtllm_v3_m_axi_hp0_ARSIZE),
        .m_axi_hp0_arvalid(airtllm_v3_m_axi_hp0_ARVALID),
        .m_axi_hp0_awaddr(airtllm_v3_m_axi_hp0_AWADDR),
        .m_axi_hp0_awburst(airtllm_v3_m_axi_hp0_AWBURST),
        .m_axi_hp0_awcache(airtllm_v3_m_axi_hp0_AWCACHE),
        .m_axi_hp0_awid(airtllm_v3_m_axi_hp0_AWID),
        .m_axi_hp0_awlen(airtllm_v3_m_axi_hp0_AWLEN),
        .m_axi_hp0_awlock(airtllm_v3_m_axi_hp0_AWLOCK),
        .m_axi_hp0_awprot(airtllm_v3_m_axi_hp0_AWPROT),
        .m_axi_hp0_awqos(airtllm_v3_m_axi_hp0_AWQOS),
        .m_axi_hp0_awready(airtllm_v3_m_axi_hp0_AWREADY),
        .m_axi_hp0_awsize(airtllm_v3_m_axi_hp0_AWSIZE),
        .m_axi_hp0_awvalid(airtllm_v3_m_axi_hp0_AWVALID),
        .m_axi_hp0_bid(airtllm_v3_m_axi_hp0_BID),
        .m_axi_hp0_bready(airtllm_v3_m_axi_hp0_BREADY),
        .m_axi_hp0_bresp(airtllm_v3_m_axi_hp0_BRESP),
        .m_axi_hp0_bvalid(airtllm_v3_m_axi_hp0_BVALID),
        .m_axi_hp0_rdata(airtllm_v3_m_axi_hp0_RDATA),
        .m_axi_hp0_rid(airtllm_v3_m_axi_hp0_RID),
        .m_axi_hp0_rlast(airtllm_v3_m_axi_hp0_RLAST),
        .m_axi_hp0_rready(airtllm_v3_m_axi_hp0_RREADY),
        .m_axi_hp0_rresp(airtllm_v3_m_axi_hp0_RRESP),
        .m_axi_hp0_rvalid(airtllm_v3_m_axi_hp0_RVALID),
        .m_axi_hp0_wdata(airtllm_v3_m_axi_hp0_WDATA),
        .m_axi_hp0_wlast(airtllm_v3_m_axi_hp0_WLAST),
        .m_axi_hp0_wready(airtllm_v3_m_axi_hp0_WREADY),
        .m_axi_hp0_wstrb(airtllm_v3_m_axi_hp0_WSTRB),
        .m_axi_hp0_wvalid(airtllm_v3_m_axi_hp0_WVALID),
        .m_axi_hp1_araddr(airtllm_v3_m_axi_hp1_ARADDR),
        .m_axi_hp1_arburst(airtllm_v3_m_axi_hp1_ARBURST),
        .m_axi_hp1_arcache(airtllm_v3_m_axi_hp1_ARCACHE),
        .m_axi_hp1_arid(airtllm_v3_m_axi_hp1_ARID),
        .m_axi_hp1_arlen(airtllm_v3_m_axi_hp1_ARLEN),
        .m_axi_hp1_arlock(airtllm_v3_m_axi_hp1_ARLOCK),
        .m_axi_hp1_arprot(airtllm_v3_m_axi_hp1_ARPROT),
        .m_axi_hp1_arqos(airtllm_v3_m_axi_hp1_ARQOS),
        .m_axi_hp1_arready(airtllm_v3_m_axi_hp1_ARREADY),
        .m_axi_hp1_arsize(airtllm_v3_m_axi_hp1_ARSIZE),
        .m_axi_hp1_arvalid(airtllm_v3_m_axi_hp1_ARVALID),
        .m_axi_hp1_awaddr(airtllm_v3_m_axi_hp1_AWADDR),
        .m_axi_hp1_awburst(airtllm_v3_m_axi_hp1_AWBURST),
        .m_axi_hp1_awcache(airtllm_v3_m_axi_hp1_AWCACHE),
        .m_axi_hp1_awid(airtllm_v3_m_axi_hp1_AWID),
        .m_axi_hp1_awlen(airtllm_v3_m_axi_hp1_AWLEN),
        .m_axi_hp1_awlock(airtllm_v3_m_axi_hp1_AWLOCK),
        .m_axi_hp1_awprot(airtllm_v3_m_axi_hp1_AWPROT),
        .m_axi_hp1_awqos(airtllm_v3_m_axi_hp1_AWQOS),
        .m_axi_hp1_awready(airtllm_v3_m_axi_hp1_AWREADY),
        .m_axi_hp1_awsize(airtllm_v3_m_axi_hp1_AWSIZE),
        .m_axi_hp1_awvalid(airtllm_v3_m_axi_hp1_AWVALID),
        .m_axi_hp1_bid(airtllm_v3_m_axi_hp1_BID),
        .m_axi_hp1_bready(airtllm_v3_m_axi_hp1_BREADY),
        .m_axi_hp1_bresp(airtllm_v3_m_axi_hp1_BRESP),
        .m_axi_hp1_bvalid(airtllm_v3_m_axi_hp1_BVALID),
        .m_axi_hp1_rdata(airtllm_v3_m_axi_hp1_RDATA),
        .m_axi_hp1_rid(airtllm_v3_m_axi_hp1_RID),
        .m_axi_hp1_rlast(airtllm_v3_m_axi_hp1_RLAST),
        .m_axi_hp1_rready(airtllm_v3_m_axi_hp1_RREADY),
        .m_axi_hp1_rresp(airtllm_v3_m_axi_hp1_RRESP),
        .m_axi_hp1_rvalid(airtllm_v3_m_axi_hp1_RVALID),
        .m_axi_hp1_wdata(airtllm_v3_m_axi_hp1_WDATA),
        .m_axi_hp1_wlast(airtllm_v3_m_axi_hp1_WLAST),
        .m_axi_hp1_wready(airtllm_v3_m_axi_hp1_WREADY),
        .m_axi_hp1_wstrb(airtllm_v3_m_axi_hp1_WSTRB),
        .m_axi_hp1_wvalid(airtllm_v3_m_axi_hp1_WVALID),
        .m_axi_hp2_araddr(airtllm_v3_m_axi_hp2_ARADDR),
        .m_axi_hp2_arburst(airtllm_v3_m_axi_hp2_ARBURST),
        .m_axi_hp2_arcache(airtllm_v3_m_axi_hp2_ARCACHE),
        .m_axi_hp2_arid(airtllm_v3_m_axi_hp2_ARID),
        .m_axi_hp2_arlen(airtllm_v3_m_axi_hp2_ARLEN),
        .m_axi_hp2_arlock(airtllm_v3_m_axi_hp2_ARLOCK),
        .m_axi_hp2_arprot(airtllm_v3_m_axi_hp2_ARPROT),
        .m_axi_hp2_arqos(airtllm_v3_m_axi_hp2_ARQOS),
        .m_axi_hp2_arready(airtllm_v3_m_axi_hp2_ARREADY),
        .m_axi_hp2_arsize(airtllm_v3_m_axi_hp2_ARSIZE),
        .m_axi_hp2_arvalid(airtllm_v3_m_axi_hp2_ARVALID),
        .m_axi_hp2_awaddr(airtllm_v3_m_axi_hp2_AWADDR),
        .m_axi_hp2_awburst(airtllm_v3_m_axi_hp2_AWBURST),
        .m_axi_hp2_awcache(airtllm_v3_m_axi_hp2_AWCACHE),
        .m_axi_hp2_awid(airtllm_v3_m_axi_hp2_AWID),
        .m_axi_hp2_awlen(airtllm_v3_m_axi_hp2_AWLEN),
        .m_axi_hp2_awlock(airtllm_v3_m_axi_hp2_AWLOCK),
        .m_axi_hp2_awprot(airtllm_v3_m_axi_hp2_AWPROT),
        .m_axi_hp2_awqos(airtllm_v3_m_axi_hp2_AWQOS),
        .m_axi_hp2_awready(airtllm_v3_m_axi_hp2_AWREADY),
        .m_axi_hp2_awsize(airtllm_v3_m_axi_hp2_AWSIZE),
        .m_axi_hp2_awvalid(airtllm_v3_m_axi_hp2_AWVALID),
        .m_axi_hp2_bid(airtllm_v3_m_axi_hp2_BID),
        .m_axi_hp2_bready(airtllm_v3_m_axi_hp2_BREADY),
        .m_axi_hp2_bresp(airtllm_v3_m_axi_hp2_BRESP),
        .m_axi_hp2_bvalid(airtllm_v3_m_axi_hp2_BVALID),
        .m_axi_hp2_rdata(airtllm_v3_m_axi_hp2_RDATA),
        .m_axi_hp2_rid(airtllm_v3_m_axi_hp2_RID),
        .m_axi_hp2_rlast(airtllm_v3_m_axi_hp2_RLAST),
        .m_axi_hp2_rready(airtllm_v3_m_axi_hp2_RREADY),
        .m_axi_hp2_rresp(airtllm_v3_m_axi_hp2_RRESP),
        .m_axi_hp2_rvalid(airtllm_v3_m_axi_hp2_RVALID),
        .m_axi_hp2_wdata(airtllm_v3_m_axi_hp2_WDATA),
        .m_axi_hp2_wlast(airtllm_v3_m_axi_hp2_WLAST),
        .m_axi_hp2_wready(airtllm_v3_m_axi_hp2_WREADY),
        .m_axi_hp2_wstrb(airtllm_v3_m_axi_hp2_WSTRB),
        .m_axi_hp2_wvalid(airtllm_v3_m_axi_hp2_WVALID),
        .m_axi_hp3_araddr(airtllm_v3_m_axi_hp3_ARADDR),
        .m_axi_hp3_arburst(airtllm_v3_m_axi_hp3_ARBURST),
        .m_axi_hp3_arcache(airtllm_v3_m_axi_hp3_ARCACHE),
        .m_axi_hp3_arid(airtllm_v3_m_axi_hp3_ARID),
        .m_axi_hp3_arlen(airtllm_v3_m_axi_hp3_ARLEN),
        .m_axi_hp3_arlock(airtllm_v3_m_axi_hp3_ARLOCK),
        .m_axi_hp3_arprot(airtllm_v3_m_axi_hp3_ARPROT),
        .m_axi_hp3_arqos(airtllm_v3_m_axi_hp3_ARQOS),
        .m_axi_hp3_arready(airtllm_v3_m_axi_hp3_ARREADY),
        .m_axi_hp3_arsize(airtllm_v3_m_axi_hp3_ARSIZE),
        .m_axi_hp3_arvalid(airtllm_v3_m_axi_hp3_ARVALID),
        .m_axi_hp3_awaddr(airtllm_v3_m_axi_hp3_AWADDR),
        .m_axi_hp3_awburst(airtllm_v3_m_axi_hp3_AWBURST),
        .m_axi_hp3_awcache(airtllm_v3_m_axi_hp3_AWCACHE),
        .m_axi_hp3_awid(airtllm_v3_m_axi_hp3_AWID),
        .m_axi_hp3_awlen(airtllm_v3_m_axi_hp3_AWLEN),
        .m_axi_hp3_awlock(airtllm_v3_m_axi_hp3_AWLOCK),
        .m_axi_hp3_awprot(airtllm_v3_m_axi_hp3_AWPROT),
        .m_axi_hp3_awqos(airtllm_v3_m_axi_hp3_AWQOS),
        .m_axi_hp3_awready(airtllm_v3_m_axi_hp3_AWREADY),
        .m_axi_hp3_awsize(airtllm_v3_m_axi_hp3_AWSIZE),
        .m_axi_hp3_awvalid(airtllm_v3_m_axi_hp3_AWVALID),
        .m_axi_hp3_bid(airtllm_v3_m_axi_hp3_BID),
        .m_axi_hp3_bready(airtllm_v3_m_axi_hp3_BREADY),
        .m_axi_hp3_bresp(airtllm_v3_m_axi_hp3_BRESP),
        .m_axi_hp3_bvalid(airtllm_v3_m_axi_hp3_BVALID),
        .m_axi_hp3_rdata(airtllm_v3_m_axi_hp3_RDATA),
        .m_axi_hp3_rid(airtllm_v3_m_axi_hp3_RID),
        .m_axi_hp3_rlast(airtllm_v3_m_axi_hp3_RLAST),
        .m_axi_hp3_rready(airtllm_v3_m_axi_hp3_RREADY),
        .m_axi_hp3_rresp(airtllm_v3_m_axi_hp3_RRESP),
        .m_axi_hp3_rvalid(airtllm_v3_m_axi_hp3_RVALID),
        .m_axi_hp3_wdata(airtllm_v3_m_axi_hp3_WDATA),
        .m_axi_hp3_wlast(airtllm_v3_m_axi_hp3_WLAST),
        .m_axi_hp3_wready(airtllm_v3_m_axi_hp3_WREADY),
        .m_axi_hp3_wstrb(airtllm_v3_m_axi_hp3_WSTRB),
        .m_axi_hp3_wvalid(airtllm_v3_m_axi_hp3_WVALID),
        .m_axi_mig0_araddr(airtllm_v3_m_axi_mig0_ARADDR),
        .m_axi_mig0_arburst(airtllm_v3_m_axi_mig0_ARBURST),
        .m_axi_mig0_arcache(airtllm_v3_m_axi_mig0_ARCACHE),
        .m_axi_mig0_arid(airtllm_v3_m_axi_mig0_ARID),
        .m_axi_mig0_arlen(airtllm_v3_m_axi_mig0_ARLEN),
        .m_axi_mig0_arlock(airtllm_v3_m_axi_mig0_ARLOCK),
        .m_axi_mig0_arprot(airtllm_v3_m_axi_mig0_ARPROT),
        .m_axi_mig0_arqos(airtllm_v3_m_axi_mig0_ARQOS),
        .m_axi_mig0_arready(airtllm_v3_m_axi_mig0_ARREADY),
        .m_axi_mig0_arsize(airtllm_v3_m_axi_mig0_ARSIZE),
        .m_axi_mig0_arvalid(airtllm_v3_m_axi_mig0_ARVALID),
        .m_axi_mig0_awaddr(airtllm_v3_m_axi_mig0_AWADDR),
        .m_axi_mig0_awburst(airtllm_v3_m_axi_mig0_AWBURST),
        .m_axi_mig0_awcache(airtllm_v3_m_axi_mig0_AWCACHE),
        .m_axi_mig0_awid(airtllm_v3_m_axi_mig0_AWID),
        .m_axi_mig0_awlen(airtllm_v3_m_axi_mig0_AWLEN),
        .m_axi_mig0_awlock(airtllm_v3_m_axi_mig0_AWLOCK),
        .m_axi_mig0_awprot(airtllm_v3_m_axi_mig0_AWPROT),
        .m_axi_mig0_awqos(airtllm_v3_m_axi_mig0_AWQOS),
        .m_axi_mig0_awready(airtllm_v3_m_axi_mig0_AWREADY),
        .m_axi_mig0_awsize(airtllm_v3_m_axi_mig0_AWSIZE),
        .m_axi_mig0_awvalid(airtllm_v3_m_axi_mig0_AWVALID),
        .m_axi_mig0_bid(airtllm_v3_m_axi_mig0_BID),
        .m_axi_mig0_bready(airtllm_v3_m_axi_mig0_BREADY),
        .m_axi_mig0_bresp(airtllm_v3_m_axi_mig0_BRESP),
        .m_axi_mig0_bvalid(airtllm_v3_m_axi_mig0_BVALID),
        .m_axi_mig0_rdata(airtllm_v3_m_axi_mig0_RDATA),
        .m_axi_mig0_rid(airtllm_v3_m_axi_mig0_RID),
        .m_axi_mig0_rlast(airtllm_v3_m_axi_mig0_RLAST),
        .m_axi_mig0_rready(airtllm_v3_m_axi_mig0_RREADY),
        .m_axi_mig0_rresp(airtllm_v3_m_axi_mig0_RRESP),
        .m_axi_mig0_rvalid(airtllm_v3_m_axi_mig0_RVALID),
        .m_axi_mig0_wdata(airtllm_v3_m_axi_mig0_WDATA),
        .m_axi_mig0_wlast(airtllm_v3_m_axi_mig0_WLAST),
        .m_axi_mig0_wready(airtllm_v3_m_axi_mig0_WREADY),
        .m_axi_mig0_wstrb(airtllm_v3_m_axi_mig0_WSTRB),
        .m_axi_mig0_wvalid(airtllm_v3_m_axi_mig0_WVALID),
        .m_axi_mig1_araddr(airtllm_v3_m_axi_mig1_ARADDR),
        .m_axi_mig1_arburst(airtllm_v3_m_axi_mig1_ARBURST),
        .m_axi_mig1_arcache(airtllm_v3_m_axi_mig1_ARCACHE),
        .m_axi_mig1_arid(airtllm_v3_m_axi_mig1_ARID),
        .m_axi_mig1_arlen(airtllm_v3_m_axi_mig1_ARLEN),
        .m_axi_mig1_arlock(airtllm_v3_m_axi_mig1_ARLOCK),
        .m_axi_mig1_arprot(airtllm_v3_m_axi_mig1_ARPROT),
        .m_axi_mig1_arqos(airtllm_v3_m_axi_mig1_ARQOS),
        .m_axi_mig1_arready(airtllm_v3_m_axi_mig1_ARREADY),
        .m_axi_mig1_arsize(airtllm_v3_m_axi_mig1_ARSIZE),
        .m_axi_mig1_arvalid(airtllm_v3_m_axi_mig1_ARVALID),
        .m_axi_mig1_awaddr(airtllm_v3_m_axi_mig1_AWADDR),
        .m_axi_mig1_awburst(airtllm_v3_m_axi_mig1_AWBURST),
        .m_axi_mig1_awcache(airtllm_v3_m_axi_mig1_AWCACHE),
        .m_axi_mig1_awid(airtllm_v3_m_axi_mig1_AWID),
        .m_axi_mig1_awlen(airtllm_v3_m_axi_mig1_AWLEN),
        .m_axi_mig1_awlock(airtllm_v3_m_axi_mig1_AWLOCK),
        .m_axi_mig1_awprot(airtllm_v3_m_axi_mig1_AWPROT),
        .m_axi_mig1_awqos(airtllm_v3_m_axi_mig1_AWQOS),
        .m_axi_mig1_awready(airtllm_v3_m_axi_mig1_AWREADY),
        .m_axi_mig1_awsize(airtllm_v3_m_axi_mig1_AWSIZE),
        .m_axi_mig1_awvalid(airtllm_v3_m_axi_mig1_AWVALID),
        .m_axi_mig1_bid(airtllm_v3_m_axi_mig1_BID),
        .m_axi_mig1_bready(airtllm_v3_m_axi_mig1_BREADY),
        .m_axi_mig1_bresp(airtllm_v3_m_axi_mig1_BRESP),
        .m_axi_mig1_bvalid(airtllm_v3_m_axi_mig1_BVALID),
        .m_axi_mig1_rdata(airtllm_v3_m_axi_mig1_RDATA),
        .m_axi_mig1_rid(airtllm_v3_m_axi_mig1_RID),
        .m_axi_mig1_rlast(airtllm_v3_m_axi_mig1_RLAST),
        .m_axi_mig1_rready(airtllm_v3_m_axi_mig1_RREADY),
        .m_axi_mig1_rresp(airtllm_v3_m_axi_mig1_RRESP),
        .m_axi_mig1_rvalid(airtllm_v3_m_axi_mig1_RVALID),
        .m_axi_mig1_wdata(airtllm_v3_m_axi_mig1_WDATA),
        .m_axi_mig1_wlast(airtllm_v3_m_axi_mig1_WLAST),
        .m_axi_mig1_wready(airtllm_v3_m_axi_mig1_WREADY),
        .m_axi_mig1_wstrb(airtllm_v3_m_axi_mig1_WSTRB),
        .m_axi_mig1_wvalid(airtllm_v3_m_axi_mig1_WVALID),
        .o_irq_q(airtllm_v3_o_irq_q),
        .s_axi_ctrl_araddr(ctrl_ic_M00_AXI_ARADDR),
        .s_axi_ctrl_arprot(ctrl_ic_M00_AXI_ARPROT),
        .s_axi_ctrl_arready(ctrl_ic_M00_AXI_ARREADY),
        .s_axi_ctrl_arvalid(ctrl_ic_M00_AXI_ARVALID),
        .s_axi_ctrl_awaddr(ctrl_ic_M00_AXI_AWADDR),
        .s_axi_ctrl_awprot(ctrl_ic_M00_AXI_AWPROT),
        .s_axi_ctrl_awready(ctrl_ic_M00_AXI_AWREADY),
        .s_axi_ctrl_awvalid(ctrl_ic_M00_AXI_AWVALID),
        .s_axi_ctrl_bready(ctrl_ic_M00_AXI_BREADY),
        .s_axi_ctrl_bresp(ctrl_ic_M00_AXI_BRESP),
        .s_axi_ctrl_bvalid(ctrl_ic_M00_AXI_BVALID),
        .s_axi_ctrl_rdata(ctrl_ic_M00_AXI_RDATA),
        .s_axi_ctrl_rready(ctrl_ic_M00_AXI_RREADY),
        .s_axi_ctrl_rresp(ctrl_ic_M00_AXI_RRESP),
        .s_axi_ctrl_rvalid(ctrl_ic_M00_AXI_RVALID),
        .s_axi_ctrl_wdata(ctrl_ic_M00_AXI_WDATA),
        .s_axi_ctrl_wready(ctrl_ic_M00_AXI_WREADY),
        .s_axi_ctrl_wstrb(ctrl_ic_M00_AXI_WSTRB),
        .s_axi_ctrl_wvalid(ctrl_ic_M00_AXI_WVALID));
  system_axi_gpio_status_0 axi_gpio_status
       (.gpio_io_i(status_concat_dout),
        .s_axi_aclk(zynq_ultra_ps_e_0_pl_clk0),
        .s_axi_araddr(ctrl_ic_M01_AXI_ARADDR[8:0]),
        .s_axi_aresetn(rst_100_peripheral_aresetn),
        .s_axi_arready(ctrl_ic_M01_AXI_ARREADY),
        .s_axi_arvalid(ctrl_ic_M01_AXI_ARVALID),
        .s_axi_awaddr(ctrl_ic_M01_AXI_AWADDR[8:0]),
        .s_axi_awready(ctrl_ic_M01_AXI_AWREADY),
        .s_axi_awvalid(ctrl_ic_M01_AXI_AWVALID),
        .s_axi_bready(ctrl_ic_M01_AXI_BREADY),
        .s_axi_bresp(ctrl_ic_M01_AXI_BRESP),
        .s_axi_bvalid(ctrl_ic_M01_AXI_BVALID),
        .s_axi_rdata(ctrl_ic_M01_AXI_RDATA),
        .s_axi_rready(ctrl_ic_M01_AXI_RREADY),
        .s_axi_rresp(ctrl_ic_M01_AXI_RRESP),
        .s_axi_rvalid(ctrl_ic_M01_AXI_RVALID),
        .s_axi_wdata(ctrl_ic_M01_AXI_WDATA),
        .s_axi_wready(ctrl_ic_M01_AXI_WREADY),
        .s_axi_wstrb(ctrl_ic_M01_AXI_WSTRB),
        .s_axi_wvalid(ctrl_ic_M01_AXI_WVALID));
  system_axi_intc_0_0 axi_intc_0
       (.intr(irq_concat_dout),
        .irq(axi_intc_0_irq),
        .s_axi_aclk(zynq_ultra_ps_e_0_pl_clk0),
        .s_axi_araddr(ctrl_ic_M03_AXI_ARADDR[8:0]),
        .s_axi_aresetn(rst_100_peripheral_aresetn),
        .s_axi_arready(ctrl_ic_M03_AXI_ARREADY),
        .s_axi_arvalid(ctrl_ic_M03_AXI_ARVALID),
        .s_axi_awaddr(ctrl_ic_M03_AXI_AWADDR[8:0]),
        .s_axi_awready(ctrl_ic_M03_AXI_AWREADY),
        .s_axi_awvalid(ctrl_ic_M03_AXI_AWVALID),
        .s_axi_bready(ctrl_ic_M03_AXI_BREADY),
        .s_axi_bresp(ctrl_ic_M03_AXI_BRESP),
        .s_axi_bvalid(ctrl_ic_M03_AXI_BVALID),
        .s_axi_rdata(ctrl_ic_M03_AXI_RDATA),
        .s_axi_rready(ctrl_ic_M03_AXI_RREADY),
        .s_axi_rresp(ctrl_ic_M03_AXI_RRESP),
        .s_axi_rvalid(ctrl_ic_M03_AXI_RVALID),
        .s_axi_wdata(ctrl_ic_M03_AXI_WDATA),
        .s_axi_wready(ctrl_ic_M03_AXI_WREADY),
        .s_axi_wstrb(ctrl_ic_M03_AXI_WSTRB),
        .s_axi_wvalid(ctrl_ic_M03_AXI_WVALID));
  system_axi_uartlite_0_0 axi_uartlite_0
       (.interrupt(axi_uartlite_0_interrupt),
        .rx(UART_0_rxd),
        .s_axi_aclk(zynq_ultra_ps_e_0_pl_clk0),
        .s_axi_araddr(ctrl_ic_M02_AXI_ARADDR[3:0]),
        .s_axi_aresetn(rst_100_peripheral_aresetn),
        .s_axi_arready(ctrl_ic_M02_AXI_ARREADY),
        .s_axi_arvalid(ctrl_ic_M02_AXI_ARVALID),
        .s_axi_awaddr(ctrl_ic_M02_AXI_AWADDR[3:0]),
        .s_axi_awready(ctrl_ic_M02_AXI_AWREADY),
        .s_axi_awvalid(ctrl_ic_M02_AXI_AWVALID),
        .s_axi_bready(ctrl_ic_M02_AXI_BREADY),
        .s_axi_bresp(ctrl_ic_M02_AXI_BRESP),
        .s_axi_bvalid(ctrl_ic_M02_AXI_BVALID),
        .s_axi_rdata(ctrl_ic_M02_AXI_RDATA),
        .s_axi_rready(ctrl_ic_M02_AXI_RREADY),
        .s_axi_rresp(ctrl_ic_M02_AXI_RRESP),
        .s_axi_rvalid(ctrl_ic_M02_AXI_RVALID),
        .s_axi_wdata(ctrl_ic_M02_AXI_WDATA),
        .s_axi_wready(ctrl_ic_M02_AXI_WREADY),
        .s_axi_wstrb(ctrl_ic_M02_AXI_WSTRB),
        .s_axi_wvalid(ctrl_ic_M02_AXI_WVALID),
        .tx(UART_0_txd));
  system_clk_wiz_hp_0 clk_wiz_hp
       (.clk_hp(clk_wiz_hp_clk_hp),
        .clk_in1(zynq_ultra_ps_e_0_pl_clk0),
        .locked(clk_wiz_hp_locked),
        .resetn(zynq_ultra_ps_e_0_pl_resetn0));
  system_clk_wiz_lvds_0 clk_wiz_lvds
       (.clk_in1(zynq_ultra_ps_e_0_pl_clk0),
        .clk_tx_125m(clk_wiz_lvds_clk_tx_125m),
        .clk_tx_125m_quad(clk_wiz_lvds_clk_tx_125m_quad),
        .locked(clk_wiz_lvds_locked),
        .resetn(zynq_ultra_ps_e_0_pl_resetn0));
  system_const0_0 const0
       (.dout(const0_dout));
  system_const0_lvds_2b_0 const0_lvds_2b
       (.dout(const0_lvds_2b_dout));
  system_const1_0 const1
       (.dout(const1_dout));
  system_ctrl_ic_0 ctrl_ic
       (.ACLK(zynq_ultra_ps_e_0_pl_clk0),
        .ARESETN(rst_100_peripheral_aresetn),
        .M00_ACLK(clk_wiz_hp_clk_hp),
        .M00_ARESETN(rst_hp_peripheral_aresetn),
        .M00_AXI_araddr(ctrl_ic_M00_AXI_ARADDR),
        .M00_AXI_arprot(ctrl_ic_M00_AXI_ARPROT),
        .M00_AXI_arready(ctrl_ic_M00_AXI_ARREADY),
        .M00_AXI_arvalid(ctrl_ic_M00_AXI_ARVALID),
        .M00_AXI_awaddr(ctrl_ic_M00_AXI_AWADDR),
        .M00_AXI_awprot(ctrl_ic_M00_AXI_AWPROT),
        .M00_AXI_awready(ctrl_ic_M00_AXI_AWREADY),
        .M00_AXI_awvalid(ctrl_ic_M00_AXI_AWVALID),
        .M00_AXI_bready(ctrl_ic_M00_AXI_BREADY),
        .M00_AXI_bresp(ctrl_ic_M00_AXI_BRESP),
        .M00_AXI_bvalid(ctrl_ic_M00_AXI_BVALID),
        .M00_AXI_rdata(ctrl_ic_M00_AXI_RDATA),
        .M00_AXI_rready(ctrl_ic_M00_AXI_RREADY),
        .M00_AXI_rresp(ctrl_ic_M00_AXI_RRESP),
        .M00_AXI_rvalid(ctrl_ic_M00_AXI_RVALID),
        .M00_AXI_wdata(ctrl_ic_M00_AXI_WDATA),
        .M00_AXI_wready(ctrl_ic_M00_AXI_WREADY),
        .M00_AXI_wstrb(ctrl_ic_M00_AXI_WSTRB),
        .M00_AXI_wvalid(ctrl_ic_M00_AXI_WVALID),
        .M01_ACLK(zynq_ultra_ps_e_0_pl_clk0),
        .M01_ARESETN(rst_100_peripheral_aresetn),
        .M01_AXI_araddr(ctrl_ic_M01_AXI_ARADDR),
        .M01_AXI_arready(ctrl_ic_M01_AXI_ARREADY),
        .M01_AXI_arvalid(ctrl_ic_M01_AXI_ARVALID),
        .M01_AXI_awaddr(ctrl_ic_M01_AXI_AWADDR),
        .M01_AXI_awready(ctrl_ic_M01_AXI_AWREADY),
        .M01_AXI_awvalid(ctrl_ic_M01_AXI_AWVALID),
        .M01_AXI_bready(ctrl_ic_M01_AXI_BREADY),
        .M01_AXI_bresp(ctrl_ic_M01_AXI_BRESP),
        .M01_AXI_bvalid(ctrl_ic_M01_AXI_BVALID),
        .M01_AXI_rdata(ctrl_ic_M01_AXI_RDATA),
        .M01_AXI_rready(ctrl_ic_M01_AXI_RREADY),
        .M01_AXI_rresp(ctrl_ic_M01_AXI_RRESP),
        .M01_AXI_rvalid(ctrl_ic_M01_AXI_RVALID),
        .M01_AXI_wdata(ctrl_ic_M01_AXI_WDATA),
        .M01_AXI_wready(ctrl_ic_M01_AXI_WREADY),
        .M01_AXI_wstrb(ctrl_ic_M01_AXI_WSTRB),
        .M01_AXI_wvalid(ctrl_ic_M01_AXI_WVALID),
        .M02_ACLK(zynq_ultra_ps_e_0_pl_clk0),
        .M02_ARESETN(rst_100_peripheral_aresetn),
        .M02_AXI_araddr(ctrl_ic_M02_AXI_ARADDR),
        .M02_AXI_arready(ctrl_ic_M02_AXI_ARREADY),
        .M02_AXI_arvalid(ctrl_ic_M02_AXI_ARVALID),
        .M02_AXI_awaddr(ctrl_ic_M02_AXI_AWADDR),
        .M02_AXI_awready(ctrl_ic_M02_AXI_AWREADY),
        .M02_AXI_awvalid(ctrl_ic_M02_AXI_AWVALID),
        .M02_AXI_bready(ctrl_ic_M02_AXI_BREADY),
        .M02_AXI_bresp(ctrl_ic_M02_AXI_BRESP),
        .M02_AXI_bvalid(ctrl_ic_M02_AXI_BVALID),
        .M02_AXI_rdata(ctrl_ic_M02_AXI_RDATA),
        .M02_AXI_rready(ctrl_ic_M02_AXI_RREADY),
        .M02_AXI_rresp(ctrl_ic_M02_AXI_RRESP),
        .M02_AXI_rvalid(ctrl_ic_M02_AXI_RVALID),
        .M02_AXI_wdata(ctrl_ic_M02_AXI_WDATA),
        .M02_AXI_wready(ctrl_ic_M02_AXI_WREADY),
        .M02_AXI_wstrb(ctrl_ic_M02_AXI_WSTRB),
        .M02_AXI_wvalid(ctrl_ic_M02_AXI_WVALID),
        .M03_ACLK(zynq_ultra_ps_e_0_pl_clk0),
        .M03_ARESETN(rst_100_peripheral_aresetn),
        .M03_AXI_araddr(ctrl_ic_M03_AXI_ARADDR),
        .M03_AXI_arready(ctrl_ic_M03_AXI_ARREADY),
        .M03_AXI_arvalid(ctrl_ic_M03_AXI_ARVALID),
        .M03_AXI_awaddr(ctrl_ic_M03_AXI_AWADDR),
        .M03_AXI_awready(ctrl_ic_M03_AXI_AWREADY),
        .M03_AXI_awvalid(ctrl_ic_M03_AXI_AWVALID),
        .M03_AXI_bready(ctrl_ic_M03_AXI_BREADY),
        .M03_AXI_bresp(ctrl_ic_M03_AXI_BRESP),
        .M03_AXI_bvalid(ctrl_ic_M03_AXI_BVALID),
        .M03_AXI_rdata(ctrl_ic_M03_AXI_RDATA),
        .M03_AXI_rready(ctrl_ic_M03_AXI_RREADY),
        .M03_AXI_rresp(ctrl_ic_M03_AXI_RRESP),
        .M03_AXI_rvalid(ctrl_ic_M03_AXI_RVALID),
        .M03_AXI_wdata(ctrl_ic_M03_AXI_WDATA),
        .M03_AXI_wready(ctrl_ic_M03_AXI_WREADY),
        .M03_AXI_wstrb(ctrl_ic_M03_AXI_WSTRB),
        .M03_AXI_wvalid(ctrl_ic_M03_AXI_WVALID),
        .M04_ACLK(zynq_ultra_ps_e_0_pl_clk0),
        .M04_ARESETN(rst_100_peripheral_aresetn),
        .M04_AXI_araddr(ctrl_ic_M04_AXI_ARADDR),
        .M04_AXI_arprot(ctrl_ic_M04_AXI_ARPROT),
        .M04_AXI_arready(ctrl_ic_M04_AXI_ARREADY),
        .M04_AXI_arvalid(ctrl_ic_M04_AXI_ARVALID),
        .M04_AXI_awaddr(ctrl_ic_M04_AXI_AWADDR),
        .M04_AXI_awprot(ctrl_ic_M04_AXI_AWPROT),
        .M04_AXI_awready(ctrl_ic_M04_AXI_AWREADY),
        .M04_AXI_awvalid(ctrl_ic_M04_AXI_AWVALID),
        .M04_AXI_bready(ctrl_ic_M04_AXI_BREADY),
        .M04_AXI_bresp(ctrl_ic_M04_AXI_BRESP),
        .M04_AXI_bvalid(ctrl_ic_M04_AXI_BVALID),
        .M04_AXI_rdata(ctrl_ic_M04_AXI_RDATA),
        .M04_AXI_rready(ctrl_ic_M04_AXI_RREADY),
        .M04_AXI_rresp(ctrl_ic_M04_AXI_RRESP),
        .M04_AXI_rvalid(ctrl_ic_M04_AXI_RVALID),
        .M04_AXI_wdata(ctrl_ic_M04_AXI_WDATA),
        .M04_AXI_wready(ctrl_ic_M04_AXI_WREADY),
        .M04_AXI_wstrb(ctrl_ic_M04_AXI_WSTRB),
        .M04_AXI_wvalid(ctrl_ic_M04_AXI_WVALID),
        .S00_ACLK(zynq_ultra_ps_e_0_pl_clk0),
        .S00_ARESETN(rst_100_peripheral_aresetn),
        .S00_AXI_araddr(zynq_ultra_ps_e_0_M_AXI_HPM0_FPD_ARADDR),
        .S00_AXI_arburst(zynq_ultra_ps_e_0_M_AXI_HPM0_FPD_ARBURST),
        .S00_AXI_arcache(zynq_ultra_ps_e_0_M_AXI_HPM0_FPD_ARCACHE),
        .S00_AXI_arid(zynq_ultra_ps_e_0_M_AXI_HPM0_FPD_ARID),
        .S00_AXI_arlen(zynq_ultra_ps_e_0_M_AXI_HPM0_FPD_ARLEN),
        .S00_AXI_arlock(zynq_ultra_ps_e_0_M_AXI_HPM0_FPD_ARLOCK),
        .S00_AXI_arprot(zynq_ultra_ps_e_0_M_AXI_HPM0_FPD_ARPROT),
        .S00_AXI_arqos(zynq_ultra_ps_e_0_M_AXI_HPM0_FPD_ARQOS),
        .S00_AXI_arready(zynq_ultra_ps_e_0_M_AXI_HPM0_FPD_ARREADY),
        .S00_AXI_arsize(zynq_ultra_ps_e_0_M_AXI_HPM0_FPD_ARSIZE),
        .S00_AXI_arvalid(zynq_ultra_ps_e_0_M_AXI_HPM0_FPD_ARVALID),
        .S00_AXI_awaddr(zynq_ultra_ps_e_0_M_AXI_HPM0_FPD_AWADDR),
        .S00_AXI_awburst(zynq_ultra_ps_e_0_M_AXI_HPM0_FPD_AWBURST),
        .S00_AXI_awcache(zynq_ultra_ps_e_0_M_AXI_HPM0_FPD_AWCACHE),
        .S00_AXI_awid(zynq_ultra_ps_e_0_M_AXI_HPM0_FPD_AWID),
        .S00_AXI_awlen(zynq_ultra_ps_e_0_M_AXI_HPM0_FPD_AWLEN),
        .S00_AXI_awlock(zynq_ultra_ps_e_0_M_AXI_HPM0_FPD_AWLOCK),
        .S00_AXI_awprot(zynq_ultra_ps_e_0_M_AXI_HPM0_FPD_AWPROT),
        .S00_AXI_awqos(zynq_ultra_ps_e_0_M_AXI_HPM0_FPD_AWQOS),
        .S00_AXI_awready(zynq_ultra_ps_e_0_M_AXI_HPM0_FPD_AWREADY),
        .S00_AXI_awsize(zynq_ultra_ps_e_0_M_AXI_HPM0_FPD_AWSIZE),
        .S00_AXI_awvalid(zynq_ultra_ps_e_0_M_AXI_HPM0_FPD_AWVALID),
        .S00_AXI_bid(zynq_ultra_ps_e_0_M_AXI_HPM0_FPD_BID),
        .S00_AXI_bready(zynq_ultra_ps_e_0_M_AXI_HPM0_FPD_BREADY),
        .S00_AXI_bresp(zynq_ultra_ps_e_0_M_AXI_HPM0_FPD_BRESP),
        .S00_AXI_bvalid(zynq_ultra_ps_e_0_M_AXI_HPM0_FPD_BVALID),
        .S00_AXI_rdata(zynq_ultra_ps_e_0_M_AXI_HPM0_FPD_RDATA),
        .S00_AXI_rid(zynq_ultra_ps_e_0_M_AXI_HPM0_FPD_RID),
        .S00_AXI_rlast(zynq_ultra_ps_e_0_M_AXI_HPM0_FPD_RLAST),
        .S00_AXI_rready(zynq_ultra_ps_e_0_M_AXI_HPM0_FPD_RREADY),
        .S00_AXI_rresp(zynq_ultra_ps_e_0_M_AXI_HPM0_FPD_RRESP),
        .S00_AXI_rvalid(zynq_ultra_ps_e_0_M_AXI_HPM0_FPD_RVALID),
        .S00_AXI_wdata(zynq_ultra_ps_e_0_M_AXI_HPM0_FPD_WDATA),
        .S00_AXI_wlast(zynq_ultra_ps_e_0_M_AXI_HPM0_FPD_WLAST),
        .S00_AXI_wready(zynq_ultra_ps_e_0_M_AXI_HPM0_FPD_WREADY),
        .S00_AXI_wstrb(zynq_ultra_ps_e_0_M_AXI_HPM0_FPD_WSTRB),
        .S00_AXI_wvalid(zynq_ultra_ps_e_0_M_AXI_HPM0_FPD_WVALID));
  system_ddr4_0_0 ddr4_0
       (.c0_ddr4_act_n(ddr4_rtl_0_act_n),
        .c0_ddr4_adr(ddr4_rtl_0_adr),
        .c0_ddr4_aresetn(rst_mig0_peripheral_aresetn),
        .c0_ddr4_ba(ddr4_rtl_0_ba),
        .c0_ddr4_bg(ddr4_rtl_0_bg),
        .c0_ddr4_ck_c(ddr4_rtl_0_ck_c),
        .c0_ddr4_ck_t(ddr4_rtl_0_ck_t),
        .c0_ddr4_cke(ddr4_rtl_0_cke),
        .c0_ddr4_cs_n(ddr4_rtl_0_cs_n),
        .c0_ddr4_dm_dbi_n(ddr4_rtl_0_dm_n),
        .c0_ddr4_dq(ddr4_rtl_0_dq),
        .c0_ddr4_dqs_c(ddr4_rtl_0_dqs_c),
        .c0_ddr4_dqs_t(ddr4_rtl_0_dqs_t),
        .c0_ddr4_odt(ddr4_rtl_0_odt),
        .c0_ddr4_reset_n(ddr4_rtl_0_reset_n),
        .c0_ddr4_s_axi_araddr(airtllm_v3_m_axi_mig0_ARADDR),
        .c0_ddr4_s_axi_arburst(airtllm_v3_m_axi_mig0_ARBURST),
        .c0_ddr4_s_axi_arcache(airtllm_v3_m_axi_mig0_ARCACHE),
        .c0_ddr4_s_axi_arid(airtllm_v3_m_axi_mig0_ARID),
        .c0_ddr4_s_axi_arlen(airtllm_v3_m_axi_mig0_ARLEN),
        .c0_ddr4_s_axi_arlock(airtllm_v3_m_axi_mig0_ARLOCK),
        .c0_ddr4_s_axi_arprot(airtllm_v3_m_axi_mig0_ARPROT),
        .c0_ddr4_s_axi_arqos(airtllm_v3_m_axi_mig0_ARQOS),
        .c0_ddr4_s_axi_arready(airtllm_v3_m_axi_mig0_ARREADY),
        .c0_ddr4_s_axi_arsize(airtllm_v3_m_axi_mig0_ARSIZE),
        .c0_ddr4_s_axi_arvalid(airtllm_v3_m_axi_mig0_ARVALID),
        .c0_ddr4_s_axi_awaddr(airtllm_v3_m_axi_mig0_AWADDR),
        .c0_ddr4_s_axi_awburst(airtllm_v3_m_axi_mig0_AWBURST),
        .c0_ddr4_s_axi_awcache(airtllm_v3_m_axi_mig0_AWCACHE),
        .c0_ddr4_s_axi_awid(airtllm_v3_m_axi_mig0_AWID),
        .c0_ddr4_s_axi_awlen(airtllm_v3_m_axi_mig0_AWLEN),
        .c0_ddr4_s_axi_awlock(airtllm_v3_m_axi_mig0_AWLOCK),
        .c0_ddr4_s_axi_awprot(airtllm_v3_m_axi_mig0_AWPROT),
        .c0_ddr4_s_axi_awqos(airtllm_v3_m_axi_mig0_AWQOS),
        .c0_ddr4_s_axi_awready(airtllm_v3_m_axi_mig0_AWREADY),
        .c0_ddr4_s_axi_awsize(airtllm_v3_m_axi_mig0_AWSIZE),
        .c0_ddr4_s_axi_awvalid(airtllm_v3_m_axi_mig0_AWVALID),
        .c0_ddr4_s_axi_bid(airtllm_v3_m_axi_mig0_BID),
        .c0_ddr4_s_axi_bready(airtllm_v3_m_axi_mig0_BREADY),
        .c0_ddr4_s_axi_bresp(airtllm_v3_m_axi_mig0_BRESP),
        .c0_ddr4_s_axi_bvalid(airtllm_v3_m_axi_mig0_BVALID),
        .c0_ddr4_s_axi_rdata(airtllm_v3_m_axi_mig0_RDATA),
        .c0_ddr4_s_axi_rid(airtllm_v3_m_axi_mig0_RID),
        .c0_ddr4_s_axi_rlast(airtllm_v3_m_axi_mig0_RLAST),
        .c0_ddr4_s_axi_rready(airtllm_v3_m_axi_mig0_RREADY),
        .c0_ddr4_s_axi_rresp(airtllm_v3_m_axi_mig0_RRESP),
        .c0_ddr4_s_axi_rvalid(airtllm_v3_m_axi_mig0_RVALID),
        .c0_ddr4_s_axi_wdata(airtllm_v3_m_axi_mig0_WDATA),
        .c0_ddr4_s_axi_wlast(airtllm_v3_m_axi_mig0_WLAST),
        .c0_ddr4_s_axi_wready(airtllm_v3_m_axi_mig0_WREADY),
        .c0_ddr4_s_axi_wstrb(airtllm_v3_m_axi_mig0_WSTRB),
        .c0_ddr4_s_axi_wvalid(airtllm_v3_m_axi_mig0_WVALID),
        .c0_ddr4_ui_clk(ddr4_0_c0_ddr4_ui_clk),
        .c0_ddr4_ui_clk_sync_rst(ddr4_0_c0_ddr4_ui_clk_sync_rst),
        .c0_init_calib_complete(ddr4_0_c0_init_calib_complete),
        .c0_sys_clk_n(ddr_clk0_clk_n),
        .c0_sys_clk_p(ddr_clk0_clk_p),
        .sys_rst(const0_dout));
  system_ddr4_1_0 ddr4_1
       (.c0_ddr4_act_n(ddr4_rtl_1_act_n),
        .c0_ddr4_adr(ddr4_rtl_1_adr),
        .c0_ddr4_aresetn(rst_mig1_peripheral_aresetn),
        .c0_ddr4_ba(ddr4_rtl_1_ba),
        .c0_ddr4_bg(ddr4_rtl_1_bg),
        .c0_ddr4_ck_c(ddr4_rtl_1_ck_c),
        .c0_ddr4_ck_t(ddr4_rtl_1_ck_t),
        .c0_ddr4_cke(ddr4_rtl_1_cke),
        .c0_ddr4_cs_n(ddr4_rtl_1_cs_n),
        .c0_ddr4_dm_dbi_n(ddr4_rtl_1_dm_n),
        .c0_ddr4_dq(ddr4_rtl_1_dq),
        .c0_ddr4_dqs_c(ddr4_rtl_1_dqs_c),
        .c0_ddr4_dqs_t(ddr4_rtl_1_dqs_t),
        .c0_ddr4_odt(ddr4_rtl_1_odt),
        .c0_ddr4_reset_n(ddr4_rtl_1_reset_n),
        .c0_ddr4_s_axi_araddr(airtllm_v3_m_axi_mig1_ARADDR),
        .c0_ddr4_s_axi_arburst(airtllm_v3_m_axi_mig1_ARBURST),
        .c0_ddr4_s_axi_arcache(airtllm_v3_m_axi_mig1_ARCACHE),
        .c0_ddr4_s_axi_arid(airtllm_v3_m_axi_mig1_ARID),
        .c0_ddr4_s_axi_arlen(airtllm_v3_m_axi_mig1_ARLEN),
        .c0_ddr4_s_axi_arlock(airtllm_v3_m_axi_mig1_ARLOCK),
        .c0_ddr4_s_axi_arprot(airtllm_v3_m_axi_mig1_ARPROT),
        .c0_ddr4_s_axi_arqos(airtllm_v3_m_axi_mig1_ARQOS),
        .c0_ddr4_s_axi_arready(airtllm_v3_m_axi_mig1_ARREADY),
        .c0_ddr4_s_axi_arsize(airtllm_v3_m_axi_mig1_ARSIZE),
        .c0_ddr4_s_axi_arvalid(airtllm_v3_m_axi_mig1_ARVALID),
        .c0_ddr4_s_axi_awaddr(airtllm_v3_m_axi_mig1_AWADDR),
        .c0_ddr4_s_axi_awburst(airtllm_v3_m_axi_mig1_AWBURST),
        .c0_ddr4_s_axi_awcache(airtllm_v3_m_axi_mig1_AWCACHE),
        .c0_ddr4_s_axi_awid(airtllm_v3_m_axi_mig1_AWID),
        .c0_ddr4_s_axi_awlen(airtllm_v3_m_axi_mig1_AWLEN),
        .c0_ddr4_s_axi_awlock(airtllm_v3_m_axi_mig1_AWLOCK),
        .c0_ddr4_s_axi_awprot(airtllm_v3_m_axi_mig1_AWPROT),
        .c0_ddr4_s_axi_awqos(airtllm_v3_m_axi_mig1_AWQOS),
        .c0_ddr4_s_axi_awready(airtllm_v3_m_axi_mig1_AWREADY),
        .c0_ddr4_s_axi_awsize(airtllm_v3_m_axi_mig1_AWSIZE),
        .c0_ddr4_s_axi_awvalid(airtllm_v3_m_axi_mig1_AWVALID),
        .c0_ddr4_s_axi_bid(airtllm_v3_m_axi_mig1_BID),
        .c0_ddr4_s_axi_bready(airtllm_v3_m_axi_mig1_BREADY),
        .c0_ddr4_s_axi_bresp(airtllm_v3_m_axi_mig1_BRESP),
        .c0_ddr4_s_axi_bvalid(airtllm_v3_m_axi_mig1_BVALID),
        .c0_ddr4_s_axi_rdata(airtllm_v3_m_axi_mig1_RDATA),
        .c0_ddr4_s_axi_rid(airtllm_v3_m_axi_mig1_RID),
        .c0_ddr4_s_axi_rlast(airtllm_v3_m_axi_mig1_RLAST),
        .c0_ddr4_s_axi_rready(airtllm_v3_m_axi_mig1_RREADY),
        .c0_ddr4_s_axi_rresp(airtllm_v3_m_axi_mig1_RRESP),
        .c0_ddr4_s_axi_rvalid(airtllm_v3_m_axi_mig1_RVALID),
        .c0_ddr4_s_axi_wdata(airtllm_v3_m_axi_mig1_WDATA),
        .c0_ddr4_s_axi_wlast(airtllm_v3_m_axi_mig1_WLAST),
        .c0_ddr4_s_axi_wready(airtllm_v3_m_axi_mig1_WREADY),
        .c0_ddr4_s_axi_wstrb(airtllm_v3_m_axi_mig1_WSTRB),
        .c0_ddr4_s_axi_wvalid(airtllm_v3_m_axi_mig1_WVALID),
        .c0_ddr4_ui_clk(ddr4_1_c0_ddr4_ui_clk),
        .c0_ddr4_ui_clk_sync_rst(ddr4_1_c0_ddr4_ui_clk_sync_rst),
        .c0_init_calib_complete(ddr4_1_c0_init_calib_complete),
        .c0_sys_clk_n(ddr_clk1_clk_n),
        .c0_sys_clk_p(ddr_clk1_clk_p),
        .sys_rst(const0_dout));
  system_irq_concat_0 irq_concat
       (.In0(airtllm_v3_o_irq_q),
        .In1(axi_uartlite_0_interrupt),
        .dout(irq_concat_dout));
  system_ps_reset_inv_0 ps_reset_inv
       (.Op1(zynq_ultra_ps_e_0_pl_resetn0),
        .Res(ps_reset_inv_Res));
  system_rgmii_lvds_bridge_0_0 rgmii_lvds_bridge_0
       (.i_clk_tx(clk_wiz_lvds_clk_tx_125m),
        .i_clk_tx_quad(clk_wiz_lvds_clk_tx_125m_quad),
        .i_mmcm_locked(clk_wiz_lvds_locked),
        .i_ps_gmii_tx_en(zynq_ultra_ps_e_0_emio_enet0_gmii_tx_en),
        .i_ps_gmii_tx_er(zynq_ultra_ps_e_0_emio_enet0_gmii_tx_er),
        .i_ps_gmii_txd(zynq_ultra_ps_e_0_emio_enet0_gmii_txd),
        .i_rgmii_rx_ctl_n(i_rgmii_rx_ctl_n),
        .i_rgmii_rx_ctl_p(i_rgmii_rx_ctl_p),
        .i_rgmii_rxc_n(i_rgmii_rxc_n),
        .i_rgmii_rxc_p(i_rgmii_rxc_p),
        .i_rgmii_rxd_n(i_rgmii_rxd_n),
        .i_rgmii_rxd_p(i_rgmii_rxd_p),
        .i_rst_tx_n(rst_125_peripheral_aresetn),
        .o_clk_rx(rgmii_lvds_bridge_0_o_clk_rx),
        .o_ps_gmii_col(rgmii_lvds_bridge_0_o_ps_gmii_col),
        .o_ps_gmii_crs(rgmii_lvds_bridge_0_o_ps_gmii_crs),
        .o_ps_gmii_rx_dv(rgmii_lvds_bridge_0_o_ps_gmii_rx_dv),
        .o_ps_gmii_rx_er(rgmii_lvds_bridge_0_o_ps_gmii_rx_er),
        .o_ps_gmii_rxd(rgmii_lvds_bridge_0_o_ps_gmii_rxd),
        .o_rgmii_tx_ctl_n(o_rgmii_tx_ctl_n),
        .o_rgmii_tx_ctl_p(o_rgmii_tx_ctl_p),
        .o_rgmii_txc_n(o_rgmii_txc_n),
        .o_rgmii_txc_p(o_rgmii_txc_p),
        .o_rgmii_txd_n(o_rgmii_txd_n),
        .o_rgmii_txd_p(o_rgmii_txd_p),
        .s_axi_aclk(zynq_ultra_ps_e_0_pl_clk0),
        .s_axi_araddr(ctrl_ic_M04_AXI_ARADDR[7:0]),
        .s_axi_aresetn(rst_100_peripheral_aresetn),
        .s_axi_arprot(ctrl_ic_M04_AXI_ARPROT),
        .s_axi_arready(ctrl_ic_M04_AXI_ARREADY),
        .s_axi_arvalid(ctrl_ic_M04_AXI_ARVALID),
        .s_axi_awaddr(ctrl_ic_M04_AXI_AWADDR[7:0]),
        .s_axi_awprot(ctrl_ic_M04_AXI_AWPROT),
        .s_axi_awready(ctrl_ic_M04_AXI_AWREADY),
        .s_axi_awvalid(ctrl_ic_M04_AXI_AWVALID),
        .s_axi_bready(ctrl_ic_M04_AXI_BREADY),
        .s_axi_bresp(ctrl_ic_M04_AXI_BRESP),
        .s_axi_bvalid(ctrl_ic_M04_AXI_BVALID),
        .s_axi_rdata(ctrl_ic_M04_AXI_RDATA),
        .s_axi_rready(ctrl_ic_M04_AXI_RREADY),
        .s_axi_rresp(ctrl_ic_M04_AXI_RRESP),
        .s_axi_rvalid(ctrl_ic_M04_AXI_RVALID),
        .s_axi_wdata(ctrl_ic_M04_AXI_WDATA),
        .s_axi_wready(ctrl_ic_M04_AXI_WREADY),
        .s_axi_wstrb(ctrl_ic_M04_AXI_WSTRB),
        .s_axi_wvalid(ctrl_ic_M04_AXI_WVALID));
  system_rst_100_0 rst_100
       (.aux_reset_in(1'b1),
        .dcm_locked(1'b1),
        .ext_reset_in(ps_reset_inv_Res),
        .mb_debug_sys_rst(1'b0),
        .peripheral_aresetn(rst_100_peripheral_aresetn),
        .slowest_sync_clk(zynq_ultra_ps_e_0_pl_clk0));
  system_rst_125_0 rst_125
       (.aux_reset_in(1'b1),
        .dcm_locked(clk_wiz_lvds_locked),
        .ext_reset_in(ps_reset_inv_Res),
        .mb_debug_sys_rst(1'b0),
        .peripheral_aresetn(rst_125_peripheral_aresetn),
        .slowest_sync_clk(clk_wiz_lvds_clk_tx_125m));
  system_rst_hp_0 rst_hp
       (.aux_reset_in(1'b1),
        .dcm_locked(clk_wiz_hp_locked),
        .ext_reset_in(ps_reset_inv_Res),
        .mb_debug_sys_rst(1'b0),
        .peripheral_aresetn(rst_hp_peripheral_aresetn),
        .slowest_sync_clk(clk_wiz_hp_clk_hp));
  system_rst_mig0_0 rst_mig0
       (.aux_reset_in(1'b1),
        .dcm_locked(const1_dout),
        .ext_reset_in(ddr4_0_c0_ddr4_ui_clk_sync_rst),
        .mb_debug_sys_rst(1'b0),
        .peripheral_aresetn(rst_mig0_peripheral_aresetn),
        .slowest_sync_clk(ddr4_0_c0_ddr4_ui_clk));
  system_rst_mig1_0 rst_mig1
       (.aux_reset_in(1'b1),
        .dcm_locked(const1_dout),
        .ext_reset_in(ddr4_1_c0_ddr4_ui_clk_sync_rst),
        .mb_debug_sys_rst(1'b0),
        .peripheral_aresetn(rst_mig1_peripheral_aresetn),
        .slowest_sync_clk(ddr4_1_c0_ddr4_ui_clk));
  system_status_concat_0 status_concat
       (.In0(ddr4_0_c0_init_calib_complete),
        .In1(ddr4_1_c0_init_calib_complete),
        .dout(status_concat_dout));
  system_zynq_ultra_ps_e_0_0 zynq_ultra_ps_e_0
       (.emio_enet0_ext_int_in(const0_dout),
        .emio_enet0_gmii_col(rgmii_lvds_bridge_0_o_ps_gmii_col),
        .emio_enet0_gmii_crs(rgmii_lvds_bridge_0_o_ps_gmii_crs),
        .emio_enet0_gmii_rx_clk(rgmii_lvds_bridge_0_o_clk_rx),
        .emio_enet0_gmii_rx_dv(rgmii_lvds_bridge_0_o_ps_gmii_rx_dv),
        .emio_enet0_gmii_rx_er(rgmii_lvds_bridge_0_o_ps_gmii_rx_er),
        .emio_enet0_gmii_rxd(rgmii_lvds_bridge_0_o_ps_gmii_rxd),
        .emio_enet0_gmii_tx_clk(clk_wiz_lvds_clk_tx_125m),
        .emio_enet0_gmii_tx_en(zynq_ultra_ps_e_0_emio_enet0_gmii_tx_en),
        .emio_enet0_gmii_tx_er(zynq_ultra_ps_e_0_emio_enet0_gmii_tx_er),
        .emio_enet0_gmii_txd(zynq_ultra_ps_e_0_emio_enet0_gmii_txd),
        .emio_enet0_tsu_inc_ctrl(const0_lvds_2b_dout),
        .maxigp0_araddr(zynq_ultra_ps_e_0_M_AXI_HPM0_FPD_ARADDR),
        .maxigp0_arburst(zynq_ultra_ps_e_0_M_AXI_HPM0_FPD_ARBURST),
        .maxigp0_arcache(zynq_ultra_ps_e_0_M_AXI_HPM0_FPD_ARCACHE),
        .maxigp0_arid(zynq_ultra_ps_e_0_M_AXI_HPM0_FPD_ARID),
        .maxigp0_arlen(zynq_ultra_ps_e_0_M_AXI_HPM0_FPD_ARLEN),
        .maxigp0_arlock(zynq_ultra_ps_e_0_M_AXI_HPM0_FPD_ARLOCK),
        .maxigp0_arprot(zynq_ultra_ps_e_0_M_AXI_HPM0_FPD_ARPROT),
        .maxigp0_arqos(zynq_ultra_ps_e_0_M_AXI_HPM0_FPD_ARQOS),
        .maxigp0_arready(zynq_ultra_ps_e_0_M_AXI_HPM0_FPD_ARREADY),
        .maxigp0_arsize(zynq_ultra_ps_e_0_M_AXI_HPM0_FPD_ARSIZE),
        .maxigp0_arvalid(zynq_ultra_ps_e_0_M_AXI_HPM0_FPD_ARVALID),
        .maxigp0_awaddr(zynq_ultra_ps_e_0_M_AXI_HPM0_FPD_AWADDR),
        .maxigp0_awburst(zynq_ultra_ps_e_0_M_AXI_HPM0_FPD_AWBURST),
        .maxigp0_awcache(zynq_ultra_ps_e_0_M_AXI_HPM0_FPD_AWCACHE),
        .maxigp0_awid(zynq_ultra_ps_e_0_M_AXI_HPM0_FPD_AWID),
        .maxigp0_awlen(zynq_ultra_ps_e_0_M_AXI_HPM0_FPD_AWLEN),
        .maxigp0_awlock(zynq_ultra_ps_e_0_M_AXI_HPM0_FPD_AWLOCK),
        .maxigp0_awprot(zynq_ultra_ps_e_0_M_AXI_HPM0_FPD_AWPROT),
        .maxigp0_awqos(zynq_ultra_ps_e_0_M_AXI_HPM0_FPD_AWQOS),
        .maxigp0_awready(zynq_ultra_ps_e_0_M_AXI_HPM0_FPD_AWREADY),
        .maxigp0_awsize(zynq_ultra_ps_e_0_M_AXI_HPM0_FPD_AWSIZE),
        .maxigp0_awvalid(zynq_ultra_ps_e_0_M_AXI_HPM0_FPD_AWVALID),
        .maxigp0_bid(zynq_ultra_ps_e_0_M_AXI_HPM0_FPD_BID),
        .maxigp0_bready(zynq_ultra_ps_e_0_M_AXI_HPM0_FPD_BREADY),
        .maxigp0_bresp(zynq_ultra_ps_e_0_M_AXI_HPM0_FPD_BRESP),
        .maxigp0_bvalid(zynq_ultra_ps_e_0_M_AXI_HPM0_FPD_BVALID),
        .maxigp0_rdata(zynq_ultra_ps_e_0_M_AXI_HPM0_FPD_RDATA),
        .maxigp0_rid(zynq_ultra_ps_e_0_M_AXI_HPM0_FPD_RID),
        .maxigp0_rlast(zynq_ultra_ps_e_0_M_AXI_HPM0_FPD_RLAST),
        .maxigp0_rready(zynq_ultra_ps_e_0_M_AXI_HPM0_FPD_RREADY),
        .maxigp0_rresp(zynq_ultra_ps_e_0_M_AXI_HPM0_FPD_RRESP),
        .maxigp0_rvalid(zynq_ultra_ps_e_0_M_AXI_HPM0_FPD_RVALID),
        .maxigp0_wdata(zynq_ultra_ps_e_0_M_AXI_HPM0_FPD_WDATA),
        .maxigp0_wlast(zynq_ultra_ps_e_0_M_AXI_HPM0_FPD_WLAST),
        .maxigp0_wready(zynq_ultra_ps_e_0_M_AXI_HPM0_FPD_WREADY),
        .maxigp0_wstrb(zynq_ultra_ps_e_0_M_AXI_HPM0_FPD_WSTRB),
        .maxigp0_wvalid(zynq_ultra_ps_e_0_M_AXI_HPM0_FPD_WVALID),
        .maxihpm0_fpd_aclk(zynq_ultra_ps_e_0_pl_clk0),
        .pl_clk0(zynq_ultra_ps_e_0_pl_clk0),
        .pl_ps_irq0(axi_intc_0_irq),
        .pl_resetn0(zynq_ultra_ps_e_0_pl_resetn0),
        .saxigp2_araddr({1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,airtllm_v3_m_axi_hp0_ARADDR}),
        .saxigp2_arburst(airtllm_v3_m_axi_hp0_ARBURST),
        .saxigp2_arcache(airtllm_v3_m_axi_hp0_ARCACHE),
        .saxigp2_arid(airtllm_v3_m_axi_hp0_ARID),
        .saxigp2_arlen(airtllm_v3_m_axi_hp0_ARLEN),
        .saxigp2_arlock(airtllm_v3_m_axi_hp0_ARLOCK),
        .saxigp2_arprot(airtllm_v3_m_axi_hp0_ARPROT),
        .saxigp2_arqos(airtllm_v3_m_axi_hp0_ARQOS),
        .saxigp2_arready(airtllm_v3_m_axi_hp0_ARREADY),
        .saxigp2_arsize(airtllm_v3_m_axi_hp0_ARSIZE),
        .saxigp2_aruser(1'b0),
        .saxigp2_arvalid(airtllm_v3_m_axi_hp0_ARVALID),
        .saxigp2_awaddr({1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,airtllm_v3_m_axi_hp0_AWADDR}),
        .saxigp2_awburst(airtllm_v3_m_axi_hp0_AWBURST),
        .saxigp2_awcache(airtllm_v3_m_axi_hp0_AWCACHE),
        .saxigp2_awid(airtllm_v3_m_axi_hp0_AWID),
        .saxigp2_awlen(airtllm_v3_m_axi_hp0_AWLEN),
        .saxigp2_awlock(airtllm_v3_m_axi_hp0_AWLOCK),
        .saxigp2_awprot(airtllm_v3_m_axi_hp0_AWPROT),
        .saxigp2_awqos(airtllm_v3_m_axi_hp0_AWQOS),
        .saxigp2_awready(airtllm_v3_m_axi_hp0_AWREADY),
        .saxigp2_awsize(airtllm_v3_m_axi_hp0_AWSIZE),
        .saxigp2_awuser(1'b0),
        .saxigp2_awvalid(airtllm_v3_m_axi_hp0_AWVALID),
        .saxigp2_bid(airtllm_v3_m_axi_hp0_BID),
        .saxigp2_bready(airtllm_v3_m_axi_hp0_BREADY),
        .saxigp2_bresp(airtllm_v3_m_axi_hp0_BRESP),
        .saxigp2_bvalid(airtllm_v3_m_axi_hp0_BVALID),
        .saxigp2_rdata(airtllm_v3_m_axi_hp0_RDATA),
        .saxigp2_rid(airtllm_v3_m_axi_hp0_RID),
        .saxigp2_rlast(airtllm_v3_m_axi_hp0_RLAST),
        .saxigp2_rready(airtllm_v3_m_axi_hp0_RREADY),
        .saxigp2_rresp(airtllm_v3_m_axi_hp0_RRESP),
        .saxigp2_rvalid(airtllm_v3_m_axi_hp0_RVALID),
        .saxigp2_wdata(airtllm_v3_m_axi_hp0_WDATA),
        .saxigp2_wlast(airtllm_v3_m_axi_hp0_WLAST),
        .saxigp2_wready(airtllm_v3_m_axi_hp0_WREADY),
        .saxigp2_wstrb(airtllm_v3_m_axi_hp0_WSTRB),
        .saxigp2_wvalid(airtllm_v3_m_axi_hp0_WVALID),
        .saxigp3_araddr({1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,airtllm_v3_m_axi_hp1_ARADDR}),
        .saxigp3_arburst(airtllm_v3_m_axi_hp1_ARBURST),
        .saxigp3_arcache(airtllm_v3_m_axi_hp1_ARCACHE),
        .saxigp3_arid(airtllm_v3_m_axi_hp1_ARID),
        .saxigp3_arlen(airtllm_v3_m_axi_hp1_ARLEN),
        .saxigp3_arlock(airtllm_v3_m_axi_hp1_ARLOCK),
        .saxigp3_arprot(airtllm_v3_m_axi_hp1_ARPROT),
        .saxigp3_arqos(airtllm_v3_m_axi_hp1_ARQOS),
        .saxigp3_arready(airtllm_v3_m_axi_hp1_ARREADY),
        .saxigp3_arsize(airtllm_v3_m_axi_hp1_ARSIZE),
        .saxigp3_aruser(1'b0),
        .saxigp3_arvalid(airtllm_v3_m_axi_hp1_ARVALID),
        .saxigp3_awaddr({1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,airtllm_v3_m_axi_hp1_AWADDR}),
        .saxigp3_awburst(airtllm_v3_m_axi_hp1_AWBURST),
        .saxigp3_awcache(airtllm_v3_m_axi_hp1_AWCACHE),
        .saxigp3_awid(airtllm_v3_m_axi_hp1_AWID),
        .saxigp3_awlen(airtllm_v3_m_axi_hp1_AWLEN),
        .saxigp3_awlock(airtllm_v3_m_axi_hp1_AWLOCK),
        .saxigp3_awprot(airtllm_v3_m_axi_hp1_AWPROT),
        .saxigp3_awqos(airtllm_v3_m_axi_hp1_AWQOS),
        .saxigp3_awready(airtllm_v3_m_axi_hp1_AWREADY),
        .saxigp3_awsize(airtllm_v3_m_axi_hp1_AWSIZE),
        .saxigp3_awuser(1'b0),
        .saxigp3_awvalid(airtllm_v3_m_axi_hp1_AWVALID),
        .saxigp3_bid(airtllm_v3_m_axi_hp1_BID),
        .saxigp3_bready(airtllm_v3_m_axi_hp1_BREADY),
        .saxigp3_bresp(airtllm_v3_m_axi_hp1_BRESP),
        .saxigp3_bvalid(airtllm_v3_m_axi_hp1_BVALID),
        .saxigp3_rdata(airtllm_v3_m_axi_hp1_RDATA),
        .saxigp3_rid(airtllm_v3_m_axi_hp1_RID),
        .saxigp3_rlast(airtllm_v3_m_axi_hp1_RLAST),
        .saxigp3_rready(airtllm_v3_m_axi_hp1_RREADY),
        .saxigp3_rresp(airtllm_v3_m_axi_hp1_RRESP),
        .saxigp3_rvalid(airtllm_v3_m_axi_hp1_RVALID),
        .saxigp3_wdata(airtllm_v3_m_axi_hp1_WDATA),
        .saxigp3_wlast(airtllm_v3_m_axi_hp1_WLAST),
        .saxigp3_wready(airtllm_v3_m_axi_hp1_WREADY),
        .saxigp3_wstrb(airtllm_v3_m_axi_hp1_WSTRB),
        .saxigp3_wvalid(airtllm_v3_m_axi_hp1_WVALID),
        .saxigp4_araddr({1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,airtllm_v3_m_axi_hp2_ARADDR}),
        .saxigp4_arburst(airtllm_v3_m_axi_hp2_ARBURST),
        .saxigp4_arcache(airtllm_v3_m_axi_hp2_ARCACHE),
        .saxigp4_arid(airtllm_v3_m_axi_hp2_ARID),
        .saxigp4_arlen(airtllm_v3_m_axi_hp2_ARLEN),
        .saxigp4_arlock(airtllm_v3_m_axi_hp2_ARLOCK),
        .saxigp4_arprot(airtllm_v3_m_axi_hp2_ARPROT),
        .saxigp4_arqos(airtllm_v3_m_axi_hp2_ARQOS),
        .saxigp4_arready(airtllm_v3_m_axi_hp2_ARREADY),
        .saxigp4_arsize(airtllm_v3_m_axi_hp2_ARSIZE),
        .saxigp4_aruser(1'b0),
        .saxigp4_arvalid(airtllm_v3_m_axi_hp2_ARVALID),
        .saxigp4_awaddr({1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,airtllm_v3_m_axi_hp2_AWADDR}),
        .saxigp4_awburst(airtllm_v3_m_axi_hp2_AWBURST),
        .saxigp4_awcache(airtllm_v3_m_axi_hp2_AWCACHE),
        .saxigp4_awid(airtllm_v3_m_axi_hp2_AWID),
        .saxigp4_awlen(airtllm_v3_m_axi_hp2_AWLEN),
        .saxigp4_awlock(airtllm_v3_m_axi_hp2_AWLOCK),
        .saxigp4_awprot(airtllm_v3_m_axi_hp2_AWPROT),
        .saxigp4_awqos(airtllm_v3_m_axi_hp2_AWQOS),
        .saxigp4_awready(airtllm_v3_m_axi_hp2_AWREADY),
        .saxigp4_awsize(airtllm_v3_m_axi_hp2_AWSIZE),
        .saxigp4_awuser(1'b0),
        .saxigp4_awvalid(airtllm_v3_m_axi_hp2_AWVALID),
        .saxigp4_bid(airtllm_v3_m_axi_hp2_BID),
        .saxigp4_bready(airtllm_v3_m_axi_hp2_BREADY),
        .saxigp4_bresp(airtllm_v3_m_axi_hp2_BRESP),
        .saxigp4_bvalid(airtllm_v3_m_axi_hp2_BVALID),
        .saxigp4_rdata(airtllm_v3_m_axi_hp2_RDATA),
        .saxigp4_rid(airtllm_v3_m_axi_hp2_RID),
        .saxigp4_rlast(airtllm_v3_m_axi_hp2_RLAST),
        .saxigp4_rready(airtllm_v3_m_axi_hp2_RREADY),
        .saxigp4_rresp(airtllm_v3_m_axi_hp2_RRESP),
        .saxigp4_rvalid(airtllm_v3_m_axi_hp2_RVALID),
        .saxigp4_wdata(airtllm_v3_m_axi_hp2_WDATA),
        .saxigp4_wlast(airtllm_v3_m_axi_hp2_WLAST),
        .saxigp4_wready(airtllm_v3_m_axi_hp2_WREADY),
        .saxigp4_wstrb(airtllm_v3_m_axi_hp2_WSTRB),
        .saxigp4_wvalid(airtllm_v3_m_axi_hp2_WVALID),
        .saxigp5_araddr({1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,airtllm_v3_m_axi_hp3_ARADDR}),
        .saxigp5_arburst(airtllm_v3_m_axi_hp3_ARBURST),
        .saxigp5_arcache(airtllm_v3_m_axi_hp3_ARCACHE),
        .saxigp5_arid(airtllm_v3_m_axi_hp3_ARID),
        .saxigp5_arlen(airtllm_v3_m_axi_hp3_ARLEN),
        .saxigp5_arlock(airtllm_v3_m_axi_hp3_ARLOCK),
        .saxigp5_arprot(airtllm_v3_m_axi_hp3_ARPROT),
        .saxigp5_arqos(airtllm_v3_m_axi_hp3_ARQOS),
        .saxigp5_arready(airtllm_v3_m_axi_hp3_ARREADY),
        .saxigp5_arsize(airtllm_v3_m_axi_hp3_ARSIZE),
        .saxigp5_aruser(1'b0),
        .saxigp5_arvalid(airtllm_v3_m_axi_hp3_ARVALID),
        .saxigp5_awaddr({1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,airtllm_v3_m_axi_hp3_AWADDR}),
        .saxigp5_awburst(airtllm_v3_m_axi_hp3_AWBURST),
        .saxigp5_awcache(airtllm_v3_m_axi_hp3_AWCACHE),
        .saxigp5_awid(airtllm_v3_m_axi_hp3_AWID),
        .saxigp5_awlen(airtllm_v3_m_axi_hp3_AWLEN),
        .saxigp5_awlock(airtllm_v3_m_axi_hp3_AWLOCK),
        .saxigp5_awprot(airtllm_v3_m_axi_hp3_AWPROT),
        .saxigp5_awqos(airtllm_v3_m_axi_hp3_AWQOS),
        .saxigp5_awready(airtllm_v3_m_axi_hp3_AWREADY),
        .saxigp5_awsize(airtllm_v3_m_axi_hp3_AWSIZE),
        .saxigp5_awuser(1'b0),
        .saxigp5_awvalid(airtllm_v3_m_axi_hp3_AWVALID),
        .saxigp5_bid(airtllm_v3_m_axi_hp3_BID),
        .saxigp5_bready(airtllm_v3_m_axi_hp3_BREADY),
        .saxigp5_bresp(airtllm_v3_m_axi_hp3_BRESP),
        .saxigp5_bvalid(airtllm_v3_m_axi_hp3_BVALID),
        .saxigp5_rdata(airtllm_v3_m_axi_hp3_RDATA),
        .saxigp5_rid(airtllm_v3_m_axi_hp3_RID),
        .saxigp5_rlast(airtllm_v3_m_axi_hp3_RLAST),
        .saxigp5_rready(airtllm_v3_m_axi_hp3_RREADY),
        .saxigp5_rresp(airtllm_v3_m_axi_hp3_RRESP),
        .saxigp5_rvalid(airtllm_v3_m_axi_hp3_RVALID),
        .saxigp5_wdata(airtllm_v3_m_axi_hp3_WDATA),
        .saxigp5_wlast(airtllm_v3_m_axi_hp3_WLAST),
        .saxigp5_wready(airtllm_v3_m_axi_hp3_WREADY),
        .saxigp5_wstrb(airtllm_v3_m_axi_hp3_WSTRB),
        .saxigp5_wvalid(airtllm_v3_m_axi_hp3_WVALID),
        .saxihp0_fpd_aclk(clk_wiz_hp_clk_hp),
        .saxihp1_fpd_aclk(clk_wiz_hp_clk_hp),
        .saxihp2_fpd_aclk(clk_wiz_hp_clk_hp),
        .saxihp3_fpd_aclk(clk_wiz_hp_clk_hp));
endmodule

module system_ctrl_ic_0
   (ACLK,
    ARESETN,
    M00_ACLK,
    M00_ARESETN,
    M00_AXI_araddr,
    M00_AXI_arprot,
    M00_AXI_arready,
    M00_AXI_arvalid,
    M00_AXI_awaddr,
    M00_AXI_awprot,
    M00_AXI_awready,
    M00_AXI_awvalid,
    M00_AXI_bready,
    M00_AXI_bresp,
    M00_AXI_bvalid,
    M00_AXI_rdata,
    M00_AXI_rready,
    M00_AXI_rresp,
    M00_AXI_rvalid,
    M00_AXI_wdata,
    M00_AXI_wready,
    M00_AXI_wstrb,
    M00_AXI_wvalid,
    M01_ACLK,
    M01_ARESETN,
    M01_AXI_araddr,
    M01_AXI_arready,
    M01_AXI_arvalid,
    M01_AXI_awaddr,
    M01_AXI_awready,
    M01_AXI_awvalid,
    M01_AXI_bready,
    M01_AXI_bresp,
    M01_AXI_bvalid,
    M01_AXI_rdata,
    M01_AXI_rready,
    M01_AXI_rresp,
    M01_AXI_rvalid,
    M01_AXI_wdata,
    M01_AXI_wready,
    M01_AXI_wstrb,
    M01_AXI_wvalid,
    M02_ACLK,
    M02_ARESETN,
    M02_AXI_araddr,
    M02_AXI_arready,
    M02_AXI_arvalid,
    M02_AXI_awaddr,
    M02_AXI_awready,
    M02_AXI_awvalid,
    M02_AXI_bready,
    M02_AXI_bresp,
    M02_AXI_bvalid,
    M02_AXI_rdata,
    M02_AXI_rready,
    M02_AXI_rresp,
    M02_AXI_rvalid,
    M02_AXI_wdata,
    M02_AXI_wready,
    M02_AXI_wstrb,
    M02_AXI_wvalid,
    M03_ACLK,
    M03_ARESETN,
    M03_AXI_araddr,
    M03_AXI_arready,
    M03_AXI_arvalid,
    M03_AXI_awaddr,
    M03_AXI_awready,
    M03_AXI_awvalid,
    M03_AXI_bready,
    M03_AXI_bresp,
    M03_AXI_bvalid,
    M03_AXI_rdata,
    M03_AXI_rready,
    M03_AXI_rresp,
    M03_AXI_rvalid,
    M03_AXI_wdata,
    M03_AXI_wready,
    M03_AXI_wstrb,
    M03_AXI_wvalid,
    M04_ACLK,
    M04_ARESETN,
    M04_AXI_araddr,
    M04_AXI_arprot,
    M04_AXI_arready,
    M04_AXI_arvalid,
    M04_AXI_awaddr,
    M04_AXI_awprot,
    M04_AXI_awready,
    M04_AXI_awvalid,
    M04_AXI_bready,
    M04_AXI_bresp,
    M04_AXI_bvalid,
    M04_AXI_rdata,
    M04_AXI_rready,
    M04_AXI_rresp,
    M04_AXI_rvalid,
    M04_AXI_wdata,
    M04_AXI_wready,
    M04_AXI_wstrb,
    M04_AXI_wvalid,
    S00_ACLK,
    S00_ARESETN,
    S00_AXI_araddr,
    S00_AXI_arburst,
    S00_AXI_arcache,
    S00_AXI_arid,
    S00_AXI_arlen,
    S00_AXI_arlock,
    S00_AXI_arprot,
    S00_AXI_arqos,
    S00_AXI_arready,
    S00_AXI_arsize,
    S00_AXI_arvalid,
    S00_AXI_awaddr,
    S00_AXI_awburst,
    S00_AXI_awcache,
    S00_AXI_awid,
    S00_AXI_awlen,
    S00_AXI_awlock,
    S00_AXI_awprot,
    S00_AXI_awqos,
    S00_AXI_awready,
    S00_AXI_awsize,
    S00_AXI_awvalid,
    S00_AXI_bid,
    S00_AXI_bready,
    S00_AXI_bresp,
    S00_AXI_bvalid,
    S00_AXI_rdata,
    S00_AXI_rid,
    S00_AXI_rlast,
    S00_AXI_rready,
    S00_AXI_rresp,
    S00_AXI_rvalid,
    S00_AXI_wdata,
    S00_AXI_wlast,
    S00_AXI_wready,
    S00_AXI_wstrb,
    S00_AXI_wvalid);
  input ACLK;
  input ARESETN;
  input M00_ACLK;
  input M00_ARESETN;
  output [15:0]M00_AXI_araddr;
  output [2:0]M00_AXI_arprot;
  input M00_AXI_arready;
  output M00_AXI_arvalid;
  output [15:0]M00_AXI_awaddr;
  output [2:0]M00_AXI_awprot;
  input M00_AXI_awready;
  output M00_AXI_awvalid;
  output M00_AXI_bready;
  input [1:0]M00_AXI_bresp;
  input M00_AXI_bvalid;
  input [31:0]M00_AXI_rdata;
  output M00_AXI_rready;
  input [1:0]M00_AXI_rresp;
  input M00_AXI_rvalid;
  output [31:0]M00_AXI_wdata;
  input M00_AXI_wready;
  output [3:0]M00_AXI_wstrb;
  output M00_AXI_wvalid;
  input M01_ACLK;
  input M01_ARESETN;
  output [39:0]M01_AXI_araddr;
  input [0:0]M01_AXI_arready;
  output [0:0]M01_AXI_arvalid;
  output [39:0]M01_AXI_awaddr;
  input [0:0]M01_AXI_awready;
  output [0:0]M01_AXI_awvalid;
  output [0:0]M01_AXI_bready;
  input [1:0]M01_AXI_bresp;
  input [0:0]M01_AXI_bvalid;
  input [31:0]M01_AXI_rdata;
  output [0:0]M01_AXI_rready;
  input [1:0]M01_AXI_rresp;
  input [0:0]M01_AXI_rvalid;
  output [31:0]M01_AXI_wdata;
  input [0:0]M01_AXI_wready;
  output [3:0]M01_AXI_wstrb;
  output [0:0]M01_AXI_wvalid;
  input M02_ACLK;
  input M02_ARESETN;
  output [39:0]M02_AXI_araddr;
  input [0:0]M02_AXI_arready;
  output [0:0]M02_AXI_arvalid;
  output [39:0]M02_AXI_awaddr;
  input [0:0]M02_AXI_awready;
  output [0:0]M02_AXI_awvalid;
  output [0:0]M02_AXI_bready;
  input [1:0]M02_AXI_bresp;
  input [0:0]M02_AXI_bvalid;
  input [31:0]M02_AXI_rdata;
  output [0:0]M02_AXI_rready;
  input [1:0]M02_AXI_rresp;
  input [0:0]M02_AXI_rvalid;
  output [31:0]M02_AXI_wdata;
  input [0:0]M02_AXI_wready;
  output [3:0]M02_AXI_wstrb;
  output [0:0]M02_AXI_wvalid;
  input M03_ACLK;
  input M03_ARESETN;
  output [39:0]M03_AXI_araddr;
  input [0:0]M03_AXI_arready;
  output [0:0]M03_AXI_arvalid;
  output [39:0]M03_AXI_awaddr;
  input [0:0]M03_AXI_awready;
  output [0:0]M03_AXI_awvalid;
  output [0:0]M03_AXI_bready;
  input [1:0]M03_AXI_bresp;
  input [0:0]M03_AXI_bvalid;
  input [31:0]M03_AXI_rdata;
  output [0:0]M03_AXI_rready;
  input [1:0]M03_AXI_rresp;
  input [0:0]M03_AXI_rvalid;
  output [31:0]M03_AXI_wdata;
  input [0:0]M03_AXI_wready;
  output [3:0]M03_AXI_wstrb;
  output [0:0]M03_AXI_wvalid;
  input M04_ACLK;
  input M04_ARESETN;
  output [39:0]M04_AXI_araddr;
  output [2:0]M04_AXI_arprot;
  input [0:0]M04_AXI_arready;
  output [0:0]M04_AXI_arvalid;
  output [39:0]M04_AXI_awaddr;
  output [2:0]M04_AXI_awprot;
  input [0:0]M04_AXI_awready;
  output [0:0]M04_AXI_awvalid;
  output [0:0]M04_AXI_bready;
  input [1:0]M04_AXI_bresp;
  input [0:0]M04_AXI_bvalid;
  input [31:0]M04_AXI_rdata;
  output [0:0]M04_AXI_rready;
  input [1:0]M04_AXI_rresp;
  input [0:0]M04_AXI_rvalid;
  output [31:0]M04_AXI_wdata;
  input [0:0]M04_AXI_wready;
  output [3:0]M04_AXI_wstrb;
  output [0:0]M04_AXI_wvalid;
  input S00_ACLK;
  input S00_ARESETN;
  input [39:0]S00_AXI_araddr;
  input [1:0]S00_AXI_arburst;
  input [3:0]S00_AXI_arcache;
  input [15:0]S00_AXI_arid;
  input [7:0]S00_AXI_arlen;
  input [0:0]S00_AXI_arlock;
  input [2:0]S00_AXI_arprot;
  input [3:0]S00_AXI_arqos;
  output S00_AXI_arready;
  input [2:0]S00_AXI_arsize;
  input S00_AXI_arvalid;
  input [39:0]S00_AXI_awaddr;
  input [1:0]S00_AXI_awburst;
  input [3:0]S00_AXI_awcache;
  input [15:0]S00_AXI_awid;
  input [7:0]S00_AXI_awlen;
  input [0:0]S00_AXI_awlock;
  input [2:0]S00_AXI_awprot;
  input [3:0]S00_AXI_awqos;
  output S00_AXI_awready;
  input [2:0]S00_AXI_awsize;
  input S00_AXI_awvalid;
  output [15:0]S00_AXI_bid;
  input S00_AXI_bready;
  output [1:0]S00_AXI_bresp;
  output S00_AXI_bvalid;
  output [127:0]S00_AXI_rdata;
  output [15:0]S00_AXI_rid;
  output S00_AXI_rlast;
  input S00_AXI_rready;
  output [1:0]S00_AXI_rresp;
  output S00_AXI_rvalid;
  input [127:0]S00_AXI_wdata;
  input S00_AXI_wlast;
  output S00_AXI_wready;
  input [15:0]S00_AXI_wstrb;
  input S00_AXI_wvalid;

  wire ACLK;
  wire ARESETN;
  wire M00_ACLK;
  wire M00_ARESETN;
  wire [15:0]M00_AXI_araddr;
  wire [2:0]M00_AXI_arprot;
  wire M00_AXI_arready;
  wire M00_AXI_arvalid;
  wire [15:0]M00_AXI_awaddr;
  wire [2:0]M00_AXI_awprot;
  wire M00_AXI_awready;
  wire M00_AXI_awvalid;
  wire M00_AXI_bready;
  wire [1:0]M00_AXI_bresp;
  wire M00_AXI_bvalid;
  wire [31:0]M00_AXI_rdata;
  wire M00_AXI_rready;
  wire [1:0]M00_AXI_rresp;
  wire M00_AXI_rvalid;
  wire [31:0]M00_AXI_wdata;
  wire M00_AXI_wready;
  wire [3:0]M00_AXI_wstrb;
  wire M00_AXI_wvalid;
  wire M01_ACLK;
  wire M01_ARESETN;
  wire [39:0]M01_AXI_araddr;
  wire [0:0]M01_AXI_arready;
  wire [0:0]M01_AXI_arvalid;
  wire [39:0]M01_AXI_awaddr;
  wire [0:0]M01_AXI_awready;
  wire [0:0]M01_AXI_awvalid;
  wire [0:0]M01_AXI_bready;
  wire [1:0]M01_AXI_bresp;
  wire [0:0]M01_AXI_bvalid;
  wire [31:0]M01_AXI_rdata;
  wire [0:0]M01_AXI_rready;
  wire [1:0]M01_AXI_rresp;
  wire [0:0]M01_AXI_rvalid;
  wire [31:0]M01_AXI_wdata;
  wire [0:0]M01_AXI_wready;
  wire [3:0]M01_AXI_wstrb;
  wire [0:0]M01_AXI_wvalid;
  wire M02_ACLK;
  wire M02_ARESETN;
  wire [39:0]M02_AXI_araddr;
  wire [0:0]M02_AXI_arready;
  wire [0:0]M02_AXI_arvalid;
  wire [39:0]M02_AXI_awaddr;
  wire [0:0]M02_AXI_awready;
  wire [0:0]M02_AXI_awvalid;
  wire [0:0]M02_AXI_bready;
  wire [1:0]M02_AXI_bresp;
  wire [0:0]M02_AXI_bvalid;
  wire [31:0]M02_AXI_rdata;
  wire [0:0]M02_AXI_rready;
  wire [1:0]M02_AXI_rresp;
  wire [0:0]M02_AXI_rvalid;
  wire [31:0]M02_AXI_wdata;
  wire [0:0]M02_AXI_wready;
  wire [3:0]M02_AXI_wstrb;
  wire [0:0]M02_AXI_wvalid;
  wire M03_ACLK;
  wire M03_ARESETN;
  wire [39:0]M03_AXI_araddr;
  wire [0:0]M03_AXI_arready;
  wire [0:0]M03_AXI_arvalid;
  wire [39:0]M03_AXI_awaddr;
  wire [0:0]M03_AXI_awready;
  wire [0:0]M03_AXI_awvalid;
  wire [0:0]M03_AXI_bready;
  wire [1:0]M03_AXI_bresp;
  wire [0:0]M03_AXI_bvalid;
  wire [31:0]M03_AXI_rdata;
  wire [0:0]M03_AXI_rready;
  wire [1:0]M03_AXI_rresp;
  wire [0:0]M03_AXI_rvalid;
  wire [31:0]M03_AXI_wdata;
  wire [0:0]M03_AXI_wready;
  wire [3:0]M03_AXI_wstrb;
  wire [0:0]M03_AXI_wvalid;
  wire M04_ACLK;
  wire M04_ARESETN;
  wire [39:0]M04_AXI_araddr;
  wire [2:0]M04_AXI_arprot;
  wire [0:0]M04_AXI_arready;
  wire [0:0]M04_AXI_arvalid;
  wire [39:0]M04_AXI_awaddr;
  wire [2:0]M04_AXI_awprot;
  wire [0:0]M04_AXI_awready;
  wire [0:0]M04_AXI_awvalid;
  wire [0:0]M04_AXI_bready;
  wire [1:0]M04_AXI_bresp;
  wire [0:0]M04_AXI_bvalid;
  wire [31:0]M04_AXI_rdata;
  wire [0:0]M04_AXI_rready;
  wire [1:0]M04_AXI_rresp;
  wire [0:0]M04_AXI_rvalid;
  wire [31:0]M04_AXI_wdata;
  wire [0:0]M04_AXI_wready;
  wire [3:0]M04_AXI_wstrb;
  wire [0:0]M04_AXI_wvalid;
  wire S00_ACLK;
  wire S00_ARESETN;
  wire [39:0]S00_AXI_araddr;
  wire [1:0]S00_AXI_arburst;
  wire [3:0]S00_AXI_arcache;
  wire [15:0]S00_AXI_arid;
  wire [7:0]S00_AXI_arlen;
  wire [0:0]S00_AXI_arlock;
  wire [2:0]S00_AXI_arprot;
  wire [3:0]S00_AXI_arqos;
  wire S00_AXI_arready;
  wire [2:0]S00_AXI_arsize;
  wire S00_AXI_arvalid;
  wire [39:0]S00_AXI_awaddr;
  wire [1:0]S00_AXI_awburst;
  wire [3:0]S00_AXI_awcache;
  wire [15:0]S00_AXI_awid;
  wire [7:0]S00_AXI_awlen;
  wire [0:0]S00_AXI_awlock;
  wire [2:0]S00_AXI_awprot;
  wire [3:0]S00_AXI_awqos;
  wire S00_AXI_awready;
  wire [2:0]S00_AXI_awsize;
  wire S00_AXI_awvalid;
  wire [15:0]S00_AXI_bid;
  wire S00_AXI_bready;
  wire [1:0]S00_AXI_bresp;
  wire S00_AXI_bvalid;
  wire [127:0]S00_AXI_rdata;
  wire [15:0]S00_AXI_rid;
  wire S00_AXI_rlast;
  wire S00_AXI_rready;
  wire [1:0]S00_AXI_rresp;
  wire S00_AXI_rvalid;
  wire [127:0]S00_AXI_wdata;
  wire S00_AXI_wlast;
  wire S00_AXI_wready;
  wire [15:0]S00_AXI_wstrb;
  wire S00_AXI_wvalid;
  wire [39:0]s00_couplers_to_xbar_ARADDR;
  wire [2:0]s00_couplers_to_xbar_ARPROT;
  wire [0:0]s00_couplers_to_xbar_ARREADY;
  wire s00_couplers_to_xbar_ARVALID;
  wire [39:0]s00_couplers_to_xbar_AWADDR;
  wire [2:0]s00_couplers_to_xbar_AWPROT;
  wire [0:0]s00_couplers_to_xbar_AWREADY;
  wire s00_couplers_to_xbar_AWVALID;
  wire s00_couplers_to_xbar_BREADY;
  wire [1:0]s00_couplers_to_xbar_BRESP;
  wire [0:0]s00_couplers_to_xbar_BVALID;
  wire [31:0]s00_couplers_to_xbar_RDATA;
  wire s00_couplers_to_xbar_RREADY;
  wire [1:0]s00_couplers_to_xbar_RRESP;
  wire [0:0]s00_couplers_to_xbar_RVALID;
  wire [31:0]s00_couplers_to_xbar_WDATA;
  wire [0:0]s00_couplers_to_xbar_WREADY;
  wire [3:0]s00_couplers_to_xbar_WSTRB;
  wire s00_couplers_to_xbar_WVALID;
  wire [39:0]xbar_to_m00_couplers_ARADDR;
  wire [2:0]xbar_to_m00_couplers_ARPROT;
  wire xbar_to_m00_couplers_ARREADY;
  wire [0:0]xbar_to_m00_couplers_ARVALID;
  wire [39:0]xbar_to_m00_couplers_AWADDR;
  wire [2:0]xbar_to_m00_couplers_AWPROT;
  wire xbar_to_m00_couplers_AWREADY;
  wire [0:0]xbar_to_m00_couplers_AWVALID;
  wire [0:0]xbar_to_m00_couplers_BREADY;
  wire [1:0]xbar_to_m00_couplers_BRESP;
  wire xbar_to_m00_couplers_BVALID;
  wire [31:0]xbar_to_m00_couplers_RDATA;
  wire [0:0]xbar_to_m00_couplers_RREADY;
  wire [1:0]xbar_to_m00_couplers_RRESP;
  wire xbar_to_m00_couplers_RVALID;
  wire [31:0]xbar_to_m00_couplers_WDATA;
  wire xbar_to_m00_couplers_WREADY;
  wire [3:0]xbar_to_m00_couplers_WSTRB;
  wire [0:0]xbar_to_m00_couplers_WVALID;
  wire [79:40]xbar_to_m01_couplers_ARADDR;
  wire [0:0]xbar_to_m01_couplers_ARREADY;
  wire [1:1]xbar_to_m01_couplers_ARVALID;
  wire [79:40]xbar_to_m01_couplers_AWADDR;
  wire [0:0]xbar_to_m01_couplers_AWREADY;
  wire [1:1]xbar_to_m01_couplers_AWVALID;
  wire [1:1]xbar_to_m01_couplers_BREADY;
  wire [1:0]xbar_to_m01_couplers_BRESP;
  wire [0:0]xbar_to_m01_couplers_BVALID;
  wire [31:0]xbar_to_m01_couplers_RDATA;
  wire [1:1]xbar_to_m01_couplers_RREADY;
  wire [1:0]xbar_to_m01_couplers_RRESP;
  wire [0:0]xbar_to_m01_couplers_RVALID;
  wire [63:32]xbar_to_m01_couplers_WDATA;
  wire [0:0]xbar_to_m01_couplers_WREADY;
  wire [7:4]xbar_to_m01_couplers_WSTRB;
  wire [1:1]xbar_to_m01_couplers_WVALID;
  wire [119:80]xbar_to_m02_couplers_ARADDR;
  wire [0:0]xbar_to_m02_couplers_ARREADY;
  wire [2:2]xbar_to_m02_couplers_ARVALID;
  wire [119:80]xbar_to_m02_couplers_AWADDR;
  wire [0:0]xbar_to_m02_couplers_AWREADY;
  wire [2:2]xbar_to_m02_couplers_AWVALID;
  wire [2:2]xbar_to_m02_couplers_BREADY;
  wire [1:0]xbar_to_m02_couplers_BRESP;
  wire [0:0]xbar_to_m02_couplers_BVALID;
  wire [31:0]xbar_to_m02_couplers_RDATA;
  wire [2:2]xbar_to_m02_couplers_RREADY;
  wire [1:0]xbar_to_m02_couplers_RRESP;
  wire [0:0]xbar_to_m02_couplers_RVALID;
  wire [95:64]xbar_to_m02_couplers_WDATA;
  wire [0:0]xbar_to_m02_couplers_WREADY;
  wire [11:8]xbar_to_m02_couplers_WSTRB;
  wire [2:2]xbar_to_m02_couplers_WVALID;
  wire [159:120]xbar_to_m03_couplers_ARADDR;
  wire [0:0]xbar_to_m03_couplers_ARREADY;
  wire [3:3]xbar_to_m03_couplers_ARVALID;
  wire [159:120]xbar_to_m03_couplers_AWADDR;
  wire [0:0]xbar_to_m03_couplers_AWREADY;
  wire [3:3]xbar_to_m03_couplers_AWVALID;
  wire [3:3]xbar_to_m03_couplers_BREADY;
  wire [1:0]xbar_to_m03_couplers_BRESP;
  wire [0:0]xbar_to_m03_couplers_BVALID;
  wire [31:0]xbar_to_m03_couplers_RDATA;
  wire [3:3]xbar_to_m03_couplers_RREADY;
  wire [1:0]xbar_to_m03_couplers_RRESP;
  wire [0:0]xbar_to_m03_couplers_RVALID;
  wire [127:96]xbar_to_m03_couplers_WDATA;
  wire [0:0]xbar_to_m03_couplers_WREADY;
  wire [15:12]xbar_to_m03_couplers_WSTRB;
  wire [3:3]xbar_to_m03_couplers_WVALID;
  wire [199:160]xbar_to_m04_couplers_ARADDR;
  wire [14:12]xbar_to_m04_couplers_ARPROT;
  wire [0:0]xbar_to_m04_couplers_ARREADY;
  wire [4:4]xbar_to_m04_couplers_ARVALID;
  wire [199:160]xbar_to_m04_couplers_AWADDR;
  wire [14:12]xbar_to_m04_couplers_AWPROT;
  wire [0:0]xbar_to_m04_couplers_AWREADY;
  wire [4:4]xbar_to_m04_couplers_AWVALID;
  wire [4:4]xbar_to_m04_couplers_BREADY;
  wire [1:0]xbar_to_m04_couplers_BRESP;
  wire [0:0]xbar_to_m04_couplers_BVALID;
  wire [31:0]xbar_to_m04_couplers_RDATA;
  wire [4:4]xbar_to_m04_couplers_RREADY;
  wire [1:0]xbar_to_m04_couplers_RRESP;
  wire [0:0]xbar_to_m04_couplers_RVALID;
  wire [159:128]xbar_to_m04_couplers_WDATA;
  wire [0:0]xbar_to_m04_couplers_WREADY;
  wire [19:16]xbar_to_m04_couplers_WSTRB;
  wire [4:4]xbar_to_m04_couplers_WVALID;
  wire [14:0]NLW_xbar_m_axi_arprot_UNCONNECTED;
  wire [14:0]NLW_xbar_m_axi_awprot_UNCONNECTED;

  m00_couplers_imp_NVHDX9 m00_couplers
       (.M_ACLK(M00_ACLK),
        .M_ARESETN(M00_ARESETN),
        .M_AXI_araddr(M00_AXI_araddr),
        .M_AXI_arprot(M00_AXI_arprot),
        .M_AXI_arready(M00_AXI_arready),
        .M_AXI_arvalid(M00_AXI_arvalid),
        .M_AXI_awaddr(M00_AXI_awaddr),
        .M_AXI_awprot(M00_AXI_awprot),
        .M_AXI_awready(M00_AXI_awready),
        .M_AXI_awvalid(M00_AXI_awvalid),
        .M_AXI_bready(M00_AXI_bready),
        .M_AXI_bresp(M00_AXI_bresp),
        .M_AXI_bvalid(M00_AXI_bvalid),
        .M_AXI_rdata(M00_AXI_rdata),
        .M_AXI_rready(M00_AXI_rready),
        .M_AXI_rresp(M00_AXI_rresp),
        .M_AXI_rvalid(M00_AXI_rvalid),
        .M_AXI_wdata(M00_AXI_wdata),
        .M_AXI_wready(M00_AXI_wready),
        .M_AXI_wstrb(M00_AXI_wstrb),
        .M_AXI_wvalid(M00_AXI_wvalid),
        .S_ACLK(ACLK),
        .S_ARESETN(ARESETN),
        .S_AXI_araddr(xbar_to_m00_couplers_ARADDR),
        .S_AXI_arprot(xbar_to_m00_couplers_ARPROT),
        .S_AXI_arready(xbar_to_m00_couplers_ARREADY),
        .S_AXI_arvalid(xbar_to_m00_couplers_ARVALID),
        .S_AXI_awaddr(xbar_to_m00_couplers_AWADDR),
        .S_AXI_awprot(xbar_to_m00_couplers_AWPROT),
        .S_AXI_awready(xbar_to_m00_couplers_AWREADY),
        .S_AXI_awvalid(xbar_to_m00_couplers_AWVALID),
        .S_AXI_bready(xbar_to_m00_couplers_BREADY),
        .S_AXI_bresp(xbar_to_m00_couplers_BRESP),
        .S_AXI_bvalid(xbar_to_m00_couplers_BVALID),
        .S_AXI_rdata(xbar_to_m00_couplers_RDATA),
        .S_AXI_rready(xbar_to_m00_couplers_RREADY),
        .S_AXI_rresp(xbar_to_m00_couplers_RRESP),
        .S_AXI_rvalid(xbar_to_m00_couplers_RVALID),
        .S_AXI_wdata(xbar_to_m00_couplers_WDATA),
        .S_AXI_wready(xbar_to_m00_couplers_WREADY),
        .S_AXI_wstrb(xbar_to_m00_couplers_WSTRB),
        .S_AXI_wvalid(xbar_to_m00_couplers_WVALID));
  m01_couplers_imp_1WX2F58 m01_couplers
       (.M_ACLK(M01_ACLK),
        .M_ARESETN(M01_ARESETN),
        .M_AXI_araddr(M01_AXI_araddr),
        .M_AXI_arready(M01_AXI_arready),
        .M_AXI_arvalid(M01_AXI_arvalid),
        .M_AXI_awaddr(M01_AXI_awaddr),
        .M_AXI_awready(M01_AXI_awready),
        .M_AXI_awvalid(M01_AXI_awvalid),
        .M_AXI_bready(M01_AXI_bready),
        .M_AXI_bresp(M01_AXI_bresp),
        .M_AXI_bvalid(M01_AXI_bvalid),
        .M_AXI_rdata(M01_AXI_rdata),
        .M_AXI_rready(M01_AXI_rready),
        .M_AXI_rresp(M01_AXI_rresp),
        .M_AXI_rvalid(M01_AXI_rvalid),
        .M_AXI_wdata(M01_AXI_wdata),
        .M_AXI_wready(M01_AXI_wready),
        .M_AXI_wstrb(M01_AXI_wstrb),
        .M_AXI_wvalid(M01_AXI_wvalid),
        .S_ACLK(ACLK),
        .S_ARESETN(ARESETN),
        .S_AXI_araddr(xbar_to_m01_couplers_ARADDR),
        .S_AXI_arready(xbar_to_m01_couplers_ARREADY),
        .S_AXI_arvalid(xbar_to_m01_couplers_ARVALID),
        .S_AXI_awaddr(xbar_to_m01_couplers_AWADDR),
        .S_AXI_awready(xbar_to_m01_couplers_AWREADY),
        .S_AXI_awvalid(xbar_to_m01_couplers_AWVALID),
        .S_AXI_bready(xbar_to_m01_couplers_BREADY),
        .S_AXI_bresp(xbar_to_m01_couplers_BRESP),
        .S_AXI_bvalid(xbar_to_m01_couplers_BVALID),
        .S_AXI_rdata(xbar_to_m01_couplers_RDATA),
        .S_AXI_rready(xbar_to_m01_couplers_RREADY),
        .S_AXI_rresp(xbar_to_m01_couplers_RRESP),
        .S_AXI_rvalid(xbar_to_m01_couplers_RVALID),
        .S_AXI_wdata(xbar_to_m01_couplers_WDATA),
        .S_AXI_wready(xbar_to_m01_couplers_WREADY),
        .S_AXI_wstrb(xbar_to_m01_couplers_WSTRB),
        .S_AXI_wvalid(xbar_to_m01_couplers_WVALID));
  m02_couplers_imp_1M6CDSU m02_couplers
       (.M_ACLK(M02_ACLK),
        .M_ARESETN(M02_ARESETN),
        .M_AXI_araddr(M02_AXI_araddr),
        .M_AXI_arready(M02_AXI_arready),
        .M_AXI_arvalid(M02_AXI_arvalid),
        .M_AXI_awaddr(M02_AXI_awaddr),
        .M_AXI_awready(M02_AXI_awready),
        .M_AXI_awvalid(M02_AXI_awvalid),
        .M_AXI_bready(M02_AXI_bready),
        .M_AXI_bresp(M02_AXI_bresp),
        .M_AXI_bvalid(M02_AXI_bvalid),
        .M_AXI_rdata(M02_AXI_rdata),
        .M_AXI_rready(M02_AXI_rready),
        .M_AXI_rresp(M02_AXI_rresp),
        .M_AXI_rvalid(M02_AXI_rvalid),
        .M_AXI_wdata(M02_AXI_wdata),
        .M_AXI_wready(M02_AXI_wready),
        .M_AXI_wstrb(M02_AXI_wstrb),
        .M_AXI_wvalid(M02_AXI_wvalid),
        .S_ACLK(ACLK),
        .S_ARESETN(ARESETN),
        .S_AXI_araddr(xbar_to_m02_couplers_ARADDR),
        .S_AXI_arready(xbar_to_m02_couplers_ARREADY),
        .S_AXI_arvalid(xbar_to_m02_couplers_ARVALID),
        .S_AXI_awaddr(xbar_to_m02_couplers_AWADDR),
        .S_AXI_awready(xbar_to_m02_couplers_AWREADY),
        .S_AXI_awvalid(xbar_to_m02_couplers_AWVALID),
        .S_AXI_bready(xbar_to_m02_couplers_BREADY),
        .S_AXI_bresp(xbar_to_m02_couplers_BRESP),
        .S_AXI_bvalid(xbar_to_m02_couplers_BVALID),
        .S_AXI_rdata(xbar_to_m02_couplers_RDATA),
        .S_AXI_rready(xbar_to_m02_couplers_RREADY),
        .S_AXI_rresp(xbar_to_m02_couplers_RRESP),
        .S_AXI_rvalid(xbar_to_m02_couplers_RVALID),
        .S_AXI_wdata(xbar_to_m02_couplers_WDATA),
        .S_AXI_wready(xbar_to_m02_couplers_WREADY),
        .S_AXI_wstrb(xbar_to_m02_couplers_WSTRB),
        .S_AXI_wvalid(xbar_to_m02_couplers_WVALID));
  m03_couplers_imp_ZG6LOV m03_couplers
       (.M_ACLK(M03_ACLK),
        .M_ARESETN(M03_ARESETN),
        .M_AXI_araddr(M03_AXI_araddr),
        .M_AXI_arready(M03_AXI_arready),
        .M_AXI_arvalid(M03_AXI_arvalid),
        .M_AXI_awaddr(M03_AXI_awaddr),
        .M_AXI_awready(M03_AXI_awready),
        .M_AXI_awvalid(M03_AXI_awvalid),
        .M_AXI_bready(M03_AXI_bready),
        .M_AXI_bresp(M03_AXI_bresp),
        .M_AXI_bvalid(M03_AXI_bvalid),
        .M_AXI_rdata(M03_AXI_rdata),
        .M_AXI_rready(M03_AXI_rready),
        .M_AXI_rresp(M03_AXI_rresp),
        .M_AXI_rvalid(M03_AXI_rvalid),
        .M_AXI_wdata(M03_AXI_wdata),
        .M_AXI_wready(M03_AXI_wready),
        .M_AXI_wstrb(M03_AXI_wstrb),
        .M_AXI_wvalid(M03_AXI_wvalid),
        .S_ACLK(ACLK),
        .S_ARESETN(ARESETN),
        .S_AXI_araddr(xbar_to_m03_couplers_ARADDR),
        .S_AXI_arready(xbar_to_m03_couplers_ARREADY),
        .S_AXI_arvalid(xbar_to_m03_couplers_ARVALID),
        .S_AXI_awaddr(xbar_to_m03_couplers_AWADDR),
        .S_AXI_awready(xbar_to_m03_couplers_AWREADY),
        .S_AXI_awvalid(xbar_to_m03_couplers_AWVALID),
        .S_AXI_bready(xbar_to_m03_couplers_BREADY),
        .S_AXI_bresp(xbar_to_m03_couplers_BRESP),
        .S_AXI_bvalid(xbar_to_m03_couplers_BVALID),
        .S_AXI_rdata(xbar_to_m03_couplers_RDATA),
        .S_AXI_rready(xbar_to_m03_couplers_RREADY),
        .S_AXI_rresp(xbar_to_m03_couplers_RRESP),
        .S_AXI_rvalid(xbar_to_m03_couplers_RVALID),
        .S_AXI_wdata(xbar_to_m03_couplers_WDATA),
        .S_AXI_wready(xbar_to_m03_couplers_WREADY),
        .S_AXI_wstrb(xbar_to_m03_couplers_WSTRB),
        .S_AXI_wvalid(xbar_to_m03_couplers_WVALID));
  m04_couplers_imp_104TV7E m04_couplers
       (.M_ACLK(M04_ACLK),
        .M_ARESETN(M04_ARESETN),
        .M_AXI_araddr(M04_AXI_araddr),
        .M_AXI_arprot(M04_AXI_arprot),
        .M_AXI_arready(M04_AXI_arready),
        .M_AXI_arvalid(M04_AXI_arvalid),
        .M_AXI_awaddr(M04_AXI_awaddr),
        .M_AXI_awprot(M04_AXI_awprot),
        .M_AXI_awready(M04_AXI_awready),
        .M_AXI_awvalid(M04_AXI_awvalid),
        .M_AXI_bready(M04_AXI_bready),
        .M_AXI_bresp(M04_AXI_bresp),
        .M_AXI_bvalid(M04_AXI_bvalid),
        .M_AXI_rdata(M04_AXI_rdata),
        .M_AXI_rready(M04_AXI_rready),
        .M_AXI_rresp(M04_AXI_rresp),
        .M_AXI_rvalid(M04_AXI_rvalid),
        .M_AXI_wdata(M04_AXI_wdata),
        .M_AXI_wready(M04_AXI_wready),
        .M_AXI_wstrb(M04_AXI_wstrb),
        .M_AXI_wvalid(M04_AXI_wvalid),
        .S_ACLK(ACLK),
        .S_ARESETN(ARESETN),
        .S_AXI_araddr(xbar_to_m04_couplers_ARADDR),
        .S_AXI_arprot(xbar_to_m04_couplers_ARPROT),
        .S_AXI_arready(xbar_to_m04_couplers_ARREADY),
        .S_AXI_arvalid(xbar_to_m04_couplers_ARVALID),
        .S_AXI_awaddr(xbar_to_m04_couplers_AWADDR),
        .S_AXI_awprot(xbar_to_m04_couplers_AWPROT),
        .S_AXI_awready(xbar_to_m04_couplers_AWREADY),
        .S_AXI_awvalid(xbar_to_m04_couplers_AWVALID),
        .S_AXI_bready(xbar_to_m04_couplers_BREADY),
        .S_AXI_bresp(xbar_to_m04_couplers_BRESP),
        .S_AXI_bvalid(xbar_to_m04_couplers_BVALID),
        .S_AXI_rdata(xbar_to_m04_couplers_RDATA),
        .S_AXI_rready(xbar_to_m04_couplers_RREADY),
        .S_AXI_rresp(xbar_to_m04_couplers_RRESP),
        .S_AXI_rvalid(xbar_to_m04_couplers_RVALID),
        .S_AXI_wdata(xbar_to_m04_couplers_WDATA),
        .S_AXI_wready(xbar_to_m04_couplers_WREADY),
        .S_AXI_wstrb(xbar_to_m04_couplers_WSTRB),
        .S_AXI_wvalid(xbar_to_m04_couplers_WVALID));
  s00_couplers_imp_R24LRG s00_couplers
       (.M_ACLK(ACLK),
        .M_ARESETN(ARESETN),
        .M_AXI_araddr(s00_couplers_to_xbar_ARADDR),
        .M_AXI_arprot(s00_couplers_to_xbar_ARPROT),
        .M_AXI_arready(s00_couplers_to_xbar_ARREADY),
        .M_AXI_arvalid(s00_couplers_to_xbar_ARVALID),
        .M_AXI_awaddr(s00_couplers_to_xbar_AWADDR),
        .M_AXI_awprot(s00_couplers_to_xbar_AWPROT),
        .M_AXI_awready(s00_couplers_to_xbar_AWREADY),
        .M_AXI_awvalid(s00_couplers_to_xbar_AWVALID),
        .M_AXI_bready(s00_couplers_to_xbar_BREADY),
        .M_AXI_bresp(s00_couplers_to_xbar_BRESP),
        .M_AXI_bvalid(s00_couplers_to_xbar_BVALID),
        .M_AXI_rdata(s00_couplers_to_xbar_RDATA),
        .M_AXI_rready(s00_couplers_to_xbar_RREADY),
        .M_AXI_rresp(s00_couplers_to_xbar_RRESP),
        .M_AXI_rvalid(s00_couplers_to_xbar_RVALID),
        .M_AXI_wdata(s00_couplers_to_xbar_WDATA),
        .M_AXI_wready(s00_couplers_to_xbar_WREADY),
        .M_AXI_wstrb(s00_couplers_to_xbar_WSTRB),
        .M_AXI_wvalid(s00_couplers_to_xbar_WVALID),
        .S_ACLK(S00_ACLK),
        .S_ARESETN(S00_ARESETN),
        .S_AXI_araddr(S00_AXI_araddr),
        .S_AXI_arburst(S00_AXI_arburst),
        .S_AXI_arcache(S00_AXI_arcache),
        .S_AXI_arid(S00_AXI_arid),
        .S_AXI_arlen(S00_AXI_arlen),
        .S_AXI_arlock(S00_AXI_arlock),
        .S_AXI_arprot(S00_AXI_arprot),
        .S_AXI_arqos(S00_AXI_arqos),
        .S_AXI_arready(S00_AXI_arready),
        .S_AXI_arsize(S00_AXI_arsize),
        .S_AXI_arvalid(S00_AXI_arvalid),
        .S_AXI_awaddr(S00_AXI_awaddr),
        .S_AXI_awburst(S00_AXI_awburst),
        .S_AXI_awcache(S00_AXI_awcache),
        .S_AXI_awid(S00_AXI_awid),
        .S_AXI_awlen(S00_AXI_awlen),
        .S_AXI_awlock(S00_AXI_awlock),
        .S_AXI_awprot(S00_AXI_awprot),
        .S_AXI_awqos(S00_AXI_awqos),
        .S_AXI_awready(S00_AXI_awready),
        .S_AXI_awsize(S00_AXI_awsize),
        .S_AXI_awvalid(S00_AXI_awvalid),
        .S_AXI_bid(S00_AXI_bid),
        .S_AXI_bready(S00_AXI_bready),
        .S_AXI_bresp(S00_AXI_bresp),
        .S_AXI_bvalid(S00_AXI_bvalid),
        .S_AXI_rdata(S00_AXI_rdata),
        .S_AXI_rid(S00_AXI_rid),
        .S_AXI_rlast(S00_AXI_rlast),
        .S_AXI_rready(S00_AXI_rready),
        .S_AXI_rresp(S00_AXI_rresp),
        .S_AXI_rvalid(S00_AXI_rvalid),
        .S_AXI_wdata(S00_AXI_wdata),
        .S_AXI_wlast(S00_AXI_wlast),
        .S_AXI_wready(S00_AXI_wready),
        .S_AXI_wstrb(S00_AXI_wstrb),
        .S_AXI_wvalid(S00_AXI_wvalid));
  system_ctrl_ic_imp_xbar_0 xbar
       (.aclk(ACLK),
        .aresetn(ARESETN),
        .m_axi_araddr({xbar_to_m04_couplers_ARADDR,xbar_to_m03_couplers_ARADDR,xbar_to_m02_couplers_ARADDR,xbar_to_m01_couplers_ARADDR,xbar_to_m00_couplers_ARADDR}),
        .m_axi_arprot({xbar_to_m04_couplers_ARPROT,NLW_xbar_m_axi_arprot_UNCONNECTED[11:3],xbar_to_m00_couplers_ARPROT}),
        .m_axi_arready({xbar_to_m04_couplers_ARREADY,xbar_to_m03_couplers_ARREADY,xbar_to_m02_couplers_ARREADY,xbar_to_m01_couplers_ARREADY,xbar_to_m00_couplers_ARREADY}),
        .m_axi_arvalid({xbar_to_m04_couplers_ARVALID,xbar_to_m03_couplers_ARVALID,xbar_to_m02_couplers_ARVALID,xbar_to_m01_couplers_ARVALID,xbar_to_m00_couplers_ARVALID}),
        .m_axi_awaddr({xbar_to_m04_couplers_AWADDR,xbar_to_m03_couplers_AWADDR,xbar_to_m02_couplers_AWADDR,xbar_to_m01_couplers_AWADDR,xbar_to_m00_couplers_AWADDR}),
        .m_axi_awprot({xbar_to_m04_couplers_AWPROT,NLW_xbar_m_axi_awprot_UNCONNECTED[11:3],xbar_to_m00_couplers_AWPROT}),
        .m_axi_awready({xbar_to_m04_couplers_AWREADY,xbar_to_m03_couplers_AWREADY,xbar_to_m02_couplers_AWREADY,xbar_to_m01_couplers_AWREADY,xbar_to_m00_couplers_AWREADY}),
        .m_axi_awvalid({xbar_to_m04_couplers_AWVALID,xbar_to_m03_couplers_AWVALID,xbar_to_m02_couplers_AWVALID,xbar_to_m01_couplers_AWVALID,xbar_to_m00_couplers_AWVALID}),
        .m_axi_bready({xbar_to_m04_couplers_BREADY,xbar_to_m03_couplers_BREADY,xbar_to_m02_couplers_BREADY,xbar_to_m01_couplers_BREADY,xbar_to_m00_couplers_BREADY}),
        .m_axi_bresp({xbar_to_m04_couplers_BRESP,xbar_to_m03_couplers_BRESP,xbar_to_m02_couplers_BRESP,xbar_to_m01_couplers_BRESP,xbar_to_m00_couplers_BRESP}),
        .m_axi_bvalid({xbar_to_m04_couplers_BVALID,xbar_to_m03_couplers_BVALID,xbar_to_m02_couplers_BVALID,xbar_to_m01_couplers_BVALID,xbar_to_m00_couplers_BVALID}),
        .m_axi_rdata({xbar_to_m04_couplers_RDATA,xbar_to_m03_couplers_RDATA,xbar_to_m02_couplers_RDATA,xbar_to_m01_couplers_RDATA,xbar_to_m00_couplers_RDATA}),
        .m_axi_rready({xbar_to_m04_couplers_RREADY,xbar_to_m03_couplers_RREADY,xbar_to_m02_couplers_RREADY,xbar_to_m01_couplers_RREADY,xbar_to_m00_couplers_RREADY}),
        .m_axi_rresp({xbar_to_m04_couplers_RRESP,xbar_to_m03_couplers_RRESP,xbar_to_m02_couplers_RRESP,xbar_to_m01_couplers_RRESP,xbar_to_m00_couplers_RRESP}),
        .m_axi_rvalid({xbar_to_m04_couplers_RVALID,xbar_to_m03_couplers_RVALID,xbar_to_m02_couplers_RVALID,xbar_to_m01_couplers_RVALID,xbar_to_m00_couplers_RVALID}),
        .m_axi_wdata({xbar_to_m04_couplers_WDATA,xbar_to_m03_couplers_WDATA,xbar_to_m02_couplers_WDATA,xbar_to_m01_couplers_WDATA,xbar_to_m00_couplers_WDATA}),
        .m_axi_wready({xbar_to_m04_couplers_WREADY,xbar_to_m03_couplers_WREADY,xbar_to_m02_couplers_WREADY,xbar_to_m01_couplers_WREADY,xbar_to_m00_couplers_WREADY}),
        .m_axi_wstrb({xbar_to_m04_couplers_WSTRB,xbar_to_m03_couplers_WSTRB,xbar_to_m02_couplers_WSTRB,xbar_to_m01_couplers_WSTRB,xbar_to_m00_couplers_WSTRB}),
        .m_axi_wvalid({xbar_to_m04_couplers_WVALID,xbar_to_m03_couplers_WVALID,xbar_to_m02_couplers_WVALID,xbar_to_m01_couplers_WVALID,xbar_to_m00_couplers_WVALID}),
        .s_axi_araddr(s00_couplers_to_xbar_ARADDR),
        .s_axi_arprot(s00_couplers_to_xbar_ARPROT),
        .s_axi_arready(s00_couplers_to_xbar_ARREADY),
        .s_axi_arvalid(s00_couplers_to_xbar_ARVALID),
        .s_axi_awaddr(s00_couplers_to_xbar_AWADDR),
        .s_axi_awprot(s00_couplers_to_xbar_AWPROT),
        .s_axi_awready(s00_couplers_to_xbar_AWREADY),
        .s_axi_awvalid(s00_couplers_to_xbar_AWVALID),
        .s_axi_bready(s00_couplers_to_xbar_BREADY),
        .s_axi_bresp(s00_couplers_to_xbar_BRESP),
        .s_axi_bvalid(s00_couplers_to_xbar_BVALID),
        .s_axi_rdata(s00_couplers_to_xbar_RDATA),
        .s_axi_rready(s00_couplers_to_xbar_RREADY),
        .s_axi_rresp(s00_couplers_to_xbar_RRESP),
        .s_axi_rvalid(s00_couplers_to_xbar_RVALID),
        .s_axi_wdata(s00_couplers_to_xbar_WDATA),
        .s_axi_wready(s00_couplers_to_xbar_WREADY),
        .s_axi_wstrb(s00_couplers_to_xbar_WSTRB),
        .s_axi_wvalid(s00_couplers_to_xbar_WVALID));
endmodule
