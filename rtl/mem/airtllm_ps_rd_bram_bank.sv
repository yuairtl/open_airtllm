// Reset-free 8.0-BRAM36 4x(512x128b) SDP read deskew bank for PS-DDR4 4xHP Mode A.
// RTL_STRUCTURE: behavioral
// RTL_CHILD_INSTANCE_SITES: 0
module airtllm_ps_rd_bram_bank (
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic         i_clk,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic         i_lane0_wr_en,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic [8:0]   i_lane0_wr_addr,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic [127:0] i_lane0_wr_data,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic         i_lane1_wr_en,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic [8:0]   i_lane1_wr_addr,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic [127:0] i_lane1_wr_data,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic         i_lane2_wr_en,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic [8:0]   i_lane2_wr_addr,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic [127:0] i_lane2_wr_data,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic         i_lane3_wr_en,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic [8:0]   i_lane3_wr_addr,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic [127:0] i_lane3_wr_data,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic         i_rd_en,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic [8:0]   i_rd_addr,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  output logic [511:0] o_rd_data_q
);
  localparam int unsigned BANK_DEPTH = 512;
  localparam int unsigned LANE_W     = airtllm_pkg::AXI_HP_DATA_W;

  (* ram_style = "block" *) logic [LANE_W-1:0] lane0_mem [0:BANK_DEPTH-1];
  (* ram_style = "block" *) logic [LANE_W-1:0] lane1_mem [0:BANK_DEPTH-1];
  (* ram_style = "block" *) logic [LANE_W-1:0] lane2_mem [0:BANK_DEPTH-1];
  (* ram_style = "block" *) logic [LANE_W-1:0] lane3_mem [0:BANK_DEPTH-1];

  logic [LANE_W-1:0] lane0_rd_q;
  logic [LANE_W-1:0] lane1_rd_q;
  logic [LANE_W-1:0] lane2_rd_q;
  logic [LANE_W-1:0] lane3_rd_q;

  // Four independent reset-free 512x128b SDP RAMB36E2 banks (RSTRAM/RSTREG = 0).
  // rtl-quality: allow sequential-block-without-reset -- reset-free SDP BRAM36 lane 0 bank
  always_ff @(posedge i_clk) begin
    if (i_lane0_wr_en) begin
      lane0_mem[i_lane0_wr_addr] <= i_lane0_wr_data;
    end
    if (i_rd_en) begin
      lane0_rd_q <= lane0_mem[i_rd_addr];
    end
  end

  // rtl-quality: allow sequential-block-without-reset -- reset-free SDP BRAM36 lane 1 bank
  always_ff @(posedge i_clk) begin
    if (i_lane1_wr_en) begin
      lane1_mem[i_lane1_wr_addr] <= i_lane1_wr_data;
    end
    if (i_rd_en) begin
      lane1_rd_q <= lane1_mem[i_rd_addr];
    end
  end

  // rtl-quality: allow sequential-block-without-reset -- reset-free SDP BRAM36 lane 2 bank
  always_ff @(posedge i_clk) begin
    if (i_lane2_wr_en) begin
      lane2_mem[i_lane2_wr_addr] <= i_lane2_wr_data;
    end
    if (i_rd_en) begin
      lane2_rd_q <= lane2_mem[i_rd_addr];
    end
  end

  // rtl-quality: allow sequential-block-without-reset -- reset-free SDP BRAM36 lane 3 bank
  always_ff @(posedge i_clk) begin
    if (i_lane3_wr_en) begin
      lane3_mem[i_lane3_wr_addr] <= i_lane3_wr_data;
    end
    if (i_rd_en) begin
      lane3_rd_q <= lane3_mem[i_rd_addr];
    end
  end

  assign o_rd_data_q = {lane3_rd_q, lane2_rd_q, lane1_rd_q, lane0_rd_q};
endmodule
