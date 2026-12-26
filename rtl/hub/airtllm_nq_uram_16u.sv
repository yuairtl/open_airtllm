// Reset-free 16-URAM288 (32768x128b) SDP buffer locked to CASCADE_HEIGHT=4 + OREG (5-cyc read).
// RTL_STRUCTURE: behavioral
// RTL_CHILD_INSTANCE_SITES: 0
module airtllm_nq_uram_16u (
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic         i_clk,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic         i_wr_en,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic [14:0]  i_wr_addr,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic [127:0] i_wr_data,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic         i_rd_en,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic [14:0]  i_rd_addr,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  output logic         o_rd_valid_q,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  output logic [127:0] o_rd_data_q
);
  // Four CASCADE_HEIGHT=4 URAM288 columns (4 x 4 = 16 URAM288, RST=0):
  // Bank A covers addr[14]=0 (rows 0..31), Bank B covers addr[14]=1 (rows 32..63).
  (* ram_style = "ultra", cascade_height = 4 *)
  logic [63:0] bank_a_lo_mem [0:16383];
  (* ram_style = "ultra", cascade_height = 4 *)
  logic [63:0] bank_a_hi_mem [0:16383];
  (* ram_style = "ultra", cascade_height = 4 *)
  logic [63:0] bank_b_lo_mem [0:16383];
  (* ram_style = "ultra", cascade_height = 4 *)
  logic [63:0] bank_b_hi_mem [0:16383];

  // 4-cycle per-column cascade + hard OREG pipeline stages (reset-free).
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [63:0] bank_a_lo_s1_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [63:0] bank_a_lo_s2_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [63:0] bank_a_lo_s3_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [63:0] bank_a_lo_s4_q;

  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [63:0] bank_a_hi_s1_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [63:0] bank_a_hi_s2_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [63:0] bank_a_hi_s3_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [63:0] bank_a_hi_s4_q;

  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [63:0] bank_b_lo_s1_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [63:0] bank_b_lo_s2_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [63:0] bank_b_lo_s3_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [63:0] bank_b_lo_s4_q;

  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [63:0] bank_b_hi_s1_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [63:0] bank_b_hi_s2_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [63:0] bank_b_hi_s3_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [63:0] bank_b_hi_s4_q;

  // Aligned read-valid and bank-select 5-stage pipeline (reset-free).
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [4:0]   rd_valid_pipe_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [3:0]   rd_bank_pipe_q;

  // Stage-5 registered bank-mux output register (5-cycle total URAM read latency).
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [127:0] rd_data_s5_q;

  logic         wr_bank_a_en;
  logic         wr_bank_b_en;
  logic [13:0]  wr_col_addr;
  logic [13:0]  rd_col_addr;

  assign wr_bank_a_en = i_wr_en && (!i_wr_addr[14]);
  assign wr_bank_b_en = i_wr_en && i_wr_addr[14];
  assign wr_col_addr  = i_wr_addr[13:0];
  assign rd_col_addr  = i_rd_addr[13:0];

  assign o_rd_valid_q = rd_valid_pipe_q[4];
  assign o_rd_data_q  = rd_data_s5_q;

  // rtl-quality: allow sequential-block-without-reset -- reset-free 16-URAM288 CH=4+OREG array
  always_ff @(posedge i_clk) begin
    if (wr_bank_a_en) begin
      bank_a_lo_mem[wr_col_addr] <= i_wr_data[63:0];
      bank_a_hi_mem[wr_col_addr] <= i_wr_data[127:64];
    end
    if (wr_bank_b_en) begin
      bank_b_lo_mem[wr_col_addr] <= i_wr_data[63:0];
      bank_b_hi_mem[wr_col_addr] <= i_wr_data[127:64];
    end

    bank_a_lo_s1_q <= bank_a_lo_mem[rd_col_addr];
    bank_a_lo_s2_q <= bank_a_lo_s1_q;
    bank_a_lo_s3_q <= bank_a_lo_s2_q;
    bank_a_lo_s4_q <= bank_a_lo_s3_q;

    bank_a_hi_s1_q <= bank_a_hi_mem[rd_col_addr];
    bank_a_hi_s2_q <= bank_a_hi_s1_q;
    bank_a_hi_s3_q <= bank_a_hi_s2_q;
    bank_a_hi_s4_q <= bank_a_hi_s3_q;

    bank_b_lo_s1_q <= bank_b_lo_mem[rd_col_addr];
    bank_b_lo_s2_q <= bank_b_lo_s1_q;
    bank_b_lo_s3_q <= bank_b_lo_s2_q;
    bank_b_lo_s4_q <= bank_b_lo_s3_q;

    bank_b_hi_s1_q <= bank_b_hi_mem[rd_col_addr];
    bank_b_hi_s2_q <= bank_b_hi_s1_q;
    bank_b_hi_s3_q <= bank_b_hi_s2_q;
    bank_b_hi_s4_q <= bank_b_hi_s3_q;

    rd_valid_pipe_q <= {rd_valid_pipe_q[3:0], i_rd_en};
    rd_bank_pipe_q  <= {rd_bank_pipe_q[2:0], i_rd_addr[14]};

    if (rd_bank_pipe_q[3]) begin
      rd_data_s5_q <= {bank_b_hi_s4_q, bank_b_lo_s4_q};
    end else begin
      rd_data_s5_q <= {bank_a_hi_s4_q, bank_a_lo_s4_q};
    end
  end
endmodule
