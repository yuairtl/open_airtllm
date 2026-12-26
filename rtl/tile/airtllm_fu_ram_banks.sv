// Isolated single-write-port BRAM36 and LUTRAM storage leaf for Fused MLP and ShortConv.
// RTL_STRUCTURE: behavioral
// RTL_CHILD_INSTANCE_SITES: 0
module airtllm_fu_ram_banks (
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic        i_clk,
  // ShortConv 2-tap planar FP32 state BRAM36 banks A and B (1024 x 32b each, DOA_REG=1).
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic        i_st_a_wr_en,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic [9:0]  i_st_a_wr_addr,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic [31:0] i_st_a_wr_data,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic [9:0]  i_st_a_rd_addr,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  output logic [31:0] o_st_a_rd_data_q,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic        i_st_b_wr_en,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic [9:0]  i_st_b_wr_addr,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic [31:0] i_st_b_wr_data,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic [9:0]  i_st_b_rd_addr,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  output logic [31:0] o_st_b_rd_data_q,
  // ShortConv 3-tap BF16 kernel weight BRAM18 banks (1024 x 16b each, DOA_REG=1).
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic        i_w0_wr_en,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic [9:0]  i_w0_wr_addr,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic [15:0] i_w0_wr_data,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic        i_w1_wr_en,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic [9:0]  i_w1_wr_addr,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic [15:0] i_w1_wr_data,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic        i_w2_wr_en,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic [9:0]  i_w2_wr_addr,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic [15:0] i_w2_wr_data,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic [9:0]  i_w_rd_addr,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  output logic [15:0] o_w0_rd_data_q,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  output logic [15:0] o_w1_rd_data_q,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  output logic [15:0] o_w2_rd_data_q,
  // ShortConv C / SwiGLU Up explicit even/odd single-write LUTRAMs (32 x 32b each = 1 Kb).
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic        i_sc_c_wr_en,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic [4:0]  i_sc_c_wr_pair,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic [63:0] i_sc_c_wr_pair_data,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic [5:0]  i_sc_c_rd_idx,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  output logic [31:0] o_sc_c_rd_data_q,
  // SwiGLU Gate / ShortConv B explicit even/odd single-write LUTRAMs (32 x 32b each = 1 Kb).
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic        i_sw_g_wr_en,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic [4:0]  i_sw_g_wr_pair,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic [63:0] i_sw_g_wr_pair_data,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic [5:0]  i_sw_g_rd_idx,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  output logic [31:0] o_sw_g_rd_data_q,
  // ShortConv tile scratch LUTRAMs for bx and running MAC acc (64 x 32b each = 2 Kb).
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic        i_sc_bx_wr_en,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic [5:0]  i_sc_bx_wr_addr,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic [31:0] i_sc_bx_wr_data,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic [5:0]  i_sc_bx_rd_addr,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  output logic [31:0] o_sc_bx_rd_data_q,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic        i_sc_acc_wr_en,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic [5:0]  i_sc_acc_wr_addr,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic [31:0] i_sc_acc_wr_data,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic [5:0]  i_sc_acc_rd_addr,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  output logic [31:0] o_sc_acc_rd_data_q
);
  localparam int unsigned SC_BRAM_DEPTH = 1024;
  localparam int unsigned TILE_DEPTH    = 64;
  localparam int unsigned PAIR_DEPTH    = 32;

  // 2x RAMB36E2 planar ShortConv state banks (DOA_REG=1, RSTRAM=0, RSTREG=0).
  (* ram_style = "block", rw_addr_collision = "no" *)
  logic [31:0] st_bank_a_mem [0:SC_BRAM_DEPTH-1];
  (* ram_style = "block", rw_addr_collision = "no" *)
  logic [31:0] st_bank_b_mem [0:SC_BRAM_DEPTH-1];

  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [31:0] st_a_rd_s1_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [31:0] st_a_rd_s2_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [31:0] st_b_rd_s1_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [31:0] st_b_rd_s2_q;

  // 3x RAMB18E2 ShortConv BF16 kernel taps w0/w1/w2 (DOA_REG=1, RSTRAM=0, RSTREG=0).
  (* ram_style = "block", rw_addr_collision = "no" *)
  logic [15:0] sc_w0_mem [0:SC_BRAM_DEPTH-1];
  (* ram_style = "block", rw_addr_collision = "no" *)
  logic [15:0] sc_w1_mem [0:SC_BRAM_DEPTH-1];
  (* ram_style = "block", rw_addr_collision = "no" *)
  logic [15:0] sc_w2_mem [0:SC_BRAM_DEPTH-1];

  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [15:0] w0_rd_s1_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [15:0] w0_rd_s2_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [15:0] w1_rd_s1_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [15:0] w1_rd_s2_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [15:0] w2_rd_s1_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [15:0] w2_rd_s2_q;

  // 4x distributed LUTRAM even/odd banks (32x32b = 1 Kb each) + 2x RAMB18E2 (64x32b = 2 Kb each).
  (* ram_style = "distributed" *)
  logic [31:0] sc_c_ev_mem [0:PAIR_DEPTH-1];
  (* ram_style = "distributed" *)
  logic [31:0] sc_c_od_mem [0:PAIR_DEPTH-1];
  (* ram_style = "distributed" *)
  logic [31:0] swiglu_ev_mem [0:PAIR_DEPTH-1];
  (* ram_style = "distributed" *)
  logic [31:0] swiglu_od_mem [0:PAIR_DEPTH-1];
  (* ram_style = "block", rw_addr_collision = "no" *)
  logic [31:0] sc_bx_mem [0:TILE_DEPTH-1];
  (* ram_style = "block", rw_addr_collision = "no" *)
  logic [31:0] sc_acc_mem [0:TILE_DEPTH-1];

  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [31:0] sc_c_ev_rd_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [31:0] sc_c_od_rd_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic        sc_c_rd_sel_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [31:0] sw_g_ev_rd_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [31:0] sw_g_od_rd_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic        sw_g_rd_sel_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [31:0] sc_bx_rd_out_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [31:0] sc_acc_rd_out_q;

  assign o_st_a_rd_data_q   = st_a_rd_s2_q;
  assign o_st_b_rd_data_q   = st_b_rd_s2_q;
  assign o_w0_rd_data_q     = w0_rd_s2_q;
  assign o_w1_rd_data_q     = w1_rd_s2_q;
  assign o_w2_rd_data_q     = w2_rd_s2_q;
  assign o_sc_c_rd_data_q   = sc_c_rd_sel_q ? sc_c_od_rd_q : sc_c_ev_rd_q;
  assign o_sw_g_rd_data_q   = sw_g_rd_sel_q ? sw_g_od_rd_q : sw_g_ev_rd_q;
  assign o_sc_bx_rd_data_q  = sc_bx_rd_out_q;
  assign o_sc_acc_rd_data_q = sc_acc_rd_out_q;

  // Dedicated single-write-port blocks for state BRAMs A and B.
  // rtl-quality: allow sequential-block-without-reset -- BRAM36 SDP write port
  always_ff @(posedge i_clk) begin
    if (i_st_a_wr_en) begin
      st_bank_a_mem[i_st_a_wr_addr] <= i_st_a_wr_data;
    end
  end

  // rtl-quality: allow sequential-block-without-reset -- BRAM36 SDP write port
  always_ff @(posedge i_clk) begin
    if (i_st_b_wr_en) begin
      st_bank_b_mem[i_st_b_wr_addr] <= i_st_b_wr_data;
    end
  end

  // Dedicated 2-cycle DOA_REG=1 reads for state BRAMs A and B.
  // rtl-quality: allow sequential-block-without-reset -- BRAM36 SDP DOA_REG=1 read
  always_ff @(posedge i_clk) begin
    st_a_rd_s1_q <= st_bank_a_mem[i_st_a_rd_addr];
    st_a_rd_s2_q <= st_a_rd_s1_q;
    st_b_rd_s1_q <= st_bank_b_mem[i_st_b_rd_addr];
    st_b_rd_s2_q <= st_b_rd_s1_q;
  end

  // Dedicated single-write-port blocks for BF16 kernel tap BRAMs w0/w1/w2.
  // rtl-quality: allow sequential-block-without-reset -- BRAM18 SDP write port
  always_ff @(posedge i_clk) begin
    if (i_w0_wr_en) begin
      sc_w0_mem[i_w0_wr_addr] <= i_w0_wr_data;
    end
  end

  // rtl-quality: allow sequential-block-without-reset -- BRAM18 SDP write port
  always_ff @(posedge i_clk) begin
    if (i_w1_wr_en) begin
      sc_w1_mem[i_w1_wr_addr] <= i_w1_wr_data;
    end
  end

  // rtl-quality: allow sequential-block-without-reset -- BRAM18 SDP write port
  always_ff @(posedge i_clk) begin
    if (i_w2_wr_en) begin
      sc_w2_mem[i_w2_wr_addr] <= i_w2_wr_data;
    end
  end

  // Dedicated 2-cycle DOA_REG=1 reads for BF16 kernel tap BRAMs w0/w1/w2.
  // rtl-quality: allow sequential-block-without-reset -- BRAM18 SDP DOA_REG=1 read
  always_ff @(posedge i_clk) begin
    w0_rd_s1_q <= sc_w0_mem[i_w_rd_addr];
    w0_rd_s2_q <= w0_rd_s1_q;
    w1_rd_s1_q <= sc_w1_mem[i_w_rd_addr];
    w1_rd_s2_q <= w1_rd_s1_q;
    w2_rd_s1_q <= sc_w2_mem[i_w_rd_addr];
    w2_rd_s2_q <= w2_rd_s1_q;
  end

  // Dedicated single-write-port distributed LUTRAMs for even/odd C (or SwiGLU Up) and Gate (or B).
  // rtl-quality: allow sequential-block-without-reset -- single-write even/odd distributed LUTRAM
  always_ff @(posedge i_clk) begin
    if (i_sc_c_wr_en) begin
      sc_c_ev_mem[i_sc_c_wr_pair] <= i_sc_c_wr_pair_data[31:0];
      sc_c_od_mem[i_sc_c_wr_pair] <= i_sc_c_wr_pair_data[63:32];
    end
    sc_c_ev_rd_q  <= sc_c_ev_mem[i_sc_c_rd_idx[5:1]];
    sc_c_od_rd_q  <= sc_c_od_mem[i_sc_c_rd_idx[5:1]];
    sc_c_rd_sel_q <= i_sc_c_rd_idx[0];
  end

  // rtl-quality: allow sequential-block-without-reset -- single-write even/odd distributed LUTRAM
  always_ff @(posedge i_clk) begin
    if (i_sw_g_wr_en) begin
      swiglu_ev_mem[i_sw_g_wr_pair] <= i_sw_g_wr_pair_data[31:0];
      swiglu_od_mem[i_sw_g_wr_pair] <= i_sw_g_wr_pair_data[63:32];
    end
    sw_g_ev_rd_q  <= swiglu_ev_mem[i_sw_g_rd_idx[5:1]];
    sw_g_od_rd_q  <= swiglu_od_mem[i_sw_g_rd_idx[5:1]];
    sw_g_rd_sel_q <= i_sw_g_rd_idx[0];
  end

  // Dedicated single-write-port RAMB18E2 blocks for ShortConv bx and running MAC acc.
  // rtl-quality: allow sequential-block-without-reset -- single-write tile scratch RAMB18E2
  always_ff @(posedge i_clk) begin
    if (i_sc_bx_wr_en) begin
      sc_bx_mem[i_sc_bx_wr_addr] <= i_sc_bx_wr_data;
    end
    sc_bx_rd_out_q <= sc_bx_mem[i_sc_bx_rd_addr];
  end

  // rtl-quality: allow sequential-block-without-reset -- single-write tile scratch RAMB18E2
  always_ff @(posedge i_clk) begin
    if (i_sc_acc_wr_en) begin
      sc_acc_mem[i_sc_acc_wr_addr] <= i_sc_acc_wr_data;
    end
    sc_acc_rd_out_q <= sc_acc_mem[i_sc_acc_rd_addr];
  end
endmodule
