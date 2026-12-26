// 2-cycle pipelined, reset-free IEEE-754 RNE FP32 x BF16 multiplier (II=1, 1 DSP48E2, FTZ).
// RTL_STRUCTURE: behavioral
// RTL_CHILD_INSTANCE_SITES: 0
module airtllm_fp32_bf16_mul_1dsp (
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic        i_clk,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic        i_op_valid,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic [31:0] i_fp32_val,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic [15:0] i_bf16_val,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  output logic        o_prod_valid_q,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  output logic [31:0] o_prod_fp32_q
);
  localparam bit [7:0]  EXP_ZERO     = 8'h00;
  localparam bit [7:0]  EXP_INF_NAN  = 8'hFF;
  localparam bit [9:0]  EXP_BIAS     = 10'd127;
  localparam bit [22:0] FRAC_ZERO    = 23'd0;
  localparam bit [6:0]  BF16_ZERO_M  = 7'd0;

  localparam bit [1:0]  SPEC_NORM    = 2'd0;
  localparam bit [1:0]  SPEC_ZERO    = 2'd1;
  localparam bit [1:0]  SPEC_INF     = 2'd2;
  localparam bit [1:0]  SPEC_NAN     = 2'd3;

  // Stage 1 combinational unpack, compact special encoding, and single exponent sum.
  logic        sign_a;
  logic        sign_b;
  logic [7:0]  exp_a;
  logic [7:0]  exp_b;
  logic [22:0] frac_a;
  logic [6:0]  frac_b;
  logic        a_is_zero;
  logic        b_is_zero;
  logic        a_exp_max;
  logic        b_exp_max;
  logic        a_is_nan;
  logic        b_is_nan;
  logic        a_is_inf;
  logic        b_is_inf;
  logic        s1_is_nan;
  logic        s1_is_inf;
  logic        s1_is_zero;
  logic [1:0]  s1_spec_d;
  logic        s1_sign_d;
  logic [9:0]  s1_exp_sum_d;

  // Mantissa unpack wires feeding the 24x8 DSP48E2 product.
  logic [23:0] mant_fp32_iso;
  logic [7:0]  mant_bf16_iso;

  // Stage 1 single DSP48E2 24x8 unsigned product (registered into PREG, RST=0).
  (* use_dsp = "yes", direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [31:0] s1_prod_q;

  // Stage 1 compact metadata registers (reset-free).
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic        s1_valid_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [1:0]  s1_spec_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic        s1_sign_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [9:0]  s1_exp_sum_q;

  // Stage 2: 1-bit norm, direct RNE rounding, single exponent increment, and compact pack.
  logic [22:0] norm_frac;
  logic        round_guard;
  logic        round_sticky;
  logic        round_up;
  logic [23:0] rounded_frac;
  logic        exp_inc;
  logic [9:0]  final_exp;
  logic        exp_uf;
  logic        exp_of;
  logic        is_norm_s1;
  logic        exp_force_ff;
  logic        exp_force_zero;
  logic        frac_en;
  logic [31:0] prod_fp32_d;

  // Registered module outputs (reset-free).
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic        prod_valid_out_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [31:0] prod_fp32_out_q;

  assign o_prod_valid_q = prod_valid_out_q;
  assign o_prod_fp32_q  = prod_fp32_out_q;

  // Stage 1: unpack FP32 and BF16, encode special class, compute single biased exponent sum.
  assign sign_a        = i_fp32_val[31];
  assign sign_b        = i_bf16_val[15];
  assign exp_a         = i_fp32_val[30:23];
  assign exp_b         = i_bf16_val[14:7];
  assign frac_a        = i_fp32_val[22:0];
  assign frac_b        = i_bf16_val[6:0];

  assign a_is_zero     = (exp_a == EXP_ZERO);
  assign b_is_zero     = (exp_b == EXP_ZERO);
  assign a_exp_max     = (exp_a == EXP_INF_NAN);
  assign b_exp_max     = (exp_b == EXP_INF_NAN);
  assign a_is_nan      = a_exp_max && (frac_a != FRAC_ZERO);
  assign b_is_nan      = b_exp_max && (frac_b != BF16_ZERO_M);
  assign a_is_inf      = a_exp_max && (frac_a == FRAC_ZERO);
  assign b_is_inf      = b_exp_max && (frac_b == BF16_ZERO_M);

  assign s1_is_nan     = a_is_nan || b_is_nan || (a_is_inf && b_is_zero) ||
      (b_is_inf && a_is_zero);
  assign s1_is_inf     = (!s1_is_nan) && (a_is_inf || b_is_inf);
  assign s1_is_zero    = (!s1_is_nan) && (a_is_zero || b_is_zero);
  assign s1_sign_d     = s1_is_nan ? 1'b0 : (sign_a ^ sign_b);
  assign s1_exp_sum_d  = {2'b00, exp_a} + {2'b00, exp_b} - EXP_BIAS;

  always_comb begin
    if (s1_is_nan) begin
      s1_spec_d = SPEC_NAN;
    end else if (s1_is_inf) begin
      s1_spec_d = SPEC_INF;
    end else if (s1_is_zero) begin
      s1_spec_d = SPEC_ZERO;
    end else begin
      s1_spec_d = SPEC_NORM;
    end
  end

  assign mant_fp32_iso = {1'b1, frac_a};
  assign mant_bf16_iso = {1'b1, frac_b};

  // rtl-quality: allow sequential-block-without-reset -- reset-free FP32 datapath pipeline
  always_ff @(posedge i_clk) begin
    s1_prod_q    <= {8'd0, mant_fp32_iso} * {24'd0, mant_bf16_iso};
    s1_valid_q   <= i_op_valid;
    s1_spec_q    <= s1_spec_d;
    s1_sign_q    <= s1_sign_d;
    s1_exp_sum_q <= s1_exp_sum_d;
  end

  // Stage 2: 1-bit normalization, IEEE-754 RNE rounding, and single exponent increment.
  // For 24x8 mantissas max product = 0xFEFFFF01, so s1_prod_q[31]==1 never overflows [30:8];
  // final_exp is strictly s1_exp_sum_q + (s1_prod_q[31] || rounded_frac[23]).
  assign norm_frac      = s1_prod_q[31] ? s1_prod_q[30:8] : s1_prod_q[29:7];
  assign round_guard    = s1_prod_q[31] ? s1_prod_q[7] : s1_prod_q[6];
  assign round_sticky   = s1_prod_q[31] ? (|s1_prod_q[6:0]) : (|s1_prod_q[5:0]);
  assign round_up       = round_guard && (norm_frac[0] || round_sticky);
  assign rounded_frac   = {1'b0, norm_frac} + {23'd0, round_up};

  assign exp_inc        = s1_prod_q[31] || rounded_frac[23];
  assign final_exp      = s1_exp_sum_q + {9'd0, exp_inc};
  assign exp_uf         = final_exp[9] || (final_exp[8:0] == 9'd0);
  assign exp_of         = (!final_exp[9]) && (final_exp[8] || (final_exp[7:0] == EXP_INF_NAN));
  assign is_norm_s1     = (s1_spec_q == SPEC_NORM);
  assign exp_force_ff   = (s1_spec_q == SPEC_NAN) || (s1_spec_q == SPEC_INF) ||
      (is_norm_s1 && exp_of);
  assign exp_force_zero = (s1_spec_q == SPEC_ZERO) || (is_norm_s1 && exp_uf);
  assign frac_en        = is_norm_s1 && (!exp_uf) && (!exp_of);

  always_comb begin
    prod_fp32_d[31] = s1_sign_q;
    if (exp_force_ff) begin
      prod_fp32_d[30:23] = EXP_INF_NAN;
    end else if (exp_force_zero) begin
      prod_fp32_d[30:23] = EXP_ZERO;
    end else begin
      prod_fp32_d[30:23] = final_exp[7:0];
    end
    prod_fp32_d[22]   = (s1_spec_q == SPEC_NAN) ? 1'b1 : (frac_en ? rounded_frac[22] : 1'b0);
    prod_fp32_d[21:0] = frac_en ? rounded_frac[21:0] : 22'd0;
  end

  // rtl-quality: allow sequential-block-without-reset -- reset-free FP32 datapath pipeline
  always_ff @(posedge i_clk) begin
    prod_valid_out_q <= s1_valid_q;
    prod_fp32_out_q  <= prod_fp32_d;
  end
endmodule
