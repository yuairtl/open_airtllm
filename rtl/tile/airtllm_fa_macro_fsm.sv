// 6-state one-hot FA-2 macro FSM with QKV-tail/first-tile KV-prefetch overlap and 20b pos ABI.
// RTL_STRUCTURE: behavioral
// RTL_CHILD_INSTANCE_SITES: 0
module airtllm_fa_macro_fsm (
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic        i_clk,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic        i_rst_n,
  // 4-beat 96b command port from u_tile_cmd_fsm
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic        i_fa2_cmd_valid,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic        o_fa2_cmd_ready,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic [95:0] i_fa2_cmd_word,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic        o_fa2_cmd_done_q,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic        o_fa2_cmd_err_q,
  // 4-beat 96b sub-GEMM request port to u_tile_gemm_sched (Q/K/V projections)
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic        o_fa2_sub_valid,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic        i_fa2_sub_ready,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [95:0] o_fa2_sub_word,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic        i_fa2_sub_done,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic        i_fa2_sub_err,
  // 1-cycle static pipe configuration broadcast to bfp/qk/sm/pv/kvp shadow latches
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic        o_pipe_cfg_valid_q,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [95:0] o_pipe_cfg_word_q,
  // Registered start/config/done hooks to u_fa_qkn_rope_eng
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic        o_qkn_start_valid_q,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [63:0] o_qkn_start_word_q,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [31:0] o_rms_eps_fp32_q,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic        o_sw_soft_rst_q,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic        i_qkn_done,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic        i_qkn_err,
  // Registered start/config/done hooks to u_fa_kv_writer
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic        o_kvw_start_valid_q,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [63:0] o_kvw_start_word_q,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [31:0] o_kv_base_beat_q,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [31:0] o_kv_head_stride_q,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic        i_kvw_done,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic        i_kvw_err,
  // Registered start/done hooks to u_fa_kv_prefetch
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic        o_kvp_start_valid_q,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [63:0] o_kvp_start_word_q,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic        i_kvp_done,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic        i_kvp_err,
  // Q-load trigger/done with u_fa2_qk_dot and pass completion event from u_fa2_pv_acc
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic        o_q_load_start_q,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic        i_q_load_done,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic [7:0]  i_pv_done_evt
);
  localparam bit [1:0] QKN_MODE_ROPE     = 2'd0;
  localparam bit [1:0] QKN_MODE_V_COPY   = 2'd1;
  localparam bit [1:0] QKN_MODE_GAMMA    = 2'd2;
  localparam bit [1:0] KVW_MODE_TAIL     = 2'd0;
  localparam bit [1:0] KVW_MODE_PAGE8    = 2'd1;
  localparam bit [1:0] KVW_MODE_ROLLBACK = 2'd2;
  localparam bit [2:0] TAIL_GUARD_CYC    = 3'd4;
  // 10-step zero-DSP shift-add covers up to 1023 N-blocks (dim_n <= 16368 W_INT8 / 32736 NVFP4).
  localparam bit [3:0] MUL_STEPS         = 4'd10;

  // Sub-steps inside S_QKV_PREP.
  localparam bit [2:0] PREP_Q_GEMM = 3'd0;
  localparam bit [2:0] PREP_Q_QKN  = 3'd1;
  localparam bit [2:0] PREP_K_GEMM = 3'd2;
  localparam bit [2:0] PREP_K_QKN  = 3'd3;
  localparam bit [2:0] PREP_V_GEMM = 3'd4;
  localparam bit [2:0] PREP_V_COPY = 3'd5;

  // Sub-steps inside S_ATTN_PASS.
  localparam bit [2:0] ATTN_TAIL_WR   = 3'd0;
  localparam bit [2:0] ATTN_TAIL_WAIT = 3'd1;
  localparam bit [2:0] ATTN_PASS_CFG  = 3'd2;
  localparam bit [2:0] ATTN_PASS_GO   = 3'd3;
  localparam bit [2:0] ATTN_PASS_WAIT = 3'd4;

  typedef enum logic [5:0] {
    S_IDLE      = 6'b000001,
    S_CMD_RX    = 6'b000010,
    S_DECODE    = 6'b000100,
    S_QKV_PREP  = 6'b001000,
    S_ATTN_PASS = 6'b010000,
    S_ERR       = 6'b100000
  } macro_state_e;

  // Static divide by gqa_ratio (1..7) for n_q_heads (1..31), zero DSPs.
  function automatic logic [3:0] calc_n_kv_heads(
    input logic [4:0] n_q,
    input logic [2:0] gqa
  );
    logic [4:0] res;
    begin
      case (gqa)
        3'd1:    res = n_q;
        3'd2:    res = {1'b0, n_q[4:1]};
        3'd4:    res = {2'b00, n_q[4:2]};
        3'd3: begin
          if (n_q >= 5'd24)      res = 5'd8;
          else if (n_q >= 5'd21) res = 5'd7;
          else if (n_q >= 5'd18) res = 5'd6;
          else if (n_q >= 5'd15) res = 5'd5;
          else if (n_q >= 5'd12) res = 5'd4;
          else if (n_q >= 5'd9)  res = 5'd3;
          else if (n_q >= 5'd6)  res = 5'd2;
          else                   res = 5'd1;
        end
        default: res = {2'b00, n_q[4:2]};
      endcase
      if (res == 5'd0) begin
        calc_n_kv_heads = 4'd1;
      end else if (res > 5'd15) begin
        calc_n_kv_heads = 4'd15;
      end else begin
        calc_n_kv_heads = res[3:0];
      end
    end
  endfunction

  // Static K row-slot allocation in u_act_bf16_buf for batch_m=1..6 rows.
  function automatic logic [3:0] k_row_slot_for(input logic [2:0] r);
    begin
      case (r)
        3'd0, 3'd1: k_row_slot_for = 4'd12;
        3'd2, 3'd3: k_row_slot_for = 4'd13;
        default:    k_row_slot_for = 4'd10;
      endcase
    end
  endfunction

  // Static V row-slot allocation in u_act_bf16_buf for batch_m=1..6 rows.
  function automatic logic [3:0] v_row_slot_for(input logic [2:0] r);
    begin
      case (r)
        3'd0, 3'd1: v_row_slot_for = 4'd14;
        3'd2, 3'd3: v_row_slot_for = 4'd15;
        default:    v_row_slot_for = 4'd11;
      endcase
    end
  endfunction

  // Stage-2 local synchronous reset register.
  (* CLOCK_BUFFER_TYPE = "NONE", equivalent_register_removal = "no",
     shreg_extract = "no", keep = "true" *)
  logic local_rst_n_q;

  (* fsm_encoding = "one_hot" *)
  macro_state_e state_q;

  // Control registers (Stage-2 local reset -> free FDRE R/S pin).
  logic       rst_released_q;
  logic [1:0] cmd_rx_cnt_q;
  logic       dec_started_q;
  logic [3:0] mul_step_q;
  logic [2:0] prep_sub_q;
  logic       sub_tx_active_q;
  logic [1:0] sub_tx_beat_q;
  logic       sub_wait_done_q;
  logic       qkn_busy_q;
  logic [2:0] qkn_row_idx_q;
  logic       r0_cfg_sent_q;
  logic       r0_q_started_q;
  logic       r0_q_loaded_q;
  logic       r0_kvp_started_q;
  logic       r0_kvp_done_q;
  logic       r0_pv_done_q;
  logic [2:0] attn_sub_q;
  logic       kvw_busy_q;
  logic [2:0] tail_guard_q;
  logic [2:0] cur_row_q;
  logic [3:0] cur_kv_head_q;
  logic       cur_gqa_pass_q;
  logic       pass_q_done_q;
  logic       pass_kvp_done_q;
  logic       pass_pv_done_q;
  logic       pass_p8_done_q;
  logic       cmd_done_reg_q;
  logic       cmd_err_reg_q;
  logic       pipe_cfg_valid_reg_q;
  logic       qkn_start_valid_reg_q;
  logic       kvw_start_valid_reg_q;
  logic       kvp_start_valid_reg_q;
  logic       q_load_start_reg_q;
  logic       sw_soft_rst_reg_q;

  // Latched 4-beat command fields & derived geometry (reset-free).
  (* direct_reset = "no", extract_reset = "no" *)
  logic [4:0]  cmd_opcode_q;
  (* direct_reset = "no", extract_reset = "no" *)
  logic [1:0]  cmd_wgt_fmt_q;
  (* direct_reset = "no", extract_reset = "no" *)
  logic [1:0]  cmd_act_fmt_q;
  (* direct_reset = "no", extract_reset = "no" *)
  logic        cmd_qkn_en_q;
  (* direct_reset = "no", extract_reset = "no" *)
  logic        cmd_rope_en_q;
  (* direct_reset = "no", extract_reset = "no" *)
  logic        cmd_kv_write_en_q;
  (* direct_reset = "no", extract_reset = "no" *)
  logic        cmd_skip_qkv_q;
  (* direct_reset = "no", extract_reset = "no" *)
  logic [15:0] cmd_dim_k_q;
  (* direct_reset = "no", extract_reset = "no" *)
  logic [15:0] cmd_dim_n_q;
  (* direct_reset = "no", extract_reset = "no" *)
  logic [7:0]  cmd_batch_m_q;
  (* direct_reset = "no", extract_reset = "no" *)
  logic [7:0]  cmd_layer_idx_q;
  (* direct_reset = "no", extract_reset = "no" *)
  logic [19:0] cmd_pos_q;
  (* direct_reset = "no", extract_reset = "no" *)
  logic [7:0]  cmd_row_base_q;
  (* direct_reset = "no", extract_reset = "no" *)
  logic [31:0] cmd_wgt_base_q;
  (* direct_reset = "no", extract_reset = "no" *)
  logic [31:0] cmd_aux_base_q;
  (* direct_reset = "no", extract_reset = "no" *)
  logic [19:0] cmd_kv_len_q;
  (* direct_reset = "no", extract_reset = "no" *)
  logic [31:0] cmd_tscale_q;
  (* direct_reset = "no", extract_reset = "no" *)
  logic [3:0]  cmd_geom_hd_q;
  (* direct_reset = "no", extract_reset = "no" *)
  logic [2:0]  cmd_geom_gqa_q;
  (* direct_reset = "no", extract_reset = "no" *)
  logic [1:0]  cmd_geom_theta_q;
  (* direct_reset = "no", extract_reset = "no" *)
  logic [4:0]  cmd_geom_gslot_q;
  (* direct_reset = "no", extract_reset = "no" *)
  logic [31:0] rms_eps_reg_q;
  (* direct_reset = "no", extract_reset = "no" *)
  logic [31:0] kv_stride_reg_q;

  // Derived FA-2 geometry, running pass cursors, and zero-DSP weight offsets (reset-free).
  (* direct_reset = "no", extract_reset = "no" *)
  logic        head_dim_128_q;
  (* direct_reset = "no", extract_reset = "no" *)
  logic        gqa_two_pass_q;
  (* direct_reset = "no", extract_reset = "no" *)
  logic [2:0]  r0_active_heads_q;
  (* direct_reset = "no", extract_reset = "no" *)
  logic [2:0]  p1_active_heads_q;
  (* direct_reset = "no", extract_reset = "no" *)
  logic [2:0]  pass_active_heads_q;
  (* direct_reset = "no", extract_reset = "no" *)
  logic [4:0]  pass_q_head_base_q;
  (* direct_reset = "no", extract_reset = "no" *)
  logic        r0_emit_last_q;
  (* direct_reset = "no", extract_reset = "no" *)
  logic        r0_do_p8_flush_q;
  (* direct_reset = "no", extract_reset = "no" *)
  logic        r0_has_hist_q;
  (* direct_reset = "no", extract_reset = "no" *)
  logic [1:0]  rope_theta_sel_q;
  (* direct_reset = "no", extract_reset = "no" *)
  logic [4:0]  gamma_slot_q;
  (* direct_reset = "no", extract_reset = "no" *)
  logic [4:0]  n_q_heads_q;
  (* direct_reset = "no", extract_reset = "no" *)
  logic [3:0]  n_kv_heads_q;
  (* direct_reset = "no", extract_reset = "no" *)
  logic [3:0]  n_kv_heads_m1_q;
  (* direct_reset = "no", extract_reset = "no" *)
  logic [15:0] kv_dim_n_q;
  (* direct_reset = "no", extract_reset = "no" *)
  logic [2:0]  batch_m_eff_q;
  (* direct_reset = "no", extract_reset = "no" *)
  logic [2:0]  batch_m_m1_q;
  (* direct_reset = "no", extract_reset = "no" *)
  logic [19:0] row_pos_q;
  (* direct_reset = "no", extract_reset = "no" *)
  logic [31:0] mul_mcand_q;
  (* direct_reset = "no", extract_reset = "no" *)
  logic [9:0]  mul_q_nblks_q;
  (* direct_reset = "no", extract_reset = "no" *)
  logic [6:0]  mul_kv_nblks_q;
  logic [31:0] q_wgt_beats_q;
  logic [31:0] kv_wgt_beats_q;
  (* direct_reset = "no", extract_reset = "no" *)
  logic [31:0] k_wgt_base_q;
  (* direct_reset = "no", extract_reset = "no" *)
  logic [31:0] v_wgt_base_q;
  (* direct_reset = "no", extract_reset = "no" *)
  logic [31:0] cur_wgt_base_q;

  // Registered command/start word outputs (reset-free; bulk-cleared words use FDRE R pin).
  logic [95:0] sub_tx_word_q;
  logic [95:0] pipe_cfg_word_reg_q;
  (* direct_reset = "no", extract_reset = "no" *)
  logic [63:0] qkn_start_word_reg_q;
  (* direct_reset = "no", extract_reset = "no" *)
  logic [63:0] kvw_start_word_reg_q;
  (* direct_reset = "no", extract_reset = "no" *)
  logic [63:0] kvp_start_word_reg_q;

  // Combinational helpers.
  logic        cmd_rx_fire;
  logic        sub_tx_fire;
  logic        pv_done_valid;
  logic        pv_done_err;
  logic        any_sub_err;
  logic        is_r0_p0;
  logic        is_r0_p0_unlock;
  logic        is_r0_p0_q_skip;
  logic        is_last_pass_of_row;
  logic        is_last_row;
  logic        qkn_last_row;
  logic        pass_emit_last;
  logic        pass_do_p8_flush;
  logic        pass_all_done;
  logic        pass_q_done_d;
  logic        pass_kvp_done_d;
  logic        pass_pv_done_d;
  logic        pass_p8_done_d;
  logic        wgt_base_sel_v;
  logic [31:0] wgt_base_add_a;
  logic [31:0] wgt_base_add_b;
  logic [31:0] wgt_base_sum;
  logic        load_sub_b0_q;
  logic        load_sub_b0_k;
  logic        load_sub_b0_v;
  logic        load_sub_b0;
  logic [95:0] sub_beat0_word;
  logic [95:0] cfg_word_r0;
  logic [95:0] cfg_word_cur;
  logic [63:0] kvp_word_next;
  logic [63:0] kvw_word_next;
  logic [63:0] qkn_word_cur;
  logic        dec_hd128;
  logic [2:0]  dec_gqa_r;
  logic        dec_gqa_two_pass;
  logic [2:0]  dec_batch_m_eff;
  logic [4:0]  dec_nqh;
  logic [3:0]  dec_nkvh;
  logic [15:0] dec_kvdn;
  logic        dec_w8m;
  logic [9:0]  dec_kblks;
  logic [14:0] dec_bpnb;
  logic [9:0]  dec_q_base;
  logic        dec_q_rem;
  logic [9:0]  dec_q_nblks;
  logic [6:0]  dec_kv_nblks;

  /* verilator lint_off UNUSEDSIGNAL */
  logic [7:0] unused_meta_bits;
  /* verilator lint_on UNUSEDSIGNAL */
  assign unused_meta_bits = {
    i_pv_done_evt[5:0],
    i_fa2_cmd_word[95:94]
  };

  // Stage-2 local synchronous reset register.
  // rtl-quality: allow sequential-block-without-reset -- Stage-2 synchronous reset register
  always_ff @(posedge i_clk) begin
    local_rst_n_q <= i_rst_n;
  end

  assign o_fa2_cmd_ready = rst_released_q && ((state_q == S_IDLE) || (state_q == S_CMD_RX));
  assign cmd_rx_fire     = i_fa2_cmd_valid && o_fa2_cmd_ready;
  assign sub_tx_fire     = sub_tx_active_q && i_fa2_sub_ready;
  assign pv_done_valid   = i_pv_done_evt[7];
  assign pv_done_err     = i_pv_done_evt[7] && i_pv_done_evt[6];
  assign any_sub_err     = i_fa2_sub_err || i_qkn_err || i_kvw_err || i_kvp_err || pv_done_err;

  assign is_r0_p0            = (cur_row_q == 3'd0) && (cur_kv_head_q == 4'd0) && (!cur_gqa_pass_q);
  assign is_r0_p0_unlock     = is_r0_p0 && r0_kvp_started_q;
  assign is_r0_p0_q_skip     = is_r0_p0 && r0_q_loaded_q;
  assign is_last_pass_of_row = (cur_kv_head_q == n_kv_heads_m1_q) &&
                               (cur_gqa_pass_q == gqa_two_pass_q);
  assign is_last_row         = (cur_row_q == batch_m_m1_q);
  assign qkn_last_row        = (qkn_row_idx_q == batch_m_m1_q);
  assign pass_emit_last      = is_last_row && is_last_pass_of_row;
  assign pass_do_p8_flush    = cmd_kv_write_en_q && (row_pos_q[2:0] == 3'd7) && (!cur_gqa_pass_q);

  assign pass_q_done_d   = pass_q_done_q   || i_q_load_done;
  assign pass_kvp_done_d = pass_kvp_done_q || i_kvp_done;
  assign pass_pv_done_d  = pass_pv_done_q  || pv_done_valid;
  assign pass_p8_done_d  = pass_p8_done_q  || i_kvw_done;
  assign pass_all_done   = pass_q_done_d && pass_kvp_done_d && pass_pv_done_d && pass_p8_done_d;

  // Compact S_DECODE static geometry & block-count pre-decode (zero DSPs).
  assign dec_hd128        = (cmd_geom_hd_q == 4'd8);
  assign dec_gqa_r        = (cmd_geom_gqa_q == 3'd0) ? 3'd1 : cmd_geom_gqa_q;
  assign dec_gqa_two_pass = (dec_gqa_r > 3'd4);
  assign dec_batch_m_eff  = (cmd_batch_m_q == 8'd0) ? 3'd1 :
                            ((cmd_batch_m_q > 8'd6) ? 3'd6 : cmd_batch_m_q[2:0]);
  assign dec_nqh          = dec_hd128 ? cmd_dim_n_q[11:7] : cmd_dim_n_q[10:6];
  assign dec_nkvh         = calc_n_kv_heads(dec_nqh, dec_gqa_r);
  assign dec_kvdn         = dec_hd128 ? {5'd0, dec_nkvh, 7'd0} : {6'd0, dec_nkvh, 6'd0};
  assign dec_w8m          = (cmd_wgt_fmt_q == airtllm_pkg::WGT_FMT_W_INT8);
  assign dec_kblks        = {1'b0, cmd_dim_k_q[15:7]} + {9'd0, (|cmd_dim_k_q[6:0])};
  assign dec_bpnb         = dec_w8m
                            ? {dec_kblks, 5'd1}
                            : {({3'd0, dec_kblks} + {dec_kblks, 3'd0}), 2'd0};
  assign dec_q_base       = dec_w8m ? cmd_dim_n_q[13:4] : cmd_dim_n_q[14:5];
  assign dec_q_rem        = (|cmd_dim_n_q[3:0]) || ((!dec_w8m) && cmd_dim_n_q[4]);
  assign dec_q_nblks      = dec_q_base + {9'd0, dec_q_rem};
  assign dec_kv_nblks     = (dec_hd128 && dec_w8m) ? {dec_nkvh, 3'd0} :
                            ((dec_hd128 || dec_w8m) ? {1'b0, dec_nkvh, 2'd0}
                                                    : {2'd0, dec_nkvh, 1'b0});

  // Single shared 32b adder for k_wgt_base_q (S_DECODE exit) and v_wgt_base_q (PREP_Q_GEMM).
  assign wgt_base_sel_v = (state_q == S_QKV_PREP);
  assign wgt_base_add_a = wgt_base_sel_v ? k_wgt_base_q : cmd_wgt_base_q;
  assign wgt_base_add_b = wgt_base_sel_v ? kv_wgt_beats_q : q_wgt_beats_q;
  assign wgt_base_sum   = wgt_base_add_a + wgt_base_add_b;

  // Unified Sub-GEMM Beat-0 trigger & word builder (Q, K, V projections).
  assign load_sub_b0_q = (state_q == S_DECODE) && (cmd_opcode_q == airtllm_pkg::OP_FA2_ATTN) &&
                         dec_started_q && (!cmd_skip_qkv_q) && (mul_step_q == MUL_STEPS);
  assign load_sub_b0_k = (state_q == S_QKV_PREP) && (prep_sub_q == PREP_Q_QKN) &&
                         qkn_busy_q && i_qkn_done && qkn_last_row;
  assign load_sub_b0_v = (state_q == S_QKV_PREP) && (prep_sub_q == PREP_K_QKN) &&
                         qkn_busy_q && i_qkn_done && qkn_last_row;
  assign load_sub_b0   = load_sub_b0_q || load_sub_b0_k || load_sub_b0_v;

  assign sub_beat0_word = {
    2'd0,
    cmd_row_base_q,
    cmd_pos_q[15:0],
    cmd_layer_idx_q,
    {5'd0, batch_m_eff_q},
    load_sub_b0_q ? cmd_dim_n_q : kv_dim_n_q,
    cmd_dim_k_q,
    13'd0,
    cmd_act_fmt_q,
    cmd_wgt_fmt_q,
    airtllm_pkg::OP_GEMM
  };

  // Static pipe_cfg_word builders (locked in #292/#293):
  // [0]=head_dim_128, [3:1]=active_heads, [7:4]=kv_head, [9:8]=gqa_pass, [10]=emit_tlast,
  // [14:11]=q_row_slot, [15]=q_half_off, [20:16]=q_head_base, [21]=gamma_bypass,
  // [22]=tail_ready, [23]=tail_unlock_only, [49:33]=n_hist_pages, [50]=sw_soft_rst.
  assign cfg_word_r0 = {
    45'd0,
    1'b0,
    cmd_pos_q[19:3],
    9'd0,
    1'b0,
    (!cmd_kv_write_en_q),
    1'b0,
    5'd0,
    1'b0,
    4'd0,
    r0_emit_last_q,
    2'd0,
    4'd0,
    r0_active_heads_q,
    head_dim_128_q
  };

  assign cfg_word_cur = {
    45'd0,
    1'b0,
    row_pos_q[19:3],
    9'd0,
    is_r0_p0_unlock,
    1'b1,
    1'b0,
    pass_q_head_base_q,
    1'b0,
    {1'b0, cur_row_q},
    pass_emit_last,
    {1'b0, cur_gqa_pass_q},
    cur_kv_head_q,
    pass_active_heads_q,
    head_dim_128_q
  };

  // Unified u_fa_kv_prefetch start word (S_QKV_PREP overlap vs S_ATTN_PASS normal pass).
  assign kvp_word_next = {
    3'd0,
    (state_q == S_QKV_PREP) ? cmd_pos_q[19:16] : row_pos_q[19:16],
    cmd_aux_base_q,
    cmd_kv_write_en_q,
    (state_q == S_QKV_PREP) ? r0_do_p8_flush_q : pass_do_p8_flush,
    head_dim_128_q,
    (state_q == S_QKV_PREP) ? 2'd0 : {1'b0, cur_gqa_pass_q},
    (state_q == S_QKV_PREP) ? 4'd0 : cur_kv_head_q,
    (state_q == S_QKV_PREP) ? cmd_pos_q[15:0] : row_pos_q[15:0]
  };

  // Unified u_fa_kv_writer start word for ATTN_TAIL_WR vs ATTN_PASS Page-8 flush.
  assign kvw_word_next = {
    28'd0,
    row_pos_q[19:16],
    (attn_sub_q == ATTN_TAIL_WR) ? cur_row_q[0] : 1'b0,
    (attn_sub_q == ATTN_TAIL_WR) ? v_row_slot_for(cur_row_q) : 4'd0,
    (attn_sub_q == ATTN_TAIL_WR) ? k_row_slot_for(cur_row_q) : 4'd0,
    (attn_sub_q == ATTN_TAIL_WR) ? n_kv_heads_q : cur_kv_head_q,
    row_pos_q[15:0],
    head_dim_128_q,
    (attn_sub_q == ATTN_TAIL_WR) ? KVW_MODE_TAIL : KVW_MODE_PAGE8
  };

  // u_fa_qkn_rope_eng start word builder (matches airtllm_fa_qkn_rope_eng_core.sv lines 906-918).
  always_comb begin
    logic [1:0] qkn_mode;
    logic       qkn_is_k;
    logic [4:0] qkn_n_heads;
    logic [3:0] qkn_bf16_slot;
    logic       qkn_bf16_half;
    if (prep_sub_q == PREP_Q_QKN) begin
      qkn_mode      = QKN_MODE_ROPE;
      qkn_is_k      = 1'b0;
      qkn_n_heads   = n_q_heads_q;
      qkn_bf16_slot = {1'b0, qkn_row_idx_q};
      qkn_bf16_half = 1'b0;
    end else if (prep_sub_q == PREP_K_QKN) begin
      qkn_mode      = QKN_MODE_ROPE;
      qkn_is_k      = 1'b1;
      qkn_n_heads   = {1'b0, n_kv_heads_q};
      qkn_bf16_slot = k_row_slot_for(qkn_row_idx_q);
      qkn_bf16_half = qkn_row_idx_q[0];
    end else begin
      qkn_mode      = QKN_MODE_V_COPY;
      qkn_is_k      = 1'b0;
      qkn_n_heads   = {1'b0, n_kv_heads_q};
      qkn_bf16_slot = v_row_slot_for(qkn_row_idx_q);
      qkn_bf16_half = qkn_row_idx_q[0];
    end
    qkn_word_cur = {
      18'd0,
      row_pos_q[19:16],
      qkn_bf16_half,
      row_pos_q[15:0],
      qkn_bf16_slot,
      qkn_row_idx_q,
      qkn_n_heads,
      gamma_slot_q,
      rope_theta_sel_q,
      head_dim_128_q,
      qkn_is_k,
      cmd_rope_en_q,
      cmd_qkn_en_q,
      qkn_mode
    };
  end

  // Control FSM and registered handshake pulse generation (Stage-2 local synchronous reset).
  always_ff @(posedge i_clk) begin
    if (!local_rst_n_q) begin
      state_q               <= S_IDLE;
      rst_released_q        <= 1'b0;
      cmd_rx_cnt_q          <= 2'd0;
      dec_started_q         <= 1'b0;
      mul_step_q            <= 4'd0;
      prep_sub_q            <= PREP_Q_GEMM;
      sub_tx_active_q       <= 1'b0;
      sub_tx_beat_q         <= 2'd0;
      sub_wait_done_q       <= 1'b0;
      qkn_busy_q            <= 1'b0;
      qkn_row_idx_q         <= 3'd0;
      r0_cfg_sent_q         <= 1'b0;
      r0_q_started_q        <= 1'b0;
      r0_q_loaded_q         <= 1'b0;
      r0_kvp_started_q      <= 1'b0;
      r0_kvp_done_q         <= 1'b0;
      r0_pv_done_q          <= 1'b0;
      attn_sub_q            <= ATTN_TAIL_WR;
      kvw_busy_q            <= 1'b0;
      tail_guard_q          <= 3'd0;
      cur_row_q             <= 3'd0;
      cur_kv_head_q         <= 4'd0;
      cur_gqa_pass_q        <= 1'b0;
      pass_q_done_q         <= 1'b0;
      pass_kvp_done_q       <= 1'b0;
      pass_pv_done_q        <= 1'b0;
      pass_p8_done_q        <= 1'b0;
      cmd_done_reg_q        <= 1'b0;
      cmd_err_reg_q         <= 1'b0;
      pipe_cfg_valid_reg_q  <= 1'b0;
      qkn_start_valid_reg_q <= 1'b0;
      kvw_start_valid_reg_q <= 1'b0;
      kvp_start_valid_reg_q <= 1'b0;
      q_load_start_reg_q    <= 1'b0;
      sw_soft_rst_reg_q     <= 1'b0;
    end else begin
      rst_released_q        <= 1'b1;
      cmd_done_reg_q        <= 1'b0;
      cmd_err_reg_q         <= 1'b0;
      pipe_cfg_valid_reg_q  <= 1'b0;
      qkn_start_valid_reg_q <= 1'b0;
      kvw_start_valid_reg_q <= 1'b0;
      kvp_start_valid_reg_q <= 1'b0;
      q_load_start_reg_q    <= 1'b0;
      sw_soft_rst_reg_q     <= 1'b0;

      // Track background overlap completions across S_QKV_PREP and S_ATTN_PASS.
      if (r0_q_started_q && i_q_load_done) begin
        r0_q_loaded_q <= 1'b1;
      end
      if (r0_kvp_started_q && i_kvp_done) begin
        r0_kvp_done_q <= 1'b1;
      end
      if (r0_kvp_started_q && pv_done_valid && (!pv_done_err)) begin
        r0_pv_done_q <= 1'b1;
      end

      case (state_q)
        S_IDLE: begin
          if (cmd_rx_fire) begin
            cmd_rx_cnt_q     <= 2'd1;
            dec_started_q    <= 1'b0;
            mul_step_q       <= 4'd0;
            r0_cfg_sent_q    <= 1'b0;
            r0_q_started_q   <= 1'b0;
            r0_q_loaded_q    <= 1'b0;
            r0_kvp_started_q <= 1'b0;
            r0_kvp_done_q    <= 1'b0;
            r0_pv_done_q     <= 1'b0;
            state_q          <= S_CMD_RX;
          end
        end

        S_CMD_RX: begin
          if (cmd_rx_fire) begin
            if (cmd_rx_cnt_q == 2'd3) begin
              cmd_rx_cnt_q <= 2'd0;
              state_q      <= S_DECODE;
            end else begin
              cmd_rx_cnt_q <= cmd_rx_cnt_q + 2'd1;
            end
          end
        end

        S_DECODE: begin
          if (any_sub_err) begin
            state_q <= S_ERR;
          end else if (cmd_opcode_q == airtllm_pkg::OP_LOAD_QKN_GAMMA) begin
            if (!dec_started_q) begin
              dec_started_q         <= 1'b1;
              pipe_cfg_valid_reg_q  <= 1'b1;
              qkn_start_valid_reg_q <= 1'b1;
            end else if (i_qkn_done) begin
              pipe_cfg_valid_reg_q <= 1'b1;
              cmd_done_reg_q       <= 1'b1;
              state_q              <= S_IDLE;
            end
          end else if (cmd_opcode_q == airtllm_pkg::OP_KV_ROLLBACK) begin
            if (!dec_started_q) begin
              dec_started_q         <= 1'b1;
              kvw_start_valid_reg_q <= 1'b1;
            end else if (i_kvw_done) begin
              cmd_done_reg_q <= 1'b1;
              state_q        <= S_IDLE;
            end
          end else if (cmd_opcode_q == airtllm_pkg::OP_FA2_ATTN) begin
            if (!dec_started_q) begin
              dec_started_q <= 1'b1;
              mul_step_q    <= 4'd0;
            end else if (cmd_skip_qkv_q) begin
              cur_row_q      <= 3'd0;
              cur_kv_head_q  <= 4'd0;
              cur_gqa_pass_q <= 1'b0;
              kvw_busy_q     <= 1'b0;
              attn_sub_q     <= cmd_kv_write_en_q ? ATTN_TAIL_WR : ATTN_PASS_CFG;
              state_q        <= S_ATTN_PASS;
            end else if (mul_step_q == MUL_STEPS) begin
              prep_sub_q      <= PREP_Q_GEMM;
              sub_tx_active_q <= 1'b1;
              sub_tx_beat_q   <= 2'd0;
              sub_wait_done_q <= 1'b0;
              qkn_busy_q      <= 1'b0;
              qkn_row_idx_q   <= 3'd0;
              state_q         <= S_QKV_PREP;
            end else begin
              mul_step_q <= mul_step_q + 4'd1;
            end
          end else begin
            state_q <= S_ERR;
          end
        end

        S_QKV_PREP: begin
          if (any_sub_err) begin
            sub_tx_active_q <= 1'b0;
            state_q         <= S_ERR;
          end else begin
            // Overlap Step A: pulse Row-0 Q-load 1 cycle after Row-0 pipe_cfg broadcast.
            if (r0_cfg_sent_q && (!r0_q_started_q)) begin
              q_load_start_reg_q <= 1'b1;
              r0_q_started_q     <= 1'b1;
            end

            // Overlap Step B: start Row-0 Pass-0 KV prefetch during K_QKN (or V_COPY) when
            // n_hist_pages > 0 and Row-0 Q is loaded (kv_bfp gates credit before tail tile!).
            if (r0_q_loaded_q && (!r0_kvp_started_q) && r0_has_hist_q &&
                ((prep_sub_q == PREP_K_QKN) || (prep_sub_q == PREP_V_COPY))) begin
              kvp_start_valid_reg_q <= 1'b1;
              r0_kvp_started_q      <= 1'b1;
            end

            case (prep_sub_q)
              PREP_Q_GEMM,
              PREP_K_GEMM,
              PREP_V_GEMM: begin
                if (sub_tx_fire) begin
                  if (sub_tx_beat_q == 2'd3) begin
                    sub_tx_active_q <= 1'b0;
                    sub_tx_beat_q   <= 2'd0;
                    sub_wait_done_q <= 1'b1;
                  end else begin
                    sub_tx_beat_q <= sub_tx_beat_q + 2'd1;
                  end
                end else if (sub_wait_done_q && i_fa2_sub_done) begin
                  sub_wait_done_q <= 1'b0;
                  qkn_row_idx_q   <= 3'd0;
                  qkn_busy_q      <= 1'b0;
                  if (prep_sub_q == PREP_Q_GEMM) begin
                    prep_sub_q <= PREP_Q_QKN;
                  end else if (prep_sub_q == PREP_K_GEMM) begin
                    prep_sub_q <= PREP_K_QKN;
                  end else begin
                    prep_sub_q <= PREP_V_COPY;
                  end
                end
              end

              PREP_Q_QKN,
              PREP_K_QKN,
              PREP_V_COPY: begin
                if (!qkn_busy_q) begin
                  qkn_start_valid_reg_q <= 1'b1;
                  qkn_busy_q            <= 1'b1;
                end else if (i_qkn_done) begin
                  qkn_busy_q <= 1'b0;
                  if (qkn_last_row) begin
                    if (prep_sub_q == PREP_Q_QKN) begin
                      // Broadcast Row-0 Pass-0 config right as Q_QKN completes -> starts Q load!
                      pipe_cfg_valid_reg_q <= 1'b1;
                      r0_cfg_sent_q        <= 1'b1;
                      prep_sub_q           <= PREP_K_GEMM;
                      sub_tx_active_q      <= 1'b1;
                      sub_tx_beat_q        <= 2'd0;
                      sub_wait_done_q      <= 1'b0;
                    end else if (prep_sub_q == PREP_K_QKN) begin
                      prep_sub_q      <= PREP_V_GEMM;
                      sub_tx_active_q <= 1'b1;
                      sub_tx_beat_q   <= 2'd0;
                      sub_wait_done_q <= 1'b0;
                    end else begin
                      cur_row_q      <= 3'd0;
                      cur_kv_head_q  <= 4'd0;
                      cur_gqa_pass_q <= 1'b0;
                      kvw_busy_q     <= 1'b0;
                      attn_sub_q     <= cmd_kv_write_en_q ? ATTN_TAIL_WR : ATTN_PASS_CFG;
                      state_q        <= S_ATTN_PASS;
                    end
                  end else begin
                    qkn_row_idx_q <= qkn_row_idx_q + 3'd1;
                  end
                end
              end

              default: begin
                state_q <= S_ERR;
              end
            endcase
          end
        end

        S_ATTN_PASS: begin
          if (any_sub_err) begin
            state_q <= S_ERR;
          end else begin
            case (attn_sub_q)
              ATTN_TAIL_WR: begin
                if (!kvw_busy_q) begin
                  kvw_start_valid_reg_q <= 1'b1;
                  kvw_busy_q            <= 1'b1;
                end else if (i_kvw_done) begin
                  kvw_busy_q   <= 1'b0;
                  tail_guard_q <= TAIL_GUARD_CYC;
                  attn_sub_q   <= ATTN_TAIL_WAIT;
                end
              end

              ATTN_TAIL_WAIT: begin
                if (tail_guard_q == 3'd0) begin
                  attn_sub_q <= ATTN_PASS_CFG;
                end else begin
                  tail_guard_q <= tail_guard_q - 3'd1;
                end
              end

              ATTN_PASS_CFG: begin
                // Row-0 Pass-0 overlap unlock vs fresh pass static config broadcast.
                pipe_cfg_valid_reg_q <= 1'b1;
                if (is_r0_p0_unlock) begin
                  if (pass_do_p8_flush) begin
                    kvw_start_valid_reg_q <= 1'b1;
                  end
                  pass_q_done_q   <= 1'b1;
                  pass_kvp_done_q <= r0_kvp_done_q || i_kvp_done;
                  pass_pv_done_q  <= r0_pv_done_q || pv_done_valid;
                  pass_p8_done_q  <= !pass_do_p8_flush;
                  attn_sub_q      <= ATTN_PASS_WAIT;
                end else begin
                  attn_sub_q <= ATTN_PASS_GO;
                end
              end

              ATTN_PASS_GO: begin
                // Launch Q load (unless Row-0 Pass-0 loaded), KV prefetch, and Page-8 flush.
                if (!is_r0_p0_q_skip) begin
                  q_load_start_reg_q <= 1'b1;
                  pass_q_done_q      <= 1'b0;
                end else begin
                  pass_q_done_q <= 1'b1;
                end
                kvp_start_valid_reg_q <= 1'b1;
                if (pass_do_p8_flush) begin
                  kvw_start_valid_reg_q <= 1'b1;
                end
                pass_kvp_done_q <= 1'b0;
                pass_pv_done_q  <= 1'b0;
                pass_p8_done_q  <= !pass_do_p8_flush;
                attn_sub_q      <= ATTN_PASS_WAIT;
              end

              ATTN_PASS_WAIT: begin
                pass_q_done_q   <= pass_q_done_d;
                pass_kvp_done_q <= pass_kvp_done_d;
                pass_pv_done_q  <= pass_pv_done_d;
                pass_p8_done_q  <= pass_p8_done_d;

                if (pass_all_done) begin
                  if (gqa_two_pass_q && (!cur_gqa_pass_q)) begin
                    cur_gqa_pass_q <= 1'b1;
                    attn_sub_q     <= ATTN_PASS_CFG;
                  end else if (cur_kv_head_q != n_kv_heads_m1_q) begin
                    cur_gqa_pass_q <= 1'b0;
                    cur_kv_head_q  <= cur_kv_head_q + 4'd1;
                    attn_sub_q     <= ATTN_PASS_CFG;
                  end else if (!is_last_row) begin
                    cur_gqa_pass_q <= 1'b0;
                    cur_kv_head_q  <= 4'd0;
                    cur_row_q      <= cur_row_q + 3'd1;
                    kvw_busy_q     <= 1'b0;
                    attn_sub_q     <= cmd_kv_write_en_q ? ATTN_TAIL_WR : ATTN_PASS_CFG;
                  end else begin
                    cmd_done_reg_q <= 1'b1;
                    state_q        <= S_IDLE;
                  end
                end
              end

              default: begin
                state_q <= S_ERR;
              end
            endcase
          end
        end

        S_ERR: begin
          cmd_done_reg_q <= 1'b1;
          cmd_err_reg_q  <= 1'b1;
          state_q        <= S_IDLE;
        end

        default: begin
          state_q <= S_ERR;
        end
      endcase
    end
  end

  // Reset-free command capture, zero-DSP stride precompute, and registered output words.
  // rtl-quality: allow sequential-block-without-reset -- reset-free cmd & start-word datapath
  always_ff @(posedge i_clk) begin
    // Capture 4-beat 96b command from u_tile_cmd_fsm.
    if ((state_q == S_IDLE) && cmd_rx_fire) begin
      cmd_opcode_q      <= i_fa2_cmd_word[4:0];
      cmd_wgt_fmt_q     <= i_fa2_cmd_word[6:5];
      cmd_act_fmt_q     <= i_fa2_cmd_word[8:7];
      cmd_qkn_en_q      <= i_fa2_cmd_word[10];
      cmd_rope_en_q     <= i_fa2_cmd_word[11];
      cmd_kv_write_en_q <= i_fa2_cmd_word[12];
      cmd_skip_qkv_q    <= i_fa2_cmd_word[19];
      cmd_dim_k_q       <= i_fa2_cmd_word[37:22];
      cmd_dim_n_q       <= i_fa2_cmd_word[53:38];
      cmd_batch_m_q     <= i_fa2_cmd_word[61:54];
      cmd_layer_idx_q   <= i_fa2_cmd_word[69:62];
      cmd_pos_q[15:0]   <= i_fa2_cmd_word[85:70];
      cmd_row_base_q    <= i_fa2_cmd_word[93:86];
    end else if ((state_q == S_CMD_RX) && cmd_rx_fire) begin
      case (cmd_rx_cnt_q)
        2'd1: begin
          cmd_wgt_base_q     <= i_fa2_cmd_word[31:0];
          cmd_aux_base_q     <= i_fa2_cmd_word[63:32];
          cmd_kv_len_q[15:0] <= i_fa2_cmd_word[79:64];
        end
        2'd2: begin
          cmd_tscale_q        <= i_fa2_cmd_word[31:0];
          cmd_geom_hd_q       <= i_fa2_cmd_word[39:36];
          cmd_geom_gqa_q      <= i_fa2_cmd_word[42:40];
          cmd_geom_theta_q    <= i_fa2_cmd_word[56:55];
          cmd_geom_gslot_q    <= i_fa2_cmd_word[61:57];
          cmd_pos_q[19:16]    <= i_fa2_cmd_word[67:64];
          cmd_kv_len_q[19:16] <= i_fa2_cmd_word[71:68];
        end
        default: begin
          rms_eps_reg_q   <= i_fa2_cmd_word[31:0];
          kv_stride_reg_q <= i_fa2_cmd_word[63:32];
        end
      endcase
    end

    // Unified Sub-GEMM Beat-0 capture & cur_wgt_base_q staging (Q/K/V).
    if (load_sub_b0) begin
      sub_tx_word_q  <= sub_beat0_word;
      cur_wgt_base_q <= load_sub_b0_q ? cmd_wgt_base_q
                        : (load_sub_b0_k ? k_wgt_base_q : v_wgt_base_q);
    end else if ((state_q == S_QKV_PREP) && sub_tx_fire && (sub_tx_beat_q != 2'd3) &&
                 ((prep_sub_q == PREP_Q_GEMM) || (prep_sub_q == PREP_K_GEMM) ||
                  (prep_sub_q == PREP_V_GEMM))) begin
      sub_tx_word_q[95:94] <= sub_tx_beat_q + 2'd1;
      sub_tx_word_q[93:32] <= 62'd0;
      case (sub_tx_beat_q)
        2'd0:    sub_tx_word_q[31:0] <= cur_wgt_base_q;
        2'd1:    sub_tx_word_q[31:0] <= cmd_tscale_q;
        default: sub_tx_word_q[31:0] <= 32'd0;
      endcase
    end

    // Decode geometry & zero-DSP 10-cycle shift-add weight base precompute.
    if (state_q == S_DECODE) begin
      if ((cmd_opcode_q == airtllm_pkg::OP_LOAD_QKN_GAMMA) && (!dec_started_q)) begin
        pipe_cfg_word_reg_q  <= {74'd0, 1'b1, 21'd0};
        qkn_start_word_reg_q <= {51'd0, cmd_aux_base_q[10:0], QKN_MODE_GAMMA};
      end else if ((cmd_opcode_q == airtllm_pkg::OP_LOAD_QKN_GAMMA) && i_qkn_done) begin
        pipe_cfg_word_reg_q <= 96'd0;
      end else if ((cmd_opcode_q == airtllm_pkg::OP_KV_ROLLBACK) && (!dec_started_q)) begin
        kvw_start_word_reg_q <= {
          28'd0,
          cmd_kv_len_q[19:16],
          13'd0,
          cmd_kv_len_q[15:0],
          1'b0,
          KVW_MODE_ROLLBACK
        };
      end else if (cmd_opcode_q == airtllm_pkg::OP_FA2_ATTN) begin
        if (!dec_started_q) begin
          head_dim_128_q    <= dec_hd128;
          gqa_two_pass_q    <= dec_gqa_two_pass;
          r0_active_heads_q <= dec_gqa_two_pass ? 3'd4 : dec_gqa_r;
          p1_active_heads_q <= dec_gqa_r - 3'd4;
          r0_emit_last_q    <= (dec_batch_m_eff == 3'd1) && (dec_nkvh == 4'd1) &&
                               (!dec_gqa_two_pass);
          r0_do_p8_flush_q  <= cmd_kv_write_en_q && (cmd_pos_q[2:0] == 3'd7);
          r0_has_hist_q     <= (cmd_pos_q[19:3] != 17'd0);
          rope_theta_sel_q  <= cmd_geom_theta_q;
          gamma_slot_q      <= cmd_geom_gslot_q;
          n_q_heads_q       <= (dec_nqh == 5'd0) ? 5'd1 : dec_nqh;
          n_kv_heads_q      <= dec_nkvh;
          n_kv_heads_m1_q   <= dec_nkvh - 4'd1;
          kv_dim_n_q        <= dec_kvdn;
          batch_m_eff_q     <= dec_batch_m_eff;
          batch_m_m1_q      <= dec_batch_m_eff - 3'd1;
          mul_mcand_q       <= {17'd0, dec_bpnb};
          mul_q_nblks_q     <= dec_q_nblks;
          mul_kv_nblks_q    <= dec_kv_nblks;
          q_wgt_beats_q     <= 32'd0;
          kv_wgt_beats_q    <= 32'd0;
        end else if (cmd_skip_qkv_q) begin
          row_pos_q           <= cmd_pos_q;
          pass_q_head_base_q  <= 5'd0;
          pass_active_heads_q <= r0_active_heads_q;
        end else if (mul_step_q < MUL_STEPS) begin
          if (mul_q_nblks_q[0]) begin
            q_wgt_beats_q <= q_wgt_beats_q + mul_mcand_q;
          end
          if (mul_kv_nblks_q[0]) begin
            kv_wgt_beats_q <= kv_wgt_beats_q + mul_mcand_q;
          end
          mul_mcand_q    <= {mul_mcand_q[30:0], 1'b0};
          mul_q_nblks_q  <= {1'b0, mul_q_nblks_q[9:1]};
          mul_kv_nblks_q <= {1'b0, mul_kv_nblks_q[6:1]};
        end else if (mul_step_q == MUL_STEPS) begin
          k_wgt_base_q <= wgt_base_sum;
        end
      end
    end

    // QKN+RoPE start words, v_wgt_base_q shared add, row_pos_q step, and overlap words.
    if (state_q == S_QKV_PREP) begin
      if ((prep_sub_q == PREP_Q_GEMM) && (sub_tx_beat_q == 2'd0)) begin
        v_wgt_base_q <= wgt_base_sum;
      end

      if (r0_q_loaded_q && (!r0_kvp_started_q) && r0_has_hist_q &&
          ((prep_sub_q == PREP_K_QKN) || (prep_sub_q == PREP_V_COPY))) begin
        kvp_start_word_reg_q <= kvp_word_next;
      end

      if ((prep_sub_q == PREP_Q_GEMM) || (prep_sub_q == PREP_K_GEMM) ||
          (prep_sub_q == PREP_V_GEMM)) begin
        if (sub_wait_done_q && i_fa2_sub_done) begin
          row_pos_q <= cmd_pos_q;
        end
      end else begin
        if (!qkn_busy_q) begin
          qkn_start_word_reg_q <= qkn_word_cur;
        end else if (i_qkn_done) begin
          if (qkn_last_row) begin
            if (prep_sub_q == PREP_Q_QKN) begin
              pipe_cfg_word_reg_q <= cfg_word_r0;
            end else if (prep_sub_q == PREP_V_COPY) begin
              row_pos_q           <= cmd_pos_q;
              pass_q_head_base_q  <= 5'd0;
              pass_active_heads_q <= r0_active_heads_q;
            end
          end else begin
            row_pos_q <= row_pos_q + 20'd1;
          end
        end
      end
    end

    // Attention pass config, running pass cursors, KV writer, and KV prefetch start words.
    if (state_q == S_ATTN_PASS) begin
      if ((attn_sub_q == ATTN_TAIL_WR) && (!kvw_busy_q)) begin
        kvw_start_word_reg_q <= kvw_word_next;
      end else if (attn_sub_q == ATTN_PASS_CFG) begin
        pipe_cfg_word_reg_q <= cfg_word_cur;
        if (is_r0_p0_unlock && pass_do_p8_flush) begin
          kvw_start_word_reg_q <= kvw_word_next;
        end
      end else if (attn_sub_q == ATTN_PASS_GO) begin
        kvp_start_word_reg_q <= kvp_word_next;
        if (pass_do_p8_flush) begin
          kvw_start_word_reg_q <= kvw_word_next;
        end
      end else if ((attn_sub_q == ATTN_PASS_WAIT) && pass_all_done) begin
        if (gqa_two_pass_q && (!cur_gqa_pass_q)) begin
          pass_q_head_base_q  <= pass_q_head_base_q + {2'd0, pass_active_heads_q};
          pass_active_heads_q <= p1_active_heads_q;
        end else if (cur_kv_head_q != n_kv_heads_m1_q) begin
          pass_q_head_base_q  <= pass_q_head_base_q + {2'd0, pass_active_heads_q};
          pass_active_heads_q <= r0_active_heads_q;
        end else if (!is_last_row) begin
          row_pos_q           <= row_pos_q + 20'd1;
          pass_q_head_base_q  <= 5'd0;
          pass_active_heads_q <= r0_active_heads_q;
        end
      end
    end
  end

  // Pure wire-out assignments from registered FFs.
  assign o_fa2_cmd_done_q    = cmd_done_reg_q;
  assign o_fa2_cmd_err_q     = cmd_err_reg_q;
  assign o_fa2_sub_valid     = sub_tx_active_q;
  assign o_fa2_sub_word      = sub_tx_word_q;
  assign o_pipe_cfg_valid_q  = pipe_cfg_valid_reg_q;
  assign o_pipe_cfg_word_q   = pipe_cfg_word_reg_q;
  assign o_qkn_start_valid_q = qkn_start_valid_reg_q;
  assign o_qkn_start_word_q  = qkn_start_word_reg_q;
  assign o_rms_eps_fp32_q    = rms_eps_reg_q;
  assign o_sw_soft_rst_q     = sw_soft_rst_reg_q;
  assign o_kvw_start_valid_q = kvw_start_valid_reg_q;
  assign o_kvw_start_word_q  = kvw_start_word_reg_q;
  assign o_kv_base_beat_q    = cmd_aux_base_q;
  assign o_kv_head_stride_q  = kv_stride_reg_q;
  assign o_kvp_start_valid_q = kvp_start_valid_reg_q;
  assign o_kvp_start_word_q  = kvp_start_word_reg_q;
  assign o_q_load_start_q    = q_load_start_reg_q;
endmodule
