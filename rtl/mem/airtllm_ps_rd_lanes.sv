// PS-DDR4 4xHP Mode A 16 KiB superblock AR splitter, 4x 8-OS read lanes, and Mode C FIFO.
// RTL_STRUCTURE: behavioral
// RTL_CHILD_INSTANCE_SITES: 0
module airtllm_ps_rd_lanes (
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic         i_clk,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic         i_rst_n,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         i_sw_soft_rst,
  // Sub-command stream from airtllm_ps_rd_ctrl
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         i_lane_cmd_valid,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         o_lane_cmd_ready,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic [95:0]  i_lane_cmd_pkt,
  // Head-of-line write fence status from airtllm_ps_wr_eng
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         i_wr_fence_active,
  // Registered BRAM bank write ports to airtllm_ps_rd_bram_bank
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         o_lane0_wr_en,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [8:0]   o_lane0_wr_addr,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [127:0] o_lane0_wr_data,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         o_lane1_wr_en,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [8:0]   o_lane1_wr_addr,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [127:0] o_lane1_wr_data,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         o_lane2_wr_en,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [8:0]   o_lane2_wr_addr,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [127:0] o_lane2_wr_data,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         o_lane3_wr_en,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [8:0]   o_lane3_wr_addr,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [127:0] o_lane3_wr_data,
  // Beat write pulses and sticky RRESP error to airtllm_ps_rd_ctrl
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [3:0]   o_lane_wr_pulse,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         o_lane_rd_err,
  // Isolated 64x128b Mode C LUTRAM FIFO output stream
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         m_axis_modec_tvalid,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         m_axis_modec_tready,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [127:0] m_axis_modec_tdata,
  // HP0 read-only AXI4 master channels (merged via airtllm_hp0_rw_join)
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [5:0]   m_axi_hp0_rd_arid,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [39:0]  m_axi_hp0_rd_araddr,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [7:0]   m_axi_hp0_rd_arlen,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [2:0]   m_axi_hp0_rd_arsize,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [1:0]   m_axi_hp0_rd_arburst,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         m_axi_hp0_rd_arlock,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [3:0]   m_axi_hp0_rd_arcache,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [2:0]   m_axi_hp0_rd_arprot,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [3:0]   m_axi_hp0_rd_arqos,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         m_axi_hp0_rd_arvalid,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         m_axi_hp0_rd_arready,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic [5:0]   m_axi_hp0_rd_rid,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic [127:0] m_axi_hp0_rd_rdata,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic [1:0]   m_axi_hp0_rd_rresp,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         m_axi_hp0_rd_rlast,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         m_axi_hp0_rd_rvalid,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         m_axi_hp0_rd_rready,
  // HP1 full AXI4 master (AW/W tied idle, bready = 1'b1)
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [5:0]   m_axi_hp1_awid,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [39:0]  m_axi_hp1_awaddr,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [7:0]   m_axi_hp1_awlen,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [2:0]   m_axi_hp1_awsize,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [1:0]   m_axi_hp1_awburst,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         m_axi_hp1_awlock,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [3:0]   m_axi_hp1_awcache,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [2:0]   m_axi_hp1_awprot,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [3:0]   m_axi_hp1_awqos,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         m_axi_hp1_awvalid,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         m_axi_hp1_awready,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [127:0] m_axi_hp1_wdata,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [15:0]  m_axi_hp1_wstrb,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         m_axi_hp1_wlast,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         m_axi_hp1_wvalid,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         m_axi_hp1_wready,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic [5:0]   m_axi_hp1_bid,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic [1:0]   m_axi_hp1_bresp,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         m_axi_hp1_bvalid,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         m_axi_hp1_bready,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [5:0]   m_axi_hp1_arid,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [39:0]  m_axi_hp1_araddr,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [7:0]   m_axi_hp1_arlen,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [2:0]   m_axi_hp1_arsize,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [1:0]   m_axi_hp1_arburst,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         m_axi_hp1_arlock,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [3:0]   m_axi_hp1_arcache,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [2:0]   m_axi_hp1_arprot,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [3:0]   m_axi_hp1_arqos,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         m_axi_hp1_arvalid,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         m_axi_hp1_arready,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic [5:0]   m_axi_hp1_rid,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic [127:0] m_axi_hp1_rdata,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic [1:0]   m_axi_hp1_rresp,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         m_axi_hp1_rlast,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         m_axi_hp1_rvalid,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         m_axi_hp1_rready,
  // HP2 full AXI4 master (AW/W tied idle, bready = 1'b1)
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [5:0]   m_axi_hp2_awid,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [39:0]  m_axi_hp2_awaddr,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [7:0]   m_axi_hp2_awlen,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [2:0]   m_axi_hp2_awsize,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [1:0]   m_axi_hp2_awburst,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         m_axi_hp2_awlock,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [3:0]   m_axi_hp2_awcache,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [2:0]   m_axi_hp2_awprot,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [3:0]   m_axi_hp2_awqos,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         m_axi_hp2_awvalid,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         m_axi_hp2_awready,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [127:0] m_axi_hp2_wdata,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [15:0]  m_axi_hp2_wstrb,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         m_axi_hp2_wlast,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         m_axi_hp2_wvalid,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         m_axi_hp2_wready,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic [5:0]   m_axi_hp2_bid,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic [1:0]   m_axi_hp2_bresp,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         m_axi_hp2_bvalid,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         m_axi_hp2_bready,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [5:0]   m_axi_hp2_arid,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [39:0]  m_axi_hp2_araddr,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [7:0]   m_axi_hp2_arlen,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [2:0]   m_axi_hp2_arsize,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [1:0]   m_axi_hp2_arburst,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         m_axi_hp2_arlock,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [3:0]   m_axi_hp2_arcache,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [2:0]   m_axi_hp2_arprot,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [3:0]   m_axi_hp2_arqos,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         m_axi_hp2_arvalid,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         m_axi_hp2_arready,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic [5:0]   m_axi_hp2_rid,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic [127:0] m_axi_hp2_rdata,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic [1:0]   m_axi_hp2_rresp,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         m_axi_hp2_rlast,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         m_axi_hp2_rvalid,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         m_axi_hp2_rready,
  // HP3 full AXI4 master (AW/W tied idle, bready = 1'b1)
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [5:0]   m_axi_hp3_awid,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [39:0]  m_axi_hp3_awaddr,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [7:0]   m_axi_hp3_awlen,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [2:0]   m_axi_hp3_awsize,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [1:0]   m_axi_hp3_awburst,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         m_axi_hp3_awlock,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [3:0]   m_axi_hp3_awcache,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [2:0]   m_axi_hp3_awprot,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [3:0]   m_axi_hp3_awqos,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         m_axi_hp3_awvalid,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         m_axi_hp3_awready,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [127:0] m_axi_hp3_wdata,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [15:0]  m_axi_hp3_wstrb,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         m_axi_hp3_wlast,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         m_axi_hp3_wvalid,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         m_axi_hp3_wready,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic [5:0]   m_axi_hp3_bid,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic [1:0]   m_axi_hp3_bresp,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         m_axi_hp3_bvalid,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         m_axi_hp3_bready,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [5:0]   m_axi_hp3_arid,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [39:0]  m_axi_hp3_araddr,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [7:0]   m_axi_hp3_arlen,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [2:0]   m_axi_hp3_arsize,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [1:0]   m_axi_hp3_arburst,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         m_axi_hp3_arlock,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [3:0]   m_axi_hp3_arcache,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [2:0]   m_axi_hp3_arprot,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [3:0]   m_axi_hp3_arqos,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         m_axi_hp3_arvalid,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         m_axi_hp3_arready,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic [5:0]   m_axi_hp3_rid,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic [127:0] m_axi_hp3_rdata,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic [1:0]   m_axi_hp3_rresp,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         m_axi_hp3_rlast,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         m_axi_hp3_rvalid,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         m_axi_hp3_rready
);
  localparam int unsigned HP_LANES          = 4;
  localparam int unsigned HP_ADDR_W         = airtllm_pkg::AXI_HP_ADDR_W;
  localparam int unsigned HP_DATA_W         = airtllm_pkg::AXI_HP_DATA_W;
  localparam int unsigned HP_ID_W           = airtllm_pkg::AXI_HP_ID_W;
  localparam int unsigned MODEC_FIFO_DEPTH  = 64;
  localparam bit [8:0]    SUBPAGE_BEATS     = 9'd256;
  localparam bit [8:0]    MAX_AR_BEATS_9B   = 9'd64;
  localparam bit [6:0]    MAX_AR_BEATS_7B   = 7'd64;
  localparam bit [3:0]    LANE_MAX_OS       = 4'd8;
  localparam bit [2:0]    AXI_SIZE_16B      = 3'b100;
  localparam bit [1:0]    AXI_BURST_INCR    = 2'b01;
  localparam bit [3:0]    AXI_CACHE_MOD     = 4'b0011;
  localparam bit [1:0]    AXI_RESP_OKAY     = 2'b00;

  typedef enum logic [2:0] {
    S_SPL_IDLE       = 3'b001,
    S_SPL_FENCE_WAIT = 3'b010,
    S_SPL_ISSUE      = 3'b100
  } spl_fsm_e;

  typedef enum logic [2:0] {
    S_LN_IDLE = 3'b001,
    S_LN_AR   = 3'b010,
    S_LN_WAIT = 3'b100
  } lane_fsm_e;

  // 16 KiB superblock AR splitter state.
  (* fsm_encoding = "one_hot" *)
  spl_fsm_e spl_state_q;

  // Reset-release handshake gate (prevents ready assertion while local_rst_n_q is low).
  logic                rst_released_q;

  // Per-lane BRAM write control and sticky error registers.
  logic [HP_LANES-1:0] lane_wr_en_q;
  logic [8:0]          lane_wr_ptr_q [0:HP_LANES-1];
  logic                rd_err_q;

  // Mode C isolated 64x128b LUTRAM FIFO control registers.
  logic [5:0]          modec_wr_ptr_q;
  logic [5:0]          modec_rd_ptr_q;
  logic [6:0]          modec_cnt_q;
  logic                modec_out_valid_q;

  // Reset-free splitter metadata, BRAM write pipes, and Mode C LUTRAM storage.
  logic [HP_ADDR_W-1:0] spl_sb_base_q;
  logic [31:0]          spl_cur_beat_q;
  logic [HP_ADDR_W-1:0] spl_cur_addr_q;
  logic [15:0]          spl_rem_beats_q;
  logic [8:0]           spl_dist_q;
  logic                 spl_is_modec_q;

  logic [8:0]           lane_wr_addr_q [0:HP_LANES-1];
  logic [HP_DATA_W-1:0] lane_wr_data_q [0:HP_LANES-1];

  (* ram_style = "distributed" *) logic [HP_DATA_W-1:0] modec_fifo_mem [0:MODEC_FIFO_DEPTH-1];
  logic [HP_DATA_W-1:0] modec_out_data_q;

  // Per-lane AXI4 channel arrays mapped to HP0..HP3 ports.
  logic [HP_ID_W-1:0]   m_lane_axi_hp_arid    [0:HP_LANES-1];
  logic [HP_ADDR_W-1:0] m_lane_axi_hp_araddr  [0:HP_LANES-1];
  logic [7:0]           m_lane_axi_hp_arlen   [0:HP_LANES-1];
  logic [HP_LANES-1:0]  m_lane_axi_hp_arvalid;
  logic [HP_LANES-1:0]  m_lane_axi_hp_arready;
  logic [HP_ID_W-1:0]   m_lane_axi_hp_rid     [0:HP_LANES-1];
  logic [HP_DATA_W-1:0] m_lane_axi_hp_rdata   [0:HP_LANES-1];
  logic [1:0]           m_lane_axi_hp_rresp   [0:HP_LANES-1];
  logic [HP_LANES-1:0]  m_lane_axi_hp_rlast;
  logic [HP_LANES-1:0]  m_lane_axi_hp_rvalid;

  // Splitter-to-lane dispatch handshake vectors.
  logic [HP_LANES-1:0]  ln_cmd_ready;
  logic [HP_LANES-1:0]  ln_cmd_fire;
  logic [HP_ID_W-1:0]   ln_cmd_id    [0:HP_LANES-1];
  logic [HP_ADDR_W-1:0] ln_cmd_addr  [0:HP_LANES-1];
  logic [7:0]           ln_cmd_len;

  // Unpacked command and splitter combinational intermediates.
  airtllm_pkg::airtllm_mem_req_t cmd_s;
  logic                 cmd_fire;
  logic                 cmd_is_modec;
  logic [6:0]           spl_lim_a;
  logic [6:0]           spl_burst_beats;
  logic [7:0]           spl_arlen_val;
  logic [15:0]          spl_next_rem;
  logic [31:0]          spl_next_beat;
  logic [HP_ADDR_W-1:0] spl_next_addr;
  logic [8:0]           spl_next_dist;
  logic                 spl_issue_go;

  logic [HP_LANES-1:0]  modea_r_beat;
  logic                 modec_r_beat;
  logic                 modec_out_fire;
  logic                 modec_mem_pop;
  logic [6:0]           modec_cnt_next;
  logic                 any_rresp_err;
  logic                 unused_signals;

  assign cmd_s            = airtllm_pkg::airtllm_mem_req_t'(i_lane_cmd_pkt);
  assign cmd_is_modec     = (cmd_s.ps_mode == airtllm_pkg::PS_MODE_C_HP0);
  assign o_lane_cmd_ready = rst_released_q && (!i_sw_soft_rst) && (spl_state_q == S_SPL_IDLE);
  assign cmd_fire         = i_lane_cmd_valid && o_lane_cmd_ready;

  // Split burst = min3(rem_beats, 64, 256 - beat[7:0]) for Mode A or 4 KiB for Mode C.
  assign spl_lim_a        = (spl_dist_q < MAX_AR_BEATS_9B) ? spl_dist_q[6:0] : MAX_AR_BEATS_7B;
  assign spl_burst_beats  = (spl_rem_beats_q < {9'd0, spl_lim_a}) ?
      spl_rem_beats_q[6:0] : spl_lim_a;
  assign spl_arlen_val    = {1'b0, spl_burst_beats} - 8'd1;
  assign spl_next_rem     = spl_rem_beats_q - {9'd0, spl_burst_beats};
  assign spl_next_beat    = spl_cur_beat_q + {25'd0, spl_burst_beats};
  assign spl_next_addr    = spl_cur_addr_q + {29'd0, spl_burst_beats, 4'd0};
  assign spl_next_dist    = spl_is_modec_q ?
      (SUBPAGE_BEATS - {1'b0, spl_next_addr[11:4]}) :
      (SUBPAGE_BEATS - {1'b0, spl_next_beat[7:0]});

  assign spl_issue_go     = (spl_state_q == S_SPL_ISSUE) &&
      (spl_is_modec_q ? ln_cmd_ready[0] : (&ln_cmd_ready));

  assign ln_cmd_len       = spl_arlen_val;
  assign ln_cmd_fire[0]   = spl_issue_go;
  assign ln_cmd_fire[1]   = spl_issue_go && (!spl_is_modec_q);
  assign ln_cmd_fire[2]   = spl_issue_go && (!spl_is_modec_q);
  assign ln_cmd_fire[3]   = spl_issue_go && (!spl_is_modec_q);

  assign ln_cmd_id[0]     = spl_is_modec_q ? airtllm_pkg::MODEC_ARID : airtllm_pkg::MODEA_ARID;
  assign ln_cmd_id[1]     = airtllm_pkg::MODEA_ARID;
  assign ln_cmd_id[2]     = airtllm_pkg::MODEA_ARID;
  assign ln_cmd_id[3]     = airtllm_pkg::MODEA_ARID;

  assign ln_cmd_addr[0]   = spl_is_modec_q ?
      spl_cur_addr_q : airtllm_pkg::modea_hp_addr(spl_sb_base_q, spl_cur_beat_q, 2'd0);
  assign ln_cmd_addr[1]   = airtllm_pkg::modea_hp_addr(spl_sb_base_q, spl_cur_beat_q, 2'd1);
  assign ln_cmd_addr[2]   = airtllm_pkg::modea_hp_addr(spl_sb_base_q, spl_cur_beat_q, 2'd2);
  assign ln_cmd_addr[3]   = airtllm_pkg::modea_hp_addr(spl_sb_base_q, spl_cur_beat_q, 2'd3);

  // Stage-2 local reset leaf (breaks reset-tree fanout into this leaf module).
  (* CLOCK_BUFFER_TYPE = "NONE", shreg_extract = "no" *)
  logic local_rst_n_q;

  always_ff @(posedge i_clk) begin
    if (!i_rst_n) begin
      local_rst_n_q <= 1'b0;
    end else begin
      local_rst_n_q <= 1'b1;
    end
  end

  // 4x identical 3-state 8-OS HP read lane micro-FSMs.
  genvar k;
  generate
    for (k = 0; k < HP_LANES; k++) begin : gen_hp_lane
      (* fsm_encoding = "one_hot" *)
      lane_fsm_e ln_state_q;
      logic [3:0] ln_os_cnt_q;
      logic       ln_ar_valid_q;

      logic [HP_ID_W-1:0]   ln_ar_id_q;
      logic [HP_ADDR_W-1:0] ln_ar_addr_q;
      logic [7:0]           ln_ar_len_q;

      logic       ln_ar_fire;
      logic       ln_r_last_fire;
      logic [3:0] ln_os_cnt_next;

      assign ln_cmd_ready[k] = (ln_state_q == S_LN_IDLE) && (ln_os_cnt_q < LANE_MAX_OS);
      assign ln_ar_fire      = ln_ar_valid_q && m_lane_axi_hp_arready[k];
      assign ln_r_last_fire  = m_lane_axi_hp_rvalid[k] && m_lane_axi_hp_rlast[k];

      always_comb begin
        ln_os_cnt_next = ln_os_cnt_q;
        if (ln_ar_fire && (!ln_r_last_fire)) begin
          ln_os_cnt_next = ln_os_cnt_q + 4'd1;
        end else if ((!ln_ar_fire) && ln_r_last_fire) begin
          ln_os_cnt_next = ln_os_cnt_q - 4'd1;
        end
      end

      always_ff @(posedge i_clk) begin
        if (!local_rst_n_q) begin
          ln_state_q    <= S_LN_IDLE;
          ln_os_cnt_q   <= '0;
          ln_ar_valid_q <= 1'b0;
        end else if (i_sw_soft_rst) begin
          ln_state_q    <= S_LN_IDLE;
          ln_os_cnt_q   <= '0;
          ln_ar_valid_q <= 1'b0;
        end else begin
          ln_os_cnt_q <= ln_os_cnt_next;
          case (ln_state_q)
            S_LN_IDLE: begin
              if (ln_cmd_fire[k]) begin
                ln_ar_valid_q <= 1'b1;
                ln_state_q    <= S_LN_AR;
              end
            end
            S_LN_AR: begin
              if (ln_ar_fire) begin
                ln_ar_valid_q <= 1'b0;
                if (ln_os_cnt_next < LANE_MAX_OS) begin
                  ln_state_q <= S_LN_IDLE;
                end else begin
                  ln_state_q <= S_LN_WAIT;
                end
              end
            end
            S_LN_WAIT: begin
              if (ln_os_cnt_next < LANE_MAX_OS) begin
                ln_state_q <= S_LN_IDLE;
              end
            end
            default: begin
              ln_state_q <= S_LN_IDLE;
            end
          endcase
        end
      end

      // rtl-quality: allow sequential-block-without-reset -- valid-gated AR channel registers
      always_ff @(posedge i_clk) begin
        if (ln_cmd_fire[k]) begin
          ln_ar_id_q   <= ln_cmd_id[k];
          ln_ar_addr_q <= ln_cmd_addr[k];
          ln_ar_len_q  <= ln_cmd_len;
        end
      end

      assign m_lane_axi_hp_arid[k]    = ln_ar_id_q;
      assign m_lane_axi_hp_araddr[k]  = ln_ar_addr_q;
      assign m_lane_axi_hp_arlen[k]   = ln_ar_len_q;
      assign m_lane_axi_hp_arvalid[k] = ln_ar_valid_q;
    end
  endgenerate

  // HP0 R channel demux by ARID: MODEC_ARID -> LUTRAM FIFO, MODEA_ARID -> lane 0 BRAM.
  assign modec_r_beat    = m_lane_axi_hp_rvalid[0] &&
      (m_lane_axi_hp_rid[0] == airtllm_pkg::MODEC_ARID);
  assign modea_r_beat[0] = m_lane_axi_hp_rvalid[0] &&
      (m_lane_axi_hp_rid[0] == airtllm_pkg::MODEA_ARID);
  assign modea_r_beat[1] = m_lane_axi_hp_rvalid[1];
  assign modea_r_beat[2] = m_lane_axi_hp_rvalid[2];
  assign modea_r_beat[3] = m_lane_axi_hp_rvalid[3];

  assign any_rresp_err   =
      (m_lane_axi_hp_rvalid[0] && (m_lane_axi_hp_rresp[0] != AXI_RESP_OKAY)) ||
      (m_lane_axi_hp_rvalid[1] && (m_lane_axi_hp_rresp[1] != AXI_RESP_OKAY)) ||
      (m_lane_axi_hp_rvalid[2] && (m_lane_axi_hp_rresp[2] != AXI_RESP_OKAY)) ||
      (m_lane_axi_hp_rvalid[3] && (m_lane_axi_hp_rresp[3] != AXI_RESP_OKAY));

  assign modec_out_fire  = modec_out_valid_q && m_axis_modec_tready;
  assign modec_mem_pop   = (modec_cnt_q != 7'd0) && ((!modec_out_valid_q) || modec_out_fire);
  assign modec_cnt_next  = modec_cnt_q +
      (modec_r_beat ? 7'd1 : 7'd0) - (modec_mem_pop ? 7'd1 : 7'd0);

  // Splitter, BRAM write pointer, and Mode C FIFO control sequential block.
  always_ff @(posedge i_clk) begin
    if (!local_rst_n_q) begin
      rst_released_q    <= 1'b0;
      spl_state_q       <= S_SPL_IDLE;
      lane_wr_en_q      <= '0;
      for (int i = 0; i < HP_LANES; i++) begin
        lane_wr_ptr_q[i] <= '0;
      end
      rd_err_q          <= 1'b0;
      modec_wr_ptr_q    <= '0;
      modec_rd_ptr_q    <= '0;
      modec_cnt_q       <= '0;
      modec_out_valid_q <= 1'b0;
    end else if (i_sw_soft_rst) begin
      rst_released_q    <= 1'b0;
      spl_state_q       <= S_SPL_IDLE;
      lane_wr_en_q      <= '0;
      for (int i = 0; i < HP_LANES; i++) begin
        lane_wr_ptr_q[i] <= '0;
      end
      rd_err_q          <= 1'b0;
      modec_wr_ptr_q    <= '0;
      modec_rd_ptr_q    <= '0;
      modec_cnt_q       <= '0;
      modec_out_valid_q <= 1'b0;
    end else begin
      rst_released_q <= 1'b1;
      if (any_rresp_err) begin
        rd_err_q <= 1'b1;
      end

      // 3-state ar_16k_splitter with head-of-line write fence block.
      case (spl_state_q)
        S_SPL_IDLE: begin
          if (cmd_fire && (cmd_s.num_beats != 16'd0)) begin
            if (cmd_s.need_fence && i_wr_fence_active) begin
              spl_state_q <= S_SPL_FENCE_WAIT;
            end else begin
              spl_state_q <= S_SPL_ISSUE;
            end
          end
        end
        S_SPL_FENCE_WAIT: begin
          if (!i_wr_fence_active) begin
            spl_state_q <= S_SPL_ISSUE;
          end
        end
        S_SPL_ISSUE: begin
          if (spl_issue_go && (spl_next_rem == 16'd0)) begin
            spl_state_q <= S_SPL_IDLE;
          end
        end
        default: begin
          spl_state_q <= S_SPL_IDLE;
        end
      endcase

      // Registered BRAM write strobes and per-lane sequential write pointers.
      for (int i = 0; i < HP_LANES; i++) begin
        lane_wr_en_q[i] <= modea_r_beat[i];
        if (modea_r_beat[i]) begin
          lane_wr_ptr_q[i] <= lane_wr_ptr_q[i] + 9'd1;
        end
      end

      // Mode C isolated FIFO control pointers and registered output valid.
      modec_cnt_q <= modec_cnt_next;
      if (modec_r_beat) begin
        modec_wr_ptr_q <= modec_wr_ptr_q + 6'd1;
      end
      if (modec_mem_pop) begin
        modec_rd_ptr_q    <= modec_rd_ptr_q + 6'd1;
        modec_out_valid_q <= 1'b1;
      end else if (modec_out_fire) begin
        modec_out_valid_q <= 1'b0;
      end
    end
  end

  // Reset-free splitter metadata, BRAM write data pipes, and Mode C LUTRAM storage.
  // rtl-quality: allow sequential-block-without-reset -- datapath, metadata, and LUTRAM FIFO
  always_ff @(posedge i_clk) begin
    if (cmd_fire) begin
      spl_is_modec_q  <= cmd_is_modec;
      spl_rem_beats_q <= cmd_s.num_beats;
      spl_sb_base_q   <= {cmd_s.base_addr[HP_ADDR_W-1:14], 14'd0};
      spl_cur_beat_q  <= {24'd0, cmd_s.base_addr[13:6]};
      spl_cur_addr_q  <= cmd_s.base_addr;
      spl_dist_q      <= cmd_is_modec ?
          (SUBPAGE_BEATS - {1'b0, cmd_s.base_addr[11:4]}) :
          (SUBPAGE_BEATS - {1'b0, cmd_s.base_addr[13:6]});
    end else if (spl_issue_go) begin
      spl_rem_beats_q <= spl_next_rem;
      spl_cur_beat_q  <= spl_next_beat;
      spl_cur_addr_q  <= spl_next_addr;
      spl_dist_q      <= spl_next_dist;
    end

    for (int i = 0; i < HP_LANES; i++) begin
      if (modea_r_beat[i]) begin
        lane_wr_addr_q[i] <= lane_wr_ptr_q[i];
        lane_wr_data_q[i] <= m_lane_axi_hp_rdata[i];
      end
    end

    if (modec_r_beat) begin
      modec_fifo_mem[modec_wr_ptr_q] <= m_lane_axi_hp_rdata[0];
    end
    if (modec_mem_pop) begin
      modec_out_data_q <= modec_fifo_mem[modec_rd_ptr_q];
    end
  end

  // BRAM write outputs and Mode C AXIS outputs (all registered).
  assign o_lane0_wr_en        = lane_wr_en_q[0];
  assign o_lane0_wr_addr      = lane_wr_addr_q[0];
  assign o_lane0_wr_data      = lane_wr_data_q[0];
  assign o_lane1_wr_en        = lane_wr_en_q[1];
  assign o_lane1_wr_addr      = lane_wr_addr_q[1];
  assign o_lane1_wr_data      = lane_wr_data_q[1];
  assign o_lane2_wr_en        = lane_wr_en_q[2];
  assign o_lane2_wr_addr      = lane_wr_addr_q[2];
  assign o_lane2_wr_data      = lane_wr_data_q[2];
  assign o_lane3_wr_en        = lane_wr_en_q[3];
  assign o_lane3_wr_addr      = lane_wr_addr_q[3];
  assign o_lane3_wr_data      = lane_wr_data_q[3];
  assign o_lane_wr_pulse      = lane_wr_en_q;
  assign o_lane_rd_err        = rd_err_q;
  assign m_axis_modec_tvalid  = modec_out_valid_q;
  assign m_axis_modec_tdata   = modec_out_data_q;

  // Map per-lane arrays to HP0 read channels.
  assign m_axi_hp0_rd_arid        = m_lane_axi_hp_arid[0];
  assign m_axi_hp0_rd_araddr      = m_lane_axi_hp_araddr[0];
  assign m_axi_hp0_rd_arlen       = m_lane_axi_hp_arlen[0];
  assign m_axi_hp0_rd_arsize      = AXI_SIZE_16B;
  assign m_axi_hp0_rd_arburst     = AXI_BURST_INCR;
  assign m_axi_hp0_rd_arlock      = 1'b0;
  assign m_axi_hp0_rd_arcache     = AXI_CACHE_MOD;
  assign m_axi_hp0_rd_arprot      = 3'b000;
  assign m_axi_hp0_rd_arqos       = 4'b0000;
  assign m_axi_hp0_rd_arvalid     = m_lane_axi_hp_arvalid[0];
  assign m_axi_hp0_rd_rready      = 1'b1;
  assign m_lane_axi_hp_arready[0] = m_axi_hp0_rd_arready;
  assign m_lane_axi_hp_rid[0]     = m_axi_hp0_rd_rid;
  assign m_lane_axi_hp_rdata[0]   = m_axi_hp0_rd_rdata;
  assign m_lane_axi_hp_rresp[0]   = m_axi_hp0_rd_rresp;
  assign m_lane_axi_hp_rlast[0]   = m_axi_hp0_rd_rlast;
  assign m_lane_axi_hp_rvalid[0]  = m_axi_hp0_rd_rvalid;

  // Map HP1 (read active, AW/W tied idle, bready = 1'b1).
  assign m_axi_hp1_awid           = '0;
  assign m_axi_hp1_awaddr         = '0;
  assign m_axi_hp1_awlen          = '0;
  assign m_axi_hp1_awsize         = AXI_SIZE_16B;
  assign m_axi_hp1_awburst        = AXI_BURST_INCR;
  assign m_axi_hp1_awlock         = 1'b0;
  assign m_axi_hp1_awcache        = '0;
  assign m_axi_hp1_awprot         = '0;
  assign m_axi_hp1_awqos          = '0;
  assign m_axi_hp1_awvalid        = 1'b0;
  assign m_axi_hp1_wdata          = '0;
  assign m_axi_hp1_wstrb          = '0;
  assign m_axi_hp1_wlast          = 1'b0;
  assign m_axi_hp1_wvalid         = 1'b0;
  assign m_axi_hp1_bready         = 1'b1;
  assign m_axi_hp1_arid           = m_lane_axi_hp_arid[1];
  assign m_axi_hp1_araddr         = m_lane_axi_hp_araddr[1];
  assign m_axi_hp1_arlen          = m_lane_axi_hp_arlen[1];
  assign m_axi_hp1_arsize         = AXI_SIZE_16B;
  assign m_axi_hp1_arburst        = AXI_BURST_INCR;
  assign m_axi_hp1_arlock         = 1'b0;
  assign m_axi_hp1_arcache        = AXI_CACHE_MOD;
  assign m_axi_hp1_arprot         = 3'b000;
  assign m_axi_hp1_arqos          = 4'b0000;
  assign m_axi_hp1_arvalid        = m_lane_axi_hp_arvalid[1];
  assign m_axi_hp1_rready         = 1'b1;
  assign m_lane_axi_hp_arready[1] = m_axi_hp1_arready;
  assign m_lane_axi_hp_rid[1]     = m_axi_hp1_rid;
  assign m_lane_axi_hp_rdata[1]   = m_axi_hp1_rdata;
  assign m_lane_axi_hp_rresp[1]   = m_axi_hp1_rresp;
  assign m_lane_axi_hp_rlast[1]   = m_axi_hp1_rlast;
  assign m_lane_axi_hp_rvalid[1]  = m_axi_hp1_rvalid;

  // Map HP2 (read active, AW/W tied idle, bready = 1'b1).
  assign m_axi_hp2_awid           = '0;
  assign m_axi_hp2_awaddr         = '0;
  assign m_axi_hp2_awlen          = '0;
  assign m_axi_hp2_awsize         = AXI_SIZE_16B;
  assign m_axi_hp2_awburst        = AXI_BURST_INCR;
  assign m_axi_hp2_awlock         = 1'b0;
  assign m_axi_hp2_awcache        = '0;
  assign m_axi_hp2_awprot         = '0;
  assign m_axi_hp2_awqos          = '0;
  assign m_axi_hp2_awvalid        = 1'b0;
  assign m_axi_hp2_wdata          = '0;
  assign m_axi_hp2_wstrb          = '0;
  assign m_axi_hp2_wlast          = 1'b0;
  assign m_axi_hp2_wvalid         = 1'b0;
  assign m_axi_hp2_bready         = 1'b1;
  assign m_axi_hp2_arid           = m_lane_axi_hp_arid[2];
  assign m_axi_hp2_araddr         = m_lane_axi_hp_araddr[2];
  assign m_axi_hp2_arlen          = m_lane_axi_hp_arlen[2];
  assign m_axi_hp2_arsize         = AXI_SIZE_16B;
  assign m_axi_hp2_arburst        = AXI_BURST_INCR;
  assign m_axi_hp2_arlock         = 1'b0;
  assign m_axi_hp2_arcache        = AXI_CACHE_MOD;
  assign m_axi_hp2_arprot         = 3'b000;
  assign m_axi_hp2_arqos          = 4'b0000;
  assign m_axi_hp2_arvalid        = m_lane_axi_hp_arvalid[2];
  assign m_axi_hp2_rready         = 1'b1;
  assign m_lane_axi_hp_arready[2] = m_axi_hp2_arready;
  assign m_lane_axi_hp_rid[2]     = m_axi_hp2_rid;
  assign m_lane_axi_hp_rdata[2]   = m_axi_hp2_rdata;
  assign m_lane_axi_hp_rresp[2]   = m_axi_hp2_rresp;
  assign m_lane_axi_hp_rlast[2]   = m_axi_hp2_rlast;
  assign m_lane_axi_hp_rvalid[2]  = m_axi_hp2_rvalid;

  // Map HP3 (read active, AW/W tied idle, bready = 1'b1).
  assign m_axi_hp3_awid           = '0;
  assign m_axi_hp3_awaddr         = '0;
  assign m_axi_hp3_awlen          = '0;
  assign m_axi_hp3_awsize         = AXI_SIZE_16B;
  assign m_axi_hp3_awburst        = AXI_BURST_INCR;
  assign m_axi_hp3_awlock         = 1'b0;
  assign m_axi_hp3_awcache        = '0;
  assign m_axi_hp3_awprot         = '0;
  assign m_axi_hp3_awqos          = '0;
  assign m_axi_hp3_awvalid        = 1'b0;
  assign m_axi_hp3_wdata          = '0;
  assign m_axi_hp3_wstrb          = '0;
  assign m_axi_hp3_wlast          = 1'b0;
  assign m_axi_hp3_wvalid         = 1'b0;
  assign m_axi_hp3_bready         = 1'b1;
  assign m_axi_hp3_arid           = m_lane_axi_hp_arid[3];
  assign m_axi_hp3_araddr         = m_lane_axi_hp_araddr[3];
  assign m_axi_hp3_arlen          = m_lane_axi_hp_arlen[3];
  assign m_axi_hp3_arsize         = AXI_SIZE_16B;
  assign m_axi_hp3_arburst        = AXI_BURST_INCR;
  assign m_axi_hp3_arlock         = 1'b0;
  assign m_axi_hp3_arcache        = AXI_CACHE_MOD;
  assign m_axi_hp3_arprot         = 3'b000;
  assign m_axi_hp3_arqos          = 4'b0000;
  assign m_axi_hp3_arvalid        = m_lane_axi_hp_arvalid[3];
  assign m_axi_hp3_rready         = 1'b1;
  assign m_lane_axi_hp_arready[3] = m_axi_hp3_arready;
  assign m_lane_axi_hp_rid[3]     = m_axi_hp3_rid;
  assign m_lane_axi_hp_rdata[3]   = m_axi_hp3_rdata;
  assign m_lane_axi_hp_rresp[3]   = m_axi_hp3_rresp;
  assign m_lane_axi_hp_rlast[3]   = m_axi_hp3_rlast;
  assign m_lane_axi_hp_rvalid[3]  = m_axi_hp3_rvalid;

  // Tie unused idle-channel inputs and command metadata cleanly.
  /* verilator lint_off UNUSEDSIGNAL */
  assign unused_signals = &{
    1'b0,
    cmd_s.dest_tag,
    cmd_s.hub_aux_dest,
    cmd_s.is_scheme_a_boot,
    cmd_s.req_id,
    cmd_s.reserved_req,
    m_lane_axi_hp_rid[1],
    m_lane_axi_hp_rid[2],
    m_lane_axi_hp_rid[3],
    m_axi_hp1_awready,
    m_axi_hp1_wready,
    m_axi_hp1_bid,
    m_axi_hp1_bresp,
    m_axi_hp1_bvalid,
    m_axi_hp2_awready,
    m_axi_hp2_wready,
    m_axi_hp2_bid,
    m_axi_hp2_bresp,
    m_axi_hp2_bvalid,
    m_axi_hp3_awready,
    m_axi_hp3_wready,
    m_axi_hp3_bid,
    m_axi_hp3_bresp,
    m_axi_hp3_bvalid
  };
  /* verilator lint_on UNUSEDSIGNAL */
endmodule
