// Reset-free DSP48E2 dual-row MAC cell with PCIN->PCOUT cascade and tail extraction.
// RTL_STRUCTURE: behavioral
// RTL_CHILD_INSTANCE_SITES: 0
module airtllm_dsp48e2_cell (
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic               i_clk,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic signed [7:0]  i_act_r0,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic signed [7:0]  i_act_r1,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic signed [7:0]  i_wgt,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic        [2:0]  i_opmode_cfg,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic               i_valid_nz,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic               i_band_en,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic        [47:0] i_pcin,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  output logic        [47:0] o_pcout,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  output logic        [31:0] o_p_r0,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  output logic        [31:0] o_p_r1
);
  logic       mul_active;
  logic [8:0] opmode_d0;
  logic [8:0] opmode_d1_q;
  logic [47:0] p_out_word;
  logic [31:0] p_r0_sext;
  logic [31:0] p_r1_base;
  logic [31:0] p_r1_comp;

  // Decode 3-bit stage config {w_acc_p, z_use_pcin, m_en} into DSP48E2 OPMODE[8:0].
  assign mul_active     = i_opmode_cfg[0] & i_valid_nz & i_band_en;
  assign opmode_d0[3:0] = mul_active      ? 4'b0101 : 4'b0000;
  assign opmode_d0[6:4] = i_opmode_cfg[1] ? 3'b001  : 3'b000;
  assign opmode_d0[8:7] = i_opmode_cfg[2] ? 2'b01   : 2'b00;

  // Delay OPMODE by 1 cycle before OPMODEREG so ALU control aligns with ADREG/BREG -> MREG.
  // rtl-quality: allow sequential-block-without-reset -- pure reset-free DSP48E2 pipeline
  always_ff @(posedge i_clk) begin
    opmode_d1_q <= opmode_d0;
  end

`ifdef SYNTHESIS
  logic [29:0] dsp_a_port;
  logic [17:0] dsp_b_port;
  logic [26:0] dsp_d_port;

  assign dsp_a_port = {{22{i_act_r0[7]}}, i_act_r0};
  assign dsp_b_port = {{10{i_wgt[7]}}, i_wgt};
  assign dsp_d_port = {i_act_r1[7], i_act_r1, 18'd0};

  // All DSP48E2 RST* pins are tied low; group-start clear uses OPMODE[6:4]=3'b000.
  /* verilator lint_off PINCONNECTEMPTY */
  DSP48E2 #(
    .ACASCREG                  (0),
    .ADREG                     (1),
    .ALUMODEREG                (0),
    .AMULTSEL                  ("AD"),
    .AREG                      (0),
    .AUTORESET_PATDET          ("NO_RESET"),
    .AUTORESET_PRIORITY        ("RESET"),
    .A_INPUT                   ("DIRECT"),
    .BCASCREG                  (1),
    .BMULTSEL                  ("B"),
    .BREG                      (1),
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
    .MREG                      (1),
    .OPMODEREG                 (1),
    .PREADDINSEL               ("A"),
    .PREG                      (1),
    .RND                       (48'h0000_0000_0000),
    .USE_MULT                  ("MULTIPLY"),
    .USE_SIMD                  ("ONE48"),
    .USE_WIDEXOR               ("FALSE")
  ) u_dsp48e2 (
    .ACOUT          (),
    .BCOUT          (),
    .CARRYCASCOUT   (),
    .MULTSIGNOUT    (),
    .PCOUT          (o_pcout),
    .OVERFLOW       (),
    .PATTERNBDETECT (),
    .PATTERNDETECT  (),
    .UNDERFLOW      (),
    .CARRYOUT       (),
    .P              (p_out_word),
    .XOROUT         (),
    .ACIN           (30'd0),
    .BCIN           (18'd0),
    .CARRYCASCIN    (1'b0),
    .MULTSIGNIN     (1'b0),
    .PCIN           (i_pcin),
    .ALUMODE        (4'b0000),
    .CARRYINSEL     (3'b000),
    .CLK            (i_clk),
    .INMODE         (5'b00100),
    .OPMODE         (opmode_d1_q),
    .A              (dsp_a_port),
    .B              (dsp_b_port),
    .C              (48'd0),
    .CARRYIN        (1'b0),
    .D              (dsp_d_port),
    .CEA1           (1'b0),
    .CEA2           (1'b0),
    .CEAD           (1'b1),
    .CEALUMODE      (1'b0),
    .CEB1           (1'b0),
    .CEB2           (1'b1),
    .CEC            (1'b0),
    .CECARRYIN      (1'b0),
    .CECTRL         (1'b1),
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
`else
  logic signed [26:0] ad_d_term;
  logic signed [26:0] ad_a_term;
  logic signed [26:0] ad_sum;
  logic signed [17:0] b_sext;
  logic signed [26:0] ad_reg_q;
  logic signed [17:0] b_reg_q;
  logic signed [44:0] m_reg_q;
  logic        [8:0]  opmode_reg_q;
  logic signed [47:0] alu_m_term;
  logic signed [47:0] alu_z_term;
  logic signed [47:0] alu_w_term;
  logic signed [47:0] alu_sum_wz;
  logic signed [47:0] alu_sum_d;
  logic signed [47:0] p_reg_q;

  // Exact cycle-accurate behavioral model matching DSP48E2 ADREG/BREG/MREG/OPMODEREG/PREG.
  assign ad_d_term = $signed({i_act_r1[7], i_act_r1, 18'd0});
  assign ad_a_term = $signed({{19{i_act_r0[7]}}, i_act_r0});
  assign ad_sum    = ad_d_term + ad_a_term;
  assign b_sext    = $signed({{10{i_wgt[7]}}, i_wgt});

  always_comb begin
    if (opmode_reg_q[3:0] == 4'b0101) begin
      alu_m_term = {{3{m_reg_q[44]}}, m_reg_q};
    end else begin
      alu_m_term = 48'sd0;
    end

    if (opmode_reg_q[6:4] == 3'b001) begin
      alu_z_term = $signed(i_pcin);
    end else begin
      alu_z_term = 48'sd0;
    end

    if (opmode_reg_q[8:7] == 2'b01) begin
      alu_w_term = p_reg_q;
    end else begin
      alu_w_term = 48'sd0;
    end

    alu_sum_wz = alu_w_term + alu_z_term;
    alu_sum_d  = alu_sum_wz + alu_m_term;
  end

  // rtl-quality: allow sequential-block-without-reset -- exact model of reset-free DSP48E2
  always_ff @(posedge i_clk) begin
    ad_reg_q     <= ad_sum;
    b_reg_q      <= b_sext;
    m_reg_q      <= ad_reg_q * b_reg_q;
    opmode_reg_q <= opmode_d1_q;
    p_reg_q      <= alu_sum_d;
  end

  assign p_out_word = $unsigned(p_reg_q);
  assign o_pcout    = $unsigned(p_reg_q);
`endif

  // Extract dual-row signed 32-bit sums with two's-complement carry compensation on p[17].
  assign p_r0_sext = {{14{p_out_word[17]}}, p_out_word[17:0]};
  assign p_r1_base = {{2{p_out_word[47]}}, p_out_word[47:18]};
  assign p_r1_comp = p_r1_base + {31'd0, p_out_word[17]};

  assign o_p_r0 = p_r0_sext;
  assign o_p_r1 = p_r1_comp;
endmodule
