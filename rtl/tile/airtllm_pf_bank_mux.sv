// Registered 3:1 band-selector (3 bands -> 4 lanes) for BFP41 Post-Fuse half-bank snapshots.
// RTL_STRUCTURE: behavioral
// RTL_CHILD_INSTANCE_SITES: 0
module airtllm_pf_bank_mux (
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic         i_clk,
  // Registered band select aligned to u_pf_band_mux output cycle (0: band A, 1: band B, 2: band C)
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic [1:0]   i_drain_band_sel,
  // 3 x 208b narrowed registered band snapshot buses
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic [163:0] i_band_a_mant,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic [163:0] i_band_b_mant,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic [163:0] i_band_c_mant,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic [39:0]  i_band_a_exp,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic [39:0]  i_band_b_exp,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic [39:0]  i_band_c_exp,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic [3:0]   i_band_a_valid,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic [3:0]   i_band_b_valid,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic [3:0]   i_band_c_valid,
  // Final 4-lane registered snapshot outputs to u_pf_drain_deq (208b total, 6x wire cut)
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  output logic [163:0] o_snap_mant_q,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  output logic [39:0]  o_snap_exp_q,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  output logic [3:0]   o_snap_valid_q
);
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [163:0] snap_mant_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [39:0]  snap_exp_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [3:0]   snap_valid_q;

  logic [163:0] snap_mant_d;
  logic [39:0]  snap_exp_d;
  logic [3:0]   snap_valid_d;

  always_comb begin
    case (i_drain_band_sel)
      2'd0: begin
        snap_mant_d  = i_band_a_mant;
        snap_exp_d   = i_band_a_exp;
        snap_valid_d = i_band_a_valid;
      end
      2'd1: begin
        snap_mant_d  = i_band_b_mant;
        snap_exp_d   = i_band_b_exp;
        snap_valid_d = i_band_b_valid;
      end
      default: begin
        snap_mant_d  = i_band_c_mant;
        snap_exp_d   = i_band_c_exp;
        snap_valid_d = i_band_c_valid;
      end
    endcase
  end

  // Reset-free 3:1 band mux + FF stage (208 LUT6 / 208 FFs, absorbs d0b_mant/exp/vld_q).
  // rtl-quality: allow sequential-block-without-reset -- reset-free 3:1 bank snapshot mux
  always_ff @(posedge i_clk) begin
    snap_mant_q  <= snap_mant_d;
    snap_exp_q   <= snap_exp_d;
    snap_valid_q <= snap_valid_d;
  end

  assign o_snap_mant_q  = snap_mant_q;
  assign o_snap_exp_q   = snap_exp_q;
  assign o_snap_valid_q = snap_valid_q;
endmodule
