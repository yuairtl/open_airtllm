// Reset-free 16-URAM288 (16384x256b) SDP row buffer locked to CASCADE_HEIGHT=4 + OREG (5-cyc read).
// RTL_STRUCTURE: behavioral
// RTL_CHILD_INSTANCE_SITES: 0
module airtllm_nq_row_uram_16u (
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic         i_clk,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic         i_wr_en,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic [13:0]  i_wr_addr,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic [255:0] i_wr_data,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic         i_rd_en,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic [13:0]  i_rd_addr,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  output logic         o_rd_valid_q,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  output logic [255:0] o_rd_data_q
);
  // Four parallel CASCADE_HEIGHT=4 URAM288 columns (4 x 4 = 16 URAM288, 16384 x 256b, RST=0).
  (* ram_style = "ultra", cascade_height = 4 *)
  logic [63:0] col_a_mem [0:16383];
  (* ram_style = "ultra", cascade_height = 4 *)
  logic [63:0] col_b_mem [0:16383];
  (* ram_style = "ultra", cascade_height = 4 *)
  logic [63:0] col_c_mem [0:16383];
  (* ram_style = "ultra", cascade_height = 4 *)
  logic [63:0] col_d_mem [0:16383];

  // 5-cycle cascade + hard OREG pipeline stages per column (reset-free).
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [63:0] col_a_s1_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [63:0] col_a_s2_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [63:0] col_a_s3_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [63:0] col_a_s4_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [63:0] col_a_s5_q;

  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [63:0] col_b_s1_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [63:0] col_b_s2_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [63:0] col_b_s3_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [63:0] col_b_s4_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [63:0] col_b_s5_q;

  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [63:0] col_c_s1_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [63:0] col_c_s2_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [63:0] col_c_s3_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [63:0] col_c_s4_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [63:0] col_c_s5_q;

  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [63:0] col_d_s1_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [63:0] col_d_s2_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [63:0] col_d_s3_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [63:0] col_d_s4_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [63:0] col_d_s5_q;

  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [4:0]  rd_valid_pipe_q;

  assign o_rd_valid_q = rd_valid_pipe_q[4];
  assign o_rd_data_q  = {col_d_s5_q, col_c_s5_q, col_b_s5_q, col_a_s5_q};

  // rtl-quality: allow sequential-block-without-reset -- reset-free 16-URAM288 CH=4+OREG row array
  always_ff @(posedge i_clk) begin
    if (i_wr_en) begin
      col_a_mem[i_wr_addr] <= i_wr_data[63:0];
      col_b_mem[i_wr_addr] <= i_wr_data[127:64];
      col_c_mem[i_wr_addr] <= i_wr_data[191:128];
      col_d_mem[i_wr_addr] <= i_wr_data[255:192];
    end

    col_a_s1_q <= col_a_mem[i_rd_addr];
    col_a_s2_q <= col_a_s1_q;
    col_a_s3_q <= col_a_s2_q;
    col_a_s4_q <= col_a_s3_q;
    col_a_s5_q <= col_a_s4_q;

    col_b_s1_q <= col_b_mem[i_rd_addr];
    col_b_s2_q <= col_b_s1_q;
    col_b_s3_q <= col_b_s2_q;
    col_b_s4_q <= col_b_s3_q;
    col_b_s5_q <= col_b_s4_q;

    col_c_s1_q <= col_c_mem[i_rd_addr];
    col_c_s2_q <= col_c_s1_q;
    col_c_s3_q <= col_c_s2_q;
    col_c_s4_q <= col_c_s3_q;
    col_c_s5_q <= col_c_s4_q;

    col_d_s1_q <= col_d_mem[i_rd_addr];
    col_d_s2_q <= col_d_s1_q;
    col_d_s3_q <= col_d_s2_q;
    col_d_s4_q <= col_d_s3_q;
    col_d_s5_q <= col_d_s4_q;

    rd_valid_pipe_q <= {rd_valid_pipe_q[3:0], i_rd_en};
  end
endmodule
