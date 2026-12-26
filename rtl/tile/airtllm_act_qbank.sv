// Twenty-four BRAM36 quantized activation bank (MaxRows=48, 1024x64b SDP) with 2:1 per-bank mux.
// RTL_STRUCTURE: behavioral
// RTL_CHILD_INSTANCE_SITES: 0
module airtllm_act_qbank (
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic         i_clk,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic         i_rst_n,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         i_act_ctrl_valid,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic [63:0]  i_act_ctrl_word,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         i_op_wide_k,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         i_scratch_wide_k,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic [5:0]   i_q_wr_we_p0,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic [5:0]   i_q_wr_we_p1,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic [8:0]   i_q_wr_addr,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic [127:0] i_q_wr_data,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         o_beat_valid_ba_d2,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         o_beat_valid_bb_d2,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         o_beat_valid_bc_d2,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [5:0]   o_row_en_d2,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [2:0]   o_row_mod6_ba_d2,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [2:0]   o_row_mod6_bb_d2,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [2:0]   o_row_mod6_bc_d2,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [383:0] o_bank_data_bus
);
  localparam int unsigned BANK_CNT       = 6;
  localparam int unsigned BRAM_DEPTH     = 1024;
  localparam int unsigned SCRATCH_OFFSET = airtllm_pkg::TILE_MAX_ROWS;
  localparam int unsigned WIDE_K_THRESH  = 128;

  // Stage-2 local synchronous reset leaf (tiny leaf: allow merge to avoid SR CS bloat).
  (* CLOCK_BUFFER_TYPE = "NONE", shreg_extract = "no" *)
  logic local_rst_n_q;

  /* verilator lint_off UNUSEDSIGNAL */
  logic [63:0] act_ctrl_word_unused;
  /* verilator lint_on UNUSEDSIGNAL */
  assign act_ctrl_word_unused = i_act_ctrl_word;

  // Compute physical row / 6 and row % 6 without a divider (rows 0..47).
  function automatic logic [5:0] divmod6_row(
    input logic [5:0] row_val
  );
    logic [2:0] q_slot;
    logic [2:0] r_bank;
    begin
      if (row_val < 6'd6) begin
        q_slot = 3'd0;
        r_bank = row_val[2:0];
      end else if (row_val < 6'd12) begin
        q_slot = 3'd1;
        r_bank = 3'(row_val - 6'd6);
      end else if (row_val < 6'd18) begin
        q_slot = 3'd2;
        r_bank = 3'(row_val - 6'd12);
      end else if (row_val < 6'd24) begin
        q_slot = 3'd3;
        r_bank = 3'(row_val - 6'd18);
      end else if (row_val < 6'd30) begin
        q_slot = 3'd4;
        r_bank = 3'(row_val - 6'd24);
      end else if (row_val < 6'd36) begin
        q_slot = 3'd5;
        r_bank = 3'(row_val - 6'd30);
      end else if (row_val < 6'd42) begin
        q_slot = 3'd6;
        r_bank = 3'(row_val - 6'd36);
      end else begin
        q_slot = 3'd7;
        r_bank = 3'(row_val - 6'd42);
      end
      divmod6_row = {q_slot, r_bank};
    end
  endfunction

  // Decode read control at cycle t0.
  logic        ctrl_op_start;
  logic        ctrl_beat_fire;
  logic        ctrl_use_scratch;
  logic        ctrl_sw_clear;
  logic [2:0]  ctrl_band_en;
  logic [5:0]  ctrl_row_base;
  logic        ctrl_k_half;
  logic [7:0]  ctrl_k_grp;
  logic [11:0] ctrl_dim_k_div16;
  logic [7:0]  ctrl_chunk_rows;
  logic        chunk_rows_any;
  logic [5:0]  ctrl_row_en;
  logic        eff_wide_k;
  logic [5:0]  phys_row_base;
  logic [5:0]  base_divmod6;
  logic [2:0]  base_slot;
  logic [2:0]  row_mod6;

  assign ctrl_op_start    = i_act_ctrl_valid && i_act_ctrl_word[0];
  assign ctrl_beat_fire   = i_act_ctrl_valid && i_act_ctrl_word[1];
  assign ctrl_use_scratch = i_act_ctrl_word[3];
  assign ctrl_sw_clear    = i_act_ctrl_valid && i_act_ctrl_word[5];
  assign ctrl_band_en     = i_act_ctrl_word[8:6];
  assign ctrl_row_base    = i_act_ctrl_word[14:9];
  assign ctrl_k_half      = i_act_ctrl_word[15];
  assign ctrl_k_grp       = i_act_ctrl_word[23:16];
  assign ctrl_dim_k_div16 = i_act_ctrl_word[39:28];
  assign ctrl_chunk_rows  = i_act_ctrl_word[47:40];
  assign chunk_rows_any   = (ctrl_chunk_rows == 8'd0);
  // Mask odd/inactive rows (M=1/3/5) to 0 before DSP48E2 pre-adder D+A (4-state X-safe).
  assign ctrl_row_en[0]   = ctrl_band_en[0] && (chunk_rows_any || (ctrl_chunk_rows >= 8'd1));
  assign ctrl_row_en[1]   = ctrl_band_en[0] && (chunk_rows_any || (ctrl_chunk_rows >= 8'd2));
  assign ctrl_row_en[2]   = ctrl_band_en[1] && (chunk_rows_any || (ctrl_chunk_rows >= 8'd3));
  assign ctrl_row_en[3]   = ctrl_band_en[1] && (chunk_rows_any || (ctrl_chunk_rows >= 8'd4));
  assign ctrl_row_en[4]   = ctrl_band_en[2] && (chunk_rows_any || (ctrl_chunk_rows >= 8'd5));
  assign ctrl_row_en[5]   = ctrl_band_en[2] && (chunk_rows_any || (ctrl_chunk_rows >= 8'd6));

  assign eff_wide_k    = (ctrl_dim_k_div16 != 12'd0)
                         ? (ctrl_dim_k_div16 > 12'(WIDE_K_THRESH))
                         : (ctrl_use_scratch ? i_scratch_wide_k : i_op_wide_k);
  assign phys_row_base = ctrl_use_scratch ? (ctrl_row_base + 6'(SCRATCH_OFFSET)) : ctrl_row_base;
  assign base_divmod6  = divmod6_row(phys_row_base);
  assign base_slot     = base_divmod6[5:3];
  assign row_mod6      = base_divmod6[2:0];

  // Chunk-level precomputed bank geometry latched on ctrl_op_start (off the per-beat path).
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic       cfg_eff_wide_k_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [2:0] cfg_row_mod6_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [2:0] cfg_bank_slot_q [0:BANK_CNT-1];

  // 1-stage registered BRAM36 write pipeline isolating all 24 BRAM36 write ports.
  (* shreg_extract = "no" *)
  logic [5:0]   q_wr_we_p0_q;
  (* shreg_extract = "no" *)
  logic [5:0]   q_wr_we_p1_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [8:0]   q_wr_addr_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [127:0] q_wr_data_q;

  // Control pipeline d1 (BRAM dout at t0+1) -> d2 (single shared FFs, 0 equiv-reg 6014).
  logic       beat_valid_d1_q;
  (* shreg_extract = "no" *)
  logic       beat_valid_d2_q;
  (* shreg_extract = "no", direct_reset = "no", extract_reset = "no" *)
  logic [5:0] row_en_d1_q;
  (* shreg_extract = "no", direct_reset = "no", extract_reset = "no" *)
  logic [5:0] row_en_d2_q;
  logic [2:0] row_mod6_d1_q;
  (* shreg_extract = "no", direct_reset = "no", extract_reset = "no" *)
  logic [2:0] row_mod6_d2_q;
  (* shreg_extract = "no", direct_reset = "no", extract_reset = "no" *)
  logic       k_half_d1_q;

  always_ff @(posedge i_clk) begin
    if (!i_rst_n) begin
      local_rst_n_q <= 1'b0;
    end else begin
      local_rst_n_q <= 1'b1;
    end
  end

  always_ff @(posedge i_clk) begin
    if (!local_rst_n_q) begin
      beat_valid_d1_q <= 1'b0;
      beat_valid_d2_q <= 1'b0;
      q_wr_we_p0_q    <= 6'd0;
      q_wr_we_p1_q    <= 6'd0;
    end else begin
      beat_valid_d1_q <= ctrl_beat_fire && !ctrl_sw_clear;
      beat_valid_d2_q <= beat_valid_d1_q && !ctrl_sw_clear;
      q_wr_we_p0_q    <= i_q_wr_we_p0;
      q_wr_we_p1_q    <= i_q_wr_we_p1;
    end
  end

  // rtl-quality: allow sequential-block-without-reset -- reset-free qbank geometry & write pipe
  always_ff @(posedge i_clk) begin
    if (ctrl_op_start) begin
      cfg_eff_wide_k_q <= eff_wide_k;
      cfg_row_mod6_q   <= row_mod6;
      for (int bank_i = 0; bank_i < BANK_CNT; bank_i++) begin
        cfg_bank_slot_q[bank_i] <= (3'(bank_i) < row_mod6) ? (base_slot + 3'd1) : base_slot;
      end
    end

    if ((|i_q_wr_we_p0) || (|i_q_wr_we_p1)) begin
      q_wr_addr_q <= i_q_wr_addr;
      q_wr_data_q <= i_q_wr_data;
    end

    row_en_d1_q   <= ctrl_row_en;
    row_en_d2_q   <= row_en_d1_q;
    row_mod6_d1_q <= cfg_row_mod6_q;
    row_mod6_d2_q <= row_mod6_d1_q;
    k_half_d1_q   <= ctrl_k_half;
  end

  // Six row-mod-6 banks x 2 unified 1024x64b SDP BRAMs (24 RAMB36E2 total) + 2:1 local FF.
  genvar bank_idx;
  generate
    for (bank_idx = 0; bank_idx < BANK_CNT; bank_idx++) begin : gen_qbank
      (* ram_style = "block", rw_addr_collision = "no" *)
      logic [63:0] bram_ev [0:BRAM_DEPTH-1];
      (* ram_style = "block", rw_addr_collision = "no" *)
      logic [63:0] bram_od [0:BRAM_DEPTH-1];

      logic [2:0]  bank_slot_cfg;
      logic        bank_wr_we;
      logic [9:0]  bank_waddr;
      logic [2:0]  bram_raddr_hi;
      logic [9:0]  bram_raddr;
      logic [63:0] dout_ev_q;
      logic [63:0] dout_od_q;
      (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
      logic [63:0] bank_mux_q;

      assign bank_slot_cfg = cfg_bank_slot_q[bank_idx];
      assign bank_wr_we    = q_wr_we_p0_q[bank_idx] || q_wr_we_p1_q[bank_idx];
      assign bank_waddr    = {q_wr_we_p1_q[bank_idx], q_wr_addr_q};
      assign bram_raddr_hi = cfg_eff_wide_k_q
                             ? {bank_slot_cfg[1:0], ctrl_k_grp[7]}
                             : bank_slot_cfg[2:0];
      assign bram_raddr    = {bram_raddr_hi, ctrl_k_grp[6:0]};

      // Reset-free 2x1024x64b SDP BRAM36s (1024x32 side-by-side, 4 RAMB36E2/bank, 0 cascade).
      // rtl-quality: allow sequential-block-without-reset -- reset-free SDP BRAM36 storage
      always_ff @(posedge i_clk) begin
        if (bank_wr_we) begin
          bram_ev[bank_waddr] <= q_wr_data_q[63:0];
          bram_od[bank_waddr] <= q_wr_data_q[127:64];
        end
        if (ctrl_beat_fire) begin
          dout_ev_q <= bram_ev[bram_raddr];
          dout_od_q <= bram_od[bram_raddr];
        end
      end

      // Registered 2:1 half-select FF right after BRAM36 dout (exact t0+2 to skew tree).
      // rtl-quality: allow sequential-block-without-reset -- reset-free 2:1 read mux FF
      always_ff @(posedge i_clk) begin
        bank_mux_q <= k_half_d1_q ? dout_od_q : dout_ev_q;
      end

      assign o_bank_data_bus[bank_idx * 64 +: 64] = bank_mux_q;
    end
  endgenerate

  assign o_beat_valid_ba_d2 = beat_valid_d2_q;
  assign o_beat_valid_bb_d2 = beat_valid_d2_q;
  assign o_beat_valid_bc_d2 = beat_valid_d2_q;
  assign o_row_en_d2        = row_en_d2_q;
  assign o_row_mod6_ba_d2   = row_mod6_d2_q;
  assign o_row_mod6_bb_d2   = row_mod6_d2_q;
  assign o_row_mod6_bc_d2   = row_mod6_d2_q;
endmodule
