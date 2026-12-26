// Single uniform DSP column wiring 3 row bands x 8 cascaded reset-free DSP48E2 cells.
// RTL_STRUCTURE: wiring
// RTL_CHILD_INSTANCE_SITES: 1
module airtllm_dsp_col (
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic         i_clk,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic [383:0] i_col_act_bus,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic [111:0] i_col_wgt_pkt,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  output logic [191:0] o_col_acc_pkt
);
  localparam int unsigned BAND_CNT  = airtllm_pkg::N_BANDS;
  localparam int unsigned STAGE_CNT = airtllm_pkg::DSP_PER_BAND;

  /* verilator lint_off UNUSEDSIGNAL */
  logic [47:0] pcout_chain [0:BAND_CNT-1][0:STAGE_CNT];
  logic [31:0] band_r0_acc [0:BAND_CNT-1][0:STAGE_CNT-1];
  logic [31:0] band_r1_acc [0:BAND_CNT-1][0:STAGE_CNT-1];
  logic [12:0] wgt_sideband_unused;
  /* verilator lint_on UNUSEDSIGNAL */

  logic [63:0] wgt_int8_vec;
  logic [23:0] opmode_z_vec;
  logic [7:0]  valid_nz_vec;
  logic [2:0]  band_en_vec;

  assign wgt_int8_vec        = i_col_wgt_pkt[63:0];
  assign opmode_z_vec        = i_col_wgt_pkt[87:64];
  assign valid_nz_vec        = i_col_wgt_pkt[95:88];
  assign band_en_vec         = i_col_wgt_pkt[98:96];
  assign wgt_sideband_unused = i_col_wgt_pkt[111:99];

  genvar band_idx;
  genvar stage_idx;
  generate
    for (band_idx = 0; band_idx < BAND_CNT; band_idx++) begin : gen_band
      assign pcout_chain[band_idx][0] = 48'd0;

      for (stage_idx = 0; stage_idx < STAGE_CNT; stage_idx++) begin : gen_stage
        airtllm_dsp48e2_cell u_dsp_cell (
          .i_clk        (i_clk),
          .i_act_r0     (i_col_act_bus[(band_idx * 128) + (stage_idx * 16) +: 8]),
          .i_act_r1     (i_col_act_bus[(band_idx * 128) + (stage_idx * 16) + 8 +: 8]),
          .i_wgt        (wgt_int8_vec[stage_idx * 8 +: 8]),
          .i_opmode_cfg (opmode_z_vec[stage_idx * 3 +: 3]),
          .i_valid_nz   (valid_nz_vec[stage_idx]),
          .i_band_en    (band_en_vec[band_idx]),
          .i_pcin       (pcout_chain[band_idx][stage_idx]),
          .o_pcout      (pcout_chain[band_idx][stage_idx + 1]),
          .o_p_r0       (band_r0_acc[band_idx][stage_idx]),
          .o_p_r1       (band_r1_acc[band_idx][stage_idx])
        );
      end
    end
  endgenerate

  assign o_col_acc_pkt = {
    band_r1_acc[2][STAGE_CNT - 1],
    band_r0_acc[2][STAGE_CNT - 1],
    band_r1_acc[1][STAGE_CNT - 1],
    band_r0_acc[1][STAGE_CNT - 1],
    band_r1_acc[0][STAGE_CNT - 1],
    band_r0_acc[0][STAGE_CNT - 1]
  };
endmodule
