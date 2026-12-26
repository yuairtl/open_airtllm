// Orthogonal 7-state one_hot Tile command FSM (4-beat cmd, 3-beat evt, BVALID barrier, 0 512b).
// RTL_STRUCTURE: behavioral
// RTL_CHILD_INSTANCE_SITES: 0
module airtllm_tile_cmd_fsm (
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic         i_clk,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic         i_rst_n,
  // 4-beat 128b command stream in
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         s_axis_cmd_tvalid,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         s_axis_cmd_tready,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic [127:0] s_axis_cmd_tdata,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         s_axis_cmd_tlast,
  // 3-beat 64b event stream out
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         m_axis_evt_tvalid,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         m_axis_evt_tready,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [63:0]  m_axis_evt_tdata,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         m_axis_evt_tlast,
  // Registered 1-cycle synchronous soft reset pulse to Tile subsystems
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         o_sw_soft_rst,
  // 4-beat 96b command dispatch to u_tile_gemm_sched
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         o_gemm_cmd_valid,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         i_gemm_cmd_ready,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [95:0]  o_gemm_cmd_word,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         i_gemm_cmd_done,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         i_gemm_cmd_err,
  // 4-beat 96b command dispatch to u_fa2_pipe
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         o_fa2_cmd_valid,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         i_fa2_cmd_ready,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [95:0]  o_fa2_cmd_word,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         i_fa2_cmd_done,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         i_fa2_cmd_err,
  // 4-beat 96b command dispatch to u_fused_mlp
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         o_fu_cmd_valid,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         i_fu_cmd_ready,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [95:0]  o_fu_cmd_word,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         i_fu_cmd_done,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         i_fu_cmd_err,
  // FA-2 local attn_o PURE_A8 quantizer routing (u_tile_mem_mux) and control (u_fused_mlp)
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         o_fa_quant_en,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         o_fa_qwr_start,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [7:0]   o_fa_qwr_row_base,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [7:0]   o_fa_qwr_rows,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [15:0]  o_fa_qwr_dim_k,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         i_fa_qwr_done,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         i_fa_qwr_err,
  // 64b boot load config and status with u_tile_mem_mux
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         o_boot_cfg_valid,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [63:0]  o_boot_cfg_word,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         i_boot_done,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         i_boot_err,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic [15:0]  i_boot_beats_done,
  // Write completion BVALID barrier and error aggregation
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic [1:0]   i_mem_wr_done_evt,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         i_mem_wr_idle,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         i_mem_wr_err,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         i_wbuf_err,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         i_act_err,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         i_pf_err,
  // Live performance counter strobes from u_tile_gemm_sched
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         i_perf_dsp_active,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         i_perf_dma_stall,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         i_perf_pf_stall
);
  localparam bit [1:0] CMD_BEAT_LAST      = 2'd3;
  localparam bit [1:0] EVT_BEAT_LAST      = 2'd2;
  localparam bit [7:0] MAX_FA2_CHUNK_ROWS = 8'd6;
  localparam bit [7:0] ERR_NONE       = 8'h00;
  localparam bit [7:0] ERR_BAD_OPCODE = 8'h01;
  localparam bit [7:0] ERR_GEMM_SUB   = 8'h02;
  localparam bit [7:0] ERR_FA2_SUB    = 8'h03;
  localparam bit [7:0] ERR_FU_SUB     = 8'h04;
  localparam bit [7:0] ERR_BOOT_WR    = 8'h05;
  localparam bit [7:0] ERR_MEM_WR     = 8'h06;
  localparam bit [7:0] ERR_SUB_HW     = 8'h07;

  typedef enum logic [6:0] {
    S_IDLE      = 7'b0000001,
    S_CMD_RX    = 7'b0000010,
    S_EXEC_GEMM = 7'b0000100,
    S_EXEC_SUB  = 7'b0001000,
    S_BOOT_WT   = 7'b0010000,
    S_EVT_TX    = 7'b0100000,
    S_ERR       = 7'b1000000
  } tile_cmd_state_e;

  // Stage-2 local synchronous reset leaf for control registers only.
  (* CLOCK_BUFFER_TYPE = "NONE", equivalent_register_removal = "no", shreg_extract = "no",
     keep = "true" *)
  logic local_rst_n_q;

  (* fsm_encoding = "one_hot" *)
  tile_cmd_state_e state_q;
  tile_cmd_state_e state_d;

  // Control registers (Stage-2 local reset).
  logic        rst_released_q;
  logic [1:0]  cmd_rx_cnt_q;
  logic        sub_is_fa2_q;
  logic        sub_tx_active_q;
  logic [1:0]  sub_tx_beat_q;
  logic        sub_done_seen_q;
  logic        boot_cfg_sent_q;
  logic        boot_done_seen_q;
  logic        need_wr_barrier_q;
  logic        wr_bvalid_seen_q;
  logic [1:0]  evt_tx_cnt_q;
  logic        evt_err_q;
  logic [7:0]  err_code_q;
  logic        sw_soft_rst_q;
  logic        boot_cfg_valid_q;
  logic        gemm_cmd_valid_q;
  logic        fa2_cmd_valid_q;
  logic        fu_cmd_valid_q;
  logic        fa2_is_attn_q;
  logic        fa2_quant_en_q;
  logic        fa2_chunk_first_q;
  logic        fa2_chunk_is_last_q;
  logic        fa_qwr_done_seen_q;
  logic        fa_qwr_start_q;

  // Reset-free 4-beat command capture (512b stored across 4x128b registers), perf, evt.
  logic [127:0] cmd_beat0_q;
  logic [127:0] cmd_beat1_q;
  logic [127:0] cmd_beat2_q;
  logic [127:0] cmd_beat3_q;
  logic [95:0]  sub_tx_word_q;
  logic [3:0]   sub_b2_pos_hi_q;
  logic [63:0]  boot_cfg_word_q;
  logic [191:0] evt_shift_q;
  logic [31:0]  cyc_total_q;
  logic [31:0]  cyc_dsp_q;
  logic [31:0]  cyc_dma_q;
  logic [31:0]  cyc_pf_q;
  logic [7:0]   fa2_chunk_base_q;
  logic [19:0]  fa2_chunk_pos_q;
  logic [7:0]   fa2_chunk_rem_q;
  logic [7:0]   fa_qwr_row_base_q;
  logic [7:0]   fa_qwr_rows_q;
  logic [15:0]  fa_qwr_dim_k_q;

  /* verilator lint_off UNUSEDSIGNAL */
  logic         cmd_tlast_unused;
  /* verilator lint_on UNUSEDSIGNAL */
  assign cmd_tlast_unused = s_axis_cmd_tlast;

  // Unpack structured airtllm_cmd_pkt_t from captured beat registers.
  airtllm_pkg::airtllm_cmd_pkt_t cmd_pkt;
  assign cmd_pkt = airtllm_pkg::airtllm_cmd_pkt_t'({
    cmd_beat3_q,
    cmd_beat2_q,
    cmd_beat1_q,
    cmd_beat0_q
  });

  /* verilator lint_off UNUSEDSIGNAL */
  logic [51:0] cmd_pkt_unused_fields;
  /* verilator lint_on UNUSEDSIGNAL */
  assign cmd_pkt_unused_fields = {
    cmd_pkt.reserved_cmd,
    cmd_pkt.moe_expert_id,
    cmd_pkt.dim_n_offset_div16
  };

  // Combinational helpers.
  logic        cmd_rx_ready;
  logic        cmd_rx_fire;
  logic        cmd_rx_done;
  logic [4:0]  b0_opcode;
  logic        b0_flag_kv_wr;
  logic        b0_flag_clear_act;
  logic        b0_flag_soft_clr;
  logic        b0_flag_res_add;
  logic [7:0]  fa2_cur_base;
  logic [19:0] fa2_cur_pos;
  logic [7:0]  fa2_cur_rem;
  logic [7:0]  fa2_cur_chunk_m;
  logic [7:0]  sub_b0_row_base;
  logic [19:0] sub_b0_pos;
  logic [7:0]  sub_b0_batch_m;
  logic [31:0] boot_total_beats;
  logic        boot_zero_len;
  logic        sub_tx_fire;
  logic [1:0]  gemm_drain_mode;
  logic        gemm_row_drain_en;
  logic        gemm_res_moe_gate;
  logic [95:0] sub_beat0_word;
  logic [95:0] sub_beat1_word;
  logic [95:0] sub_beat2_word;
  logic [95:0] sub_beat3_gemm_word;
  logic [95:0] sub_beat3_sub_word;
  logic        exec_gemm_done_ok;
  logic        exec_sub_done_pulse;
  logic        exec_sub_err_pulse;
  logic        exec_sub_qwr_ok;
  logic        exec_sub_any_err;
  logic        exec_sub_chunk_ok;
  logic        exec_sub_rollover;
  logic        exec_sub_barrier_ok;
  logic        boot_barrier_ok;
  logic        evt_tx_fire;
  logic        hw_err_active;
  logic        wr_err_pulse;
  logic        load_evt_pkt;
  logic        next_evt_err;
  logic [7:0]  next_err_code;
  logic [15:0] evt_beats_xfer;
  logic [7:0]  evt_dbg_flags;
  airtllm_pkg::airtllm_evt_pkt_t evt_pkt_build;

  // Stage-2 local synchronous reset leaf.
  always_ff @(posedge i_clk) begin
    if (!i_rst_n) begin
      local_rst_n_q <= 1'b0;
    end else begin
      local_rst_n_q <= 1'b1;
    end
  end

  assign cmd_rx_ready = rst_released_q && ((state_q == S_IDLE) || (state_q == S_CMD_RX));
  assign s_axis_cmd_tready = cmd_rx_ready;
  assign cmd_rx_fire = s_axis_cmd_tvalid && cmd_rx_ready;
  assign cmd_rx_done = cmd_rx_fire && (state_q == S_CMD_RX) && (cmd_rx_cnt_q == CMD_BEAT_LAST);

  assign b0_opcode         = cmd_beat0_q[4:0];
  assign b0_flag_kv_wr     = cmd_beat0_q[22];
  assign b0_flag_clear_act = cmd_beat0_q[28];
  assign b0_flag_soft_clr  = cmd_beat0_q[30];
  assign b0_flag_res_add   = cmd_beat0_q[31];
  assign fa2_cur_base      = fa2_chunk_first_q ? cmd_pkt.row_base_idx[7:0] : fa2_chunk_base_q;
  assign fa2_cur_pos       = fa2_chunk_first_q ?
      {cmd_pkt.pos_hi, cmd_pkt.pos} : fa2_chunk_pos_q;
  assign fa2_cur_rem       = fa2_chunk_first_q ?
      ((cmd_pkt.batch_m == 8'd0) ? 8'd1 : cmd_pkt.batch_m) : fa2_chunk_rem_q;
  assign fa2_cur_chunk_m   = (fa2_cur_rem > MAX_FA2_CHUNK_ROWS) ? MAX_FA2_CHUNK_ROWS : fa2_cur_rem;
  assign sub_b0_row_base   = fa2_is_attn_q ? fa2_cur_base : cmd_pkt.row_base_idx[7:0];
  assign sub_b0_pos        = fa2_is_attn_q ? fa2_cur_pos : {cmd_pkt.pos_hi, cmd_pkt.pos};
  assign sub_b0_batch_m    = fa2_is_attn_q ? fa2_cur_chunk_m : cmd_pkt.batch_m;
  assign boot_total_beats = {cmd_pkt.boot_beats_hi, cmd_pkt.boot_beats_lo};
  assign boot_zero_len    = (boot_total_beats == 32'd0);

  // Unified 4-beat 96b command construction (shared across gemm, fa2, fused_mlp).
  assign gemm_drain_mode = ((cmd_pkt.opcode == airtllm_pkg::OP_LM_HEAD_TOPK) ||
      cmd_pkt.cmd_flags[5]) ? 2'd2 :
      ((cmd_pkt.cmd_flags[0] && (cmd_pkt.batch_m == 8'd1)) ? 2'd1 : 2'd0);
  assign gemm_row_drain_en = (gemm_drain_mode == 2'd0);
  assign gemm_res_moe_gate = cmd_pkt.cmd_flags[7];

  assign sub_beat0_word = {
    2'd0,
    sub_b0_row_base,
    sub_b0_pos[15:0],
    cmd_pkt.layer_idx,
    sub_b0_batch_m,
    cmd_pkt.dim_n,
    cmd_pkt.dim_k,
    cmd_pkt.cmd_flags,
    cmd_pkt.act_fmt,
    cmd_pkt.wgt_fmt,
    cmd_pkt.opcode
  };
  assign sub_beat1_word = {
    2'd1,
    cmd_pkt.sub_n_blk_cnt[13:0],
    cmd_pkt.kv_len,
    cmd_pkt.aux_base_beat,
    cmd_pkt.wgt_base_beat
  };
  assign sub_beat2_word = {
    2'd2,
    22'd0,
    cmd_pkt.kv_len_hi,
    sub_b2_pos_hi_q,
    cmd_pkt.fa2_or_sc_cfg,
    cmd_pkt.tscale_fp32
  };
  assign sub_beat3_gemm_word = {
    2'd3,
    3'd0,
    1'b0,
    gemm_res_moe_gate,
    gemm_row_drain_en,
    cmd_pkt.cmd_flags[10],
    1'b0,
    gemm_drain_mode,
    cmd_pkt.prefetch_kblks,
    cmd_pkt.vocab_valid_cnt,
    cmd_pkt.vocab_base_id,
    cmd_pkt.prefetch_base_beat
  };
  assign sub_beat3_sub_word = {
    2'd3,
    14'd0,
    cmd_pkt.prefetch_kblks,
    (sub_is_fa2_q ? cmd_pkt.kv_head_stride_beats : cmd_pkt.prefetch_base_beat),
    cmd_pkt.rms_eps_fp32
  };

  assign sub_tx_fire = (gemm_cmd_valid_q && i_gemm_cmd_ready) ||
      (fa2_cmd_valid_q && i_fa2_cmd_ready) || (fu_cmd_valid_q && i_fu_cmd_ready);

  assign exec_gemm_done_ok   = (state_q == S_EXEC_GEMM) && (!sub_tx_active_q) && i_gemm_cmd_done;
  assign exec_sub_done_pulse = sub_is_fa2_q ? i_fa2_cmd_done : i_fu_cmd_done;
  assign exec_sub_err_pulse  = sub_is_fa2_q ? i_fa2_cmd_err : i_fu_cmd_err;
  assign exec_sub_qwr_ok     = (!fa2_quant_en_q) || fa_qwr_done_seen_q || i_fa_qwr_done;
  assign exec_sub_any_err    = evt_err_q || exec_sub_err_pulse ||
      (fa2_quant_en_q && i_fa_qwr_err) || wr_err_pulse || hw_err_active;
  assign exec_sub_chunk_ok   = (!sub_tx_active_q) && (sub_done_seen_q || exec_sub_done_pulse) &&
      exec_sub_qwr_ok;
  assign exec_sub_barrier_ok = (!need_wr_barrier_q) || (i_mem_wr_idle &&
      (wr_bvalid_seen_q || i_mem_wr_done_evt[0]));
  assign exec_sub_rollover   = (state_q == S_EXEC_SUB) && exec_sub_chunk_ok &&
      exec_sub_barrier_ok && (!exec_sub_any_err) && (!fa2_chunk_is_last_q);
  assign boot_barrier_ok     = boot_zero_len || (i_mem_wr_idle &&
      (wr_bvalid_seen_q || i_mem_wr_done_evt[0]));

  assign wr_err_pulse  = i_mem_wr_done_evt[1] || i_mem_wr_err;
  assign hw_err_active = i_wbuf_err || i_act_err || i_pf_err;
  assign evt_tx_fire   = (state_q == S_EVT_TX) && rst_released_q && m_axis_evt_tready;

  // 7-state one_hot tile_cmd_fsm next-state logic.
  always_comb begin
    state_d       = state_q;
    load_evt_pkt  = 1'b0;
    next_evt_err  = evt_err_q;
    next_err_code = err_code_q;

    case (state_q)
      S_IDLE: begin
        if (cmd_rx_fire) begin
          state_d = S_CMD_RX;
        end
      end

      S_CMD_RX: begin
        if (cmd_rx_done) begin
          case (b0_opcode)
            airtllm_pkg::OP_NOP: begin
              if (b0_flag_clear_act && (!b0_flag_soft_clr)) begin
                state_d = S_EXEC_GEMM;
              end else begin
                state_d       = S_EVT_TX;
                load_evt_pkt  = 1'b1;
                next_evt_err  = 1'b0;
                next_err_code = ERR_NONE;
              end
            end
            airtllm_pkg::OP_BOOT_WGT_LOAD: begin
              state_d = S_BOOT_WT;
            end
            airtllm_pkg::OP_GEMM,
            airtllm_pkg::OP_LM_HEAD_TOPK: begin
              state_d = S_EXEC_GEMM;
            end
            airtllm_pkg::OP_LOAD_QKN_GAMMA,
            airtllm_pkg::OP_FA2_ATTN,
            airtllm_pkg::OP_KV_ROLLBACK,
            airtllm_pkg::OP_FUSED_MLP,
            airtllm_pkg::OP_FUSED_SHORTCONV: begin
              state_d = S_EXEC_SUB;
            end
            default: begin
              state_d       = S_ERR;
              next_evt_err  = 1'b1;
              next_err_code = ERR_BAD_OPCODE;
            end
          endcase
        end
      end

      S_EXEC_GEMM: begin
        if (exec_gemm_done_ok) begin
          if (i_gemm_cmd_err || hw_err_active) begin
            state_d       = S_ERR;
            next_evt_err  = 1'b1;
            next_err_code = i_gemm_cmd_err ? ERR_GEMM_SUB : ERR_SUB_HW;
          end else begin
            state_d       = S_EVT_TX;
            load_evt_pkt  = 1'b1;
            next_evt_err  = 1'b0;
            next_err_code = ERR_NONE;
          end
        end
      end

      S_EXEC_SUB: begin
        if ((!sub_tx_active_q) && (sub_done_seen_q || exec_sub_done_pulse)) begin
          if (exec_sub_any_err) begin
            state_d       = S_ERR;
            next_evt_err  = 1'b1;
            next_err_code = wr_err_pulse ? ERR_MEM_WR :
                (sub_is_fa2_q ? ERR_FA2_SUB : ERR_FU_SUB);
          end else if (exec_sub_qwr_ok && fa2_chunk_is_last_q && exec_sub_barrier_ok) begin
            state_d       = S_EVT_TX;
            load_evt_pkt  = 1'b1;
            next_evt_err  = 1'b0;
            next_err_code = ERR_NONE;
          end
        end else if (fa2_quant_en_q && i_fa_qwr_err) begin
          state_d       = S_ERR;
          next_evt_err  = 1'b1;
          next_err_code = ERR_FA2_SUB;
        end
      end

      S_BOOT_WT: begin
        if (boot_cfg_sent_q && (boot_done_seen_q || i_boot_done)) begin
          if (i_boot_err || wr_err_pulse) begin
            state_d       = S_ERR;
            next_evt_err  = 1'b1;
            next_err_code = ERR_BOOT_WR;
          end else if (boot_barrier_ok) begin
            state_d       = S_EVT_TX;
            load_evt_pkt  = 1'b1;
            next_evt_err  = 1'b0;
            next_err_code = ERR_NONE;
          end
        end
      end

      S_EVT_TX: begin
        if (evt_tx_fire && (evt_tx_cnt_q == EVT_BEAT_LAST)) begin
          state_d = S_IDLE;
        end
      end

      S_ERR: begin
        state_d      = S_EVT_TX;
        load_evt_pkt = 1'b1;
      end

      default: begin
        state_d       = S_ERR;
        next_evt_err  = 1'b1;
        next_err_code = ERR_BAD_OPCODE;
      end
    endcase
  end

  // Event packet assembly (186b -> 3 x 64b beats).
  assign evt_beats_xfer = (cmd_pkt.opcode == airtllm_pkg::OP_BOOT_WGT_LOAD) ?
      i_boot_beats_done : 16'd0;
  assign evt_dbg_flags = {
    1'b0,
    i_mem_wr_idle,
    i_mem_wr_err,
    i_pf_err,
    i_act_err,
    i_wbuf_err,
    need_wr_barrier_q,
    wr_bvalid_seen_q
  };

  always_comb begin
    evt_pkt_build = '0;
    evt_pkt_build.cmd_seq_tag       = cmd_pkt.cmd_seq_tag;
    evt_pkt_build.ch_id             = cmd_pkt.ch_id;
    evt_pkt_build.evt_err           = next_evt_err;
    evt_pkt_build.err_code          = next_err_code;
    evt_pkt_build.opcode_done       = cmd_pkt.opcode;
    evt_pkt_build.tile_dbg_flags    = evt_dbg_flags;
    evt_pkt_build.cyc_total         = cyc_total_q;
    evt_pkt_build.cyc_dsp_active    = cyc_dsp_q;
    evt_pkt_build.cyc_dma_stall     = cyc_dma_q;
    evt_pkt_build.cyc_pf_stall      = cyc_pf_q;
    evt_pkt_build.beats_transferred = evt_beats_xfer;
    evt_pkt_build.status_ext        = 10'd0;
  end

  // Control registers (Stage-2 local synchronous reset).
  always_ff @(posedge i_clk) begin
    if (!local_rst_n_q) begin
      state_q           <= S_IDLE;
      rst_released_q    <= 1'b0;
      cmd_rx_cnt_q      <= 2'd0;
      sub_is_fa2_q      <= 1'b0;
      sub_tx_active_q   <= 1'b0;
      sub_tx_beat_q     <= 2'd0;
      sub_done_seen_q   <= 1'b0;
      boot_cfg_sent_q   <= 1'b0;
      boot_done_seen_q  <= 1'b0;
      need_wr_barrier_q <= 1'b0;
      wr_bvalid_seen_q  <= 1'b0;
      evt_tx_cnt_q      <= 2'd0;
      evt_err_q         <= 1'b0;
      err_code_q        <= ERR_NONE;
      sw_soft_rst_q     <= 1'b0;
      boot_cfg_valid_q  <= 1'b0;
      gemm_cmd_valid_q    <= 1'b0;
      fa2_cmd_valid_q     <= 1'b0;
      fu_cmd_valid_q      <= 1'b0;
      fa2_is_attn_q       <= 1'b0;
      fa2_quant_en_q      <= 1'b0;
      fa2_chunk_first_q   <= 1'b0;
      fa2_chunk_is_last_q <= 1'b1;
      fa_qwr_done_seen_q  <= 1'b0;
      fa_qwr_start_q      <= 1'b0;
    end else begin
      rst_released_q   <= 1'b1;
      sw_soft_rst_q    <= 1'b0;
      boot_cfg_valid_q <= 1'b0;
      fa_qwr_start_q   <= 1'b0;
      state_q          <= state_d;

      if (load_evt_pkt || (state_d == S_ERR)) begin
        evt_err_q  <= next_evt_err;
        err_code_q <= next_err_code;
      end

      case (state_q)
        S_IDLE: begin
          if (cmd_rx_fire) begin
            cmd_rx_cnt_q      <= 2'd1;
            evt_err_q         <= 1'b0;
            err_code_q        <= ERR_NONE;
            sub_done_seen_q   <= 1'b0;
            boot_cfg_sent_q   <= 1'b0;
            boot_done_seen_q  <= 1'b0;
            need_wr_barrier_q <= 1'b0;
            wr_bvalid_seen_q  <= 1'b0;
          end
        end

        S_CMD_RX: begin
          if (cmd_rx_fire) begin
            if (cmd_rx_cnt_q == CMD_BEAT_LAST) begin
              cmd_rx_cnt_q <= 2'd0;
              evt_tx_cnt_q <= 2'd0;
              if ((b0_opcode == airtllm_pkg::OP_NOP) && b0_flag_soft_clr) begin
                sw_soft_rst_q <= 1'b1;
              end else if ((b0_opcode == airtllm_pkg::OP_GEMM) ||
                           (b0_opcode == airtllm_pkg::OP_LM_HEAD_TOPK) ||
                           ((b0_opcode == airtllm_pkg::OP_NOP) && b0_flag_clear_act)) begin
                sub_tx_active_q <= 1'b1;
                sub_tx_beat_q   <= 2'd0;
              end else if ((b0_opcode == airtllm_pkg::OP_LOAD_QKN_GAMMA) ||
                           (b0_opcode == airtllm_pkg::OP_FA2_ATTN) ||
                           (b0_opcode == airtllm_pkg::OP_KV_ROLLBACK)) begin
                sub_is_fa2_q        <= 1'b1;
                fa2_is_attn_q       <= (b0_opcode == airtllm_pkg::OP_FA2_ATTN);
                fa2_quant_en_q      <= (b0_opcode == airtllm_pkg::OP_FA2_ATTN) && b0_flag_res_add;
                fa2_chunk_first_q   <= (b0_opcode == airtllm_pkg::OP_FA2_ATTN);
                fa2_chunk_is_last_q <= 1'b1;
                fa_qwr_done_seen_q  <= 1'b0;
                sub_tx_active_q     <= 1'b1;
                sub_tx_beat_q       <= 2'd0;
                need_wr_barrier_q   <= (b0_opcode == airtllm_pkg::OP_FA2_ATTN) && b0_flag_kv_wr;
              end else if ((b0_opcode == airtllm_pkg::OP_FUSED_MLP) ||
                           (b0_opcode == airtllm_pkg::OP_FUSED_SHORTCONV)) begin
                sub_is_fa2_q        <= 1'b0;
                fa2_is_attn_q       <= 1'b0;
                fa2_quant_en_q      <= 1'b0;
                fa2_chunk_first_q   <= 1'b0;
                fa2_chunk_is_last_q <= 1'b1;
                fa_qwr_done_seen_q  <= 1'b0;
                sub_tx_active_q     <= 1'b1;
                sub_tx_beat_q       <= 2'd0;
                need_wr_barrier_q   <= (b0_opcode == airtllm_pkg::OP_FUSED_SHORTCONV);
              end else if (b0_opcode == airtllm_pkg::OP_BOOT_WGT_LOAD) begin
                need_wr_barrier_q <= 1'b1;
              end
            end else begin
              cmd_rx_cnt_q <= cmd_rx_cnt_q + 2'd1;
            end
          end
        end

        S_EXEC_GEMM: begin
          if (sub_tx_active_q) begin
            if (!gemm_cmd_valid_q) begin
              gemm_cmd_valid_q <= 1'b1;
            end else if (sub_tx_fire) begin
              if (sub_tx_beat_q == CMD_BEAT_LAST) begin
                gemm_cmd_valid_q <= 1'b0;
                sub_tx_active_q  <= 1'b0;
                sub_tx_beat_q    <= 2'd0;
              end else begin
                sub_tx_beat_q <= sub_tx_beat_q + 2'd1;
              end
            end
          end
        end

        S_EXEC_SUB: begin
          if (i_mem_wr_done_evt[0]) begin
            wr_bvalid_seen_q <= 1'b1;
          end
          if (state_d != S_EXEC_SUB) begin
            fa2_quant_en_q <= 1'b0;
            fa2_is_attn_q  <= 1'b0;
          end
          if (sub_tx_active_q) begin
            if (sub_is_fa2_q) begin
              if (!fa2_cmd_valid_q) begin
                fa2_cmd_valid_q <= 1'b1;
                if (fa2_is_attn_q) begin
                  fa2_chunk_first_q   <= 1'b0;
                  fa2_chunk_is_last_q <= (fa2_cur_rem <= MAX_FA2_CHUNK_ROWS);
                  fa_qwr_start_q      <= fa2_quant_en_q;
                end
              end else if (sub_tx_fire) begin
                if (sub_tx_beat_q == CMD_BEAT_LAST) begin
                  fa2_cmd_valid_q <= 1'b0;
                  sub_tx_active_q <= 1'b0;
                  sub_tx_beat_q   <= 2'd0;
                end else begin
                  sub_tx_beat_q <= sub_tx_beat_q + 2'd1;
                end
              end
            end else begin
              if (!fu_cmd_valid_q) begin
                fu_cmd_valid_q <= 1'b1;
              end else if (sub_tx_fire) begin
                if (sub_tx_beat_q == CMD_BEAT_LAST) begin
                  fu_cmd_valid_q  <= 1'b0;
                  sub_tx_active_q <= 1'b0;
                  sub_tx_beat_q   <= 2'd0;
                end else begin
                  sub_tx_beat_q <= sub_tx_beat_q + 2'd1;
                end
              end
            end
          end else if (exec_sub_rollover) begin
            sub_tx_active_q    <= 1'b1;
            sub_tx_beat_q      <= 2'd0;
            sub_done_seen_q    <= 1'b0;
            fa_qwr_done_seen_q <= 1'b0;
            wr_bvalid_seen_q   <= 1'b0;
          end else begin
            if (exec_sub_done_pulse) begin
              sub_done_seen_q <= 1'b1;
            end
            if (fa2_quant_en_q && i_fa_qwr_done) begin
              fa_qwr_done_seen_q <= 1'b1;
            end
            if (exec_sub_err_pulse || (fa2_quant_en_q && i_fa_qwr_err)) begin
              evt_err_q <= 1'b1;
            end
          end
        end

        S_BOOT_WT: begin
          if (!boot_cfg_sent_q) begin
            boot_cfg_valid_q <= 1'b1;
            boot_cfg_sent_q  <= 1'b1;
          end else begin
            if (i_boot_done) begin
              boot_done_seen_q <= 1'b1;
            end
            if ((boot_done_seen_q || i_boot_done) && i_mem_wr_done_evt[0]) begin
              wr_bvalid_seen_q <= 1'b1;
            end
          end
        end

        S_EVT_TX: begin
          if (evt_tx_fire) begin
            if (evt_tx_cnt_q == EVT_BEAT_LAST) begin
              evt_tx_cnt_q <= 2'd0;
            end else begin
              evt_tx_cnt_q <= evt_tx_cnt_q + 2'd1;
            end
          end
        end

        S_ERR: begin
          evt_tx_cnt_q     <= 2'd0;
          sub_tx_active_q  <= 1'b0;
          gemm_cmd_valid_q <= 1'b0;
          fa2_cmd_valid_q  <= 1'b0;
          fu_cmd_valid_q   <= 1'b0;
          fa2_quant_en_q   <= 1'b0;
          fa2_is_attn_q    <= 1'b0;
        end

        default: begin
          evt_tx_cnt_q <= 2'd0;
        end
      endcase
    end
  end

  // Reset-free command capture, sub-command word, perf counters, and 3-beat event shift regs.
  // rtl-quality: allow sequential-block-without-reset -- reset-free cmd/evt/perf datapath regs
  always_ff @(posedge i_clk) begin
    // Capture 4 beats of airtllm_cmd_pkt_t.
    if ((state_q == S_IDLE) && cmd_rx_fire) begin
      cmd_beat0_q <= s_axis_cmd_tdata;
      cyc_total_q <= 32'd0;
      cyc_dsp_q   <= 32'd0;
      cyc_dma_q   <= 32'd0;
      cyc_pf_q    <= 32'd0;
    end else if ((state_q == S_CMD_RX) && cmd_rx_fire) begin
      case (cmd_rx_cnt_q)
        2'd1:    cmd_beat1_q <= s_axis_cmd_tdata;
        2'd2:    cmd_beat2_q <= s_axis_cmd_tdata;
        default: cmd_beat3_q <= s_axis_cmd_tdata;
      endcase
    end

    // Live perf counter accumulation during active execution.
    if ((state_q == S_EXEC_GEMM) || (state_q == S_EXEC_SUB) || (state_q == S_BOOT_WT)) begin
      cyc_total_q <= cyc_total_q + 32'd1;
      if (i_perf_dsp_active) begin
        cyc_dsp_q <= cyc_dsp_q + 32'd1;
      end
      if (i_perf_dma_stall) begin
        cyc_dma_q <= cyc_dma_q + 32'd1;
      end
      if (i_perf_pf_stall) begin
        cyc_pf_q <= cyc_pf_q + 32'd1;
      end
    end

    // Registered 96b sub-command word output.
    if (sub_tx_active_q) begin
      if (((state_q == S_EXEC_GEMM) && (!gemm_cmd_valid_q)) ||
          ((state_q == S_EXEC_SUB) && sub_is_fa2_q && (!fa2_cmd_valid_q)) ||
          ((state_q == S_EXEC_SUB) && (!sub_is_fa2_q) && (!fu_cmd_valid_q))) begin
        sub_tx_word_q   <= sub_beat0_word;
        sub_b2_pos_hi_q <= sub_b0_pos[19:16];
        if ((state_q == S_EXEC_SUB) && sub_is_fa2_q && (!fa2_cmd_valid_q) && fa2_is_attn_q) begin
          fa2_chunk_base_q  <= fa2_cur_base + fa2_cur_chunk_m;
          fa2_chunk_pos_q   <= fa2_cur_pos + {12'd0, fa2_cur_chunk_m};
          fa2_chunk_rem_q   <= fa2_cur_rem - fa2_cur_chunk_m;
          fa_qwr_row_base_q <= fa2_cur_base;
          fa_qwr_rows_q     <= fa2_cur_chunk_m;
          fa_qwr_dim_k_q    <= cmd_pkt.dim_n;
        end
      end else if (sub_tx_fire && (sub_tx_beat_q != CMD_BEAT_LAST)) begin
        case (sub_tx_beat_q)
          2'd0:    sub_tx_word_q <= sub_beat1_word;
          2'd1:    sub_tx_word_q <= sub_beat2_word;
          default: sub_tx_word_q <= (state_q == S_EXEC_GEMM) ?
              sub_beat3_gemm_word : sub_beat3_sub_word;
        endcase
      end
    end

    // Registered 64b boot config word.
    if ((state_q == S_BOOT_WT) && (!boot_cfg_sent_q)) begin
      boot_cfg_word_q <= {boot_total_beats, cmd_pkt.wgt_base_beat};
    end

    // 3-beat 64b event output right-shift register.
    if (load_evt_pkt) begin
      evt_shift_q <= {6'd0, evt_pkt_build};
    end else if (evt_tx_fire) begin
      evt_shift_q <= {64'd0, evt_shift_q[191:64]};
    end
  end

  // Registered outputs.
  assign m_axis_evt_tvalid = (state_q == S_EVT_TX) && rst_released_q;
  assign m_axis_evt_tdata  = evt_shift_q[63:0];
  assign m_axis_evt_tlast  = (evt_tx_cnt_q == EVT_BEAT_LAST);

  assign o_sw_soft_rst    = sw_soft_rst_q;
  assign o_gemm_cmd_valid = gemm_cmd_valid_q;
  assign o_gemm_cmd_word  = sub_tx_word_q;
  assign o_fa2_cmd_valid  = fa2_cmd_valid_q;
  assign o_fa2_cmd_word   = sub_tx_word_q;
  assign o_fu_cmd_valid    = fu_cmd_valid_q;
  assign o_fu_cmd_word     = sub_tx_word_q;
  assign o_fa_quant_en     = fa2_quant_en_q;
  assign o_fa_qwr_start    = fa_qwr_start_q;
  assign o_fa_qwr_row_base = fa_qwr_row_base_q;
  assign o_fa_qwr_rows     = fa_qwr_rows_q;
  assign o_fa_qwr_dim_k    = fa_qwr_dim_k_q;
  assign o_boot_cfg_valid  = boot_cfg_valid_q;
  assign o_boot_cfg_word  = boot_cfg_word_q;
endmodule
