// Pipelined 8-way/16-way DAZ FP32 magnitude max tree + shared Stage-0 vector tap (<= 6 lvls).
// RTL_STRUCTURE: behavioral
// RTL_CHILD_INSTANCE_SITES: 0
module airtllm_nq_amax_pipe (
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic         i_clk,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         i_rst_n,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         i_soft_clr,
  // Registered mode select & dual source streams (muxed and DAZ-flushed in Stage 0)
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         i_in_is_gather,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         i_norm_valid,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         i_norm_bf16,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic [255:0] i_norm_vec,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         i_norm_half,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic [16:0]  i_norm_meta,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         i_gath_valid,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         i_gath_bf16,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic [255:0] i_gath_vec,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         i_gath_half,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic [16:0]  i_gath_meta,
  // Stage-0 registered DAZ-flushed vector tap (shared by y_dly_mem write & BF16 fast-path)
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         o_s0_valid_q,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         o_s0_bf16_valid_q,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  output logic [9:0]   o_s0_bf16_meta_q,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  output logic [255:0] o_s0_vec_q,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  output logic [6:0]   o_s0_y_wr_addr_q,
  // Stage-4 registered 16-element group amax output
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         o_amax16_valid_q,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  output logic [31:0]  o_amax16_fp32_q,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  output logic [16:0]  o_amax16_meta_q
);
  // Flush IEEE-754 FP32 subnormal to signed zero (matches Golden _flush_daz_vec).
  function automatic logic [31:0] fp32_flush_daz(input logic [31:0] x);
    if (x[30:23] == 8'h00) begin
      fp32_flush_daz = {x[31], 31'd0};
    end else begin
      fp32_flush_daz = x;
    end
  endfunction

  // Stage-2 local synchronous reset.
  (* CLOCK_BUFFER_TYPE = "NONE", shreg_extract = "no" *)
  logic local_rst_n_q;

  // Control pipeline valid & half flags (Stage-2 local reset).
  logic s0_valid_q;
  logic s0_bf16_valid_q;
  logic s0_half_q;
  logic s1_valid_q;
  logic s1_half_q;
  logic s2_valid_q;
  logic s2_half_q;
  logic s3_odd_valid_q;
  logic s4_valid_q;

  // Stage-0 registered DAZ-flushed 8xFP32 vector + metadata (reset-free datapath).
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [255:0] s0_vec_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [16:0]  s0_meta_q;

  // Stage-1..3 pairwise 31-bit magnitude max registers (reset-free).
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [30:0]  s1_p0_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [30:0]  s1_p1_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [30:0]  s1_p2_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [30:0]  s1_p3_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [30:0]  s2_q0_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [30:0]  s2_q1_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [30:0]  s3_m8_even_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [30:0]  s3_m8_odd_q;

  // Fixed-length 3-stage metadata alignment plain FF pipeline (reset-free, 0 short SRLs).
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [16:0]  meta_pipe_q [0:2];

  // Stage-4 16-way group amax output registers (reset-free).
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [31:0]  s4_amax16_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [16:0]  s4_meta_q;

  // Combinational single-stage 2-way comparisons (each <= 6 logic levels).
  logic         sel_valid;
  logic         sel_bf16;
  logic         sel_half;
  logic [255:0] sel_vec_raw;
  logic [255:0] sel_vec_daz;
  logic [16:0]  sel_meta;
  logic [30:0]  s0_mag_a;
  logic [30:0]  s0_mag_b;
  logic [30:0]  s0_mag_c;
  logic [30:0]  s0_mag_d;
  logic [30:0]  s0_mag_e;
  logic [30:0]  s0_mag_f;
  logic [30:0]  s0_mag_g;
  logic [30:0]  s0_mag_h;
  logic [30:0]  s1_p0_comb;
  logic [30:0]  s1_p1_comb;
  logic [30:0]  s1_p2_comb;
  logic [30:0]  s1_p3_comb;
  logic [30:0]  s2_q0_comb;
  logic [30:0]  s2_q1_comb;
  logic [30:0]  s3_m8_comb;
  logic [30:0]  s4_amax16_comb;

  // Stage-0 source select and DAZ flush (registered BEFORE any 31-bit compare!).
  assign sel_valid   = i_in_is_gather ? i_gath_valid : i_norm_valid;
  assign sel_bf16    = i_in_is_gather ? i_gath_bf16  : i_norm_bf16;
  assign sel_half    = i_in_is_gather ? i_gath_half  : i_norm_half;
  assign sel_vec_raw = i_in_is_gather ? i_gath_vec   : i_norm_vec;
  assign sel_meta    = i_in_is_gather ? i_gath_meta  : i_norm_meta;

  always_comb begin
    for (int lane = 0; lane < 8; lane = lane + 1) begin
      sel_vec_daz[lane * 32 +: 32] = fp32_flush_daz(sel_vec_raw[lane * 32 +: 32]);
    end
  end

  // Stage-1 4x pairwise 31-bit compares from pure s0_vec_q FFs.
  assign s0_mag_a   = s0_vec_q[30:0];
  assign s0_mag_b   = s0_vec_q[62:32];
  assign s0_mag_c   = s0_vec_q[94:64];
  assign s0_mag_d   = s0_vec_q[126:96];
  assign s0_mag_e   = s0_vec_q[158:128];
  assign s0_mag_f   = s0_vec_q[190:160];
  assign s0_mag_g   = s0_vec_q[222:192];
  assign s0_mag_h   = s0_vec_q[254:224];
  assign s1_p0_comb = (s0_mag_a >= s0_mag_b) ? s0_mag_a : s0_mag_b;
  assign s1_p1_comb = (s0_mag_c >= s0_mag_d) ? s0_mag_c : s0_mag_d;
  assign s1_p2_comb = (s0_mag_e >= s0_mag_f) ? s0_mag_e : s0_mag_f;
  assign s1_p3_comb = (s0_mag_g >= s0_mag_h) ? s0_mag_g : s0_mag_h;

  // Stage-2 2x pairwise 31-bit compares from pure s1_p*_q FFs.
  assign s2_q0_comb = (s1_p0_q >= s1_p1_q) ? s1_p0_q : s1_p1_q;
  assign s2_q1_comb = (s1_p2_q >= s1_p3_q) ? s1_p2_q : s1_p3_q;

  // Stage-3 8-way 31-bit compare from pure s2_q*_q FFs.
  assign s3_m8_comb = (s2_q0_q >= s2_q1_q) ? s2_q0_q : s2_q1_q;

  // Stage-4 16-way 31-bit compare from pure s3_m8_even_q / s3_m8_odd_q FFs.
  assign s4_amax16_comb = (s3_m8_odd_q >= s3_m8_even_q) ? s3_m8_odd_q : s3_m8_even_q;

  // Stage-2 local reset FF.
  // rtl-quality: allow sequential-block-without-reset -- Stage-2 synchronous reset register
  always_ff @(posedge i_clk) begin
    local_rst_n_q <= i_rst_n;
  end

  // Control pipeline valid & half registers (Stage-2 local synchronous reset).
  always_ff @(posedge i_clk) begin
    if (!local_rst_n_q) begin
      s0_valid_q      <= 1'b0;
      s0_bf16_valid_q <= 1'b0;
      s0_half_q       <= 1'b0;
      s1_valid_q      <= 1'b0;
      s1_half_q       <= 1'b0;
      s2_valid_q      <= 1'b0;
      s2_half_q       <= 1'b0;
      s3_odd_valid_q  <= 1'b0;
      s4_valid_q      <= 1'b0;
    end else if (i_soft_clr) begin
      s0_valid_q      <= 1'b0;
      s0_bf16_valid_q <= 1'b0;
      s0_half_q       <= 1'b0;
      s1_valid_q      <= 1'b0;
      s1_half_q       <= 1'b0;
      s2_valid_q      <= 1'b0;
      s2_half_q       <= 1'b0;
      s3_odd_valid_q  <= 1'b0;
      s4_valid_q      <= 1'b0;
    end else begin
      s0_valid_q      <= sel_valid && (!sel_bf16);
      s0_bf16_valid_q <= sel_valid && sel_bf16;
      s0_half_q       <= sel_half;
      s1_valid_q      <= s0_valid_q;
      s1_half_q       <= s0_half_q;
      s2_valid_q      <= s1_valid_q;
      s2_half_q       <= s1_half_q;
      s3_odd_valid_q  <= s2_valid_q && s2_half_q;
      s4_valid_q      <= s3_odd_valid_q;
    end
  end

  // Reset-free datapath and metadata pipeline registers (unconditional shift, zero wide CE).
  // rtl-quality: allow sequential-block-without-reset -- reset-free pipelined amax magnitude tree
  always_ff @(posedge i_clk) begin
    s0_vec_q  <= sel_vec_daz;
    s0_meta_q <= sel_meta;

    s1_p0_q <= s1_p0_comb;
    s1_p1_q <= s1_p1_comb;
    s1_p2_q <= s1_p2_comb;
    s1_p3_q <= s1_p3_comb;

    s2_q0_q <= s2_q0_comb;
    s2_q1_q <= s2_q1_comb;

    if (s2_valid_q && (!s2_half_q)) begin
      s3_m8_even_q <= s3_m8_comb;
    end
    s3_m8_odd_q <= s3_m8_comb;

    meta_pipe_q[0] <= s0_meta_q;
    meta_pipe_q[1] <= meta_pipe_q[0];
    meta_pipe_q[2] <= meta_pipe_q[1];

    s4_amax16_q <= {1'b0, s4_amax16_comb};
    s4_meta_q   <= meta_pipe_q[2];
  end

  assign o_s0_valid_q      = s0_valid_q;
  assign o_s0_bf16_valid_q = s0_bf16_valid_q;
  assign o_s0_bf16_meta_q  = {s0_meta_q[16:15], s0_meta_q[7:0]};
  assign o_s0_vec_q        = s0_vec_q;
  assign o_s0_y_wr_addr_q  = s0_meta_q[6:0];
  assign o_amax16_valid_q  = s4_valid_q;
  assign o_amax16_fp32_q   = s4_amax16_q;
  assign o_amax16_meta_q   = s4_meta_q;
endmodule
