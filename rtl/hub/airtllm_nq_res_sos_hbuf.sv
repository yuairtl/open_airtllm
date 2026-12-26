// Reset-free 4-BRAM36 (512x256b) ping-pong h_buf with DOA_REG=1 (2-cycle read latency).
// RTL_STRUCTURE: behavioral
// RTL_CHILD_INSTANCE_SITES: 0
module airtllm_nq_res_sos_hbuf (
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic         i_clk,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic         i_wr_en,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic [8:0]   i_wr_addr,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic [255:0] i_wr_data,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic         i_rd_en,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic [8:0]   i_rd_addr,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  output logic         o_rd_valid_q,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  output logic [255:0] o_rd_data_q
);
  // Four 512x64b SDP RAMB36E2 banks (exact 4.0 BRAM36, RSTRAM=0, RSTREG=0, ping-pong safe).
  (* ram_style = "block", rw_addr_collision = "no" *)
  logic [63:0] hbuf_c0_mem [0:511];
  (* ram_style = "block", rw_addr_collision = "no" *)
  logic [63:0] hbuf_c1_mem [0:511];
  (* ram_style = "block", rw_addr_collision = "no" *)
  logic [63:0] hbuf_c2_mem [0:511];
  (* ram_style = "block", rw_addr_collision = "no" *)
  logic [63:0] hbuf_c3_mem [0:511];

  // Stage-1 BRAM output latches and Stage-2 hard DOA_REG=1 output registers.
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [63:0] c0_s1_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [63:0] c1_s1_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [63:0] c2_s1_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [63:0] c3_s1_q;

  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [63:0] c0_s2_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [63:0] c1_s2_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [63:0] c2_s2_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [63:0] c3_s2_q;

  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [1:0]  rd_valid_pipe_q;

  assign o_rd_valid_q = rd_valid_pipe_q[1];
  assign o_rd_data_q  = {c3_s2_q, c2_s2_q, c1_s2_q, c0_s2_q};

  // Single-write-port BRAM36 column 0.
  // rtl-quality: allow sequential-block-without-reset -- reset-free BRAM36 SDP DOA_REG=1
  always_ff @(posedge i_clk) begin
    if (i_wr_en) begin
      hbuf_c0_mem[i_wr_addr] <= i_wr_data[63:0];
    end
    c0_s1_q <= hbuf_c0_mem[i_rd_addr];
    c0_s2_q <= c0_s1_q;
  end

  // Single-write-port BRAM36 column 1.
  // rtl-quality: allow sequential-block-without-reset -- reset-free BRAM36 SDP DOA_REG=1
  always_ff @(posedge i_clk) begin
    if (i_wr_en) begin
      hbuf_c1_mem[i_wr_addr] <= i_wr_data[127:64];
    end
    c1_s1_q <= hbuf_c1_mem[i_rd_addr];
    c1_s2_q <= c1_s1_q;
  end

  // Single-write-port BRAM36 column 2.
  // rtl-quality: allow sequential-block-without-reset -- reset-free BRAM36 SDP DOA_REG=1
  always_ff @(posedge i_clk) begin
    if (i_wr_en) begin
      hbuf_c2_mem[i_wr_addr] <= i_wr_data[191:128];
    end
    c2_s1_q <= hbuf_c2_mem[i_rd_addr];
    c2_s2_q <= c2_s1_q;
  end

  // Single-write-port BRAM36 column 3.
  // rtl-quality: allow sequential-block-without-reset -- reset-free BRAM36 SDP DOA_REG=1
  always_ff @(posedge i_clk) begin
    if (i_wr_en) begin
      hbuf_c3_mem[i_wr_addr] <= i_wr_data[255:192];
    end
    c3_s1_q <= hbuf_c3_mem[i_rd_addr];
    c3_s2_q <= c3_s1_q;
  end

  // 2-cycle aligned read-valid pipeline.
  // rtl-quality: allow sequential-block-without-reset -- reset-free BRAM read-valid pipe
  always_ff @(posedge i_clk) begin
    rd_valid_pipe_q <= {rd_valid_pipe_q[0], i_rd_en};
  end
endmodule
