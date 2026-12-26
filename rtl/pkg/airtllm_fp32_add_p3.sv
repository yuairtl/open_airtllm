// 3-cycle pipelined, reset-free IEEE-754 RNE FP32 adder (II=1, FTZ subnormals).
// RTL_STRUCTURE: behavioral
// RTL_CHILD_INSTANCE_SITES: 0
module airtllm_fp32_add_p3 (
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic        i_clk,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic        i_op_valid,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic [31:0] i_op_a,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic [31:0] i_op_b,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  output logic        o_sum_valid_q,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  output logic [31:0] o_sum_fp32_q
);
  localparam bit [7:0]  EXP_ZERO       = 8'h00;
  localparam bit [7:0]  EXP_INF_NAN    = 8'hFF;
  localparam bit [7:0]  EXP_MAX_FINITE = 8'd254;
  localparam bit [22:0] FRAC_ZERO      = 23'd0;
  localparam bit [7:0]  SHIFT_CLOSE_HI = 8'd2;
  localparam bit [7:0]  SHIFT_STK_MIN  = 8'd3;
  localparam bit [7:0]  SHIFT_SAT_LIM  = 8'd26;

  localparam bit [1:0]  SPEC_NORM      = 2'd0;
  localparam bit [1:0]  SPEC_ZERO      = 2'd1;
  localparam bit [1:0]  SPEC_INF       = 2'd2;
  localparam bit [1:0]  SPEC_NAN       = 2'd3;

  // Stage 1 combinational unpack, FTZ zero detect, magnitude sort, and sticky prefix precompute.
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
  logic        exp_lt;
  logic [7:0]  exp_diff_ab;
  logic [7:0]  exp_diff_ba;
  logic [7:0]  raw_exp_diff;
  logic        a_ge_b;
  logic        s1_is_nan;
  logic        s1_is_inf;
  logic        s1_both_zero;
  logic [1:0]  s1_spec_d;
  logic        s1_sign_d;
  logic        s1_eff_sub_d;
  logic        s1_small_zero_d;
  logic        s1_shift_sat_d;
  logic        s1_zero_align_d;
  logic        s1_is_close_d;
  logic        s1_stk_en_d;
  logic [1:0]  s1_stk_sel_d;
  logic [4:0]  s1_shift_amt_d;
  logic [4:0]  s1_sh_m3_raw;
  logic [2:0]  s1_sh_m3_lo_d;
  logic [7:0]  s1_big_exp_d;
  logic [22:0] s1_big_frac_d;
  logic [22:0] s1_small_frac_d;
  logic [4:0]  s1_stk_pref_d;

  // Stage 1 pipeline registers (reset-free; callers isolate module inputs).
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic        s1_valid_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [1:0]  s1_spec_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic        s1_sign_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic        s1_eff_sub_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic        s1_zero_align_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic        s1_is_close_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic        s1_stk_en_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [1:0]  s1_stk_sel_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [4:0]  s1_shift_amt_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [2:0]  s1_sh_m3_lo_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [7:0]  s1_big_exp_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [22:0] s1_big_frac_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [22:0] s1_small_frac_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [4:0]  s1_stk_pref_q;

  // Stage 2A/B/C: Far-path 2-level align + 3-level direct sticky + merged rsh3/25b add-sub.
  logic [23:0] small_m24;
  logic [25:0] rsh_l1;
  logic [25:0] rsh_l2;
  logic [5:0]  part_stk;
  logic        stk_pair0;
  logic        stk_pair1;
  logic        stk_pair2;
  logic        sticky_bit;
  logic [1:0]  small_hi_lo2;
  logic [2:0]  small_lo3;
  logic        lo_borrow;
  logic [24:0] hi_op_b;
  logic        hi_cin;
  logic [24:0] raw_sum_hi;
  logic [2:0]  raw_sum_lo;
  logic [27:0] raw_sum;
  logic        sum_carry;
  logic        far_lzc0;

  // Stage 2D: Decoupled Close-path 24b subtractor (sh in {0,1}, sticky==0) + flat 3-lvl LZC.
  logic        close_sub_lsb;
  logic        close_cin;
  logic [23:0] close_b_hi;
  logic [23:0] close_sub_hi;
  logic [3:0]  nib_a;
  logic [3:0]  nib_b;
  logic [3:0]  nib_c;
  logic [3:0]  nib_d;
  logic [3:0]  nib_e;
  logic [3:0]  nib_f;
  logic        nz_a;
  logic        nz_b;
  logic        nz_c;
  logic        nz_d;
  logic        nz_e;
  logic        nz_f;
  logic        nz_ab;
  logic        nz_cd;
  logic        any_nz_hi;
  logic [1:0]  pos_a;
  logic [1:0]  pos_b;
  logic [1:0]  pos_c;
  logic [1:0]  pos_d;
  logic [1:0]  pos_e;
  logic [1:0]  pos_f;
  logic [1:0]  pos_ab;
  logic [1:0]  pos_cd;
  logic [1:0]  pos_ef;
  logic [2:0]  lzc_hi;
  logic [1:0]  lzc_lo;
  logic        sum_is_zero;
  logic [1:0]  s2_spec_d;
  logic        s2_sign_d;
  logic [4:0]  s2_lzc_d;

  // Stage 2 pipeline registers (reset-free).
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic        s2_valid_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [1:0]  s2_spec_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic        s2_sign_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic        s2_carry_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [7:0]  s2_big_exp_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [4:0]  s2_lzc_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [26:0] s2_sum_q;

  // Stage 3 unified 24b left-shifter + carry fold, early RNE round_up, and 2-way exp select.
  logic [23:0] lsh_l1;
  logic [23:0] lsh_l2;
  logic [22:0] norm_frac;
  logic        lzc_is_zero;
  logic        lzc_is_one;
  logic        round_guard;
  logic        round_sticky;
  logic        round_lsb;
  logic        round_up;
  logic [23:0] rounded_frac;
  logic [8:0]  exp_p0;
  logic [7:0]  exp_p1;
  logic        uf_p0;
  logic        of_p1;
  logic        use_exp_p1;
  logic        frac_en;
  logic        exp_force_ff;
  logic        exp_force_zero;
  logic [31:0] sum_fp32_d;

  // Registered module outputs (reset-free).
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic        sum_valid_out_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [31:0] sum_fp32_out_q;

  assign o_sum_valid_q = sum_valid_out_q;
  assign o_sum_fp32_q  = sum_fp32_out_q;

  // Helper: 1-LUT6 partial sticky OR inside a 4-bit nibble for sub-index sel[1:0].
  function automatic logic nibble_part_stk(
    input logic [3:0] nib,
    input logic [1:0] sel
  );
    begin
      case (sel)
        2'd0:    nibble_part_stk = nib[0];
        2'd1:    nibble_part_stk = nib[0] | nib[1];
        2'd2:    nibble_part_stk = nib[0] | nib[1] | nib[2];
        default: nibble_part_stk = |nib;
      endcase
    end
  endfunction

  // Stage 1: unpack, FTZ zero detect, magnitude sort, shift clamp, and sticky prefix ORs.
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

  // When !both_zero, any DAZ zero has exp==0 < normal exp>=1 so raw {exp,frac} sorts identically.
  assign {exp_lt, exp_diff_ab} = {1'b0, exp_a} - {1'b0, exp_b};
  assign exp_diff_ba           = exp_b - exp_a;
  assign raw_exp_diff          = exp_lt ? exp_diff_ba : exp_diff_ab;
  assign a_ge_b                = ({exp_a, frac_a} >= {exp_b, frac_b});

  assign s1_is_nan    = a_is_nan || b_is_nan || (a_is_inf && b_is_inf && (sign_a != sign_b));
  assign s1_is_inf    = (!s1_is_nan) && (a_is_inf || b_is_inf);
  assign s1_both_zero = a_is_zero && b_is_zero;
  assign s1_eff_sub_d = sign_a ^ sign_b;

  always_comb begin
    if (a_ge_b) begin
      s1_big_exp_d    = exp_a;
      s1_big_frac_d   = frac_a;
      s1_small_frac_d = frac_b;
      s1_small_zero_d = b_is_zero;
    end else begin
      s1_big_exp_d    = exp_b;
      s1_big_frac_d   = frac_b;
      s1_small_frac_d = frac_a;
      s1_small_zero_d = a_is_zero;
    end

    s1_shift_sat_d  = (raw_exp_diff >= SHIFT_SAT_LIM);
    s1_zero_align_d = s1_small_zero_d || s1_shift_sat_d;
    s1_is_close_d   = s1_eff_sub_d && (!s1_small_zero_d) && (raw_exp_diff < SHIFT_CLOSE_HI);
    s1_shift_amt_d  = raw_exp_diff[4:0];
    s1_sh_m3_raw    = raw_exp_diff[4:0] - 5'd3;
    s1_sh_m3_lo_d   = s1_sh_m3_raw[2:0];
    s1_stk_en_d     = (!s1_small_zero_d) && (raw_exp_diff >= SHIFT_STK_MIN);
    s1_stk_sel_d    = s1_shift_sat_d ? 2'b11 : s1_sh_m3_raw[4:3];

    // 4-bit nibble prefix ORs of s1_small_frac_d for 3-level Stage-2 direct sticky lookup.
    s1_stk_pref_d[0] = |s1_small_frac_d[3:0];
    s1_stk_pref_d[1] = s1_stk_pref_d[0] || (|s1_small_frac_d[7:4]);
    s1_stk_pref_d[2] = s1_stk_pref_d[1] || (|s1_small_frac_d[11:8]);
    s1_stk_pref_d[3] = s1_stk_pref_d[2] || (|s1_small_frac_d[15:12]);
    s1_stk_pref_d[4] = s1_stk_pref_d[3] || (|s1_small_frac_d[19:16]);

    if (s1_is_nan) begin
      s1_spec_d = SPEC_NAN;
      s1_sign_d = 1'b0;
    end else if (s1_is_inf) begin
      s1_spec_d = SPEC_INF;
      s1_sign_d = a_is_inf ? sign_a : sign_b;
    end else if (s1_both_zero) begin
      s1_spec_d = SPEC_ZERO;
      s1_sign_d = sign_a && sign_b;
    end else begin
      s1_spec_d = SPEC_NORM;
      s1_sign_d = a_ge_b ? sign_a : sign_b;
    end
  end

  // rtl-quality: allow sequential-block-without-reset -- reset-free FP32 datapath pipeline
  always_ff @(posedge i_clk) begin
    s1_valid_q      <= i_op_valid;
    s1_spec_q       <= s1_spec_d;
    s1_sign_q       <= s1_sign_d;
    s1_eff_sub_q    <= s1_eff_sub_d;
    s1_zero_align_q <= s1_zero_align_d;
    s1_is_close_q   <= s1_is_close_d;
    s1_stk_en_q     <= s1_stk_en_d;
    s1_stk_sel_q    <= s1_stk_sel_d;
    s1_shift_amt_q  <= s1_shift_amt_d;
    s1_sh_m3_lo_q   <= s1_sh_m3_lo_d;
    s1_big_exp_q    <= s1_big_exp_d;
    s1_big_frac_q   <= s1_big_frac_d;
    s1_small_frac_q <= s1_small_frac_d;
    s1_stk_pref_q   <= s1_stk_pref_d;
  end

  // Stage 2A: 2-level alignment right-shifter (Level 3 merges directly into CARRY8 hi_op_b).
  assign small_m24 = {1'b1, s1_small_frac_q};

  always_comb begin
    case (s1_shift_amt_q[1:0])
      2'd0:    rsh_l1 = {small_m24, 2'b00};
      2'd1:    rsh_l1 = {1'b0, small_m24, 1'b0};
      2'd2:    rsh_l1 = {2'b00, small_m24};
      default: rsh_l1 = {3'b000, small_m24[23:1]};
    endcase

    case (s1_shift_amt_q[3:2])
      2'd0:    rsh_l2 = rsh_l1;
      2'd1:    rsh_l2 = {4'd0, rsh_l1[25:4]};
      2'd2:    rsh_l2 = {8'd0, rsh_l1[25:8]};
      default: rsh_l2 = {12'd0, rsh_l1[25:12]};
    endcase
  end

  // Stage 2B: exact 3-level direct sticky lookup (10 LUTs total, zero serial wait on rsh_l2).
  assign part_stk[0] = nibble_part_stk(s1_small_frac_q[3:0],           s1_sh_m3_lo_q[1:0]);
  assign part_stk[1] = nibble_part_stk(s1_small_frac_q[7:4],           s1_sh_m3_lo_q[1:0]);
  assign part_stk[2] = nibble_part_stk(s1_small_frac_q[11:8],          s1_sh_m3_lo_q[1:0]);
  assign part_stk[3] = nibble_part_stk(s1_small_frac_q[15:12],         s1_sh_m3_lo_q[1:0]);
  assign part_stk[4] = nibble_part_stk(s1_small_frac_q[19:16],         s1_sh_m3_lo_q[1:0]);
  assign part_stk[5] = nibble_part_stk({1'b0, s1_small_frac_q[22:20]}, s1_sh_m3_lo_q[1:0]);

  assign stk_pair0 = s1_sh_m3_lo_q[2] ? (part_stk[1] || s1_stk_pref_q[0]) : part_stk[0];
  assign stk_pair1 = s1_sh_m3_lo_q[2] ?
      (part_stk[3] || s1_stk_pref_q[2]) :
      (part_stk[2] || s1_stk_pref_q[1]);
  assign stk_pair2 = s1_sh_m3_lo_q[2] ?
      (part_stk[5] || s1_stk_pref_q[4]) :
      (part_stk[4] || s1_stk_pref_q[3]);

  always_comb begin
    case (s1_stk_sel_q)
      2'b00:   sticky_bit = s1_stk_en_q && stk_pair0;
      2'b01:   sticky_bit = s1_stk_en_q && stk_pair1;
      2'b10:   sticky_bit = s1_stk_en_q && stk_pair2;
      default: sticky_bit = s1_stk_en_q;
    endcase
  end

  // Stage 2C: merge rsh Level 3 (sh[4] + zero_align) and eff_sub XOR into 25-bit add/sub.
  assign small_hi_lo2 = s1_zero_align_q ? 2'b00 :
      (s1_shift_amt_q[4] ? rsh_l2[17:16] : rsh_l2[1:0]);
  assign small_lo3    = {small_hi_lo2, sticky_bit};
  assign lo_borrow    = |small_lo3;
  assign raw_sum_lo   = s1_eff_sub_q ? (3'd0 - small_lo3) : small_lo3;

  always_comb begin
    hi_op_b[24] = s1_eff_sub_q;
    for (int idx = 0; idx < 8; idx = idx + 1) begin
      if (s1_zero_align_q) begin
        hi_op_b[idx] = s1_eff_sub_q;
      end else begin
        hi_op_b[idx] = (s1_shift_amt_q[4] ? rsh_l2[idx + 18] : rsh_l2[idx + 2]) ^ s1_eff_sub_q;
      end
    end
    for (int idx = 8; idx < 24; idx = idx + 1) begin
      if (s1_zero_align_q || s1_shift_amt_q[4]) begin
        hi_op_b[idx] = s1_eff_sub_q;
      end else begin
        hi_op_b[idx] = rsh_l2[idx + 2] ^ s1_eff_sub_q;
      end
    end
  end

  assign hi_cin     = s1_eff_sub_q && (!lo_borrow);
  assign raw_sum_hi = {1'b0, 1'b1, s1_big_frac_q} + hi_op_b + {24'd0, hi_cin};
  assign raw_sum    = {raw_sum_hi, raw_sum_lo};
  assign sum_carry  = raw_sum[27];
  assign far_lzc0   = (!sum_carry) && (!raw_sum_hi[23]);

  // Stage 2D: decoupled Close-path 24b subtractor (sh in {0,1}, sticky==0) + flat 3-lvl LZC.
  // Far-path LZC is strictly <= 1 (far_lzc0) and never cancels to zero; full LZC runs on close.
  assign close_sub_lsb  = s1_shift_amt_q[0] && s1_small_frac_q[0];
  assign close_cin    = !close_sub_lsb;
  assign close_b_hi   = s1_shift_amt_q[0] ?
      {1'b0, 1'b1, s1_small_frac_q[22:1]} :
      {1'b1, s1_small_frac_q};
  assign close_sub_hi = {1'b1, s1_big_frac_q} + (~close_b_hi) + {23'd0, close_cin};

  assign nib_a = close_sub_hi[23:20];
  assign nib_b = close_sub_hi[19:16];
  assign nib_c = close_sub_hi[15:12];
  assign nib_d = close_sub_hi[11:8];
  assign nib_e = close_sub_hi[7:4];
  assign nib_f = close_sub_hi[3:0];

  assign nz_a  = |nib_a;
  assign nz_b  = |nib_b;
  assign nz_c  = |nib_c;
  assign nz_d  = |nib_d;
  assign nz_e  = |nib_e;
  assign nz_f  = |nib_f;

  assign pos_a = {!(nib_a[3] | nib_a[2]), (!nib_a[3]) & (nib_a[2] | (!nib_a[1]))};
  assign pos_b = {!(nib_b[3] | nib_b[2]), (!nib_b[3]) & (nib_b[2] | (!nib_b[1]))};
  assign pos_c = {!(nib_c[3] | nib_c[2]), (!nib_c[3]) & (nib_c[2] | (!nib_c[1]))};
  assign pos_d = {!(nib_d[3] | nib_d[2]), (!nib_d[3]) & (nib_d[2] | (!nib_d[1]))};
  assign pos_e = {!(nib_e[3] | nib_e[2]), (!nib_e[3]) & (nib_e[2] | (!nib_e[1]))};
  assign pos_f = {!(nib_f[3] | nib_f[2]), (!nib_f[3]) & (nib_f[2] | (!nib_f[1]))};

  assign nz_ab     = nz_a || nz_b;
  assign nz_cd     = nz_c || nz_d;
  assign any_nz_hi = nz_a || nz_b || nz_c || nz_d || nz_e || nz_f;

  assign pos_ab    = nz_a ? pos_a : pos_b;
  assign pos_cd    = nz_c ? pos_c : pos_d;
  assign pos_ef    = nz_e ? pos_e : (nz_f ? pos_f : 2'd0);

  assign lzc_hi[2] = (!nz_a) && (!nz_b) && (!nz_c) && (!nz_d);
  assign lzc_hi[1] = (!nz_a) && (!nz_b) && (nz_c || nz_d || ((!nz_e) && (!nz_f)));
  assign lzc_hi[0] = ((!nz_a) && nz_b) ||
      ((!nz_a) && (!nz_b) && (!nz_c) && nz_d) ||
      ((!nz_a) && (!nz_b) && (!nz_c) && (!nz_d) && (!nz_e) && nz_f);
  assign lzc_lo    = nz_ab ? pos_ab : (nz_cd ? pos_cd : pos_ef);

  assign sum_is_zero = s1_is_close_q && (!any_nz_hi) && (!close_sub_lsb);
  assign s2_lzc_d    = s1_is_close_q ? {lzc_hi, lzc_lo} : {4'd0, far_lzc0};

  always_comb begin
    if ((s1_spec_q == SPEC_NORM) && sum_is_zero) begin
      s2_spec_d = SPEC_ZERO;
      s2_sign_d = 1'b0;
    end else begin
      s2_spec_d = s1_spec_q;
      s2_sign_d = s1_sign_q;
    end
  end

  // rtl-quality: allow sequential-block-without-reset -- reset-free FP32 datapath pipeline
  always_ff @(posedge i_clk) begin
    s2_valid_q   <= s1_valid_q;
    s2_spec_q    <= s2_spec_d;
    s2_sign_q    <= s2_sign_d;
    s2_carry_q   <= sum_carry;
    s2_big_exp_q <= s1_big_exp_q;
    s2_lzc_q     <= s2_lzc_d;
    s2_sum_q     <= raw_sum[26:0];
  end

  // Stage 3: 24b 3-stage left-shifter with folded carry mux, direct RNE round_up, 2-way exp.
  always_comb begin
    case (s2_lzc_q[1:0])
      2'd0:    lsh_l1 = s2_sum_q[25:2];
      2'd1:    lsh_l1 = {s2_sum_q[24:2], 1'b0};
      2'd2:    lsh_l1 = {s2_sum_q[23:2], 2'b00};
      default: lsh_l1 = {s2_sum_q[22:2], 3'b000};
    endcase

    case (s2_lzc_q[3:2])
      2'd0:    lsh_l2 = lsh_l1;
      2'd1:    lsh_l2 = {lsh_l1[19:0], 4'd0};
      2'd2:    lsh_l2 = {lsh_l1[15:0], 8'd0};
      default: lsh_l2 = {lsh_l1[11:0], 12'd0};
    endcase

    if (s2_carry_q) begin
      norm_frac = s2_sum_q[26:4];
    end else if (s2_lzc_q[4]) begin
      norm_frac = {lsh_l2[7:0], 15'd0};
    end else begin
      norm_frac = lsh_l2[23:1];
    end
  end

  // Direct RNE round_up without waiting on the 24-bit left-shifter (lzc >= 2 has G=S=0).
  assign lzc_is_zero = (s2_lzc_q == 5'd0);
  assign lzc_is_one  = (s2_lzc_q == 5'd1);

  always_comb begin
    if (s2_carry_q) begin
      round_lsb    = s2_sum_q[4];
      round_guard  = s2_sum_q[3];
      round_sticky = |s2_sum_q[2:0];
    end else if (lzc_is_zero) begin
      round_lsb    = s2_sum_q[3];
      round_guard  = s2_sum_q[2];
      round_sticky = s2_sum_q[1] | s2_sum_q[0];
    end else if (lzc_is_one) begin
      round_lsb    = s2_sum_q[2];
      round_guard  = s2_sum_q[1];
      round_sticky = s2_sum_q[0];
    end else begin
      round_lsb    = 1'b0;
      round_guard  = 1'b0;
      round_sticky = 1'b0;
    end
  end

  assign round_up     = round_guard && (round_lsb || round_sticky);
  assign rounded_frac = {1'b0, norm_frac} + {23'd0, round_up};

  // Precompute both candidate exponents in parallel with rounded_frac (0 serial exp adders).
  assign exp_p0         = {1'b0, s2_big_exp_q} - {4'd0, s2_lzc_q};
  assign exp_p1         = s2_lzc_q[0] ? s2_big_exp_q : (s2_big_exp_q + 8'd1);
  assign uf_p0          = exp_p0[8] || (exp_p0[7:0] == EXP_ZERO);
  assign of_p1          = (!s2_lzc_q[0]) && (s2_big_exp_q == EXP_MAX_FINITE);
  assign use_exp_p1     = s2_carry_q || rounded_frac[23];

  assign exp_force_ff   = (s2_spec_q == SPEC_NAN) || (s2_spec_q == SPEC_INF) ||
      ((s2_spec_q == SPEC_NORM) && use_exp_p1 && of_p1);
  assign exp_force_zero = (s2_spec_q == SPEC_ZERO) ||
      ((s2_spec_q == SPEC_NORM) && (!use_exp_p1) && uf_p0);
  assign frac_en        = (s2_spec_q == SPEC_NORM) && (use_exp_p1 ? (!of_p1) : (!uf_p0));

  always_comb begin
    sum_fp32_d[31] = s2_sign_q;
    if (exp_force_ff) begin
      sum_fp32_d[30:23] = EXP_INF_NAN;
    end else if (exp_force_zero) begin
      sum_fp32_d[30:23] = EXP_ZERO;
    end else begin
      sum_fp32_d[30:23] = use_exp_p1 ? exp_p1 : exp_p0[7:0];
    end
    sum_fp32_d[22]   = (s2_spec_q == SPEC_NAN) ? 1'b1 : (frac_en ? rounded_frac[22] : 1'b0);
    sum_fp32_d[21:0] = frac_en ? rounded_frac[21:0] : 22'd0;
  end

  // rtl-quality: allow sequential-block-without-reset -- reset-free FP32 datapath pipeline
  always_ff @(posedge i_clk) begin
    sum_valid_out_q <= s2_valid_q;
    sum_fp32_out_q  <= sum_fp32_d;
  end
endmodule
