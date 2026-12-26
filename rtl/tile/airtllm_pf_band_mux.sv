// Local per-band registered 2:1 half-selector (8 -> 4 lanes) for BFP41 Post-Fuse snapshots.
// RTL_STRUCTURE: behavioral
// RTL_CHILD_INSTANCE_SITES: 0
module airtllm_pf_band_mux (
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic         i_clk,
  // Registered per-band half select (0: cols 0..3, 1: cols 4..7)
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic         i_drain_half_sel,
  // 8-lane registered FIFO head inputs from this single band
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic [327:0] i_lane_mant_bus,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic [79:0]  i_lane_exp_bus,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic [7:0]   i_lane_valid_bus,
  // Narrowed 4-lane registered snapshot outputs (208b total per band)
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  output logic [163:0] o_band_mant_q,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  output logic [39:0]  o_band_exp_q,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  output logic [3:0]   o_band_valid_q
);
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [163:0] band_mant_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [39:0]  band_exp_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [3:0]   band_valid_q;

  // Reset-free local 2:1 half mux + FF stage (104 LUT6_2 / 208 FFs per band, 0 MUXF7).
  // rtl-quality: allow sequential-block-without-reset -- reset-free local band snapshot mux
  always_ff @(posedge i_clk) begin
    band_mant_q  <= i_drain_half_sel ? i_lane_mant_bus[327:164] : i_lane_mant_bus[163:0];
    band_exp_q   <= i_drain_half_sel ? i_lane_exp_bus[79:40]    : i_lane_exp_bus[39:0];
    band_valid_q <= i_drain_half_sel ? i_lane_valid_bus[7:4]    : i_lane_valid_bus[3:0];
  end

  assign o_band_mant_q  = band_mant_q;
  assign o_band_exp_q   = band_exp_q;
  assign o_band_valid_q = band_valid_q;
endmodule
