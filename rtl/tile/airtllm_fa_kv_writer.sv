// 5-state one-hot FA-2 KV writer: direct 128b emitter with single shared 32b address adder.
// RTL_STRUCTURE: behavioral
// RTL_CHILD_INSTANCE_SITES: 0
module airtllm_fa_kv_writer (
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic         i_clk,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic         i_rst_n,
  // Registered 64b start command and static KV base beat from u_fa_macro_fsm
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         i_kvw_start_valid,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic [63:0]  i_kvw_start_word,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic [31:0]  i_kv_base_beat,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic [31:0]  i_kv_head_stride_beats,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         i_sw_soft_rst,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         o_kvw_done_q,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         o_kvw_err_q,
  // 128b Page-8 SoA 1+4 flush stream from u_fa2_kv_bfp
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         s_axis_page8_wr_tvalid,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         s_axis_page8_wr_tready,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic [127:0] s_axis_page8_wr_tdata,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         s_axis_page8_wr_tlast,
  // Subordinate Q read request from u_fa2_qk_dot (2:1 muxed onto shared o_bf16_qkv_rd)
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         i_q_bf16_rd_en,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic [11:0]  i_q_bf16_rd_addr,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [127:0] o_q_bf16_rd_data,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         o_q_bf16_rd_valid,
  // Shared BF16 Q/K/V read port to u_act_ram (2-cycle DOA_REG=1 latency)
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         o_bf16_qkv_rd_en,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [11:0]  o_bf16_qkv_rd_addr,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic [127:0] i_bf16_qkv_rd_data,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         i_bf16_qkv_rd_valid,
  // Native 128b KV DDR write stream to u_tile_mem_mux (4x128b per 512b beat; len = 512b count)
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         o_kv_wr_valid,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         i_kv_wr_ready,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [31:0]  o_kv_wr_beat,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [5:0]   o_kv_wr_len,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [127:0] o_kv_wr_data,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         o_kv_wr_last
);
  // Start-word mode encoding in i_kvw_start_word[1:0].
  localparam bit [1:0]  KVW_MODE_TAIL     = 2'd0;
  localparam bit [1:0]  KVW_MODE_PAGE8    = 2'd1;
  localparam bit [1:0]  KVW_MODE_ROLLBACK = 2'd2;

  // 8K headroom (1024 pages = 8,192+32 tok/head), 16 KiB Mode-A aligned.
  localparam bit [31:0] HEAD_STRIDE_D128  = 32'd41216;
  localparam bit [31:0] HEAD_STRIDE_D64   = 32'd20736;
  localparam bit [31:0] PAGE_BASE_OFF_U32 = 32'd256;
  localparam bit [5:0]  TAIL_LEN_D128     = 6'd8;
  localparam bit [5:0]  TAIL_LEN_D64      = 6'd4;
  localparam bit [5:0]  PAGE_LEN_D128     = 6'd40;
  localparam bit [5:0]  PAGE_LEN_D64      = 6'd20;

  // Stage-2 local synchronous reset leaf (no keep/equiv lock for threshold-16 CLB packing).
  (* CLOCK_BUFFER_TYPE = "NONE", shreg_extract = "no" *)
  logic local_rst_n_q;

  logic rst_released_q;

  // 5-state one-hot fa_kv_writer_fsm.
  typedef enum logic [2:0] {
    S_IDLE      = 3'd0,
    S_TAIL_WR   = 3'd1,
    S_PAGE8_WR  = 3'd2,
    S_WAIT_DONE = 3'd3,
    S_ERR       = 3'd4
  } kvw_state_e;

  (* fsm_encoding = "one_hot" *)
  kvw_state_e state_q;
  kvw_state_e state_d;

  // Minimal control registers on Stage-2 local_rst_n_q + synchronous soft-clear.
  logic       kvw_done_reg_q;
  logic       kvw_err_reg_q;
  logic       wr_valid_q;
  logic       tail_rd_en_q;
  logic       page_off_pend_q;

  // Latched start parameters, down-counters, and single-adder DDR address regs (reset-free).
  (* direct_reset = "no", extract_reset = "no" *)
  logic [3:0]   k_row_slot_q;
  (* direct_reset = "no", extract_reset = "no" *)
  logic [3:0]   v_row_slot_q;
  (* direct_reset = "no", extract_reset = "no" *)
  logic         head_dim_128_q;
  (* direct_reset = "no", extract_reset = "no" *)
  logic [31:0]  kv_head_stride_q;
  (* direct_reset = "no", extract_reset = "no" *)
  logic [20:0]  page_off_hi_q;
  (* direct_reset = "no", extract_reset = "no" *)
  logic [4:0]   tail_rd_base_hi_q;
  (* direct_reset = "no", extract_reset = "no" *)
  logic [11:0]  tail_rd_addr_q;
  (* direct_reset = "no", extract_reset = "no" *)
  logic [3:0]   tail_beat_cnt_q;
  (* direct_reset = "no", extract_reset = "no" *)
  logic         tail_beat_last_q;
  (* direct_reset = "no", extract_reset = "no" *)
  logic         tail_rd_inflight_q;
  (* direct_reset = "no", extract_reset = "no" *)
  logic         tail_v_phase_q;
  (* direct_reset = "no", extract_reset = "no" *)
  logic         tail_rd_busy_q;
  (* direct_reset = "no", extract_reset = "no" *)
  logic [3:0]   head_rem_q;
  (* direct_reset = "no", extract_reset = "no" *)
  logic         head_last_q;
  (* direct_reset = "no", extract_reset = "no" *)
  logic [3:0]   head_stride_rem_q;
  (* direct_reset = "no", extract_reset = "no" *)
  logic [7:0]   wr_sub_rem_q;
  (* direct_reset = "no", extract_reset = "no" *)
  logic         wr_sub_last_q;
  (* direct_reset = "no", extract_reset = "no" *)
  logic         p8_last_seen_q;
  (* direct_reset = "no", extract_reset = "no" *)
  logic [31:0]  wr_beat_q;
  (* direct_reset = "no", extract_reset = "no" *)
  logic [5:0]   wr_len_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [127:0] wr_data_q;
  (* direct_reset = "no", extract_reset = "no" *)
  logic         wr_last_q;

  // Combinational helpers.
  logic        wr_ready_int;
  logic        wr_fire;
  logic        p8_fire;
  logic        p8_beat_last;
  logic        tail_rd_issue;
  logic        tail_next_head;
  logic        addr_step_en;
  logic        kvw_owns_bf16_rd;
  logic        start_is_page8;
  logic        start_is_tail;
  logic [16:0] init_p_idx;
  logic [19:0] init_p_x5;
  logic [7:0]  init_tail_off;
  logic [31:0] addr_add_a;
  logic [31:0] addr_add_b;
  logic [31:0] addr_add_sum;

  /* verilator lint_off UNUSEDSIGNAL */
  logic [27:0] start_word_unused;
  /* verilator lint_on UNUSEDSIGNAL */

  assign start_word_unused = i_kvw_start_word[63:36];

  // Stage-2 local synchronous reset register.
  // rtl-quality: allow sequential-block-without-reset -- Stage-2 synchronous reset register
  always_ff @(posedge i_clk) begin
    local_rst_n_q <= i_rst_n;
  end

  assign wr_ready_int   = (!wr_valid_q) || i_kv_wr_ready;
  assign wr_fire        = wr_valid_q && i_kv_wr_ready;
  assign start_is_tail  = (i_kvw_start_word[1:0] == KVW_MODE_TAIL);
  assign start_is_page8 = (i_kvw_start_word[1:0] == KVW_MODE_PAGE8);

  // Compact page/tail offset terms and single shared 32-bit beat-address adder.
  assign init_p_idx    = {i_kvw_start_word[35:32], i_kvw_start_word[18:6]};
  assign init_p_x5     = {3'd0, init_p_idx} + {1'b0, init_p_idx, 2'd0};
  assign init_tail_off = i_kvw_start_word[2]
                         ? {i_kvw_start_word[7:3], 3'd0}
                         : {1'b0, i_kvw_start_word[7:3], 2'd0};

  assign tail_next_head = (state_q == S_TAIL_WR) && wr_fire && wr_last_q && (!head_last_q);
  assign addr_add_a     = (state_q == S_IDLE) ? i_kv_base_beat : wr_beat_q;
  assign addr_add_b     = (state_q == S_IDLE)
                          ? (start_is_page8 ? PAGE_BASE_OFF_U32 : {24'd0, init_tail_off})
                          : (page_off_pend_q ? {9'd0, page_off_hi_q, 2'd0} : kv_head_stride_q);
  assign addr_add_sum   = addr_add_a + addr_add_b;
  assign addr_step_en   = ((state_q == S_IDLE) && i_kvw_start_valid &&
                           (start_is_tail || start_is_page8)) ||
                          tail_next_head ||
                          ((state_q == S_PAGE8_WR) &&
                           (page_off_pend_q || (head_stride_rem_q != 4'd0)));

  // Direct 128b Page-8 stream ready gated by rst_released_q and output backpressure.
  assign s_axis_page8_wr_tready = rst_released_q && (!i_sw_soft_rst) &&
                                  (state_q == S_PAGE8_WR) && (head_stride_rem_q == 4'd0) &&
                                  (!p8_last_seen_q) && wr_ready_int;
  assign p8_fire                = s_axis_page8_wr_tvalid && s_axis_page8_wr_tready;
  assign p8_beat_last           = s_axis_page8_wr_tlast || wr_sub_last_q;

  // Tail BF16 read pace: 1 beat in flight at a time while output register will be free.
  assign tail_rd_issue = (state_q == S_TAIL_WR) && tail_rd_busy_q && wr_ready_int &&
                         (!tail_rd_inflight_q);

  // 2:1 shared BF16 read port mux (u_fa_kv_writer owns during S_TAIL_WR, else u_fa2_qk_dot).
  assign kvw_owns_bf16_rd   = (state_q == S_TAIL_WR);
  assign o_bf16_qkv_rd_en   = kvw_owns_bf16_rd ? tail_rd_en_q : i_q_bf16_rd_en;
  assign o_bf16_qkv_rd_addr = kvw_owns_bf16_rd ? tail_rd_addr_q : i_q_bf16_rd_addr;
  assign o_q_bf16_rd_data   = i_bf16_qkv_rd_data;
  assign o_q_bf16_rd_valid  = (!kvw_owns_bf16_rd) && i_bf16_qkv_rd_valid;

  // Next-state logic for 5-state one-hot KV writer FSM.
  always_comb begin
    state_d = state_q;
    case (state_q)
      S_IDLE: begin
        if (i_kvw_start_valid) begin
          case (i_kvw_start_word[1:0])
            KVW_MODE_TAIL:     state_d = S_TAIL_WR;
            KVW_MODE_PAGE8:    state_d = S_PAGE8_WR;
            KVW_MODE_ROLLBACK: state_d = S_WAIT_DONE;
            default:           state_d = S_ERR;
          endcase
        end
      end

      S_TAIL_WR: begin
        if (wr_fire && wr_last_q && head_last_q) begin
          state_d = S_WAIT_DONE;
        end
      end

      S_PAGE8_WR: begin
        if (wr_fire && wr_last_q) begin
          state_d = S_WAIT_DONE;
        end
      end

      S_WAIT_DONE: begin
        if (!wr_valid_q) begin
          state_d = S_IDLE;
        end
      end

      S_ERR: begin
        if (i_kvw_start_valid) begin
          state_d = S_IDLE;
        end
      end

      default: begin
        state_d = S_ERR;
      end
    endcase
  end

  // Minimal control registers on Stage-2 local_rst_n_q (separate synchronous soft-clear).
  always_ff @(posedge i_clk) begin
    if (!local_rst_n_q) begin
      rst_released_q  <= 1'b0;
      state_q         <= S_IDLE;
      kvw_done_reg_q  <= 1'b0;
      kvw_err_reg_q   <= 1'b0;
      wr_valid_q      <= 1'b0;
      tail_rd_en_q    <= 1'b0;
      page_off_pend_q <= 1'b0;
    end else if (i_sw_soft_rst) begin
      rst_released_q  <= 1'b0;
      state_q         <= S_IDLE;
      kvw_done_reg_q  <= 1'b0;
      kvw_err_reg_q   <= 1'b0;
      wr_valid_q      <= 1'b0;
      tail_rd_en_q    <= 1'b0;
      page_off_pend_q <= 1'b0;
    end else begin
      rst_released_q <= 1'b1;
      state_q        <= state_d;
      kvw_done_reg_q <= (state_q == S_WAIT_DONE) && (!wr_valid_q);
      kvw_err_reg_q  <= (state_d == S_ERR);
      tail_rd_en_q   <= tail_rd_issue;

      if (wr_fire) begin
        wr_valid_q <= 1'b0;
      end

      case (state_q)
        S_IDLE: begin
          if (i_kvw_start_valid) begin
            page_off_pend_q <= start_is_page8;
          end
        end

        S_TAIL_WR: begin
          if (i_bf16_qkv_rd_valid) begin
            wr_valid_q <= 1'b1;
          end
        end

        S_PAGE8_WR: begin
          if (page_off_pend_q) begin
            page_off_pend_q <= 1'b0;
          end
          if (p8_fire) begin
            wr_valid_q <= 1'b1;
          end
        end

        default: begin
          page_off_pend_q <= 1'b0;
        end
      endcase
    end
  end

  // Reset-free datapath: counters, direct 128b write register, and single-adder DDR stepping.
  // rtl-quality: allow sequential-block-without-reset -- reset-free KV write emitter datapath
  always_ff @(posedge i_clk) begin
    if ((state_q == S_IDLE) && i_kvw_start_valid) begin
      head_dim_128_q     <= i_kvw_start_word[2];
      k_row_slot_q       <= i_kvw_start_word[26:23];
      v_row_slot_q       <= i_kvw_start_word[30:27];
      tail_rd_base_hi_q  <= {1'b0, i_kvw_start_word[31], 3'd0};
      kv_head_stride_q   <= (i_kv_head_stride_beats != 32'd0)
                            ? i_kv_head_stride_beats
                            : (i_kvw_start_word[2] ? HEAD_STRIDE_D128 : HEAD_STRIDE_D64);
      page_off_hi_q      <= i_kvw_start_word[2] ? {init_p_x5, 1'b0} : {1'b0, init_p_x5};
      tail_beat_cnt_q    <= 4'd0;
      tail_beat_last_q   <= 1'b0;
      tail_rd_inflight_q <= 1'b0;
      tail_v_phase_q     <= 1'b0;
      tail_rd_busy_q     <= 1'b1;
      head_rem_q         <= (i_kvw_start_word[22:19] == 4'd0)
                            ? 4'd0 : (i_kvw_start_word[22:19] - 4'd1);
      head_last_q        <= (i_kvw_start_word[22:19] <= 4'd1);
      head_stride_rem_q  <= start_is_page8 ? i_kvw_start_word[22:19] : 4'd0;
      wr_sub_rem_q       <= start_is_page8
                            ? (i_kvw_start_word[2] ? 8'd159 : 8'd79)
                            : (i_kvw_start_word[2] ? 8'd31 : 8'd15);
      wr_sub_last_q      <= 1'b0;
      p8_last_seen_q     <= 1'b0;

      if (start_is_tail) begin
        wr_len_q <= i_kvw_start_word[2] ? TAIL_LEN_D128 : TAIL_LEN_D64;
      end else if (start_is_page8) begin
        wr_len_q <= i_kvw_start_word[2] ? PAGE_LEN_D128 : PAGE_LEN_D64;
      end
    end

    if (addr_step_en) begin
      wr_beat_q <= addr_add_sum;
    end

    if (state_q == S_TAIL_WR) begin
      if (tail_rd_issue) begin
        tail_rd_inflight_q <= 1'b1;
        tail_rd_addr_q     <= {
          tail_v_phase_q ? v_row_slot_q : k_row_slot_q,
          tail_rd_base_hi_q[4:1],
          head_dim_128_q ? tail_beat_cnt_q[3] : tail_rd_base_hi_q[0],
          tail_beat_cnt_q[2:0]
        };
      end

      if (i_bf16_qkv_rd_valid) begin
        tail_rd_inflight_q <= 1'b0;
        wr_data_q          <= i_bf16_qkv_rd_data;
        wr_last_q          <= wr_sub_last_q;
        wr_sub_rem_q       <= wr_sub_rem_q - 8'd1;
        wr_sub_last_q      <= (wr_sub_rem_q == 8'd1);
        if (tail_beat_last_q) begin
          tail_beat_cnt_q  <= 4'd0;
          tail_beat_last_q <= 1'b0;
          if (!tail_v_phase_q) begin
            tail_v_phase_q <= 1'b1;
          end else begin
            tail_rd_busy_q <= 1'b0;
          end
        end else begin
          tail_beat_cnt_q  <= tail_beat_cnt_q + 4'd1;
          tail_beat_last_q <= (tail_beat_cnt_q == (head_dim_128_q ? 4'd14 : 4'd6));
        end
      end

      if (wr_fire && wr_last_q) begin
        wr_sub_rem_q   <= head_dim_128_q ? 8'd31 : 8'd15;
        wr_sub_last_q  <= 1'b0;
        tail_v_phase_q <= 1'b0;
        if (!head_last_q) begin
          head_rem_q        <= head_rem_q - 4'd1;
          head_last_q       <= (head_rem_q == 4'd1);
          tail_rd_busy_q    <= 1'b1;
          tail_rd_base_hi_q <= tail_rd_base_hi_q + (head_dim_128_q ? 5'd2 : 5'd1);
        end
      end
    end

    if (state_q == S_PAGE8_WR) begin
      if ((!page_off_pend_q) && (head_stride_rem_q != 4'd0)) begin
        head_stride_rem_q <= head_stride_rem_q - 4'd1;
      end
      if (p8_fire) begin
        wr_data_q     <= s_axis_page8_wr_tdata;
        wr_last_q     <= p8_beat_last;
        wr_sub_rem_q  <= wr_sub_rem_q - 8'd1;
        wr_sub_last_q <= (wr_sub_rem_q == 8'd1);
        if (p8_beat_last) begin
          p8_last_seen_q <= 1'b1;
        end
      end
    end
  end

  assign o_kvw_done_q  = kvw_done_reg_q;
  assign o_kvw_err_q   = kvw_err_reg_q;
  assign o_kv_wr_valid = wr_valid_q;
  assign o_kv_wr_beat  = wr_beat_q;
  assign o_kv_wr_len   = wr_len_q;
  assign o_kv_wr_data  = wr_data_q;
  assign o_kv_wr_last  = wr_last_q;
endmodule
