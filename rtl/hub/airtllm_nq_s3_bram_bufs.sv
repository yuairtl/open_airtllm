// Reset-free single-write-port BRAM36 (DOA_REG=1, 2c read) buffers for NormQuant Stage-3.
// RTL_STRUCTURE: behavioral
// RTL_CHILD_INSTANCE_SITES: 0
module airtllm_nq_s3_bram_bufs (
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic         i_clk,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         i_rst_n,
  // y_dly_mem: 128 x 256b SDP BRAM36 (4 x 128x64b inside 4 RAMB36E2, 2-cycle read)
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         i_y_wr_en,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic [6:0]   i_y_wr_addr,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic [255:0] i_y_wr_data,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         i_y_rd_en,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic [6:0]   i_y_rd_addr,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         o_y_rd_valid_q,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  output logic [255:0] o_y_rd_data_q,
  // sc_buf_mem: 64 x 128b SDP BRAM36 (2-bank ping-pong scales, 2 x 64x64b, 2-cycle read)
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         i_sc_wr_en,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic [5:0]   i_sc_wr_addr,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic [127:0] i_sc_wr_data,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         i_sc_rd_en,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic [5:0]   i_sc_rd_addr,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         o_sc_rd_valid_q,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  output logic [127:0] o_sc_rd_data_q,
  // q_buf_mem: 512 x 129b SDP BRAM36 (2-bank ping-pong {is_a4, 128b data}, 2-cycle read)
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         i_q_wr_en,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic [8:0]   i_q_wr_addr,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic [128:0] i_q_wr_data,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         i_q_rd_en,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic [8:0]   i_q_rd_addr,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         o_q_rd_valid_q,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  output logic [128:0] o_q_rd_data_q
);
  // Stage-2 local synchronous reset for read-valid pipeline FFs only (BRAMs remain reset-free).
  (* CLOCK_BUFFER_TYPE = "NONE", shreg_extract = "no" *)
  logic local_rst_n_q;
  logic [1:0] y_rd_vpipe_q;
  logic [1:0] sc_rd_vpipe_q;
  logic [1:0] q_rd_vpipe_q;

  // y_dly_mem: 4 x (128 x 64b) SDP BRAM36 columns (RSTRAM=0, RSTREG=0, DOA_REG=1, credit-safe).
  (* ram_style = "block", rw_addr_collision = "no" *)
  logic [63:0] y_col_a_mem [0:127];
  (* ram_style = "block", rw_addr_collision = "no" *)
  logic [63:0] y_col_b_mem [0:127];
  (* ram_style = "block", rw_addr_collision = "no" *)
  logic [63:0] y_col_c_mem [0:127];
  (* ram_style = "block", rw_addr_collision = "no" *)
  logic [63:0] y_col_d_mem [0:127];

  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [63:0] y_a_s1_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [63:0] y_a_s2_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [63:0] y_b_s1_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [63:0] y_b_s2_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [63:0] y_c_s1_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [63:0] y_c_s2_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [63:0] y_d_s1_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [63:0] y_d_s2_q;

  // sc_buf_mem: 2 x (64 x 64b) SDP BRAM36 columns (RSTRAM=0, RSTREG=0, DOA_REG=1, ping-pong).
  (* ram_style = "block", rw_addr_collision = "no" *)
  logic [63:0] sc_col_lo_mem [0:63];
  (* ram_style = "block", rw_addr_collision = "no" *)
  logic [63:0] sc_col_hi_mem [0:63];

  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [63:0] sc_lo_s1_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [63:0] sc_lo_s2_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [63:0] sc_hi_s1_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [63:0] sc_hi_s2_q;

  // q_buf_mem: 2 SDP BRAM36 columns (512 x 64b + 512 x 65b, DOA_REG=1, wr-before-rd safe).
  (* ram_style = "block", rw_addr_collision = "no" *)
  logic [63:0] q_col_lo_mem [0:511];
  (* ram_style = "block", rw_addr_collision = "no" *)
  logic [64:0] q_col_hi_mem [0:511];

  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [63:0] q_lo_s1_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [63:0] q_lo_s2_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [64:0] q_hi_s1_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [64:0] q_hi_s2_q;

  // Stage-2 local reset FF.
  // rtl-quality: allow sequential-block-without-reset -- Stage-2 synchronous reset register
  always_ff @(posedge i_clk) begin
    local_rst_n_q <= i_rst_n;
  end

  // Control read-valid pipelines with Stage-2 local synchronous reset.
  always_ff @(posedge i_clk) begin
    if (!local_rst_n_q) begin
      y_rd_vpipe_q  <= 2'b00;
      sc_rd_vpipe_q <= 2'b00;
      q_rd_vpipe_q  <= 2'b00;
    end else begin
      y_rd_vpipe_q  <= {y_rd_vpipe_q[0], i_y_rd_en};
      sc_rd_vpipe_q <= {sc_rd_vpipe_q[0], i_sc_rd_en};
      q_rd_vpipe_q  <= {q_rd_vpipe_q[0], i_q_rd_en};
    end
  end

  // Isolated single-write-port SDP BRAM36 for y_dly_mem (DOA_REG=1).
  // rtl-quality: allow sequential-block-without-reset -- reset-free BRAM36 y_dly_mem with DOA_REG=1
  always_ff @(posedge i_clk) begin
    if (i_y_wr_en) begin
      y_col_a_mem[i_y_wr_addr] <= i_y_wr_data[63:0];
      y_col_b_mem[i_y_wr_addr] <= i_y_wr_data[127:64];
      y_col_c_mem[i_y_wr_addr] <= i_y_wr_data[191:128];
      y_col_d_mem[i_y_wr_addr] <= i_y_wr_data[255:192];
    end

    y_a_s1_q <= y_col_a_mem[i_y_rd_addr];
    y_a_s2_q <= y_a_s1_q;
    y_b_s1_q <= y_col_b_mem[i_y_rd_addr];
    y_b_s2_q <= y_b_s1_q;
    y_c_s1_q <= y_col_c_mem[i_y_rd_addr];
    y_c_s2_q <= y_c_s1_q;
    y_d_s1_q <= y_col_d_mem[i_y_rd_addr];
    y_d_s2_q <= y_d_s1_q;
  end

  // Isolated single-write-port SDP BRAM36 for sc_buf_mem (DOA_REG=1).
  // rtl-quality: allow sequential-block-without-reset -- reset-free BRAM36 sc_buf_mem DOA_REG=1
  always_ff @(posedge i_clk) begin
    if (i_sc_wr_en) begin
      sc_col_lo_mem[i_sc_wr_addr] <= i_sc_wr_data[63:0];
      sc_col_hi_mem[i_sc_wr_addr] <= i_sc_wr_data[127:64];
    end

    sc_lo_s1_q <= sc_col_lo_mem[i_sc_rd_addr];
    sc_lo_s2_q <= sc_lo_s1_q;
    sc_hi_s1_q <= sc_col_hi_mem[i_sc_rd_addr];
    sc_hi_s2_q <= sc_hi_s1_q;
  end

  // Isolated single-write-port SDP BRAM36 for q_buf_mem (DOA_REG=1).
  // rtl-quality: allow sequential-block-without-reset -- reset-free BRAM36 q_buf_mem with DOA_REG=1
  always_ff @(posedge i_clk) begin
    if (i_q_wr_en) begin
      q_col_lo_mem[i_q_wr_addr] <= i_q_wr_data[63:0];
      q_col_hi_mem[i_q_wr_addr] <= i_q_wr_data[128:64];
    end

    q_lo_s1_q <= q_col_lo_mem[i_q_rd_addr];
    q_lo_s2_q <= q_lo_s1_q;
    q_hi_s1_q <= q_col_hi_mem[i_q_rd_addr];
    q_hi_s2_q <= q_hi_s1_q;
  end

  assign o_y_rd_valid_q  = y_rd_vpipe_q[1];
  assign o_y_rd_data_q   = {y_d_s2_q, y_c_s2_q, y_b_s2_q, y_a_s2_q};
  assign o_sc_rd_valid_q = sc_rd_vpipe_q[1];
  assign o_sc_rd_data_q  = {sc_hi_s2_q, sc_lo_s2_q};
  assign o_q_rd_valid_q  = q_rd_vpipe_q[1];
  assign o_q_rd_data_q   = {q_hi_s2_q, q_lo_s2_q};
endmodule
