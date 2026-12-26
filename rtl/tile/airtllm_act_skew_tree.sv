// Systolic 0..7 staircase SRL16E skew tree with 6:1 row-band alignment and FG=4 fanout copies.
// RTL_STRUCTURE: behavioral
// RTL_CHILD_INSTANCE_SITES: 0
module airtllm_act_skew_tree (
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic          i_clk,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic          i_beat_valid_ba,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic          i_beat_valid_bb,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic          i_beat_valid_bc,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic [5:0]    i_row_en,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic [2:0]    i_row_mod6_ba,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic [2:0]    i_row_mod6_bb,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic [2:0]    i_row_mod6_bc,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic [383:0]  i_bank_data_bus,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  output logic [1535:0] o_dsp_act_bus
);
  localparam int unsigned BAND_CNT  = airtllm_pkg::N_BANDS;
  localparam int unsigned STAGE_CNT = airtllm_pkg::DSP_PER_BAND;
  localparam int unsigned FG_CNT    = airtllm_pkg::FANOUT_GROUPS;
  localparam int unsigned GRP_W     = airtllm_pkg::DSP_ACT_GRP_W;

  logic [63:0] bank_word [0:5];
  logic [63:0] lane_word [0:5];
  logic [5:0]  row_vld_vec;
  logic [15:0] stage_in  [0:BAND_CNT-1][0:STAGE_CNT-1];
  logic [15:0] stage_tap [0:BAND_CNT-1][0:STAGE_CNT-1];

  // Unpack 6 physical row-mod-6 bank words (each 64b = 8 x INT8).
  always_comb begin
    for (int bank_idx = 0; bank_idx < 6; bank_idx++) begin
      bank_word[bank_idx] = i_bank_data_bus[bank_idx * 64 +: 64];
    end
  end

  // Per-band partitioned 6:1 barrel alignment (<= 128 LUTs per row_mod6 leaf).
  always_comb begin
    case (i_row_mod6_ba)
      3'd0: begin
        lane_word[0] = bank_word[0];
        lane_word[1] = bank_word[1];
      end
      3'd1: begin
        lane_word[0] = bank_word[1];
        lane_word[1] = bank_word[2];
      end
      3'd2: begin
        lane_word[0] = bank_word[2];
        lane_word[1] = bank_word[3];
      end
      3'd3: begin
        lane_word[0] = bank_word[3];
        lane_word[1] = bank_word[4];
      end
      3'd4: begin
        lane_word[0] = bank_word[4];
        lane_word[1] = bank_word[5];
      end
      3'd5: begin
        lane_word[0] = bank_word[5];
        lane_word[1] = bank_word[0];
      end
      default: begin
        lane_word[0] = 64'd0;
        lane_word[1] = 64'd0;
      end
    endcase

    case (i_row_mod6_bb)
      3'd0: begin
        lane_word[2] = bank_word[2];
        lane_word[3] = bank_word[3];
      end
      3'd1: begin
        lane_word[2] = bank_word[3];
        lane_word[3] = bank_word[4];
      end
      3'd2: begin
        lane_word[2] = bank_word[4];
        lane_word[3] = bank_word[5];
      end
      3'd3: begin
        lane_word[2] = bank_word[5];
        lane_word[3] = bank_word[0];
      end
      3'd4: begin
        lane_word[2] = bank_word[0];
        lane_word[3] = bank_word[1];
      end
      3'd5: begin
        lane_word[2] = bank_word[1];
        lane_word[3] = bank_word[2];
      end
      default: begin
        lane_word[2] = 64'd0;
        lane_word[3] = 64'd0;
      end
    endcase

    case (i_row_mod6_bc)
      3'd0: begin
        lane_word[4] = bank_word[4];
        lane_word[5] = bank_word[5];
      end
      3'd1: begin
        lane_word[4] = bank_word[5];
        lane_word[5] = bank_word[0];
      end
      3'd2: begin
        lane_word[4] = bank_word[0];
        lane_word[5] = bank_word[1];
      end
      3'd3: begin
        lane_word[4] = bank_word[1];
        lane_word[5] = bank_word[2];
      end
      3'd4: begin
        lane_word[4] = bank_word[2];
        lane_word[5] = bank_word[3];
      end
      3'd5: begin
        lane_word[4] = bank_word[3];
        lane_word[5] = bank_word[4];
      end
      default: begin
        lane_word[4] = 64'd0;
        lane_word[5] = 64'd0;
      end
    endcase
  end

  assign row_vld_vec[0] = i_beat_valid_ba && i_row_en[0];
  assign row_vld_vec[1] = i_beat_valid_ba && i_row_en[1];
  assign row_vld_vec[2] = i_beat_valid_bb && i_row_en[2];
  assign row_vld_vec[3] = i_beat_valid_bb && i_row_en[3];
  assign row_vld_vec[4] = i_beat_valid_bc && i_row_en[4];
  assign row_vld_vec[5] = i_beat_valid_bc && i_row_en[5];

  // Pack dual-row {row1_int8, row0_int8} per band and stage with per-row zero-gating (FO=64).
  always_comb begin
    for (int band_idx = 0; band_idx < BAND_CNT; band_idx++) begin
      for (int stage_idx = 0; stage_idx < STAGE_CNT; stage_idx++) begin
        stage_in[band_idx][stage_idx] = {
          row_vld_vec[band_idx * 2 + 1]
              ? lane_word[band_idx * 2 + 1][stage_idx * 8 +: 8] : 8'd0,
          row_vld_vec[band_idx * 2]
              ? lane_word[band_idx * 2][stage_idx * 8 +: 8] : 8'd0
        };
      end
    end
  end

  // Staircase 0..7 reset-free SRL16E shift chains per band and stage.
  genvar b_idx;
  genvar s_idx;
  generate
    for (b_idx = 0; b_idx < BAND_CNT; b_idx++) begin : gen_band_skew
      assign stage_tap[b_idx][0] = stage_in[b_idx][0];

      for (s_idx = 1; s_idx < STAGE_CNT; s_idx++) begin : gen_stage_srl
        if (s_idx >= 3) begin : gen_srl_chain
          (* shreg_extract = "no", direct_reset = "no", extract_reset = "no" *)
          logic [15:0] skew_srl_q [0:s_idx-1];

          // rtl-quality: allow sequential-block-without-reset -- pure-FF skew chain (0 SRL LUTs)
          always_ff @(posedge i_clk) begin
            skew_srl_q[0] <= stage_in[b_idx][s_idx];
            for (int tap_idx = 1; tap_idx < s_idx; tap_idx++) begin
              skew_srl_q[tap_idx] <= skew_srl_q[tap_idx - 1];
            end
          end

          assign stage_tap[b_idx][s_idx] = skew_srl_q[s_idx - 1];
        end else begin : gen_short_ff
          (* shreg_extract = "no", direct_reset = "no", extract_reset = "no" *)
          logic [15:0] skew_ff_q [0:s_idx-1];

          // rtl-quality: allow sequential-block-without-reset -- short 1-2 cycle FF skew stage
          always_ff @(posedge i_clk) begin
            skew_ff_q[0] <= stage_in[b_idx][s_idx];
            for (int tap_idx = 1; tap_idx < s_idx; tap_idx++) begin
              skew_ff_q[tap_idx] <= skew_ff_q[tap_idx - 1];
            end
          end

          assign stage_tap[b_idx][s_idx] = skew_ff_q[s_idx - 1];
        end
      end
    end
  endgenerate

  // Physically replicated FG=4 registered output copies driving 4 DSP columns each.
  genvar fg_idx;
  generate
    for (fg_idx = 0; fg_idx < FG_CNT; fg_idx++) begin : gen_fg_copy
      (* dont_touch = "true", equivalent_register_removal = "no", shreg_extract = "no",
         direct_reset = "no", extract_reset = "no" *)
      logic [GRP_W-1:0] act_fg_out_q;
      logic [GRP_W-1:0] act_fg_out_d;

      always_comb begin
        for (int band_idx = 0; band_idx < BAND_CNT; band_idx++) begin
          for (int stage_idx = 0; stage_idx < STAGE_CNT; stage_idx++) begin
            act_fg_out_d[(band_idx * 128) + (stage_idx * 16) +: 16] =
                stage_tap[band_idx][stage_idx];
          end
        end
      end

      // rtl-quality: allow sequential-block-without-reset -- reset-free FG=4 datapath launch FF
      always_ff @(posedge i_clk) begin
        act_fg_out_q <= act_fg_out_d;
      end

      assign o_dsp_act_bus[fg_idx * GRP_W +: GRP_W] = act_fg_out_q;
    end
  endgenerate
endmodule
