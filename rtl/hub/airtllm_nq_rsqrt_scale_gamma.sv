// Reset-free 8-URAM288 (16384x128b) resident BF16 gamma table (CH=4+OREG, 5-cycle read).
// RTL_STRUCTURE: behavioral
// RTL_CHILD_INSTANCE_SITES: 0
module airtllm_nq_rsqrt_scale_gamma (
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic         i_clk,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic         i_wr_en,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic [13:0]  i_wr_addr,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic [127:0] i_wr_data,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic         i_rd_en,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic [13:0]  i_rd_addr,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  output logic         o_rd_valid_q,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  output logic [127:0] o_rd_data_q
);
  // Two CASCADE_HEIGHT=4 URAM288 columns (2 x 4 = 8 URAM288, 16384 x 128b, RST=0).
  (* ram_style = "ultra", cascade_height = 4 *)
  logic [63:0] gm_lo_mem [0:16383];
  (* ram_style = "ultra", cascade_height = 4 *)
  logic [63:0] gm_hi_mem [0:16383];

  // 5-cycle cascade + hard OREG pipeline stages (reset-free).
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [63:0] gm_lo_s1_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [63:0] gm_lo_s2_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [63:0] gm_lo_s3_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [63:0] gm_lo_s4_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [63:0] gm_lo_s5_q;

  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [63:0] gm_hi_s1_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [63:0] gm_hi_s2_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [63:0] gm_hi_s3_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [63:0] gm_hi_s4_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [63:0] gm_hi_s5_q;

  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [4:0]  rd_valid_pipe_q;

  assign o_rd_valid_q = rd_valid_pipe_q[4];
  assign o_rd_data_q  = {gm_hi_s5_q, gm_lo_s5_q};

  // Single-write-port 4-URAM low 64b column.
  // rtl-quality: allow sequential-block-without-reset -- reset-free 4-URAM CH=4+OREG column
  always_ff @(posedge i_clk) begin
    if (i_wr_en) begin
      gm_lo_mem[i_wr_addr] <= i_wr_data[63:0];
    end
    gm_lo_s1_q <= gm_lo_mem[i_rd_addr];
    gm_lo_s2_q <= gm_lo_s1_q;
    gm_lo_s3_q <= gm_lo_s2_q;
    gm_lo_s4_q <= gm_lo_s3_q;
    gm_lo_s5_q <= gm_lo_s4_q;
  end

  // Single-write-port 4-URAM high 64b column.
  // rtl-quality: allow sequential-block-without-reset -- reset-free 4-URAM CH=4+OREG column
  always_ff @(posedge i_clk) begin
    if (i_wr_en) begin
      gm_hi_mem[i_wr_addr] <= i_wr_data[127:64];
    end
    gm_hi_s1_q <= gm_hi_mem[i_rd_addr];
    gm_hi_s2_q <= gm_hi_s1_q;
    gm_hi_s3_q <= gm_hi_s2_q;
    gm_hi_s4_q <= gm_hi_s3_q;
    gm_hi_s5_q <= gm_hi_s4_q;
  end

  // Aligned 5-cycle read-valid pipeline.
  // rtl-quality: allow sequential-block-without-reset -- reset-free URAM read-valid pipe
  always_ff @(posedge i_clk) begin
    rd_valid_pipe_q <= {rd_valid_pipe_q[3:0], i_rd_en};
  end
endmodule
