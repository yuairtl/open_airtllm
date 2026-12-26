// 2-cycle pipelined, reset-free IEEE-754 RNE non-negative FP32 adder (II=1, FTZ).
// RTL_STRUCTURE: behavioral
// RTL_CHILD_INSTANCE_SITES: 0
module airtllm_nq_pos_add_p2 (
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
  localparam bit [7:0]  EXP_ZERO      = 8'h00;
  localparam bit [7:0]  EXP_INF_NAN   = 8'hFF;
  localparam bit [22:0] FRAC_ZERO     = 23'd0;
  localparam bit [23:0] MANT_ZERO     = 24'd0;
  localparam bit [25:0] ALIGN_ZERO    = 26'd0;
  localparam bit [31:0] FP32_POS_ZERO = 32'h0000_0000;
  localparam bit [31:0] FP32_POS_INF  = 32'h7F80_0000;
  localparam bit [31:0] FP32_QNAN     = 32'h7FC0_0000;
  localparam bit [7:0]  SHIFT_SAT_LIM = 8'd26;
  localparam bit [9:0]  EXP_MAX_NORM  = 10'd255;

  // Stage 1 combinational unpack, 8-bit exponent swap, and right-shift alignment.
  /* verilator lint_off UNUSEDSIGNAL */
  logic        sign_a_unused;
  logic        sign_b_unused;
  /* verilator lint_on UNUSEDSIGNAL */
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
  logic        a_ge_b;
  logic        s1_is_nan_d;
  logic        s1_is_inf_d;
  logic        s1_both_zero_d;
  logic [7:0]  s1_big_exp_d;
  logic [7:0]  exp_diff;
  logic [23:0] s1_big_mant_d;
  logic [23:0] small_mant;
  logic        small_zero;
  logic        shift_sat;
  logic [4:0]  shift_amt;
  logic [25:0] small_ext;
  logic [25:0] small_aligned_hi;
  logic [4:0]  nib_nz;
  logic [4:0]  st_idx;
  logic [2:0]  st_nib;
  logic [1:0]  st_sub;
  logic        lo_nib_hit;
  logic [3:0]  cur_nib;
  logic        cur_nib_hit;
  logic        sticky_bit;
  logic [26:0] s1_small_grs_d;

  // Stage 1 pipeline registers (reset-free).
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic        s1_valid_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic        s1_is_nan_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic        s1_is_inf_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic        s1_both_zero_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [7:0]  s1_big_exp_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [23:0] s1_big_mant_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [26:0] s1_small_grs_q;

  // Stage 2 combinational 27-bit add, 1-bit normalize, and IEEE-754 RNE round.
  logic [27:0] raw_sum;
  logic [22:0] norm_frac;
  logic        round_guard;
  logic        round_sticky;
  logic [9:0]  norm_exp;
  logic        round_up;
  logic [23:0] rounded_frac;
  logic [9:0]  final_exp;
  logic [22:0] final_frac;
  logic        exp_overflow;
  logic [31:0] sum_fp32_d;

  // Registered outputs (reset-free).
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic        sum_valid_out_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [31:0] sum_fp32_out_q;

  assign o_sum_valid_q = sum_valid_out_q;
  assign o_sum_fp32_q  = sum_fp32_out_q;

  assign sign_a_unused = i_op_a[31];
  assign sign_b_unused = i_op_b[31];
  assign exp_a         = i_op_a[30:23];
  assign exp_b         = i_op_b[30:23];
  assign frac_a        = i_op_a[22:0];
  assign frac_b        = i_op_b[22:0];

  assign a_is_zero     = (exp_a == EXP_ZERO);
  assign b_is_zero     = (exp_b == EXP_ZERO);
  assign a_exp_max     = (exp_a == EXP_INF_NAN);
  assign b_exp_max     = (exp_b == EXP_INF_NAN);
  assign a_is_nan      = a_exp_max && (frac_a != FRAC_ZERO);
  assign b_is_nan      = b_exp_max && (frac_b != FRAC_ZERO);
  assign a_is_inf      = a_exp_max && (frac_a == FRAC_ZERO);
  assign b_is_inf      = b_exp_max && (frac_b == FRAC_ZERO);
  assign a_ge_b        = (exp_a >= exp_b);

  assign s1_is_nan_d    = a_is_nan || b_is_nan;
  assign s1_is_inf_d    = (!s1_is_nan_d) && (a_is_inf || b_is_inf);
  assign s1_both_zero_d = a_is_zero && b_is_zero;

  always_comb begin
    if (a_ge_b) begin
      s1_big_exp_d  = exp_a;
      s1_big_mant_d = a_is_zero ? MANT_ZERO : {1'b1, frac_a};
      small_mant    = b_is_zero ? MANT_ZERO : {1'b1, frac_b};
      small_zero    = b_is_zero;
      exp_diff      = b_is_zero ? EXP_ZERO : (exp_a - exp_b);
    end else begin
      s1_big_exp_d  = exp_b;
      s1_big_mant_d = {1'b1, frac_b};
      small_mant    = a_is_zero ? MANT_ZERO : {1'b1, frac_a};
      small_zero    = a_is_zero;
      exp_diff      = a_is_zero ? EXP_ZERO : (exp_b - exp_a);
    end
  end

  assign shift_sat        = (exp_diff >= SHIFT_SAT_LIM);
  assign shift_amt        = exp_diff[4:0];
  assign small_ext        = {small_mant, 2'b00};
  assign small_aligned_hi = shift_sat ? ALIGN_ZERO : (small_ext >> shift_amt);

  // Parallel 5-nibble prefix-OR sticky bit (eliminates 2nd 24-bit barrel shifter, 0-ULP).
  assign nib_nz = {
      (|small_mant[19:16]),
      (|small_mant[15:12]),
      (|small_mant[11:8]),
      (|small_mant[7:4]),
      (|small_mant[3:0])
  };
  assign st_idx = shift_amt - 5'd3;
  assign st_nib = st_idx[4:2];
  assign st_sub = st_idx[1:0];

  always_comb begin
    case (st_nib)
      3'd0: begin
        lo_nib_hit = 1'b0;
        cur_nib    = small_mant[3:0];
      end
      3'd1: begin
        lo_nib_hit = nib_nz[0];
        cur_nib    = small_mant[7:4];
      end
      3'd2: begin
        lo_nib_hit = |nib_nz[1:0];
        cur_nib    = small_mant[11:8];
      end
      3'd3: begin
        lo_nib_hit = |nib_nz[2:0];
        cur_nib    = small_mant[15:12];
      end
      3'd4: begin
        lo_nib_hit = |nib_nz[3:0];
        cur_nib    = small_mant[19:16];
      end
      default: begin
        lo_nib_hit = |nib_nz[4:0];
        cur_nib    = small_mant[23:20];
      end
    endcase

    case (st_sub)
      2'd0:    cur_nib_hit = cur_nib[0];
      2'd1:    cur_nib_hit = |cur_nib[1:0];
      2'd2:    cur_nib_hit = |cur_nib[2:0];
      default: cur_nib_hit = |cur_nib[3:0];
    endcase
  end

  assign sticky_bit     = (!small_zero) &&
      (shift_sat || ((shift_amt >= 5'd3) && (lo_nib_hit || cur_nib_hit)));
  assign s1_small_grs_d = {small_aligned_hi, sticky_bit};

  // rtl-quality: allow sequential-block-without-reset -- reset-free FP32 positive adder pipeline
  always_ff @(posedge i_clk) begin
    s1_valid_q     <= i_op_valid;
    s1_is_nan_q    <= s1_is_nan_d;
    s1_is_inf_q    <= s1_is_inf_d;
    s1_both_zero_q <= s1_both_zero_d;
    s1_big_exp_q   <= s1_big_exp_d;
    s1_big_mant_q  <= s1_big_mant_d;
    s1_small_grs_q <= s1_small_grs_d;
  end

  assign raw_sum = {1'b0, s1_big_mant_q, 3'b000} + {1'b0, s1_small_grs_q};

  always_comb begin
    if (raw_sum[27]) begin
      norm_frac    = raw_sum[26:4];
      round_guard  = raw_sum[3];
      round_sticky = |raw_sum[2:0];
      norm_exp     = {2'b00, s1_big_exp_q} + 10'd1;
    end else begin
      norm_frac    = raw_sum[25:3];
      round_guard  = raw_sum[2];
      round_sticky = raw_sum[1] | raw_sum[0];
      norm_exp     = {2'b00, s1_big_exp_q};
    end

    round_up     = round_guard && (norm_frac[0] || round_sticky);
    rounded_frac = {1'b0, norm_frac} + {23'd0, round_up};
    final_exp    = rounded_frac[23] ? (norm_exp + 10'd1) : norm_exp;
    final_frac   = rounded_frac[22:0];
    exp_overflow = final_exp >= EXP_MAX_NORM;

    if (s1_is_nan_q) begin
      sum_fp32_d = FP32_QNAN;
    end else if (s1_is_inf_q) begin
      sum_fp32_d = FP32_POS_INF;
    end else if (s1_both_zero_q) begin
      sum_fp32_d = FP32_POS_ZERO;
    end else if (exp_overflow) begin
      sum_fp32_d = FP32_POS_INF;
    end else begin
      sum_fp32_d = {1'b0, final_exp[7:0], final_frac};
    end
  end

  // rtl-quality: allow sequential-block-without-reset -- reset-free FP32 positive adder pipeline
  always_ff @(posedge i_clk) begin
    sum_valid_out_q <= s1_valid_q;
    sum_fp32_out_q  <= sum_fp32_d;
  end
endmodule
