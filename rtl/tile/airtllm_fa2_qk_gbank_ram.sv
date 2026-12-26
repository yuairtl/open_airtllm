// 2 XOR-swizzled 256x64b BRAM36 group banks (DOA_REG=1) for F-Compact 1x FA-2 QK dot.
// RTL_STRUCTURE: behavioral
// RTL_CHILD_INSTANCE_SITES: 0
module airtllm_fa2_qk_gbank_ram (
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic        i_clk,
  // Registered static GQA mode flag from u_core
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic        i_cfg_gqa_hi,
  // Write port driven directly by registered Stage-4 outputs of u_i21_fp32
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic        i_wr_en,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic [3:0]  i_wr_slot,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic        i_wr_tsub,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic [2:0]  i_wr_pair,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic        i_wr_sub_hi,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic [63:0] i_wr_p0,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic [63:0] i_wr_p1,
  // Narrow read controls from u_core 9-phase launcher
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic        i_rd_en,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic [3:0]  i_rd_slot,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic [3:0]  i_rd_g,
  // Raw 2-cycle DOA_REG=1 bank words back to u_core un-swizzle
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  output logic [63:0] o_gbank0_s2_q,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  output logic [63:0] o_gbank1_s2_q
);
  localparam int unsigned GBANK_DEPTH = 256;

  // 2 explicit single-write-port 256x64b BRAM36 group banks (DOA_REG=1, RSTRAM=0, RSTREG=0).
  (* ram_style = "block", rw_addr_collision = "no" *)
  logic [63:0] gbank0_ram [0:GBANK_DEPTH-1];
  (* ram_style = "block", rw_addr_collision = "no" *)
  logic [63:0] gbank1_ram [0:GBANK_DEPTH-1];

  // Stage-1 BRAM output latches and Stage-2 DOA_REG=1 registers (NO keep attribute).
  (* direct_reset = "no", extract_reset = "no" *)
  logic [63:0] gbank0_s1_q;
  (* direct_reset = "no", extract_reset = "no" *)
  logic [63:0] gbank1_s1_q;
  (* direct_reset = "no", extract_reset = "no" *)
  logic [63:0] gbank0_s2_q;
  (* direct_reset = "no", extract_reset = "no" *)
  logic [63:0] gbank1_s2_q;

  logic [7:0]  wr_addr;
  logic [63:0] wr_d0;
  logic [63:0] wr_d1;

  logic [7:0]  rd_addr0;
  logic [7:0]  rd_addr1;

  // XOR-swizzled write address & lane routing (GQA<=2: 2-tok slot; GQA>2: 1-tok 4-head slot).
  always_comb begin
    if (!i_cfg_gqa_hi) begin
      wr_addr = {i_wr_slot, i_wr_tsub, i_wr_pair};
      wr_d0   = i_wr_tsub ? i_wr_p1 : i_wr_p0;
      wr_d1   = i_wr_tsub ? i_wr_p0 : i_wr_p1;
    end else begin
      wr_addr = {i_wr_slot, i_wr_pair, i_wr_sub_hi};
      wr_d0   = i_wr_p0;
      wr_d1   = i_wr_p1;
    end
  end

  // XOR-swizzled read address decode for conflict-free 2-bank parallel read.
  always_comb begin
    if (!i_cfg_gqa_hi) begin
      rd_addr0 = {i_rd_slot,  i_rd_g[0], i_rd_g[3:1]};
      rd_addr1 = {i_rd_slot, ~i_rd_g[0], i_rd_g[3:1]};
    end else begin
      rd_addr0 = {i_rd_slot, i_rd_g};
      rd_addr1 = {i_rd_slot, i_rd_g};
    end
  end

  // Dedicated single-write-port BRAM36 bank 0 (2-cycle DOA_REG=1 read).
  // rtl-quality: allow sequential-block-without-reset -- isolated reset-free BRAM36 bank 0
  always_ff @(posedge i_clk) begin
    if (i_wr_en) begin
      gbank0_ram[wr_addr] <= wr_d0;
    end
    if (i_rd_en) begin
      gbank0_s1_q <= gbank0_ram[rd_addr0];
    end
    gbank0_s2_q <= gbank0_s1_q;
  end

  // Dedicated single-write-port BRAM36 bank 1 (2-cycle DOA_REG=1 read).
  // rtl-quality: allow sequential-block-without-reset -- isolated reset-free BRAM36 bank 1
  always_ff @(posedge i_clk) begin
    if (i_wr_en) begin
      gbank1_ram[wr_addr] <= wr_d1;
    end
    if (i_rd_en) begin
      gbank1_s1_q <= gbank1_ram[rd_addr1];
    end
    gbank1_s2_q <= gbank1_s1_q;
  end

  assign o_gbank0_s2_q = gbank0_s2_q;
  assign o_gbank1_s2_q = gbank1_s2_q;
endmodule
