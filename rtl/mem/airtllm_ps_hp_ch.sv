// Structural wiring wrapper for 10.0-BRAM PS-DDR4 4xHP Mode A and Mode C frontend.
// RTL_STRUCTURE: wiring
// RTL_CHILD_INSTANCE_SITES: 5
module airtllm_ps_hp_ch (
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic         i_clk,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic         i_rst_n,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         i_sw_soft_rst,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic [39:0]  i_ch2_base,
  // CH2 Tile read request, 512b return, 512b write, and write barrier
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         i_ch2_rd_req_valid,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         o_ch2_rd_req_ready,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic [95:0]  i_ch2_rd_req_pkt,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         o_ch2_rd_ret_valid,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         i_ch2_rd_ret_ready,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [511:0] o_ch2_rd_ret_data,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         o_ch2_rd_ret_last,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         i_ch2_wr_valid,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         o_ch2_wr_ready,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic [39:0]  i_ch2_wr_addr,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic [15:0]  i_ch2_wr_len,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic [511:0] i_ch2_wr_data,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         i_ch2_wr_last,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         i_ch2_wr_is_kv,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [1:0]   o_ch2_wr_done_evt,
  // VecHub read request, 256b return, 128b OCM write, and write barrier
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         i_hub_rd_req_valid,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         o_hub_rd_req_ready,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic [95:0]  i_hub_rd_req_pkt,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         o_hub_rd_ret_valid,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         i_hub_rd_ret_ready,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [255:0] o_hub_rd_ret_data,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         o_hub_rd_ret_last,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         s_axis_hub_wr_tvalid,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         s_axis_hub_wr_tready,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic [127:0] s_axis_hub_wr_tdata,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         s_axis_hub_wr_tlast,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [1:0]   o_hub_wr_done_evt,
  // PS HP0 full-duplex 128b AXI4 master
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [5:0]   m_axi_hp0_awid,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [39:0]  m_axi_hp0_awaddr,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [7:0]   m_axi_hp0_awlen,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [2:0]   m_axi_hp0_awsize,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [1:0]   m_axi_hp0_awburst,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         m_axi_hp0_awlock,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [3:0]   m_axi_hp0_awcache,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [2:0]   m_axi_hp0_awprot,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [3:0]   m_axi_hp0_awqos,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         m_axi_hp0_awvalid,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         m_axi_hp0_awready,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [127:0] m_axi_hp0_wdata,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [15:0]  m_axi_hp0_wstrb,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         m_axi_hp0_wlast,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         m_axi_hp0_wvalid,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         m_axi_hp0_wready,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic [5:0]   m_axi_hp0_bid,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic [1:0]   m_axi_hp0_bresp,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         m_axi_hp0_bvalid,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         m_axi_hp0_bready,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [5:0]   m_axi_hp0_arid,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [39:0]  m_axi_hp0_araddr,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [7:0]   m_axi_hp0_arlen,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [2:0]   m_axi_hp0_arsize,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [1:0]   m_axi_hp0_arburst,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         m_axi_hp0_arlock,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [3:0]   m_axi_hp0_arcache,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [2:0]   m_axi_hp0_arprot,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [3:0]   m_axi_hp0_arqos,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         m_axi_hp0_arvalid,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         m_axi_hp0_arready,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic [5:0]   m_axi_hp0_rid,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic [127:0] m_axi_hp0_rdata,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic [1:0]   m_axi_hp0_rresp,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         m_axi_hp0_rlast,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         m_axi_hp0_rvalid,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         m_axi_hp0_rready,
  // PS HP1 128b AXI4 master (AW/W tied idle, bready = 1'b1)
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
  // PS HP2 128b AXI4 master (AW/W tied idle, bready = 1'b1)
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
  // PS HP3 128b AXI4 master (AW/W tied idle, bready = 1'b1)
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
  // Internal read controller <-> read lanes command and status wires.
  logic         ctrl_lane_cmd_valid;
  logic         ctrl_lane_cmd_ready;
  logic [95:0]  ctrl_lane_cmd_pkt;
  logic [3:0]   lanes_wr_pulse;
  logic         lanes_rd_err;

  // Internal Mode C isolated 128b AXIS channel.
  logic         m_lanes_axis_modec_tvalid;
  logic         m_lanes_axis_modec_tready;
  logic [127:0] m_lanes_axis_modec_tdata;

  // Internal BRAM bank write and read connections.
  logic         lanes_bram0_wr_en;
  logic [8:0]   lanes_bram0_wr_addr;
  logic [127:0] lanes_bram0_wr_data;
  logic         lanes_bram1_wr_en;
  logic [8:0]   lanes_bram1_wr_addr;
  logic [127:0] lanes_bram1_wr_data;
  logic         lanes_bram2_wr_en;
  logic [8:0]   lanes_bram2_wr_addr;
  logic [127:0] lanes_bram2_wr_data;
  logic         lanes_bram3_wr_en;
  logic [8:0]   lanes_bram3_wr_addr;
  logic [127:0] lanes_bram3_wr_data;
  logic         ctrl_bram_rd_en;
  logic [8:0]   ctrl_bram_rd_addr;
  logic [511:0] bank_rd_data_q;

  // Internal write fence wire.
  logic         wreng_fence_active;

  // Internal HP0 read-only AXI4 channels (lanes -> join).
  logic [5:0]   m_lanes_axi_hp0_arid;
  logic [39:0]  m_lanes_axi_hp0_araddr;
  logic [7:0]   m_lanes_axi_hp0_arlen;
  logic [2:0]   m_lanes_axi_hp0_arsize;
  logic [1:0]   m_lanes_axi_hp0_arburst;
  logic         m_lanes_axi_hp0_arlock;
  logic [3:0]   m_lanes_axi_hp0_arcache;
  logic [2:0]   m_lanes_axi_hp0_arprot;
  logic [3:0]   m_lanes_axi_hp0_arqos;
  logic         m_lanes_axi_hp0_arvalid;
  logic         m_lanes_axi_hp0_arready;
  logic [5:0]   m_lanes_axi_hp0_rid;
  logic [127:0] m_lanes_axi_hp0_rdata;
  logic [1:0]   m_lanes_axi_hp0_rresp;
  logic         m_lanes_axi_hp0_rlast;
  logic         m_lanes_axi_hp0_rvalid;
  logic         m_lanes_axi_hp0_rready;

  // Internal HP0 write-only AXI4 channels (wr_eng -> join).
  logic [5:0]   m_wreng_axi_hp0_awid;
  logic [39:0]  m_wreng_axi_hp0_awaddr;
  logic [7:0]   m_wreng_axi_hp0_awlen;
  logic [2:0]   m_wreng_axi_hp0_awsize;
  logic [1:0]   m_wreng_axi_hp0_awburst;
  logic         m_wreng_axi_hp0_awlock;
  logic [3:0]   m_wreng_axi_hp0_awcache;
  logic [2:0]   m_wreng_axi_hp0_awprot;
  logic [3:0]   m_wreng_axi_hp0_awqos;
  logic         m_wreng_axi_hp0_awvalid;
  logic         m_wreng_axi_hp0_awready;
  logic [127:0] m_wreng_axi_hp0_wdata;
  logic [15:0]  m_wreng_axi_hp0_wstrb;
  logic         m_wreng_axi_hp0_wlast;
  logic         m_wreng_axi_hp0_wvalid;
  logic         m_wreng_axi_hp0_wready;
  logic [5:0]   m_wreng_axi_hp0_bid;
  logic [1:0]   m_wreng_axi_hp0_bresp;
  logic         m_wreng_axi_hp0_bvalid;
  logic         m_wreng_axi_hp0_bready;

  airtllm_ps_rd_ctrl u_ps_rd_ctrl (
    .i_clk               (i_clk),
    .i_rst_n             (i_rst_n),
    .i_sw_soft_rst       (i_sw_soft_rst),
    .i_ch2_base          (i_ch2_base),
    .i_ch2_rd_req_valid  (i_ch2_rd_req_valid),
    .o_ch2_rd_req_ready  (o_ch2_rd_req_ready),
    .i_ch2_rd_req_pkt    (i_ch2_rd_req_pkt),
    .o_ch2_rd_ret_valid  (o_ch2_rd_ret_valid),
    .i_ch2_rd_ret_ready  (i_ch2_rd_ret_ready),
    .o_ch2_rd_ret_data   (o_ch2_rd_ret_data),
    .o_ch2_rd_ret_last   (o_ch2_rd_ret_last),
    .i_hub_rd_req_valid  (i_hub_rd_req_valid),
    .o_hub_rd_req_ready  (o_hub_rd_req_ready),
    .i_hub_rd_req_pkt    (i_hub_rd_req_pkt),
    .o_hub_rd_ret_valid  (o_hub_rd_ret_valid),
    .i_hub_rd_ret_ready  (i_hub_rd_ret_ready),
    .o_hub_rd_ret_data   (o_hub_rd_ret_data),
    .o_hub_rd_ret_last   (o_hub_rd_ret_last),
    .o_lane_cmd_valid    (ctrl_lane_cmd_valid),
    .i_lane_cmd_ready    (ctrl_lane_cmd_ready),
    .o_lane_cmd_pkt      (ctrl_lane_cmd_pkt),
    .i_lane_wr_pulse     (lanes_wr_pulse),
    .i_lane_rd_err       (lanes_rd_err),
    .s_axis_modec_tvalid (m_lanes_axis_modec_tvalid),
    .s_axis_modec_tready (m_lanes_axis_modec_tready),
    .s_axis_modec_tdata  (m_lanes_axis_modec_tdata),
    .o_bram_rd_en        (ctrl_bram_rd_en),
    .o_bram_rd_addr      (ctrl_bram_rd_addr),
    .i_bram_rd_data_q    (bank_rd_data_q)
  );

  airtllm_ps_rd_lanes u_ps_rd_lanes (
    .i_clk                (i_clk),
    .i_rst_n              (i_rst_n),
    .i_sw_soft_rst        (i_sw_soft_rst),
    .i_lane_cmd_valid     (ctrl_lane_cmd_valid),
    .o_lane_cmd_ready     (ctrl_lane_cmd_ready),
    .i_lane_cmd_pkt       (ctrl_lane_cmd_pkt),
    .i_wr_fence_active    (wreng_fence_active),
    .o_lane0_wr_en        (lanes_bram0_wr_en),
    .o_lane0_wr_addr      (lanes_bram0_wr_addr),
    .o_lane0_wr_data      (lanes_bram0_wr_data),
    .o_lane1_wr_en        (lanes_bram1_wr_en),
    .o_lane1_wr_addr      (lanes_bram1_wr_addr),
    .o_lane1_wr_data      (lanes_bram1_wr_data),
    .o_lane2_wr_en        (lanes_bram2_wr_en),
    .o_lane2_wr_addr      (lanes_bram2_wr_addr),
    .o_lane2_wr_data      (lanes_bram2_wr_data),
    .o_lane3_wr_en        (lanes_bram3_wr_en),
    .o_lane3_wr_addr      (lanes_bram3_wr_addr),
    .o_lane3_wr_data      (lanes_bram3_wr_data),
    .o_lane_wr_pulse      (lanes_wr_pulse),
    .o_lane_rd_err        (lanes_rd_err),
    .m_axis_modec_tvalid  (m_lanes_axis_modec_tvalid),
    .m_axis_modec_tready  (m_lanes_axis_modec_tready),
    .m_axis_modec_tdata   (m_lanes_axis_modec_tdata),
    .m_axi_hp0_rd_arid    (m_lanes_axi_hp0_arid),
    .m_axi_hp0_rd_araddr  (m_lanes_axi_hp0_araddr),
    .m_axi_hp0_rd_arlen   (m_lanes_axi_hp0_arlen),
    .m_axi_hp0_rd_arsize  (m_lanes_axi_hp0_arsize),
    .m_axi_hp0_rd_arburst (m_lanes_axi_hp0_arburst),
    .m_axi_hp0_rd_arlock  (m_lanes_axi_hp0_arlock),
    .m_axi_hp0_rd_arcache (m_lanes_axi_hp0_arcache),
    .m_axi_hp0_rd_arprot  (m_lanes_axi_hp0_arprot),
    .m_axi_hp0_rd_arqos   (m_lanes_axi_hp0_arqos),
    .m_axi_hp0_rd_arvalid (m_lanes_axi_hp0_arvalid),
    .m_axi_hp0_rd_arready (m_lanes_axi_hp0_arready),
    .m_axi_hp0_rd_rid     (m_lanes_axi_hp0_rid),
    .m_axi_hp0_rd_rdata   (m_lanes_axi_hp0_rdata),
    .m_axi_hp0_rd_rresp   (m_lanes_axi_hp0_rresp),
    .m_axi_hp0_rd_rlast   (m_lanes_axi_hp0_rlast),
    .m_axi_hp0_rd_rvalid  (m_lanes_axi_hp0_rvalid),
    .m_axi_hp0_rd_rready  (m_lanes_axi_hp0_rready),
    .m_axi_hp1_awid       (m_axi_hp1_awid),
    .m_axi_hp1_awaddr     (m_axi_hp1_awaddr),
    .m_axi_hp1_awlen      (m_axi_hp1_awlen),
    .m_axi_hp1_awsize     (m_axi_hp1_awsize),
    .m_axi_hp1_awburst    (m_axi_hp1_awburst),
    .m_axi_hp1_awlock     (m_axi_hp1_awlock),
    .m_axi_hp1_awcache    (m_axi_hp1_awcache),
    .m_axi_hp1_awprot     (m_axi_hp1_awprot),
    .m_axi_hp1_awqos      (m_axi_hp1_awqos),
    .m_axi_hp1_awvalid    (m_axi_hp1_awvalid),
    .m_axi_hp1_awready    (m_axi_hp1_awready),
    .m_axi_hp1_wdata      (m_axi_hp1_wdata),
    .m_axi_hp1_wstrb      (m_axi_hp1_wstrb),
    .m_axi_hp1_wlast      (m_axi_hp1_wlast),
    .m_axi_hp1_wvalid     (m_axi_hp1_wvalid),
    .m_axi_hp1_wready     (m_axi_hp1_wready),
    .m_axi_hp1_bid        (m_axi_hp1_bid),
    .m_axi_hp1_bresp      (m_axi_hp1_bresp),
    .m_axi_hp1_bvalid     (m_axi_hp1_bvalid),
    .m_axi_hp1_bready     (m_axi_hp1_bready),
    .m_axi_hp1_arid       (m_axi_hp1_arid),
    .m_axi_hp1_araddr     (m_axi_hp1_araddr),
    .m_axi_hp1_arlen      (m_axi_hp1_arlen),
    .m_axi_hp1_arsize     (m_axi_hp1_arsize),
    .m_axi_hp1_arburst    (m_axi_hp1_arburst),
    .m_axi_hp1_arlock     (m_axi_hp1_arlock),
    .m_axi_hp1_arcache    (m_axi_hp1_arcache),
    .m_axi_hp1_arprot     (m_axi_hp1_arprot),
    .m_axi_hp1_arqos      (m_axi_hp1_arqos),
    .m_axi_hp1_arvalid    (m_axi_hp1_arvalid),
    .m_axi_hp1_arready    (m_axi_hp1_arready),
    .m_axi_hp1_rid        (m_axi_hp1_rid),
    .m_axi_hp1_rdata      (m_axi_hp1_rdata),
    .m_axi_hp1_rresp      (m_axi_hp1_rresp),
    .m_axi_hp1_rlast      (m_axi_hp1_rlast),
    .m_axi_hp1_rvalid     (m_axi_hp1_rvalid),
    .m_axi_hp1_rready     (m_axi_hp1_rready),
    .m_axi_hp2_awid       (m_axi_hp2_awid),
    .m_axi_hp2_awaddr     (m_axi_hp2_awaddr),
    .m_axi_hp2_awlen      (m_axi_hp2_awlen),
    .m_axi_hp2_awsize     (m_axi_hp2_awsize),
    .m_axi_hp2_awburst    (m_axi_hp2_awburst),
    .m_axi_hp2_awlock     (m_axi_hp2_awlock),
    .m_axi_hp2_awcache    (m_axi_hp2_awcache),
    .m_axi_hp2_awprot     (m_axi_hp2_awprot),
    .m_axi_hp2_awqos      (m_axi_hp2_awqos),
    .m_axi_hp2_awvalid    (m_axi_hp2_awvalid),
    .m_axi_hp2_awready    (m_axi_hp2_awready),
    .m_axi_hp2_wdata      (m_axi_hp2_wdata),
    .m_axi_hp2_wstrb      (m_axi_hp2_wstrb),
    .m_axi_hp2_wlast      (m_axi_hp2_wlast),
    .m_axi_hp2_wvalid     (m_axi_hp2_wvalid),
    .m_axi_hp2_wready     (m_axi_hp2_wready),
    .m_axi_hp2_bid        (m_axi_hp2_bid),
    .m_axi_hp2_bresp      (m_axi_hp2_bresp),
    .m_axi_hp2_bvalid     (m_axi_hp2_bvalid),
    .m_axi_hp2_bready     (m_axi_hp2_bready),
    .m_axi_hp2_arid       (m_axi_hp2_arid),
    .m_axi_hp2_araddr     (m_axi_hp2_araddr),
    .m_axi_hp2_arlen      (m_axi_hp2_arlen),
    .m_axi_hp2_arsize     (m_axi_hp2_arsize),
    .m_axi_hp2_arburst    (m_axi_hp2_arburst),
    .m_axi_hp2_arlock     (m_axi_hp2_arlock),
    .m_axi_hp2_arcache    (m_axi_hp2_arcache),
    .m_axi_hp2_arprot     (m_axi_hp2_arprot),
    .m_axi_hp2_arqos      (m_axi_hp2_arqos),
    .m_axi_hp2_arvalid    (m_axi_hp2_arvalid),
    .m_axi_hp2_arready    (m_axi_hp2_arready),
    .m_axi_hp2_rid        (m_axi_hp2_rid),
    .m_axi_hp2_rdata      (m_axi_hp2_rdata),
    .m_axi_hp2_rresp      (m_axi_hp2_rresp),
    .m_axi_hp2_rlast      (m_axi_hp2_rlast),
    .m_axi_hp2_rvalid     (m_axi_hp2_rvalid),
    .m_axi_hp2_rready     (m_axi_hp2_rready),
    .m_axi_hp3_awid       (m_axi_hp3_awid),
    .m_axi_hp3_awaddr     (m_axi_hp3_awaddr),
    .m_axi_hp3_awlen      (m_axi_hp3_awlen),
    .m_axi_hp3_awsize     (m_axi_hp3_awsize),
    .m_axi_hp3_awburst    (m_axi_hp3_awburst),
    .m_axi_hp3_awlock     (m_axi_hp3_awlock),
    .m_axi_hp3_awcache    (m_axi_hp3_awcache),
    .m_axi_hp3_awprot     (m_axi_hp3_awprot),
    .m_axi_hp3_awqos      (m_axi_hp3_awqos),
    .m_axi_hp3_awvalid    (m_axi_hp3_awvalid),
    .m_axi_hp3_awready    (m_axi_hp3_awready),
    .m_axi_hp3_wdata      (m_axi_hp3_wdata),
    .m_axi_hp3_wstrb      (m_axi_hp3_wstrb),
    .m_axi_hp3_wlast      (m_axi_hp3_wlast),
    .m_axi_hp3_wvalid     (m_axi_hp3_wvalid),
    .m_axi_hp3_wready     (m_axi_hp3_wready),
    .m_axi_hp3_bid        (m_axi_hp3_bid),
    .m_axi_hp3_bresp      (m_axi_hp3_bresp),
    .m_axi_hp3_bvalid     (m_axi_hp3_bvalid),
    .m_axi_hp3_bready     (m_axi_hp3_bready),
    .m_axi_hp3_arid       (m_axi_hp3_arid),
    .m_axi_hp3_araddr     (m_axi_hp3_araddr),
    .m_axi_hp3_arlen      (m_axi_hp3_arlen),
    .m_axi_hp3_arsize     (m_axi_hp3_arsize),
    .m_axi_hp3_arburst    (m_axi_hp3_arburst),
    .m_axi_hp3_arlock     (m_axi_hp3_arlock),
    .m_axi_hp3_arcache    (m_axi_hp3_arcache),
    .m_axi_hp3_arprot     (m_axi_hp3_arprot),
    .m_axi_hp3_arqos      (m_axi_hp3_arqos),
    .m_axi_hp3_arvalid    (m_axi_hp3_arvalid),
    .m_axi_hp3_arready    (m_axi_hp3_arready),
    .m_axi_hp3_rid        (m_axi_hp3_rid),
    .m_axi_hp3_rdata      (m_axi_hp3_rdata),
    .m_axi_hp3_rresp      (m_axi_hp3_rresp),
    .m_axi_hp3_rlast      (m_axi_hp3_rlast),
    .m_axi_hp3_rvalid     (m_axi_hp3_rvalid),
    .m_axi_hp3_rready     (m_axi_hp3_rready)
  );

  airtllm_ps_rd_bram_bank u_ps_rd_bram_bank (
    .i_clk           (i_clk),
    .i_lane0_wr_en   (lanes_bram0_wr_en),
    .i_lane0_wr_addr (lanes_bram0_wr_addr),
    .i_lane0_wr_data (lanes_bram0_wr_data),
    .i_lane1_wr_en   (lanes_bram1_wr_en),
    .i_lane1_wr_addr (lanes_bram1_wr_addr),
    .i_lane1_wr_data (lanes_bram1_wr_data),
    .i_lane2_wr_en   (lanes_bram2_wr_en),
    .i_lane2_wr_addr (lanes_bram2_wr_addr),
    .i_lane2_wr_data (lanes_bram2_wr_data),
    .i_lane3_wr_en   (lanes_bram3_wr_en),
    .i_lane3_wr_addr (lanes_bram3_wr_addr),
    .i_lane3_wr_data (lanes_bram3_wr_data),
    .i_rd_en         (ctrl_bram_rd_en),
    .i_rd_addr       (ctrl_bram_rd_addr),
    .o_rd_data_q     (bank_rd_data_q)
  );

  airtllm_ps_wr_eng u_ps_wr_eng (
    .i_clk                (i_clk),
    .i_rst_n              (i_rst_n),
    .i_sw_soft_rst        (i_sw_soft_rst),
    .i_ch2_base           (i_ch2_base),
    .i_ch2_wr_valid       (i_ch2_wr_valid),
    .o_ch2_wr_ready       (o_ch2_wr_ready),
    .i_ch2_wr_addr        (i_ch2_wr_addr),
    .i_ch2_wr_len         (i_ch2_wr_len),
    .i_ch2_wr_data        (i_ch2_wr_data),
    .i_ch2_wr_last        (i_ch2_wr_last),
    .i_ch2_wr_is_kv       (i_ch2_wr_is_kv),
    .o_ch2_wr_done_evt    (o_ch2_wr_done_evt),
    .s_axis_hub_wr_tvalid (s_axis_hub_wr_tvalid),
    .s_axis_hub_wr_tready (s_axis_hub_wr_tready),
    .s_axis_hub_wr_tdata  (s_axis_hub_wr_tdata),
    .s_axis_hub_wr_tlast  (s_axis_hub_wr_tlast),
    .o_hub_wr_done_evt    (o_hub_wr_done_evt),
    .o_wr_fence_active    (wreng_fence_active),
    .m_axi_hp0_wr_awid    (m_wreng_axi_hp0_awid),
    .m_axi_hp0_wr_awaddr  (m_wreng_axi_hp0_awaddr),
    .m_axi_hp0_wr_awlen   (m_wreng_axi_hp0_awlen),
    .m_axi_hp0_wr_awsize  (m_wreng_axi_hp0_awsize),
    .m_axi_hp0_wr_awburst (m_wreng_axi_hp0_awburst),
    .m_axi_hp0_wr_awlock  (m_wreng_axi_hp0_awlock),
    .m_axi_hp0_wr_awcache (m_wreng_axi_hp0_awcache),
    .m_axi_hp0_wr_awprot  (m_wreng_axi_hp0_awprot),
    .m_axi_hp0_wr_awqos   (m_wreng_axi_hp0_awqos),
    .m_axi_hp0_wr_awvalid (m_wreng_axi_hp0_awvalid),
    .m_axi_hp0_wr_awready (m_wreng_axi_hp0_awready),
    .m_axi_hp0_wr_wdata   (m_wreng_axi_hp0_wdata),
    .m_axi_hp0_wr_wstrb   (m_wreng_axi_hp0_wstrb),
    .m_axi_hp0_wr_wlast   (m_wreng_axi_hp0_wlast),
    .m_axi_hp0_wr_wvalid  (m_wreng_axi_hp0_wvalid),
    .m_axi_hp0_wr_wready  (m_wreng_axi_hp0_wready),
    .m_axi_hp0_wr_bid     (m_wreng_axi_hp0_bid),
    .m_axi_hp0_wr_bresp   (m_wreng_axi_hp0_bresp),
    .m_axi_hp0_wr_bvalid  (m_wreng_axi_hp0_bvalid),
    .m_axi_hp0_wr_bready  (m_wreng_axi_hp0_bready)
  );

  airtllm_hp0_rw_join u_hp0_rw_join (
    .s_axi_hp0_wr_awid    (m_wreng_axi_hp0_awid),
    .s_axi_hp0_wr_awaddr  (m_wreng_axi_hp0_awaddr),
    .s_axi_hp0_wr_awlen   (m_wreng_axi_hp0_awlen),
    .s_axi_hp0_wr_awsize  (m_wreng_axi_hp0_awsize),
    .s_axi_hp0_wr_awburst (m_wreng_axi_hp0_awburst),
    .s_axi_hp0_wr_awlock  (m_wreng_axi_hp0_awlock),
    .s_axi_hp0_wr_awcache (m_wreng_axi_hp0_awcache),
    .s_axi_hp0_wr_awprot  (m_wreng_axi_hp0_awprot),
    .s_axi_hp0_wr_awqos   (m_wreng_axi_hp0_awqos),
    .s_axi_hp0_wr_awvalid (m_wreng_axi_hp0_awvalid),
    .s_axi_hp0_wr_awready (m_wreng_axi_hp0_awready),
    .s_axi_hp0_wr_wdata   (m_wreng_axi_hp0_wdata),
    .s_axi_hp0_wr_wstrb   (m_wreng_axi_hp0_wstrb),
    .s_axi_hp0_wr_wlast   (m_wreng_axi_hp0_wlast),
    .s_axi_hp0_wr_wvalid  (m_wreng_axi_hp0_wvalid),
    .s_axi_hp0_wr_wready  (m_wreng_axi_hp0_wready),
    .s_axi_hp0_wr_bid     (m_wreng_axi_hp0_bid),
    .s_axi_hp0_wr_bresp   (m_wreng_axi_hp0_bresp),
    .s_axi_hp0_wr_bvalid  (m_wreng_axi_hp0_bvalid),
    .s_axi_hp0_wr_bready  (m_wreng_axi_hp0_bready),
    .s_axi_hp0_rd_arid    (m_lanes_axi_hp0_arid),
    .s_axi_hp0_rd_araddr  (m_lanes_axi_hp0_araddr),
    .s_axi_hp0_rd_arlen   (m_lanes_axi_hp0_arlen),
    .s_axi_hp0_rd_arsize  (m_lanes_axi_hp0_arsize),
    .s_axi_hp0_rd_arburst (m_lanes_axi_hp0_arburst),
    .s_axi_hp0_rd_arlock  (m_lanes_axi_hp0_arlock),
    .s_axi_hp0_rd_arcache (m_lanes_axi_hp0_arcache),
    .s_axi_hp0_rd_arprot  (m_lanes_axi_hp0_arprot),
    .s_axi_hp0_rd_arqos   (m_lanes_axi_hp0_arqos),
    .s_axi_hp0_rd_arvalid (m_lanes_axi_hp0_arvalid),
    .s_axi_hp0_rd_arready (m_lanes_axi_hp0_arready),
    .s_axi_hp0_rd_rid     (m_lanes_axi_hp0_rid),
    .s_axi_hp0_rd_rdata   (m_lanes_axi_hp0_rdata),
    .s_axi_hp0_rd_rresp   (m_lanes_axi_hp0_rresp),
    .s_axi_hp0_rd_rlast   (m_lanes_axi_hp0_rlast),
    .s_axi_hp0_rd_rvalid  (m_lanes_axi_hp0_rvalid),
    .s_axi_hp0_rd_rready  (m_lanes_axi_hp0_rready),
    .m_axi_hp0_awid       (m_axi_hp0_awid),
    .m_axi_hp0_awaddr     (m_axi_hp0_awaddr),
    .m_axi_hp0_awlen      (m_axi_hp0_awlen),
    .m_axi_hp0_awsize     (m_axi_hp0_awsize),
    .m_axi_hp0_awburst    (m_axi_hp0_awburst),
    .m_axi_hp0_awlock     (m_axi_hp0_awlock),
    .m_axi_hp0_awcache    (m_axi_hp0_awcache),
    .m_axi_hp0_awprot     (m_axi_hp0_awprot),
    .m_axi_hp0_awqos      (m_axi_hp0_awqos),
    .m_axi_hp0_awvalid    (m_axi_hp0_awvalid),
    .m_axi_hp0_awready    (m_axi_hp0_awready),
    .m_axi_hp0_wdata      (m_axi_hp0_wdata),
    .m_axi_hp0_wstrb      (m_axi_hp0_wstrb),
    .m_axi_hp0_wlast      (m_axi_hp0_wlast),
    .m_axi_hp0_wvalid     (m_axi_hp0_wvalid),
    .m_axi_hp0_wready     (m_axi_hp0_wready),
    .m_axi_hp0_bid        (m_axi_hp0_bid),
    .m_axi_hp0_bresp      (m_axi_hp0_bresp),
    .m_axi_hp0_bvalid     (m_axi_hp0_bvalid),
    .m_axi_hp0_bready     (m_axi_hp0_bready),
    .m_axi_hp0_arid       (m_axi_hp0_arid),
    .m_axi_hp0_araddr     (m_axi_hp0_araddr),
    .m_axi_hp0_arlen      (m_axi_hp0_arlen),
    .m_axi_hp0_arsize     (m_axi_hp0_arsize),
    .m_axi_hp0_arburst    (m_axi_hp0_arburst),
    .m_axi_hp0_arlock     (m_axi_hp0_arlock),
    .m_axi_hp0_arcache    (m_axi_hp0_arcache),
    .m_axi_hp0_arprot     (m_axi_hp0_arprot),
    .m_axi_hp0_arqos      (m_axi_hp0_arqos),
    .m_axi_hp0_arvalid    (m_axi_hp0_arvalid),
    .m_axi_hp0_arready    (m_axi_hp0_arready),
    .m_axi_hp0_rid        (m_axi_hp0_rid),
    .m_axi_hp0_rdata      (m_axi_hp0_rdata),
    .m_axi_hp0_rresp      (m_axi_hp0_rresp),
    .m_axi_hp0_rlast      (m_axi_hp0_rlast),
    .m_axi_hp0_rvalid     (m_axi_hp0_rvalid),
    .m_axi_hp0_rready     (m_axi_hp0_rready)
  );
endmodule
