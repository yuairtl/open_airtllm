// Zero-LUT pure wire join merging HP0 read channels (AR/R) and write channels (AW/W/B).
// RTL_STRUCTURE: wiring
// RTL_CHILD_INSTANCE_SITES: 0
module airtllm_hp0_rw_join (
  // HP0 write channels from airtllm_ps_wr_eng
  (* airtl_clk = "combinational", airtl_rst = "none" *)
  input  logic [5:0]   s_axi_hp0_wr_awid,
  (* airtl_clk = "combinational", airtl_rst = "none" *)
  input  logic [39:0]  s_axi_hp0_wr_awaddr,
  (* airtl_clk = "combinational", airtl_rst = "none" *)
  input  logic [7:0]   s_axi_hp0_wr_awlen,
  (* airtl_clk = "combinational", airtl_rst = "none" *)
  input  logic [2:0]   s_axi_hp0_wr_awsize,
  (* airtl_clk = "combinational", airtl_rst = "none" *)
  input  logic [1:0]   s_axi_hp0_wr_awburst,
  (* airtl_clk = "combinational", airtl_rst = "none" *)
  input  logic         s_axi_hp0_wr_awlock,
  (* airtl_clk = "combinational", airtl_rst = "none" *)
  input  logic [3:0]   s_axi_hp0_wr_awcache,
  (* airtl_clk = "combinational", airtl_rst = "none" *)
  input  logic [2:0]   s_axi_hp0_wr_awprot,
  (* airtl_clk = "combinational", airtl_rst = "none" *)
  input  logic [3:0]   s_axi_hp0_wr_awqos,
  (* airtl_clk = "combinational", airtl_rst = "none" *)
  input  logic         s_axi_hp0_wr_awvalid,
  (* airtl_clk = "combinational", airtl_rst = "none" *)
  output logic         s_axi_hp0_wr_awready,
  (* airtl_clk = "combinational", airtl_rst = "none" *)
  input  logic [127:0] s_axi_hp0_wr_wdata,
  (* airtl_clk = "combinational", airtl_rst = "none" *)
  input  logic [15:0]  s_axi_hp0_wr_wstrb,
  (* airtl_clk = "combinational", airtl_rst = "none" *)
  input  logic         s_axi_hp0_wr_wlast,
  (* airtl_clk = "combinational", airtl_rst = "none" *)
  input  logic         s_axi_hp0_wr_wvalid,
  (* airtl_clk = "combinational", airtl_rst = "none" *)
  output logic         s_axi_hp0_wr_wready,
  (* airtl_clk = "combinational", airtl_rst = "none" *)
  output logic [5:0]   s_axi_hp0_wr_bid,
  (* airtl_clk = "combinational", airtl_rst = "none" *)
  output logic [1:0]   s_axi_hp0_wr_bresp,
  (* airtl_clk = "combinational", airtl_rst = "none" *)
  output logic         s_axi_hp0_wr_bvalid,
  (* airtl_clk = "combinational", airtl_rst = "none" *)
  input  logic         s_axi_hp0_wr_bready,
  // HP0 read channels from airtllm_ps_rd_lanes
  (* airtl_clk = "combinational", airtl_rst = "none" *)
  input  logic [5:0]   s_axi_hp0_rd_arid,
  (* airtl_clk = "combinational", airtl_rst = "none" *)
  input  logic [39:0]  s_axi_hp0_rd_araddr,
  (* airtl_clk = "combinational", airtl_rst = "none" *)
  input  logic [7:0]   s_axi_hp0_rd_arlen,
  (* airtl_clk = "combinational", airtl_rst = "none" *)
  input  logic [2:0]   s_axi_hp0_rd_arsize,
  (* airtl_clk = "combinational", airtl_rst = "none" *)
  input  logic [1:0]   s_axi_hp0_rd_arburst,
  (* airtl_clk = "combinational", airtl_rst = "none" *)
  input  logic         s_axi_hp0_rd_arlock,
  (* airtl_clk = "combinational", airtl_rst = "none" *)
  input  logic [3:0]   s_axi_hp0_rd_arcache,
  (* airtl_clk = "combinational", airtl_rst = "none" *)
  input  logic [2:0]   s_axi_hp0_rd_arprot,
  (* airtl_clk = "combinational", airtl_rst = "none" *)
  input  logic [3:0]   s_axi_hp0_rd_arqos,
  (* airtl_clk = "combinational", airtl_rst = "none" *)
  input  logic         s_axi_hp0_rd_arvalid,
  (* airtl_clk = "combinational", airtl_rst = "none" *)
  output logic         s_axi_hp0_rd_arready,
  (* airtl_clk = "combinational", airtl_rst = "none" *)
  output logic [5:0]   s_axi_hp0_rd_rid,
  (* airtl_clk = "combinational", airtl_rst = "none" *)
  output logic [127:0] s_axi_hp0_rd_rdata,
  (* airtl_clk = "combinational", airtl_rst = "none" *)
  output logic [1:0]   s_axi_hp0_rd_rresp,
  (* airtl_clk = "combinational", airtl_rst = "none" *)
  output logic         s_axi_hp0_rd_rlast,
  (* airtl_clk = "combinational", airtl_rst = "none" *)
  output logic         s_axi_hp0_rd_rvalid,
  (* airtl_clk = "combinational", airtl_rst = "none" *)
  input  logic         s_axi_hp0_rd_rready,
  // Merged full-duplex HP0 AXI4 master interface
  (* airtl_clk = "combinational", airtl_rst = "none" *)
  output logic [5:0]   m_axi_hp0_awid,
  (* airtl_clk = "combinational", airtl_rst = "none" *)
  output logic [39:0]  m_axi_hp0_awaddr,
  (* airtl_clk = "combinational", airtl_rst = "none" *)
  output logic [7:0]   m_axi_hp0_awlen,
  (* airtl_clk = "combinational", airtl_rst = "none" *)
  output logic [2:0]   m_axi_hp0_awsize,
  (* airtl_clk = "combinational", airtl_rst = "none" *)
  output logic [1:0]   m_axi_hp0_awburst,
  (* airtl_clk = "combinational", airtl_rst = "none" *)
  output logic         m_axi_hp0_awlock,
  (* airtl_clk = "combinational", airtl_rst = "none" *)
  output logic [3:0]   m_axi_hp0_awcache,
  (* airtl_clk = "combinational", airtl_rst = "none" *)
  output logic [2:0]   m_axi_hp0_awprot,
  (* airtl_clk = "combinational", airtl_rst = "none" *)
  output logic [3:0]   m_axi_hp0_awqos,
  (* airtl_clk = "combinational", airtl_rst = "none" *)
  output logic         m_axi_hp0_awvalid,
  (* airtl_clk = "combinational", airtl_rst = "none" *)
  input  logic         m_axi_hp0_awready,
  (* airtl_clk = "combinational", airtl_rst = "none" *)
  output logic [127:0] m_axi_hp0_wdata,
  (* airtl_clk = "combinational", airtl_rst = "none" *)
  output logic [15:0]  m_axi_hp0_wstrb,
  (* airtl_clk = "combinational", airtl_rst = "none" *)
  output logic         m_axi_hp0_wlast,
  (* airtl_clk = "combinational", airtl_rst = "none" *)
  output logic         m_axi_hp0_wvalid,
  (* airtl_clk = "combinational", airtl_rst = "none" *)
  input  logic         m_axi_hp0_wready,
  (* airtl_clk = "combinational", airtl_rst = "none" *)
  input  logic [5:0]   m_axi_hp0_bid,
  (* airtl_clk = "combinational", airtl_rst = "none" *)
  input  logic [1:0]   m_axi_hp0_bresp,
  (* airtl_clk = "combinational", airtl_rst = "none" *)
  input  logic         m_axi_hp0_bvalid,
  (* airtl_clk = "combinational", airtl_rst = "none" *)
  output logic         m_axi_hp0_bready,
  (* airtl_clk = "combinational", airtl_rst = "none" *)
  output logic [5:0]   m_axi_hp0_arid,
  (* airtl_clk = "combinational", airtl_rst = "none" *)
  output logic [39:0]  m_axi_hp0_araddr,
  (* airtl_clk = "combinational", airtl_rst = "none" *)
  output logic [7:0]   m_axi_hp0_arlen,
  (* airtl_clk = "combinational", airtl_rst = "none" *)
  output logic [2:0]   m_axi_hp0_arsize,
  (* airtl_clk = "combinational", airtl_rst = "none" *)
  output logic [1:0]   m_axi_hp0_arburst,
  (* airtl_clk = "combinational", airtl_rst = "none" *)
  output logic         m_axi_hp0_arlock,
  (* airtl_clk = "combinational", airtl_rst = "none" *)
  output logic [3:0]   m_axi_hp0_arcache,
  (* airtl_clk = "combinational", airtl_rst = "none" *)
  output logic [2:0]   m_axi_hp0_arprot,
  (* airtl_clk = "combinational", airtl_rst = "none" *)
  output logic [3:0]   m_axi_hp0_arqos,
  (* airtl_clk = "combinational", airtl_rst = "none" *)
  output logic         m_axi_hp0_arvalid,
  (* airtl_clk = "combinational", airtl_rst = "none" *)
  input  logic         m_axi_hp0_arready,
  (* airtl_clk = "combinational", airtl_rst = "none" *)
  input  logic [5:0]   m_axi_hp0_rid,
  (* airtl_clk = "combinational", airtl_rst = "none" *)
  input  logic [127:0] m_axi_hp0_rdata,
  (* airtl_clk = "combinational", airtl_rst = "none" *)
  input  logic [1:0]   m_axi_hp0_rresp,
  (* airtl_clk = "combinational", airtl_rst = "none" *)
  input  logic         m_axi_hp0_rlast,
  (* airtl_clk = "combinational", airtl_rst = "none" *)
  input  logic         m_axi_hp0_rvalid,
  (* airtl_clk = "combinational", airtl_rst = "none" *)
  output logic         m_axi_hp0_rready
);
  assign m_axi_hp0_awid       = s_axi_hp0_wr_awid;
  assign m_axi_hp0_awaddr     = s_axi_hp0_wr_awaddr;
  assign m_axi_hp0_awlen      = s_axi_hp0_wr_awlen;
  assign m_axi_hp0_awsize     = s_axi_hp0_wr_awsize;
  assign m_axi_hp0_awburst    = s_axi_hp0_wr_awburst;
  assign m_axi_hp0_awlock     = s_axi_hp0_wr_awlock;
  assign m_axi_hp0_awcache    = s_axi_hp0_wr_awcache;
  assign m_axi_hp0_awprot     = s_axi_hp0_wr_awprot;
  assign m_axi_hp0_awqos      = s_axi_hp0_wr_awqos;
  assign m_axi_hp0_awvalid    = s_axi_hp0_wr_awvalid;
  assign s_axi_hp0_wr_awready = m_axi_hp0_awready;

  assign m_axi_hp0_wdata      = s_axi_hp0_wr_wdata;
  assign m_axi_hp0_wstrb      = s_axi_hp0_wr_wstrb;
  assign m_axi_hp0_wlast      = s_axi_hp0_wr_wlast;
  assign m_axi_hp0_wvalid     = s_axi_hp0_wr_wvalid;
  assign s_axi_hp0_wr_wready  = m_axi_hp0_wready;

  assign s_axi_hp0_wr_bid     = m_axi_hp0_bid;
  assign s_axi_hp0_wr_bresp   = m_axi_hp0_bresp;
  assign s_axi_hp0_wr_bvalid  = m_axi_hp0_bvalid;
  assign m_axi_hp0_bready     = s_axi_hp0_wr_bready;

  assign m_axi_hp0_arid       = s_axi_hp0_rd_arid;
  assign m_axi_hp0_araddr     = s_axi_hp0_rd_araddr;
  assign m_axi_hp0_arlen      = s_axi_hp0_rd_arlen;
  assign m_axi_hp0_arsize     = s_axi_hp0_rd_arsize;
  assign m_axi_hp0_arburst    = s_axi_hp0_rd_arburst;
  assign m_axi_hp0_arlock     = s_axi_hp0_rd_arlock;
  assign m_axi_hp0_arcache    = s_axi_hp0_rd_arcache;
  assign m_axi_hp0_arprot     = s_axi_hp0_rd_arprot;
  assign m_axi_hp0_arqos      = s_axi_hp0_rd_arqos;
  assign m_axi_hp0_arvalid    = s_axi_hp0_rd_arvalid;
  assign s_axi_hp0_rd_arready = m_axi_hp0_arready;

  assign s_axi_hp0_rd_rid     = m_axi_hp0_rid;
  assign s_axi_hp0_rd_rdata   = m_axi_hp0_rdata;
  assign s_axi_hp0_rd_rresp   = m_axi_hp0_rresp;
  assign s_axi_hp0_rd_rlast   = m_axi_hp0_rlast;
  assign s_axi_hp0_rd_rvalid  = m_axi_hp0_rvalid;
  assign m_axi_hp0_rready     = s_axi_hp0_rd_rready;
endmodule
