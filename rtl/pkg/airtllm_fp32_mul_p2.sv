// 2-cycle pipelined, reset-free IEEE-754 RNE FP32 multiplier (II=1, 2 DSP48E2, FTZ).
// RTL_STRUCTURE: behavioral
// RTL_CHILD_INSTANCE_SITES: 0
module airtllm_fp32_mul_p2 (
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic        i_clk,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic        i_op_valid,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic [31:0] i_op_a,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic [31:0] i_op_b,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  output logic        o_prod_valid_q,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  output logic [31:0] o_prod_fp32_q
);
  localparam bit [7:0]  EXP_ZERO     = 8'h00;
  localparam bit [7:0]  EXP_INF_NAN  = 8'hFF;
  localparam bit [8:0]  EXP_UF_P0    = 9'd127;
  localparam bit [8:0]  EXP_UF_P1    = 9'd126;
  localparam bit [8:0]  EXP_OF_P0    = 9'd382;
  localparam bit [8:0]  EXP_OF_P1    = 9'd381;
  localparam bit [22:0] FRAC_ZERO    = 23'd0;

  // Stage 1 combinational unpack, special flags, and speculative p0/p1 exponent precompute.
  logic        sign_a;
  logic        sign_b;
  logic [7:0]  exp_a;
  logic [7:0]  exp_b;
  logic [22:0] frac_a;
  logic [22:0] frac_b;
  logic        a_is_zero;
  logic        b_is_zero;
  logic        a_exp_max;
  logic        b_exp_max;
  logic        a_is_nan;
  logic        b_is_nan;
  logic        a_is_inf;
  logic        b_is_inf;
  logic        s1_sign_raw;
  logic        s1_is_nan_d;
  logic        s1_is_inf_d;
  logic        s1_is_zero_d;
  logic [8:0]  s1_exp_ab;
  logic [7:0]  s1_exp_p0;
  logic [7:0]  s1_exp_p1;
  logic        s1_zero_p0;
  logic        s1_zero_p1;
  logic        s1_inf_p0;
  logic        s1_inf_p1;
  logic        s1_sign_out_d;
  logic [7:0]  s1_exp_out_p0_d;
  logic [7:0]  s1_exp_out_p1_d;
  logic        s1_frac_en_p0_d;
  logic        s1_frac_en_p1_d;

  // Mantissa unpack wires feeding the 24x17 + 24x7 DSP48E2 partial products.
  logic [23:0] mant_a_iso;
  logic [16:0] mant_b_lo_iso;
  logic [6:0]  mant_b_hi_iso;

  // Stage 1 DSP48E2 partial products (24x17 + 24x7 = 2 parallel DSP48E2, RST=0).
  (* use_dsp = "yes", direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [40:0] s1_prod_lo_q;
  (* use_dsp = "yes", direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [30:0] s1_prod_hi_q;

  // Stage 1 pre-clamped exponent/flag registers (reset-free).
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic        s1_valid_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic        s1_sign_out_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic        s1_is_nan_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [7:0]  s1_exp_out_p0_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [7:0]  s1_exp_out_p1_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic        s1_frac_en_p0_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic        s1_frac_en_p1_q;

  // Stage 2 partial-product recombination, parallel increment, and speculative exponent mux.
  logic [30:0] prod_top;
  logic        lo_sticky;
  logic        round_up_sh0;
  logic        round_up_sh1;
  logic        all_ones_sh0;
  logic        use_exp_p1;
  logic        frac_en;
  logic [22:0] prod_top_p1;
  logic [22:0] final_frac;
  logic [7:0]  final_exp;
  logic [31:0] prod_fp32_d;

  // Registered module outputs (reset-free).
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic        prod_valid_out_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [31:0] prod_fp32_out_q;

  assign o_prod_valid_q = prod_valid_out_q;
  assign o_prod_fp32_q  = prod_fp32_out_q;

  // Stage 1: unpack, split 24x24 mantissa into two DSP48E2 products, precompute p0/p1 exponents.
  assign sign_a       = i_op_a[31];
  assign sign_b       = i_op_b[31];
  assign exp_a        = i_op_a[30:23];
  assign exp_b        = i_op_b[30:23];
  assign frac_a       = i_op_a[22:0];
  assign frac_b       = i_op_b[22:0];

  assign a_is_zero    = (exp_a == EXP_ZERO);
  assign b_is_zero    = (exp_b == EXP_ZERO);
  assign a_exp_max    = (exp_a == EXP_INF_NAN);
  assign b_exp_max    = (exp_b == EXP_INF_NAN);
  assign a_is_nan     = a_exp_max && (frac_a != FRAC_ZERO);
  assign b_is_nan     = b_exp_max && (frac_b != FRAC_ZERO);
  assign a_is_inf     = a_exp_max && (frac_a == FRAC_ZERO);
  assign b_is_inf     = b_exp_max && (frac_b == FRAC_ZERO);

  assign s1_sign_raw  = sign_a ^ sign_b;
  assign s1_is_nan_d  = a_is_nan || b_is_nan || (a_is_inf && b_is_zero) ||
      (b_is_inf && a_is_zero);
  assign s1_is_inf_d  = (!s1_is_nan_d) && (a_is_inf || b_is_inf);
  assign s1_is_zero_d = (!s1_is_nan_d) && (a_is_zero || b_is_zero);

  assign s1_exp_ab    = {1'b0, exp_a} + {1'b0, exp_b};
  assign s1_exp_p0    = s1_exp_ab[7:0] - 8'd127;
  assign s1_exp_p1    = s1_exp_ab[7:0] - 8'd126;

  assign s1_zero_p0   = s1_is_zero_d || (s1_exp_ab <= EXP_UF_P0);
  assign s1_zero_p1   = s1_is_zero_d || (s1_exp_ab <= EXP_UF_P1);
  assign s1_inf_p0    = s1_is_inf_d || ((!s1_is_zero_d) && (s1_exp_ab >= EXP_OF_P0));
  assign s1_inf_p1    = s1_is_inf_d || ((!s1_is_zero_d) && (s1_exp_ab >= EXP_OF_P1));

  assign s1_sign_out_d   = s1_is_nan_d ? 1'b0 : s1_sign_raw;
  assign s1_frac_en_p0_d = (!s1_is_nan_d) && (!s1_inf_p0) && (!s1_zero_p0);
  assign s1_frac_en_p1_d = (!s1_is_nan_d) && (!s1_inf_p1) && (!s1_zero_p1);

  always_comb begin
    if (s1_is_nan_d || s1_inf_p0) begin
      s1_exp_out_p0_d = EXP_INF_NAN;
    end else if (s1_zero_p0) begin
      s1_exp_out_p0_d = EXP_ZERO;
    end else begin
      s1_exp_out_p0_d = s1_exp_p0;
    end

    if (s1_is_nan_d || s1_inf_p1) begin
      s1_exp_out_p1_d = EXP_INF_NAN;
    end else if (s1_zero_p1) begin
      s1_exp_out_p1_d = EXP_ZERO;
    end else begin
      s1_exp_out_p1_d = s1_exp_p1;
    end
  end

  assign mant_a_iso    = {1'b1, frac_a};
  assign mant_b_lo_iso = frac_b[16:0];
  assign mant_b_hi_iso = {1'b1, frac_b[22:17]};

  // rtl-quality: allow sequential-block-without-reset -- reset-free FP32 datapath pipeline
  always_ff @(posedge i_clk) begin
    s1_prod_lo_q    <= {17'd0, mant_a_iso} * {24'd0, mant_b_lo_iso};
    s1_prod_hi_q    <= {7'd0, mant_a_iso} * {24'd0, mant_b_hi_iso};
    s1_valid_q      <= i_op_valid;
    s1_sign_out_q   <= s1_sign_out_d;
    s1_is_nan_q     <= s1_is_nan_d;
    s1_exp_out_p0_q <= s1_exp_out_p0_d;
    s1_exp_out_p1_q <= s1_exp_out_p1_d;
    s1_frac_en_p0_q <= s1_frac_en_p0_d;
    s1_frac_en_p1_q <= s1_frac_en_p1_d;
  end

  // Stage 2: recombine upper 31 bits (DSP PCIN>>17), speculative +1 increment, 2:1 exp select.
  // Note: for 24x24 mantissas max product = (2^24-1)^2 < 2^48-2^24, so prod_top[30]==1 never
  // carries out of norm_frac[22:0]; final exponent is strictly s1_exp_p0 or s1_exp_p1.
  assign prod_top     = s1_prod_hi_q + {7'd0, s1_prod_lo_q[40:17]};
  assign lo_sticky    = |s1_prod_lo_q[16:0];
  assign prod_top_p1  = prod_top[29:7] + 23'd1;

  assign round_up_sh0 = prod_top[5] && (prod_top[6] || (|prod_top[4:0]) || lo_sticky);
  assign round_up_sh1 = prod_top[6] && (prod_top[7] || (|prod_top[5:0]) || lo_sticky);
  assign all_ones_sh0 = &prod_top[28:6];

  assign use_exp_p1   = prod_top[30] || (all_ones_sh0 && round_up_sh0);
  assign final_exp    = use_exp_p1 ? s1_exp_out_p1_q : s1_exp_out_p0_q;
  assign frac_en      = use_exp_p1 ? s1_frac_en_p1_q : s1_frac_en_p0_q;

  always_comb begin
    if (prod_top[30]) begin
      final_frac = round_up_sh1 ? prod_top_p1 : prod_top[29:7];
    end else if (!round_up_sh0) begin
      final_frac = prod_top[28:6];
    end else if (prod_top[6]) begin
      final_frac = {prod_top_p1[21:0], 1'b0};
    end else begin
      final_frac = {prod_top[28:7], 1'b1};
    end

    prod_fp32_d[31]    = s1_sign_out_q;
    prod_fp32_d[30:23] = final_exp;
    prod_fp32_d[22]    = s1_is_nan_q ? 1'b1 : (frac_en ? final_frac[22] : 1'b0);
    prod_fp32_d[21:0]  = frac_en ? final_frac[21:0] : 22'd0;
  end

  // rtl-quality: allow sequential-block-without-reset -- reset-free FP32 datapath pipeline
  always_ff @(posedge i_clk) begin
    prod_valid_out_q <= s1_valid_q;
    prod_fp32_out_q  <= prod_fp32_d;
  end
endmodule
