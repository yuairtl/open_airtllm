// Clean-room MoE Scatter-Add & Drain core (16U CH=4+OREG RMW, single-write LUTRAM, reg ops).
// RTL_STRUCTURE: behavioral
// RTL_CHILD_INSTANCE_SITES: 0
module airtllm_moe_scat_drain_core (
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic         i_clk,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         i_rst_n,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         i_cfg_valid,
  /* verilator lint_off UNUSEDSIGNAL */
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic [127:0] i_cfg_word,
  /* verilator lint_on UNUSEDSIGNAL */
  // Control & chunk table from u_moe_gate_topk
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         i_layer_clear,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         i_chunk_wr_en,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic [5:0]   i_chunk_wr_idx,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic [5:0]   i_chunk_wr_row,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic [31:0]  i_chunk_wr_wgt,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         i_scat_start,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic [6:0]   i_scat_rows,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         i_drain_start,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         o_scat_chunk_done_q,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         o_drain_done_q,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         o_scat_err_q,
  // Expert AllReduce FP32 result stream (TUSER_RES_FP32)
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         s_axis_exp_tvalid,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         s_axis_exp_tready,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic [127:0] s_axis_exp_tdata,
  // Token pass-through slice (m_axis_moe_in -> u_hub_xbar)
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         s_axis_tok_in_tvalid,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         s_axis_tok_in_tready,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic [127:0] s_axis_tok_in_tdata,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic [3:0]   s_axis_tok_in_tuser,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic         s_axis_tok_in_tlast,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         m_axis_tok_out_tvalid,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         m_axis_tok_out_tready,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  output logic [127:0] m_axis_tok_out_tdata,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  output logic [3:0]   m_axis_tok_out_tuser,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  output logic         m_axis_tok_out_tlast,
  // Accumulated MoE delta drain to u_norm_quant.s_axis_moe_drain
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         m_axis_res_drain_tvalid,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         m_axis_res_drain_tready,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  output logic [127:0] m_axis_res_drain_tdata,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  output logic [3:0]   m_axis_res_drain_tuser,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  output logic         m_axis_res_drain_tlast,
  // 16-URAM288 CH=4+OREG scatter-add accumulator array interface (5-cycle read)
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         o_uram_wr_en_q,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  output logic [14:0]  o_uram_wr_addr_q,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  output logic [127:0] o_uram_wr_data_q,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         o_uram_rd_en_q,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  output logic [14:0]  o_uram_rd_addr_q,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         i_uram_rd_valid_q,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic [127:0] i_uram_rd_data_q,
  // Strictly registered 4-lane FP32 MAC bank interface (u_scat_ops)
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         o_mul_valid_q,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  output logic [127:0] o_exp_vec_q,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  output logic [31:0]  o_wgt_fp32_q,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic [127:0] i_wgt_vec_q,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         o_add_valid_q,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  output logic [127:0] o_acc_old_q,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  output logic [127:0] o_wgt_in_q,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         i_add_valid_q,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic [127:0] i_acc_new_q
);
  localparam bit [4:0] DR_FIFO_DEPTH_U5 = 5'd16;

  // 5-state one-hot Scatter-Add & Drain FSM (S_SCAT_PRE primes chunk_tbl_mem DOA_REG=1).
  typedef enum logic [4:0] {
    S_IDLE       = 5'b00001,
    S_SCAT_PRE   = 5'b00010,
    S_SCAT_RMW   = 5'b00100,
    S_SCAT_FLUSH = 5'b01000,
    S_DRAIN      = 5'b10000
  } scat_state_e;

  // Stage-2 local synchronous reset.
  (* CLOCK_BUFFER_TYPE = "NONE", equivalent_register_removal = "no",
     shreg_extract = "no", keep = "true" *)
  logic local_rst_n_q;
  logic        rst_released_q;
  scat_state_e state_q;

  // Layer dimensions (batch_m latched only on GATE/DRAIN_RES, not RUN_EXP_CHUNK).
  (* direct_reset = "no", extract_reset = "no" *)
  logic [5:0]  cfg_rows_m1_q;
  logic [8:0]  cfg_beats_m1_q;

  // 64-bit row initialization bitmap (zero-clear overhead: substitute 0 on first touch).
  logic [63:0] row_init_mask_q;

  // 64 x 38b single-write distributed LUTRAM chunk table (returns 1.0 BRAM36): {row, wgt}.
  (* ram_style = "distributed" *)
  logic [37:0] chunk_tbl_mem [0:63];
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [5:0]  chunk_rd_addr_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [37:0] chunk_s1_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [37:0] chunk_s2_q;
  logic [1:0]  chunk_pre_cnt_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [5:0]  cur_scat_row_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [31:0] cur_scat_wgt_q;

  // 16 x 133b single-write distributed LUTRAM drain decoupling FIFO (direct async read).
  (* ram_style = "distributed" *)
  logic [132:0] dr_fifo_mem [0:15];

  // Scatter-Add counters and pipeline control (5b inflight: max 16 beats across 15c + wr).
  (* direct_reset = "no", extract_reset = "no" *)
  logic [5:0]  scat_rows_m1_q;
  logic [5:0]  scat_row_idx_q;
  logic [8:0]  scat_beat_q;
  logic [4:0]  scat_inflight_q;
  logic        scat_chunk_done_q;
  logic        drain_done_q;
  logic        scat_err_q;

  // Drain reader counters, credits, and FIFO pointers.
  logic [5:0]  dr_row_q;
  logic [8:0]  dr_beat_q;
  logic        dr_rd_done_q;
  logic [3:0]  dr_inflight_q;
  logic [4:0]  dr_credit_q;
  logic [3:0]  dr_wr_ptr_q;
  logic [3:0]  dr_rd_ptr_q;
  logic [4:0]  dr_cnt_q;

  // Registered URAM & MAC bank outputs (100% pure FFs -> zero wrapper glue LUTs).
  logic         uram_wr_en_q;
  (* direct_reset = "no", extract_reset = "no" *)
  logic [14:0]  uram_wr_addr_q;
  (* direct_reset = "no", extract_reset = "no" *)
  logic [127:0] uram_wr_data_q;
  logic         uram_rd_en_q;
  (* direct_reset = "no", extract_reset = "no" *)
  logic [14:0]  uram_rd_addr_q;

  logic         mul_valid_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [127:0] mul_exp_vec_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [31:0]  mul_wgt_fp32_q;

  // 3-cycle delay aligning u_mul (2c) to u_scat_uram (5c) (pure FFs -> 0 SRL LUTs).
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [127:0] wgt_dly0_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [127:0] wgt_dly1_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [127:0] wgt_dly2_q;

  logic         add_valid_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [127:0] add_acc_old_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [127:0] add_wgt_in_q;

  // 2-stage 64:1 row_init_mask lookup (8x 8:1 -> 1x 8:1 = 0 MUXF8, zero extra latency):
  //   init_oct_q/init_hi_q (stage 0) -> rmw_init_pipe_q[4] / dr_init_pipe_q[4] (stage 1..5 = 6c).
  //   rmw_addr_pipe_q[14] aligns with i_add_valid_q (6c + 1c add_in FF + 8c add_p8 = 15c).
  //   dr_last_pipe_q[5]   aligns with drain URAM return (6c).
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [7:0]  init_oct_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [2:0]  init_hi_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [4:0]  rmw_init_pipe_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [4:0]  dr_init_pipe_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [5:0]  dr_last_pipe_q;
  (* direct_reset = "no", extract_reset = "no", srl_style = "srl_reg" *)
  logic [14:0] rmw_addr_srl_q [0:13];
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [14:0] rmw_addr_out_q;

  // Registered AXIS drain output slice and 1-deep token pass-through slice.
  logic         dr_out_valid_q;
  (* direct_reset = "no", extract_reset = "no" *)
  logic [127:0] dr_out_data_q;
  (* direct_reset = "no", extract_reset = "no" *)
  logic [3:0]   dr_out_user_q;
  (* direct_reset = "no", extract_reset = "no" *)
  logic         dr_out_last_q;

  logic         tok_out_valid_q;
  (* direct_reset = "no", extract_reset = "no" *)
  logic [127:0] tok_out_data_q;
  (* direct_reset = "no", extract_reset = "no" *)
  logic [3:0]   tok_out_user_q;
  (* direct_reset = "no", extract_reset = "no" *)
  logic         tok_out_last_q;

  // Combinational wires.
  logic         cfg_soft_clr;
  logic         cfg_is_moe;
  logic [1:0]   cfg_moe_cmd;
  logic [7:0]   cfg_in_batch_m;
  logic [5:0]   cfg_in_rows_m1;
  logic [9:0]   cfg_in_k_beats;
  logic [8:0]   cfg_in_beats_m1;
  logic         exp_fire;
  logic [5:0]   scat_phys_row;
  logic [31:0]  scat_row_wgt;
  logic [5:0]   init_sel_row;
  logic         dr_issue;
  logic         dr_fifo_wr_en;
  logic [132:0] dr_fifo_wr_word;
  logic         dr_fifo_pop;
  logic [132:0] dr_fifo_rd_word;
  logic         tok_in_fire;

  // Stage-2 local synchronous reset FF.
  // rtl-quality: allow sequential-block-without-reset -- Stage-2 synchronous reset register
  always_ff @(posedge i_clk) begin
    local_rst_n_q <= i_rst_n;
  end

  // Config decode.
  assign cfg_soft_clr    = i_cfg_valid && i_cfg_word[19];
  assign cfg_is_moe      = i_cfg_valid && (!cfg_soft_clr) &&
      (i_cfg_word[4:0] == airtllm_pkg::OP_MOE_LAYER);
  assign cfg_moe_cmd     = i_cfg_word[23:22];
  assign cfg_in_batch_m  = (i_cfg_word[37:30] == 8'd0) ? 8'd1 : i_cfg_word[37:30];
  assign cfg_in_rows_m1  = (cfg_in_batch_m > 8'd64) ? 6'd63 : 6'(cfg_in_batch_m - 8'd1);
  assign cfg_in_k_beats  = i_cfg_word[49:40];
  assign cfg_in_beats_m1 = (cfg_in_k_beats == 10'd0) ? 9'd15 : 9'(cfg_in_k_beats - 10'd1);

  // Expert stream and pre-fetched chunk table registers (pure FFs from DOA_REG=1 BRAM).
  assign s_axis_exp_tready = rst_released_q && (state_q == S_SCAT_RMW);
  assign exp_fire          = s_axis_exp_tvalid && s_axis_exp_tready;
  assign scat_phys_row     = cur_scat_row_q;
  assign scat_row_wgt      = cur_scat_wgt_q;
  assign init_sel_row      = (state_q == S_DRAIN) ? dr_row_q : scat_phys_row;

  // Drain reader & DOA_REG=1 BRAM FIFO handshakes.
  assign dr_issue        = (state_q == S_DRAIN) && (!dr_rd_done_q) && (dr_credit_q != 5'd0);
  assign dr_fifo_wr_en   = (state_q == S_DRAIN) && i_uram_rd_valid_q;
  assign dr_fifo_wr_word = {
      dr_last_pipe_q[5],
      airtllm_pkg::TUSER_RES_FP32,
      (dr_init_pipe_q[4] ? i_uram_rd_data_q : 128'd0)
  };
  assign dr_fifo_rd_word = dr_fifo_mem[dr_rd_ptr_q];
  assign dr_fifo_pop     = (dr_cnt_q != 5'd0) && ((!dr_out_valid_q) || m_axis_res_drain_tready);

  // 1-deep token pass-through slice handshake.
  assign s_axis_tok_in_tready = rst_released_q && ((!tok_out_valid_q) || m_axis_tok_out_tready);
  assign tok_in_fire          = s_axis_tok_in_tvalid && s_axis_tok_in_tready;

  // Control FSM, bitmap, counters, credits, and valid registers (Stage-2 local reset).
  always_ff @(posedge i_clk) begin
    if (!local_rst_n_q) begin
      rst_released_q    <= 1'b0;
      state_q           <= S_IDLE;
      cfg_beats_m1_q    <= 9'd15;
      row_init_mask_q   <= 64'd0;
      scat_row_idx_q    <= 6'd0;
      chunk_pre_cnt_q   <= 2'd0;
      scat_beat_q       <= 9'd0;
      scat_inflight_q   <= 5'd0;
      scat_chunk_done_q <= 1'b0;
      drain_done_q      <= 1'b0;
      scat_err_q        <= 1'b0;
      dr_row_q          <= 6'd0;
      dr_beat_q         <= 9'd0;
      dr_rd_done_q      <= 1'b0;
      dr_inflight_q     <= 4'd0;
      dr_credit_q       <= DR_FIFO_DEPTH_U5;
      dr_wr_ptr_q       <= 4'd0;
      dr_rd_ptr_q       <= 4'd0;
      dr_cnt_q          <= 5'd0;
      uram_wr_en_q      <= 1'b0;
      uram_rd_en_q      <= 1'b0;
      mul_valid_q       <= 1'b0;
      add_valid_q       <= 1'b0;
      dr_out_valid_q    <= 1'b0;
      tok_out_valid_q   <= 1'b0;
    end else if (cfg_soft_clr) begin
      rst_released_q    <= 1'b0;
      state_q           <= S_IDLE;
      cfg_beats_m1_q    <= 9'd15;
      row_init_mask_q   <= 64'd0;
      scat_row_idx_q    <= 6'd0;
      chunk_pre_cnt_q   <= 2'd0;
      scat_beat_q       <= 9'd0;
      scat_inflight_q   <= 5'd0;
      scat_chunk_done_q <= 1'b0;
      drain_done_q      <= 1'b0;
      scat_err_q        <= 1'b0;
      dr_row_q          <= 6'd0;
      dr_beat_q         <= 9'd0;
      dr_rd_done_q      <= 1'b0;
      dr_inflight_q     <= 4'd0;
      dr_credit_q       <= DR_FIFO_DEPTH_U5;
      dr_wr_ptr_q       <= 4'd0;
      dr_rd_ptr_q       <= 4'd0;
      dr_cnt_q          <= 5'd0;
      uram_wr_en_q      <= 1'b0;
      uram_rd_en_q      <= 1'b0;
      mul_valid_q       <= 1'b0;
      add_valid_q       <= 1'b0;
      dr_out_valid_q    <= 1'b0;
      tok_out_valid_q   <= 1'b0;
    end else begin
      rst_released_q    <= 1'b1;
      scat_chunk_done_q <= 1'b0;
      drain_done_q      <= 1'b0;
      uram_rd_en_q      <= exp_fire || dr_issue;
      mul_valid_q       <= exp_fire;
      add_valid_q       <= i_uram_rd_valid_q && (state_q != S_DRAIN);
      uram_wr_en_q      <= i_add_valid_q;

      // Latch dim_k on any MoE cmd with k != 0.
      if (cfg_is_moe && (cfg_in_k_beats != 10'd0)) begin
        cfg_beats_m1_q <= cfg_in_beats_m1;
      end

      if (i_layer_clear) begin
        row_init_mask_q <= 64'd0;
        scat_err_q      <= 1'b0;
      end else if (exp_fire && (scat_beat_q == cfg_beats_m1_q)) begin
        row_init_mask_q[scat_phys_row] <= 1'b1;
      end

      // Scatter RMW inflight tracking (from exp_fire until URAM write commits).
      case ({exp_fire, uram_wr_en_q})
        2'b10:   scat_inflight_q <= scat_inflight_q + 5'd1;
        2'b01:   scat_inflight_q <= scat_inflight_q - 5'd1;
        default: scat_inflight_q <= scat_inflight_q;
      endcase

      // Drain inflight, FIFO pointers, count, and credits.
      case ({dr_issue, dr_fifo_wr_en})
        2'b10:   dr_inflight_q <= dr_inflight_q + 4'd1;
        2'b01:   dr_inflight_q <= dr_inflight_q - 4'd1;
        default: dr_inflight_q <= dr_inflight_q;
      endcase

      if (dr_fifo_wr_en) begin
        dr_wr_ptr_q <= dr_wr_ptr_q + 4'd1;
      end
      if (dr_fifo_pop) begin
        dr_rd_ptr_q <= dr_rd_ptr_q + 4'd1;
      end
      case ({dr_fifo_wr_en, dr_fifo_pop})
        2'b10:   dr_cnt_q <= dr_cnt_q + 5'd1;
        2'b01:   dr_cnt_q <= dr_cnt_q - 5'd1;
        default: dr_cnt_q <= dr_cnt_q;
      endcase
      case ({dr_issue, dr_fifo_pop})
        2'b10:   dr_credit_q <= dr_credit_q - 5'd1;
        2'b01:   dr_credit_q <= dr_credit_q + 5'd1;
        default: dr_credit_q <= dr_credit_q;
      endcase

      // Registered AXIS drain output valid.
      if (dr_fifo_pop) begin
        dr_out_valid_q <= 1'b1;
      end else if (m_axis_res_drain_tready) begin
        dr_out_valid_q <= 1'b0;
      end

      // 1-deep token pass-through valid.
      if (tok_in_fire) begin
        tok_out_valid_q <= 1'b1;
      end else if (m_axis_tok_out_tready) begin
        tok_out_valid_q <= 1'b0;
      end

      // 5-state one-hot FSM.
      case (state_q)
        S_IDLE: begin
          if (i_scat_start) begin
            scat_row_idx_q  <= 6'd0;
            scat_beat_q     <= 9'd0;
            chunk_pre_cnt_q <= 2'd0;
            state_q         <= (i_scat_rows == 7'd0) ? S_SCAT_FLUSH : S_SCAT_PRE;
          end else if (i_drain_start) begin
            dr_row_q     <= 6'd0;
            dr_beat_q    <= 9'd0;
            dr_rd_done_q <= 1'b0;
            state_q      <= S_DRAIN;
          end
        end

        S_SCAT_PRE: begin
          if (chunk_pre_cnt_q == 2'd2) begin
            chunk_pre_cnt_q <= 2'd0;
            state_q         <= S_SCAT_RMW;
          end else begin
            chunk_pre_cnt_q <= chunk_pre_cnt_q + 2'd1;
          end
        end

        S_SCAT_RMW: begin
          if (exp_fire) begin
            if (scat_beat_q == cfg_beats_m1_q) begin
              scat_beat_q <= 9'd0;
              if (scat_row_idx_q == scat_rows_m1_q) begin
                scat_row_idx_q <= 6'd0;
                state_q        <= S_SCAT_FLUSH;
              end else begin
                scat_row_idx_q <= scat_row_idx_q + 6'd1;
              end
            end else begin
              scat_beat_q <= scat_beat_q + 9'd1;
            end
          end
        end

        S_SCAT_FLUSH: begin
          if ((scat_inflight_q == 5'd0) && (!uram_wr_en_q)) begin
            scat_chunk_done_q <= 1'b1;
            state_q           <= S_IDLE;
          end
        end

        S_DRAIN: begin
          if (dr_issue) begin
            if (dr_beat_q == cfg_beats_m1_q) begin
              dr_beat_q <= 9'd0;
              if (dr_row_q == cfg_rows_m1_q) begin
                dr_row_q     <= 6'd0;
                dr_rd_done_q <= 1'b1;
              end else begin
                dr_row_q <= dr_row_q + 6'd1;
              end
            end else begin
              dr_beat_q <= dr_beat_q + 9'd1;
            end
          end

          if (dr_rd_done_q && (dr_inflight_q == 4'd0) && (dr_cnt_q == 5'd0) &&
              (!dr_out_valid_q)) begin
            drain_done_q <= 1'b1;
            state_q      <= S_IDLE;
          end
        end

        default: begin
          state_q <= S_IDLE;
        end
      endcase
    end
  end

  // Isolated single-write-port 64 x 38b distributed LUTRAM chunk table.
  // rtl-quality: allow sequential-block-without-reset -- distributed LUTRAM chunk table
  always_ff @(posedge i_clk) begin
    if (i_chunk_wr_en) begin
      chunk_tbl_mem[i_chunk_wr_idx] <= {i_chunk_wr_row, i_chunk_wr_wgt};
    end
    chunk_s1_q <= chunk_tbl_mem[chunk_rd_addr_q];
    chunk_s2_q <= chunk_s1_q;
  end

  // Isolated single-write-port 16 x 133b distributed LUTRAM drain decoupling FIFO.
  // rtl-quality: allow sequential-block-without-reset -- distributed LUTRAM drain output FIFO
  always_ff @(posedge i_clk) begin
    if (dr_fifo_wr_en) begin
      dr_fifo_mem[dr_wr_ptr_q] <= dr_fifo_wr_word;
    end
  end

  // Reset-free datapath, pipeline sidebands, and strictly registered MAC/URAM operand FFs.
  // rtl-quality: allow sequential-block-without-reset -- reset-free MoE scatter-add datapath FFs
  always_ff @(posedge i_clk) begin
    // Static batch_m and per-chunk row count (overwritten before S_SCAT_RMW / S_DRAIN).
    if (cfg_is_moe && ((cfg_moe_cmd == 2'd0) || (cfg_moe_cmd == 2'd2))) begin
      cfg_rows_m1_q <= cfg_in_rows_m1;
    end
    if ((state_q == S_IDLE) && i_scat_start && (!cfg_soft_clr)) begin
      scat_rows_m1_q <= (i_scat_rows == 7'd0) ? 6'd0 : 6'(i_scat_rows - 7'd1);
    end

    // Pre-fetch chunk_tbl_mem row 0 in S_SCAT_PRE, then pre-fetch row r+1 while row r streams.
    if ((state_q == S_IDLE) && i_scat_start) begin
      chunk_rd_addr_q <= 6'd0;
    end else if (state_q == S_SCAT_PRE) begin
      if (chunk_pre_cnt_q == 2'd1) begin
        chunk_rd_addr_q <= 6'd1;
      end else if (chunk_pre_cnt_q == 2'd2) begin
        cur_scat_row_q <= chunk_s2_q[37:32];
        cur_scat_wgt_q <= chunk_s2_q[31:0];
      end
    end else if ((state_q == S_SCAT_RMW) && exp_fire && (scat_beat_q == cfg_beats_m1_q)) begin
      cur_scat_row_q  <= chunk_s2_q[37:32];
      cur_scat_wgt_q  <= chunk_s2_q[31:0];
      chunk_rd_addr_q <= scat_row_idx_q + 6'd2;
    end
    // URAM read address (disjoint: S_SCAT_RMW vs S_DRAIN).
    if (exp_fire) begin
      uram_rd_addr_q <= {scat_phys_row, scat_beat_q};
      mul_exp_vec_q  <= s_axis_exp_tdata;
      mul_wgt_fp32_q <= scat_row_wgt;
    end else if (dr_issue) begin
      uram_rd_addr_q <= {dr_row_q, dr_beat_q};
    end

    // 3-cycle delay aligning u_mul (2c) to u_scat_uram (5c).
    wgt_dly0_q <= i_wgt_vec_q;
    wgt_dly1_q <= wgt_dly0_q;
    wgt_dly2_q <= wgt_dly1_q;

    // 2-stage 64:1 row_init_mask lookup (8x 8:1 -> 1x 8:1, 0 MUXF8) + address & last pipes.
    for (int oct = 0; oct < 8; oct = oct + 1) begin
      init_oct_q[oct] <= row_init_mask_q[{oct[2:0], init_sel_row[2:0]}];
    end
    init_hi_q       <= init_sel_row[5:3];
    rmw_init_pipe_q <= {rmw_init_pipe_q[3:0], init_oct_q[init_hi_q]};
    dr_init_pipe_q  <= {dr_init_pipe_q[3:0], init_oct_q[init_hi_q]};
    dr_last_pipe_q  <= {dr_last_pipe_q[4:0], (dr_beat_q == cfg_beats_m1_q)};

    rmw_addr_srl_q[0] <= {scat_phys_row, scat_beat_q};
    for (int st = 1; st < 14; st = st + 1) begin
      rmw_addr_srl_q[st] <= rmw_addr_srl_q[st - 1];
    end
    rmw_addr_out_q <= rmw_addr_srl_q[13];

    // Registered adder operand FFs (zero comb mux on u_scat_ops.u_add_a..d).
    if (i_uram_rd_valid_q && (state_q != S_DRAIN)) begin
      add_acc_old_q <= rmw_init_pipe_q[4] ? i_uram_rd_data_q : 128'd0;
      add_wgt_in_q  <= wgt_dly2_q;
    end

    // Registered URAM write address & data.
    if (i_add_valid_q) begin
      uram_wr_addr_q <= rmw_addr_out_q;
      uram_wr_data_q <= i_acc_new_q;
    end

    // Registered AXIS drain output payload slice.
    if (dr_fifo_pop) begin
      dr_out_data_q <= dr_fifo_rd_word[127:0];
      dr_out_user_q <= dr_fifo_rd_word[131:128];
      dr_out_last_q <= dr_fifo_rd_word[132];
    end

    // 1-deep token pass-through payload registers.
    if (tok_in_fire) begin
      tok_out_data_q <= s_axis_tok_in_tdata;
      tok_out_user_q <= s_axis_tok_in_tuser;
      tok_out_last_q <= s_axis_tok_in_tlast;
    end
  end

  // Pure registered outputs.
  assign o_scat_chunk_done_q     = scat_chunk_done_q;
  assign o_drain_done_q          = drain_done_q;
  assign o_scat_err_q            = scat_err_q;
  assign m_axis_tok_out_tvalid   = tok_out_valid_q;
  assign m_axis_tok_out_tdata    = tok_out_data_q;
  assign m_axis_tok_out_tuser    = tok_out_user_q;
  assign m_axis_tok_out_tlast    = tok_out_last_q;
  assign m_axis_res_drain_tvalid = dr_out_valid_q;
  assign m_axis_res_drain_tdata  = dr_out_data_q;
  assign m_axis_res_drain_tuser  = dr_out_user_q;
  assign m_axis_res_drain_tlast  = dr_out_last_q;

  assign o_uram_wr_en_q          = uram_wr_en_q;
  assign o_uram_wr_addr_q        = uram_wr_addr_q;
  assign o_uram_wr_data_q        = uram_wr_data_q;
  assign o_uram_rd_en_q          = uram_rd_en_q;
  assign o_uram_rd_addr_q        = uram_rd_addr_q;

  assign o_mul_valid_q           = mul_valid_q;
  assign o_exp_vec_q             = mul_exp_vec_q;
  assign o_wgt_fp32_q            = mul_wgt_fp32_q;
  assign o_add_valid_q           = add_valid_q;
  assign o_acc_old_q             = add_acc_old_q;
  assign o_wgt_in_q              = add_wgt_in_q;
endmodule
