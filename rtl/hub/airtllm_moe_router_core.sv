// Behavioral core for MoE Router: Stage-2 reset, local 1-stage hub_cfg shadow, tuser demux.
// RTL_STRUCTURE: behavioral
// RTL_CHILD_INSTANCE_SITES: 0
module airtllm_moe_router_core (
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic         i_clk,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic         i_rst_n,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         i_hub_cfg_valid,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic [127:0] i_hub_cfg_word,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         o_cfg_valid_q,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [127:0] o_cfg_word_q,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         s_axis_ar_in_tvalid,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         s_axis_ar_in_tready,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic [3:0]   s_axis_ar_in_tuser,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         s_axis_ar_in_tlast,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         m_axis_gate_tvalid,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         m_axis_gate_tready,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         m_axis_exp_tvalid,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         m_axis_exp_tready
);
  // Stage-2 synchronous local reset register for 1-stage hub_cfg valid shadow.
  (* CLOCK_BUFFER_TYPE = "NONE", shreg_extract = "no" *)
  logic         local_rst_n_q;

  // Local 1-stage s_hub_cfg shadow registers (plain FFs, 0 keep LUT1s).
  logic         cfg_valid_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [127:0] cfg_word_q;

  logic         ar_is_gate;

  /* verilator lint_off UNUSEDSIGNAL */
  logic         ar_tlast_unused;
  /* verilator lint_on UNUSEDSIGNAL */

  assign ar_tlast_unused = s_axis_ar_in_tlast;
  assign o_cfg_valid_q   = cfg_valid_q;
  assign o_cfg_word_q    = cfg_word_q;

  // Stage-2 local synchronous reset register.
  // rtl-quality: allow sequential-block-without-reset -- Stage-2 synchronous reset register
  always_ff @(posedge i_clk) begin
    local_rst_n_q <= i_rst_n;
  end

  // Local 1-stage s_hub_cfg shadow register (control valid reset, payload reset-free).
  always_ff @(posedge i_clk) begin
    if (!local_rst_n_q) begin
      cfg_valid_q <= 1'b0;
    end else begin
      cfg_valid_q <= i_hub_cfg_valid;
    end
  end

  // rtl-quality: allow sequential-block-without-reset -- 1-stage local hub_cfg payload shadow
  always_ff @(posedge i_clk) begin
    if (i_hub_cfg_valid) begin
      cfg_word_q <= i_hub_cfg_word;
    end
  end

  // Demux s_axis_ar_in by tuser: TUSER_MOE_GATE -> gate_topk, TUSER_RES_FP32 -> scat_drain.
  assign ar_is_gate          = (s_axis_ar_in_tuser == airtllm_pkg::TUSER_MOE_GATE);
  assign m_axis_gate_tvalid  = s_axis_ar_in_tvalid && ar_is_gate;
  assign m_axis_exp_tvalid   = s_axis_ar_in_tvalid && (!ar_is_gate);
  assign s_axis_ar_in_tready = ar_is_gate ? m_axis_gate_tready : m_axis_exp_tready;
endmodule
