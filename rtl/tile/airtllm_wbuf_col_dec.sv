// Per-column NVFP4/W_INT8 weight decoder with 32x replicated control, 0..7 skew, and scale out.
// RTL_STRUCTURE: behavioral
// RTL_CHILD_INSTANCE_SITES: 0
module airtllm_wbuf_col_dec (
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic          i_clk,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic          i_rst_n,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic [1023:0] i_wgt_dout_bus,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic          i_rd_valid_d1,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic          i_rd_w8_d1,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic          i_rd_pass_d1,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic [2:0]    i_rd_band_en_d1,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic [3:0]    i_rd_k_beat_d1,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic [511:0]  i_wsc_rdata_bus,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic          i_wsc_pass_d12,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic          i_wsc_k_beat1_d12,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic [3:0]    i_wsc_w8_latch_fg_d12,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic [3:0]    i_wsc_w8_fg_d12,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic [3:0]    i_wsc_kbz_fg_d12,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [1791:0] o_dsp_wgt_bus,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [767:0]  o_wscale_bus
);
  localparam int unsigned COL_CNT   = airtllm_pkg::N_COLS;
  localparam int unsigned STAGE_CNT = airtllm_pkg::DSP_PER_BAND;
  localparam int unsigned WGT_COL_W = airtllm_pkg::DSP_WGT_COL_W;
  localparam int unsigned WSC_COL_W = airtllm_pkg::WSCALE_COL_W;
  localparam int unsigned CTRL_REPS = 2;

  // Stage-2 local synchronous reset leaf (allow merge to avoid SR CS bloat).
  (* CLOCK_BUFFER_TYPE = "NONE", shreg_extract = "no" *)
  logic local_rst_n_q;

  // Convert standard positive UE4M3 (bias=7, {1'b0, exp[3:0], mant[2:0]}) to IEEE-754 FP32.
  function automatic logic [31:0] ue4m3_to_fp32(
    input logic [6:0] ue4m3_mag
  );
    logic [3:0] exp_field;
    logic [2:0] mant_field;
    logic [7:0] fp32_exp;
    begin
      exp_field  = ue4m3_mag[6:3];
      mant_field = ue4m3_mag[2:0];
      if (exp_field != 4'd0) begin
        if ((exp_field == 4'd15) && (mant_field == 3'd7)) begin
          ue4m3_to_fp32 = 32'h7FC0_0000;
        end else begin
          fp32_exp      = {4'd0, exp_field} + 8'd120;
          ue4m3_to_fp32 = {1'b0, fp32_exp, mant_field, 20'd0};
        end
      end else begin
        case (mant_field)
          3'd0:    ue4m3_to_fp32 = 32'h0000_0000;
          3'd1:    ue4m3_to_fp32 = 32'h3B00_0000;
          3'd2:    ue4m3_to_fp32 = 32'h3B80_0000;
          3'd3:    ue4m3_to_fp32 = 32'h3BC0_0000;
          3'd4:    ue4m3_to_fp32 = 32'h3C00_0000;
          3'd5:    ue4m3_to_fp32 = 32'h3C20_0000;
          3'd6:    ue4m3_to_fp32 = 32'h3C40_0000;
          3'd7:    ue4m3_to_fp32 = 32'h3C60_0000;
          default: ue4m3_to_fp32 = 32'h0000_0000;
        endcase
      end
    end
  endfunction

  // Pure 16-entry constant LUT4 decode of 4-bit NVFP4 nibble to signed 8-bit 2x value [-12..+12].
  function automatic logic [7:0] nvfp4_nib_to_s8(
    input logic [3:0] nib
  );
    begin
      case (nib)
        4'h0:    nvfp4_nib_to_s8 = 8'h00;
        4'h1:    nvfp4_nib_to_s8 = 8'h01;
        4'h2:    nvfp4_nib_to_s8 = 8'h02;
        4'h3:    nvfp4_nib_to_s8 = 8'h03;
        4'h4:    nvfp4_nib_to_s8 = 8'h04;
        4'h5:    nvfp4_nib_to_s8 = 8'h06;
        4'h6:    nvfp4_nib_to_s8 = 8'h08;
        4'h7:    nvfp4_nib_to_s8 = 8'h0C;
        4'h8:    nvfp4_nib_to_s8 = 8'h00;
        4'h9:    nvfp4_nib_to_s8 = 8'hFF;
        4'hA:    nvfp4_nib_to_s8 = 8'hFE;
        4'hB:    nvfp4_nib_to_s8 = 8'hFD;
        4'hC:    nvfp4_nib_to_s8 = 8'hFC;
        4'hD:    nvfp4_nib_to_s8 = 8'hFA;
        4'hE:    nvfp4_nib_to_s8 = 8'hF8;
        default: nvfp4_nib_to_s8 = 8'hF4;
      endcase
    end
  endfunction

  // Stage-2 local reset register.
  always_ff @(posedge i_clk) begin
    if (!i_rst_n) begin
      local_rst_n_q <= 1'b0;
    end else begin
      local_rst_n_q <= 1'b1;
    end
  end

  // 2x replicated per-stage (0..7) decode control shift chains (<= 64 FO/stage).
  (* equivalent_register_removal = "no", shreg_extract = "no" *)
  logic [STAGE_CNT-1:0] ctrl_vnz_sr_q  [0:CTRL_REPS-1];
  (* equivalent_register_removal = "no", shreg_extract = "no",
     direct_reset = "no", extract_reset = "no" *)
  logic [STAGE_CNT-1:0] ctrl_w8_sr_q   [0:CTRL_REPS-1];
  (* equivalent_register_removal = "no", shreg_extract = "no",
     direct_reset = "no", extract_reset = "no" *)
  logic [STAGE_CNT-1:0] ctrl_pass_sr_q [0:CTRL_REPS-1];

  // Stage-7 k_half delay chain (t0+1 -> t0+9: pure-FF chain + 2x stage-7 launch FDREs).
  (* shreg_extract = "no", direct_reset = "no", extract_reset = "no" *)
  logic [STAGE_CNT-2:0] k_half_sr_q;
  (* equivalent_register_removal = "no", shreg_extract = "no",
     direct_reset = "no", extract_reset = "no" *)
  logic [CTRL_REPS-1:0] k_half_s7_q;

  logic [2:0] band_en_d2_q;
  logic [3:0] grp_idx_d2_q;
  logic       w8_side_d2_q;
  (* shreg_extract = "no" *)
  logic [7:0] band_en_sr_q [0:2];

  always_ff @(posedge i_clk) begin
    if (!local_rst_n_q) begin
      for (int rep_idx = 0; rep_idx < CTRL_REPS; rep_idx++) begin
        ctrl_vnz_sr_q[rep_idx] <= '0;
      end
      band_en_sr_q[0] <= 8'd0;
      band_en_sr_q[1] <= 8'd0;
      band_en_sr_q[2] <= 8'd0;
    end else begin
      for (int rep_idx = 0; rep_idx < CTRL_REPS; rep_idx++) begin
        ctrl_vnz_sr_q[rep_idx] <= {ctrl_vnz_sr_q[rep_idx][STAGE_CNT-2:0], i_rd_valid_d1};
      end
      for (int band_idx = 0; band_idx < 3; band_idx++) begin
        band_en_sr_q[band_idx] <= {
          band_en_sr_q[band_idx][6:0],
          (i_rd_valid_d1 && i_rd_band_en_d1[band_idx])
        };
      end
    end
  end

  // rtl-quality: allow sequential-block-without-reset -- reset-free skewed datapath decode ctrl
  always_ff @(posedge i_clk) begin
    for (int rep_idx = 0; rep_idx < CTRL_REPS; rep_idx++) begin
      ctrl_w8_sr_q[rep_idx]   <= {ctrl_w8_sr_q[rep_idx][STAGE_CNT-2:0], i_rd_w8_d1};
      ctrl_pass_sr_q[rep_idx] <= {ctrl_pass_sr_q[rep_idx][STAGE_CNT-2:0], i_rd_pass_d1};
    end
    k_half_sr_q  <= {k_half_sr_q[STAGE_CNT-3:0], i_rd_k_beat_d1[0]};
    k_half_s7_q  <= {CTRL_REPS{k_half_sr_q[STAGE_CNT-2]}};
    band_en_d2_q <= i_rd_band_en_d1;
    grp_idx_d2_q <= i_rd_w8_d1 ? i_rd_k_beat_d1 : {1'b0, i_rd_k_beat_d1[3:1]};
    w8_side_d2_q <= i_rd_w8_d1;
  end

  // Keep band_en active while any stage 0..7 is still draining in the systolic cascade.
  logic [2:0] band_en_active;
  always_comb begin
    for (int band_idx = 0; band_idx < 3; band_idx++) begin
      band_en_active[band_idx] = (|band_en_sr_q[band_idx]) || band_en_d2_q[band_idx];
    end
  end

  // Scale byte selector for t0+13 UE4M3 -> FP32 output bus.
  logic [1:0] wsc_byte_sel_d12;

  assign wsc_byte_sel_d12 = {i_wsc_k_beat1_d12, i_wsc_pass_d12};

  // Per-column 8b SRL16E raw skew -> post-SRL constant LUT4 NVFP4/W_INT8 decode -> launch FF.
  genvar col_idx;
  genvar stage_idx;
  generate
    for (col_idx = 0; col_idx < COL_CNT; col_idx++) begin : gen_col_dec
      localparam int unsigned CTRL_IDX = col_idx >> 3;
      localparam int unsigned FG_IDX   = col_idx >> 2;

      logic [63:0] col_bram_word;
      logic [11:0] stage_out_q   [0:STAGE_CNT-1];
      logic [63:0] wgt_vec_out;
      logic [23:0] opm_vec_out;
      logic [7:0]  vnz_vec_out;

      // Latched W_INT8 per-channel FP32 scale immune to 32-slot ring wraparound.
      logic [31:0] w8_ch_scale_q;
      logic [31:0] wsc_col_raw;
      logic [6:0]  wsc_ue4m3_mag;
      logic [31:0] wsc_nvfp4_fp32;
      logic [31:0] wsc_fp32_d;
      logic [31:0] wsc_fp32_q;

      assign col_bram_word = i_wgt_dout_bus[col_idx * 64 +: 64];
      assign wsc_col_raw   = i_wsc_rdata_bus[col_idx * 32 +: 32];

      // Skew raw 8-bit weight bytes first (isolates u_wb_slot0), then decode into stage_out_q.
      for (stage_idx = 0; stage_idx < STAGE_CNT; stage_idx++) begin : gen_stage_dec
        logic [7:0] raw_in_byte;
        logic [7:0] stage_raw_byte;
        logic [3:0] fp4_nib;
        logic [7:0] fp4_s8;
        logic [7:0] w_dec_byte;
        logic       vnz_bit;
        logic       w8_bit;
        logic       pass_bit;
        logic       z_pcin_bit;
        logic       w_acc_bit;
        logic [2:0] opm_cfg;
        logic [11:0] stage_dec_d;

        assign raw_in_byte = col_bram_word[stage_idx * 8 +: 8];

        if (stage_idx == 0) begin : gen_skew_zero
          // Stage 0: 0 skew taps -> decode at t0+2 -> launch FF valid at t0+3.
          assign stage_raw_byte = raw_in_byte;
        end else if (stage_idx == 1) begin : gen_skew_one
          // Stage 1: pure 1-cycle FF (0 SRL LUTs) -> decode at t0+3 -> launch FF valid at t0+4.
          (* shreg_extract = "no", direct_reset = "no", extract_reset = "no" *)
          logic [7:0] stage_raw_q;

          // rtl-quality: allow sequential-block-without-reset -- reset-free 1c raw weight skew FF
          always_ff @(posedge i_clk) begin
            stage_raw_q <= raw_in_byte;
          end

          assign stage_raw_byte = stage_raw_q;
        end else if (stage_idx == 2) begin : gen_skew_two
          // Stage 2: short 2-cycle plain FF skew -> decode at t0+4 -> launch FF valid at t0+5.
          (* shreg_extract = "no", direct_reset = "no", extract_reset = "no" *)
          logic [7:0] stage_raw_d1_q;
          (* shreg_extract = "no", direct_reset = "no", extract_reset = "no" *)
          logic [7:0] stage_raw_q;

          // rtl-quality: allow sequential-block-without-reset -- reset-free 2c raw weight skew FF
          always_ff @(posedge i_clk) begin
            stage_raw_d1_q <= raw_in_byte;
            stage_raw_q    <= stage_raw_d1_q;
          end

          assign stage_raw_byte = stage_raw_q;
        end else begin : gen_skew_ff
          // Stage s (3..7): pure-FF (s-1)-tap 8b skew + FDRE isolation (0 SRL LUTs).
          (* shreg_extract = "no", direct_reset = "no", extract_reset = "no" *)
          logic [7:0] wgt_raw_srl_q [0:stage_idx-2];
          (* shreg_extract = "no", direct_reset = "no", extract_reset = "no" *)
          logic [7:0] stage_raw_q;

          // rtl-quality: allow sequential-block-without-reset -- pure-FF 8b skew + isolation FF
          always_ff @(posedge i_clk) begin
            wgt_raw_srl_q[0] <= raw_in_byte;
            for (int tap_idx = 1; tap_idx < (stage_idx - 1); tap_idx++) begin
              wgt_raw_srl_q[tap_idx] <= wgt_raw_srl_q[tap_idx - 1];
            end
            stage_raw_q <= wgt_raw_srl_q[stage_idx - 2];
          end

          assign stage_raw_byte = stage_raw_q;
        end

        assign vnz_bit    = ctrl_vnz_sr_q[CTRL_IDX][stage_idx];
        assign w8_bit     = ctrl_w8_sr_q[CTRL_IDX][stage_idx];
        assign pass_bit   = ctrl_pass_sr_q[CTRL_IDX][stage_idx];
        assign fp4_nib    = pass_bit ? stage_raw_byte[7:4] : stage_raw_byte[3:0];
        assign fp4_s8     = nvfp4_nib_to_s8(fp4_nib);
        assign w_dec_byte = vnz_bit ? (w8_bit ? stage_raw_byte : fp4_s8) : 8'd0;
        assign z_pcin_bit = (stage_idx != 0);
        assign w_acc_bit  = (stage_idx == (STAGE_CNT - 1)) && (!w8_bit) && k_half_s7_q[CTRL_IDX];
        assign opm_cfg    = {w_acc_bit, z_pcin_bit, vnz_bit};
        assign stage_dec_d = {vnz_bit, opm_cfg, w_dec_byte};

        // rtl-quality: allow sequential-block-without-reset -- reset-free DSP wgt launch FF
        always_ff @(posedge i_clk) begin
          stage_out_q[stage_idx] <= stage_dec_d;
        end

        assign wgt_vec_out[stage_idx * 8 +: 8] = stage_out_q[stage_idx][7:0];
        assign opm_vec_out[stage_idx * 3 +: 3] = stage_out_q[stage_idx][10:8];
        assign vnz_vec_out[stage_idx]          = stage_out_q[stage_idx][11];
      end

      // Pack 112-bit airtllm_dsp_wgt_col_t for column col_idx.
      assign o_dsp_wgt_bus[col_idx * WGT_COL_W +: WGT_COL_W] = {
        8'd0,
        grp_idx_d2_q,
        w8_side_d2_q,
        band_en_active,
        vnz_vec_out,
        opm_vec_out,
        wgt_vec_out
      };

      // Scale byte select and UE4M3 -> FP32 conversion at t0+12 -> registered at t0+13.
      always_comb begin
        case (wsc_byte_sel_d12)
          2'd0:    wsc_ue4m3_mag = wsc_col_raw[6:0];
          2'd1:    wsc_ue4m3_mag = wsc_col_raw[14:8];
          2'd2:    wsc_ue4m3_mag = wsc_col_raw[22:16];
          2'd3:    wsc_ue4m3_mag = wsc_col_raw[30:24];
          default: wsc_ue4m3_mag = 7'd0;
        endcase

        wsc_nvfp4_fp32 = ue4m3_to_fp32(wsc_ue4m3_mag);

        if (i_wsc_w8_fg_d12[FG_IDX]) begin
          wsc_fp32_d = i_wsc_kbz_fg_d12[FG_IDX] ? wsc_col_raw : w8_ch_scale_q;
        end else begin
          wsc_fp32_d = wsc_nvfp4_fp32;
        end
      end

      // Reset-free scale datapath & FG=4 CE-partitioned W_INT8 per-channel scale register.
      // rtl-quality: allow sequential-block-without-reset -- reset-free FP32 scale output FF
      always_ff @(posedge i_clk) begin
        if (i_wsc_w8_latch_fg_d12[FG_IDX]) begin
          w8_ch_scale_q <= wsc_col_raw;
        end
        wsc_fp32_q <= wsc_fp32_d;
      end

      // Upper 16 bits of each 48-bit o_wscale_bus slot are unused (0 consumers chip-wide).
      assign o_wscale_bus[col_idx * WSC_COL_W +: WSC_COL_W] = {
        16'd0,
        wsc_fp32_q
      };
    end
  endgenerate
endmodule
