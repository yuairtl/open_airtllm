// Single-write-port distributed LUTRAM banks (2-stage decoupled reg read, 0 BRAM, 0 MUXF8).
// RTL_STRUCTURE: behavioral
// RTL_CHILD_INSTANCE_SITES: 0
module airtllm_fa2_sm_mem (
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic        i_clk,
  // Score bank write port (2 packed 16x64b distributed banks: ping-pong 2 tiles x 8 tokens)
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic        i_sc_wr_en,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic [3:0]  i_sc_wr_addr,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic [31:0] i_sc_wr_h0,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic [31:0] i_sc_wr_h1,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic [31:0] i_sc_wr_h2,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic [31:0] i_sc_wr_h3,
  // Score bank 1-lane 2-cycle registered read port (Stage 1 LUTRAM -> FF, Stage 2 4:1 -> FF)
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic [3:0]  i_sc_rd_addr,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic [1:0]  i_sc_rd_head,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  output logic [31:0] o_sc_rd_val_q,
  // Per-bank/head alpha write port (replicated 16x32b LUTRAMs for independent D1 & D2 reads)
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic        i_alpha_wr_en,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic [3:0]  i_alpha_wr_addr,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic [31:0] i_alpha_wr_data,
  // Per-bank/head emax write port (16x8b distributed LUTRAM)
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic        i_emax_wr_en,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic [3:0]  i_emax_wr_addr,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic [7:0]  i_emax_wr_data,
  // 1-lane probability write port (pq even/odd 64x16b + pf split 2x 64x32b + tok0 16x32b)
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic        i_p_wr_en,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic [1:0]  i_p_wr_bank,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic [1:0]  i_p_wr_head,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic [2:0]  i_p_wr_tok,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic [15:0] i_p_wr_q,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic [31:0] i_p_wr_fp,
  // Stage D1 quantizer 2-cycle registered read ports ({bank, head, pair} + {bank, head})
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic [5:0]  i_pq_rd_addr,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  output logic [15:0] o_pq_even_q,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  output logic [15:0] o_pq_odd_q,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic [3:0]  i_q_meta_rd_addr,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  output logic [31:0] o_q_alpha_q,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  output logic [7:0]  o_q_emax_q,
  // Stage D2 l_acc 2-cycle registered read ports ({head[1], bank, head[0], tok} + {bank, head})
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic [6:0]  i_pf_rd_addr,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  output logic [31:0] o_pf_rd_val_q,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic [3:0]  i_l_meta_rd_addr,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  output logic [31:0] o_l_alpha_q,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  output logic [31:0] o_l_tok0_q
);
  // 2 packed single-write-port score banks (16x64b RAM32M16; 0 BRAM, 0 MUXF7/F8).
  (* ram_style = "distributed" *)
  logic [63:0] score_lo_mem [0:15];
  (* ram_style = "distributed" *)
  logic [63:0] score_hi_mem [0:15];

  // 2 even/odd {exp8, m8} banks (64x16b RAM64M8; 0 BRAM, 0 MUXF7/F8).
  (* ram_style = "distributed" *)
  logic [15:0] pq_even_mem  [0:63];
  (* ram_style = "distributed" *)
  logic [15:0] pq_odd_mem   [0:63];

  // 2 head-split FP32 probability banks (64x32b RAM64M8 each; avoids 128-deep MUXF7).
  (* ram_style = "distributed" *)
  logic [31:0] pf_hlo_mem   [0:63];
  (* ram_style = "distributed" *)
  logic [31:0] pf_hhi_mem   [0:63];

  // 4 compact per-slot metadata tables (16-deep RAM32M16; 0 BRAM, 0 MUXF7/F8).
  (* ram_style = "distributed" *)
  logic [31:0] q_alpha_mem  [0:15];
  (* ram_style = "distributed" *)
  logic [31:0] l_alpha_mem  [0:15];
  (* ram_style = "distributed" *)
  logic [31:0] l_tok0_mem   [0:15];
  (* ram_style = "distributed" *)
  logic [7:0]  p_emax_mem   [0:15];

  // Stage-1 raw LUTRAM read capture registers (0 comb logic after LUTRAM, reset-free).
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [63:0] sc_lo_s1_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [63:0] sc_hi_s1_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [1:0]  sc_head_s1_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [15:0] pq_even_s1_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [15:0] pq_odd_s1_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [31:0] pf_hlo_s1_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [31:0] pf_hhi_s1_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic        pf_sel_s1_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [31:0] q_alpha_s1_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [7:0]  q_emax_s1_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [31:0] l_alpha_s1_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [31:0] l_tok0_s1_q;

  // Stage-2 registered mux/output registers (clean 300.12 MHz boundary, reset-free).
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [31:0] sc_rd_val_s2_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [15:0] pq_even_s2_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [15:0] pq_odd_s2_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [31:0] pf_rd_val_s2_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [31:0] q_alpha_s2_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [7:0]  q_emax_s2_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [31:0] l_alpha_s2_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [31:0] l_tok0_s2_q;

  logic [5:0]  pq_wr_pair_addr;
  logic [5:0]  pf_wr_sub_addr;
  logic [3:0]  p_wr_slot_addr;
  logic        pq_wr_even_en;
  logic        pq_wr_odd_en;
  logic        pf_wr_hlo_en;
  logic        pf_wr_hhi_en;
  logic        tok0_wr_en;

  assign pq_wr_pair_addr = {i_p_wr_bank, i_p_wr_head, i_p_wr_tok[2:1]};
  assign pf_wr_sub_addr  = {i_p_wr_bank, i_p_wr_head[0], i_p_wr_tok};
  assign p_wr_slot_addr  = {i_p_wr_bank, i_p_wr_head};
  assign pq_wr_even_en   = i_p_wr_en && (!i_p_wr_tok[0]);
  assign pq_wr_odd_en    = i_p_wr_en && i_p_wr_tok[0];
  assign pf_wr_hlo_en    = i_p_wr_en && (!i_p_wr_head[1]);
  assign pf_wr_hhi_en    = i_p_wr_en && i_p_wr_head[1];
  assign tok0_wr_en      = i_p_wr_en && (i_p_wr_tok == 3'd0);

  // Isolated single-write-port distributed RAM updates and 2-stage decoupled reads (reset-free).
  // rtl-quality: allow sequential-block-without-reset -- reset-free single-write LUTRAM banks
  always_ff @(posedge i_clk) begin
    if (i_sc_wr_en) begin
      score_lo_mem[i_sc_wr_addr] <= {i_sc_wr_h1, i_sc_wr_h0};
      score_hi_mem[i_sc_wr_addr] <= {i_sc_wr_h3, i_sc_wr_h2};
    end
    sc_lo_s1_q   <= score_lo_mem[i_sc_rd_addr];
    sc_hi_s1_q   <= score_hi_mem[i_sc_rd_addr];
    sc_head_s1_q <= i_sc_rd_head;
    case (sc_head_s1_q)
      2'd0:    sc_rd_val_s2_q <= sc_lo_s1_q[31:0];
      2'd1:    sc_rd_val_s2_q <= sc_lo_s1_q[63:32];
      2'd2:    sc_rd_val_s2_q <= sc_hi_s1_q[31:0];
      default: sc_rd_val_s2_q <= sc_hi_s1_q[63:32];
    endcase

    if (pq_wr_even_en) begin
      pq_even_mem[pq_wr_pair_addr] <= i_p_wr_q;
    end
    pq_even_s1_q <= pq_even_mem[i_pq_rd_addr];
    pq_even_s2_q <= pq_even_s1_q;

    if (pq_wr_odd_en) begin
      pq_odd_mem[pq_wr_pair_addr] <= i_p_wr_q;
    end
    pq_odd_s1_q <= pq_odd_mem[i_pq_rd_addr];
    pq_odd_s2_q <= pq_odd_s1_q;

    if (pf_wr_hlo_en) begin
      pf_hlo_mem[pf_wr_sub_addr] <= i_p_wr_fp;
    end
    if (pf_wr_hhi_en) begin
      pf_hhi_mem[pf_wr_sub_addr] <= i_p_wr_fp;
    end
    pf_hlo_s1_q    <= pf_hlo_mem[i_pf_rd_addr[5:0]];
    pf_hhi_s1_q    <= pf_hhi_mem[i_pf_rd_addr[5:0]];
    pf_sel_s1_q    <= i_pf_rd_addr[6];
    pf_rd_val_s2_q <= pf_sel_s1_q ? pf_hhi_s1_q : pf_hlo_s1_q;

    if (i_alpha_wr_en) begin
      q_alpha_mem[i_alpha_wr_addr] <= i_alpha_wr_data;
      l_alpha_mem[i_alpha_wr_addr] <= i_alpha_wr_data;
    end
    q_alpha_s1_q <= q_alpha_mem[i_q_meta_rd_addr];
    q_alpha_s2_q <= q_alpha_s1_q;
    l_alpha_s1_q <= l_alpha_mem[i_l_meta_rd_addr];
    l_alpha_s2_q <= l_alpha_s1_q;

    if (tok0_wr_en) begin
      l_tok0_mem[p_wr_slot_addr] <= i_p_wr_fp;
    end
    l_tok0_s1_q <= l_tok0_mem[i_l_meta_rd_addr];
    l_tok0_s2_q <= l_tok0_s1_q;

    if (i_emax_wr_en) begin
      p_emax_mem[i_emax_wr_addr] <= i_emax_wr_data;
    end
    q_emax_s1_q <= p_emax_mem[i_q_meta_rd_addr];
    q_emax_s2_q <= q_emax_s1_q;
  end

  assign o_sc_rd_val_q = sc_rd_val_s2_q;
  assign o_pq_even_q   = pq_even_s2_q;
  assign o_pq_odd_q    = pq_odd_s2_q;
  assign o_pf_rd_val_q = pf_rd_val_s2_q;
  assign o_q_alpha_q   = q_alpha_s2_q;
  assign o_q_emax_q    = q_emax_s2_q;
  assign o_l_alpha_q   = l_alpha_s2_q;
  assign o_l_tok0_q    = l_tok0_s2_q;
endmodule
