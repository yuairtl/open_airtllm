// 4 single-write-port 16x72b BFP8 Q LUTRAM banks with 2-stage registered 4-lane MAC outputs.
// RTL_STRUCTURE: behavioral
// RTL_CHILD_INSTANCE_SITES: 0
module airtllm_fa2_q_bfp8_ram (
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic        i_clk,
  // Single quantized Q group write port ({mant_s8[63:0], emax[7:0]})
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic        i_wr_en,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic [1:0]  i_wr_head,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic [3:0]  i_wr_grp_b0,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic [3:0]  i_wr_grp_b1,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic [3:0]  i_wr_grp_b2,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic [3:0]  i_wr_grp_b3,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic        i_wr_g0_b0,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic        i_wr_g0_b2,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic [2:0]  i_wr_active_heads,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic [71:0] i_wr_word,
  // Registered read address controls from u_core (driven directly by FFs; 2-cycle read latency)
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic        i_rd_gqa_hi,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic        i_rd_sub_hi,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic [2:0]  i_rd_pair_idx,
  // Registered 4x64b signed BFP8 Q mantissa operands driving u_qk_ops 16-DSP MAC quad directly
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  output logic [63:0] o_mac_q0_q,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  output logic [63:0] o_mac_q1_q,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  output logic [63:0] o_mac_q2_q,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  output logic [63:0] o_mac_q3_q,
  // Registered 4x8b Q emax aligned with o_mac_q*_q back to u_core
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  output logic [31:0] o_mac_q_em_q
);
  // 4 conflict-free XOR-swizzled single-write-port 16x72b distributed LUTRAM banks.
  // Bank index = {head[1] ^ grp[0], head[0]}; address = {grp[3:1], grp[0]} = grp[3:0].
  (* ram_style = "distributed" *)
  logic [71:0] q_b0_ram [0:15];
  (* ram_style = "distributed" *)
  logic [71:0] q_b1_ram [0:15];
  (* ram_style = "distributed" *)
  logic [71:0] q_b2_ram [0:15];
  (* ram_style = "distributed" *)
  logic [71:0] q_b3_ram [0:15];

  // Stage-1 registered bank read outputs (reset-free, NO keep attribute on LUTRAM read FFs).
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [71:0] r_b0_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [71:0] r_b1_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [71:0] r_b2_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [71:0] r_b3_q;
  (* direct_reset = "no", extract_reset = "no" *)
  logic        r_gqa_hi_q;
  (* direct_reset = "no", extract_reset = "no" *)
  logic        r_sub_hi_q;

  // Stage-2 registered MAC operands (reset-free; isolated operator boundary into u_qk_ops).
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [71:0] rd_q0_reg_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [71:0] rd_q1_reg_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [71:0] rd_q2_reg_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [71:0] rd_q3_reg_q;

  // Combinational single-write-port XOR bank decode (clears inactive heads during h0 load).
  logic        wr_en_h0;
  logic        wr_en_h1;
  logic        wr_en_h2;
  logic        wr_en_h3;
  logic [71:0] wr_data_non_h0;
  logic [71:0] wr_data_b0;
  logic [71:0] wr_data_b2;
  logic        wr_we_b0;
  logic        wr_we_b1;
  logic        wr_we_b2;
  logic        wr_we_b3;

  logic [3:0]  rd_addr_lo;
  logic [3:0]  rd_addr_hi;
  logic [71:0] sel_q0;
  logic [71:0] sel_q1;
  logic [71:0] sel_q2;
  logic [71:0] sel_q3;

  assign wr_en_h0       = i_wr_en && (i_wr_head == 2'd0);
  assign wr_en_h1       = i_wr_en && ((i_wr_head == 2'd1) ||
                                      ((i_wr_head == 2'd0) && (i_wr_active_heads < 3'd2)));
  assign wr_en_h2       = i_wr_en && ((i_wr_head == 2'd2) ||
                                      ((i_wr_head == 2'd0) && (i_wr_active_heads < 3'd3)));
  assign wr_en_h3       = i_wr_en && ((i_wr_head == 2'd3) ||
                                      ((i_wr_head == 2'd0) && (i_wr_active_heads < 3'd4)));
  assign wr_data_non_h0 = (i_wr_head == 2'd0) ? 72'd0 : i_wr_word;
  assign wr_data_b0     = i_wr_g0_b0 ? wr_data_non_h0 : i_wr_word;
  assign wr_data_b2     = i_wr_g0_b2 ? i_wr_word : wr_data_non_h0;

  assign wr_we_b0 = i_wr_g0_b0 ? wr_en_h2 : wr_en_h0;
  assign wr_we_b1 = i_wr_g0_b0 ? wr_en_h3 : wr_en_h1;
  assign wr_we_b2 = i_wr_g0_b2 ? wr_en_h0 : wr_en_h2;
  assign wr_we_b3 = i_wr_g0_b2 ? wr_en_h1 : wr_en_h3;

  // Read addresses: GQA<=2 reads (h0,h1) at even grp (b0,b1) and odd grp (b2,b3);
  // GQA>2 reads all 4 heads at even grp (sub_hi=0) or odd grp (sub_hi=1).
  assign rd_addr_lo = {i_rd_pair_idx, i_rd_gqa_hi && i_rd_sub_hi};
  assign rd_addr_hi = {i_rd_pair_idx, (!i_rd_gqa_hi) || i_rd_sub_hi};

  always_comb begin
    if (r_gqa_hi_q && r_sub_hi_q) begin
      sel_q0 = r_b2_q;
      sel_q1 = r_b3_q;
      sel_q2 = r_b0_q;
      sel_q3 = r_b1_q;
    end else begin
      sel_q0 = r_b0_q;
      sel_q1 = r_b1_q;
      sel_q2 = r_b2_q;
      sel_q3 = r_b3_q;
    end
  end

  // 4 isolated single-write-port distributed RAM blocks (zero [Synth 8-4767], <= 86 addr FO).
  // rtl-quality: allow sequential-block-without-reset -- canonical single-write distributed RAM
  always_ff @(posedge i_clk) begin
    if (wr_we_b0) q_b0_ram[i_wr_grp_b0] <= wr_data_b0;
  end

  // rtl-quality: allow sequential-block-without-reset -- canonical single-write distributed RAM
  always_ff @(posedge i_clk) begin
    if (wr_we_b1) q_b1_ram[i_wr_grp_b1] <= wr_data_non_h0;
  end

  // rtl-quality: allow sequential-block-without-reset -- canonical single-write distributed RAM
  always_ff @(posedge i_clk) begin
    if (wr_we_b2) q_b2_ram[i_wr_grp_b2] <= wr_data_b2;
  end

  // rtl-quality: allow sequential-block-without-reset -- canonical single-write distributed RAM
  always_ff @(posedge i_clk) begin
    if (wr_we_b3) q_b3_ram[i_wr_grp_b3] <= wr_data_non_h0;
  end

  // 2-stage reset-free read pipeline (S1 raw LUTRAM capture -> S2 un-swizzled MAC operands).
  // rtl-quality: allow sequential-block-without-reset -- reset-free 2-stage Q RAM read pipeline
  always_ff @(posedge i_clk) begin
    r_b0_q     <= q_b0_ram[rd_addr_lo];
    r_b1_q     <= q_b1_ram[rd_addr_lo];
    r_b2_q     <= q_b2_ram[rd_addr_hi];
    r_b3_q     <= q_b3_ram[rd_addr_hi];
    r_gqa_hi_q <= i_rd_gqa_hi;
    r_sub_hi_q <= i_rd_sub_hi;

    rd_q0_reg_q <= sel_q0;
    rd_q1_reg_q <= sel_q1;
    rd_q2_reg_q <= sel_q2;
    rd_q3_reg_q <= sel_q3;
  end

  assign o_mac_q0_q   = rd_q0_reg_q[71:8];
  assign o_mac_q1_q   = rd_q1_reg_q[71:8];
  assign o_mac_q2_q   = rd_q2_reg_q[71:8];
  assign o_mac_q3_q   = rd_q3_reg_q[71:8];
  assign o_mac_q_em_q = {rd_q3_reg_q[7:0], rd_q2_reg_q[7:0], rd_q1_reg_q[7:0], rd_q0_reg_q[7:0]};
endmodule
