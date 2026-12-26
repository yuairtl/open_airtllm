// 2-cycle reset-free EXP2 Q9.23 range-reduction, 16b remainder CLZ, and LUTROM lookup.
// RTL_STRUCTURE: behavioral
// RTL_CHILD_INSTANCE_SITES: 0
module airtllm_fp32_exp2_prep (
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic        i_clk,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic        i_op_valid,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic [31:0] i_x_fp32,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  output logic        o_prep_valid_q,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  output logic [31:0] o_c0_fp32_q,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  output logic [31:0] o_c1_fp32_q,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  output logic [31:0] o_c2_fp32_q,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  output logic [31:0] o_df_fp32_q,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  output logic [8:0]  o_int_k_q,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  output logic [1:0]  o_clamp_mode_q
);
  localparam bit [7:0]  EXP_ZERO       = 8'h00;
  localparam bit [7:0]  EXP_INF_NAN    = 8'hFF;
  localparam bit [7:0]  DF_EXP_BASE    = 8'd119;
  localparam bit [22:0] FRAC_ZERO      = 23'd0;
  localparam bit [30:0] MAG_NEG126     = 31'h42FC_0000;
  localparam bit [30:0] MAG_POS127     = 31'h42FE_0000;
  localparam bit [31:0] FP32_POS_ZERO  = 32'h0000_0000;
  localparam bit [31:0] Q923_NEG_ONE   = 32'hFFFF_FFFF;

  localparam bit [1:0]  CLAMP_NONE     = 2'd0;
  localparam bit [1:0]  CLAMP_ZERO     = 2'd1;
  localparam bit [1:0]  CLAMP_INF      = 2'd2;
  localparam bit [1:0]  CLAMP_NAN      = 2'd3;

  // Stage 1: special clamp detect and Q9.23 fixed-point floor(x * 2^23) extraction.
  logic        sign_x;
  logic [7:0]  exp_x;
  logic [22:0] frac_x;
  logic [30:0] mag_x;
  logic        x_is_zero;
  logic        x_is_nan;
  logic        x_le_neg126;
  logic        x_ge_pos127;
  logic        exp_ge_bias;
  logic        rshift_sat;
  logic [1:0]  clamp_mode_d;
  logic [23:0] mant_x;
  logic [2:0]  lshift_amt;
  logic [4:0]  rshift_amt;
  logic [4:0]  nib_nz;
  logic [2:0]  rem_nib_sel;
  logic        rem_full_or;
  logic        rem_part_or;
  logic        has_rem;
  logic [31:0] mag_lsh;
  logic [31:0] mag_rsh;
  logic [31:0] mag_sel;
  logic        neg_cin;
  logic [31:0] neg_mag_sel;
  logic [31:0] scaled_q923;

  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic        s1_valid_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [8:0]  s1_int_k_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [6:0]  s1_lut_idx_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [15:0] s1_rem_u16_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [1:0]  s1_clamp_mode_q;

  // Stage 2: 16-bit nibble CLZ for exact df = rem_u16 * 2^-23 and registered LUTROM read.
  logic [3:0]  nib_a;
  logic [3:0]  nib_b;
  logic [3:0]  nib_c;
  logic [3:0]  nib_d;
  logic        nz_a;
  logic        nz_b;
  logic        nz_c;
  logic        nz_d;
  logic [1:0]  pos_a;
  logic [1:0]  pos_b;
  logic [1:0]  pos_c;
  logic [1:0]  pos_d;
  logic [3:0]  rem_lz;
  logic        rem_is_zero;
  logic [14:0] df_frac_hi;
  logic [7:0]  df_exp;
  logic [31:0] df_fp32_d;

  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic        valid_out_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [31:0] c0_fp32_out_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [31:0] c1_fp32_out_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [31:0] c2_fp32_out_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [31:0] df_fp32_out_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [8:0]  int_k_out_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [1:0]  clamp_mode_out_q;

  assign o_prep_valid_q = valid_out_q;
  assign o_c0_fp32_q    = c0_fp32_out_q;
  assign o_c1_fp32_q    = c1_fp32_out_q;
  assign o_c2_fp32_q    = c2_fp32_out_q;
  assign o_df_fp32_q    = df_fp32_out_q;
  assign o_int_k_q      = int_k_out_q;
  assign o_clamp_mode_q = clamp_mode_out_q;

  assign sign_x      = i_x_fp32[31];
  assign exp_x       = i_x_fp32[30:23];
  assign frac_x      = i_x_fp32[22:0];
  assign mag_x       = {exp_x, frac_x};
  assign x_is_zero   = (exp_x == EXP_ZERO);
  assign x_is_nan    = (exp_x == EXP_INF_NAN) && (frac_x != FRAC_ZERO);
  assign x_le_neg126 = (!x_is_nan) && sign_x && (mag_x >= MAG_NEG126);
  assign x_ge_pos127 = (!x_is_nan) && (!sign_x) && (mag_x >= MAG_POS127);

  // Algebraic carry-chain elimination:
  // 1) For exp_x < 127 (exp_x[7]==0), 127 - exp_x === {1'b0, ~exp_x[6:0]} (0 CARRY8).
  // 2) Parallel 4-bit nibble prefix OR replaces 24-rshift sub + 24b mask barrel shift.
  // 3) Unified two's-complement: ~(mag_rsh + has_rem) + 1 === (~mag_rsh) + !has_rem (1 CARRY8).
  assign exp_ge_bias = exp_x[7] || (&exp_x[6:0]);
  assign rshift_sat  = (exp_x[6:5] != 2'b11) || (exp_x[4:3] == 2'b00);
  assign mant_x      = {1'b1, frac_x};
  assign lshift_amt  = exp_x[2:0] + 3'd1;
  assign rshift_amt  = ~exp_x[4:0];

  assign nib_nz[0]   = |mant_x[3:0];
  assign nib_nz[1]   = |mant_x[7:4];
  assign nib_nz[2]   = |mant_x[11:8];
  assign nib_nz[3]   = |mant_x[15:12];
  assign nib_nz[4]   = |mant_x[19:16];

  always_comb begin
    case (rshift_amt[4:2])
      3'd0:    rem_nib_sel = mant_x[2:0];
      3'd1:    rem_nib_sel = mant_x[6:4];
      3'd2:    rem_nib_sel = mant_x[10:8];
      3'd3:    rem_nib_sel = mant_x[14:12];
      3'd4:    rem_nib_sel = mant_x[18:16];
      default: rem_nib_sel = mant_x[22:20];
    endcase

    case (rshift_amt[4:2])
      3'd0:    rem_full_or = 1'b0;
      3'd1:    rem_full_or = nib_nz[0];
      3'd2:    rem_full_or = |nib_nz[1:0];
      3'd3:    rem_full_or = |nib_nz[2:0];
      3'd4:    rem_full_or = |nib_nz[3:0];
      default: rem_full_or = |nib_nz[4:0];
    endcase

    case (rshift_amt[1:0])
      2'd0:    rem_part_or = 1'b0;
      2'd1:    rem_part_or = rem_nib_sel[0];
      2'd2:    rem_part_or = |rem_nib_sel[1:0];
      default: rem_part_or = |rem_nib_sel[2:0];
    endcase
  end

  assign has_rem     = rem_full_or || rem_part_or;
  assign mag_lsh     = {8'd0, mant_x} << lshift_amt;
  assign mag_rsh     = {8'd0, (mant_x >> rshift_amt)};
  assign mag_sel     = exp_ge_bias ? mag_lsh : mag_rsh;
  assign neg_cin     = exp_ge_bias ? 1'b1 : (!has_rem);
  assign neg_mag_sel = (~mag_sel) + {31'd0, neg_cin};

  always_comb begin
    if (x_is_nan) begin
      clamp_mode_d = CLAMP_NAN;
    end else if (x_le_neg126) begin
      clamp_mode_d = CLAMP_ZERO;
    end else if (x_ge_pos127) begin
      clamp_mode_d = CLAMP_INF;
    end else begin
      clamp_mode_d = CLAMP_NONE;
    end

    if (x_is_zero) begin
      scaled_q923 = 32'd0;
    end else if ((!exp_ge_bias) && rshift_sat) begin
      scaled_q923 = sign_x ? Q923_NEG_ONE : 32'd0;
    end else begin
      scaled_q923 = sign_x ? neg_mag_sel : mag_sel;
    end
  end

  // rtl-quality: allow sequential-block-without-reset -- reset-free FP32 datapath pipeline
  always_ff @(posedge i_clk) begin
    s1_valid_q      <= i_op_valid;
    s1_int_k_q      <= scaled_q923[31:23];
    s1_lut_idx_q    <= scaled_q923[22:16];
    s1_rem_u16_q    <= scaled_q923[15:0];
    s1_clamp_mode_q <= clamp_mode_d;
  end

  // Stage 2: balanced 4-nibble CLZ on s1_rem_u16_q and registered Taylor LUTROM fetch.
  assign nib_a = s1_rem_u16_q[15:12];
  assign nib_b = s1_rem_u16_q[11:8];
  assign nib_c = s1_rem_u16_q[7:4];
  assign nib_d = s1_rem_u16_q[3:0];

  assign nz_a  = |nib_a;
  assign nz_b  = |nib_b;
  assign nz_c  = |nib_c;
  assign nz_d  = |nib_d;

  assign pos_a = {!(nib_a[3] | nib_a[2]), (!nib_a[3]) & (nib_a[2] | (!nib_a[1]))};
  assign pos_b = {!(nib_b[3] | nib_b[2]), (!nib_b[3]) & (nib_b[2] | (!nib_b[1]))};
  assign pos_c = {!(nib_c[3] | nib_c[2]), (!nib_c[3]) & (nib_c[2] | (!nib_c[1]))};
  assign pos_d = {!(nib_d[3] | nib_d[2]), (!nib_d[3]) & (nib_d[2] | (!nib_d[1]))};

  always_comb begin
    rem_lz      = 4'd0;
    rem_is_zero = 1'b0;
    if (nz_a) begin
      rem_lz = {2'd0, pos_a};
    end else if (nz_b) begin
      rem_lz = {2'd1, pos_b};
    end else if (nz_c) begin
      rem_lz = {2'd2, pos_c};
    end else if (nz_d) begin
      rem_lz = {2'd3, pos_d};
    end else begin
      rem_lz      = 4'd0;
      rem_is_zero = 1'b1;
    end
  end

  assign df_frac_hi = s1_rem_u16_q[14:0] << rem_lz;
  assign df_exp     = DF_EXP_BASE - {4'd0, rem_lz};
  assign df_fp32_d  = rem_is_zero ? FP32_POS_ZERO : {1'b0, df_exp, df_frac_hi, 8'd0};

  // rtl-quality: allow sequential-block-without-reset -- reset-free FP32 datapath pipeline
  always_ff @(posedge i_clk) begin
    valid_out_q      <= s1_valid_q;
    c0_fp32_out_q    <= airtllm_pkg::EXP2_C0_LUT[s1_lut_idx_q];
    c1_fp32_out_q    <= airtllm_pkg::EXP2_C1_LUT[s1_lut_idx_q];
    c2_fp32_out_q    <= airtllm_pkg::EXP2_C2_LUT[s1_lut_idx_q];
    df_fp32_out_q    <= df_fp32_d;
    int_k_out_q      <= s1_int_k_q;
    clamp_mode_out_q <= s1_clamp_mode_q;
  end
endmodule
