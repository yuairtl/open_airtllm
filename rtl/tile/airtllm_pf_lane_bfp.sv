// Single column-band BFP41 Post-Fuse lane (zero-RSTA DSP MAC + parameterized DSP/fabric ALU).
// RTL_STRUCTURE: behavioral
// RTL_CHILD_INSTANCE_SITES: 0
module airtllm_pf_lane_bfp #(
  parameter bit PF_DSP_ALU_EN = 1'b1
) (
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic               i_clk,
  // Shared half-band control strobes (S0 capture & hoisted S5..S7 pipe controls)
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic               i_soft_clr,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic               i_w8_lo_we,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic               i_cap_we,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic               i_step_sel_rb,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic               i_step_w8,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic               i_s5_w8,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic               i_s5_first_k,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic               i_s6_valid,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic               i_snap_shift_en,
  // Direct point-to-point DSP48E2 row-pair outputs for this single (col, band)
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic signed [18:0] i_dsp_ra_s19,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic signed [18:0] i_dsp_rb_s19,
  // Pre-selected row-A/B BF16 activation scale exp, col UE4M3 exp, and S2 12b scale product
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic [7:0]         i_ascale_exp,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic [7:0]         i_wscale_exp,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic [11:0]        i_s2_sm12,
  // Pure-FF 4-deep K-end snapshot FIFO registered head outputs
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  output logic signed [40:0] o_snap_mant,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  output logic signed [9:0]  o_snap_exp,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  output logic               o_snap_valid
);
  localparam bit [7:0] W8_EW_CONST = 8'd130;

  // W_INT8 k_half=0 lo-8 capture & k_half=1 row-A/B capture (breaks cross-tile DSP path).
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic signed [18:0] w8_lo_ra_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic signed [18:0] w8_lo_rb_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic signed [18:0] cap_hi_ra_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic signed [18:0] cap_hi_rb_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic signed [18:0] cap_lo_rb_q;

  // S0 -> S4 per-lane scale-zero and exponent-sum sideband pipeline.
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic               s1_scale_zero_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [8:0]         s1_esum_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic               s2_scale_zero_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [8:0]         s2_esum_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic               s3_scale_zero_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [8:0]         s3_esum_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic               s4_scale_zero_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [8:0]         s4_esum_q;

  // S4 -> S5: 3:1 byte-aligned term register (29b [32:4]; GSR INIT=0 for cold-start 4-state).
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic               s5_term_zero_q = 1'b0;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic signed [28:0] s5_pal_hi_q    = 29'sd0;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic signed [9:0]  s5_eterm_q     = 10'sd0;

  // S5 -> S6: 2-stage BFP41 accumulate midpoint register (exact 2-cycle loop latency).
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic               s6_res_vld_q    = 1'b0;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic               s6_zero_small_q = 1'b0;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic signed [40:0] s6_big_q        = 41'sd0;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic signed [40:0] s6_small_c_q    = 41'sd0;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [2:0]         s6_fine_sh_q    = 3'd0;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic signed [9:0]  s6_emax_q       = 10'sd0;

  // S6 -> S7 snapshot alignment (1c after S6 ALU PREG/FF latches s6_sum).
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic               s7_res_vld_q = 1'b0;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic signed [9:0]  s7_emax_q    = 10'sd0;

  // Bubble-proof 4-deep cyclic ring (slot 0 is S6 ALU output reg; slots 1..3 pure FF, INIT=0).
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic signed [40:0] ring_mant_q [1:3] = '{default: 41'sd0};
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic signed [9:0]  ring_exp_q  [0:3] = '{default: 10'sd0};
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [3:0]         ring_vld_q        = 4'd0;

  // 4-deep pure-FF K-end snapshot FIFO (0 LUTRAM, 0 write mux, 0 read mux, FF head output).
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic signed [40:0] snap_mant_q [0:3] = '{default: 41'sd0};
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic signed [9:0]  snap_exp_q  [0:3] = '{default: 10'sd0};
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [3:0]         snap_vld_q        = 4'd0;

  // Combinational intermediates.
  logic signed [18:0] s0_a_sel;
  logic signed [18:0] s0_d_sel;
  logic [7:0]         s0_ea;
  logic [7:0]         s0_ew;
  logic               s0_scale_zero;
  logic [8:0]         s0_esum;

  logic signed [27:0] s4_p28;
  logic               s4_p28_zero;
  logic               s4_hi16_eq;
  logic               s4_hi8_eq;
  logic [2:0]         s4_esub_k;
  logic signed [7:0]  s4_eterm_hi;
  logic signed [28:0] s4_pal_hi_d;
  logic signed [9:0]  s4_eterm_d;

  logic [1:0]         ring_tap;
  logic signed [40:0] cur_acc_mant;
  logic signed [9:0]  cur_acc_exp;
  logic               ring_vld_sel;
  logic               cur_acc_vld;
  logic signed [40:0] s5_pal_ext;
  logic [9:0]         s5_diff_ta;
  logic signed [10:0] s5_diff_at;
  logic               s5_term_gt;
  logic [9:0]         s5_sh_abs;
  logic               s5_sh_ge32;
  logic               s5_res_vld_d;
  logic               s5_take_term_big;
  logic               s5_zero_small_d;
  logic signed [40:0] s5_big_sel;
  logic signed [40:0] s5_small_sel;
  logic signed [40:0] s5_small_coarse;
  logic [2:0]         s5_fine_sh_d;
  logic signed [9:0]  s5_emax_d;

  logic signed [40:0] s6_mid_shift;
  logic signed [40:0] s6_small_shifted;
  logic signed [40:0] ring_mant_head;

  // S0: pure 2:1 row-A/B select + exponent sum (W8 D-gating runs natively inside DSP INMODE[2]).
  assign s0_a_sel      = i_step_sel_rb ? cap_hi_rb_q : cap_hi_ra_q;
  assign s0_d_sel      = i_step_sel_rb ? cap_lo_rb_q : w8_lo_ra_q;
  assign s0_ea         = i_ascale_exp;
  assign s0_ew         = i_step_w8 ? W8_EW_CONST : i_wscale_exp;
  assign s0_scale_zero = (s0_ea == 8'd0) || (s0_ew == 8'd0);
  assign s0_esum       = {1'b0, s0_ea} + {1'b0, s0_ew};

`ifdef SYNTHESIS
  // S1..S4 MAC DSP48E2: native AREG/DREG/INMODEREG -> ADREG -> MREG -> PREG (0 RST*, 0 inv pins).
  logic [29:0] dsp_mac_a;
  logic [26:0] dsp_mac_d;
  logic [17:0] dsp_mac_b;
  logic [4:0]  dsp_mac_inmode;
  logic [47:0] dsp_mac_p;
  /* verilator lint_off UNUSEDSIGNAL */
  logic [19:0] dsp_mac_p_hi_unused;
  /* verilator lint_on UNUSEDSIGNAL */

  assign dsp_mac_a           = {{11{s0_a_sel[18]}}, s0_a_sel};
  assign dsp_mac_d           = {{8{s0_d_sel[18]}}, s0_d_sel};
  assign dsp_mac_b           = {6'd0, i_s2_sm12};
  assign dsp_mac_inmode      = {2'b00, i_step_w8, 2'b00};
  assign dsp_mac_p_hi_unused = dsp_mac_p[47:28];

  /* verilator lint_off PINCONNECTEMPTY */
  DSP48E2 #(
    .ACASCREG                  (1),
    .ADREG                     (1),
    .ALUMODEREG                (0),
    .AMULTSEL                  ("AD"),
    .AREG                      (1),
    .AUTORESET_PATDET          ("NO_RESET"),
    .AUTORESET_PRIORITY        ("RESET"),
    .A_INPUT                   ("DIRECT"),
    .BCASCREG                  (0),
    .BMULTSEL                  ("B"),
    .BREG                      (0),
    .B_INPUT                   ("DIRECT"),
    .CARRYINREG                (0),
    .CARRYINSELREG             (0),
    .CREG                      (0),
    .DREG                      (1),
    .INMODEREG                 (1),
    .IS_ALUMODE_INVERTED       (4'b0000),
    .IS_CARRYIN_INVERTED       (1'b0),
    .IS_CLK_INVERTED           (1'b0),
    .IS_INMODE_INVERTED        (5'b00000),
    .IS_OPMODE_INVERTED        (9'b000000000),
    .IS_RSTALLCARRYIN_INVERTED (1'b0),
    .IS_RSTALUMODE_INVERTED    (1'b0),
    .IS_RSTA_INVERTED          (1'b0),
    .IS_RSTB_INVERTED          (1'b0),
    .IS_RSTCTRL_INVERTED       (1'b0),
    .IS_RSTC_INVERTED          (1'b0),
    .IS_RSTD_INVERTED          (1'b0),
    .IS_RSTINMODE_INVERTED     (1'b0),
    .IS_RSTM_INVERTED          (1'b0),
    .IS_RSTP_INVERTED          (1'b0),
    .MASK                      (48'h3FFF_FFFF_FFFF),
    .MREG                      (1),
    .OPMODEREG                 (0),
    .PATTERN                   (48'h0000_0000_0000),
    .PREADDINSEL               ("A"),
    .PREG                      (1),
    .RND                       (48'h0000_0000_0000),
    .SEL_MASK                  ("MASK"),
    .SEL_PATTERN               ("PATTERN"),
    .USE_MULT                  ("MULTIPLY"),
    .USE_PATTERN_DETECT        ("NO_PATDET"),
    .USE_SIMD                  ("ONE48"),
    .USE_WIDEXOR               ("FALSE"),
    .XORSIMD                   ("XOR24_48_96")
  ) u_bfp_mac (
    .ACOUT          (),
    .BCOUT          (),
    .CARRYCASCOUT   (),
    .MULTSIGNOUT    (),
    .PCOUT          (),
    .OVERFLOW       (),
    .PATTERNBDETECT (),
    .PATTERNDETECT  (),
    .UNDERFLOW      (),
    .CARRYOUT       (),
    .P              (dsp_mac_p),
    .XOROUT         (),
    .ACIN           (30'd0),
    .BCIN           (18'd0),
    .CARRYCASCIN    (1'b0),
    .MULTSIGNIN     (1'b0),
    .PCIN           (48'd0),
    .ALUMODE        (4'b0000),
    .CARRYINSEL     (3'b000),
    .CLK            (i_clk),
    .INMODE         (dsp_mac_inmode),
    .OPMODE         (9'b00_000_01_01),
    .A              (dsp_mac_a),
    .B              (dsp_mac_b),
    .C              (48'd0),
    .CARRYIN        (1'b0),
    .D              (dsp_mac_d),
    .CEA1           (1'b0),
    .CEA2           (1'b1),
    .CEAD           (1'b1),
    .CEALUMODE      (1'b0),
    .CEB1           (1'b0),
    .CEB2           (1'b0),
    .CEC            (1'b0),
    .CECARRYIN      (1'b0),
    .CECTRL         (1'b0),
    .CED            (1'b1),
    .CEINMODE       (1'b1),
    .CEM            (1'b1),
    .CEP            (1'b1),
    .RSTA           (1'b0),
    .RSTALLCARRYIN  (1'b0),
    .RSTALUMODE     (1'b0),
    .RSTB           (1'b0),
    .RSTC           (1'b0),
    .RSTCTRL        (1'b0),
    .RSTD           (1'b0),
    .RSTINMODE      (1'b0),
    .RSTM           (1'b0),
    .RSTP           (1'b0)
  );
  /* verilator lint_on PINCONNECTEMPTY */

  assign s4_p28 = $signed(dsp_mac_p[27:0]);
`else
  // Cycle-exact behavioral model matching u_bfp_mac (AREG=1, DREG=1, INMODEREG=1, AD/M/PREG=1).
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic               s1_mac_w8_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic signed [18:0] s1_dsp_a_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic signed [18:0] s1_dsp_d_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic signed [19:0] s2_adreg_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic signed [32:0] s3_mreg_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic signed [32:0] s4_preg_q;
  /* verilator lint_off UNUSEDSIGNAL */
  logic [4:0] s4_preg_hi_unused;
  assign s4_preg_hi_unused = s4_preg_q[32:28];
  /* verilator lint_on UNUSEDSIGNAL */

  // rtl-quality: allow sequential-block-without-reset -- exact model of reset-free DSP48E2 MAC
  always_ff @(posedge i_clk) begin
    s1_mac_w8_q <= i_step_w8;
    s1_dsp_a_q  <= s0_a_sel;
    s1_dsp_d_q  <= s0_d_sel;
    s2_adreg_q  <= (s1_mac_w8_q ? $signed({s1_dsp_d_q[18], s1_dsp_d_q}) : 20'sd0) +
        $signed({s1_dsp_a_q[18], s1_dsp_a_q});
    /* verilator lint_off WIDTHEXPAND */
    s3_mreg_q   <= s2_adreg_q * $signed({1'b0, i_s2_sm12});
    /* verilator lint_on WIDTHEXPAND */
    s4_preg_q   <= s3_mreg_q;
  end

  assign s4_p28 = s4_preg_q[27:0];
`endif

  // S4: 3:1 byte-align of 28b signed DSP product into 33b mantissa ([32:4] stored, [3:0] == 0).
  assign s4_p28_zero = (s4_p28 == 28'sd0);
  assign s4_hi16_eq  = (s4_p28[27:12] == {16{s4_p28[27]}});
  assign s4_hi8_eq   = (s4_p28[27:20] == {8{s4_p28[27]}});

  always_comb begin
    if (s4_hi16_eq) begin
      s4_pal_hi_d = {s4_p28[12:0], 16'd0};
      s4_esub_k   = 3'd5;
    end else if (s4_hi8_eq) begin
      s4_pal_hi_d = {s4_p28[20:0], 8'd0};
      s4_esub_k   = 3'd3;
    end else begin
      s4_pal_hi_d = {s4_p28[27], s4_p28};
      s4_esub_k   = 3'd1;
    end
    s4_eterm_hi = $signed({1'b0, s4_esum_q[8:2]}) - $signed({5'd0, s4_esub_k});
    s4_eterm_d  = {s4_eterm_hi, s4_esum_q[1:0]};
  end

  // S5: bubble-proof 4:1 cyclic ring tap + parallel exp diff + swap + pure 4:1 coarse shift.
  always_comb begin
    ring_tap = {!i_s5_w8, !i_s6_valid};
    case (ring_tap)
      2'd0: begin
        cur_acc_mant = ring_mant_head;
        cur_acc_exp  = ring_exp_q[0];
        ring_vld_sel = ring_vld_q[0];
      end
      2'd1: begin
        cur_acc_mant = ring_mant_q[1];
        cur_acc_exp  = ring_exp_q[1];
        ring_vld_sel = ring_vld_q[1];
      end
      2'd2: begin
        cur_acc_mant = ring_mant_q[2];
        cur_acc_exp  = ring_exp_q[2];
        ring_vld_sel = ring_vld_q[2];
      end
      default: begin
        cur_acc_mant = ring_mant_q[3];
        cur_acc_exp  = ring_exp_q[3];
        ring_vld_sel = ring_vld_q[3];
      end
    endcase

    cur_acc_vld = (!i_s5_first_k) && ring_vld_sel;
    s5_pal_ext  = {{8{s5_pal_hi_q[28]}}, s5_pal_hi_q, 4'd0};
    s5_diff_ta  = s5_eterm_q - cur_acc_exp;
    s5_diff_at  = $signed({cur_acc_exp[9], cur_acc_exp}) - $signed({s5_eterm_q[9], s5_eterm_q});
    s5_term_gt  = s5_diff_at[10];
    s5_sh_abs   = s5_term_gt ? s5_diff_ta : s5_diff_at[9:0];
    s5_sh_ge32  = |s5_sh_abs[9:5];

    s5_res_vld_d     = (!s5_term_zero_q) || cur_acc_vld;
    s5_take_term_big = (!s5_term_zero_q) && ((!cur_acc_vld) || s5_term_gt);
    s5_zero_small_d  = s5_term_zero_q || (!cur_acc_vld) || s5_sh_ge32;
    s5_big_sel       = s5_take_term_big ? s5_pal_ext : cur_acc_mant;
    s5_small_sel     = s5_take_term_big ? cur_acc_mant : s5_pal_ext;
    s5_emax_d        = s5_take_term_big ? s5_eterm_q : cur_acc_exp;
    s5_fine_sh_d     = s5_sh_abs[2:0];

    case (s5_sh_abs[4:3])
      2'd0:    s5_small_coarse = s5_small_sel;
      2'd1:    s5_small_coarse = {{8{s5_small_sel[40]}}, s5_small_sel[40:8]};
      2'd2:    s5_small_coarse = {{16{s5_small_sel[40]}}, s5_small_sel[40:16]};
      default: s5_small_coarse = {{24{s5_small_sel[40]}}, s5_small_sel[40:24]};
    endcase
  end

  // S6: pure 4:1 shift (0,2,4,6) + 2:1 fine >>1 feeding DSP48E2 or fabric 41-bit ALU.
  always_comb begin
    case (s6_fine_sh_q[2:1])
      2'd0:    s6_mid_shift = s6_small_c_q;
      2'd1:    s6_mid_shift = {{2{s6_small_c_q[40]}}, s6_small_c_q[40:2]};
      2'd2:    s6_mid_shift = {{4{s6_small_c_q[40]}}, s6_small_c_q[40:4]};
      default: s6_mid_shift = {{6{s6_small_c_q[40]}}, s6_small_c_q[40:6]};
    endcase

    if (s6_fine_sh_q[0]) begin
      s6_small_shifted = {s6_mid_shift[40], s6_mid_shift[40:1]};
    end else begin
      s6_small_shifted = s6_mid_shift;
    end
  end

  generate
    if (PF_DSP_ALU_EN) begin : gen_dsp_alu
`ifdef SYNTHESIS
      // 48-bit DSP48E2 ALU (USE_MULT="NONE", PREG=1): absorbs s6_zero_small_q + 41b add + ring[0].
      logic [47:0] dsp_alu_c;
      logic [47:0] dsp_alu_ab;
      logic [29:0] dsp_alu_a;
      logic [17:0] dsp_alu_b;
      logic [8:0]  dsp_alu_opmode;
      logic [47:0] dsp_alu_p;
      /* verilator lint_off UNUSEDSIGNAL */
      logic [6:0]  dsp_alu_p_hi_unused;
      /* verilator lint_on UNUSEDSIGNAL */

      assign dsp_alu_c           = {{7{s6_big_q[40]}}, s6_big_q};
      assign dsp_alu_ab          = {{7{s6_small_shifted[40]}}, s6_small_shifted};
      assign dsp_alu_a           = dsp_alu_ab[47:18];
      assign dsp_alu_b           = dsp_alu_ab[17:0];
      assign dsp_alu_opmode      = {2'b00, 3'b011, 2'b00, s6_zero_small_q ? 2'b00 : 2'b11};
      assign dsp_alu_p_hi_unused = dsp_alu_p[47:41];

      /* verilator lint_off PINCONNECTEMPTY */
      DSP48E2 #(
        .ACASCREG                  (0),
        .ADREG                     (0),
        .ALUMODEREG                (0),
        .AMULTSEL                  ("A"),
        .AREG                      (0),
        .AUTORESET_PATDET          ("NO_RESET"),
        .AUTORESET_PRIORITY        ("RESET"),
        .A_INPUT                   ("DIRECT"),
        .BCASCREG                  (0),
        .BMULTSEL                  ("B"),
        .BREG                      (0),
        .B_INPUT                   ("DIRECT"),
        .CARRYINREG                (0),
        .CARRYINSELREG             (0),
        .CREG                      (0),
        .DREG                      (0),
        .INMODEREG                 (0),
        .IS_ALUMODE_INVERTED       (4'b0000),
        .IS_CARRYIN_INVERTED       (1'b0),
        .IS_CLK_INVERTED           (1'b0),
        .IS_INMODE_INVERTED        (5'b00000),
        .IS_OPMODE_INVERTED        (9'b000000000),
        .IS_RSTALLCARRYIN_INVERTED (1'b0),
        .IS_RSTALUMODE_INVERTED    (1'b0),
        .IS_RSTA_INVERTED          (1'b0),
        .IS_RSTB_INVERTED          (1'b0),
        .IS_RSTCTRL_INVERTED       (1'b0),
        .IS_RSTC_INVERTED          (1'b0),
        .IS_RSTD_INVERTED          (1'b0),
        .IS_RSTINMODE_INVERTED     (1'b0),
        .IS_RSTM_INVERTED          (1'b0),
        .IS_RSTP_INVERTED          (1'b0),
        .MASK                      (48'h3FFF_FFFF_FFFF),
        .MREG                      (0),
        .OPMODEREG                 (0),
        .PATTERN                   (48'h0000_0000_0000),
        .PREADDINSEL               ("A"),
        .PREG                      (1),
        .RND                       (48'h0000_0000_0000),
        .SEL_MASK                  ("MASK"),
        .SEL_PATTERN               ("PATTERN"),
        .USE_MULT                  ("NONE"),
        .USE_PATTERN_DETECT        ("NO_PATDET"),
        .USE_SIMD                  ("ONE48"),
        .USE_WIDEXOR               ("FALSE"),
        .XORSIMD                   ("XOR24_48_96")
      ) u_bfp_alu (
        .ACOUT          (),
        .BCOUT          (),
        .CARRYCASCOUT   (),
        .MULTSIGNOUT    (),
        .PCOUT          (),
        .OVERFLOW       (),
        .PATTERNBDETECT (),
        .PATTERNDETECT  (),
        .UNDERFLOW      (),
        .CARRYOUT       (),
        .P              (dsp_alu_p),
        .XOROUT         (),
        .ACIN           (30'd0),
        .BCIN           (18'd0),
        .CARRYCASCIN    (1'b0),
        .MULTSIGNIN     (1'b0),
        .PCIN           (48'd0),
        .ALUMODE        (4'b0000),
        .CARRYINSEL     (3'b000),
        .CLK            (i_clk),
        .INMODE         (5'b00000),
        .OPMODE         (dsp_alu_opmode),
        .A              (dsp_alu_a),
        .B              (dsp_alu_b),
        .C              (dsp_alu_c),
        .CARRYIN        (1'b0),
        .D              (27'd0),
        .CEA1           (1'b0),
        .CEA2           (1'b0),
        .CEAD           (1'b0),
        .CEALUMODE      (1'b0),
        .CEB1           (1'b0),
        .CEB2           (1'b0),
        .CEC            (1'b0),
        .CECARRYIN      (1'b0),
        .CECTRL         (1'b0),
        .CED            (1'b0),
        .CEINMODE       (1'b0),
        .CEM            (1'b0),
        .CEP            (i_s6_valid),
        .RSTA           (1'b0),
        .RSTALLCARRYIN  (1'b0),
        .RSTALUMODE     (1'b0),
        .RSTB           (1'b0),
        .RSTC           (1'b0),
        .RSTCTRL        (1'b0),
        .RSTD           (1'b0),
        .RSTINMODE      (1'b0),
        .RSTM           (1'b0),
        .RSTP           (1'b0)
      );
      /* verilator lint_on PINCONNECTEMPTY */

      assign ring_mant_head = $signed(dsp_alu_p[40:0]);
`else
      // Cycle-exact behavioral model matching DSP48E2 USE_MULT="NONE", PREG=1, CEP=i_s6_valid.
      logic signed [40:0] alu_small_gated;
      logic signed [40:0] alu_sum_d;
      (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
      logic signed [40:0] alu_p_reg_q = 41'sd0;

      assign alu_small_gated = s6_zero_small_q ? 41'sd0 : s6_small_shifted;
      assign alu_sum_d       = s6_big_q + alu_small_gated;

      // rtl-quality: allow sequential-block-without-reset -- exact model of reset-free DSP ALU
      always_ff @(posedge i_clk) begin
        if (i_s6_valid) begin
          alu_p_reg_q <= alu_sum_d;
        end
      end

      assign ring_mant_head = alu_p_reg_q;
`endif
    end else begin : gen_fab_alu
      // Fabric 41-bit CARRY8 BFP41 accumulate reg (CH2 250 MHz: frees 48 DSPs, 0-ULP exact).
      logic signed [40:0] alu_small_gated;
      logic signed [40:0] alu_sum_d;
      (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
      logic signed [40:0] alu_p_reg_q = 41'sd0;

      assign alu_small_gated = s6_zero_small_q ? 41'sd0 : s6_small_shifted;
      assign alu_sum_d       = s6_big_q + alu_small_gated;

      // rtl-quality: allow sequential-block-without-reset -- reset-free fabric BFP41 ALU
      always_ff @(posedge i_clk) begin
        if (i_s6_valid) begin
          alu_p_reg_q <= alu_sum_d;
        end
      end

      assign ring_mant_head = alu_p_reg_q;
    end
  endgenerate

  // Reset-free pipelined lane datapath (only ring/snap valid masks cleared by i_soft_clr).
  // rtl-quality: allow sequential-block-without-reset -- reset-free DSP48E2 + pure-FF BFP41 lane
  always_ff @(posedge i_clk) begin
    // W_INT8 k_half=0 lo-8 capture & k_half=1 row-A/B capture.
    if (i_w8_lo_we) begin
      w8_lo_ra_q <= i_dsp_ra_s19;
      w8_lo_rb_q <= i_dsp_rb_s19;
    end
    if (i_cap_we) begin
      cap_hi_ra_q <= i_dsp_ra_s19;
      cap_hi_rb_q <= i_dsp_rb_s19;
      cap_lo_rb_q <= w8_lo_rb_q;
    end

    // Ring and snapshot validity masks (per-lane S6 CE & half-band snap CE).
    if (i_soft_clr) begin
      ring_vld_q <= 4'd0;
      snap_vld_q <= 4'd0;
    end else begin
      if (i_s6_valid) begin
        ring_vld_q <= {ring_vld_q[2:0], s6_res_vld_q};
      end
      if (i_snap_shift_en) begin
        snap_vld_q <= {s7_res_vld_q, snap_vld_q[3:1]};
      end
    end

    // S0 -> S4 per-lane scale-zero & esum sideband aligned to u_bfp_mac.
    s1_scale_zero_q <= s0_scale_zero;
    s1_esum_q       <= s0_esum;
    s2_scale_zero_q <= s1_scale_zero_q;
    s2_esum_q       <= s1_esum_q;
    s3_scale_zero_q <= s2_scale_zero_q;
    s3_esum_q       <= s2_esum_q;
    s4_scale_zero_q <= s3_scale_zero_q;
    s4_esum_q       <= s3_esum_q;

    // S4 -> S5 byte-aligned term register.
    s5_term_zero_q <= s4_scale_zero_q || s4_p28_zero;
    s5_pal_hi_q    <= s4_pal_hi_d;
    s5_eterm_q     <= s4_eterm_d;

    // S5 -> S6 BFP41 accumulate midpoint register.
    s6_res_vld_q    <= s5_res_vld_d;
    s6_zero_small_q <= s5_zero_small_d;
    s6_big_q        <= s5_big_sel;
    s6_small_c_q    <= s5_small_coarse;
    s6_fine_sh_q    <= s5_fine_sh_d;
    s6_emax_q       <= s5_emax_d;

    // S6 -> S7 snapshot alignment registers (captures ring_mant_head 1c after S6 ALU edge).
    s7_res_vld_q <= s6_res_vld_q;
    s7_emax_q    <= s6_emax_q;

    // Pure-FF cyclic ring shift stages [1..3] (slot [0] is S6 ALU output register).
    if (i_s6_valid) begin
      ring_exp_q[0]  <= s6_emax_q;
      ring_mant_q[1] <= ring_mant_head;
      ring_exp_q[1]  <= ring_exp_q[0];
      ring_mant_q[2] <= ring_mant_q[1];
      ring_exp_q[2]  <= ring_exp_q[1];
      ring_mant_q[3] <= ring_mant_q[2];
      ring_exp_q[3]  <= ring_exp_q[2];
    end

    // Pure-FF 4-deep K-end snapshot FIFO shift on hoisted half-band S7 push or drain pop.
    if (i_snap_shift_en) begin
      snap_mant_q[3] <= ring_mant_head;
      snap_exp_q[3]  <= s7_emax_q;
      snap_mant_q[2] <= snap_mant_q[3];
      snap_exp_q[2]  <= snap_exp_q[3];
      snap_mant_q[1] <= snap_mant_q[2];
      snap_exp_q[1]  <= snap_exp_q[2];
      snap_mant_q[0] <= snap_mant_q[1];
      snap_exp_q[0]  <= snap_exp_q[1];
    end
  end

  assign o_snap_mant  = snap_mant_q[0];
  assign o_snap_exp   = snap_exp_q[0];
  assign o_snap_valid = snap_vld_q[0];
endmodule
