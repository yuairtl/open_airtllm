// Behavioral delay and sign-flip core for one 14-cycle Newton-Raphson rsqrt iteration.
// RTL_STRUCTURE: behavioral
// RTL_CHILD_INSTANCE_SITES: 0
module airtllm_fp32_nr_step_core (
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic        i_clk,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic [31:0] i_y_in,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic [31:0] i_half_x_in,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic [31:0] i_hxyy_fp32,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  output logic [31:0] o_half_x_dly2_q,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  output logic [31:0] o_y_dly12_q,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  output logic [31:0] o_half_x_out_q,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  output logic [31:0] o_neg_hxyy
);
  localparam int unsigned Y_SRL_STAGES  = 11;
  localparam int unsigned HX_SRL_STAGES = 11;

  // Single-tap depth-11 SRL16E + tail FDRE chains; keep early hx[0..1] tap as plain FFs.
  (* direct_reset = "no", extract_reset = "no", srl_style = "srl_reg" *)
  logic [31:0] y_srl_q   [0:Y_SRL_STAGES-1];
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [31:0] y_dly12_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [31:0] hx_s0_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [31:0] hx_s1_q;
  (* direct_reset = "no", extract_reset = "no", srl_style = "srl_reg" *)
  logic [31:0] hx_srl_q  [0:HX_SRL_STAGES-1];
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [31:0] hx_out_q;

  assign o_half_x_dly2_q = hx_s1_q;
  assign o_y_dly12_q     = y_dly12_q;
  assign o_half_x_out_q  = hx_out_q;
  assign o_neg_hxyy      = {~i_hxyy_fp32[31], i_hxyy_fp32[30:0]};

  // rtl-quality: allow sequential-block-without-reset -- reset-free NR sideband delay chain
  always_ff @(posedge i_clk) begin
    y_srl_q[0] <= i_y_in;
    for (int idx = 1; idx < Y_SRL_STAGES; idx = idx + 1) begin
      y_srl_q[idx] <= y_srl_q[idx - 1];
    end
    y_dly12_q <= y_srl_q[Y_SRL_STAGES - 1];

    hx_s0_q     <= i_half_x_in;
    hx_s1_q     <= hx_s0_q;
    hx_srl_q[0] <= hx_s1_q;
    for (int idx = 1; idx < HX_SRL_STAGES; idx = idx + 1) begin
      hx_srl_q[idx] <= hx_srl_q[idx - 1];
    end
    hx_out_q <= hx_srl_q[HX_SRL_STAGES - 1];
  end
endmodule
