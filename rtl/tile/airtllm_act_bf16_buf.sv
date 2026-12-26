// Eight-BRAM36 16-row BF16 Q/K/V activation buffer with 2:1 write mux and 2-cycle DOA_REG read.
// RTL_STRUCTURE: behavioral
// RTL_CHILD_INSTANCE_SITES: 0
module airtllm_act_bf16_buf (
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic         i_clk,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic         i_rst_n,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         i_ing_wr_en,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic [11:0]  i_ing_wr_addr,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic [127:0] i_ing_wr_data,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         i_fa2_wr_en,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic [11:0]  i_fa2_wr_addr,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic [127:0] i_fa2_wr_data,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         i_bf16_rd_en,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic [11:0]  i_bf16_rd_addr,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [127:0] o_bf16_rd_data,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         o_bf16_rd_valid
);
  localparam int unsigned MEM_DEPTH = 2048;

  // Stage-2 local synchronous reset leaf (tiny 2-FF leaf: allow merge).
  (* CLOCK_BUFFER_TYPE = "NONE", shreg_extract = "no" *)
  logic local_rst_n_q;

  /* verilator lint_off UNUSEDSIGNAL */
  logic ing_addr_bit7_unused;
  logic fa2_addr_bit7_unused;
  logic rd_addr_bit7_unused;
  /* verilator lint_on UNUSEDSIGNAL */

  logic         wr_en_mux;
  logic [10:0]  wr_addr_mux;
  logic [127:0] wr_data_mux;
  logic [10:0]  rd_addr_packed;

  (* ram_style = "block" *)
  logic [127:0] bf16_mem [0:MEM_DEPTH-1];
  logic [127:0] rd_data_d1_q;
  logic [127:0] rd_data_d2_q;
  logic         rd_valid_d1_q;
  logic         rd_valid_d2_q;

  assign ing_addr_bit7_unused = i_ing_wr_addr[7];
  assign fa2_addr_bit7_unused = i_fa2_wr_addr[7];
  assign rd_addr_bit7_unused  = i_bf16_rd_addr[7];

  // Pack {row_slot[3:0], beat_in_row[6:0]} into 2048 x 128b (8 x RAMB36E2 SDP).
  assign rd_addr_packed = {i_bf16_rd_addr[11:8], i_bf16_rd_addr[6:0]};

  always_comb begin
    if (i_fa2_wr_en) begin
      wr_en_mux   = 1'b1;
      wr_addr_mux = {i_fa2_wr_addr[11:8], i_fa2_wr_addr[6:0]};
      wr_data_mux = i_fa2_wr_data;
    end else if (i_ing_wr_en) begin
      wr_en_mux   = 1'b1;
      wr_addr_mux = {i_ing_wr_addr[11:8], i_ing_wr_addr[6:0]};
      wr_data_mux = i_ing_wr_data;
    end else begin
      wr_en_mux   = 1'b0;
      wr_addr_mux = 11'd0;
      wr_data_mux = 128'd0;
    end
  end

  // Local reset register (Stage-2 leaf).
  always_ff @(posedge i_clk) begin
    if (!i_rst_n) begin
      local_rst_n_q <= 1'b0;
    end else begin
      local_rst_n_q <= 1'b1;
    end
  end

  // Control-only reset on 2-stage read-valid pipeline (matches DOA_REG=1 read latency).
  always_ff @(posedge i_clk) begin
    if (!local_rst_n_q) begin
      rd_valid_d1_q <= 1'b0;
      rd_valid_d2_q <= 1'b0;
    end else begin
      rd_valid_d1_q <= i_bf16_rd_en;
      rd_valid_d2_q <= rd_valid_d1_q;
    end
  end

  // Reset-free BRAM36 SDP array + DOA_REG=1 output pipeline (RSTRAM/RSTREG=0).
  // rtl-quality: allow sequential-block-without-reset -- reset-free BRAM36 SDP and DOA_REG=1
  always_ff @(posedge i_clk) begin
    if (wr_en_mux) begin
      bf16_mem[wr_addr_mux] <= wr_data_mux;
    end
    if (i_bf16_rd_en) begin
      rd_data_d1_q <= bf16_mem[rd_addr_packed];
    end
    rd_data_d2_q <= rd_data_d1_q;
  end

  assign o_bf16_rd_data  = rd_data_d2_q;
  assign o_bf16_rd_valid = rd_valid_d2_q;
endmodule
