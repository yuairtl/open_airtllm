// Local 4-DSP48E2 2-in-1 packed 8x4 scale multiplier (8 cols/band, 2c MREG+PREG, reset-free).
// RTL_STRUCTURE: behavioral
// RTL_CHILD_INSTANCE_SITES: 0
module airtllm_pf_scale_mul4 (
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic        i_clk,
  // Per-half-group (lo4=[0], hi4=[1]) registered W_INT8 mode select (S0)
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic [1:0]  i_step_w8_pair,
  // Shared band BF16 activation scale mantissa fraction (ma = {1'b1, i_ascale_frac}, S0)
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic [6:0]  i_ascale_frac,
  // Per-column UE4M3 weight scale fraction bus (8 cols x 3b = 24b, S0)
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic [23:0] i_wscale_frac_bus,
  // Registered S2 12-bit unsigned scale products (8 cols x 12b = 96b, PREG output)
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  output logic [95:0] o_s2_sm12_bus_q
);
  localparam int unsigned NUM_PAIRS   = 4;
  localparam bit [3:0]    W8_MW_CONST = 4'd1;

  logic [7:0] ma_u8;
  assign ma_u8 = {1'b1, i_ascale_frac};

  genvar pair_idx;
  generate
    for (pair_idx = 0; pair_idx < NUM_PAIRS; pair_idx++) begin : gen_pair
      localparam int unsigned HALF_BIT = (pair_idx >= 2) ? 1 : 0;
      localparam int unsigned LO_FRAC  = pair_idx * 6;
      localparam int unsigned HI_FRAC  = (pair_idx * 6) + 3;
      localparam int unsigned OUT_LO   = pair_idx * 24;

      logic [3:0] mw_lo;
      logic [3:0] mw_hi;

      assign mw_lo = i_step_w8_pair[HALF_BIT] ? W8_MW_CONST :
          {1'b1, i_wscale_frac_bus[LO_FRAC + 2 : LO_FRAC]};
      assign mw_hi = i_step_w8_pair[HALF_BIT] ? W8_MW_CONST :
          {1'b1, i_wscale_frac_bus[HI_FRAC + 2 : HI_FRAC]};

`ifdef SYNTHESIS
      // Max mw_lo * ma_u8 = 15 * 255 = 3825 < 4096 = 2^12 -> zero carry into P[23:12].
      logic [29:0] dsp_a_in;
      logic [17:0] dsp_b_in;
      logic [47:0] dsp_p_out;
      /* verilator lint_off UNUSEDSIGNAL */
      logic [23:0] dsp_p_hi_unused;
      /* verilator lint_on UNUSEDSIGNAL */

      assign dsp_a_in        = {14'd0, mw_hi, 8'd0, mw_lo};
      assign dsp_b_in        = {10'd0, ma_u8};
      assign dsp_p_hi_unused = dsp_p_out[47:24];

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
      ) u_dsp_scale_mul (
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
        .P              (dsp_p_out),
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
        .OPMODE         (9'b00_000_01_01),
        .A              (dsp_a_in),
        .B              (dsp_b_in),
        .C              (48'd0),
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

      assign o_s2_sm12_bus_q[OUT_LO + 23 : OUT_LO] = dsp_p_out[23:0];
`else
      // Cycle-exact 2-stage behavioral model matching AREG=0, BREG=0, MREG=1, PREG=1.
      logic [23:0] packed_prod_d;
      (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
      logic [23:0] m_reg_q;
      (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
      logic [23:0] p_reg_q;

      assign packed_prod_d = {8'd0, mw_hi, 8'd0, mw_lo} * {16'd0, ma_u8};

      // rtl-quality: allow sequential-block-without-reset -- exact model of reset-free DSP48E2
      always_ff @(posedge i_clk) begin
        m_reg_q <= packed_prod_d;
        p_reg_q <= m_reg_q;
      end

      assign o_s2_sm12_bus_q[OUT_LO + 23 : OUT_LO] = p_reg_q;
`endif
    end
  endgenerate
endmodule
