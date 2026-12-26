// Pure-wiring Verilog-2001 Vivado IP-Integrator wrapper for airtllm_3ch_top and 100 MHz IRQ sync.
// RTL_STRUCTURE: wiring
// RTL_CHILD_INSTANCE_SITES: 2
module airtllm_3ch_bd_v (
  // Clocks (clk_hp: 250 MHz default / 225 MHz fallback; clk_mig0/1: 300.12 MHz; clk_100m: 100 MHz).
  (* X_INTERFACE_INFO = "xilinx.com:signal:clock:1.0 i_clk_hp CLK" *)
  // rtl-style: allow line-too-long -- Vivado X_INTERFACE_PARAMETER string cannot wrap
  (* X_INTERFACE_PARAMETER = "ASSOCIATED_BUSIF s_axi_ctrl:m_axi_hp0:m_axi_hp1:m_axi_hp2:m_axi_hp3, ASSOCIATED_RESET i_rst_hp_n" *)
  (* airtl_clk = "i_clk_hp", airtl_rst = "none" *)
  input  wire         i_clk_hp,
  (* X_INTERFACE_INFO = "xilinx.com:signal:clock:1.0 i_clk_mig0 CLK" *)
  (* X_INTERFACE_PARAMETER = "ASSOCIATED_BUSIF m_axi_mig0, ASSOCIATED_RESET i_rst_mig0_n" *)
  (* airtl_clk = "i_clk_mig0", airtl_rst = "none" *)
  input  wire         i_clk_mig0,
  (* X_INTERFACE_INFO = "xilinx.com:signal:clock:1.0 i_clk_mig1 CLK" *)
  (* X_INTERFACE_PARAMETER = "ASSOCIATED_BUSIF m_axi_mig1, ASSOCIATED_RESET i_rst_mig1_n" *)
  (* airtl_clk = "i_clk_mig1", airtl_rst = "none" *)
  input  wire         i_clk_mig1,
  (* X_INTERFACE_INFO = "xilinx.com:signal:clock:1.0 i_clk_100m CLK" *)
  (* X_INTERFACE_PARAMETER = "ASSOCIATED_RESET i_rst_100m_n" *)
  (* airtl_clk = "i_clk_100m", airtl_rst = "none" *)
  input  wire         i_clk_100m,

  // Active-low domain resets from Vivado proc_sys_reset blocks.
  (* X_INTERFACE_INFO = "xilinx.com:signal:reset:1.0 i_rst_hp_n RST" *)
  (* X_INTERFACE_PARAMETER = "POLARITY ACTIVE_LOW" *)
  (* airtl_clk = "i_clk_hp", airtl_rst = "none" *)
  input  wire         i_rst_hp_n,
  (* X_INTERFACE_INFO = "xilinx.com:signal:reset:1.0 i_rst_mig0_n RST" *)
  (* X_INTERFACE_PARAMETER = "POLARITY ACTIVE_LOW" *)
  (* airtl_clk = "i_clk_mig0", airtl_rst = "none" *)
  input  wire         i_rst_mig0_n,
  (* X_INTERFACE_INFO = "xilinx.com:signal:reset:1.0 i_rst_mig1_n RST" *)
  (* X_INTERFACE_PARAMETER = "POLARITY ACTIVE_LOW" *)
  (* airtl_clk = "i_clk_mig1", airtl_rst = "none" *)
  input  wire         i_rst_mig1_n,
  (* X_INTERFACE_INFO = "xilinx.com:signal:reset:1.0 i_rst_100m_n RST" *)
  (* X_INTERFACE_PARAMETER = "POLARITY ACTIVE_LOW" *)
  (* airtl_clk = "i_clk_100m", airtl_rst = "none" *)
  input  wire         i_rst_100m_n,

  // Level-held interrupt synchronized to i_clk_100m via airtllm_irq_sync_100m.
  (* X_INTERFACE_INFO = "xilinx.com:signal:interrupt:1.0 o_irq_q INTERRUPT" *)
  (* X_INTERFACE_PARAMETER = "SENSITIVITY LEVEL_HIGH, PortWidth 1" *)
  (* airtl_clk = "i_clk_100m", airtl_rstn = "i_rst_100m_n" *)
  output wire         o_irq_q,

  // Unified AXI4-Lite CSR slave interface (0xA000_0000, clk_hp domain).
  (* airtl_clk = "i_clk_hp", airtl_rstn = "i_rst_hp_n" *)
  input  wire [15:0]  s_axi_ctrl_awaddr,
  (* airtl_clk = "i_clk_hp", airtl_rstn = "i_rst_hp_n" *)
  input  wire [2:0]   s_axi_ctrl_awprot,
  (* airtl_clk = "i_clk_hp", airtl_rstn = "i_rst_hp_n" *)
  input  wire         s_axi_ctrl_awvalid,
  (* airtl_clk = "i_clk_hp", airtl_rstn = "i_rst_hp_n" *)
  output wire         s_axi_ctrl_awready,
  (* airtl_clk = "i_clk_hp", airtl_rstn = "i_rst_hp_n" *)
  input  wire [31:0]  s_axi_ctrl_wdata,
  (* airtl_clk = "i_clk_hp", airtl_rstn = "i_rst_hp_n" *)
  input  wire [3:0]   s_axi_ctrl_wstrb,
  (* airtl_clk = "i_clk_hp", airtl_rstn = "i_rst_hp_n" *)
  input  wire         s_axi_ctrl_wvalid,
  (* airtl_clk = "i_clk_hp", airtl_rstn = "i_rst_hp_n" *)
  output wire         s_axi_ctrl_wready,
  (* airtl_clk = "i_clk_hp", airtl_rstn = "i_rst_hp_n" *)
  output wire [1:0]   s_axi_ctrl_bresp,
  (* airtl_clk = "i_clk_hp", airtl_rstn = "i_rst_hp_n" *)
  output wire         s_axi_ctrl_bvalid,
  (* airtl_clk = "i_clk_hp", airtl_rstn = "i_rst_hp_n" *)
  input  wire         s_axi_ctrl_bready,
  (* airtl_clk = "i_clk_hp", airtl_rstn = "i_rst_hp_n" *)
  input  wire [15:0]  s_axi_ctrl_araddr,
  (* airtl_clk = "i_clk_hp", airtl_rstn = "i_rst_hp_n" *)
  input  wire [2:0]   s_axi_ctrl_arprot,
  (* airtl_clk = "i_clk_hp", airtl_rstn = "i_rst_hp_n" *)
  input  wire         s_axi_ctrl_arvalid,
  (* airtl_clk = "i_clk_hp", airtl_rstn = "i_rst_hp_n" *)
  output wire         s_axi_ctrl_arready,
  (* airtl_clk = "i_clk_hp", airtl_rstn = "i_rst_hp_n" *)
  output wire [31:0]  s_axi_ctrl_rdata,
  (* airtl_clk = "i_clk_hp", airtl_rstn = "i_rst_hp_n" *)
  output wire [1:0]   s_axi_ctrl_rresp,
  (* airtl_clk = "i_clk_hp", airtl_rstn = "i_rst_hp_n" *)
  output wire         s_axi_ctrl_rvalid,
  (* airtl_clk = "i_clk_hp", airtl_rstn = "i_rst_hp_n" *)
  input  wire         s_axi_ctrl_rready,

  // PL DDR4 MIG0 AXI4 master interface (33b 8 GiB aperture, 512b data, 4b ID, clk_mig0).
  (* airtl_clk = "i_clk_mig0", airtl_rstn = "i_rst_mig0_n" *)
  output wire [3:0]   m_axi_mig0_awid,
  (* airtl_clk = "i_clk_mig0", airtl_rstn = "i_rst_mig0_n" *)
  output wire [32:0]  m_axi_mig0_awaddr,
  (* airtl_clk = "i_clk_mig0", airtl_rstn = "i_rst_mig0_n" *)
  output wire [7:0]   m_axi_mig0_awlen,
  (* airtl_clk = "i_clk_mig0", airtl_rstn = "i_rst_mig0_n" *)
  output wire [2:0]   m_axi_mig0_awsize,
  (* airtl_clk = "i_clk_mig0", airtl_rstn = "i_rst_mig0_n" *)
  output wire [1:0]   m_axi_mig0_awburst,
  (* airtl_clk = "i_clk_mig0", airtl_rstn = "i_rst_mig0_n" *)
  output wire         m_axi_mig0_awlock,
  (* airtl_clk = "i_clk_mig0", airtl_rstn = "i_rst_mig0_n" *)
  output wire [3:0]   m_axi_mig0_awcache,
  (* airtl_clk = "i_clk_mig0", airtl_rstn = "i_rst_mig0_n" *)
  output wire [2:0]   m_axi_mig0_awprot,
  (* airtl_clk = "i_clk_mig0", airtl_rstn = "i_rst_mig0_n" *)
  output wire [3:0]   m_axi_mig0_awqos,
  (* airtl_clk = "i_clk_mig0", airtl_rstn = "i_rst_mig0_n" *)
  output wire         m_axi_mig0_awvalid,
  (* airtl_clk = "i_clk_mig0", airtl_rstn = "i_rst_mig0_n" *)
  input  wire         m_axi_mig0_awready,
  (* airtl_clk = "i_clk_mig0", airtl_rstn = "i_rst_mig0_n" *)
  output wire [511:0] m_axi_mig0_wdata,
  (* airtl_clk = "i_clk_mig0", airtl_rstn = "i_rst_mig0_n" *)
  output wire [63:0]  m_axi_mig0_wstrb,
  (* airtl_clk = "i_clk_mig0", airtl_rstn = "i_rst_mig0_n" *)
  output wire         m_axi_mig0_wlast,
  (* airtl_clk = "i_clk_mig0", airtl_rstn = "i_rst_mig0_n" *)
  output wire         m_axi_mig0_wvalid,
  (* airtl_clk = "i_clk_mig0", airtl_rstn = "i_rst_mig0_n" *)
  input  wire         m_axi_mig0_wready,
  (* airtl_clk = "i_clk_mig0", airtl_rstn = "i_rst_mig0_n" *)
  input  wire [3:0]   m_axi_mig0_bid,
  (* airtl_clk = "i_clk_mig0", airtl_rstn = "i_rst_mig0_n" *)
  input  wire [1:0]   m_axi_mig0_bresp,
  (* airtl_clk = "i_clk_mig0", airtl_rstn = "i_rst_mig0_n" *)
  input  wire         m_axi_mig0_bvalid,
  (* airtl_clk = "i_clk_mig0", airtl_rstn = "i_rst_mig0_n" *)
  output wire         m_axi_mig0_bready,
  (* airtl_clk = "i_clk_mig0", airtl_rstn = "i_rst_mig0_n" *)
  output wire [3:0]   m_axi_mig0_arid,
  (* airtl_clk = "i_clk_mig0", airtl_rstn = "i_rst_mig0_n" *)
  output wire [32:0]  m_axi_mig0_araddr,
  (* airtl_clk = "i_clk_mig0", airtl_rstn = "i_rst_mig0_n" *)
  output wire [7:0]   m_axi_mig0_arlen,
  (* airtl_clk = "i_clk_mig0", airtl_rstn = "i_rst_mig0_n" *)
  output wire [2:0]   m_axi_mig0_arsize,
  (* airtl_clk = "i_clk_mig0", airtl_rstn = "i_rst_mig0_n" *)
  output wire [1:0]   m_axi_mig0_arburst,
  (* airtl_clk = "i_clk_mig0", airtl_rstn = "i_rst_mig0_n" *)
  output wire         m_axi_mig0_arlock,
  (* airtl_clk = "i_clk_mig0", airtl_rstn = "i_rst_mig0_n" *)
  output wire [3:0]   m_axi_mig0_arcache,
  (* airtl_clk = "i_clk_mig0", airtl_rstn = "i_rst_mig0_n" *)
  output wire [2:0]   m_axi_mig0_arprot,
  (* airtl_clk = "i_clk_mig0", airtl_rstn = "i_rst_mig0_n" *)
  output wire [3:0]   m_axi_mig0_arqos,
  (* airtl_clk = "i_clk_mig0", airtl_rstn = "i_rst_mig0_n" *)
  output wire         m_axi_mig0_arvalid,
  (* airtl_clk = "i_clk_mig0", airtl_rstn = "i_rst_mig0_n" *)
  input  wire         m_axi_mig0_arready,
  (* airtl_clk = "i_clk_mig0", airtl_rstn = "i_rst_mig0_n" *)
  input  wire [3:0]   m_axi_mig0_rid,
  (* airtl_clk = "i_clk_mig0", airtl_rstn = "i_rst_mig0_n" *)
  input  wire [511:0] m_axi_mig0_rdata,
  (* airtl_clk = "i_clk_mig0", airtl_rstn = "i_rst_mig0_n" *)
  input  wire [1:0]   m_axi_mig0_rresp,
  (* airtl_clk = "i_clk_mig0", airtl_rstn = "i_rst_mig0_n" *)
  input  wire         m_axi_mig0_rlast,
  (* airtl_clk = "i_clk_mig0", airtl_rstn = "i_rst_mig0_n" *)
  input  wire         m_axi_mig0_rvalid,
  (* airtl_clk = "i_clk_mig0", airtl_rstn = "i_rst_mig0_n" *)
  output wire         m_axi_mig0_rready,

  // PL DDR4 MIG1 AXI4 master interface (33b 8 GiB aperture, 512b data, 4b ID, clk_mig1).
  (* airtl_clk = "i_clk_mig1", airtl_rstn = "i_rst_mig1_n" *)
  output wire [3:0]   m_axi_mig1_awid,
  (* airtl_clk = "i_clk_mig1", airtl_rstn = "i_rst_mig1_n" *)
  output wire [32:0]  m_axi_mig1_awaddr,
  (* airtl_clk = "i_clk_mig1", airtl_rstn = "i_rst_mig1_n" *)
  output wire [7:0]   m_axi_mig1_awlen,
  (* airtl_clk = "i_clk_mig1", airtl_rstn = "i_rst_mig1_n" *)
  output wire [2:0]   m_axi_mig1_awsize,
  (* airtl_clk = "i_clk_mig1", airtl_rstn = "i_rst_mig1_n" *)
  output wire [1:0]   m_axi_mig1_awburst,
  (* airtl_clk = "i_clk_mig1", airtl_rstn = "i_rst_mig1_n" *)
  output wire         m_axi_mig1_awlock,
  (* airtl_clk = "i_clk_mig1", airtl_rstn = "i_rst_mig1_n" *)
  output wire [3:0]   m_axi_mig1_awcache,
  (* airtl_clk = "i_clk_mig1", airtl_rstn = "i_rst_mig1_n" *)
  output wire [2:0]   m_axi_mig1_awprot,
  (* airtl_clk = "i_clk_mig1", airtl_rstn = "i_rst_mig1_n" *)
  output wire [3:0]   m_axi_mig1_awqos,
  (* airtl_clk = "i_clk_mig1", airtl_rstn = "i_rst_mig1_n" *)
  output wire         m_axi_mig1_awvalid,
  (* airtl_clk = "i_clk_mig1", airtl_rstn = "i_rst_mig1_n" *)
  input  wire         m_axi_mig1_awready,
  (* airtl_clk = "i_clk_mig1", airtl_rstn = "i_rst_mig1_n" *)
  output wire [511:0] m_axi_mig1_wdata,
  (* airtl_clk = "i_clk_mig1", airtl_rstn = "i_rst_mig1_n" *)
  output wire [63:0]  m_axi_mig1_wstrb,
  (* airtl_clk = "i_clk_mig1", airtl_rstn = "i_rst_mig1_n" *)
  output wire         m_axi_mig1_wlast,
  (* airtl_clk = "i_clk_mig1", airtl_rstn = "i_rst_mig1_n" *)
  output wire         m_axi_mig1_wvalid,
  (* airtl_clk = "i_clk_mig1", airtl_rstn = "i_rst_mig1_n" *)
  input  wire         m_axi_mig1_wready,
  (* airtl_clk = "i_clk_mig1", airtl_rstn = "i_rst_mig1_n" *)
  input  wire [3:0]   m_axi_mig1_bid,
  (* airtl_clk = "i_clk_mig1", airtl_rstn = "i_rst_mig1_n" *)
  input  wire [1:0]   m_axi_mig1_bresp,
  (* airtl_clk = "i_clk_mig1", airtl_rstn = "i_rst_mig1_n" *)
  input  wire         m_axi_mig1_bvalid,
  (* airtl_clk = "i_clk_mig1", airtl_rstn = "i_rst_mig1_n" *)
  output wire         m_axi_mig1_bready,
  (* airtl_clk = "i_clk_mig1", airtl_rstn = "i_rst_mig1_n" *)
  output wire [3:0]   m_axi_mig1_arid,
  (* airtl_clk = "i_clk_mig1", airtl_rstn = "i_rst_mig1_n" *)
  output wire [32:0]  m_axi_mig1_araddr,
  (* airtl_clk = "i_clk_mig1", airtl_rstn = "i_rst_mig1_n" *)
  output wire [7:0]   m_axi_mig1_arlen,
  (* airtl_clk = "i_clk_mig1", airtl_rstn = "i_rst_mig1_n" *)
  output wire [2:0]   m_axi_mig1_arsize,
  (* airtl_clk = "i_clk_mig1", airtl_rstn = "i_rst_mig1_n" *)
  output wire [1:0]   m_axi_mig1_arburst,
  (* airtl_clk = "i_clk_mig1", airtl_rstn = "i_rst_mig1_n" *)
  output wire         m_axi_mig1_arlock,
  (* airtl_clk = "i_clk_mig1", airtl_rstn = "i_rst_mig1_n" *)
  output wire [3:0]   m_axi_mig1_arcache,
  (* airtl_clk = "i_clk_mig1", airtl_rstn = "i_rst_mig1_n" *)
  output wire [2:0]   m_axi_mig1_arprot,
  (* airtl_clk = "i_clk_mig1", airtl_rstn = "i_rst_mig1_n" *)
  output wire [3:0]   m_axi_mig1_arqos,
  (* airtl_clk = "i_clk_mig1", airtl_rstn = "i_rst_mig1_n" *)
  output wire         m_axi_mig1_arvalid,
  (* airtl_clk = "i_clk_mig1", airtl_rstn = "i_rst_mig1_n" *)
  input  wire         m_axi_mig1_arready,
  (* airtl_clk = "i_clk_mig1", airtl_rstn = "i_rst_mig1_n" *)
  input  wire [3:0]   m_axi_mig1_rid,
  (* airtl_clk = "i_clk_mig1", airtl_rstn = "i_rst_mig1_n" *)
  input  wire [511:0] m_axi_mig1_rdata,
  (* airtl_clk = "i_clk_mig1", airtl_rstn = "i_rst_mig1_n" *)
  input  wire [1:0]   m_axi_mig1_rresp,
  (* airtl_clk = "i_clk_mig1", airtl_rstn = "i_rst_mig1_n" *)
  input  wire         m_axi_mig1_rlast,
  (* airtl_clk = "i_clk_mig1", airtl_rstn = "i_rst_mig1_n" *)
  input  wire         m_axi_mig1_rvalid,
  (* airtl_clk = "i_clk_mig1", airtl_rstn = "i_rst_mig1_n" *)
  output wire         m_axi_mig1_rready,

  // PS S_AXI_HP0_FPD AXI4 master interface (full-duplex R/W, 40b addr, 128b data, 6b ID, clk_hp).
  (* airtl_clk = "i_clk_hp", airtl_rstn = "i_rst_hp_n" *)
  output wire [5:0]   m_axi_hp0_awid,
  (* airtl_clk = "i_clk_hp", airtl_rstn = "i_rst_hp_n" *)
  output wire [39:0]  m_axi_hp0_awaddr,
  (* airtl_clk = "i_clk_hp", airtl_rstn = "i_rst_hp_n" *)
  output wire [7:0]   m_axi_hp0_awlen,
  (* airtl_clk = "i_clk_hp", airtl_rstn = "i_rst_hp_n" *)
  output wire [2:0]   m_axi_hp0_awsize,
  (* airtl_clk = "i_clk_hp", airtl_rstn = "i_rst_hp_n" *)
  output wire [1:0]   m_axi_hp0_awburst,
  (* airtl_clk = "i_clk_hp", airtl_rstn = "i_rst_hp_n" *)
  output wire         m_axi_hp0_awlock,
  (* airtl_clk = "i_clk_hp", airtl_rstn = "i_rst_hp_n" *)
  output wire [3:0]   m_axi_hp0_awcache,
  (* airtl_clk = "i_clk_hp", airtl_rstn = "i_rst_hp_n" *)
  output wire [2:0]   m_axi_hp0_awprot,
  (* airtl_clk = "i_clk_hp", airtl_rstn = "i_rst_hp_n" *)
  output wire [3:0]   m_axi_hp0_awqos,
  (* airtl_clk = "i_clk_hp", airtl_rstn = "i_rst_hp_n" *)
  output wire         m_axi_hp0_awvalid,
  (* airtl_clk = "i_clk_hp", airtl_rstn = "i_rst_hp_n" *)
  input  wire         m_axi_hp0_awready,
  (* airtl_clk = "i_clk_hp", airtl_rstn = "i_rst_hp_n" *)
  output wire [127:0] m_axi_hp0_wdata,
  (* airtl_clk = "i_clk_hp", airtl_rstn = "i_rst_hp_n" *)
  output wire [15:0]  m_axi_hp0_wstrb,
  (* airtl_clk = "i_clk_hp", airtl_rstn = "i_rst_hp_n" *)
  output wire         m_axi_hp0_wlast,
  (* airtl_clk = "i_clk_hp", airtl_rstn = "i_rst_hp_n" *)
  output wire         m_axi_hp0_wvalid,
  (* airtl_clk = "i_clk_hp", airtl_rstn = "i_rst_hp_n" *)
  input  wire         m_axi_hp0_wready,
  (* airtl_clk = "i_clk_hp", airtl_rstn = "i_rst_hp_n" *)
  input  wire [5:0]   m_axi_hp0_bid,
  (* airtl_clk = "i_clk_hp", airtl_rstn = "i_rst_hp_n" *)
  input  wire [1:0]   m_axi_hp0_bresp,
  (* airtl_clk = "i_clk_hp", airtl_rstn = "i_rst_hp_n" *)
  input  wire         m_axi_hp0_bvalid,
  (* airtl_clk = "i_clk_hp", airtl_rstn = "i_rst_hp_n" *)
  output wire         m_axi_hp0_bready,
  (* airtl_clk = "i_clk_hp", airtl_rstn = "i_rst_hp_n" *)
  output wire [5:0]   m_axi_hp0_arid,
  (* airtl_clk = "i_clk_hp", airtl_rstn = "i_rst_hp_n" *)
  output wire [39:0]  m_axi_hp0_araddr,
  (* airtl_clk = "i_clk_hp", airtl_rstn = "i_rst_hp_n" *)
  output wire [7:0]   m_axi_hp0_arlen,
  (* airtl_clk = "i_clk_hp", airtl_rstn = "i_rst_hp_n" *)
  output wire [2:0]   m_axi_hp0_arsize,
  (* airtl_clk = "i_clk_hp", airtl_rstn = "i_rst_hp_n" *)
  output wire [1:0]   m_axi_hp0_arburst,
  (* airtl_clk = "i_clk_hp", airtl_rstn = "i_rst_hp_n" *)
  output wire         m_axi_hp0_arlock,
  (* airtl_clk = "i_clk_hp", airtl_rstn = "i_rst_hp_n" *)
  output wire [3:0]   m_axi_hp0_arcache,
  (* airtl_clk = "i_clk_hp", airtl_rstn = "i_rst_hp_n" *)
  output wire [2:0]   m_axi_hp0_arprot,
  (* airtl_clk = "i_clk_hp", airtl_rstn = "i_rst_hp_n" *)
  output wire [3:0]   m_axi_hp0_arqos,
  (* airtl_clk = "i_clk_hp", airtl_rstn = "i_rst_hp_n" *)
  output wire         m_axi_hp0_arvalid,
  (* airtl_clk = "i_clk_hp", airtl_rstn = "i_rst_hp_n" *)
  input  wire         m_axi_hp0_arready,
  (* airtl_clk = "i_clk_hp", airtl_rstn = "i_rst_hp_n" *)
  input  wire [5:0]   m_axi_hp0_rid,
  (* airtl_clk = "i_clk_hp", airtl_rstn = "i_rst_hp_n" *)
  input  wire [127:0] m_axi_hp0_rdata,
  (* airtl_clk = "i_clk_hp", airtl_rstn = "i_rst_hp_n" *)
  input  wire [1:0]   m_axi_hp0_rresp,
  (* airtl_clk = "i_clk_hp", airtl_rstn = "i_rst_hp_n" *)
  input  wire         m_axi_hp0_rlast,
  (* airtl_clk = "i_clk_hp", airtl_rstn = "i_rst_hp_n" *)
  input  wire         m_axi_hp0_rvalid,
  (* airtl_clk = "i_clk_hp", airtl_rstn = "i_rst_hp_n" *)
  output wire         m_axi_hp0_rready,

  // PS S_AXI_HP1_FPD AXI4 master interface (40b addr, 128b data, 6b ID, clk_hp).
  (* airtl_clk = "i_clk_hp", airtl_rstn = "i_rst_hp_n" *)
  output wire [5:0]   m_axi_hp1_awid,
  (* airtl_clk = "i_clk_hp", airtl_rstn = "i_rst_hp_n" *)
  output wire [39:0]  m_axi_hp1_awaddr,
  (* airtl_clk = "i_clk_hp", airtl_rstn = "i_rst_hp_n" *)
  output wire [7:0]   m_axi_hp1_awlen,
  (* airtl_clk = "i_clk_hp", airtl_rstn = "i_rst_hp_n" *)
  output wire [2:0]   m_axi_hp1_awsize,
  (* airtl_clk = "i_clk_hp", airtl_rstn = "i_rst_hp_n" *)
  output wire [1:0]   m_axi_hp1_awburst,
  (* airtl_clk = "i_clk_hp", airtl_rstn = "i_rst_hp_n" *)
  output wire         m_axi_hp1_awlock,
  (* airtl_clk = "i_clk_hp", airtl_rstn = "i_rst_hp_n" *)
  output wire [3:0]   m_axi_hp1_awcache,
  (* airtl_clk = "i_clk_hp", airtl_rstn = "i_rst_hp_n" *)
  output wire [2:0]   m_axi_hp1_awprot,
  (* airtl_clk = "i_clk_hp", airtl_rstn = "i_rst_hp_n" *)
  output wire [3:0]   m_axi_hp1_awqos,
  (* airtl_clk = "i_clk_hp", airtl_rstn = "i_rst_hp_n" *)
  output wire         m_axi_hp1_awvalid,
  (* airtl_clk = "i_clk_hp", airtl_rstn = "i_rst_hp_n" *)
  input  wire         m_axi_hp1_awready,
  (* airtl_clk = "i_clk_hp", airtl_rstn = "i_rst_hp_n" *)
  output wire [127:0] m_axi_hp1_wdata,
  (* airtl_clk = "i_clk_hp", airtl_rstn = "i_rst_hp_n" *)
  output wire [15:0]  m_axi_hp1_wstrb,
  (* airtl_clk = "i_clk_hp", airtl_rstn = "i_rst_hp_n" *)
  output wire         m_axi_hp1_wlast,
  (* airtl_clk = "i_clk_hp", airtl_rstn = "i_rst_hp_n" *)
  output wire         m_axi_hp1_wvalid,
  (* airtl_clk = "i_clk_hp", airtl_rstn = "i_rst_hp_n" *)
  input  wire         m_axi_hp1_wready,
  (* airtl_clk = "i_clk_hp", airtl_rstn = "i_rst_hp_n" *)
  input  wire [5:0]   m_axi_hp1_bid,
  (* airtl_clk = "i_clk_hp", airtl_rstn = "i_rst_hp_n" *)
  input  wire [1:0]   m_axi_hp1_bresp,
  (* airtl_clk = "i_clk_hp", airtl_rstn = "i_rst_hp_n" *)
  input  wire         m_axi_hp1_bvalid,
  (* airtl_clk = "i_clk_hp", airtl_rstn = "i_rst_hp_n" *)
  output wire         m_axi_hp1_bready,
  (* airtl_clk = "i_clk_hp", airtl_rstn = "i_rst_hp_n" *)
  output wire [5:0]   m_axi_hp1_arid,
  (* airtl_clk = "i_clk_hp", airtl_rstn = "i_rst_hp_n" *)
  output wire [39:0]  m_axi_hp1_araddr,
  (* airtl_clk = "i_clk_hp", airtl_rstn = "i_rst_hp_n" *)
  output wire [7:0]   m_axi_hp1_arlen,
  (* airtl_clk = "i_clk_hp", airtl_rstn = "i_rst_hp_n" *)
  output wire [2:0]   m_axi_hp1_arsize,
  (* airtl_clk = "i_clk_hp", airtl_rstn = "i_rst_hp_n" *)
  output wire [1:0]   m_axi_hp1_arburst,
  (* airtl_clk = "i_clk_hp", airtl_rstn = "i_rst_hp_n" *)
  output wire         m_axi_hp1_arlock,
  (* airtl_clk = "i_clk_hp", airtl_rstn = "i_rst_hp_n" *)
  output wire [3:0]   m_axi_hp1_arcache,
  (* airtl_clk = "i_clk_hp", airtl_rstn = "i_rst_hp_n" *)
  output wire [2:0]   m_axi_hp1_arprot,
  (* airtl_clk = "i_clk_hp", airtl_rstn = "i_rst_hp_n" *)
  output wire [3:0]   m_axi_hp1_arqos,
  (* airtl_clk = "i_clk_hp", airtl_rstn = "i_rst_hp_n" *)
  output wire         m_axi_hp1_arvalid,
  (* airtl_clk = "i_clk_hp", airtl_rstn = "i_rst_hp_n" *)
  input  wire         m_axi_hp1_arready,
  (* airtl_clk = "i_clk_hp", airtl_rstn = "i_rst_hp_n" *)
  input  wire [5:0]   m_axi_hp1_rid,
  (* airtl_clk = "i_clk_hp", airtl_rstn = "i_rst_hp_n" *)
  input  wire [127:0] m_axi_hp1_rdata,
  (* airtl_clk = "i_clk_hp", airtl_rstn = "i_rst_hp_n" *)
  input  wire [1:0]   m_axi_hp1_rresp,
  (* airtl_clk = "i_clk_hp", airtl_rstn = "i_rst_hp_n" *)
  input  wire         m_axi_hp1_rlast,
  (* airtl_clk = "i_clk_hp", airtl_rstn = "i_rst_hp_n" *)
  input  wire         m_axi_hp1_rvalid,
  (* airtl_clk = "i_clk_hp", airtl_rstn = "i_rst_hp_n" *)
  output wire         m_axi_hp1_rready,

  // PS S_AXI_HP2_FPD AXI4 master interface (40b addr, 128b data, 6b ID, clk_hp).
  (* airtl_clk = "i_clk_hp", airtl_rstn = "i_rst_hp_n" *)
  output wire [5:0]   m_axi_hp2_awid,
  (* airtl_clk = "i_clk_hp", airtl_rstn = "i_rst_hp_n" *)
  output wire [39:0]  m_axi_hp2_awaddr,
  (* airtl_clk = "i_clk_hp", airtl_rstn = "i_rst_hp_n" *)
  output wire [7:0]   m_axi_hp2_awlen,
  (* airtl_clk = "i_clk_hp", airtl_rstn = "i_rst_hp_n" *)
  output wire [2:0]   m_axi_hp2_awsize,
  (* airtl_clk = "i_clk_hp", airtl_rstn = "i_rst_hp_n" *)
  output wire [1:0]   m_axi_hp2_awburst,
  (* airtl_clk = "i_clk_hp", airtl_rstn = "i_rst_hp_n" *)
  output wire         m_axi_hp2_awlock,
  (* airtl_clk = "i_clk_hp", airtl_rstn = "i_rst_hp_n" *)
  output wire [3:0]   m_axi_hp2_awcache,
  (* airtl_clk = "i_clk_hp", airtl_rstn = "i_rst_hp_n" *)
  output wire [2:0]   m_axi_hp2_awprot,
  (* airtl_clk = "i_clk_hp", airtl_rstn = "i_rst_hp_n" *)
  output wire [3:0]   m_axi_hp2_awqos,
  (* airtl_clk = "i_clk_hp", airtl_rstn = "i_rst_hp_n" *)
  output wire         m_axi_hp2_awvalid,
  (* airtl_clk = "i_clk_hp", airtl_rstn = "i_rst_hp_n" *)
  input  wire         m_axi_hp2_awready,
  (* airtl_clk = "i_clk_hp", airtl_rstn = "i_rst_hp_n" *)
  output wire [127:0] m_axi_hp2_wdata,
  (* airtl_clk = "i_clk_hp", airtl_rstn = "i_rst_hp_n" *)
  output wire [15:0]  m_axi_hp2_wstrb,
  (* airtl_clk = "i_clk_hp", airtl_rstn = "i_rst_hp_n" *)
  output wire         m_axi_hp2_wlast,
  (* airtl_clk = "i_clk_hp", airtl_rstn = "i_rst_hp_n" *)
  output wire         m_axi_hp2_wvalid,
  (* airtl_clk = "i_clk_hp", airtl_rstn = "i_rst_hp_n" *)
  input  wire         m_axi_hp2_wready,
  (* airtl_clk = "i_clk_hp", airtl_rstn = "i_rst_hp_n" *)
  input  wire [5:0]   m_axi_hp2_bid,
  (* airtl_clk = "i_clk_hp", airtl_rstn = "i_rst_hp_n" *)
  input  wire [1:0]   m_axi_hp2_bresp,
  (* airtl_clk = "i_clk_hp", airtl_rstn = "i_rst_hp_n" *)
  input  wire         m_axi_hp2_bvalid,
  (* airtl_clk = "i_clk_hp", airtl_rstn = "i_rst_hp_n" *)
  output wire         m_axi_hp2_bready,
  (* airtl_clk = "i_clk_hp", airtl_rstn = "i_rst_hp_n" *)
  output wire [5:0]   m_axi_hp2_arid,
  (* airtl_clk = "i_clk_hp", airtl_rstn = "i_rst_hp_n" *)
  output wire [39:0]  m_axi_hp2_araddr,
  (* airtl_clk = "i_clk_hp", airtl_rstn = "i_rst_hp_n" *)
  output wire [7:0]   m_axi_hp2_arlen,
  (* airtl_clk = "i_clk_hp", airtl_rstn = "i_rst_hp_n" *)
  output wire [2:0]   m_axi_hp2_arsize,
  (* airtl_clk = "i_clk_hp", airtl_rstn = "i_rst_hp_n" *)
  output wire [1:0]   m_axi_hp2_arburst,
  (* airtl_clk = "i_clk_hp", airtl_rstn = "i_rst_hp_n" *)
  output wire         m_axi_hp2_arlock,
  (* airtl_clk = "i_clk_hp", airtl_rstn = "i_rst_hp_n" *)
  output wire [3:0]   m_axi_hp2_arcache,
  (* airtl_clk = "i_clk_hp", airtl_rstn = "i_rst_hp_n" *)
  output wire [2:0]   m_axi_hp2_arprot,
  (* airtl_clk = "i_clk_hp", airtl_rstn = "i_rst_hp_n" *)
  output wire [3:0]   m_axi_hp2_arqos,
  (* airtl_clk = "i_clk_hp", airtl_rstn = "i_rst_hp_n" *)
  output wire         m_axi_hp2_arvalid,
  (* airtl_clk = "i_clk_hp", airtl_rstn = "i_rst_hp_n" *)
  input  wire         m_axi_hp2_arready,
  (* airtl_clk = "i_clk_hp", airtl_rstn = "i_rst_hp_n" *)
  input  wire [5:0]   m_axi_hp2_rid,
  (* airtl_clk = "i_clk_hp", airtl_rstn = "i_rst_hp_n" *)
  input  wire [127:0] m_axi_hp2_rdata,
  (* airtl_clk = "i_clk_hp", airtl_rstn = "i_rst_hp_n" *)
  input  wire [1:0]   m_axi_hp2_rresp,
  (* airtl_clk = "i_clk_hp", airtl_rstn = "i_rst_hp_n" *)
  input  wire         m_axi_hp2_rlast,
  (* airtl_clk = "i_clk_hp", airtl_rstn = "i_rst_hp_n" *)
  input  wire         m_axi_hp2_rvalid,
  (* airtl_clk = "i_clk_hp", airtl_rstn = "i_rst_hp_n" *)
  output wire         m_axi_hp2_rready,

  // PS S_AXI_HP3_FPD AXI4 master interface (40b addr, 128b data, 6b ID, clk_hp).
  (* airtl_clk = "i_clk_hp", airtl_rstn = "i_rst_hp_n" *)
  output wire [5:0]   m_axi_hp3_awid,
  (* airtl_clk = "i_clk_hp", airtl_rstn = "i_rst_hp_n" *)
  output wire [39:0]  m_axi_hp3_awaddr,
  (* airtl_clk = "i_clk_hp", airtl_rstn = "i_rst_hp_n" *)
  output wire [7:0]   m_axi_hp3_awlen,
  (* airtl_clk = "i_clk_hp", airtl_rstn = "i_rst_hp_n" *)
  output wire [2:0]   m_axi_hp3_awsize,
  (* airtl_clk = "i_clk_hp", airtl_rstn = "i_rst_hp_n" *)
  output wire [1:0]   m_axi_hp3_awburst,
  (* airtl_clk = "i_clk_hp", airtl_rstn = "i_rst_hp_n" *)
  output wire         m_axi_hp3_awlock,
  (* airtl_clk = "i_clk_hp", airtl_rstn = "i_rst_hp_n" *)
  output wire [3:0]   m_axi_hp3_awcache,
  (* airtl_clk = "i_clk_hp", airtl_rstn = "i_rst_hp_n" *)
  output wire [2:0]   m_axi_hp3_awprot,
  (* airtl_clk = "i_clk_hp", airtl_rstn = "i_rst_hp_n" *)
  output wire [3:0]   m_axi_hp3_awqos,
  (* airtl_clk = "i_clk_hp", airtl_rstn = "i_rst_hp_n" *)
  output wire         m_axi_hp3_awvalid,
  (* airtl_clk = "i_clk_hp", airtl_rstn = "i_rst_hp_n" *)
  input  wire         m_axi_hp3_awready,
  (* airtl_clk = "i_clk_hp", airtl_rstn = "i_rst_hp_n" *)
  output wire [127:0] m_axi_hp3_wdata,
  (* airtl_clk = "i_clk_hp", airtl_rstn = "i_rst_hp_n" *)
  output wire [15:0]  m_axi_hp3_wstrb,
  (* airtl_clk = "i_clk_hp", airtl_rstn = "i_rst_hp_n" *)
  output wire         m_axi_hp3_wlast,
  (* airtl_clk = "i_clk_hp", airtl_rstn = "i_rst_hp_n" *)
  output wire         m_axi_hp3_wvalid,
  (* airtl_clk = "i_clk_hp", airtl_rstn = "i_rst_hp_n" *)
  input  wire         m_axi_hp3_wready,
  (* airtl_clk = "i_clk_hp", airtl_rstn = "i_rst_hp_n" *)
  input  wire [5:0]   m_axi_hp3_bid,
  (* airtl_clk = "i_clk_hp", airtl_rstn = "i_rst_hp_n" *)
  input  wire [1:0]   m_axi_hp3_bresp,
  (* airtl_clk = "i_clk_hp", airtl_rstn = "i_rst_hp_n" *)
  input  wire         m_axi_hp3_bvalid,
  (* airtl_clk = "i_clk_hp", airtl_rstn = "i_rst_hp_n" *)
  output wire         m_axi_hp3_bready,
  (* airtl_clk = "i_clk_hp", airtl_rstn = "i_rst_hp_n" *)
  output wire [5:0]   m_axi_hp3_arid,
  (* airtl_clk = "i_clk_hp", airtl_rstn = "i_rst_hp_n" *)
  output wire [39:0]  m_axi_hp3_araddr,
  (* airtl_clk = "i_clk_hp", airtl_rstn = "i_rst_hp_n" *)
  output wire [7:0]   m_axi_hp3_arlen,
  (* airtl_clk = "i_clk_hp", airtl_rstn = "i_rst_hp_n" *)
  output wire [2:0]   m_axi_hp3_arsize,
  (* airtl_clk = "i_clk_hp", airtl_rstn = "i_rst_hp_n" *)
  output wire [1:0]   m_axi_hp3_arburst,
  (* airtl_clk = "i_clk_hp", airtl_rstn = "i_rst_hp_n" *)
  output wire         m_axi_hp3_arlock,
  (* airtl_clk = "i_clk_hp", airtl_rstn = "i_rst_hp_n" *)
  output wire [3:0]   m_axi_hp3_arcache,
  (* airtl_clk = "i_clk_hp", airtl_rstn = "i_rst_hp_n" *)
  output wire [2:0]   m_axi_hp3_arprot,
  (* airtl_clk = "i_clk_hp", airtl_rstn = "i_rst_hp_n" *)
  output wire [3:0]   m_axi_hp3_arqos,
  (* airtl_clk = "i_clk_hp", airtl_rstn = "i_rst_hp_n" *)
  output wire         m_axi_hp3_arvalid,
  (* airtl_clk = "i_clk_hp", airtl_rstn = "i_rst_hp_n" *)
  input  wire         m_axi_hp3_arready,
  (* airtl_clk = "i_clk_hp", airtl_rstn = "i_rst_hp_n" *)
  input  wire [5:0]   m_axi_hp3_rid,
  (* airtl_clk = "i_clk_hp", airtl_rstn = "i_rst_hp_n" *)
  input  wire [127:0] m_axi_hp3_rdata,
  (* airtl_clk = "i_clk_hp", airtl_rstn = "i_rst_hp_n" *)
  input  wire [1:0]   m_axi_hp3_rresp,
  (* airtl_clk = "i_clk_hp", airtl_rstn = "i_rst_hp_n" *)
  input  wire         m_axi_hp3_rlast,
  (* airtl_clk = "i_clk_hp", airtl_rstn = "i_rst_hp_n" *)
  input  wire         m_axi_hp3_rvalid,
  (* airtl_clk = "i_clk_hp", airtl_rstn = "i_rst_hp_n" *)
  output wire         m_axi_hp3_rready
);
  wire top_irq_hp;

  // PL DDR4 MIG0/MIG1 expose 33-bit 8 GiB AXI4 slave apertures; adapt 34-bit top addresses.
  /* verilator lint_off UNUSEDSIGNAL */
  wire [33:0] m_top_axi_mig0_awaddr;
  wire [33:0] m_top_axi_mig0_araddr;
  wire [33:0] m_top_axi_mig1_awaddr;
  wire [33:0] m_top_axi_mig1_araddr;
  /* verilator lint_on UNUSEDSIGNAL */

  assign m_axi_mig0_awaddr = m_top_axi_mig0_awaddr[32:0];
  assign m_axi_mig0_araddr = m_top_axi_mig0_araddr[32:0];
  assign m_axi_mig1_awaddr = m_top_axi_mig1_awaddr[32:0];
  assign m_axi_mig1_araddr = m_top_axi_mig1_araddr[32:0];

  airtllm_irq_sync_100m u_irq_sync_100m (
    .i_clk_100m   (i_clk_100m),
    .i_rst_100m_n (i_rst_100m_n),
    .i_irq_hp     (top_irq_hp),
    .o_irq_q      (o_irq_q)
  );

  airtllm_3ch_top u_airtllm_3ch_top (
    .i_clk_hp           (i_clk_hp),
    .i_clk_mig0         (i_clk_mig0),
    .i_clk_mig1         (i_clk_mig1),
    .i_rst_hp_n         (i_rst_hp_n),
    .i_rst_mig0_n       (i_rst_mig0_n),
    .i_rst_mig1_n       (i_rst_mig1_n),
    .o_irq              (top_irq_hp),

    .s_axi_ctrl_awaddr  (s_axi_ctrl_awaddr),
    .s_axi_ctrl_awprot  (s_axi_ctrl_awprot),
    .s_axi_ctrl_awvalid (s_axi_ctrl_awvalid),
    .s_axi_ctrl_awready (s_axi_ctrl_awready),
    .s_axi_ctrl_wdata   (s_axi_ctrl_wdata),
    .s_axi_ctrl_wstrb   (s_axi_ctrl_wstrb),
    .s_axi_ctrl_wvalid  (s_axi_ctrl_wvalid),
    .s_axi_ctrl_wready  (s_axi_ctrl_wready),
    .s_axi_ctrl_bresp   (s_axi_ctrl_bresp),
    .s_axi_ctrl_bvalid  (s_axi_ctrl_bvalid),
    .s_axi_ctrl_bready  (s_axi_ctrl_bready),
    .s_axi_ctrl_araddr  (s_axi_ctrl_araddr),
    .s_axi_ctrl_arprot  (s_axi_ctrl_arprot),
    .s_axi_ctrl_arvalid (s_axi_ctrl_arvalid),
    .s_axi_ctrl_arready (s_axi_ctrl_arready),
    .s_axi_ctrl_rdata   (s_axi_ctrl_rdata),
    .s_axi_ctrl_rresp   (s_axi_ctrl_rresp),
    .s_axi_ctrl_rvalid  (s_axi_ctrl_rvalid),
    .s_axi_ctrl_rready  (s_axi_ctrl_rready),

    .m_axi_mig0_awid    (m_axi_mig0_awid),
    .m_axi_mig0_awaddr  (m_top_axi_mig0_awaddr),
    .m_axi_mig0_awlen   (m_axi_mig0_awlen),
    .m_axi_mig0_awsize  (m_axi_mig0_awsize),
    .m_axi_mig0_awburst (m_axi_mig0_awburst),
    .m_axi_mig0_awlock  (m_axi_mig0_awlock),
    .m_axi_mig0_awcache (m_axi_mig0_awcache),
    .m_axi_mig0_awprot  (m_axi_mig0_awprot),
    .m_axi_mig0_awqos   (m_axi_mig0_awqos),
    .m_axi_mig0_awvalid (m_axi_mig0_awvalid),
    .m_axi_mig0_awready (m_axi_mig0_awready),
    .m_axi_mig0_wdata   (m_axi_mig0_wdata),
    .m_axi_mig0_wstrb   (m_axi_mig0_wstrb),
    .m_axi_mig0_wlast   (m_axi_mig0_wlast),
    .m_axi_mig0_wvalid  (m_axi_mig0_wvalid),
    .m_axi_mig0_wready  (m_axi_mig0_wready),
    .m_axi_mig0_bid     (m_axi_mig0_bid),
    .m_axi_mig0_bresp   (m_axi_mig0_bresp),
    .m_axi_mig0_bvalid  (m_axi_mig0_bvalid),
    .m_axi_mig0_bready  (m_axi_mig0_bready),
    .m_axi_mig0_arid    (m_axi_mig0_arid),
    .m_axi_mig0_araddr  (m_top_axi_mig0_araddr),
    .m_axi_mig0_arlen   (m_axi_mig0_arlen),
    .m_axi_mig0_arsize  (m_axi_mig0_arsize),
    .m_axi_mig0_arburst (m_axi_mig0_arburst),
    .m_axi_mig0_arlock  (m_axi_mig0_arlock),
    .m_axi_mig0_arcache (m_axi_mig0_arcache),
    .m_axi_mig0_arprot  (m_axi_mig0_arprot),
    .m_axi_mig0_arqos   (m_axi_mig0_arqos),
    .m_axi_mig0_arvalid (m_axi_mig0_arvalid),
    .m_axi_mig0_arready (m_axi_mig0_arready),
    .m_axi_mig0_rid     (m_axi_mig0_rid),
    .m_axi_mig0_rdata   (m_axi_mig0_rdata),
    .m_axi_mig0_rresp   (m_axi_mig0_rresp),
    .m_axi_mig0_rlast   (m_axi_mig0_rlast),
    .m_axi_mig0_rvalid  (m_axi_mig0_rvalid),
    .m_axi_mig0_rready  (m_axi_mig0_rready),

    .m_axi_mig1_awid    (m_axi_mig1_awid),
    .m_axi_mig1_awaddr  (m_top_axi_mig1_awaddr),
    .m_axi_mig1_awlen   (m_axi_mig1_awlen),
    .m_axi_mig1_awsize  (m_axi_mig1_awsize),
    .m_axi_mig1_awburst (m_axi_mig1_awburst),
    .m_axi_mig1_awlock  (m_axi_mig1_awlock),
    .m_axi_mig1_awcache (m_axi_mig1_awcache),
    .m_axi_mig1_awprot  (m_axi_mig1_awprot),
    .m_axi_mig1_awqos   (m_axi_mig1_awqos),
    .m_axi_mig1_awvalid (m_axi_mig1_awvalid),
    .m_axi_mig1_awready (m_axi_mig1_awready),
    .m_axi_mig1_wdata   (m_axi_mig1_wdata),
    .m_axi_mig1_wstrb   (m_axi_mig1_wstrb),
    .m_axi_mig1_wlast   (m_axi_mig1_wlast),
    .m_axi_mig1_wvalid  (m_axi_mig1_wvalid),
    .m_axi_mig1_wready  (m_axi_mig1_wready),
    .m_axi_mig1_bid     (m_axi_mig1_bid),
    .m_axi_mig1_bresp   (m_axi_mig1_bresp),
    .m_axi_mig1_bvalid  (m_axi_mig1_bvalid),
    .m_axi_mig1_bready  (m_axi_mig1_bready),
    .m_axi_mig1_arid    (m_axi_mig1_arid),
    .m_axi_mig1_araddr  (m_top_axi_mig1_araddr),
    .m_axi_mig1_arlen   (m_axi_mig1_arlen),
    .m_axi_mig1_arsize  (m_axi_mig1_arsize),
    .m_axi_mig1_arburst (m_axi_mig1_arburst),
    .m_axi_mig1_arlock  (m_axi_mig1_arlock),
    .m_axi_mig1_arcache (m_axi_mig1_arcache),
    .m_axi_mig1_arprot  (m_axi_mig1_arprot),
    .m_axi_mig1_arqos   (m_axi_mig1_arqos),
    .m_axi_mig1_arvalid (m_axi_mig1_arvalid),
    .m_axi_mig1_arready (m_axi_mig1_arready),
    .m_axi_mig1_rid     (m_axi_mig1_rid),
    .m_axi_mig1_rdata   (m_axi_mig1_rdata),
    .m_axi_mig1_rresp   (m_axi_mig1_rresp),
    .m_axi_mig1_rlast   (m_axi_mig1_rlast),
    .m_axi_mig1_rvalid  (m_axi_mig1_rvalid),
    .m_axi_mig1_rready  (m_axi_mig1_rready),

    .m_axi_hp0_awid     (m_axi_hp0_awid),
    .m_axi_hp0_awaddr   (m_axi_hp0_awaddr),
    .m_axi_hp0_awlen    (m_axi_hp0_awlen),
    .m_axi_hp0_awsize   (m_axi_hp0_awsize),
    .m_axi_hp0_awburst  (m_axi_hp0_awburst),
    .m_axi_hp0_awlock   (m_axi_hp0_awlock),
    .m_axi_hp0_awcache  (m_axi_hp0_awcache),
    .m_axi_hp0_awprot   (m_axi_hp0_awprot),
    .m_axi_hp0_awqos    (m_axi_hp0_awqos),
    .m_axi_hp0_awvalid  (m_axi_hp0_awvalid),
    .m_axi_hp0_awready  (m_axi_hp0_awready),
    .m_axi_hp0_wdata    (m_axi_hp0_wdata),
    .m_axi_hp0_wstrb    (m_axi_hp0_wstrb),
    .m_axi_hp0_wlast    (m_axi_hp0_wlast),
    .m_axi_hp0_wvalid   (m_axi_hp0_wvalid),
    .m_axi_hp0_wready   (m_axi_hp0_wready),
    .m_axi_hp0_bid      (m_axi_hp0_bid),
    .m_axi_hp0_bresp    (m_axi_hp0_bresp),
    .m_axi_hp0_bvalid   (m_axi_hp0_bvalid),
    .m_axi_hp0_bready   (m_axi_hp0_bready),
    .m_axi_hp0_arid     (m_axi_hp0_arid),
    .m_axi_hp0_araddr   (m_axi_hp0_araddr),
    .m_axi_hp0_arlen    (m_axi_hp0_arlen),
    .m_axi_hp0_arsize   (m_axi_hp0_arsize),
    .m_axi_hp0_arburst  (m_axi_hp0_arburst),
    .m_axi_hp0_arlock   (m_axi_hp0_arlock),
    .m_axi_hp0_arcache  (m_axi_hp0_arcache),
    .m_axi_hp0_arprot   (m_axi_hp0_arprot),
    .m_axi_hp0_arqos    (m_axi_hp0_arqos),
    .m_axi_hp0_arvalid  (m_axi_hp0_arvalid),
    .m_axi_hp0_arready  (m_axi_hp0_arready),
    .m_axi_hp0_rid      (m_axi_hp0_rid),
    .m_axi_hp0_rdata    (m_axi_hp0_rdata),
    .m_axi_hp0_rresp    (m_axi_hp0_rresp),
    .m_axi_hp0_rlast    (m_axi_hp0_rlast),
    .m_axi_hp0_rvalid   (m_axi_hp0_rvalid),
    .m_axi_hp0_rready   (m_axi_hp0_rready),

    .m_axi_hp1_awid     (m_axi_hp1_awid),
    .m_axi_hp1_awaddr   (m_axi_hp1_awaddr),
    .m_axi_hp1_awlen    (m_axi_hp1_awlen),
    .m_axi_hp1_awsize   (m_axi_hp1_awsize),
    .m_axi_hp1_awburst  (m_axi_hp1_awburst),
    .m_axi_hp1_awlock   (m_axi_hp1_awlock),
    .m_axi_hp1_awcache  (m_axi_hp1_awcache),
    .m_axi_hp1_awprot   (m_axi_hp1_awprot),
    .m_axi_hp1_awqos    (m_axi_hp1_awqos),
    .m_axi_hp1_awvalid  (m_axi_hp1_awvalid),
    .m_axi_hp1_awready  (m_axi_hp1_awready),
    .m_axi_hp1_wdata    (m_axi_hp1_wdata),
    .m_axi_hp1_wstrb    (m_axi_hp1_wstrb),
    .m_axi_hp1_wlast    (m_axi_hp1_wlast),
    .m_axi_hp1_wvalid   (m_axi_hp1_wvalid),
    .m_axi_hp1_wready   (m_axi_hp1_wready),
    .m_axi_hp1_bid      (m_axi_hp1_bid),
    .m_axi_hp1_bresp    (m_axi_hp1_bresp),
    .m_axi_hp1_bvalid   (m_axi_hp1_bvalid),
    .m_axi_hp1_bready   (m_axi_hp1_bready),
    .m_axi_hp1_arid     (m_axi_hp1_arid),
    .m_axi_hp1_araddr   (m_axi_hp1_araddr),
    .m_axi_hp1_arlen    (m_axi_hp1_arlen),
    .m_axi_hp1_arsize   (m_axi_hp1_arsize),
    .m_axi_hp1_arburst  (m_axi_hp1_arburst),
    .m_axi_hp1_arlock   (m_axi_hp1_arlock),
    .m_axi_hp1_arcache  (m_axi_hp1_arcache),
    .m_axi_hp1_arprot   (m_axi_hp1_arprot),
    .m_axi_hp1_arqos    (m_axi_hp1_arqos),
    .m_axi_hp1_arvalid  (m_axi_hp1_arvalid),
    .m_axi_hp1_arready  (m_axi_hp1_arready),
    .m_axi_hp1_rid      (m_axi_hp1_rid),
    .m_axi_hp1_rdata    (m_axi_hp1_rdata),
    .m_axi_hp1_rresp    (m_axi_hp1_rresp),
    .m_axi_hp1_rlast    (m_axi_hp1_rlast),
    .m_axi_hp1_rvalid   (m_axi_hp1_rvalid),
    .m_axi_hp1_rready   (m_axi_hp1_rready),

    .m_axi_hp2_awid     (m_axi_hp2_awid),
    .m_axi_hp2_awaddr   (m_axi_hp2_awaddr),
    .m_axi_hp2_awlen    (m_axi_hp2_awlen),
    .m_axi_hp2_awsize   (m_axi_hp2_awsize),
    .m_axi_hp2_awburst  (m_axi_hp2_awburst),
    .m_axi_hp2_awlock   (m_axi_hp2_awlock),
    .m_axi_hp2_awcache  (m_axi_hp2_awcache),
    .m_axi_hp2_awprot   (m_axi_hp2_awprot),
    .m_axi_hp2_awqos    (m_axi_hp2_awqos),
    .m_axi_hp2_awvalid  (m_axi_hp2_awvalid),
    .m_axi_hp2_awready  (m_axi_hp2_awready),
    .m_axi_hp2_wdata    (m_axi_hp2_wdata),
    .m_axi_hp2_wstrb    (m_axi_hp2_wstrb),
    .m_axi_hp2_wlast    (m_axi_hp2_wlast),
    .m_axi_hp2_wvalid   (m_axi_hp2_wvalid),
    .m_axi_hp2_wready   (m_axi_hp2_wready),
    .m_axi_hp2_bid      (m_axi_hp2_bid),
    .m_axi_hp2_bresp    (m_axi_hp2_bresp),
    .m_axi_hp2_bvalid   (m_axi_hp2_bvalid),
    .m_axi_hp2_bready   (m_axi_hp2_bready),
    .m_axi_hp2_arid     (m_axi_hp2_arid),
    .m_axi_hp2_araddr   (m_axi_hp2_araddr),
    .m_axi_hp2_arlen    (m_axi_hp2_arlen),
    .m_axi_hp2_arsize   (m_axi_hp2_arsize),
    .m_axi_hp2_arburst  (m_axi_hp2_arburst),
    .m_axi_hp2_arlock   (m_axi_hp2_arlock),
    .m_axi_hp2_arcache  (m_axi_hp2_arcache),
    .m_axi_hp2_arprot   (m_axi_hp2_arprot),
    .m_axi_hp2_arqos    (m_axi_hp2_arqos),
    .m_axi_hp2_arvalid  (m_axi_hp2_arvalid),
    .m_axi_hp2_arready  (m_axi_hp2_arready),
    .m_axi_hp2_rid      (m_axi_hp2_rid),
    .m_axi_hp2_rdata    (m_axi_hp2_rdata),
    .m_axi_hp2_rresp    (m_axi_hp2_rresp),
    .m_axi_hp2_rlast    (m_axi_hp2_rlast),
    .m_axi_hp2_rvalid   (m_axi_hp2_rvalid),
    .m_axi_hp2_rready   (m_axi_hp2_rready),

    .m_axi_hp3_awid     (m_axi_hp3_awid),
    .m_axi_hp3_awaddr   (m_axi_hp3_awaddr),
    .m_axi_hp3_awlen    (m_axi_hp3_awlen),
    .m_axi_hp3_awsize   (m_axi_hp3_awsize),
    .m_axi_hp3_awburst  (m_axi_hp3_awburst),
    .m_axi_hp3_awlock   (m_axi_hp3_awlock),
    .m_axi_hp3_awcache  (m_axi_hp3_awcache),
    .m_axi_hp3_awprot   (m_axi_hp3_awprot),
    .m_axi_hp3_awqos    (m_axi_hp3_awqos),
    .m_axi_hp3_awvalid  (m_axi_hp3_awvalid),
    .m_axi_hp3_awready  (m_axi_hp3_awready),
    .m_axi_hp3_wdata    (m_axi_hp3_wdata),
    .m_axi_hp3_wstrb    (m_axi_hp3_wstrb),
    .m_axi_hp3_wlast    (m_axi_hp3_wlast),
    .m_axi_hp3_wvalid   (m_axi_hp3_wvalid),
    .m_axi_hp3_wready   (m_axi_hp3_wready),
    .m_axi_hp3_bid      (m_axi_hp3_bid),
    .m_axi_hp3_bresp    (m_axi_hp3_bresp),
    .m_axi_hp3_bvalid   (m_axi_hp3_bvalid),
    .m_axi_hp3_bready   (m_axi_hp3_bready),
    .m_axi_hp3_arid     (m_axi_hp3_arid),
    .m_axi_hp3_araddr   (m_axi_hp3_araddr),
    .m_axi_hp3_arlen    (m_axi_hp3_arlen),
    .m_axi_hp3_arsize   (m_axi_hp3_arsize),
    .m_axi_hp3_arburst  (m_axi_hp3_arburst),
    .m_axi_hp3_arlock   (m_axi_hp3_arlock),
    .m_axi_hp3_arcache  (m_axi_hp3_arcache),
    .m_axi_hp3_arprot   (m_axi_hp3_arprot),
    .m_axi_hp3_arqos    (m_axi_hp3_arqos),
    .m_axi_hp3_arvalid  (m_axi_hp3_arvalid),
    .m_axi_hp3_arready  (m_axi_hp3_arready),
    .m_axi_hp3_rid      (m_axi_hp3_rid),
    .m_axi_hp3_rdata    (m_axi_hp3_rdata),
    .m_axi_hp3_rresp    (m_axi_hp3_rresp),
    .m_axi_hp3_rlast    (m_axi_hp3_rlast),
    .m_axi_hp3_rvalid   (m_axi_hp3_rvalid),
    .m_axi_hp3_rready   (m_axi_hp3_rready)
  );
endmodule
