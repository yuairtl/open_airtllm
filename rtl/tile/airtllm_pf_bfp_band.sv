// Pure wiring single-band (8-col) BFP41 accumulator band with shared half-band ctrl & 4-DSP mul.
// RTL_STRUCTURE: wiring
// RTL_CHILD_INSTANCE_SITES: 4
module airtllm_pf_bfp_band #(
  parameter bit PF_DSP_ALU_EN = 1'b1
) (
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic         i_clk,
  // Per-half-group (lo4=[0], hi4=[1]) replicated registered control strobes
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic [1:0]   i_soft_clr_pair,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic [1:0]   i_w8_lo_we_pair,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic [1:0]   i_cap_we_pair,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic [1:0]   i_step_valid_pair,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic [1:0]   i_step_sel_rb_pair,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic [1:0]   i_step_w8_pair,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic [1:0]   i_step_first_k_pair,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic [1:0]   i_step_k_last_pair,
  // Direct point-to-point DSP48E2 band bus (8 cols x 64b = 512b)
  /* verilator lint_off UNUSEDSIGNAL */
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic [511:0] i_dsp_acc_band_bus,
  /* verilator lint_on UNUSEDSIGNAL */
  // Pre-selected band activation BF16 magnitude (15b) & per-col UE4M3 scales (8 x 11b)
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic [14:0]  i_ascale_mag,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic [87:0]  i_wscale_ef_bus,
  // Per-half snapshot FIFO pop strobes and dedicated registered half-select
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic [1:0]   i_snap_pop_pair,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic         i_drain_half_sel,
  // Narrowed 4-lane registered snapshot outputs (208b total per band)
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  output logic [163:0] o_band_mant_q,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  output logic [39:0]  o_band_exp_q,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  output logic [3:0]   o_band_valid_q
);
  localparam int unsigned HALF_COLS = airtllm_pkg::HALF_COLS;

  logic [1:0]   s5_w8_pair;
  logic [1:0]   s5_first_k_pair;
  logic [7:0]   s6_valid_lane;
  logic [7:0]   snap_shift_en_lane;
  logic [95:0]  s2_sm12_bus;
  logic [327:0] lane_mant_bus;
  logic [79:0]  lane_exp_bus;
  logic [7:0]   lane_valid_bus;

  airtllm_pf_band_ctrl u_pf_band_ctrl (
    .i_clk                (i_clk),
    .i_soft_clr_pair      (i_soft_clr_pair),
    .i_step_valid_pair    (i_step_valid_pair),
    .i_step_w8_pair       (i_step_w8_pair),
    .i_step_first_k_pair  (i_step_first_k_pair),
    .i_step_k_last_pair   (i_step_k_last_pair),
    .i_snap_pop_pair      (i_snap_pop_pair),
    .o_s5_w8_pair         (s5_w8_pair),
    .o_s5_first_k_pair    (s5_first_k_pair),
    .o_s6_valid_lane      (s6_valid_lane),
    .o_snap_shift_en_lane (snap_shift_en_lane)
  );

  airtllm_pf_scale_mul4 u_pf_scale_mul4 (
    .i_clk             (i_clk),
    .i_step_w8_pair    (i_step_w8_pair),
    .i_ascale_frac     (i_ascale_mag[6:0]),
    .i_wscale_frac_bus ({
      i_wscale_ef_bus[79:77],
      i_wscale_ef_bus[68:66],
      i_wscale_ef_bus[57:55],
      i_wscale_ef_bus[46:44],
      i_wscale_ef_bus[35:33],
      i_wscale_ef_bus[24:22],
      i_wscale_ef_bus[13:11],
      i_wscale_ef_bus[2:0]
    }),
    .o_s2_sm12_bus_q   (s2_sm12_bus)
  );

  genvar col_idx;
  generate
    for (col_idx = 0; col_idx < HALF_COLS; col_idx++) begin : gen_col
      localparam int unsigned HALF_BIT = (col_idx >= 4) ? 1 : 0;
      localparam int unsigned DSP_BASE = col_idx * 64;
      localparam int unsigned MANT_LO  = col_idx * 41;
      localparam int unsigned EXP_LO   = col_idx * 10;
      localparam int unsigned WSC_LO   = col_idx * 11;
      localparam int unsigned SM12_LO  = col_idx * 12;

      airtllm_pf_lane_bfp #(
        .PF_DSP_ALU_EN (PF_DSP_ALU_EN)
      ) u_pf_lane_bfp (
        .i_clk           (i_clk),
        .i_soft_clr      (i_soft_clr_pair[HALF_BIT]),
        .i_w8_lo_we      (i_w8_lo_we_pair[HALF_BIT]),
        .i_cap_we        (i_cap_we_pair[HALF_BIT]),
        .i_step_sel_rb   (i_step_sel_rb_pair[HALF_BIT]),
        .i_step_w8       (i_step_w8_pair[HALF_BIT]),
        .i_s5_w8         (s5_w8_pair[HALF_BIT]),
        .i_s5_first_k    (s5_first_k_pair[HALF_BIT]),
        .i_s6_valid      (s6_valid_lane[col_idx]),
        .i_snap_shift_en (snap_shift_en_lane[col_idx]),
        .i_dsp_ra_s19    (i_dsp_acc_band_bus[DSP_BASE + 18 : DSP_BASE]),
        .i_dsp_rb_s19    (i_dsp_acc_band_bus[DSP_BASE + 50 : DSP_BASE + 32]),
        .i_ascale_exp    (i_ascale_mag[14:7]),
        .i_wscale_exp    (i_wscale_ef_bus[WSC_LO + 10 : WSC_LO + 3]),
        .i_s2_sm12       (s2_sm12_bus[SM12_LO + 11 : SM12_LO]),
        .o_snap_mant     (lane_mant_bus[MANT_LO + 40 : MANT_LO]),
        .o_snap_exp      (lane_exp_bus[EXP_LO + 9 : EXP_LO]),
        .o_snap_valid    (lane_valid_bus[col_idx])
      );
    end
  endgenerate

  airtllm_pf_band_mux u_pf_band_mux (
    .i_clk            (i_clk),
    .i_drain_half_sel (i_drain_half_sel),
    .i_lane_mant_bus  (lane_mant_bus),
    .i_lane_exp_bus   (lane_exp_bus),
    .i_lane_valid_bus (lane_valid_bus),
    .o_band_mant_q    (o_band_mant_q),
    .o_band_exp_q     (o_band_exp_q),
    .o_band_valid_q   (o_band_valid_q)
  );
endmodule
