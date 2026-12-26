// Activation stream ingress decoder (5-state one_hot FSM) routing META/SCALES/A8/A4/BF16 writes.
// RTL_STRUCTURE: behavioral
// RTL_CHILD_INSTANCE_SITES: 0
module airtllm_act_ingress (
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic         i_clk,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic         i_rst_n,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         i_act_ctrl_valid,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic [63:0]  i_act_ctrl_word,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [7:0]   o_act_rows_loaded,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         o_act_err,
  // Hub broadcast 133b stream
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         s_axis_act_tvalid,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         s_axis_act_tready,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic [127:0] s_axis_act_tdata,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic [3:0]   s_axis_act_tuser,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         s_axis_act_tlast,
  // Internal Fused-MLP SwiGLU scratch 132b stream
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         s_axis_int_wr_tvalid,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         s_axis_int_wr_tready,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic [127:0] s_axis_int_wr_tdata,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic [3:0]   s_axis_int_wr_tuser,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         s_axis_int_wr_tlast,
  // Registered per-bank write fanout to u_ar_qbank, u_ar_scl, and u_ar_bf16
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [5:0]   o_q_wr_we_p0,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [5:0]   o_q_wr_we_p1,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [8:0]   o_q_wr_addr,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [127:0] o_q_wr_data,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [5:0]   o_scl_wr_we,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [8:0]   o_scl_wr_addr,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [71:0]  o_scl_wr_data_lo,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [71:0]  o_scl_wr_data_hi,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         o_bf16_wr_en,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [11:0]  o_bf16_wr_addr,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [127:0] o_bf16_wr_data,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         o_op_wide_k,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         o_scratch_wide_k
);
  localparam int unsigned MAX_ROWS_LIM   = airtllm_pkg::MAX_ROWS;
  localparam int unsigned SCRATCH_OFFSET = airtllm_pkg::TILE_MAX_ROWS;
  localparam int unsigned WIDE_K_THRESH  = 128;

  typedef enum logic [4:0] {
    S_IDLE      = 5'b00001,
    S_RX_QUANT  = 5'b00010,
    S_RX_BF16   = 5'b00100,
    S_WAIT_LAST = 5'b01000,
    S_ERR       = 5'b10000
  } act_ingress_state_e;

  // Stage-2 local synchronous reset leaf for control registers only.
  (* CLOCK_BUFFER_TYPE = "NONE", equivalent_register_removal = "no", shreg_extract = "no",
     keep = "true" *)
  logic local_rst_n_q;

  (* fsm_encoding = "one_hot" *)
  act_ingress_state_e state_q;
  act_ingress_state_e state_d;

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

  // Control strobes from i_act_ctrl_word.
  logic        ctrl_op_start;
  logic        ctrl_clear_rows;
  logic        ctrl_sw_clear;
  logic [11:0] ctrl_dim_k_div16;

  assign ctrl_op_start    = i_act_ctrl_valid && i_act_ctrl_word[0];
  assign ctrl_clear_rows  = i_act_ctrl_valid && i_act_ctrl_word[2];
  assign ctrl_sw_clear    = i_act_ctrl_valid && i_act_ctrl_word[5];
  assign ctrl_dim_k_div16 = i_act_ctrl_word[39:28];

  // Control state registers (Stage-2 local reset; no reset-pin extraction on sw clear).
  logic        rst_released_q;
  logic        rx_src_int_q;
  logic        rx_src_int_d;
  logic [7:0]  rows_loaded_q;
  logic [7:0]  rows_loaded_d;
  logic        act_err_q;
  logic        act_err_d;
  logic [1:0]  a4_mask_rem_q;
  logic [1:0]  a4_mask_rem_d;
  logic        a4_mask_idx_q;
  logic        a4_mask_idx_d;
  logic [5:0]  scl_kblk_q;
  logic [5:0]  scl_kblk_d;
  logic [7:0]  data_kgrp_q;
  logic [7:0]  data_kgrp_d;
  logic [7:0]  bf16_beat_q;
  logic [7:0]  bf16_beat_d;
  logic        op_wide_k_q;
  logic        scratch_wide_k_q;

  // Reset-free metadata and shift-buffer registers.
  logic [2:0]   rx_bank_q;
  logic [2:0]   rx_slot_q;
  logic [11:0]  rx_end_k_grp_q;
  logic [11:0]  rx_end_kblk_q;
  logic         rx_wide_k_q;
  logic [1:0]   rx_act_fmt_q;
  logic         rx_is_scratch_q;
  logic [3:0]   bf16_slot_q;
  logic [255:0] a4_mask_buf_q;

  // Registered write fanout outputs (reset only on WE control bits).
  logic [5:0]   q_wr_we_p0_q;
  logic [5:0]   q_wr_we_p1_q;
  logic [8:0]   q_wr_addr_q;
  logic [127:0] q_wr_data_q;
  logic [5:0]   scl_wr_we_q;
  logic [8:0]   scl_wr_addr_q;
  logic [71:0]  scl_wr_data_lo_q;
  logic [71:0]  scl_wr_data_hi_q;
  logic         bf16_wr_en_q;
  logic [11:0]  bf16_wr_addr_q;
  logic [127:0] bf16_wr_data_q;

  // Active AXIS input arbitration (locks onto source stream for full packet).
  logic         use_int_stream;
  logic         s_ing_axis_tvalid;
  logic         s_ing_axis_tready;
  logic [127:0] s_ing_axis_tdata;
  logic [3:0]   s_ing_axis_tuser;
  logic         s_ing_axis_tlast;
  logic         rx_fire;

  always_comb begin
    if (!rst_released_q || (state_q == S_ERR)) begin
      s_axis_int_wr_tready = 1'b0;
      s_axis_act_tready    = 1'b0;
      use_int_stream       = 1'b0;
    end else if (state_q == S_IDLE) begin
      s_axis_int_wr_tready = 1'b1;
      s_axis_act_tready    = !s_axis_int_wr_tvalid;
      use_int_stream       = s_axis_int_wr_tvalid;
    end else begin
      s_axis_int_wr_tready = rx_src_int_q;
      s_axis_act_tready    = !rx_src_int_q;
      use_int_stream       = rx_src_int_q;
    end

    if (use_int_stream) begin
      s_ing_axis_tvalid = s_axis_int_wr_tvalid;
      s_ing_axis_tready = s_axis_int_wr_tready;
      s_ing_axis_tdata  = s_axis_int_wr_tdata;
      s_ing_axis_tuser  = s_axis_int_wr_tuser;
      s_ing_axis_tlast  = s_axis_int_wr_tlast;
    end else begin
      s_ing_axis_tvalid = s_axis_act_tvalid;
      s_ing_axis_tready = s_axis_act_tready;
      s_ing_axis_tdata  = s_axis_act_tdata;
      s_ing_axis_tuser  = s_axis_act_tuser;
      s_ing_axis_tlast  = s_axis_act_tlast;
    end

    rx_fire = s_ing_axis_tvalid && s_ing_axis_tready;
  end

  // META decode helpers and A4 sign-extension.
  logic [7:0]   meta_row_raw;
  logic [11:0]  meta_dim_k_div16;
  logic [1:0]   meta_act_fmt;
  logic         meta_is_scratch;
  logic         meta_has_a4_mask;
  logic [7:0]   meta_k_grp_base;
  logic [15:0]  meta_total_dim_k;
  logic [11:0]  meta_eff_dim_k_div16;
  logic         meta_eff_wide_k;
  logic [7:0]   meta_phys_row_ext;
  logic         meta_row_oob;
  logic [5:0]   meta_divmod6;
  logic [1:0]   meta_a4_beats;
  logic [127:0] a4_sext_data;
  logic [7:0]   scl_a4_flags;
  logic [71:0]  scl_pack_lo;
  logic [71:0]  scl_pack_hi;
  logic [5:0]   bank_one_hot;

  assign meta_row_raw         = s_ing_axis_tdata[7:0];
  assign meta_dim_k_div16     = s_ing_axis_tdata[23:12];
  assign meta_act_fmt         = s_ing_axis_tdata[25:24];
  assign meta_is_scratch      = s_ing_axis_tdata[26];
  assign meta_has_a4_mask     = s_ing_axis_tdata[27];
  assign meta_k_grp_base      = s_ing_axis_tdata[35:28];
  assign meta_total_dim_k     = s_ing_axis_tdata[51:36];
  assign meta_eff_dim_k_div16 = (meta_total_dim_k != 16'd0) ?
      meta_total_dim_k[15:4] : meta_dim_k_div16;
  assign meta_eff_wide_k      = (meta_eff_dim_k_div16 > 12'(WIDE_K_THRESH));
  assign meta_phys_row_ext    = meta_is_scratch ?
      (meta_row_raw + 8'(SCRATCH_OFFSET)) : meta_row_raw;
  assign meta_row_oob         = (meta_phys_row_ext >= 8'(MAX_ROWS_LIM));
  assign meta_divmod6         = divmod6_row(meta_phys_row_ext[5:0]);
  assign meta_a4_beats        = (meta_dim_k_div16 > 12'(WIDE_K_THRESH)) ? 2'd2 : 2'd1;

  always_comb begin
    for (int lane_idx = 0; lane_idx < 16; lane_idx++) begin
      a4_sext_data[lane_idx * 8 +: 8] = {
        {4{s_ing_axis_tdata[lane_idx * 4 + 3]}},
        s_ing_axis_tdata[lane_idx * 4 +: 4]
      };
    end

    if (rx_act_fmt_q == airtllm_pkg::ACT_FMT_PURE_A4) begin
      scl_a4_flags = 8'hFF;
    end else if (rx_act_fmt_q == airtllm_pkg::ACT_FMT_PURE_A8) begin
      scl_a4_flags = 8'h00;
    end else begin
      scl_a4_flags = a4_mask_buf_q[7:0];
    end

    for (int grp_idx = 0; grp_idx < 4; grp_idx++) begin
      scl_pack_lo[grp_idx * 18 +: 18] = {
        1'b0,
        scl_a4_flags[grp_idx],
        s_ing_axis_tdata[grp_idx * 16 +: 16]
      };
      scl_pack_hi[grp_idx * 18 +: 18] = {
        1'b0,
        scl_a4_flags[grp_idx + 4],
        s_ing_axis_tdata[(grp_idx + 4) * 16 +: 16]
      };
    end

    bank_one_hot = 6'd0;
    if (rx_bank_q < 3'd6) begin
      bank_one_hot[rx_bank_q] = 1'b1;
    end
  end

  // Next-state and write-enable combinational logic for 5-state act_ingress_fsm.
  logic [5:0]   q_wr_we_p0_d;
  logic [5:0]   q_wr_we_p1_d;
  logic [8:0]   q_wr_addr_d;
  logic [127:0] q_wr_data_d;
  logic [5:0]   scl_wr_we_d;
  logic [8:0]   scl_wr_addr_d;
  logic         bf16_wr_en_d;
  logic [11:0]  bf16_wr_addr_d;
  logic         latch_meta_quant;
  logic         latch_meta_bf16;
  logic         load_a4_mask_lo;
  logic         load_a4_mask_hi;
  logic         shift_a4_mask;
  logic         q_pair_sel;
  logic [8:0]   q_addr_calc;
  logic         data_kgrp_is_last;
  logic         scl_kblk_is_done;

  assign q_pair_sel        = rx_wide_k_q ? rx_slot_q[1] : rx_slot_q[2];
  assign q_addr_calc       = rx_wide_k_q ? {rx_slot_q[0], data_kgrp_q[7:0]}
                                         : {rx_slot_q[1:0], data_kgrp_q[6:0]};
  assign data_kgrp_is_last = ({4'd0, data_kgrp_q} + 12'd1) >= rx_end_k_grp_q;
  assign scl_kblk_is_done  = ({6'd0, scl_kblk_q} >= rx_end_kblk_q);

  always_comb begin
    state_d          = state_q;
    rx_src_int_d     = rx_src_int_q;
    rows_loaded_d    = rows_loaded_q;
    act_err_d        = act_err_q;
    a4_mask_rem_d    = a4_mask_rem_q;
    a4_mask_idx_d    = a4_mask_idx_q;
    scl_kblk_d       = scl_kblk_q;
    data_kgrp_d      = data_kgrp_q;
    bf16_beat_d      = bf16_beat_q;

    q_wr_we_p0_d     = 6'd0;
    q_wr_we_p1_d     = 6'd0;
    q_wr_addr_d      = q_addr_calc;
    q_wr_data_d      = s_ing_axis_tdata;
    scl_wr_we_d      = 6'd0;
    scl_wr_addr_d    = {rx_slot_q, scl_kblk_q};
    bf16_wr_en_d     = 1'b0;
    bf16_wr_addr_d   = {bf16_slot_q, bf16_beat_q};

    latch_meta_quant = 1'b0;
    latch_meta_bf16  = 1'b0;
    load_a4_mask_lo  = 1'b0;
    load_a4_mask_hi  = 1'b0;
    shift_a4_mask    = 1'b0;

    if (ctrl_clear_rows) begin
      rows_loaded_d = 8'd0;
    end

    if (ctrl_sw_clear) begin
      state_d       = S_IDLE;
      rx_src_int_d  = 1'b0;
      rows_loaded_d = 8'd0;
      act_err_d     = 1'b0;
      a4_mask_rem_d = 2'd0;
      a4_mask_idx_d = 1'b0;
      scl_kblk_d    = 6'd0;
      data_kgrp_d   = 8'd0;
      bf16_beat_d   = 8'd0;
    end else begin
      case (state_q)
        S_IDLE: begin
          if (rx_fire) begin
            rx_src_int_d = use_int_stream;
            if (s_ing_axis_tuser == airtllm_pkg::TUSER_ACT_META) begin
              if (meta_row_oob) begin
                state_d   = S_ERR;
                act_err_d = 1'b1;
              end else begin
                latch_meta_quant = 1'b1;
                a4_mask_rem_d    = meta_has_a4_mask ? meta_a4_beats : 2'd0;
                a4_mask_idx_d    = 1'b0;
                scl_kblk_d       = {1'b0, meta_k_grp_base[7:3]};
                data_kgrp_d      = meta_k_grp_base;
                state_d          = s_ing_axis_tlast ? S_IDLE : S_RX_QUANT;
              end
            end else if (s_ing_axis_tuser == airtllm_pkg::TUSER_ACT_BF16_META) begin
              latch_meta_bf16 = 1'b1;
              bf16_beat_d     = 8'd0;
              state_d         = s_ing_axis_tlast ? S_IDLE : S_RX_BF16;
            end else begin
              state_d   = S_ERR;
              act_err_d = 1'b1;
            end
          end
        end

        S_RX_QUANT: begin
          if (rx_fire) begin
            if ((s_ing_axis_tuser == airtllm_pkg::TUSER_ACT_META) &&
                (a4_mask_rem_q != 2'd0)) begin
              if (!a4_mask_idx_q) begin
                load_a4_mask_lo = 1'b1;
              end else begin
                load_a4_mask_hi = 1'b1;
              end
              a4_mask_rem_d = a4_mask_rem_q - 2'd1;
              a4_mask_idx_d = 1'b1;
              if (s_ing_axis_tlast) begin
                state_d = S_IDLE;
              end
            end else if (s_ing_axis_tuser == airtllm_pkg::TUSER_ACT_SCALES) begin
              scl_wr_we_d   = bank_one_hot;
              scl_wr_addr_d = {rx_slot_q, scl_kblk_q};
              scl_kblk_d    = scl_kblk_q + 6'd1;
              shift_a4_mask = (rx_act_fmt_q == airtllm_pkg::ACT_FMT_MIXED_A4A8);
              if (s_ing_axis_tlast) begin
                if (!rx_is_scratch_q && (rows_loaded_q < 8'(MAX_ROWS_LIM))) begin
                  rows_loaded_d = rows_loaded_q + 8'd1;
                end
                state_d = S_IDLE;
              end
            end else if ((s_ing_axis_tuser == airtllm_pkg::TUSER_ACT_A8_DATA) ||
                         (s_ing_axis_tuser == airtllm_pkg::TUSER_ACT_A4_DATA)) begin
              if (!q_pair_sel) begin
                q_wr_we_p0_d = bank_one_hot;
              end else begin
                q_wr_we_p1_d = bank_one_hot;
              end
              q_wr_addr_d = q_addr_calc;
              q_wr_data_d = (s_ing_axis_tuser == airtllm_pkg::TUSER_ACT_A4_DATA)
                            ? a4_sext_data : s_ing_axis_tdata;
              data_kgrp_d = data_kgrp_q + 8'd1;
              if (s_ing_axis_tlast) begin
                if (!rx_is_scratch_q && (rows_loaded_q < 8'(MAX_ROWS_LIM))) begin
                  rows_loaded_d = rows_loaded_q + 8'd1;
                end
                state_d = S_IDLE;
              end else if (data_kgrp_is_last && scl_kblk_is_done) begin
                state_d = S_WAIT_LAST;
              end
            end else begin
              state_d   = S_ERR;
              act_err_d = 1'b1;
            end
          end
        end

        S_RX_BF16: begin
          if (rx_fire) begin
            if (s_ing_axis_tuser == airtllm_pkg::TUSER_ACT_BF16_DATA) begin
              bf16_wr_en_d   = 1'b1;
              bf16_wr_addr_d = {bf16_slot_q, bf16_beat_q};
              bf16_beat_d    = bf16_beat_q + 8'd1;
              if (s_ing_axis_tlast) begin
                state_d = S_IDLE;
              end
            end else begin
              state_d   = S_ERR;
              act_err_d = 1'b1;
            end
          end
        end

        S_WAIT_LAST: begin
          if (rx_fire && s_ing_axis_tlast) begin
            if (!rx_is_scratch_q && (rows_loaded_q < 8'(MAX_ROWS_LIM))) begin
              rows_loaded_d = rows_loaded_q + 8'd1;
            end
            state_d = S_IDLE;
          end
        end

        S_ERR: begin
          state_d   = S_ERR;
          act_err_d = 1'b1;
        end

        default: begin
          state_d   = S_ERR;
          act_err_d = 1'b1;
        end
      endcase
    end
  end

  // Stage-2 local reset register.
  always_ff @(posedge i_clk) begin
    if (!i_rst_n) begin
      local_rst_n_q <= 1'b0;
    end else begin
      local_rst_n_q <= 1'b1;
    end
  end

  // Control state and write-enable outputs (Stage-2 local reset).
  always_ff @(posedge i_clk) begin
    if (!local_rst_n_q) begin
      rst_released_q <= 1'b0;
      state_q        <= S_IDLE;
      rx_src_int_q   <= 1'b0;
      rows_loaded_q  <= 8'd0;
      act_err_q      <= 1'b0;
      a4_mask_rem_q  <= 2'd0;
      a4_mask_idx_q  <= 1'b0;
      scl_kblk_q     <= 6'd0;
      data_kgrp_q    <= 8'd0;
      bf16_beat_q      <= 8'd0;
      op_wide_k_q      <= 1'b0;
      scratch_wide_k_q <= 1'b0;
      q_wr_we_p0_q     <= 6'd0;
      q_wr_we_p1_q   <= 6'd0;
      scl_wr_we_q    <= 6'd0;
      bf16_wr_en_q   <= 1'b0;
    end else begin
      rst_released_q <= 1'b1;
      state_q        <= state_d;
      rx_src_int_q   <= rx_src_int_d;
      rows_loaded_q  <= rows_loaded_d;
      act_err_q      <= act_err_d;
      a4_mask_rem_q  <= a4_mask_rem_d;
      a4_mask_idx_q  <= a4_mask_idx_d;
      scl_kblk_q     <= scl_kblk_d;
      data_kgrp_q    <= data_kgrp_d;
      bf16_beat_q    <= bf16_beat_d;
      if (ctrl_sw_clear) begin
        op_wide_k_q      <= 1'b0;
        scratch_wide_k_q <= 1'b0;
      end else begin
        if (latch_meta_quant && !meta_is_scratch) begin
          op_wide_k_q <= meta_eff_wide_k;
        end else if (ctrl_op_start && !i_act_ctrl_word[3]) begin
          op_wide_k_q <= (ctrl_dim_k_div16 > 12'(WIDE_K_THRESH));
        end
        if (latch_meta_quant && meta_is_scratch) begin
          scratch_wide_k_q <= meta_eff_wide_k;
        end else if (ctrl_op_start && i_act_ctrl_word[3]) begin
          scratch_wide_k_q <= (ctrl_dim_k_div16 > 12'(WIDE_K_THRESH));
        end
      end
      q_wr_we_p0_q   <= q_wr_we_p0_d;
      q_wr_we_p1_q   <= q_wr_we_p1_d;
      scl_wr_we_q    <= scl_wr_we_d;
      bf16_wr_en_q   <= bf16_wr_en_d;
    end
  end

  // Reset-free datapath write payload and valid-gated row metadata registers.
  // rtl-quality: allow sequential-block-without-reset -- reset-free ingress datapath & metadata
  always_ff @(posedge i_clk) begin
    if (latch_meta_quant) begin
      rx_slot_q       <= meta_divmod6[5:3];
      rx_bank_q       <= meta_divmod6[2:0];
      rx_end_k_grp_q  <= {4'd0, meta_k_grp_base} + meta_dim_k_div16;
      rx_end_kblk_q   <= {7'd0, meta_k_grp_base[7:3]} + ((meta_dim_k_div16 + 12'd7) >> 3);
      rx_wide_k_q     <= meta_eff_wide_k;
      rx_act_fmt_q    <= meta_act_fmt;
      rx_is_scratch_q <= meta_is_scratch;
      a4_mask_buf_q   <= 256'd0;
    end else if (load_a4_mask_lo) begin
      a4_mask_buf_q[127:0] <= s_ing_axis_tdata;
    end else if (load_a4_mask_hi) begin
      a4_mask_buf_q[255:128] <= s_ing_axis_tdata;
    end else if (shift_a4_mask) begin
      a4_mask_buf_q <= {8'd0, a4_mask_buf_q[255:8]};
    end

    if (latch_meta_bf16) begin
      bf16_slot_q <= s_ing_axis_tdata[3:0];
    end

    q_wr_addr_q      <= q_wr_addr_d;
    q_wr_data_q      <= q_wr_data_d;
    scl_wr_addr_q    <= scl_wr_addr_d;
    scl_wr_data_lo_q <= scl_pack_lo;
    scl_wr_data_hi_q <= scl_pack_hi;
    bf16_wr_addr_q   <= bf16_wr_addr_d;
    bf16_wr_data_q   <= s_ing_axis_tdata;
  end

  assign o_act_rows_loaded = rows_loaded_q;
  assign o_act_err         = act_err_q;
  assign o_q_wr_we_p0      = q_wr_we_p0_q;
  assign o_q_wr_we_p1      = q_wr_we_p1_q;
  assign o_q_wr_addr       = q_wr_addr_q;
  assign o_q_wr_data       = q_wr_data_q;
  assign o_scl_wr_we       = scl_wr_we_q;
  assign o_scl_wr_addr     = scl_wr_addr_q;
  assign o_scl_wr_data_lo  = scl_wr_data_lo_q;
  assign o_scl_wr_data_hi  = scl_wr_data_hi_q;
  assign o_bf16_wr_en      = bf16_wr_en_q;
  assign o_bf16_wr_addr    = bf16_wr_addr_q;
  assign o_bf16_wr_data    = bf16_wr_data_q;
  assign o_op_wide_k       = op_wide_k_q;
  assign o_scratch_wide_k  = scratch_wide_k_q;
endmodule
