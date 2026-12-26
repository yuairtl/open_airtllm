// Pure wiring 3-band x 8-column BFP41 Post-Fuse bank with spatial 208b registered mux tree.
// RTL_STRUCTURE: wiring
// RTL_CHILD_INSTANCE_SITES: 2
module airtllm_pf_bfp_bank #(
  parameter bit PF_DSP_ALU_EN = 1'b1
) (
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic          i_clk,
  // 6-way replicated per-(band, half) registered control strobes from airtllm_pf_drain_deq
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic [5:0]    i_soft_clr_bus,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic [5:0]    i_w8_lo_we_bus,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic [5:0]    i_cap_we_bus,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic [5:0]    i_step_valid_bus,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic [5:0]    i_step_sel_rb_bus,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic [5:0]    i_step_w8_bus,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic [5:0]    i_step_first_k_bus,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic [5:0]    i_step_k_last_bus,
  // Direct point-to-point DSP48E2 half-bus (8 cols x 3 bands x 64b = 1536b)
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic [1535:0] i_dsp_acc_half_bus,
  // Pre-selected per-band activation BF16 magnitude (3 x 15b) & per-col UE4M3 scale (8 x 11b)
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic [44:0]   i_ascale_mag_bus,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic [87:0]   i_wscale_ef_bus,
  // Per-(band, half) snapshot pop strobes, per-band half selects, and registered band select
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic [5:0]    i_snap_pop_bus,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic [2:0]    i_drain_half_sel_bus,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic [1:0]    i_drain_band_sel,
  // Narrowed 4-lane registered snapshot outputs to airtllm_pf_drain_deq (208b total)
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  output logic [163:0]  o_snap_mant_q,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  output logic [39:0]   o_snap_exp_q,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  output logic [3:0]    o_snap_valid_q
);
  localparam int unsigned N_BANDS   = airtllm_pkg::N_BANDS;
  localparam int unsigned ACC_COL_W = airtllm_pkg::DSP_ACC_COL_W;

  logic [163:0] band_mant_q  [0:N_BANDS-1];
  logic [39:0]  band_exp_q   [0:N_BANDS-1];
  logic [3:0]   band_valid_q [0:N_BANDS-1];

  genvar band_idx;
  generate
    for (band_idx = 0; band_idx < N_BANDS; band_idx++) begin : gen_band
      localparam int unsigned GRP_LO = band_idx * 2;
      localparam int unsigned B_OFF  = band_idx * 64;
      localparam int unsigned ASC_LO = band_idx * 15;
      localparam int unsigned C0_LO  = (0 * ACC_COL_W) + B_OFF;
      localparam int unsigned C1_LO  = (1 * ACC_COL_W) + B_OFF;
      localparam int unsigned C2_LO  = (2 * ACC_COL_W) + B_OFF;
      localparam int unsigned C3_LO  = (3 * ACC_COL_W) + B_OFF;
      localparam int unsigned C4_LO  = (4 * ACC_COL_W) + B_OFF;
      localparam int unsigned C5_LO  = (5 * ACC_COL_W) + B_OFF;
      localparam int unsigned C6_LO  = (6 * ACC_COL_W) + B_OFF;
      localparam int unsigned C7_LO  = (7 * ACC_COL_W) + B_OFF;

      airtllm_pf_bfp_band #(
        .PF_DSP_ALU_EN (PF_DSP_ALU_EN)
      ) u_pf_bfp_band (
        .i_clk               (i_clk),
        .i_soft_clr_pair     (i_soft_clr_bus[GRP_LO + 1 : GRP_LO]),
        .i_w8_lo_we_pair     (i_w8_lo_we_bus[GRP_LO + 1 : GRP_LO]),
        .i_cap_we_pair       (i_cap_we_bus[GRP_LO + 1 : GRP_LO]),
        .i_step_valid_pair   (i_step_valid_bus[GRP_LO + 1 : GRP_LO]),
        .i_step_sel_rb_pair  (i_step_sel_rb_bus[GRP_LO + 1 : GRP_LO]),
        .i_step_w8_pair      (i_step_w8_bus[GRP_LO + 1 : GRP_LO]),
        .i_step_first_k_pair (i_step_first_k_bus[GRP_LO + 1 : GRP_LO]),
        .i_step_k_last_pair  (i_step_k_last_bus[GRP_LO + 1 : GRP_LO]),
        .i_dsp_acc_band_bus  ({
          i_dsp_acc_half_bus[C7_LO + 63 : C7_LO],
          i_dsp_acc_half_bus[C6_LO + 63 : C6_LO],
          i_dsp_acc_half_bus[C5_LO + 63 : C5_LO],
          i_dsp_acc_half_bus[C4_LO + 63 : C4_LO],
          i_dsp_acc_half_bus[C3_LO + 63 : C3_LO],
          i_dsp_acc_half_bus[C2_LO + 63 : C2_LO],
          i_dsp_acc_half_bus[C1_LO + 63 : C1_LO],
          i_dsp_acc_half_bus[C0_LO + 63 : C0_LO]
        }),
        .i_ascale_mag        (i_ascale_mag_bus[ASC_LO + 14 : ASC_LO]),
        .i_wscale_ef_bus     (i_wscale_ef_bus),
        .i_snap_pop_pair     (i_snap_pop_bus[GRP_LO + 1 : GRP_LO]),
        .i_drain_half_sel    (i_drain_half_sel_bus[band_idx]),
        .o_band_mant_q       (band_mant_q[band_idx]),
        .o_band_exp_q        (band_exp_q[band_idx]),
        .o_band_valid_q      (band_valid_q[band_idx])
      );
    end
  endgenerate

  airtllm_pf_bank_mux u_pf_bank_mux (
    .i_clk            (i_clk),
    .i_drain_band_sel (i_drain_band_sel),
    .i_band_a_mant    (band_mant_q[0]),
    .i_band_b_mant    (band_mant_q[1]),
    .i_band_c_mant    (band_mant_q[2]),
    .i_band_a_exp     (band_exp_q[0]),
    .i_band_b_exp     (band_exp_q[1]),
    .i_band_c_exp     (band_exp_q[2]),
    .i_band_a_valid   (band_valid_q[0]),
    .i_band_b_valid   (band_valid_q[1]),
    .i_band_c_valid   (band_valid_q[2]),
    .o_snap_mant_q    (o_snap_mant_q),
    .o_snap_exp_q     (o_snap_exp_q),
    .o_snap_valid_q   (o_snap_valid_q)
  );
endmodule
