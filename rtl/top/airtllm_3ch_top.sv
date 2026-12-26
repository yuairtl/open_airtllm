// Pure-wiring full-chip 3-channel top integrating reset trees, VecHub, CDCs, 3 Tiles, and Mem.
// RTL_STRUCTURE: wiring
// RTL_CHILD_INSTANCE_SITES: 13
// rtl-quality: allow multi-clock-cdc-review -- structural top bridging domains via airtllm_ch_cdc
module airtllm_3ch_top (
  // Domain clocks and active-low domain resets from Vivado proc_sys_reset blocks.
  (* airtl_clk = "i_clk_hp", airtl_rst = "none" *)
  input  logic         i_clk_hp,
  (* airtl_clk = "i_clk_mig0", airtl_rst = "none" *)
  input  logic         i_clk_mig0,
  (* airtl_clk = "i_clk_mig1", airtl_rst = "none" *)
  input  logic         i_clk_mig1,
  (* airtl_clk = "i_clk_hp", airtl_rst = "none" *)
  input  logic         i_rst_hp_n,
  (* airtl_clk = "i_clk_mig0", airtl_rst = "none" *)
  input  logic         i_rst_mig0_n,
  (* airtl_clk = "i_clk_mig1", airtl_rst = "none" *)
  input  logic         i_rst_mig1_n,
  (* airtl_clk = "i_clk_hp", airtl_rstn = "i_rst_hp_n" *)
  output logic         o_irq,

  // Unified AXI4-Lite CSR slave interface (0xA000_0000, clk_hp domain).
  (* airtl_clk = "i_clk_hp", airtl_rstn = "i_rst_hp_n" *)
  input  logic [15:0]  s_axi_ctrl_awaddr,
  (* airtl_clk = "i_clk_hp", airtl_rstn = "i_rst_hp_n" *)
  input  logic [2:0]   s_axi_ctrl_awprot,
  (* airtl_clk = "i_clk_hp", airtl_rstn = "i_rst_hp_n" *)
  input  logic         s_axi_ctrl_awvalid,
  (* airtl_clk = "i_clk_hp", airtl_rstn = "i_rst_hp_n" *)
  output logic         s_axi_ctrl_awready,
  (* airtl_clk = "i_clk_hp", airtl_rstn = "i_rst_hp_n" *)
  input  logic [31:0]  s_axi_ctrl_wdata,
  (* airtl_clk = "i_clk_hp", airtl_rstn = "i_rst_hp_n" *)
  input  logic [3:0]   s_axi_ctrl_wstrb,
  (* airtl_clk = "i_clk_hp", airtl_rstn = "i_rst_hp_n" *)
  input  logic         s_axi_ctrl_wvalid,
  (* airtl_clk = "i_clk_hp", airtl_rstn = "i_rst_hp_n" *)
  output logic         s_axi_ctrl_wready,
  (* airtl_clk = "i_clk_hp", airtl_rstn = "i_rst_hp_n" *)
  output logic [1:0]   s_axi_ctrl_bresp,
  (* airtl_clk = "i_clk_hp", airtl_rstn = "i_rst_hp_n" *)
  output logic         s_axi_ctrl_bvalid,
  (* airtl_clk = "i_clk_hp", airtl_rstn = "i_rst_hp_n" *)
  input  logic         s_axi_ctrl_bready,
  (* airtl_clk = "i_clk_hp", airtl_rstn = "i_rst_hp_n" *)
  input  logic [15:0]  s_axi_ctrl_araddr,
  (* airtl_clk = "i_clk_hp", airtl_rstn = "i_rst_hp_n" *)
  input  logic [2:0]   s_axi_ctrl_arprot,
  (* airtl_clk = "i_clk_hp", airtl_rstn = "i_rst_hp_n" *)
  input  logic         s_axi_ctrl_arvalid,
  (* airtl_clk = "i_clk_hp", airtl_rstn = "i_rst_hp_n" *)
  output logic         s_axi_ctrl_arready,
  (* airtl_clk = "i_clk_hp", airtl_rstn = "i_rst_hp_n" *)
  output logic [31:0]  s_axi_ctrl_rdata,
  (* airtl_clk = "i_clk_hp", airtl_rstn = "i_rst_hp_n" *)
  output logic [1:0]   s_axi_ctrl_rresp,
  (* airtl_clk = "i_clk_hp", airtl_rstn = "i_rst_hp_n" *)
  output logic         s_axi_ctrl_rvalid,
  (* airtl_clk = "i_clk_hp", airtl_rstn = "i_rst_hp_n" *)
  input  logic         s_axi_ctrl_rready,

  // PL DDR4 MIG0 AXI4 master interface (34b addr, 512b data, 4b ID, clk_mig0).
  (* airtl_clk = "i_clk_mig0", airtl_rstn = "i_rst_mig0_n" *)
  output logic [3:0]   m_axi_mig0_awid,
  (* airtl_clk = "i_clk_mig0", airtl_rstn = "i_rst_mig0_n" *)
  output logic [33:0]  m_axi_mig0_awaddr,
  (* airtl_clk = "i_clk_mig0", airtl_rstn = "i_rst_mig0_n" *)
  output logic [7:0]   m_axi_mig0_awlen,
  (* airtl_clk = "i_clk_mig0", airtl_rstn = "i_rst_mig0_n" *)
  output logic [2:0]   m_axi_mig0_awsize,
  (* airtl_clk = "i_clk_mig0", airtl_rstn = "i_rst_mig0_n" *)
  output logic [1:0]   m_axi_mig0_awburst,
  (* airtl_clk = "i_clk_mig0", airtl_rstn = "i_rst_mig0_n" *)
  output logic         m_axi_mig0_awlock,
  (* airtl_clk = "i_clk_mig0", airtl_rstn = "i_rst_mig0_n" *)
  output logic [3:0]   m_axi_mig0_awcache,
  (* airtl_clk = "i_clk_mig0", airtl_rstn = "i_rst_mig0_n" *)
  output logic [2:0]   m_axi_mig0_awprot,
  (* airtl_clk = "i_clk_mig0", airtl_rstn = "i_rst_mig0_n" *)
  output logic [3:0]   m_axi_mig0_awqos,
  (* airtl_clk = "i_clk_mig0", airtl_rstn = "i_rst_mig0_n" *)
  output logic         m_axi_mig0_awvalid,
  (* airtl_clk = "i_clk_mig0", airtl_rstn = "i_rst_mig0_n" *)
  input  logic         m_axi_mig0_awready,
  (* airtl_clk = "i_clk_mig0", airtl_rstn = "i_rst_mig0_n" *)
  output logic [511:0] m_axi_mig0_wdata,
  (* airtl_clk = "i_clk_mig0", airtl_rstn = "i_rst_mig0_n" *)
  output logic [63:0]  m_axi_mig0_wstrb,
  (* airtl_clk = "i_clk_mig0", airtl_rstn = "i_rst_mig0_n" *)
  output logic         m_axi_mig0_wlast,
  (* airtl_clk = "i_clk_mig0", airtl_rstn = "i_rst_mig0_n" *)
  output logic         m_axi_mig0_wvalid,
  (* airtl_clk = "i_clk_mig0", airtl_rstn = "i_rst_mig0_n" *)
  input  logic         m_axi_mig0_wready,
  (* airtl_clk = "i_clk_mig0", airtl_rstn = "i_rst_mig0_n" *)
  input  logic [3:0]   m_axi_mig0_bid,
  (* airtl_clk = "i_clk_mig0", airtl_rstn = "i_rst_mig0_n" *)
  input  logic [1:0]   m_axi_mig0_bresp,
  (* airtl_clk = "i_clk_mig0", airtl_rstn = "i_rst_mig0_n" *)
  input  logic         m_axi_mig0_bvalid,
  (* airtl_clk = "i_clk_mig0", airtl_rstn = "i_rst_mig0_n" *)
  output logic         m_axi_mig0_bready,
  (* airtl_clk = "i_clk_mig0", airtl_rstn = "i_rst_mig0_n" *)
  output logic [3:0]   m_axi_mig0_arid,
  (* airtl_clk = "i_clk_mig0", airtl_rstn = "i_rst_mig0_n" *)
  output logic [33:0]  m_axi_mig0_araddr,
  (* airtl_clk = "i_clk_mig0", airtl_rstn = "i_rst_mig0_n" *)
  output logic [7:0]   m_axi_mig0_arlen,
  (* airtl_clk = "i_clk_mig0", airtl_rstn = "i_rst_mig0_n" *)
  output logic [2:0]   m_axi_mig0_arsize,
  (* airtl_clk = "i_clk_mig0", airtl_rstn = "i_rst_mig0_n" *)
  output logic [1:0]   m_axi_mig0_arburst,
  (* airtl_clk = "i_clk_mig0", airtl_rstn = "i_rst_mig0_n" *)
  output logic         m_axi_mig0_arlock,
  (* airtl_clk = "i_clk_mig0", airtl_rstn = "i_rst_mig0_n" *)
  output logic [3:0]   m_axi_mig0_arcache,
  (* airtl_clk = "i_clk_mig0", airtl_rstn = "i_rst_mig0_n" *)
  output logic [2:0]   m_axi_mig0_arprot,
  (* airtl_clk = "i_clk_mig0", airtl_rstn = "i_rst_mig0_n" *)
  output logic [3:0]   m_axi_mig0_arqos,
  (* airtl_clk = "i_clk_mig0", airtl_rstn = "i_rst_mig0_n" *)
  output logic         m_axi_mig0_arvalid,
  (* airtl_clk = "i_clk_mig0", airtl_rstn = "i_rst_mig0_n" *)
  input  logic         m_axi_mig0_arready,
  (* airtl_clk = "i_clk_mig0", airtl_rstn = "i_rst_mig0_n" *)
  input  logic [3:0]   m_axi_mig0_rid,
  (* airtl_clk = "i_clk_mig0", airtl_rstn = "i_rst_mig0_n" *)
  input  logic [511:0] m_axi_mig0_rdata,
  (* airtl_clk = "i_clk_mig0", airtl_rstn = "i_rst_mig0_n" *)
  input  logic [1:0]   m_axi_mig0_rresp,
  (* airtl_clk = "i_clk_mig0", airtl_rstn = "i_rst_mig0_n" *)
  input  logic         m_axi_mig0_rlast,
  (* airtl_clk = "i_clk_mig0", airtl_rstn = "i_rst_mig0_n" *)
  input  logic         m_axi_mig0_rvalid,
  (* airtl_clk = "i_clk_mig0", airtl_rstn = "i_rst_mig0_n" *)
  output logic         m_axi_mig0_rready,

  // PL DDR4 MIG1 AXI4 master interface (34b addr, 512b data, 4b ID, clk_mig1).
  (* airtl_clk = "i_clk_mig1", airtl_rstn = "i_rst_mig1_n" *)
  output logic [3:0]   m_axi_mig1_awid,
  (* airtl_clk = "i_clk_mig1", airtl_rstn = "i_rst_mig1_n" *)
  output logic [33:0]  m_axi_mig1_awaddr,
  (* airtl_clk = "i_clk_mig1", airtl_rstn = "i_rst_mig1_n" *)
  output logic [7:0]   m_axi_mig1_awlen,
  (* airtl_clk = "i_clk_mig1", airtl_rstn = "i_rst_mig1_n" *)
  output logic [2:0]   m_axi_mig1_awsize,
  (* airtl_clk = "i_clk_mig1", airtl_rstn = "i_rst_mig1_n" *)
  output logic [1:0]   m_axi_mig1_awburst,
  (* airtl_clk = "i_clk_mig1", airtl_rstn = "i_rst_mig1_n" *)
  output logic         m_axi_mig1_awlock,
  (* airtl_clk = "i_clk_mig1", airtl_rstn = "i_rst_mig1_n" *)
  output logic [3:0]   m_axi_mig1_awcache,
  (* airtl_clk = "i_clk_mig1", airtl_rstn = "i_rst_mig1_n" *)
  output logic [2:0]   m_axi_mig1_awprot,
  (* airtl_clk = "i_clk_mig1", airtl_rstn = "i_rst_mig1_n" *)
  output logic [3:0]   m_axi_mig1_awqos,
  (* airtl_clk = "i_clk_mig1", airtl_rstn = "i_rst_mig1_n" *)
  output logic         m_axi_mig1_awvalid,
  (* airtl_clk = "i_clk_mig1", airtl_rstn = "i_rst_mig1_n" *)
  input  logic         m_axi_mig1_awready,
  (* airtl_clk = "i_clk_mig1", airtl_rstn = "i_rst_mig1_n" *)
  output logic [511:0] m_axi_mig1_wdata,
  (* airtl_clk = "i_clk_mig1", airtl_rstn = "i_rst_mig1_n" *)
  output logic [63:0]  m_axi_mig1_wstrb,
  (* airtl_clk = "i_clk_mig1", airtl_rstn = "i_rst_mig1_n" *)
  output logic         m_axi_mig1_wlast,
  (* airtl_clk = "i_clk_mig1", airtl_rstn = "i_rst_mig1_n" *)
  output logic         m_axi_mig1_wvalid,
  (* airtl_clk = "i_clk_mig1", airtl_rstn = "i_rst_mig1_n" *)
  input  logic         m_axi_mig1_wready,
  (* airtl_clk = "i_clk_mig1", airtl_rstn = "i_rst_mig1_n" *)
  input  logic [3:0]   m_axi_mig1_bid,
  (* airtl_clk = "i_clk_mig1", airtl_rstn = "i_rst_mig1_n" *)
  input  logic [1:0]   m_axi_mig1_bresp,
  (* airtl_clk = "i_clk_mig1", airtl_rstn = "i_rst_mig1_n" *)
  input  logic         m_axi_mig1_bvalid,
  (* airtl_clk = "i_clk_mig1", airtl_rstn = "i_rst_mig1_n" *)
  output logic         m_axi_mig1_bready,
  (* airtl_clk = "i_clk_mig1", airtl_rstn = "i_rst_mig1_n" *)
  output logic [3:0]   m_axi_mig1_arid,
  (* airtl_clk = "i_clk_mig1", airtl_rstn = "i_rst_mig1_n" *)
  output logic [33:0]  m_axi_mig1_araddr,
  (* airtl_clk = "i_clk_mig1", airtl_rstn = "i_rst_mig1_n" *)
  output logic [7:0]   m_axi_mig1_arlen,
  (* airtl_clk = "i_clk_mig1", airtl_rstn = "i_rst_mig1_n" *)
  output logic [2:0]   m_axi_mig1_arsize,
  (* airtl_clk = "i_clk_mig1", airtl_rstn = "i_rst_mig1_n" *)
  output logic [1:0]   m_axi_mig1_arburst,
  (* airtl_clk = "i_clk_mig1", airtl_rstn = "i_rst_mig1_n" *)
  output logic         m_axi_mig1_arlock,
  (* airtl_clk = "i_clk_mig1", airtl_rstn = "i_rst_mig1_n" *)
  output logic [3:0]   m_axi_mig1_arcache,
  (* airtl_clk = "i_clk_mig1", airtl_rstn = "i_rst_mig1_n" *)
  output logic [2:0]   m_axi_mig1_arprot,
  (* airtl_clk = "i_clk_mig1", airtl_rstn = "i_rst_mig1_n" *)
  output logic [3:0]   m_axi_mig1_arqos,
  (* airtl_clk = "i_clk_mig1", airtl_rstn = "i_rst_mig1_n" *)
  output logic         m_axi_mig1_arvalid,
  (* airtl_clk = "i_clk_mig1", airtl_rstn = "i_rst_mig1_n" *)
  input  logic         m_axi_mig1_arready,
  (* airtl_clk = "i_clk_mig1", airtl_rstn = "i_rst_mig1_n" *)
  input  logic [3:0]   m_axi_mig1_rid,
  (* airtl_clk = "i_clk_mig1", airtl_rstn = "i_rst_mig1_n" *)
  input  logic [511:0] m_axi_mig1_rdata,
  (* airtl_clk = "i_clk_mig1", airtl_rstn = "i_rst_mig1_n" *)
  input  logic [1:0]   m_axi_mig1_rresp,
  (* airtl_clk = "i_clk_mig1", airtl_rstn = "i_rst_mig1_n" *)
  input  logic         m_axi_mig1_rlast,
  (* airtl_clk = "i_clk_mig1", airtl_rstn = "i_rst_mig1_n" *)
  input  logic         m_axi_mig1_rvalid,
  (* airtl_clk = "i_clk_mig1", airtl_rstn = "i_rst_mig1_n" *)
  output logic         m_axi_mig1_rready,

  // PS S_AXI_HP0_FPD AXI4 master interface (full-duplex R/W, 40b addr, 128b data, 6b ID, clk_hp).
  (* airtl_clk = "i_clk_hp", airtl_rstn = "i_rst_hp_n" *)
  output logic [5:0]   m_axi_hp0_awid,
  (* airtl_clk = "i_clk_hp", airtl_rstn = "i_rst_hp_n" *)
  output logic [39:0]  m_axi_hp0_awaddr,
  (* airtl_clk = "i_clk_hp", airtl_rstn = "i_rst_hp_n" *)
  output logic [7:0]   m_axi_hp0_awlen,
  (* airtl_clk = "i_clk_hp", airtl_rstn = "i_rst_hp_n" *)
  output logic [2:0]   m_axi_hp0_awsize,
  (* airtl_clk = "i_clk_hp", airtl_rstn = "i_rst_hp_n" *)
  output logic [1:0]   m_axi_hp0_awburst,
  (* airtl_clk = "i_clk_hp", airtl_rstn = "i_rst_hp_n" *)
  output logic         m_axi_hp0_awlock,
  (* airtl_clk = "i_clk_hp", airtl_rstn = "i_rst_hp_n" *)
  output logic [3:0]   m_axi_hp0_awcache,
  (* airtl_clk = "i_clk_hp", airtl_rstn = "i_rst_hp_n" *)
  output logic [2:0]   m_axi_hp0_awprot,
  (* airtl_clk = "i_clk_hp", airtl_rstn = "i_rst_hp_n" *)
  output logic [3:0]   m_axi_hp0_awqos,
  (* airtl_clk = "i_clk_hp", airtl_rstn = "i_rst_hp_n" *)
  output logic         m_axi_hp0_awvalid,
  (* airtl_clk = "i_clk_hp", airtl_rstn = "i_rst_hp_n" *)
  input  logic         m_axi_hp0_awready,
  (* airtl_clk = "i_clk_hp", airtl_rstn = "i_rst_hp_n" *)
  output logic [127:0] m_axi_hp0_wdata,
  (* airtl_clk = "i_clk_hp", airtl_rstn = "i_rst_hp_n" *)
  output logic [15:0]  m_axi_hp0_wstrb,
  (* airtl_clk = "i_clk_hp", airtl_rstn = "i_rst_hp_n" *)
  output logic         m_axi_hp0_wlast,
  (* airtl_clk = "i_clk_hp", airtl_rstn = "i_rst_hp_n" *)
  output logic         m_axi_hp0_wvalid,
  (* airtl_clk = "i_clk_hp", airtl_rstn = "i_rst_hp_n" *)
  input  logic         m_axi_hp0_wready,
  (* airtl_clk = "i_clk_hp", airtl_rstn = "i_rst_hp_n" *)
  input  logic [5:0]   m_axi_hp0_bid,
  (* airtl_clk = "i_clk_hp", airtl_rstn = "i_rst_hp_n" *)
  input  logic [1:0]   m_axi_hp0_bresp,
  (* airtl_clk = "i_clk_hp", airtl_rstn = "i_rst_hp_n" *)
  input  logic         m_axi_hp0_bvalid,
  (* airtl_clk = "i_clk_hp", airtl_rstn = "i_rst_hp_n" *)
  output logic         m_axi_hp0_bready,
  (* airtl_clk = "i_clk_hp", airtl_rstn = "i_rst_hp_n" *)
  output logic [5:0]   m_axi_hp0_arid,
  (* airtl_clk = "i_clk_hp", airtl_rstn = "i_rst_hp_n" *)
  output logic [39:0]  m_axi_hp0_araddr,
  (* airtl_clk = "i_clk_hp", airtl_rstn = "i_rst_hp_n" *)
  output logic [7:0]   m_axi_hp0_arlen,
  (* airtl_clk = "i_clk_hp", airtl_rstn = "i_rst_hp_n" *)
  output logic [2:0]   m_axi_hp0_arsize,
  (* airtl_clk = "i_clk_hp", airtl_rstn = "i_rst_hp_n" *)
  output logic [1:0]   m_axi_hp0_arburst,
  (* airtl_clk = "i_clk_hp", airtl_rstn = "i_rst_hp_n" *)
  output logic         m_axi_hp0_arlock,
  (* airtl_clk = "i_clk_hp", airtl_rstn = "i_rst_hp_n" *)
  output logic [3:0]   m_axi_hp0_arcache,
  (* airtl_clk = "i_clk_hp", airtl_rstn = "i_rst_hp_n" *)
  output logic [2:0]   m_axi_hp0_arprot,
  (* airtl_clk = "i_clk_hp", airtl_rstn = "i_rst_hp_n" *)
  output logic [3:0]   m_axi_hp0_arqos,
  (* airtl_clk = "i_clk_hp", airtl_rstn = "i_rst_hp_n" *)
  output logic         m_axi_hp0_arvalid,
  (* airtl_clk = "i_clk_hp", airtl_rstn = "i_rst_hp_n" *)
  input  logic         m_axi_hp0_arready,
  (* airtl_clk = "i_clk_hp", airtl_rstn = "i_rst_hp_n" *)
  input  logic [5:0]   m_axi_hp0_rid,
  (* airtl_clk = "i_clk_hp", airtl_rstn = "i_rst_hp_n" *)
  input  logic [127:0] m_axi_hp0_rdata,
  (* airtl_clk = "i_clk_hp", airtl_rstn = "i_rst_hp_n" *)
  input  logic [1:0]   m_axi_hp0_rresp,
  (* airtl_clk = "i_clk_hp", airtl_rstn = "i_rst_hp_n" *)
  input  logic         m_axi_hp0_rlast,
  (* airtl_clk = "i_clk_hp", airtl_rstn = "i_rst_hp_n" *)
  input  logic         m_axi_hp0_rvalid,
  (* airtl_clk = "i_clk_hp", airtl_rstn = "i_rst_hp_n" *)
  output logic         m_axi_hp0_rready,

  // PS S_AXI_HP1_FPD AXI4 master interface (40b addr, 128b data, 6b ID, clk_hp).
  (* airtl_clk = "i_clk_hp", airtl_rstn = "i_rst_hp_n" *)
  output logic [5:0]   m_axi_hp1_awid,
  (* airtl_clk = "i_clk_hp", airtl_rstn = "i_rst_hp_n" *)
  output logic [39:0]  m_axi_hp1_awaddr,
  (* airtl_clk = "i_clk_hp", airtl_rstn = "i_rst_hp_n" *)
  output logic [7:0]   m_axi_hp1_awlen,
  (* airtl_clk = "i_clk_hp", airtl_rstn = "i_rst_hp_n" *)
  output logic [2:0]   m_axi_hp1_awsize,
  (* airtl_clk = "i_clk_hp", airtl_rstn = "i_rst_hp_n" *)
  output logic [1:0]   m_axi_hp1_awburst,
  (* airtl_clk = "i_clk_hp", airtl_rstn = "i_rst_hp_n" *)
  output logic         m_axi_hp1_awlock,
  (* airtl_clk = "i_clk_hp", airtl_rstn = "i_rst_hp_n" *)
  output logic [3:0]   m_axi_hp1_awcache,
  (* airtl_clk = "i_clk_hp", airtl_rstn = "i_rst_hp_n" *)
  output logic [2:0]   m_axi_hp1_awprot,
  (* airtl_clk = "i_clk_hp", airtl_rstn = "i_rst_hp_n" *)
  output logic [3:0]   m_axi_hp1_awqos,
  (* airtl_clk = "i_clk_hp", airtl_rstn = "i_rst_hp_n" *)
  output logic         m_axi_hp1_awvalid,
  (* airtl_clk = "i_clk_hp", airtl_rstn = "i_rst_hp_n" *)
  input  logic         m_axi_hp1_awready,
  (* airtl_clk = "i_clk_hp", airtl_rstn = "i_rst_hp_n" *)
  output logic [127:0] m_axi_hp1_wdata,
  (* airtl_clk = "i_clk_hp", airtl_rstn = "i_rst_hp_n" *)
  output logic [15:0]  m_axi_hp1_wstrb,
  (* airtl_clk = "i_clk_hp", airtl_rstn = "i_rst_hp_n" *)
  output logic         m_axi_hp1_wlast,
  (* airtl_clk = "i_clk_hp", airtl_rstn = "i_rst_hp_n" *)
  output logic         m_axi_hp1_wvalid,
  (* airtl_clk = "i_clk_hp", airtl_rstn = "i_rst_hp_n" *)
  input  logic         m_axi_hp1_wready,
  (* airtl_clk = "i_clk_hp", airtl_rstn = "i_rst_hp_n" *)
  input  logic [5:0]   m_axi_hp1_bid,
  (* airtl_clk = "i_clk_hp", airtl_rstn = "i_rst_hp_n" *)
  input  logic [1:0]   m_axi_hp1_bresp,
  (* airtl_clk = "i_clk_hp", airtl_rstn = "i_rst_hp_n" *)
  input  logic         m_axi_hp1_bvalid,
  (* airtl_clk = "i_clk_hp", airtl_rstn = "i_rst_hp_n" *)
  output logic         m_axi_hp1_bready,
  (* airtl_clk = "i_clk_hp", airtl_rstn = "i_rst_hp_n" *)
  output logic [5:0]   m_axi_hp1_arid,
  (* airtl_clk = "i_clk_hp", airtl_rstn = "i_rst_hp_n" *)
  output logic [39:0]  m_axi_hp1_araddr,
  (* airtl_clk = "i_clk_hp", airtl_rstn = "i_rst_hp_n" *)
  output logic [7:0]   m_axi_hp1_arlen,
  (* airtl_clk = "i_clk_hp", airtl_rstn = "i_rst_hp_n" *)
  output logic [2:0]   m_axi_hp1_arsize,
  (* airtl_clk = "i_clk_hp", airtl_rstn = "i_rst_hp_n" *)
  output logic [1:0]   m_axi_hp1_arburst,
  (* airtl_clk = "i_clk_hp", airtl_rstn = "i_rst_hp_n" *)
  output logic         m_axi_hp1_arlock,
  (* airtl_clk = "i_clk_hp", airtl_rstn = "i_rst_hp_n" *)
  output logic [3:0]   m_axi_hp1_arcache,
  (* airtl_clk = "i_clk_hp", airtl_rstn = "i_rst_hp_n" *)
  output logic [2:0]   m_axi_hp1_arprot,
  (* airtl_clk = "i_clk_hp", airtl_rstn = "i_rst_hp_n" *)
  output logic [3:0]   m_axi_hp1_arqos,
  (* airtl_clk = "i_clk_hp", airtl_rstn = "i_rst_hp_n" *)
  output logic         m_axi_hp1_arvalid,
  (* airtl_clk = "i_clk_hp", airtl_rstn = "i_rst_hp_n" *)
  input  logic         m_axi_hp1_arready,
  (* airtl_clk = "i_clk_hp", airtl_rstn = "i_rst_hp_n" *)
  input  logic [5:0]   m_axi_hp1_rid,
  (* airtl_clk = "i_clk_hp", airtl_rstn = "i_rst_hp_n" *)
  input  logic [127:0] m_axi_hp1_rdata,
  (* airtl_clk = "i_clk_hp", airtl_rstn = "i_rst_hp_n" *)
  input  logic [1:0]   m_axi_hp1_rresp,
  (* airtl_clk = "i_clk_hp", airtl_rstn = "i_rst_hp_n" *)
  input  logic         m_axi_hp1_rlast,
  (* airtl_clk = "i_clk_hp", airtl_rstn = "i_rst_hp_n" *)
  input  logic         m_axi_hp1_rvalid,
  (* airtl_clk = "i_clk_hp", airtl_rstn = "i_rst_hp_n" *)
  output logic         m_axi_hp1_rready,

  // PS S_AXI_HP2_FPD AXI4 master interface (40b addr, 128b data, 6b ID, clk_hp).
  (* airtl_clk = "i_clk_hp", airtl_rstn = "i_rst_hp_n" *)
  output logic [5:0]   m_axi_hp2_awid,
  (* airtl_clk = "i_clk_hp", airtl_rstn = "i_rst_hp_n" *)
  output logic [39:0]  m_axi_hp2_awaddr,
  (* airtl_clk = "i_clk_hp", airtl_rstn = "i_rst_hp_n" *)
  output logic [7:0]   m_axi_hp2_awlen,
  (* airtl_clk = "i_clk_hp", airtl_rstn = "i_rst_hp_n" *)
  output logic [2:0]   m_axi_hp2_awsize,
  (* airtl_clk = "i_clk_hp", airtl_rstn = "i_rst_hp_n" *)
  output logic [1:0]   m_axi_hp2_awburst,
  (* airtl_clk = "i_clk_hp", airtl_rstn = "i_rst_hp_n" *)
  output logic         m_axi_hp2_awlock,
  (* airtl_clk = "i_clk_hp", airtl_rstn = "i_rst_hp_n" *)
  output logic [3:0]   m_axi_hp2_awcache,
  (* airtl_clk = "i_clk_hp", airtl_rstn = "i_rst_hp_n" *)
  output logic [2:0]   m_axi_hp2_awprot,
  (* airtl_clk = "i_clk_hp", airtl_rstn = "i_rst_hp_n" *)
  output logic [3:0]   m_axi_hp2_awqos,
  (* airtl_clk = "i_clk_hp", airtl_rstn = "i_rst_hp_n" *)
  output logic         m_axi_hp2_awvalid,
  (* airtl_clk = "i_clk_hp", airtl_rstn = "i_rst_hp_n" *)
  input  logic         m_axi_hp2_awready,
  (* airtl_clk = "i_clk_hp", airtl_rstn = "i_rst_hp_n" *)
  output logic [127:0] m_axi_hp2_wdata,
  (* airtl_clk = "i_clk_hp", airtl_rstn = "i_rst_hp_n" *)
  output logic [15:0]  m_axi_hp2_wstrb,
  (* airtl_clk = "i_clk_hp", airtl_rstn = "i_rst_hp_n" *)
  output logic         m_axi_hp2_wlast,
  (* airtl_clk = "i_clk_hp", airtl_rstn = "i_rst_hp_n" *)
  output logic         m_axi_hp2_wvalid,
  (* airtl_clk = "i_clk_hp", airtl_rstn = "i_rst_hp_n" *)
  input  logic         m_axi_hp2_wready,
  (* airtl_clk = "i_clk_hp", airtl_rstn = "i_rst_hp_n" *)
  input  logic [5:0]   m_axi_hp2_bid,
  (* airtl_clk = "i_clk_hp", airtl_rstn = "i_rst_hp_n" *)
  input  logic [1:0]   m_axi_hp2_bresp,
  (* airtl_clk = "i_clk_hp", airtl_rstn = "i_rst_hp_n" *)
  input  logic         m_axi_hp2_bvalid,
  (* airtl_clk = "i_clk_hp", airtl_rstn = "i_rst_hp_n" *)
  output logic         m_axi_hp2_bready,
  (* airtl_clk = "i_clk_hp", airtl_rstn = "i_rst_hp_n" *)
  output logic [5:0]   m_axi_hp2_arid,
  (* airtl_clk = "i_clk_hp", airtl_rstn = "i_rst_hp_n" *)
  output logic [39:0]  m_axi_hp2_araddr,
  (* airtl_clk = "i_clk_hp", airtl_rstn = "i_rst_hp_n" *)
  output logic [7:0]   m_axi_hp2_arlen,
  (* airtl_clk = "i_clk_hp", airtl_rstn = "i_rst_hp_n" *)
  output logic [2:0]   m_axi_hp2_arsize,
  (* airtl_clk = "i_clk_hp", airtl_rstn = "i_rst_hp_n" *)
  output logic [1:0]   m_axi_hp2_arburst,
  (* airtl_clk = "i_clk_hp", airtl_rstn = "i_rst_hp_n" *)
  output logic         m_axi_hp2_arlock,
  (* airtl_clk = "i_clk_hp", airtl_rstn = "i_rst_hp_n" *)
  output logic [3:0]   m_axi_hp2_arcache,
  (* airtl_clk = "i_clk_hp", airtl_rstn = "i_rst_hp_n" *)
  output logic [2:0]   m_axi_hp2_arprot,
  (* airtl_clk = "i_clk_hp", airtl_rstn = "i_rst_hp_n" *)
  output logic [3:0]   m_axi_hp2_arqos,
  (* airtl_clk = "i_clk_hp", airtl_rstn = "i_rst_hp_n" *)
  output logic         m_axi_hp2_arvalid,
  (* airtl_clk = "i_clk_hp", airtl_rstn = "i_rst_hp_n" *)
  input  logic         m_axi_hp2_arready,
  (* airtl_clk = "i_clk_hp", airtl_rstn = "i_rst_hp_n" *)
  input  logic [5:0]   m_axi_hp2_rid,
  (* airtl_clk = "i_clk_hp", airtl_rstn = "i_rst_hp_n" *)
  input  logic [127:0] m_axi_hp2_rdata,
  (* airtl_clk = "i_clk_hp", airtl_rstn = "i_rst_hp_n" *)
  input  logic [1:0]   m_axi_hp2_rresp,
  (* airtl_clk = "i_clk_hp", airtl_rstn = "i_rst_hp_n" *)
  input  logic         m_axi_hp2_rlast,
  (* airtl_clk = "i_clk_hp", airtl_rstn = "i_rst_hp_n" *)
  input  logic         m_axi_hp2_rvalid,
  (* airtl_clk = "i_clk_hp", airtl_rstn = "i_rst_hp_n" *)
  output logic         m_axi_hp2_rready,

  // PS S_AXI_HP3_FPD AXI4 master interface (40b addr, 128b data, 6b ID, clk_hp).
  (* airtl_clk = "i_clk_hp", airtl_rstn = "i_rst_hp_n" *)
  output logic [5:0]   m_axi_hp3_awid,
  (* airtl_clk = "i_clk_hp", airtl_rstn = "i_rst_hp_n" *)
  output logic [39:0]  m_axi_hp3_awaddr,
  (* airtl_clk = "i_clk_hp", airtl_rstn = "i_rst_hp_n" *)
  output logic [7:0]   m_axi_hp3_awlen,
  (* airtl_clk = "i_clk_hp", airtl_rstn = "i_rst_hp_n" *)
  output logic [2:0]   m_axi_hp3_awsize,
  (* airtl_clk = "i_clk_hp", airtl_rstn = "i_rst_hp_n" *)
  output logic [1:0]   m_axi_hp3_awburst,
  (* airtl_clk = "i_clk_hp", airtl_rstn = "i_rst_hp_n" *)
  output logic         m_axi_hp3_awlock,
  (* airtl_clk = "i_clk_hp", airtl_rstn = "i_rst_hp_n" *)
  output logic [3:0]   m_axi_hp3_awcache,
  (* airtl_clk = "i_clk_hp", airtl_rstn = "i_rst_hp_n" *)
  output logic [2:0]   m_axi_hp3_awprot,
  (* airtl_clk = "i_clk_hp", airtl_rstn = "i_rst_hp_n" *)
  output logic [3:0]   m_axi_hp3_awqos,
  (* airtl_clk = "i_clk_hp", airtl_rstn = "i_rst_hp_n" *)
  output logic         m_axi_hp3_awvalid,
  (* airtl_clk = "i_clk_hp", airtl_rstn = "i_rst_hp_n" *)
  input  logic         m_axi_hp3_awready,
  (* airtl_clk = "i_clk_hp", airtl_rstn = "i_rst_hp_n" *)
  output logic [127:0] m_axi_hp3_wdata,
  (* airtl_clk = "i_clk_hp", airtl_rstn = "i_rst_hp_n" *)
  output logic [15:0]  m_axi_hp3_wstrb,
  (* airtl_clk = "i_clk_hp", airtl_rstn = "i_rst_hp_n" *)
  output logic         m_axi_hp3_wlast,
  (* airtl_clk = "i_clk_hp", airtl_rstn = "i_rst_hp_n" *)
  output logic         m_axi_hp3_wvalid,
  (* airtl_clk = "i_clk_hp", airtl_rstn = "i_rst_hp_n" *)
  input  logic         m_axi_hp3_wready,
  (* airtl_clk = "i_clk_hp", airtl_rstn = "i_rst_hp_n" *)
  input  logic [5:0]   m_axi_hp3_bid,
  (* airtl_clk = "i_clk_hp", airtl_rstn = "i_rst_hp_n" *)
  input  logic [1:0]   m_axi_hp3_bresp,
  (* airtl_clk = "i_clk_hp", airtl_rstn = "i_rst_hp_n" *)
  input  logic         m_axi_hp3_bvalid,
  (* airtl_clk = "i_clk_hp", airtl_rstn = "i_rst_hp_n" *)
  output logic         m_axi_hp3_bready,
  (* airtl_clk = "i_clk_hp", airtl_rstn = "i_rst_hp_n" *)
  output logic [5:0]   m_axi_hp3_arid,
  (* airtl_clk = "i_clk_hp", airtl_rstn = "i_rst_hp_n" *)
  output logic [39:0]  m_axi_hp3_araddr,
  (* airtl_clk = "i_clk_hp", airtl_rstn = "i_rst_hp_n" *)
  output logic [7:0]   m_axi_hp3_arlen,
  (* airtl_clk = "i_clk_hp", airtl_rstn = "i_rst_hp_n" *)
  output logic [2:0]   m_axi_hp3_arsize,
  (* airtl_clk = "i_clk_hp", airtl_rstn = "i_rst_hp_n" *)
  output logic [1:0]   m_axi_hp3_arburst,
  (* airtl_clk = "i_clk_hp", airtl_rstn = "i_rst_hp_n" *)
  output logic         m_axi_hp3_arlock,
  (* airtl_clk = "i_clk_hp", airtl_rstn = "i_rst_hp_n" *)
  output logic [3:0]   m_axi_hp3_arcache,
  (* airtl_clk = "i_clk_hp", airtl_rstn = "i_rst_hp_n" *)
  output logic [2:0]   m_axi_hp3_arprot,
  (* airtl_clk = "i_clk_hp", airtl_rstn = "i_rst_hp_n" *)
  output logic [3:0]   m_axi_hp3_arqos,
  (* airtl_clk = "i_clk_hp", airtl_rstn = "i_rst_hp_n" *)
  output logic         m_axi_hp3_arvalid,
  (* airtl_clk = "i_clk_hp", airtl_rstn = "i_rst_hp_n" *)
  input  logic         m_axi_hp3_arready,
  (* airtl_clk = "i_clk_hp", airtl_rstn = "i_rst_hp_n" *)
  input  logic [5:0]   m_axi_hp3_rid,
  (* airtl_clk = "i_clk_hp", airtl_rstn = "i_rst_hp_n" *)
  input  logic [127:0] m_axi_hp3_rdata,
  (* airtl_clk = "i_clk_hp", airtl_rstn = "i_rst_hp_n" *)
  input  logic [1:0]   m_axi_hp3_rresp,
  (* airtl_clk = "i_clk_hp", airtl_rstn = "i_rst_hp_n" *)
  input  logic         m_axi_hp3_rlast,
  (* airtl_clk = "i_clk_hp", airtl_rstn = "i_rst_hp_n" *)
  input  logic         m_axi_hp3_rvalid,
  (* airtl_clk = "i_clk_hp", airtl_rstn = "i_rst_hp_n" *)
  output logic         m_axi_hp3_rready
);
  // Equal-depth reset tree outputs across clk_hp, clk_mig0, and clk_mig1.
  logic rst_hub_root_n;
  logic rst_ch2_root_n;
  logic rst_ps_hp_n;
  logic rst_ch2_fifo_n;
  logic rst_cdc0_hp_n;
  logic rst_cdc1_hp_n;

  logic rst_tile0_root_n;
  logic rst_mig0_mem_n;
  logic rst_cdc0_mig_n;

  logic rst_tile1_root_n;
  logic rst_mig1_mem_n;
  logic rst_cdc1_mig_n;

  logic        hub_sw_soft_rst;
  logic [39:0] hub_ch2_base;

  // VecHub <-> CH0/CH1 CDC and CH2 Sync-FIFO streams (clk_hp domain).
  logic         m_hub_axis_cmd0_tvalid;
  logic         m_hub_axis_cmd0_tready;
  logic [127:0] m_hub_axis_cmd0_tdata;
  logic         m_hub_axis_cmd0_tlast;
  logic         m_cdc0_axis_evt_tvalid;
  logic         m_cdc0_axis_evt_tready;
  logic [63:0]  m_cdc0_axis_evt_tdata;
  logic         m_cdc0_axis_evt_tlast;
  logic         m_hub_axis_act0_tvalid;
  logic         m_hub_axis_act0_tready;
  logic [127:0] m_hub_axis_act0_tdata;
  logic [3:0]   m_hub_axis_act0_tuser;
  logic         m_hub_axis_act0_tlast;
  logic         m_cdc0_axis_res_tvalid;
  logic         m_cdc0_axis_res_tready;
  logic [127:0] m_cdc0_axis_res_tdata;
  logic [3:0]   m_cdc0_axis_res_tuser;
  logic         m_cdc0_axis_res_tlast;

  logic         m_hub_axis_cmd1_tvalid;
  logic         m_hub_axis_cmd1_tready;
  logic [127:0] m_hub_axis_cmd1_tdata;
  logic         m_hub_axis_cmd1_tlast;
  logic         m_cdc1_axis_evt_tvalid;
  logic         m_cdc1_axis_evt_tready;
  logic [63:0]  m_cdc1_axis_evt_tdata;
  logic         m_cdc1_axis_evt_tlast;
  logic         m_hub_axis_act1_tvalid;
  logic         m_hub_axis_act1_tready;
  logic [127:0] m_hub_axis_act1_tdata;
  logic [3:0]   m_hub_axis_act1_tuser;
  logic         m_hub_axis_act1_tlast;
  logic         m_cdc1_axis_res_tvalid;
  logic         m_cdc1_axis_res_tready;
  logic [127:0] m_cdc1_axis_res_tdata;
  logic [3:0]   m_cdc1_axis_res_tuser;
  logic         m_cdc1_axis_res_tlast;

  logic         m_hub_axis_cmd2_tvalid;
  logic         m_hub_axis_cmd2_tready;
  logic [127:0] m_hub_axis_cmd2_tdata;
  logic         m_hub_axis_cmd2_tlast;
  logic         m_tile2_axis_evt_tvalid;
  logic         m_tile2_axis_evt_tready;
  logic [63:0]  m_tile2_axis_evt_tdata;
  logic         m_tile2_axis_evt_tlast;
  logic         m_hub_axis_act2_tvalid;
  logic         m_hub_axis_act2_tready;
  logic [127:0] m_hub_axis_act2_tdata;
  logic [3:0]   m_hub_axis_act2_tuser;
  logic         m_hub_axis_act2_tlast;
  logic         m_ch2f_axis_act_tvalid;
  logic         m_ch2f_axis_act_tready;
  logic [127:0] m_ch2f_axis_act_tdata;
  logic [3:0]   m_ch2f_axis_act_tuser;
  logic         m_ch2f_axis_act_tlast;
  logic         m_tile2_axis_res_tvalid;
  logic         m_tile2_axis_res_tready;
  logic [127:0] m_tile2_axis_res_tdata;
  logic [3:0]   m_tile2_axis_res_tuser;
  logic         m_tile2_axis_res_tlast;
  logic         m_ch2f_axis_res_tvalid;
  logic         m_ch2f_axis_res_tready;
  logic [127:0] m_ch2f_axis_res_tdata;
  logic [3:0]   m_ch2f_axis_res_tuser;
  logic         m_ch2f_axis_res_tlast;

  // CH0 CDC <-> Tile 0 streams (clk_mig0 domain).
  logic         m_cdc0_axis_cmd_tvalid;
  logic         m_cdc0_axis_cmd_tready;
  logic [127:0] m_cdc0_axis_cmd_tdata;
  logic         m_cdc0_axis_cmd_tlast;
  logic         m_tile0_axis_evt_tvalid;
  logic         m_tile0_axis_evt_tready;
  logic [63:0]  m_tile0_axis_evt_tdata;
  logic         m_tile0_axis_evt_tlast;
  logic         m_cdc0_axis_act_tvalid;
  logic         m_cdc0_axis_act_tready;
  logic [127:0] m_cdc0_axis_act_tdata;
  logic [3:0]   m_cdc0_axis_act_tuser;
  logic         m_cdc0_axis_act_tlast;
  logic         m_tile0_axis_res_tvalid;
  logic         m_tile0_axis_res_tready;
  logic [127:0] m_tile0_axis_res_tdata;
  logic [3:0]   m_tile0_axis_res_tuser;
  logic         m_tile0_axis_res_tlast;

  // CH1 CDC <-> Tile 1 streams (clk_mig1 domain).
  logic         m_cdc1_axis_cmd_tvalid;
  logic         m_cdc1_axis_cmd_tready;
  logic [127:0] m_cdc1_axis_cmd_tdata;
  logic         m_cdc1_axis_cmd_tlast;
  logic         m_tile1_axis_evt_tvalid;
  logic         m_tile1_axis_evt_tready;
  logic [63:0]  m_tile1_axis_evt_tdata;
  logic         m_tile1_axis_evt_tlast;
  logic         m_cdc1_axis_act_tvalid;
  logic         m_cdc1_axis_act_tready;
  logic [127:0] m_cdc1_axis_act_tdata;
  logic [3:0]   m_cdc1_axis_act_tuser;
  logic         m_cdc1_axis_act_tlast;
  logic         m_tile1_axis_res_tvalid;
  logic         m_tile1_axis_res_tready;
  logic [127:0] m_tile1_axis_res_tdata;
  logic [3:0]   m_tile1_axis_res_tuser;
  logic         m_tile1_axis_res_tlast;

  // Native memory interfaces for Tile 0 (MIG0), Tile 1 (MIG1), Tile 2 (PS HP), and VecHub.
  logic         tile0_rd_req_valid;
  logic         mig0_rd_req_ready;
  logic [95:0]  tile0_rd_req_pkt;
  logic         mig0_rd_ret_valid;
  logic         tile0_rd_ret_ready;
  logic [511:0] mig0_rd_ret_data;
  logic         mig0_rd_ret_last;
  logic         tile0_wr_valid;
  logic         mig0_wr_ready;
  logic [39:0]  tile0_wr_addr;
  logic [15:0]  tile0_wr_len;
  logic [511:0] tile0_wr_data;
  logic         tile0_wr_last;
  logic         tile0_wr_is_boot;
  logic [1:0]   mig0_wr_done_evt;

  logic         tile1_rd_req_valid;
  logic         mig1_rd_req_ready;
  logic [95:0]  tile1_rd_req_pkt;
  logic         mig1_rd_ret_valid;
  logic         tile1_rd_ret_ready;
  logic [511:0] mig1_rd_ret_data;
  logic         mig1_rd_ret_last;
  logic         tile1_wr_valid;
  logic         mig1_wr_ready;
  logic [39:0]  tile1_wr_addr;
  logic [15:0]  tile1_wr_len;
  logic [511:0] tile1_wr_data;
  logic         tile1_wr_last;
  logic         tile1_wr_is_boot;
  logic [1:0]   mig1_wr_done_evt;

  logic         tile2_rd_req_valid;
  logic         ps_ch2_rd_req_ready;
  logic [95:0]  tile2_rd_req_pkt;
  logic         ps_ch2_rd_ret_valid;
  logic         tile2_rd_ret_ready;
  logic [511:0] ps_ch2_rd_ret_data;
  logic         ps_ch2_rd_ret_last;
  logic         tile2_wr_valid;
  logic         ps_ch2_wr_ready;
  logic [39:0]  tile2_wr_addr;
  logic [15:0]  tile2_wr_len;
  logic [511:0] tile2_wr_data;
  logic         tile2_wr_last;
  logic         tile2_wr_is_kv;
  logic [1:0]   ps_ch2_wr_done_evt;

  logic         hub_ps_rd_req_valid;
  logic         ps_hub_rd_req_ready;
  logic [95:0]  hub_ps_rd_req_pkt;
  logic         ps_hub_rd_ret_valid;
  logic         hub_ps_rd_ret_ready;
  logic [255:0] ps_hub_rd_ret_data;
  logic         ps_hub_rd_ret_last;
  logic         m_hub_axis_ocm_tvalid;
  logic         m_hub_axis_ocm_tready;
  logic [127:0] m_hub_axis_ocm_tdata;
  logic         m_hub_axis_ocm_tlast;
  logic [1:0]   ps_hub_wr_done_evt;

  /* verilator lint_off UNUSEDSIGNAL */
  logic         tile0_wr_is_kv_unused;
  logic         tile1_wr_is_kv_unused;
  logic         tile2_wr_is_boot_unused;
  /* verilator lint_on UNUSEDSIGNAL */

  // Child 1: clk_hp equal-depth 2-stage reset tree.
  airtllm_hp_rst_tree u_hp_rst_tree (
    .i_clk_hp         (i_clk_hp),
    .i_rst_async_n    (i_rst_hp_n),
    .o_rst_hub_root_n (rst_hub_root_n),
    .o_rst_ch2_root_n (rst_ch2_root_n),
    .o_rst_ps_hp_n    (rst_ps_hp_n),
    .o_rst_ch2_fifo_n (rst_ch2_fifo_n),
    .o_rst_cdc0_hp_n  (rst_cdc0_hp_n),
    .o_rst_cdc1_hp_n  (rst_cdc1_hp_n)
  );

  // Child 2: clk_mig0 equal-depth 2-stage reset tree.
  airtllm_mig_rst_sync u_mig0_rst_sync (
    .i_clk_mig         (i_clk_mig0),
    .i_rst_async_n     (i_rst_mig0_n),
    .o_rst_tile_root_n (rst_tile0_root_n),
    .o_rst_mem_n       (rst_mig0_mem_n),
    .o_rst_cdc_n       (rst_cdc0_mig_n)
  );

  // Child 3: clk_mig1 equal-depth 2-stage reset tree.
  airtllm_mig_rst_sync u_mig1_rst_sync (
    .i_clk_mig         (i_clk_mig1),
    .i_rst_async_n     (i_rst_mig1_n),
    .o_rst_tile_root_n (rst_tile1_root_n),
    .o_rst_mem_n       (rst_mig1_mem_n),
    .o_rst_cdc_n       (rst_cdc1_mig_n)
  );

  // Child 4: VecHub (CSR, DescSeq, AllReduce/TopK-16, HubXbar, 40U+4B NormQuant, 16U MoE).
  airtllm_vec_hub u_vec_hub (
    .i_clk                  (i_clk_hp),
    .i_rst_n                (rst_hub_root_n),
    .o_irq                  (o_irq),
    .o_sw_soft_rst          (hub_sw_soft_rst),
    .o_ch2_base             (hub_ch2_base),
    .s_axi_ctrl_awaddr      (s_axi_ctrl_awaddr),
    .s_axi_ctrl_awprot      (s_axi_ctrl_awprot),
    .s_axi_ctrl_awvalid     (s_axi_ctrl_awvalid),
    .s_axi_ctrl_awready     (s_axi_ctrl_awready),
    .s_axi_ctrl_wdata       (s_axi_ctrl_wdata),
    .s_axi_ctrl_wstrb       (s_axi_ctrl_wstrb),
    .s_axi_ctrl_wvalid      (s_axi_ctrl_wvalid),
    .s_axi_ctrl_wready      (s_axi_ctrl_wready),
    .s_axi_ctrl_bresp       (s_axi_ctrl_bresp),
    .s_axi_ctrl_bvalid      (s_axi_ctrl_bvalid),
    .s_axi_ctrl_bready      (s_axi_ctrl_bready),
    .s_axi_ctrl_araddr      (s_axi_ctrl_araddr),
    .s_axi_ctrl_arprot      (s_axi_ctrl_arprot),
    .s_axi_ctrl_arvalid     (s_axi_ctrl_arvalid),
    .s_axi_ctrl_arready     (s_axi_ctrl_arready),
    .s_axi_ctrl_rdata       (s_axi_ctrl_rdata),
    .s_axi_ctrl_rresp       (s_axi_ctrl_rresp),
    .s_axi_ctrl_rvalid      (s_axi_ctrl_rvalid),
    .s_axi_ctrl_rready      (s_axi_ctrl_rready),
    .m_axis_cmd_ch0_tvalid  (m_hub_axis_cmd0_tvalid),
    .m_axis_cmd_ch0_tready  (m_hub_axis_cmd0_tready),
    .m_axis_cmd_ch0_tdata   (m_hub_axis_cmd0_tdata),
    .m_axis_cmd_ch0_tlast   (m_hub_axis_cmd0_tlast),
    .m_axis_cmd_ch1_tvalid  (m_hub_axis_cmd1_tvalid),
    .m_axis_cmd_ch1_tready  (m_hub_axis_cmd1_tready),
    .m_axis_cmd_ch1_tdata   (m_hub_axis_cmd1_tdata),
    .m_axis_cmd_ch1_tlast   (m_hub_axis_cmd1_tlast),
    .m_axis_cmd_ch2_tvalid  (m_hub_axis_cmd2_tvalid),
    .m_axis_cmd_ch2_tready  (m_hub_axis_cmd2_tready),
    .m_axis_cmd_ch2_tdata   (m_hub_axis_cmd2_tdata),
    .m_axis_cmd_ch2_tlast   (m_hub_axis_cmd2_tlast),
    .s_axis_evt_ch0_tvalid  (m_cdc0_axis_evt_tvalid),
    .s_axis_evt_ch0_tready  (m_cdc0_axis_evt_tready),
    .s_axis_evt_ch0_tdata   (m_cdc0_axis_evt_tdata),
    .s_axis_evt_ch0_tlast   (m_cdc0_axis_evt_tlast),
    .s_axis_evt_ch1_tvalid  (m_cdc1_axis_evt_tvalid),
    .s_axis_evt_ch1_tready  (m_cdc1_axis_evt_tready),
    .s_axis_evt_ch1_tdata   (m_cdc1_axis_evt_tdata),
    .s_axis_evt_ch1_tlast   (m_cdc1_axis_evt_tlast),
    .s_axis_evt_ch2_tvalid  (m_tile2_axis_evt_tvalid),
    .s_axis_evt_ch2_tready  (m_tile2_axis_evt_tready),
    .s_axis_evt_ch2_tdata   (m_tile2_axis_evt_tdata),
    .s_axis_evt_ch2_tlast   (m_tile2_axis_evt_tlast),
    .m_axis_act_ch0_tvalid  (m_hub_axis_act0_tvalid),
    .m_axis_act_ch0_tready  (m_hub_axis_act0_tready),
    .m_axis_act_ch0_tdata   (m_hub_axis_act0_tdata),
    .m_axis_act_ch0_tuser   (m_hub_axis_act0_tuser),
    .m_axis_act_ch0_tlast   (m_hub_axis_act0_tlast),
    .m_axis_act_ch1_tvalid  (m_hub_axis_act1_tvalid),
    .m_axis_act_ch1_tready  (m_hub_axis_act1_tready),
    .m_axis_act_ch1_tdata   (m_hub_axis_act1_tdata),
    .m_axis_act_ch1_tuser   (m_hub_axis_act1_tuser),
    .m_axis_act_ch1_tlast   (m_hub_axis_act1_tlast),
    .m_axis_act_ch2_tvalid  (m_hub_axis_act2_tvalid),
    .m_axis_act_ch2_tready  (m_hub_axis_act2_tready),
    .m_axis_act_ch2_tdata   (m_hub_axis_act2_tdata),
    .m_axis_act_ch2_tuser   (m_hub_axis_act2_tuser),
    .m_axis_act_ch2_tlast   (m_hub_axis_act2_tlast),
    .s_axis_res_ch0_tvalid  (m_cdc0_axis_res_tvalid),
    .s_axis_res_ch0_tready  (m_cdc0_axis_res_tready),
    .s_axis_res_ch0_tdata   (m_cdc0_axis_res_tdata),
    .s_axis_res_ch0_tuser   (m_cdc0_axis_res_tuser),
    .s_axis_res_ch0_tlast   (m_cdc0_axis_res_tlast),
    .s_axis_res_ch1_tvalid  (m_cdc1_axis_res_tvalid),
    .s_axis_res_ch1_tready  (m_cdc1_axis_res_tready),
    .s_axis_res_ch1_tdata   (m_cdc1_axis_res_tdata),
    .s_axis_res_ch1_tuser   (m_cdc1_axis_res_tuser),
    .s_axis_res_ch1_tlast   (m_cdc1_axis_res_tlast),
    .s_axis_res_ch2_tvalid  (m_ch2f_axis_res_tvalid),
    .s_axis_res_ch2_tready  (m_ch2f_axis_res_tready),
    .s_axis_res_ch2_tdata   (m_ch2f_axis_res_tdata),
    .s_axis_res_ch2_tuser   (m_ch2f_axis_res_tuser),
    .s_axis_res_ch2_tlast   (m_ch2f_axis_res_tlast),
    .o_ps_rd_req_valid      (hub_ps_rd_req_valid),
    .i_ps_rd_req_ready      (ps_hub_rd_req_ready),
    .o_ps_rd_req_pkt        (hub_ps_rd_req_pkt),
    .i_ps_rd_ret_valid      (ps_hub_rd_ret_valid),
    .o_ps_rd_ret_ready      (hub_ps_rd_ret_ready),
    .i_ps_rd_ret_data       (ps_hub_rd_ret_data),
    .i_ps_rd_ret_last       (ps_hub_rd_ret_last),
    .m_axis_ocm_wr_tvalid   (m_hub_axis_ocm_tvalid),
    .m_axis_ocm_wr_tready   (m_hub_axis_ocm_tready),
    .m_axis_ocm_wr_tdata    (m_hub_axis_ocm_tdata),
    .m_axis_ocm_wr_tlast    (m_hub_axis_ocm_tlast),
    .i_ocm_wr_done_evt      (ps_hub_wr_done_evt)
  );

  // Child 5: CH0 async CDC bridge (clk_hp <-> clk_mig0, 4.0 BRAM36).
  airtllm_ch_cdc u_ch0_cdc (
    .i_clk_hp              (i_clk_hp),
    .i_rst_hp_n            (rst_cdc0_hp_n),
    .i_clk_mig             (i_clk_mig0),
    .i_rst_mig_n           (rst_cdc0_mig_n),
    .s_axis_cmd_hp_tvalid  (m_hub_axis_cmd0_tvalid),
    .s_axis_cmd_hp_tready  (m_hub_axis_cmd0_tready),
    .s_axis_cmd_hp_tdata   (m_hub_axis_cmd0_tdata),
    .s_axis_cmd_hp_tlast   (m_hub_axis_cmd0_tlast),
    .m_axis_evt_hp_tvalid  (m_cdc0_axis_evt_tvalid),
    .m_axis_evt_hp_tready  (m_cdc0_axis_evt_tready),
    .m_axis_evt_hp_tdata   (m_cdc0_axis_evt_tdata),
    .m_axis_evt_hp_tlast   (m_cdc0_axis_evt_tlast),
    .s_axis_act_hp_tvalid  (m_hub_axis_act0_tvalid),
    .s_axis_act_hp_tready  (m_hub_axis_act0_tready),
    .s_axis_act_hp_tdata   (m_hub_axis_act0_tdata),
    .s_axis_act_hp_tuser   (m_hub_axis_act0_tuser),
    .s_axis_act_hp_tlast   (m_hub_axis_act0_tlast),
    .m_axis_res_hp_tvalid  (m_cdc0_axis_res_tvalid),
    .m_axis_res_hp_tready  (m_cdc0_axis_res_tready),
    .m_axis_res_hp_tdata   (m_cdc0_axis_res_tdata),
    .m_axis_res_hp_tuser   (m_cdc0_axis_res_tuser),
    .m_axis_res_hp_tlast   (m_cdc0_axis_res_tlast),
    .m_axis_cmd_mig_tvalid (m_cdc0_axis_cmd_tvalid),
    .m_axis_cmd_mig_tready (m_cdc0_axis_cmd_tready),
    .m_axis_cmd_mig_tdata  (m_cdc0_axis_cmd_tdata),
    .m_axis_cmd_mig_tlast  (m_cdc0_axis_cmd_tlast),
    .s_axis_evt_mig_tvalid (m_tile0_axis_evt_tvalid),
    .s_axis_evt_mig_tready (m_tile0_axis_evt_tready),
    .s_axis_evt_mig_tdata  (m_tile0_axis_evt_tdata),
    .s_axis_evt_mig_tlast  (m_tile0_axis_evt_tlast),
    .m_axis_act_mig_tvalid (m_cdc0_axis_act_tvalid),
    .m_axis_act_mig_tready (m_cdc0_axis_act_tready),
    .m_axis_act_mig_tdata  (m_cdc0_axis_act_tdata),
    .m_axis_act_mig_tuser  (m_cdc0_axis_act_tuser),
    .m_axis_act_mig_tlast  (m_cdc0_axis_act_tlast),
    .s_axis_res_mig_tvalid (m_tile0_axis_res_tvalid),
    .s_axis_res_mig_tready (m_tile0_axis_res_tready),
    .s_axis_res_mig_tdata  (m_tile0_axis_res_tdata),
    .s_axis_res_mig_tuser  (m_tile0_axis_res_tuser),
    .s_axis_res_mig_tlast  (m_tile0_axis_res_tlast)
  );

  // Child 6: CH1 async CDC bridge (clk_hp <-> clk_mig1, 4.0 BRAM36).
  airtllm_ch_cdc u_ch1_cdc (
    .i_clk_hp              (i_clk_hp),
    .i_rst_hp_n            (rst_cdc1_hp_n),
    .i_clk_mig             (i_clk_mig1),
    .i_rst_mig_n           (rst_cdc1_mig_n),
    .s_axis_cmd_hp_tvalid  (m_hub_axis_cmd1_tvalid),
    .s_axis_cmd_hp_tready  (m_hub_axis_cmd1_tready),
    .s_axis_cmd_hp_tdata   (m_hub_axis_cmd1_tdata),
    .s_axis_cmd_hp_tlast   (m_hub_axis_cmd1_tlast),
    .m_axis_evt_hp_tvalid  (m_cdc1_axis_evt_tvalid),
    .m_axis_evt_hp_tready  (m_cdc1_axis_evt_tready),
    .m_axis_evt_hp_tdata   (m_cdc1_axis_evt_tdata),
    .m_axis_evt_hp_tlast   (m_cdc1_axis_evt_tlast),
    .s_axis_act_hp_tvalid  (m_hub_axis_act1_tvalid),
    .s_axis_act_hp_tready  (m_hub_axis_act1_tready),
    .s_axis_act_hp_tdata   (m_hub_axis_act1_tdata),
    .s_axis_act_hp_tuser   (m_hub_axis_act1_tuser),
    .s_axis_act_hp_tlast   (m_hub_axis_act1_tlast),
    .m_axis_res_hp_tvalid  (m_cdc1_axis_res_tvalid),
    .m_axis_res_hp_tready  (m_cdc1_axis_res_tready),
    .m_axis_res_hp_tdata   (m_cdc1_axis_res_tdata),
    .m_axis_res_hp_tuser   (m_cdc1_axis_res_tuser),
    .m_axis_res_hp_tlast   (m_cdc1_axis_res_tlast),
    .m_axis_cmd_mig_tvalid (m_cdc1_axis_cmd_tvalid),
    .m_axis_cmd_mig_tready (m_cdc1_axis_cmd_tready),
    .m_axis_cmd_mig_tdata  (m_cdc1_axis_cmd_tdata),
    .m_axis_cmd_mig_tlast  (m_cdc1_axis_cmd_tlast),
    .s_axis_evt_mig_tvalid (m_tile1_axis_evt_tvalid),
    .s_axis_evt_mig_tready (m_tile1_axis_evt_tready),
    .s_axis_evt_mig_tdata  (m_tile1_axis_evt_tdata),
    .s_axis_evt_mig_tlast  (m_tile1_axis_evt_tlast),
    .m_axis_act_mig_tvalid (m_cdc1_axis_act_tvalid),
    .m_axis_act_mig_tready (m_cdc1_axis_act_tready),
    .m_axis_act_mig_tdata  (m_cdc1_axis_act_tdata),
    .m_axis_act_mig_tuser  (m_cdc1_axis_act_tuser),
    .m_axis_act_mig_tlast  (m_cdc1_axis_act_tlast),
    .s_axis_res_mig_tvalid (m_tile1_axis_res_tvalid),
    .s_axis_res_mig_tready (m_tile1_axis_res_tready),
    .s_axis_res_mig_tdata  (m_tile1_axis_res_tdata),
    .s_axis_res_mig_tuser  (m_tile1_axis_res_tuser),
    .s_axis_res_mig_tlast  (m_tile1_axis_res_tlast)
  );

  // Child 7: CH2 symmetric 512x133b sync FIFO (clk_hp, 4.0 BRAM36).
  airtllm_ch2_sync_fifo u_ch2_sync_fifo (
    .i_clk             (i_clk_hp),
    .i_rst_n           (rst_ch2_fifo_n),
    .s_axis_act_tvalid (m_hub_axis_act2_tvalid),
    .s_axis_act_tready (m_hub_axis_act2_tready),
    .s_axis_act_tdata  (m_hub_axis_act2_tdata),
    .s_axis_act_tuser  (m_hub_axis_act2_tuser),
    .s_axis_act_tlast  (m_hub_axis_act2_tlast),
    .m_axis_act_tvalid (m_ch2f_axis_act_tvalid),
    .m_axis_act_tready (m_ch2f_axis_act_tready),
    .m_axis_act_tdata  (m_ch2f_axis_act_tdata),
    .m_axis_act_tuser  (m_ch2f_axis_act_tuser),
    .m_axis_act_tlast  (m_ch2f_axis_act_tlast),
    .s_axis_res_tvalid (m_tile2_axis_res_tvalid),
    .s_axis_res_tready (m_tile2_axis_res_tready),
    .s_axis_res_tdata  (m_tile2_axis_res_tdata),
    .s_axis_res_tuser  (m_tile2_axis_res_tuser),
    .s_axis_res_tlast  (m_tile2_axis_res_tlast),
    .m_axis_res_tvalid (m_ch2f_axis_res_tvalid),
    .m_axis_res_tready (m_ch2f_axis_res_tready),
    .m_axis_res_tdata  (m_ch2f_axis_res_tdata),
    .m_axis_res_tuser  (m_ch2f_axis_res_tuser),
    .m_axis_res_tlast  (m_ch2f_axis_res_tlast)
  );

  // Child 8: CH0 Compute Tile (clk_mig0, 384 DSP48E2, PL DDR4 MIG0, PF DSP ALU enabled).
  airtllm_compute_tile #(
    .PF_DSP_ALU_EN (1'b1)
  ) u_tile_ch0 (
    .i_clk              (i_clk_mig0),
    .i_rst_n            (rst_tile0_root_n),
    .s_axis_cmd_tvalid  (m_cdc0_axis_cmd_tvalid),
    .s_axis_cmd_tready  (m_cdc0_axis_cmd_tready),
    .s_axis_cmd_tdata   (m_cdc0_axis_cmd_tdata),
    .s_axis_cmd_tlast   (m_cdc0_axis_cmd_tlast),
    .m_axis_evt_tvalid  (m_tile0_axis_evt_tvalid),
    .m_axis_evt_tready  (m_tile0_axis_evt_tready),
    .m_axis_evt_tdata   (m_tile0_axis_evt_tdata),
    .m_axis_evt_tlast   (m_tile0_axis_evt_tlast),
    .s_axis_act_tvalid  (m_cdc0_axis_act_tvalid),
    .s_axis_act_tready  (m_cdc0_axis_act_tready),
    .s_axis_act_tdata   (m_cdc0_axis_act_tdata),
    .s_axis_act_tuser   (m_cdc0_axis_act_tuser),
    .s_axis_act_tlast   (m_cdc0_axis_act_tlast),
    .m_axis_res_tvalid  (m_tile0_axis_res_tvalid),
    .m_axis_res_tready  (m_tile0_axis_res_tready),
    .m_axis_res_tdata   (m_tile0_axis_res_tdata),
    .m_axis_res_tuser   (m_tile0_axis_res_tuser),
    .m_axis_res_tlast   (m_tile0_axis_res_tlast),
    .o_mem_rd_req_valid (tile0_rd_req_valid),
    .i_mem_rd_req_ready (mig0_rd_req_ready),
    .o_mem_rd_req_pkt   (tile0_rd_req_pkt),
    .i_mem_rd_ret_valid (mig0_rd_ret_valid),
    .o_mem_rd_ret_ready (tile0_rd_ret_ready),
    .i_mem_rd_ret_data  (mig0_rd_ret_data),
    .i_mem_rd_ret_last  (mig0_rd_ret_last),
    .o_mem_wr_valid     (tile0_wr_valid),
    .i_mem_wr_ready     (mig0_wr_ready),
    .o_mem_wr_addr      (tile0_wr_addr),
    .o_mem_wr_len       (tile0_wr_len),
    .o_mem_wr_data      (tile0_wr_data),
    .o_mem_wr_last      (tile0_wr_last),
    .o_mem_wr_is_kv     (tile0_wr_is_kv_unused),
    .o_mem_wr_is_boot   (tile0_wr_is_boot),
    .i_mem_wr_done_evt  (mig0_wr_done_evt)
  );

  // Child 9: CH1 Compute Tile (clk_mig1, 384 DSP48E2, PL DDR4 MIG1, PF DSP ALU enabled).
  airtllm_compute_tile #(
    .PF_DSP_ALU_EN (1'b1)
  ) u_tile_ch1 (
    .i_clk              (i_clk_mig1),
    .i_rst_n            (rst_tile1_root_n),
    .s_axis_cmd_tvalid  (m_cdc1_axis_cmd_tvalid),
    .s_axis_cmd_tready  (m_cdc1_axis_cmd_tready),
    .s_axis_cmd_tdata   (m_cdc1_axis_cmd_tdata),
    .s_axis_cmd_tlast   (m_cdc1_axis_cmd_tlast),
    .m_axis_evt_tvalid  (m_tile1_axis_evt_tvalid),
    .m_axis_evt_tready  (m_tile1_axis_evt_tready),
    .m_axis_evt_tdata   (m_tile1_axis_evt_tdata),
    .m_axis_evt_tlast   (m_tile1_axis_evt_tlast),
    .s_axis_act_tvalid  (m_cdc1_axis_act_tvalid),
    .s_axis_act_tready  (m_cdc1_axis_act_tready),
    .s_axis_act_tdata   (m_cdc1_axis_act_tdata),
    .s_axis_act_tuser   (m_cdc1_axis_act_tuser),
    .s_axis_act_tlast   (m_cdc1_axis_act_tlast),
    .m_axis_res_tvalid  (m_tile1_axis_res_tvalid),
    .m_axis_res_tready  (m_tile1_axis_res_tready),
    .m_axis_res_tdata   (m_tile1_axis_res_tdata),
    .m_axis_res_tuser   (m_tile1_axis_res_tuser),
    .m_axis_res_tlast   (m_tile1_axis_res_tlast),
    .o_mem_rd_req_valid (tile1_rd_req_valid),
    .i_mem_rd_req_ready (mig1_rd_req_ready),
    .o_mem_rd_req_pkt   (tile1_rd_req_pkt),
    .i_mem_rd_ret_valid (mig1_rd_ret_valid),
    .o_mem_rd_ret_ready (tile1_rd_ret_ready),
    .i_mem_rd_ret_data  (mig1_rd_ret_data),
    .i_mem_rd_ret_last  (mig1_rd_ret_last),
    .o_mem_wr_valid     (tile1_wr_valid),
    .i_mem_wr_ready     (mig1_wr_ready),
    .o_mem_wr_addr      (tile1_wr_addr),
    .o_mem_wr_len       (tile1_wr_len),
    .o_mem_wr_data      (tile1_wr_data),
    .o_mem_wr_last      (tile1_wr_last),
    .o_mem_wr_is_kv     (tile1_wr_is_kv_unused),
    .o_mem_wr_is_boot   (tile1_wr_is_boot),
    .i_mem_wr_done_evt  (mig1_wr_done_evt)
  );

  // Child 10: CH2 Compute Tile (clk_hp 250M, fabric PF ALU frees 48 DSPs in center zone).
  airtllm_compute_tile #(
    .PF_DSP_ALU_EN (1'b0)
  ) u_tile_ch2 (
    .i_clk              (i_clk_hp),
    .i_rst_n            (rst_ch2_root_n),
    .s_axis_cmd_tvalid  (m_hub_axis_cmd2_tvalid),
    .s_axis_cmd_tready  (m_hub_axis_cmd2_tready),
    .s_axis_cmd_tdata   (m_hub_axis_cmd2_tdata),
    .s_axis_cmd_tlast   (m_hub_axis_cmd2_tlast),
    .m_axis_evt_tvalid  (m_tile2_axis_evt_tvalid),
    .m_axis_evt_tready  (m_tile2_axis_evt_tready),
    .m_axis_evt_tdata   (m_tile2_axis_evt_tdata),
    .m_axis_evt_tlast   (m_tile2_axis_evt_tlast),
    .s_axis_act_tvalid  (m_ch2f_axis_act_tvalid),
    .s_axis_act_tready  (m_ch2f_axis_act_tready),
    .s_axis_act_tdata   (m_ch2f_axis_act_tdata),
    .s_axis_act_tuser   (m_ch2f_axis_act_tuser),
    .s_axis_act_tlast   (m_ch2f_axis_act_tlast),
    .m_axis_res_tvalid  (m_tile2_axis_res_tvalid),
    .m_axis_res_tready  (m_tile2_axis_res_tready),
    .m_axis_res_tdata   (m_tile2_axis_res_tdata),
    .m_axis_res_tuser   (m_tile2_axis_res_tuser),
    .m_axis_res_tlast   (m_tile2_axis_res_tlast),
    .o_mem_rd_req_valid (tile2_rd_req_valid),
    .i_mem_rd_req_ready (ps_ch2_rd_req_ready),
    .o_mem_rd_req_pkt   (tile2_rd_req_pkt),
    .i_mem_rd_ret_valid (ps_ch2_rd_ret_valid),
    .o_mem_rd_ret_ready (tile2_rd_ret_ready),
    .i_mem_rd_ret_data  (ps_ch2_rd_ret_data),
    .i_mem_rd_ret_last  (ps_ch2_rd_ret_last),
    .o_mem_wr_valid     (tile2_wr_valid),
    .i_mem_wr_ready     (ps_ch2_wr_ready),
    .o_mem_wr_addr      (tile2_wr_addr),
    .o_mem_wr_len       (tile2_wr_len),
    .o_mem_wr_data      (tile2_wr_data),
    .o_mem_wr_last      (tile2_wr_last),
    .o_mem_wr_is_kv     (tile2_wr_is_kv),
    .o_mem_wr_is_boot   (tile2_wr_is_boot_unused),
    .i_mem_wr_done_evt  (ps_ch2_wr_done_evt)
  );

  // Child 11: PL DDR4 MIG0 512b AXI4 frontend (clk_mig0, 0 BRAM).
  airtllm_pl_mig_ch u_pl_mig_ch0 (
    .i_clk             (i_clk_mig0),
    .i_rst_n           (rst_mig0_mem_n),
    .i_sw_soft_rst     (1'b0),
    .i_rd_req_valid    (tile0_rd_req_valid),
    .o_rd_req_ready    (mig0_rd_req_ready),
    .i_rd_req_pkt      (tile0_rd_req_pkt),
    .o_rd_ret_valid    (mig0_rd_ret_valid),
    .i_rd_ret_ready    (tile0_rd_ret_ready),
    .o_rd_ret_data     (mig0_rd_ret_data),
    .o_rd_ret_last     (mig0_rd_ret_last),
    .i_wr_valid        (tile0_wr_valid),
    .o_wr_ready        (mig0_wr_ready),
    .i_wr_addr         (tile0_wr_addr),
    .i_wr_len          (tile0_wr_len),
    .i_wr_data         (tile0_wr_data),
    .i_wr_last         (tile0_wr_last),
    .i_wr_is_boot      (tile0_wr_is_boot),
    .o_wr_done_evt     (mig0_wr_done_evt),
    .m_axi_mig_awid    (m_axi_mig0_awid),
    .m_axi_mig_awaddr  (m_axi_mig0_awaddr),
    .m_axi_mig_awlen   (m_axi_mig0_awlen),
    .m_axi_mig_awsize  (m_axi_mig0_awsize),
    .m_axi_mig_awburst (m_axi_mig0_awburst),
    .m_axi_mig_awlock  (m_axi_mig0_awlock),
    .m_axi_mig_awcache (m_axi_mig0_awcache),
    .m_axi_mig_awprot  (m_axi_mig0_awprot),
    .m_axi_mig_awqos   (m_axi_mig0_awqos),
    .m_axi_mig_awvalid (m_axi_mig0_awvalid),
    .m_axi_mig_awready (m_axi_mig0_awready),
    .m_axi_mig_wdata   (m_axi_mig0_wdata),
    .m_axi_mig_wstrb   (m_axi_mig0_wstrb),
    .m_axi_mig_wlast   (m_axi_mig0_wlast),
    .m_axi_mig_wvalid  (m_axi_mig0_wvalid),
    .m_axi_mig_wready  (m_axi_mig0_wready),
    .m_axi_mig_bid     (m_axi_mig0_bid),
    .m_axi_mig_bresp   (m_axi_mig0_bresp),
    .m_axi_mig_bvalid  (m_axi_mig0_bvalid),
    .m_axi_mig_bready  (m_axi_mig0_bready),
    .m_axi_mig_arid    (m_axi_mig0_arid),
    .m_axi_mig_araddr  (m_axi_mig0_araddr),
    .m_axi_mig_arlen   (m_axi_mig0_arlen),
    .m_axi_mig_arsize  (m_axi_mig0_arsize),
    .m_axi_mig_arburst (m_axi_mig0_arburst),
    .m_axi_mig_arlock  (m_axi_mig0_arlock),
    .m_axi_mig_arcache (m_axi_mig0_arcache),
    .m_axi_mig_arprot  (m_axi_mig0_arprot),
    .m_axi_mig_arqos   (m_axi_mig0_arqos),
    .m_axi_mig_arvalid (m_axi_mig0_arvalid),
    .m_axi_mig_arready (m_axi_mig0_arready),
    .m_axi_mig_rid     (m_axi_mig0_rid),
    .m_axi_mig_rdata   (m_axi_mig0_rdata),
    .m_axi_mig_rresp   (m_axi_mig0_rresp),
    .m_axi_mig_rlast   (m_axi_mig0_rlast),
    .m_axi_mig_rvalid  (m_axi_mig0_rvalid),
    .m_axi_mig_rready  (m_axi_mig0_rready)
  );

  // Child 12: PL DDR4 MIG1 512b AXI4 frontend (clk_mig1, 0 BRAM).
  airtllm_pl_mig_ch u_pl_mig_ch1 (
    .i_clk             (i_clk_mig1),
    .i_rst_n           (rst_mig1_mem_n),
    .i_sw_soft_rst     (1'b0),
    .i_rd_req_valid    (tile1_rd_req_valid),
    .o_rd_req_ready    (mig1_rd_req_ready),
    .i_rd_req_pkt      (tile1_rd_req_pkt),
    .o_rd_ret_valid    (mig1_rd_ret_valid),
    .i_rd_ret_ready    (tile1_rd_ret_ready),
    .o_rd_ret_data     (mig1_rd_ret_data),
    .o_rd_ret_last     (mig1_rd_ret_last),
    .i_wr_valid        (tile1_wr_valid),
    .o_wr_ready        (mig1_wr_ready),
    .i_wr_addr         (tile1_wr_addr),
    .i_wr_len          (tile1_wr_len),
    .i_wr_data         (tile1_wr_data),
    .i_wr_last         (tile1_wr_last),
    .i_wr_is_boot      (tile1_wr_is_boot),
    .o_wr_done_evt     (mig1_wr_done_evt),
    .m_axi_mig_awid    (m_axi_mig1_awid),
    .m_axi_mig_awaddr  (m_axi_mig1_awaddr),
    .m_axi_mig_awlen   (m_axi_mig1_awlen),
    .m_axi_mig_awsize  (m_axi_mig1_awsize),
    .m_axi_mig_awburst (m_axi_mig1_awburst),
    .m_axi_mig_awlock  (m_axi_mig1_awlock),
    .m_axi_mig_awcache (m_axi_mig1_awcache),
    .m_axi_mig_awprot  (m_axi_mig1_awprot),
    .m_axi_mig_awqos   (m_axi_mig1_awqos),
    .m_axi_mig_awvalid (m_axi_mig1_awvalid),
    .m_axi_mig_awready (m_axi_mig1_awready),
    .m_axi_mig_wdata   (m_axi_mig1_wdata),
    .m_axi_mig_wstrb   (m_axi_mig1_wstrb),
    .m_axi_mig_wlast   (m_axi_mig1_wlast),
    .m_axi_mig_wvalid  (m_axi_mig1_wvalid),
    .m_axi_mig_wready  (m_axi_mig1_wready),
    .m_axi_mig_bid     (m_axi_mig1_bid),
    .m_axi_mig_bresp   (m_axi_mig1_bresp),
    .m_axi_mig_bvalid  (m_axi_mig1_bvalid),
    .m_axi_mig_bready  (m_axi_mig1_bready),
    .m_axi_mig_arid    (m_axi_mig1_arid),
    .m_axi_mig_araddr  (m_axi_mig1_araddr),
    .m_axi_mig_arlen   (m_axi_mig1_arlen),
    .m_axi_mig_arsize  (m_axi_mig1_arsize),
    .m_axi_mig_arburst (m_axi_mig1_arburst),
    .m_axi_mig_arlock  (m_axi_mig1_arlock),
    .m_axi_mig_arcache (m_axi_mig1_arcache),
    .m_axi_mig_arprot  (m_axi_mig1_arprot),
    .m_axi_mig_arqos   (m_axi_mig1_arqos),
    .m_axi_mig_arvalid (m_axi_mig1_arvalid),
    .m_axi_mig_arready (m_axi_mig1_arready),
    .m_axi_mig_rid     (m_axi_mig1_rid),
    .m_axi_mig_rdata   (m_axi_mig1_rdata),
    .m_axi_mig_rresp   (m_axi_mig1_rresp),
    .m_axi_mig_rlast   (m_axi_mig1_rlast),
    .m_axi_mig_rvalid  (m_axi_mig1_rvalid),
    .m_axi_mig_rready  (m_axi_mig1_rready)
  );

  // Child 13: PS-DDR4 4xHP Mode A / Mode C and OCM write frontend (clk_hp, 10.0 BRAM36).
  airtllm_ps_hp_ch u_ps_hp_ch (
    .i_clk               (i_clk_hp),
    .i_rst_n             (rst_ps_hp_n),
    .i_sw_soft_rst       (hub_sw_soft_rst),
    .i_ch2_base          (hub_ch2_base),
    .i_ch2_rd_req_valid  (tile2_rd_req_valid),
    .o_ch2_rd_req_ready  (ps_ch2_rd_req_ready),
    .i_ch2_rd_req_pkt    (tile2_rd_req_pkt),
    .o_ch2_rd_ret_valid  (ps_ch2_rd_ret_valid),
    .i_ch2_rd_ret_ready  (tile2_rd_ret_ready),
    .o_ch2_rd_ret_data   (ps_ch2_rd_ret_data),
    .o_ch2_rd_ret_last   (ps_ch2_rd_ret_last),
    .i_ch2_wr_valid      (tile2_wr_valid),
    .o_ch2_wr_ready      (ps_ch2_wr_ready),
    .i_ch2_wr_addr       (tile2_wr_addr),
    .i_ch2_wr_len        (tile2_wr_len),
    .i_ch2_wr_data       (tile2_wr_data),
    .i_ch2_wr_last       (tile2_wr_last),
    .i_ch2_wr_is_kv      (tile2_wr_is_kv),
    .o_ch2_wr_done_evt   (ps_ch2_wr_done_evt),
    .i_hub_rd_req_valid  (hub_ps_rd_req_valid),
    .o_hub_rd_req_ready  (ps_hub_rd_req_ready),
    .i_hub_rd_req_pkt    (hub_ps_rd_req_pkt),
    .o_hub_rd_ret_valid  (ps_hub_rd_ret_valid),
    .i_hub_rd_ret_ready  (hub_ps_rd_ret_ready),
    .o_hub_rd_ret_data   (ps_hub_rd_ret_data),
    .o_hub_rd_ret_last   (ps_hub_rd_ret_last),
    .s_axis_hub_wr_tvalid(m_hub_axis_ocm_tvalid),
    .s_axis_hub_wr_tready(m_hub_axis_ocm_tready),
    .s_axis_hub_wr_tdata (m_hub_axis_ocm_tdata),
    .s_axis_hub_wr_tlast (m_hub_axis_ocm_tlast),
    .o_hub_wr_done_evt   (ps_hub_wr_done_evt),
    .m_axi_hp0_awid      (m_axi_hp0_awid),
    .m_axi_hp0_awaddr    (m_axi_hp0_awaddr),
    .m_axi_hp0_awlen     (m_axi_hp0_awlen),
    .m_axi_hp0_awsize    (m_axi_hp0_awsize),
    .m_axi_hp0_awburst   (m_axi_hp0_awburst),
    .m_axi_hp0_awlock    (m_axi_hp0_awlock),
    .m_axi_hp0_awcache   (m_axi_hp0_awcache),
    .m_axi_hp0_awprot    (m_axi_hp0_awprot),
    .m_axi_hp0_awqos     (m_axi_hp0_awqos),
    .m_axi_hp0_awvalid   (m_axi_hp0_awvalid),
    .m_axi_hp0_awready   (m_axi_hp0_awready),
    .m_axi_hp0_wdata     (m_axi_hp0_wdata),
    .m_axi_hp0_wstrb     (m_axi_hp0_wstrb),
    .m_axi_hp0_wlast     (m_axi_hp0_wlast),
    .m_axi_hp0_wvalid    (m_axi_hp0_wvalid),
    .m_axi_hp0_wready    (m_axi_hp0_wready),
    .m_axi_hp0_bid       (m_axi_hp0_bid),
    .m_axi_hp0_bresp     (m_axi_hp0_bresp),
    .m_axi_hp0_bvalid    (m_axi_hp0_bvalid),
    .m_axi_hp0_bready    (m_axi_hp0_bready),
    .m_axi_hp0_arid      (m_axi_hp0_arid),
    .m_axi_hp0_araddr    (m_axi_hp0_araddr),
    .m_axi_hp0_arlen     (m_axi_hp0_arlen),
    .m_axi_hp0_arsize    (m_axi_hp0_arsize),
    .m_axi_hp0_arburst   (m_axi_hp0_arburst),
    .m_axi_hp0_arlock    (m_axi_hp0_arlock),
    .m_axi_hp0_arcache   (m_axi_hp0_arcache),
    .m_axi_hp0_arprot    (m_axi_hp0_arprot),
    .m_axi_hp0_arqos     (m_axi_hp0_arqos),
    .m_axi_hp0_arvalid   (m_axi_hp0_arvalid),
    .m_axi_hp0_arready   (m_axi_hp0_arready),
    .m_axi_hp0_rid       (m_axi_hp0_rid),
    .m_axi_hp0_rdata     (m_axi_hp0_rdata),
    .m_axi_hp0_rresp     (m_axi_hp0_rresp),
    .m_axi_hp0_rlast     (m_axi_hp0_rlast),
    .m_axi_hp0_rvalid    (m_axi_hp0_rvalid),
    .m_axi_hp0_rready    (m_axi_hp0_rready),
    .m_axi_hp1_awid      (m_axi_hp1_awid),
    .m_axi_hp1_awaddr    (m_axi_hp1_awaddr),
    .m_axi_hp1_awlen     (m_axi_hp1_awlen),
    .m_axi_hp1_awsize    (m_axi_hp1_awsize),
    .m_axi_hp1_awburst   (m_axi_hp1_awburst),
    .m_axi_hp1_awlock    (m_axi_hp1_awlock),
    .m_axi_hp1_awcache   (m_axi_hp1_awcache),
    .m_axi_hp1_awprot    (m_axi_hp1_awprot),
    .m_axi_hp1_awqos     (m_axi_hp1_awqos),
    .m_axi_hp1_awvalid   (m_axi_hp1_awvalid),
    .m_axi_hp1_awready   (m_axi_hp1_awready),
    .m_axi_hp1_wdata     (m_axi_hp1_wdata),
    .m_axi_hp1_wstrb     (m_axi_hp1_wstrb),
    .m_axi_hp1_wlast     (m_axi_hp1_wlast),
    .m_axi_hp1_wvalid    (m_axi_hp1_wvalid),
    .m_axi_hp1_wready    (m_axi_hp1_wready),
    .m_axi_hp1_bid       (m_axi_hp1_bid),
    .m_axi_hp1_bresp     (m_axi_hp1_bresp),
    .m_axi_hp1_bvalid    (m_axi_hp1_bvalid),
    .m_axi_hp1_bready    (m_axi_hp1_bready),
    .m_axi_hp1_arid      (m_axi_hp1_arid),
    .m_axi_hp1_araddr    (m_axi_hp1_araddr),
    .m_axi_hp1_arlen     (m_axi_hp1_arlen),
    .m_axi_hp1_arsize    (m_axi_hp1_arsize),
    .m_axi_hp1_arburst   (m_axi_hp1_arburst),
    .m_axi_hp1_arlock    (m_axi_hp1_arlock),
    .m_axi_hp1_arcache   (m_axi_hp1_arcache),
    .m_axi_hp1_arprot    (m_axi_hp1_arprot),
    .m_axi_hp1_arqos     (m_axi_hp1_arqos),
    .m_axi_hp1_arvalid   (m_axi_hp1_arvalid),
    .m_axi_hp1_arready   (m_axi_hp1_arready),
    .m_axi_hp1_rid       (m_axi_hp1_rid),
    .m_axi_hp1_rdata     (m_axi_hp1_rdata),
    .m_axi_hp1_rresp     (m_axi_hp1_rresp),
    .m_axi_hp1_rlast     (m_axi_hp1_rlast),
    .m_axi_hp1_rvalid    (m_axi_hp1_rvalid),
    .m_axi_hp1_rready    (m_axi_hp1_rready),
    .m_axi_hp2_awid      (m_axi_hp2_awid),
    .m_axi_hp2_awaddr    (m_axi_hp2_awaddr),
    .m_axi_hp2_awlen     (m_axi_hp2_awlen),
    .m_axi_hp2_awsize    (m_axi_hp2_awsize),
    .m_axi_hp2_awburst   (m_axi_hp2_awburst),
    .m_axi_hp2_awlock    (m_axi_hp2_awlock),
    .m_axi_hp2_awcache   (m_axi_hp2_awcache),
    .m_axi_hp2_awprot    (m_axi_hp2_awprot),
    .m_axi_hp2_awqos     (m_axi_hp2_awqos),
    .m_axi_hp2_awvalid   (m_axi_hp2_awvalid),
    .m_axi_hp2_awready   (m_axi_hp2_awready),
    .m_axi_hp2_wdata     (m_axi_hp2_wdata),
    .m_axi_hp2_wstrb     (m_axi_hp2_wstrb),
    .m_axi_hp2_wlast     (m_axi_hp2_wlast),
    .m_axi_hp2_wvalid    (m_axi_hp2_wvalid),
    .m_axi_hp2_wready    (m_axi_hp2_wready),
    .m_axi_hp2_bid       (m_axi_hp2_bid),
    .m_axi_hp2_bresp     (m_axi_hp2_bresp),
    .m_axi_hp2_bvalid    (m_axi_hp2_bvalid),
    .m_axi_hp2_bready    (m_axi_hp2_bready),
    .m_axi_hp2_arid      (m_axi_hp2_arid),
    .m_axi_hp2_araddr    (m_axi_hp2_araddr),
    .m_axi_hp2_arlen     (m_axi_hp2_arlen),
    .m_axi_hp2_arsize    (m_axi_hp2_arsize),
    .m_axi_hp2_arburst   (m_axi_hp2_arburst),
    .m_axi_hp2_arlock    (m_axi_hp2_arlock),
    .m_axi_hp2_arcache   (m_axi_hp2_arcache),
    .m_axi_hp2_arprot    (m_axi_hp2_arprot),
    .m_axi_hp2_arqos     (m_axi_hp2_arqos),
    .m_axi_hp2_arvalid   (m_axi_hp2_arvalid),
    .m_axi_hp2_arready   (m_axi_hp2_arready),
    .m_axi_hp2_rid       (m_axi_hp2_rid),
    .m_axi_hp2_rdata     (m_axi_hp2_rdata),
    .m_axi_hp2_rresp     (m_axi_hp2_rresp),
    .m_axi_hp2_rlast     (m_axi_hp2_rlast),
    .m_axi_hp2_rvalid    (m_axi_hp2_rvalid),
    .m_axi_hp2_rready    (m_axi_hp2_rready),
    .m_axi_hp3_awid      (m_axi_hp3_awid),
    .m_axi_hp3_awaddr    (m_axi_hp3_awaddr),
    .m_axi_hp3_awlen     (m_axi_hp3_awlen),
    .m_axi_hp3_awsize    (m_axi_hp3_awsize),
    .m_axi_hp3_awburst   (m_axi_hp3_awburst),
    .m_axi_hp3_awlock    (m_axi_hp3_awlock),
    .m_axi_hp3_awcache   (m_axi_hp3_awcache),
    .m_axi_hp3_awprot    (m_axi_hp3_awprot),
    .m_axi_hp3_awqos     (m_axi_hp3_awqos),
    .m_axi_hp3_awvalid   (m_axi_hp3_awvalid),
    .m_axi_hp3_awready   (m_axi_hp3_awready),
    .m_axi_hp3_wdata     (m_axi_hp3_wdata),
    .m_axi_hp3_wstrb     (m_axi_hp3_wstrb),
    .m_axi_hp3_wlast     (m_axi_hp3_wlast),
    .m_axi_hp3_wvalid    (m_axi_hp3_wvalid),
    .m_axi_hp3_wready    (m_axi_hp3_wready),
    .m_axi_hp3_bid       (m_axi_hp3_bid),
    .m_axi_hp3_bresp     (m_axi_hp3_bresp),
    .m_axi_hp3_bvalid    (m_axi_hp3_bvalid),
    .m_axi_hp3_bready    (m_axi_hp3_bready),
    .m_axi_hp3_arid      (m_axi_hp3_arid),
    .m_axi_hp3_araddr    (m_axi_hp3_araddr),
    .m_axi_hp3_arlen     (m_axi_hp3_arlen),
    .m_axi_hp3_arsize    (m_axi_hp3_arsize),
    .m_axi_hp3_arburst   (m_axi_hp3_arburst),
    .m_axi_hp3_arlock    (m_axi_hp3_arlock),
    .m_axi_hp3_arcache   (m_axi_hp3_arcache),
    .m_axi_hp3_arprot    (m_axi_hp3_arprot),
    .m_axi_hp3_arqos     (m_axi_hp3_arqos),
    .m_axi_hp3_arvalid   (m_axi_hp3_arvalid),
    .m_axi_hp3_arready   (m_axi_hp3_arready),
    .m_axi_hp3_rid       (m_axi_hp3_rid),
    .m_axi_hp3_rdata     (m_axi_hp3_rdata),
    .m_axi_hp3_rresp     (m_axi_hp3_rresp),
    .m_axi_hp3_rlast     (m_axi_hp3_rlast),
    .m_axi_hp3_rvalid    (m_axi_hp3_rvalid),
    .m_axi_hp3_rready    (m_axi_hp3_rready)
  );
endmodule
