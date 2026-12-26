// Orthogonal 6-state one_hot Tile GEMM scheduler with 3:1 entry arbiter and t0+13 token drive.
// RTL_STRUCTURE: behavioral
// RTL_CHILD_INSTANCE_SITES: 0
module airtllm_tile_gemm_sched (
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic        i_clk,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic        i_rst_n,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic        i_sw_soft_rst,
  // Client 0: Top-level Tile command from u_tile_cmd_fsm (4-beat 96b)
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic        i_tile_cmd_valid,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic        o_tile_cmd_ready,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic [95:0] i_tile_cmd_word,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic        o_tile_cmd_done,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic        o_tile_cmd_err,
  // Client 1: FA-2 Q/K/V sub-GEMM request from u_fa2_pipe (4-beat 96b)
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic        i_fa2_sub_valid,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic        o_fa2_sub_ready,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic [95:0] i_fa2_sub_word,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic        o_fa2_sub_done,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic        o_fa2_sub_err,
  // Client 2: Fused-MLP / ShortConv sub-GEMM request from u_fused_mlp (4-beat 96b)
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic        i_fu_sub_valid,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic        o_fu_sub_ready,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic [95:0] i_fu_sub_word,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic        o_fu_sub_done,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic        o_fu_sub_err,
  // Beat-0 registered 64b control token to u_wbuf_replay
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic        o_wbuf_ctrl_valid,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [63:0] o_wbuf_ctrl_word,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic        i_wbuf_slot_ready,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic        i_wbuf_err,
  // Beat-0 registered 64b control token to u_act_ram
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic        o_act_ctrl_valid,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [63:0] o_act_ctrl_word,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic [7:0]  i_act_rows_loaded,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic        i_act_err,
  // Beat-0 registered 64b control token to u_post_fuse
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic        o_pf_ctrl_valid,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [63:0] o_pf_ctrl_word,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic        i_pf_drain_idle,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic        i_pf_deq_drain_busy,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic        i_pf_err,
  // Weight prefetch 96b memory read request to u_tile_mem_mux
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic        o_wbuf_mem_req_valid,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic        i_wbuf_mem_req_ready,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [95:0] o_wbuf_mem_req_pkt,
  // Perf telemetry strobes to u_tile_cmd_fsm
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic        o_perf_dsp_active,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic        o_perf_dma_stall,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic        o_perf_pf_stall
);
  localparam bit [1:0]  REQ_TILE          = 2'd0;
  localparam bit [1:0]  REQ_FA2           = 2'd1;
  localparam bit [1:0]  REQ_FU            = 2'd2;
  localparam bit [5:0]  DRAIN_MIN_CYCLES  = 6'd36;
  localparam bit [3:0]  K_BEAT_LAST       = 4'd15;
  localparam bit [2:0]  K_GRP_LAST        = 3'd7;
  localparam bit [7:0]  MAX_CHUNK_ROWS    = 8'd6;
  localparam bit [2:0]  BAND_1_MASK       = 3'b001;
  localparam bit [2:0]  BAND_2_MASK       = 3'b011;
  localparam bit [2:0]  BAND_3_MASK       = 3'b111;

  typedef enum logic [5:0] {
    S_IDLE     = 6'b000001,
    S_GEOM_PRE = 6'b000010,
    S_K_LOOP   = 6'b000100,
    S_DRAIN    = 6'b001000,
    S_DONE     = 6'b010000,
    S_ERR      = 6'b100000
  } gemm_sched_state_e;

  // Stage-2 local synchronous reset leaf for control registers only.
  (* CLOCK_BUFFER_TYPE = "NONE", equivalent_register_removal = "no", shreg_extract = "no",
     keep = "true" *)
  logic local_rst_n_q;

  (* fsm_encoding = "one_hot" *)
  gemm_sched_state_e state_q;
  gemm_sched_state_e state_d;

  // Control registers (Stage-2 local reset + synchronous software soft reset).
  logic        rst_released_q;
  logic        emit_sub_sw_rst_q;
  logic        rx_locked_q;
  logic [1:0]  rx_owner_q;
  logic [1:0]  rx_beat_cnt_q;
  logic [1:0]  pre_step_q;
  logic [4:0]  wbuf_rd_slot_q;
  logic        slot_turn_pause_q;
  logic        pf_deq_drain_busy_q;
  logic        short_k_guard_q;
  logic [1:0]  short_k_wait_cnt_q;
  logic [5:0]  drain_cnt_q;
  logic        mem_req_active_q;
  logic        mem_req_pf_pend_q;
  logic        mem_req_out_valid_q;
  logic [9:0]  pf_cached_slots_q;

  // Registered control token valids and status/telemetry outputs.
  logic        wbuf_ctrl_valid_q;
  logic        act_ctrl_valid_q;
  logic        pf_ctrl_valid_q;
  logic        tile_done_q;
  logic        tile_err_q;
  logic        fa2_done_q;
  logic        fa2_err_q;
  logic        fu_done_q;
  logic        fu_err_q;
  logic        perf_dsp_active_q;
  logic        perf_dma_stall_q;
  logic        perf_pf_stall_q;

  // Reset-free latched 4-beat command parameters and geometry registers.
  logic [4:0]  cmd_opcode_q;
  logic [1:0]  cmd_wgt_fmt_q;
  logic        cmd_pf_hint_q;
  logic        cmd_clear_act_q;
  logic        cmd_sw_rst_q;
  logic [15:0] cmd_dim_k_q;
  logic [15:0] cmd_dim_n_q;
  logic [7:0]  cmd_batch_m_q;
  logic [31:0] cmd_wgt_base_beat_q;
  logic [15:0] cmd_n_blk_base_q;
  logic [31:0] cmd_tscale_fp32_q;
  logic [31:0] cmd_pf_base_beat_q;
  logic [17:0] cmd_vocab_base_q;
  logic [17:0] cmd_vocab_valid_q;
  logic [15:0] cmd_pf_kblks_q;
  logic [1:0]  cmd_drain_mode_q;
  logic        cmd_use_scratch_q;
  logic        cmd_rmw_acc_q;
  logic        cmd_row_drain_en_q;
  logic        cmd_res_moe_gate_q;
  logic        cmd_row_drain_now_q;

  logic        geom_w8_mode_q;
  logic [9:0]  geom_total_k_blks_q;
  logic [9:0]  geom_total_k_m1_q;
  logic [12:0] geom_total_n_blks_q;
  logic [12:0] geom_total_n_m1_q;
  logic [11:0] geom_dim_k_div16_q;
  logic [15:0] geom_beats_per_nblk_q;
  logic [15:0] geom_nb0_beats_q;
  logic        geom_skip_nb0_q;
  logic [9:0]  geom_pf_quota_q;
  logic        geom_pf_hint_q;
  logic [15:0] geom_pf_req_beats_q;
  logic [5:0]  cur_row_base_q;
  logic [7:0]  rem_rows_q;
  logic [7:0]  chunk_rows_q;
  logic [7:0]  chunk_end_row_q;
  logic [2:0]  chunk_band_en_q;
  logic        chunk_is_first_q;
  logic        chunk_is_last_q;

  // Reset-free systolic loop counters and weight prefetch request registers.
  logic [12:0] n_blk_q;
  logic [15:0] pf_n_blk_abs_q;
  logic [9:0]  k_blk_q;
  logic [2:0]  k_grp_q;
  logic        subcol_pass_q;
  logic        k_half_q;
  logic [12:0] mem_req_nb_q;
  logic [31:0] mem_req_beat_q;
  logic [15:0] mem_req_id_q;
  logic [95:0] mem_req_out_pkt_q;
  logic [31:0] pf_cached_base_q;
  logic        pf_cached_w8_q;
  logic [9:0]  cur_pf_skip_q;

  // Reset-free 64b control word output payload registers.
  logic [63:0] wbuf_ctrl_word_q;
  logic [63:0] act_ctrl_word_q;
  logic [63:0] pf_ctrl_word_q;

  // Combinational entry arbiter and loop intermediates.
  logic        ctrl_ready_en;
  logic        grant_tile;
  logic        grant_fa2;
  logic        grant_fu;
  logic        rx_fire;
  logic [1:0]  rx_src_id;
  logic [93:0] rx_word;
  logic        rx_last_beat;
  logic        cmd_is_sw_rst;

  logic        calc_w8_mode;
  logic [9:0]  calc_k_blks_raw;
  logic [12:0] calc_n_blks_raw;
  logic [7:0]  calc_chunk_rows;
  logic        calc_chunk_is_last;
  logic [2:0]  calc_band_en;
  logic        calc_geom_invalid;
  logic        calc_pf_hit;
  logic [9:0]  calc_pf_skip;
  logic        calc_skip_nb0;
  logic [9:0]  calc_pf_quota;
  logic [9:0]  beats_in_k;
  logic        beats_calc_w8;
  logic [15:0] beats_calc_out;
  logic [15:0] skip_beats_d;
  logic [15:0] nb0_beats_d;
  logic        start_beat_load;
  logic [31:0] beat_add_a;
  logic [15:0] beat_add_b;
  logic [31:0] beat_add_sum;

  logic [3:0]  cur_k_beat;
  logic        act_ready_for_chunk;
  logic        short_k_stall;
  logic        k_loop_can_fire;
  logic        k_beat_is_last;
  logic        k_grp_is_last;
  logic        k_blk_is_last;
  logic        n_blk_is_last;
  logic        pass_is_last;
  logic        slot_will_pop;
  logic        chunk_k_loop_done;
  logic        drain_ready_done;
  logic        mem_req_can_push;
  logic        mem_req_pf_ready_push;
  logic [15:0] mem_req_beats_sel;
  logic [12:0] act_k_beat_abs;
  logic        sub_err_any;

  assign ctrl_ready_en = rst_released_q && (!i_sw_soft_rst) && (!emit_sub_sw_rst_q);

  // Stage-2 local synchronous reset leaf.
  always_ff @(posedge i_clk) begin
    if (!i_rst_n) begin
      local_rst_n_q <= 1'b0;
    end else begin
      local_rst_n_q <= 1'b1;
    end
  end

  // Unified 3:1 fixed-priority entry arbiter (locks onto sender for all 4 beats).
  always_comb begin
    grant_tile = 1'b0;
    grant_fa2  = 1'b0;
    grant_fu   = 1'b0;
    rx_src_id  = REQ_TILE;
    rx_word    = i_tile_cmd_word[93:0];

    if ((state_q == S_IDLE) && ctrl_ready_en) begin
      if (rx_locked_q) begin
        case (rx_owner_q)
          REQ_TILE: grant_tile = 1'b1;
          REQ_FA2:  grant_fa2  = 1'b1;
          default:  grant_fu   = 1'b1;
        endcase
      end else begin
        if (i_tile_cmd_valid) begin
          grant_tile = 1'b1;
        end else if (i_fa2_sub_valid) begin
          grant_fa2 = 1'b1;
        end else if (i_fu_sub_valid) begin
          grant_fu = 1'b1;
        end
      end
    end

    if (grant_tile) begin
      rx_src_id = REQ_TILE;
      rx_word   = i_tile_cmd_word[93:0];
    end else if (grant_fa2) begin
      rx_src_id = REQ_FA2;
      rx_word   = i_fa2_sub_word[93:0];
    end else if (grant_fu) begin
      rx_src_id = REQ_FU;
      rx_word   = i_fu_sub_word[93:0];
    end
  end

  assign o_tile_cmd_ready = grant_tile;
  assign o_fa2_sub_ready  = grant_fa2;
  assign o_fu_sub_ready   = grant_fu;
  assign rx_fire          = (grant_tile && i_tile_cmd_valid) ||
      (grant_fa2 && i_fa2_sub_valid) || (grant_fu && i_fu_sub_valid);
  assign rx_last_beat     = rx_fire && (rx_beat_cnt_q == 2'd3);
  assign cmd_is_sw_rst    = cmd_sw_rst_q;
  /* verilator lint_off UNUSEDSIGNAL */
  logic [5:0] rx_beat_tag_unused;
  /* verilator lint_on UNUSEDSIGNAL */
  assign rx_beat_tag_unused = {
    i_tile_cmd_word[95:94],
    i_fa2_sub_word[95:94],
    i_fu_sub_word[95:94]
  };

  // Narrow geometry precompute helpers (staged across S_GEOM_PRE steps 0..2, 0 extra cycles).
  assign calc_w8_mode       = (cmd_wgt_fmt_q == airtllm_pkg::WGT_FMT_W_INT8);
  assign calc_k_blks_raw    = {1'b0, cmd_dim_k_q[15:7]} + {9'd0, |cmd_dim_k_q[6:0]};
  assign calc_n_blks_raw    = calc_w8_mode ?
      ({1'b0, cmd_dim_n_q[15:4]} + {12'd0, |cmd_dim_n_q[3:0]}) :
      ({2'd0, cmd_dim_n_q[15:5]} + {12'd0, |cmd_dim_n_q[4:0]});
  assign calc_chunk_rows    = (rem_rows_q > MAX_CHUNK_ROWS) ? MAX_CHUNK_ROWS : rem_rows_q;
  assign calc_chunk_is_last = (rem_rows_q <= MAX_CHUNK_ROWS);
  assign calc_geom_invalid  = (!cmd_row_drain_now_q) &&
      ((calc_k_blks_raw == 10'd0) || (calc_n_blks_raw == 13'd0) || (cmd_batch_m_q == 8'd0));

  always_comb begin
    if (calc_chunk_rows <= 8'd2) begin
      calc_band_en = BAND_1_MASK;
    end else if (calc_chunk_rows <= 8'd4) begin
      calc_band_en = BAND_2_MASK;
    end else begin
      calc_band_en = BAND_3_MASK;
    end
  end

  // Cross-barrier PREFETCH_HINT hit check for chunk 0 and shared beats/address calculators.
  assign calc_pf_hit   = chunk_is_first_q && (pf_cached_slots_q != 10'd0) &&
      (cmd_wgt_base_beat_q == pf_cached_base_q) && (calc_w8_mode == pf_cached_w8_q);
  assign calc_pf_skip  = calc_pf_hit ? pf_cached_slots_q : 10'd0;
  assign calc_skip_nb0 = (calc_pf_skip >= calc_k_blks_raw);
  assign calc_pf_quota = (cmd_pf_kblks_q > 16'd16) ? 10'd16 : cmd_pf_kblks_q[9:0];

  // Single shared (32*k + (w8 ? 1 : 4*k)) calculator across S_GEOM_PRE steps 0, 1, 2.
  always_comb begin
    case (pre_step_q)
      2'd0:    beats_in_k = calc_k_blks_raw;
      2'd1:    beats_in_k = cur_pf_skip_q;
      default: beats_in_k = geom_pf_quota_q;
    endcase
  end
  assign beats_calc_w8  = (pre_step_q == 2'd0) ? calc_w8_mode : geom_w8_mode_q;
  assign beats_calc_out = beats_calc_w8 ?
      ({1'b0, beats_in_k, 5'd0} + 16'd1) :
      ({1'b0, beats_in_k, 5'd0} + {4'd0, beats_in_k, 2'd0});
  assign skip_beats_d   = (cur_pf_skip_q == 10'd0) ? 16'd0 : beats_calc_out;
  assign nb0_beats_d    = geom_skip_nb0_q ? 16'd0 : (geom_beats_per_nblk_q - skip_beats_d);

  // Single shared 32-bit beat-address adder for start beat (step 1) and per-nblk increment.
  assign mem_req_beats_sel = ((mem_req_nb_q == 13'd0) && (cur_pf_skip_q != 10'd0)) ?
      geom_nb0_beats_q : geom_beats_per_nblk_q;
  assign start_beat_load   = (state_q == S_GEOM_PRE) && (pre_step_q == 2'd1);
  assign beat_add_a        = start_beat_load ? cmd_wgt_base_beat_q : mem_req_beat_q;
  assign beat_add_b        = start_beat_load ?
      (geom_skip_nb0_q ? geom_beats_per_nblk_q : skip_beats_d) : mem_req_beats_sel;
  assign beat_add_sum      = beat_add_a + {16'd0, beat_add_b};

  // Systolic loop progress (zero pause for R=1..6; short-K guard ONLY for dim_k <= 256).
  assign cur_k_beat            = {k_grp_q, k_half_q};
  assign act_ready_for_chunk   = cmd_use_scratch_q || (i_act_rows_loaded >= chunk_end_row_q);
  assign short_k_stall         = short_k_guard_q &&
      ((short_k_wait_cnt_q != 2'd0) || pf_deq_drain_busy_q);
  assign k_loop_can_fire       = (state_q == S_K_LOOP) && (!slot_turn_pause_q) &&
      (!short_k_stall) && i_wbuf_slot_ready;
  assign k_beat_is_last        = (cur_k_beat == K_BEAT_LAST);
  assign k_grp_is_last         = (k_grp_q == K_GRP_LAST);
  assign k_blk_is_last         = (k_blk_q == geom_total_k_m1_q);
  assign n_blk_is_last         = (n_blk_q == geom_total_n_m1_q);
  assign pass_is_last          = geom_w8_mode_q || subcol_pass_q;
  assign slot_will_pop         = k_loop_can_fire && k_beat_is_last && pass_is_last;
  assign chunk_k_loop_done     = slot_will_pop && k_blk_is_last && n_blk_is_last;
  assign mem_req_can_push      = (!mem_req_out_valid_q) || i_wbuf_mem_req_ready;
  assign mem_req_pf_ready_push = mem_req_pf_pend_q && mem_req_can_push &&
      (!((state_q == S_GEOM_PRE) && (pre_step_q != 2'd3)));
  assign act_k_beat_abs        = {k_blk_q[8:0], cur_k_beat};
  assign sub_err_any           = i_wbuf_err || i_act_err || i_pf_err;
  assign drain_ready_done      = (drain_cnt_q >= DRAIN_MIN_CYCLES) && i_pf_drain_idle &&
      (!mem_req_active_q) && (!mem_req_pf_pend_q) && (!mem_req_out_valid_q);

  // 6-state one_hot tile_gemm_sched_fsm next-state logic.
  always_comb begin
    state_d = state_q;

    case (state_q)
      S_IDLE: begin
        if (rx_last_beat) begin
          if ((cmd_opcode_q == airtllm_pkg::OP_NOP) || cmd_is_sw_rst) begin
            state_d = S_DONE;
          end else begin
            state_d = S_GEOM_PRE;
          end
        end
      end

      S_GEOM_PRE: begin
        if (sub_err_any) begin
          state_d = S_ERR;
        end else if ((pre_step_q == 2'd0) && calc_geom_invalid) begin
          state_d = S_ERR;
        end else if (pre_step_q == 2'd3) begin
          if (cmd_row_drain_now_q) begin
            state_d = S_DRAIN;
          end else if (act_ready_for_chunk) begin
            state_d = S_K_LOOP;
          end
        end
      end

      S_K_LOOP: begin
        if (sub_err_any) begin
          state_d = S_ERR;
        end else if (chunk_k_loop_done) begin
          state_d = S_DRAIN;
        end
      end

      S_DRAIN: begin
        if (sub_err_any) begin
          state_d = S_ERR;
        end else if (drain_ready_done) begin
          if (chunk_is_last_q) begin
            state_d = S_DONE;
          end else begin
            state_d = S_GEOM_PRE;
          end
        end
      end

      S_DONE: begin
        state_d = S_IDLE;
      end

      S_ERR: begin
        state_d = S_IDLE;
      end

      default: begin
        state_d = S_ERR;
      end
    endcase
  end

  // Control registers (Stage-2 local reset + synchronous software soft reset).
  always_ff @(posedge i_clk) begin
    if (!local_rst_n_q) begin
      state_q             <= S_IDLE;
      rst_released_q      <= 1'b0;
      emit_sub_sw_rst_q   <= 1'b0;
      rx_locked_q         <= 1'b0;
      rx_owner_q          <= REQ_TILE;
      rx_beat_cnt_q       <= 2'd0;
      pre_step_q          <= 2'd0;
      wbuf_rd_slot_q      <= 5'd0;
      slot_turn_pause_q   <= 1'b0;
      pf_deq_drain_busy_q <= 1'b0;
      short_k_guard_q     <= 1'b0;
      short_k_wait_cnt_q  <= 2'd0;
      drain_cnt_q         <= 6'd0;
      mem_req_active_q    <= 1'b0;
      mem_req_pf_pend_q   <= 1'b0;
      mem_req_out_valid_q <= 1'b0;
      pf_cached_slots_q   <= 10'd0;
      wbuf_ctrl_valid_q   <= 1'b0;
      act_ctrl_valid_q    <= 1'b0;
      pf_ctrl_valid_q     <= 1'b0;
      tile_done_q         <= 1'b0;
      tile_err_q          <= 1'b0;
      fa2_done_q          <= 1'b0;
      fa2_err_q           <= 1'b0;
      fu_done_q           <= 1'b0;
      fu_err_q            <= 1'b0;
      perf_dsp_active_q   <= 1'b0;
      perf_dma_stall_q    <= 1'b0;
      perf_pf_stall_q     <= 1'b0;
    end else if (i_sw_soft_rst) begin
      state_q             <= S_IDLE;
      rst_released_q      <= 1'b0;
      emit_sub_sw_rst_q   <= 1'b1;
      rx_locked_q         <= 1'b0;
      rx_owner_q          <= REQ_TILE;
      rx_beat_cnt_q       <= 2'd0;
      pre_step_q          <= 2'd0;
      wbuf_rd_slot_q      <= 5'd0;
      slot_turn_pause_q   <= 1'b0;
      pf_deq_drain_busy_q <= 1'b0;
      short_k_guard_q     <= 1'b0;
      short_k_wait_cnt_q  <= 2'd0;
      drain_cnt_q         <= 6'd0;
      mem_req_active_q    <= 1'b0;
      mem_req_pf_pend_q   <= 1'b0;
      mem_req_out_valid_q <= 1'b0;
      pf_cached_slots_q   <= 10'd0;
      wbuf_ctrl_valid_q   <= 1'b0;
      act_ctrl_valid_q    <= 1'b0;
      pf_ctrl_valid_q     <= 1'b0;
      tile_done_q         <= 1'b0;
      tile_err_q          <= 1'b0;
      fa2_done_q          <= 1'b0;
      fa2_err_q           <= 1'b0;
      fu_done_q           <= 1'b0;
      fu_err_q            <= 1'b0;
      perf_dsp_active_q   <= 1'b0;
      perf_dma_stall_q    <= 1'b0;
      perf_pf_stall_q     <= 1'b0;
    end else begin
      rst_released_q      <= 1'b1;
      pf_deq_drain_busy_q <= i_pf_deq_drain_busy;
      wbuf_ctrl_valid_q <= 1'b0;
      act_ctrl_valid_q  <= 1'b0;
      pf_ctrl_valid_q   <= 1'b0;
      tile_done_q       <= 1'b0;
      tile_err_q        <= 1'b0;
      fa2_done_q        <= 1'b0;
      fa2_err_q         <= 1'b0;
      fu_done_q         <= 1'b0;
      fu_err_q          <= 1'b0;
      perf_dsp_active_q <= 1'b0;
      perf_dma_stall_q  <= 1'b0;
      perf_pf_stall_q   <= 1'b0;

      if (emit_sub_sw_rst_q) begin
        emit_sub_sw_rst_q <= 1'b0;
        wbuf_ctrl_valid_q <= 1'b1;
        act_ctrl_valid_q  <= 1'b1;
        pf_ctrl_valid_q   <= 1'b1;
      end else begin
        state_q <= state_d;

        // 4-beat command capture in S_IDLE.
        if ((state_q == S_IDLE) && rx_fire) begin
          if (rx_beat_cnt_q == 2'd0) begin
            rx_locked_q <= 1'b1;
            rx_owner_q  <= rx_src_id;
          end
          if (rx_beat_cnt_q == 2'd3) begin
            rx_locked_q   <= 1'b0;
            rx_beat_cnt_q <= 2'd0;
            pre_step_q    <= 2'd0;
          end else begin
            rx_beat_cnt_q <= rx_beat_cnt_q + 2'd1;
          end
        end

        // Geometry setup and Cfg Beat-0 / Beat-1 emission in S_GEOM_PRE.
        if (state_q == S_GEOM_PRE) begin
          if (pre_step_q == 2'd0) begin
            if (!calc_geom_invalid) begin
              pre_step_q <= 2'd1;
            end
          end else if (pre_step_q == 2'd1) begin
            if (!cmd_row_drain_now_q) begin
              wbuf_ctrl_valid_q <= 1'b1;
              act_ctrl_valid_q  <= 1'b1;
              if ((!geom_skip_nb0_q) || (geom_total_n_blks_q > 13'd1)) begin
                mem_req_active_q <= 1'b1;
              end else if (geom_pf_hint_q) begin
                mem_req_pf_pend_q <= 1'b1;
              end
              if (chunk_is_first_q) begin
                pf_cached_slots_q <= 10'd0;
              end
            end
            pf_ctrl_valid_q <= 1'b1;
            pre_step_q      <= 2'd2;
          end else if (pre_step_q == 2'd2) begin
            pf_ctrl_valid_q <= 1'b1;
            pre_step_q      <= 2'd3;
          end else if ((pre_step_q == 2'd3) && (cmd_row_drain_now_q || act_ready_for_chunk)) begin
            slot_turn_pause_q  <= 1'b0;
            short_k_guard_q    <= 1'b0;
            short_k_wait_cnt_q <= 2'd0;
            drain_cnt_q        <= 6'd0;
          end
        end

        // Systolic K-loop token emission (short-K guard fires ONLY for dim_k <= 256).
        if (state_q == S_K_LOOP) begin
          if (short_k_stall) begin
            if (slot_turn_pause_q) begin
              slot_turn_pause_q <= 1'b0;
            end
            if (short_k_wait_cnt_q != 2'd0) begin
              short_k_wait_cnt_q <= short_k_wait_cnt_q - 2'd1;
            end
            perf_pf_stall_q <= 1'b1;
          end else if (slot_turn_pause_q) begin
            slot_turn_pause_q <= 1'b0;
            short_k_guard_q   <= 1'b0;
          end else if (i_wbuf_slot_ready) begin
            wbuf_ctrl_valid_q <= 1'b1;
            act_ctrl_valid_q  <= 1'b1;
            pf_ctrl_valid_q   <= 1'b1;
            perf_dsp_active_q <= 1'b1;
            slot_turn_pause_q <= slot_will_pop && (!chunk_k_loop_done);
            short_k_guard_q   <= slot_will_pop && k_blk_is_last && (!n_blk_is_last) &&
                (geom_total_k_blks_q <= 10'd2);
            if (slot_will_pop && k_blk_is_last && (!n_blk_is_last) &&
                (geom_total_k_blks_q <= 10'd2)) begin
              short_k_wait_cnt_q <= 2'd3;
            end
            if (slot_will_pop) begin
              wbuf_rd_slot_q <= wbuf_rd_slot_q + 5'd1;
            end
            if (chunk_k_loop_done) begin
              drain_cnt_q <= 6'd0;
            end
          end else begin
            short_k_guard_q  <= 1'b0;
            perf_dma_stall_q <= 1'b1;
          end
        end

        // Post-Fuse drain and multi-chunk rollover in S_DRAIN.
        if (state_q == S_DRAIN) begin
          if (drain_cnt_q < DRAIN_MIN_CYCLES) begin
            drain_cnt_q <= drain_cnt_q + 6'd1;
          end else if (!i_pf_drain_idle) begin
            perf_pf_stall_q <= 1'b1;
          end
          if (drain_ready_done && (!chunk_is_last_q)) begin
            pre_step_q <= 2'd0;
          end
        end

        // Completion pulse and optional clear_act_rows / sw_soft_rst in S_DONE.
        if (state_q == S_DONE) begin
          if (cmd_is_sw_rst) begin
            wbuf_ctrl_valid_q <= 1'b1;
            act_ctrl_valid_q  <= 1'b1;
            pf_ctrl_valid_q   <= 1'b1;
            wbuf_rd_slot_q    <= 5'd0;
            pf_cached_slots_q <= 10'd0;
          end else if (cmd_clear_act_q) begin
            act_ctrl_valid_q <= 1'b1;
          end
          case (rx_owner_q)
            REQ_TILE: tile_done_q <= 1'b1;
            REQ_FA2:  fa2_done_q  <= 1'b1;
            default:  fu_done_q   <= 1'b1;
          endcase
        end

        // Error reporting pulse in S_ERR.
        if (state_q == S_ERR) begin
          mem_req_active_q  <= 1'b0;
          mem_req_pf_pend_q <= 1'b0;
          case (rx_owner_q)
            REQ_TILE: begin
              tile_done_q <= 1'b1;
              tile_err_q  <= 1'b1;
            end
            REQ_FA2: begin
              fa2_done_q <= 1'b1;
              fa2_err_q  <= 1'b1;
            end
            default: begin
              fu_done_q <= 1'b1;
              fu_err_q  <= 1'b1;
            end
          endcase
        end

        // Background weight prefetch memory read request output stage.
        if (mem_req_active_q && mem_req_can_push) begin
          mem_req_out_valid_q <= 1'b1;
          if (mem_req_nb_q >= geom_total_n_m1_q) begin
            mem_req_active_q <= 1'b0;
            if (geom_pf_hint_q) begin
              mem_req_pf_pend_q <= 1'b1;
            end
          end
        end else if (mem_req_pf_ready_push) begin
          mem_req_out_valid_q <= 1'b1;
          mem_req_pf_pend_q   <= 1'b0;
          pf_cached_slots_q   <= geom_pf_quota_q;
        end else if (mem_req_out_valid_q && i_wbuf_mem_req_ready) begin
          mem_req_out_valid_q <= 1'b0;
        end
      end
    end
  end

  // Reset-free command/geometry metadata, loop counters, and 64b control word payloads.
  // rtl-quality: allow sequential-block-without-reset -- reset-free datapath & sideband metadata
  always_ff @(posedge i_clk) begin
    if (emit_sub_sw_rst_q) begin
      wbuf_ctrl_word_q[9:0] <= {1'b1, 9'd0};
      act_ctrl_word_q[5:0]  <= {1'b1, 5'd0};
      pf_ctrl_word_q[9:0]   <= {1'b1, 5'd0, 1'b1, 2'b00, 1'b1};
    end else begin
      // Capture 4-beat unified 96b command in S_IDLE.
      if ((state_q == S_IDLE) && rx_fire) begin
        case (rx_beat_cnt_q)
          2'd0: begin
            cmd_opcode_q     <= rx_word[4:0];
            cmd_wgt_fmt_q    <= rx_word[6:5];
            cmd_pf_hint_q    <= rx_word[13];
            cmd_clear_act_q  <= rx_word[18];
            cmd_sw_rst_q     <= rx_word[20];
            cmd_dim_k_q      <= rx_word[37:22];
            cmd_dim_n_q      <= rx_word[53:38];
            cmd_batch_m_q    <= rx_word[61:54];
            cur_row_base_q   <= rx_word[91:86];
            rem_rows_q       <= rx_word[61:54];
            chunk_is_first_q <= 1'b1;
          end
          2'd1: begin
            cmd_wgt_base_beat_q <= rx_word[31:0];
            cmd_n_blk_base_q    <= (rx_owner_q == REQ_FU) ? {2'd0, rx_word[93:80]} : 16'd0;
          end
          2'd2: begin
            cmd_tscale_fp32_q <= rx_word[31:0];
          end
          default: begin
            cmd_pf_base_beat_q  <= rx_word[31:0];
            cmd_vocab_base_q    <= rx_word[49:32];
            cmd_vocab_valid_q   <= rx_word[67:50];
            cmd_pf_kblks_q      <= rx_word[83:68];
            cmd_drain_mode_q    <= rx_word[85:84];
            cmd_use_scratch_q   <= rx_word[86];
            cmd_rmw_acc_q       <= rx_word[87];
            cmd_row_drain_en_q  <= rx_word[88];
            cmd_res_moe_gate_q  <= rx_word[89];
            cmd_row_drain_now_q <= rx_word[90];
          end
        endcase
      end

      // Precompute chunk geometry and emit op_start / Cfg Beat-0 / Cfg Beat-1.
      if (state_q == S_GEOM_PRE) begin
        if (pre_step_q == 2'd0) begin
          geom_w8_mode_q        <= calc_w8_mode;
          geom_total_k_blks_q   <= calc_k_blks_raw;
          geom_total_k_m1_q     <= calc_k_blks_raw - 10'd1;
          geom_total_n_blks_q   <= calc_n_blks_raw;
          geom_total_n_m1_q     <= calc_n_blks_raw - 13'd1;
          geom_dim_k_div16_q    <= cmd_dim_k_q[15:4];
          geom_beats_per_nblk_q <= beats_calc_out;
          geom_skip_nb0_q       <= calc_skip_nb0;
          geom_pf_quota_q       <= calc_pf_quota;
          geom_pf_hint_q        <= cmd_pf_hint_q && calc_chunk_is_last &&
              (calc_pf_quota != 10'd0);
          chunk_rows_q          <= calc_chunk_rows;
          chunk_end_row_q       <= {2'd0, cur_row_base_q} + calc_chunk_rows;
          chunk_band_en_q       <= calc_band_en;
          chunk_is_last_q       <= calc_chunk_is_last;
          cur_pf_skip_q         <= calc_pf_skip;
        end else if (pre_step_q == 2'd1) begin
          geom_nb0_beats_q        <= nb0_beats_d;
          mem_req_nb_q            <= geom_skip_nb0_q ? 13'd1 : 13'd0;
          mem_req_beat_q          <= beat_add_sum;
          wbuf_ctrl_word_q[63:54] <= geom_pf_hint_q ? geom_pf_quota_q : 10'd0;
          wbuf_ctrl_word_q[53:17] <= {
            3'd0,
            geom_total_n_blks_q,
            6'd0,
            geom_total_k_blks_q,
            wbuf_rd_slot_q
          };
          wbuf_ctrl_word_q[12:0] <= {
            chunk_band_en_q,
            1'b0,
            geom_pf_hint_q,
            1'b1,
            1'b0,
            1'b0,
            1'b0,
            1'b0,
            geom_w8_mode_q,
            1'b0,
            1'b1
          };
          act_ctrl_word_q[63:28] <= {
            16'd0,
            chunk_rows_q,
            geom_dim_k_div16_q
          };
          act_ctrl_word_q[14:0] <= {
            cur_row_base_q,
            chunk_band_en_q,
            1'b0,
            geom_w8_mode_q,
            cmd_use_scratch_q,
            1'b0,
            1'b0,
            1'b1
          };
          pf_ctrl_word_q <= {
            cmd_tscale_fp32_q,
            cmd_res_moe_gate_q,
            cmd_row_drain_now_q,
            cmd_row_drain_en_q,
            geom_total_n_blks_q[11:0],
            cur_row_base_q,
            chunk_band_en_q,
            cmd_rmw_acc_q,
            cmd_drain_mode_q,
            geom_w8_mode_q,
            1'b0,
            1'b0,
            1'b0,
            1'b1
          };
        end else if (pre_step_q == 2'd2) begin
          geom_pf_req_beats_q <= beats_calc_out;
          pf_ctrl_word_q <= {
            chunk_end_row_q,
            cmd_n_blk_base_q,
            cmd_vocab_valid_q,
            cmd_vocab_base_q,
            1'b0,
            1'b1,
            1'b0,
            1'b1
          };
        end else if ((pre_step_q == 2'd3) && act_ready_for_chunk) begin
          n_blk_q        <= 13'd0;
          pf_n_blk_abs_q <= cmd_n_blk_base_q;
          k_blk_q        <= 10'd0;
          k_grp_q        <= 3'd0;
          subcol_pass_q  <= 1'b0;
          k_half_q       <= 1'b0;
        end
      end

      // Systolic beat token build and unified W8/NVFP4 counter advance.
      if (k_loop_can_fire) begin
        wbuf_ctrl_word_q[53:0] <= {
          3'd0,
          geom_total_n_blks_q,
          6'd0,
          geom_total_k_blks_q,
          wbuf_rd_slot_q,
          cur_k_beat,
          chunk_band_en_q,
          1'b0,
          1'b0,
          (k_blk_q == 10'd0),
          (k_blk_is_last && k_beat_is_last),
          k_half_q,
          (!k_half_q),
          subcol_pass_q,
          geom_w8_mode_q,
          1'b1,
          1'b0
        };
        act_ctrl_word_q <= {
          16'd0,
          chunk_rows_q,
          geom_dim_k_div16_q,
          act_k_beat_abs,
          cur_row_base_q,
          chunk_band_en_q,
          1'b0,
          geom_w8_mode_q,
          cmd_use_scratch_q,
          1'b0,
          1'b1,
          1'b0
        };
        pf_ctrl_word_q[34:0] <= {
          pf_n_blk_abs_q,
          cur_row_base_q,
          chunk_band_en_q,
          1'b0,
          cmd_rmw_acc_q,
          cmd_drain_mode_q,
          (k_blk_is_last && k_beat_is_last),
          k_half_q,
          subcol_pass_q,
          geom_w8_mode_q,
          1'b1,
          1'b0
        };

        if (!k_half_q) begin
          k_half_q <= 1'b1;
        end else begin
          k_half_q <= 1'b0;
          if ((!geom_w8_mode_q) && (!subcol_pass_q)) begin
            subcol_pass_q <= 1'b1;
          end else begin
            subcol_pass_q <= 1'b0;
            if (!k_grp_is_last) begin
              k_grp_q <= k_grp_q + 3'd1;
            end else begin
              k_grp_q <= 3'd0;
              if (!k_blk_is_last) begin
                k_blk_q <= k_blk_q + 10'd1;
              end else begin
                k_blk_q <= 10'd0;
                if (!n_blk_is_last) begin
                  n_blk_q        <= n_blk_q + 13'd1;
                  pf_n_blk_abs_q <= pf_n_blk_abs_q + 16'd1;
                end
              end
            end
          end
        end
      end

      // Advance multi-chunk row_base when draining a non-last row chunk.
      if ((state_q == S_DRAIN) && drain_ready_done && (!chunk_is_last_q)) begin
        cur_row_base_q   <= cur_row_base_q + 6'd6;
        rem_rows_q       <= rem_rows_q - MAX_CHUNK_ROWS;
        chunk_is_first_q <= 1'b0;
      end

      // Soft reset or clear_act_rows token payload in S_DONE (don't-care upper bits untouched).
      if (state_q == S_DONE) begin
        if (cmd_is_sw_rst) begin
          wbuf_ctrl_word_q[9:0] <= {1'b1, 9'd0};
          act_ctrl_word_q[5:0]  <= {1'b1, 5'd0};
          pf_ctrl_word_q[9:0]   <= {1'b1, 5'd0, 1'b1, 2'b00, 1'b1};
        end else if (cmd_clear_act_q) begin
          act_ctrl_word_q[5:0] <= {3'd0, 1'b1, 2'b00};
        end
      end

      // Background weight prefetch memory read request packet generation.
      if (mem_req_active_q && mem_req_can_push) begin
        mem_req_out_pkt_q <= {
          16'd0,
          mem_req_id_q,
          1'b0,
          1'b0,
          airtllm_pkg::HUB_AUX_EMB,
          airtllm_pkg::PS_MODE_A_CH2,
          airtllm_pkg::MEM_TAG_WBUF,
          mem_req_beats_sel,
          {2'd0, mem_req_beat_q, 6'd0}
        };
        mem_req_id_q   <= mem_req_id_q + 16'd1;
        mem_req_nb_q   <= mem_req_nb_q + 13'd1;
        mem_req_beat_q <= beat_add_sum;
      end else if (mem_req_pf_ready_push) begin
        mem_req_out_pkt_q <= {
          16'd0,
          mem_req_id_q,
          1'b0,
          1'b0,
          airtllm_pkg::HUB_AUX_EMB,
          airtllm_pkg::PS_MODE_A_CH2,
          airtllm_pkg::MEM_TAG_WBUF,
          geom_pf_req_beats_q,
          {2'd0, cmd_pf_base_beat_q, 6'd0}
        };
        mem_req_id_q     <= mem_req_id_q + 16'd1;
        pf_cached_base_q <= cmd_pf_base_beat_q;
        pf_cached_w8_q   <= geom_w8_mode_q;
      end
    end
  end

  // Registered outputs.
  assign o_tile_cmd_done      = tile_done_q;
  assign o_tile_cmd_err       = tile_err_q;
  assign o_fa2_sub_done       = fa2_done_q;
  assign o_fa2_sub_err        = fa2_err_q;
  assign o_fu_sub_done        = fu_done_q;
  assign o_fu_sub_err         = fu_err_q;

  assign o_wbuf_ctrl_valid    = wbuf_ctrl_valid_q;
  assign o_wbuf_ctrl_word     = wbuf_ctrl_word_q;
  assign o_act_ctrl_valid     = act_ctrl_valid_q;
  assign o_act_ctrl_word      = act_ctrl_word_q;
  assign o_pf_ctrl_valid      = pf_ctrl_valid_q;
  assign o_pf_ctrl_word       = pf_ctrl_word_q;

  assign o_wbuf_mem_req_valid = mem_req_out_valid_q;
  assign o_wbuf_mem_req_pkt   = mem_req_out_pkt_q;

  assign o_perf_dsp_active    = perf_dsp_active_q;
  assign o_perf_dma_stall     = perf_dma_stall_q;
  assign o_perf_pf_stall      = perf_pf_stall_q;
endmodule
