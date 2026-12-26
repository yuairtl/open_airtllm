// Half-band shared S1..S5 ctrl & 4-pair S6/S7 fanout isolation (FO <= 460, -144 CS chip-wide).
// RTL_STRUCTURE: behavioral
// RTL_CHILD_INSTANCE_SITES: 0
module airtllm_pf_band_ctrl (
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic       i_clk,
  // Per-half-group (lo4=[0], hi4=[1]) registered S0 control strobes & snapshot pop
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic [1:0] i_soft_clr_pair,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic [1:0] i_step_valid_pair,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic [1:0] i_step_w8_pair,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic [1:0] i_step_first_k_pair,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic [1:0] i_step_k_last_pair,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic [1:0] i_snap_pop_pair,
  // Half-band S5 controls (lo4=[0], hi4=[1]) & 4-pair-replicated S6/S7 strobes (FO <= 460)
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  output logic [1:0] o_s5_w8_pair,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  output logic [1:0] o_s5_first_k_pair,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  output logic [7:0] o_s6_valid_lane,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  output logic [7:0] o_snap_shift_en_lane
);
  genvar half_idx;
  generate
    for (half_idx = 0; half_idx < 2; half_idx++) begin : gen_half
      localparam int unsigned LANE_LO = half_idx * 4;

      // Intermediate pipeline stages (no eq_no -> Vivado shares S1..S4 freely).
      (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
      logic s1_valid_q;
      (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
      logic s2_valid_q;
      (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
      logic s3_valid_q;
      (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
      logic s4_valid_q;
      (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
      logic s5_valid_q;

      (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
      logic s1_w8_q;
      (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
      logic s2_w8_q;
      (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
      logic s3_w8_q;
      (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
      logic s4_w8_q;

      (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
      logic s1_first_k_q;
      (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
      logic s2_first_k_q;
      (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
      logic s3_first_k_q;
      (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
      logic s4_first_k_q;

      (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
      logic s1_k_last_q;
      (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
      logic s2_k_last_q;
      (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
      logic s3_k_last_q;
      (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
      logic s4_k_last_q;
      (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
      logic s5_k_last_q;
      (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
      logic s6_k_last_q;

      // Half-band S5 leaf drivers (2x per band: lo4 & hi4).
      (* equivalent_register_removal = "no", shreg_extract = "no",
         direct_reset = "no", extract_reset = "no" *)
      logic s5_w8_q;
      (* equivalent_register_removal = "no", shreg_extract = "no",
         direct_reset = "no", extract_reset = "no" *)
      logic s5_first_k_q;

      // Pair-of-lanes scalar S6/S7 FFs (2 pairs/half = 4/band: FO <= 460, -144 CS chip-wide).
      genvar pair_idx;
      for (pair_idx = 0; pair_idx < 2; pair_idx++) begin : gen_s6_pair
        localparam int unsigned PAIR_LO = LANE_LO + (pair_idx * 2);

        (* dont_touch = "true", equivalent_register_removal = "no", shreg_extract = "no",
           direct_reset = "no", extract_reset = "no" *)
        logic s6_valid_pair_q;
        (* dont_touch = "true", equivalent_register_removal = "no", shreg_extract = "no",
           direct_reset = "no", extract_reset = "no" *)
        logic s7_snap_push_pair_q;
        logic snap_shift_en_pair;

        // rtl-quality: allow sequential-block-without-reset -- soft-cleared pair S6/S7 FFs
        always_ff @(posedge i_clk) begin
          if (i_soft_clr_pair[half_idx]) begin
            s6_valid_pair_q     <= 1'b0;
            s7_snap_push_pair_q <= 1'b0;
          end else begin
            s6_valid_pair_q     <= s5_valid_q;
            s7_snap_push_pair_q <= s6_valid_pair_q && s6_k_last_q;
          end
        end

        assign snap_shift_en_pair                      =
            s7_snap_push_pair_q || i_snap_pop_pair[half_idx];
        assign o_s6_valid_lane[PAIR_LO +: 2]           = {2{s6_valid_pair_q}};
        assign o_snap_shift_en_lane[PAIR_LO +: 2]      = {2{snap_shift_en_pair}};
      end

      // rtl-quality: allow sequential-block-without-reset -- reset-free soft-cleared lane ctrl
      always_ff @(posedge i_clk) begin
        if (i_soft_clr_pair[half_idx]) begin
          s1_valid_q <= 1'b0;
          s2_valid_q <= 1'b0;
          s3_valid_q <= 1'b0;
          s4_valid_q <= 1'b0;
          s5_valid_q <= 1'b0;
        end else begin
          s1_valid_q <= i_step_valid_pair[half_idx];
          s2_valid_q <= s1_valid_q;
          s3_valid_q <= s2_valid_q;
          s4_valid_q <= s3_valid_q;
          s5_valid_q <= s4_valid_q;
        end

        s1_w8_q      <= i_step_w8_pair[half_idx];
        s2_w8_q      <= s1_w8_q;
        s3_w8_q      <= s2_w8_q;
        s4_w8_q      <= s3_w8_q;
        s5_w8_q      <= s4_w8_q;

        s1_first_k_q <= i_step_first_k_pair[half_idx];
        s2_first_k_q <= s1_first_k_q;
        s3_first_k_q <= s2_first_k_q;
        s4_first_k_q <= s3_first_k_q;
        s5_first_k_q <= s4_first_k_q;

        s1_k_last_q  <= i_step_k_last_pair[half_idx];
        s2_k_last_q  <= s1_k_last_q;
        s3_k_last_q  <= s2_k_last_q;
        s4_k_last_q  <= s3_k_last_q;
        s5_k_last_q  <= s4_k_last_q;
        s6_k_last_q  <= s5_k_last_q;
      end

      assign o_s5_w8_pair[half_idx]      = s5_w8_q;
      assign o_s5_first_k_pair[half_idx] = s5_first_k_q;
    end
  endgenerate
endmodule
