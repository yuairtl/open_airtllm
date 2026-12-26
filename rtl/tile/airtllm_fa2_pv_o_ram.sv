// Isolated 2-bank single-write-port SDP RAMB36E2 (128x64b each, DOA_REG=1) O-acc RAM for PV.
// RTL_STRUCTURE: behavioral
// RTL_CHILD_INSTANCE_SITES: 0
module airtllm_fa2_pv_o_ram (
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic        i_clk,
  // Single write port per bank (reset-free SDP RAMB36E2, 2.0 BRAM36/tile)
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic        i_wr_en,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic [6:0]  i_wr_addr,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic [63:0] i_wr_b0,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic [63:0] i_wr_b1,
  // 2-cycle registered read port (DOA_REG=1, RSTRAM=0, RSTREG=0)
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic [6:0]  i_rd_addr,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  output logic [63:0] o_rd_b0_q,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  output logic [63:0] o_rd_b1_q
);
  // 2 explicit 1D 128x64b SDP RAMB36E2 banks (2.0 BRAM36/tile; wr_addr != rd_addr by 15c offset).
  (* ram_style = "block", rw_addr_collision = "no" *)
  logic [63:0] o_bank0_mem [0:127];
  (* ram_style = "block", rw_addr_collision = "no" *)
  logic [63:0] o_bank1_mem [0:127];

  // Stage-1 BRAM output latch and Stage-2 DOA_REG=1 output register (reset-free, NO keep).
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [63:0] rd_s1_b0_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [63:0] rd_s1_b1_q;

  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [63:0] rd_s2_b0_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [63:0] rd_s2_b1_q;

  // Isolated single-write-port SDP BRAM update and DOA_REG=1 2-stage read (reset-free).
  // rtl-quality: allow sequential-block-without-reset -- reset-free SDP BRAM with DOA_REG=1
  always_ff @(posedge i_clk) begin
    if (i_wr_en) begin
      o_bank0_mem[i_wr_addr] <= i_wr_b0;
      o_bank1_mem[i_wr_addr] <= i_wr_b1;
    end
    rd_s1_b0_q <= o_bank0_mem[i_rd_addr];
    rd_s1_b1_q <= o_bank1_mem[i_rd_addr];
    rd_s2_b0_q <= rd_s1_b0_q;
    rd_s2_b1_q <= rd_s1_b1_q;
  end

  assign o_rd_b0_q = rd_s2_b0_q;
  assign o_rd_b1_q = rd_s2_b1_q;
endmodule
