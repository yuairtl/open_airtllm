// Dual-head 8-lane DSP48E2 D+A pre-adder MAC with PREG p0/p1 split and 3-stage CARRY8 adder tree.
// RTL_STRUCTURE: behavioral
// RTL_CHILD_INSTANCE_SITES: 0
module airtllm_fa2_da_mac_pair #(
  parameter bit OP_A_UNSIGNED = 1'b0
) (
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic               i_clk,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic               i_mac_valid,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic [63:0]        i_a_h0,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic [63:0]        i_a_h1,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic [71:0]        i_b_s9,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  output logic               o_mac_valid_q,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  output logic signed [20:0] o_dot_h0_q,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  output logic signed [20:0] o_dot_h1_q
);
  localparam int unsigned NUM_LANES     = 8;
  localparam int unsigned PIPE_LAT_CYC  = 7;

  logic [47:0]        dsp_p_raw    [0:NUM_LANES-1];
  logic               valid_pipe_q [0:PIPE_LAT_CYC-1];

  // Stage 0 (T+4): per-DSP PREG split into signed 21b p0 and carry-compensated signed 21b p1.
  (* direct_reset = "no", extract_reset = "no" *)
  logic signed [20:0] p0_s0_q [0:NUM_LANES-1];
  (* direct_reset = "no", extract_reset = "no" *)
  logic signed [20:0] p1_s0_q [0:NUM_LANES-1];

  // Stages 1..3 (T+5..T+7): explicit 3-stage balanced CARRY8 adder tree (zero PCIN cascade).
  (* direct_reset = "no", extract_reset = "no" *)
  logic signed [20:0] p0_s1_q [0:3];
  (* direct_reset = "no", extract_reset = "no" *)
  logic signed [20:0] p1_s1_q [0:3];
  (* direct_reset = "no", extract_reset = "no" *)
  logic signed [20:0] p0_s2_q [0:1];
  (* direct_reset = "no", extract_reset = "no" *)
  logic signed [20:0] p1_s2_q [0:1];
  (* direct_reset = "no", extract_reset = "no" *)
  logic signed [20:0] p0_s3_q;
  (* direct_reset = "no", extract_reset = "no" *)
  logic signed [20:0] p1_s3_q;

  genvar lane;
  generate
    for (lane = 0; lane < NUM_LANES; lane = lane + 1) begin : gen_da_dsp
      logic [7:0]  a_h0_byte;
      logic [7:0]  a_h1_byte;
      logic [8:0]  b_s9_word;
      logic [29:0] dsp_a_in;
      logic [26:0] dsp_d_in;
      logic [17:0] dsp_b_in;

      assign a_h0_byte = i_a_h0[lane * 8 +: 8];
      assign a_h1_byte = i_a_h1[lane * 8 +: 8];
      assign b_s9_word = i_b_s9[lane * 9 +: 9];

      assign dsp_a_in  = OP_A_UNSIGNED ? {22'd0, a_h0_byte}
                                       : {{22{a_h0_byte[7]}}, a_h0_byte};
      assign dsp_d_in  = OP_A_UNSIGNED ? {1'b0, a_h1_byte, 18'd0}
                                       : {a_h1_byte[7], a_h1_byte, 18'd0};
      assign dsp_b_in  = {{9{b_s9_word[8]}}, b_s9_word};

`ifdef SYNTHESIS
      /* verilator lint_off PINCONNECTEMPTY */
      DSP48E2 #(
        .AMULTSEL                   ("AD"),
        .A_INPUT                    ("DIRECT"),
        .BMULTSEL                   ("B"),
        .B_INPUT                    ("DIRECT"),
        .PREADDINSEL                ("A"),
        .RND                        (48'h0000_0000_0000),
        .USE_MULT                   ("MULTIPLY"),
        .USE_SIMD                   ("ONE48"),
        .USE_WIDEXOR                ("FALSE"),
        .XORSIMD                    ("XOR24_48_96"),
        .AUTORESET_PATDET           ("NO_RESET"),
        .AUTORESET_PRIORITY         ("RESET"),
        .MASK                       (48'h3FFF_FFFF_FFFF),
        .PATTERN                    (48'h0000_0000_0000),
        .SEL_MASK                   ("MASK"),
        .SEL_PATTERN                ("PATTERN"),
        .USE_PATTERN_DETECT         ("NO_PATDET"),
        .IS_ALUMODE_INVERTED        (4'b0000),
        .IS_CARRYIN_INVERTED        (1'b0),
        .IS_CLK_INVERTED            (1'b0),
        .IS_INMODE_INVERTED         (5'b00000),
        .IS_OPMODE_INVERTED         (9'b000000000),
        .IS_RSTALLCARRYIN_INVERTED  (1'b0),
        .IS_RSTALUMODE_INVERTED     (1'b0),
        .IS_RSTA_INVERTED           (1'b0),
        .IS_RSTB_INVERTED           (1'b0),
        .IS_RSTCTRL_INVERTED        (1'b0),
        .IS_RSTC_INVERTED           (1'b0),
        .IS_RSTD_INVERTED           (1'b0),
        .IS_RSTINMODE_INVERTED      (1'b0),
        .IS_RSTM_INVERTED           (1'b0),
        .IS_RSTP_INVERTED           (1'b0),
        .ACASCREG                   (0),
        .ADREG                      (1),
        .ALUMODEREG                 (0),
        .AREG                       (0),
        .BCASCREG                   (1),
        .BREG                       (1),
        .CARRYINREG                 (0),
        .CARRYINSELREG              (0),
        .CREG                       (0),
        .DREG                       (0),
        .INMODEREG                  (0),
        .MREG                       (1),
        .OPMODEREG                  (0),
        .PREG                       (1)
      ) u_dsp48e2 (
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
        .P              (dsp_p_raw[lane]),
        .XOROUT         (),
        .ACIN           (30'd0),
        .BCIN           (18'd0),
        .CARRYCASCIN    (1'b0),
        .MULTSIGNIN     (1'b0),
        .PCIN           (48'd0),
        .ALUMODE        (4'b0000),
        .CARRYINSEL     (3'b000),
        .CLK            (i_clk),
        .INMODE         (5'b00100),
        .OPMODE         (9'b00_000_01_01),
        .A              (dsp_a_in),
        .B              (dsp_b_in),
        .C              (48'd0),
        .CARRYIN        (1'b0),
        .D              (dsp_d_in),
        .CEA1           (1'b0),
        .CEA2           (1'b0),
        .CEAD           (1'b1),
        .CEALUMODE      (1'b1),
        .CEB1           (1'b0),
        .CEB2           (1'b1),
        .CEC            (1'b0),
        .CECARRYIN      (1'b0),
        .CECTRL         (1'b1),
        .CED            (1'b0),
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
`else
      // Cycle-exact behavioral model matching ADREG=1, BREG=1, MREG=1, PREG=1 (3 cycles).
      logic signed [26:0] ad_reg_q;
      logic signed [17:0] b_reg_q;
      logic signed [44:0] m_reg_q;
      logic signed [47:0] p_reg_q;

      /* verilator lint_off UNUSEDSIGNAL */
      logic [2:0] a_upper_unused;
      /* verilator lint_on UNUSEDSIGNAL */

      assign a_upper_unused = dsp_a_in[29:27];

      // rtl-quality: allow sequential-block-without-reset -- reset-free DSP48E2 behavioral pipeline
      always_ff @(posedge i_clk) begin
        ad_reg_q <= $signed(dsp_d_in) + $signed(dsp_a_in[26:0]);
        b_reg_q  <= $signed(dsp_b_in);
        m_reg_q  <= ad_reg_q * b_reg_q;
        p_reg_q  <= {{3{m_reg_q[44]}}, m_reg_q};
      end

      assign dsp_p_raw[lane] = p_reg_q;
`endif
    end
  endgenerate

  // Reset-free PREG split, carry compensation, and 3-stage balanced CARRY8 adder tree.
  // rtl-quality: allow sequential-block-without-reset -- reset-free DSP adder-tree datapath
  always_ff @(posedge i_clk) begin
    valid_pipe_q[0] <= i_mac_valid;
    for (int stg = 1; stg < PIPE_LAT_CYC; stg = stg + 1) begin
      valid_pipe_q[stg] <= valid_pipe_q[stg - 1];
    end

    // T+4: split each DSP PREG into signed 21b p0 and carry-compensated signed 21b p1.
    for (int idx = 0; idx < NUM_LANES; idx = idx + 1) begin
      p0_s0_q[idx] <= $signed({{3{dsp_p_raw[idx][17]}}, dsp_p_raw[idx][17:0]});
      p1_s0_q[idx] <= $signed(dsp_p_raw[idx][38:18]) + $signed({20'd0, dsp_p_raw[idx][17]});
    end

    // T+5: balanced adder-tree stage 1 (4 pairwise sums).
    for (int pair_i = 0; pair_i < 4; pair_i = pair_i + 1) begin
      p0_s1_q[pair_i] <= p0_s0_q[2 * pair_i] + p0_s0_q[(2 * pair_i) + 1];
      p1_s1_q[pair_i] <= p1_s0_q[2 * pair_i] + p1_s0_q[(2 * pair_i) + 1];
    end

    // T+6: balanced adder-tree stage 2 (2 quad sums).
    p0_s2_q[0] <= p0_s1_q[0] + p0_s1_q[1];
    p0_s2_q[1] <= p0_s1_q[2] + p0_s1_q[3];
    p1_s2_q[0] <= p1_s1_q[0] + p1_s1_q[1];
    p1_s2_q[1] <= p1_s1_q[2] + p1_s1_q[3];

    // T+7: balanced adder-tree stage 3 (final 8-lane dot product).
    p0_s3_q <= p0_s2_q[0] + p0_s2_q[1];
    p1_s3_q <= p1_s2_q[0] + p1_s2_q[1];
  end

  assign o_mac_valid_q = valid_pipe_q[PIPE_LAT_CYC - 1];
  assign o_dot_h0_q = p0_s3_q;
  assign o_dot_h1_q = p1_s3_q;
endmodule
