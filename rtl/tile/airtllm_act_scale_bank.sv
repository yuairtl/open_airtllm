// Twelve-BRAM36 UG573 asymmetric SDP activation scale bank (512x72b W / 2048x18b R, t0+10->t0+13).
// RTL_STRUCTURE: behavioral
// RTL_CHILD_INSTANCE_SITES: 0
module airtllm_act_scale_bank (
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic        i_clk,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic        i_rst_n,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic        i_act_ctrl_valid,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic [63:0] i_act_ctrl_word,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic [5:0]  i_scl_wr_we,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic [8:0]  i_scl_wr_addr,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic [71:0] i_scl_wr_data_lo,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic [71:0] i_scl_wr_data_hi,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [95:0] o_ascale_bus
);
  localparam int unsigned BANK_CNT       = 6;
  localparam int unsigned RD_DEPTH       = 2048;
  localparam int unsigned SRL_DEPTH      = 9;
  localparam int unsigned TOK_W          = 22;
  localparam int unsigned SCRATCH_OFFSET = airtllm_pkg::TILE_MAX_ROWS;

  // Stage-2 local synchronous reset leaf (tiny 12-FF leaf: allow merge).
  (* CLOCK_BUFFER_TYPE = "NONE", shreg_extract = "no" *)
  logic local_rst_n_q;

  /* verilator lint_off UNUSEDSIGNAL */
  logic [63:0] act_ctrl_word_unused;
  logic [15:0] scl_wr_flags_unused;
  /* verilator lint_on UNUSEDSIGNAL */
  assign act_ctrl_word_unused = i_act_ctrl_word;
  assign scl_wr_flags_unused  = {
    i_scl_wr_data_hi[71:70], i_scl_wr_data_hi[53:52],
    i_scl_wr_data_hi[35:34], i_scl_wr_data_hi[17:16],
    i_scl_wr_data_lo[71:70], i_scl_wr_data_lo[53:52],
    i_scl_wr_data_lo[35:34], i_scl_wr_data_lo[17:16]
  };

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

  // Delay beat-0 token by 10 cycles (9 SRL16E + 1 FDRE) so BRAM reads launch at t0+10.
  logic             ctrl_beat_fire;
  logic             ctrl_sw_clear;
  logic [2:0]       ctrl_band_en;
  logic [7:0]       ctrl_chunk_rows;
  logic             chunk_rows_any;
  logic [5:0]       ctrl_row_en;
  logic [5:0]       ctrl_row_vld;
  logic [TOK_W-1:0] tok_in;
  (* shreg_extract = "yes" *)
  logic [TOK_W-1:0] tok_srl_q [0:SRL_DEPTH-1];
  (* shreg_extract = "no" *)
  logic [TOK_W-1:0] tok_d10_q;

  assign ctrl_beat_fire  = i_act_ctrl_valid && i_act_ctrl_word[1];
  assign ctrl_sw_clear   = i_act_ctrl_valid && i_act_ctrl_word[5];
  assign ctrl_band_en    = i_act_ctrl_word[8:6];
  assign ctrl_chunk_rows = i_act_ctrl_word[47:40];
  assign chunk_rows_any  = (ctrl_chunk_rows == 8'd0);
  // Mask odd/inactive rows (M=1/3/5) to 16'd0 at t0+12 (0 extra LL, 4-state X-safe).
  assign ctrl_row_en[0]  = ctrl_band_en[0] && (chunk_rows_any || (ctrl_chunk_rows >= 8'd1));
  assign ctrl_row_en[1]  = ctrl_band_en[0] && (chunk_rows_any || (ctrl_chunk_rows >= 8'd2));
  assign ctrl_row_en[2]  = ctrl_band_en[1] && (chunk_rows_any || (ctrl_chunk_rows >= 8'd3));
  assign ctrl_row_en[3]  = ctrl_band_en[1] && (chunk_rows_any || (ctrl_chunk_rows >= 8'd4));
  assign ctrl_row_en[4]  = ctrl_band_en[2] && (chunk_rows_any || (ctrl_chunk_rows >= 8'd5));
  assign ctrl_row_en[5]  = ctrl_band_en[2] && (chunk_rows_any || (ctrl_chunk_rows >= 8'd6));
  assign ctrl_row_vld    = (ctrl_beat_fire && !ctrl_sw_clear) ? ctrl_row_en : 6'd0;

  // Token: {row_vld[5:0], use_scratch, row_base[5:0], k_blk[5:0], k_grp[2:0]}.
  assign tok_in = {
    ctrl_row_vld,
    i_act_ctrl_word[3],
    i_act_ctrl_word[14:9],
    i_act_ctrl_word[24:19],
    i_act_ctrl_word[18:16]
  };

  always_ff @(posedge i_clk) begin
    if (!i_rst_n) begin
      local_rst_n_q <= 1'b0;
    end else begin
      local_rst_n_q <= 1'b1;
    end
  end

  // rtl-quality: allow sequential-block-without-reset -- pure SRL16E delay chain to t0+10
  always_ff @(posedge i_clk) begin
    tok_srl_q[0] <= tok_in;
    for (int tap_idx = 1; tap_idx < SRL_DEPTH; tap_idx++) begin
      tok_srl_q[tap_idx] <= tok_srl_q[tap_idx - 1];
    end
    tok_d10_q <= tok_srl_q[SRL_DEPTH - 1];
  end

  // Decode delayed token at cycle t0+10.
  logic [5:0] row_vld_d10;
  logic       use_scratch_d10;
  logic [5:0] row_base_d10;
  logic [5:0] k_blk_d10;
  logic [2:0] k_grp_d10;
  logic [5:0] phys_row_d10;
  logic [5:0] divmod6_d10;
  logic [2:0] base_slot_d10;
  logic [2:0] row_mod6_d10;

  assign row_vld_d10     = tok_d10_q[21:16];
  assign use_scratch_d10 = tok_d10_q[15];
  assign row_base_d10    = tok_d10_q[14:9];
  assign k_blk_d10       = tok_d10_q[8:3];
  assign k_grp_d10       = tok_d10_q[2:0];
  assign phys_row_d10    = use_scratch_d10 ? (row_base_d10 + 6'(SCRATCH_OFFSET)) : row_base_d10;
  assign divmod6_d10     = divmod6_row(phys_row_d10);
  assign base_slot_d10   = divmod6_d10[5:3];
  assign row_mod6_d10    = divmod6_d10[2:0];

  // Control metadata aligned with BRAM array read (t0+11) and DOA_REG=1 output (t0+12).
  logic [5:0] row_vld_d11_q;
  logic [5:0] row_vld_d12_q;
  logic       grp_hi_d11_q;
  logic       grp_hi_d12_q;
  logic [2:0] row_mod6_d11_q;
  logic [2:0] row_mod6_d12_q;

  always_ff @(posedge i_clk) begin
    if (!local_rst_n_q) begin
      row_vld_d11_q <= 6'd0;
      row_vld_d12_q <= 6'd0;
    end else begin
      row_vld_d11_q <= row_vld_d10;
      row_vld_d12_q <= row_vld_d11_q;
    end
  end

  // rtl-quality: allow sequential-block-without-reset -- reset-free scale read sideband pipe
  always_ff @(posedge i_clk) begin
    grp_hi_d11_q   <= k_grp_d10[2];
    grp_hi_d12_q   <= grp_hi_d11_q;
    row_mod6_d11_q <= row_mod6_d10;
    row_mod6_d12_q <= row_mod6_d11_q;
  end

  // Six banks x 2 UG573 asymmetric SDP BRAM36 (Write 512x64b / Read 2048x16b, DOA_REG=1).
  logic [15:0] bank_bf16_d12 [0:BANK_CNT-1];

  genvar bank_idx;
  generate
    for (bank_idx = 0; bank_idx < BANK_CNT; bank_idx++) begin : gen_scl_bank
      (* ram_style = "block" *)
      logic [15:0] scl_lo_mem [0:RD_DEPTH-1];
      (* ram_style = "block" *)
      logic [15:0] scl_hi_mem [0:RD_DEPTH-1];

      logic [2:0]  bank_slot_d10;
      logic [10:0] bank_raddr_d10;
      logic [15:0] rd_lo_d11_q;
      logic [15:0] rd_hi_d11_q;
      logic [15:0] rd_lo_d12_q;
      logic [15:0] rd_hi_d12_q;

      assign bank_slot_d10  = (3'(bank_idx) < row_mod6_d10)
                              ? (base_slot_d10 + 3'd1) : base_slot_d10;
      assign bank_raddr_d10 = {bank_slot_d10, k_blk_d10, k_grp_d10[1:0]};

      // Reset-free UG573 asymmetric SDP BRAM36 + DOA_REG=1 output pipeline (RSTRAM/RSTREG=0).
      // rtl-quality: allow sequential-block-without-reset -- reset-free asym SDP BRAM36 & DOA_REG
      always_ff @(posedge i_clk) begin
        if (i_scl_wr_we[bank_idx]) begin
          scl_lo_mem[{i_scl_wr_addr, 2'd0}] <= i_scl_wr_data_lo[15:0];
          scl_lo_mem[{i_scl_wr_addr, 2'd1}] <= i_scl_wr_data_lo[33:18];
          scl_lo_mem[{i_scl_wr_addr, 2'd2}] <= i_scl_wr_data_lo[51:36];
          scl_lo_mem[{i_scl_wr_addr, 2'd3}] <= i_scl_wr_data_lo[69:54];

          scl_hi_mem[{i_scl_wr_addr, 2'd0}] <= i_scl_wr_data_hi[15:0];
          scl_hi_mem[{i_scl_wr_addr, 2'd1}] <= i_scl_wr_data_hi[33:18];
          scl_hi_mem[{i_scl_wr_addr, 2'd2}] <= i_scl_wr_data_hi[51:36];
          scl_hi_mem[{i_scl_wr_addr, 2'd3}] <= i_scl_wr_data_hi[69:54];
        end

        rd_lo_d11_q <= scl_lo_mem[bank_raddr_d10];
        rd_hi_d11_q <= scl_hi_mem[bank_raddr_d10];
        rd_lo_d12_q <= rd_lo_d11_q;
        rd_hi_d12_q <= rd_hi_d11_q;
      end

      // Collapsed 2:1 fabric read mux selecting K-groups 0..3 vs 4..7.
      assign bank_bf16_d12[bank_idx] = grp_hi_d12_q ? rd_hi_d12_q : rd_lo_d12_q;
    end
  endgenerate

  // Outer 6:1 barrel alignment to {b2_r1, b2_r0, b1_r1, b1_r0, b0_r1, b0_r0} registered at t0+13.
  logic [15:0] lane_bf16_d12 [0:BANK_CNT-1];
  logic [95:0] ascale_out_d12;
  logic [95:0] ascale_out_q;

  always_comb begin
    case (row_mod6_d12_q)
      3'd0: begin
        lane_bf16_d12[0] = bank_bf16_d12[0];
        lane_bf16_d12[1] = bank_bf16_d12[1];
        lane_bf16_d12[2] = bank_bf16_d12[2];
        lane_bf16_d12[3] = bank_bf16_d12[3];
        lane_bf16_d12[4] = bank_bf16_d12[4];
        lane_bf16_d12[5] = bank_bf16_d12[5];
      end
      3'd1: begin
        lane_bf16_d12[0] = bank_bf16_d12[1];
        lane_bf16_d12[1] = bank_bf16_d12[2];
        lane_bf16_d12[2] = bank_bf16_d12[3];
        lane_bf16_d12[3] = bank_bf16_d12[4];
        lane_bf16_d12[4] = bank_bf16_d12[5];
        lane_bf16_d12[5] = bank_bf16_d12[0];
      end
      3'd2: begin
        lane_bf16_d12[0] = bank_bf16_d12[2];
        lane_bf16_d12[1] = bank_bf16_d12[3];
        lane_bf16_d12[2] = bank_bf16_d12[4];
        lane_bf16_d12[3] = bank_bf16_d12[5];
        lane_bf16_d12[4] = bank_bf16_d12[0];
        lane_bf16_d12[5] = bank_bf16_d12[1];
      end
      3'd3: begin
        lane_bf16_d12[0] = bank_bf16_d12[3];
        lane_bf16_d12[1] = bank_bf16_d12[4];
        lane_bf16_d12[2] = bank_bf16_d12[5];
        lane_bf16_d12[3] = bank_bf16_d12[0];
        lane_bf16_d12[4] = bank_bf16_d12[1];
        lane_bf16_d12[5] = bank_bf16_d12[2];
      end
      3'd4: begin
        lane_bf16_d12[0] = bank_bf16_d12[4];
        lane_bf16_d12[1] = bank_bf16_d12[5];
        lane_bf16_d12[2] = bank_bf16_d12[0];
        lane_bf16_d12[3] = bank_bf16_d12[1];
        lane_bf16_d12[4] = bank_bf16_d12[2];
        lane_bf16_d12[5] = bank_bf16_d12[3];
      end
      3'd5: begin
        lane_bf16_d12[0] = bank_bf16_d12[5];
        lane_bf16_d12[1] = bank_bf16_d12[0];
        lane_bf16_d12[2] = bank_bf16_d12[1];
        lane_bf16_d12[3] = bank_bf16_d12[2];
        lane_bf16_d12[4] = bank_bf16_d12[3];
        lane_bf16_d12[5] = bank_bf16_d12[4];
      end
      default: begin
        lane_bf16_d12[0] = 16'd0;
        lane_bf16_d12[1] = 16'd0;
        lane_bf16_d12[2] = 16'd0;
        lane_bf16_d12[3] = 16'd0;
        lane_bf16_d12[4] = 16'd0;
        lane_bf16_d12[5] = 16'd0;
      end
    endcase

    for (int lane_i = 0; lane_i < BANK_CNT; lane_i++) begin
      ascale_out_d12[lane_i * 16 +: 16] =
          row_vld_d12_q[lane_i] ? lane_bf16_d12[lane_i] : 16'd0;
    end
  end

  // rtl-quality: allow sequential-block-without-reset -- reset-free BF16 ascale output register
  always_ff @(posedge i_clk) begin
    ascale_out_q <= ascale_out_d12;
  end

  assign o_ascale_bus = ascale_out_q;
endmodule
