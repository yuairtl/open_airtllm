// Credit-driven 5-state lookahead KV prefetcher issuing Page-8 SoA 1+4 and BF16 tail reads.
// RTL_STRUCTURE: behavioral
// RTL_CHILD_INSTANCE_SITES: 0
module airtllm_fa_kv_prefetch (
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic        i_clk,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic        i_rst_n,
  // Registered 64b start command from u_fa_macro_fsm
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic        i_kvp_start_valid,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic [63:0] i_kvp_start_word,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic [31:0] i_kv_head_stride_beats,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic        o_kvp_done_q,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic        o_kvp_err_q,
  // Static KV base beat from u_fa_macro_fsm pipe config
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic        i_pipe_cfg_valid,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic [95:0] i_pipe_cfg_word,
  // Credit and accepted-beat feedback from u_fa2_kv_bfp
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic [7:0]  i_fifo_credit,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic        i_kv_beat_accepted,
  // Tile descriptor output stream to u_fa2_kv_bfp
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic        o_tile_desc_valid,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic        i_tile_desc_ready,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [31:0] o_tile_desc_word,
  // 96b native memory read request port to u_tile_mem_mux
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic        o_fa2_mem_req_valid,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic        i_fa2_mem_req_ready,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [95:0] o_fa2_mem_req_pkt
);
  // 8K headroom (1024 pages = 8,192+32 tok/head), 16 KiB Mode-A aligned.
  localparam bit [31:0] HEAD_STRIDE_D128 = 32'd41216;
  localparam bit [31:0] HEAD_STRIDE_D64  = 32'd20736;
  localparam bit [31:0] PAGE_BASE_OFFSET = 32'd256;
  localparam bit [4:0]  PAGE_BEATS_D128  = 5'd20;
  localparam bit [4:0]  PAGE_BEATS_D64   = 5'd10;
  localparam bit [4:0]  TAIL_KV_D128     = 5'd8;
  localparam bit [4:0]  TAIL_KV_D64      = 5'd4;

  // Stage-2 local synchronous reset leaf (no keep/equiv lock for threshold-16 CLB packing).
  (* CLOCK_BUFFER_TYPE = "NONE", shreg_extract = "no" *)
  logic local_rst_n_q;

  // 5-state one-hot lookahead KV prefetch FSM.
  typedef enum logic [2:0] {
    S_IDLE        = 3'd0,
    S_KVPT_LKP    = 3'd1,
    S_CREDIT_WAIT = 3'd2,
    S_ISSUE_KV    = 3'd3,
    S_ERR         = 3'd4
  } kvp_state_e;

  (* fsm_encoding = "one_hot" *)
  kvp_state_e state_q;
  kvp_state_e state_d;

  logic       kvp_done_reg_q;
  logic       kvp_err_reg_q;
  logic       req_valid_q;
  logic       desc_valid_q;
  logic [8:0] inflight_beats_q;
  (* direct_reset = "no", extract_reset = "no" *)
  logic       cfg_sw_soft_rst_q;

  // Latched pass parameters & pre-decoded static masks/flags (reset-free).
  (* direct_reset = "no", extract_reset = "no" *)
  logic [16:0] n_hist_pages_q;
  (* direct_reset = "no", extract_reset = "no" *)
  logic [3:0]  tail_valid_cnt_q;
  (* direct_reset = "no", extract_reset = "no" *)
  logic [2:0]  tail_valid_m1_q;
  (* direct_reset = "no", extract_reset = "no" *)
  logic [6:0]  tail_causal_hi_q;
  (* direct_reset = "no", extract_reset = "no" *)
  logic [2:0]  tail_off_hi_q;
  (* direct_reset = "no", extract_reset = "no" *)
  logic [3:0]  kv_head_idx_q;
  (* direct_reset = "no", extract_reset = "no" *)
  logic [1:0]  gqa_pass_idx_q;
  (* direct_reset = "no", extract_reset = "no" *)
  logic        head_dim_128_q;
  (* direct_reset = "no", extract_reset = "no" *)
  logic        do_page8_flush_q;
  (* direct_reset = "no", extract_reset = "no" *)
  logic        kv_write_en_q;
  (* direct_reset = "no", extract_reset = "no" *)
  logic [31:0] kv_head_stride_q;

  // Single-adder stride-accumulated DDR address and tile/sub-request cursors (reset-free).
  (* direct_reset = "no", extract_reset = "no" *)
  logic [3:0]  head_stride_rem_q;
  (* direct_reset = "no", extract_reset = "no" *)
  logic [31:0] kv_head_base_q;
  logic [16:0] tile_idx_q;
  (* direct_reset = "no", extract_reset = "no" *)
  logic        is_tail_tile_q;
  (* direct_reset = "no", extract_reset = "no" *)
  logic        is_first_tile_q;
  (* direct_reset = "no", extract_reset = "no" *)
  logic [2:0]  sub_rem_q;
  (* direct_reset = "no", extract_reset = "no" *)
  logic        sub_first_q;
  (* direct_reset = "no", extract_reset = "no" *)
  logic        sub_last_q;
  (* direct_reset = "no", extract_reset = "no" *)
  logic        tile_desc_sent_q;
  (* direct_reset = "no", extract_reset = "no" *)
  logic [31:0] req_beat_q;
  (* direct_reset = "no", extract_reset = "no" *)
  logic [4:0]  req_beats_q;
  (* direct_reset = "no", extract_reset = "no" *)
  logic [4:0]  req_beats_m1_q;
  (* direct_reset = "no", extract_reset = "no" *)
  logic        req_fence_q;
  (* direct_reset = "no", extract_reset = "no" *)
  logic [95:0] req_pkt_q;
  (* direct_reset = "no", extract_reset = "no" *)
  logic [31:0] desc_word_q;

  // Combinational helpers: single shared 32b address adder and single 9b credit adder.
  logic        credit_ok;
  logic [4:0]  next_req_beats;
  logic [8:0]  needed_credit;
  logic        req_fire;
  logic        desc_fire;
  logic        inflight_en;
  logic [8:0]  inflight_delta;
  logic        stride_step_en;
  logic        init_page_step;
  logic        init_tail_step;
  logic        addr_use_base;
  logic [31:0] addr_add_a;
  logic [31:0] addr_add_b;
  logic [31:0] addr_add_sum;
  logic [16:0] start_n_hist;
  logic        start_is_tail;
  logic [6:0]  start_causal_hi;
  logic [16:0] tile_idx_next;
  logic        next_is_tail;
  airtllm_pkg::airtllm_mem_req_t mem_req_build;

  /* verilator lint_off UNUSEDSIGNAL */
  logic [2:0]  start_word_unused;
  logic [94:0] cfg_word_unused;
  /* verilator lint_on UNUSEDSIGNAL */

  assign start_word_unused = i_kvp_start_word[63:61];
  assign cfg_word_unused   = {i_pipe_cfg_word[95:51], i_pipe_cfg_word[49:0]};

  // Stage-2 local synchronous reset register.
  // rtl-quality: allow sequential-block-without-reset -- Stage-2 synchronous reset register
  always_ff @(posedge i_clk) begin
    local_rst_n_q <= i_rst_n;
  end

  // Local shadow config for software soft reset.
  // rtl-quality: allow sequential-block-without-reset -- 1-stage local shadow config latch
  always_ff @(posedge i_clk) begin
    if (i_pipe_cfg_valid) begin
      cfg_sw_soft_rst_q <= i_pipe_cfg_word[50];
    end else begin
      cfg_sw_soft_rst_q <= 1'b0;
    end
  end

  assign next_req_beats = is_tail_tile_q ? (head_dim_128_q ? TAIL_KV_D128 : TAIL_KV_D64)
                                         : (head_dim_128_q ? PAGE_BEATS_D128 : PAGE_BEATS_D64);
  assign needed_credit  = inflight_beats_q + {4'd0, req_beats_q};
  assign credit_ok      = ({1'b0, i_fifo_credit} >= needed_credit);
  assign req_fire       = req_valid_q && i_fa2_mem_req_ready;
  assign desc_fire      = desc_valid_q && i_tile_desc_ready;

  // Single 9-bit add/sub for inflight_beats_q.
  assign inflight_en    = req_fire || (i_kv_beat_accepted && (inflight_beats_q != 9'd0));
  assign inflight_delta = req_fire
                          ? (i_kv_beat_accepted ? {4'd0, req_beats_m1_q} : {4'd0, req_beats_q})
                          : 9'h1FF;

  // Single shared 32-bit beat-address adder across stride walk, page init, tail init, and step.
  assign stride_step_en = (head_stride_rem_q != 4'd0);
  assign init_page_step = (!is_tail_tile_q) && is_first_tile_q && sub_first_q;
  assign init_tail_step = is_tail_tile_q && sub_first_q;
  assign addr_use_base  = stride_step_en || init_page_step || init_tail_step;
  assign addr_add_a     = addr_use_base ? kv_head_base_q : req_beat_q;

  always_comb begin
    if (stride_step_en) begin
      addr_add_b = kv_head_stride_q;
    end else if (init_tail_step) begin
      addr_add_b = {24'd0, tail_off_hi_q, 5'd0};
    end else if (init_page_step) begin
      addr_add_b = PAGE_BASE_OFFSET;
    end else begin
      addr_add_b = {27'd0, req_beats_q};
    end
  end
  assign addr_add_sum = addr_add_a + addr_add_b;

  // Static start-time decode for n_hist_pages and causal mask [7:1] (bit 0 always 0).
  assign start_n_hist  = {i_kvp_start_word[60:57], i_kvp_start_word[15:3]};
  assign start_is_tail = (start_n_hist == 17'd0);
  assign tile_idx_next = tile_idx_q + 17'd1;
  assign next_is_tail  = (tile_idx_next == n_hist_pages_q);

  always_comb begin
    case (i_kvp_start_word[2:0])
      3'd0:    start_causal_hi = 7'b111_1111;
      3'd1:    start_causal_hi = 7'b111_1110;
      3'd2:    start_causal_hi = 7'b111_1100;
      3'd3:    start_causal_hi = 7'b111_1000;
      3'd4:    start_causal_hi = 7'b111_0000;
      3'd5:    start_causal_hi = 7'b110_0000;
      3'd6:    start_causal_hi = 7'b100_0000;
      default: start_causal_hi = 7'b000_0000;
    endcase
  end

  // Build 96b native memory read request packet.
  always_comb begin
    mem_req_build                  = '0;
    mem_req_build.base_addr        = {2'd0, req_beat_q, 6'd0};
    mem_req_build.num_beats        = {11'd0, req_beats_q};
    mem_req_build.dest_tag         = airtllm_pkg::MEM_TAG_FA2_KV;
    mem_req_build.ps_mode          = airtllm_pkg::PS_MODE_A_CH2;
    mem_req_build.hub_aux_dest     = airtllm_pkg::HUB_AUX_EMB;
    mem_req_build.need_fence       = req_fence_q;
    mem_req_build.is_scheme_a_boot = 1'b0;
    mem_req_build.req_id           = {kv_head_idx_q, tile_idx_q[11:0]};
  end

  // Next-state logic for 5-state lookahead prefetcher.
  always_comb begin
    state_d = state_q;
    case (state_q)
      S_IDLE: begin
        if (i_kvp_start_valid) begin
          state_d = S_KVPT_LKP;
        end
      end

      S_KVPT_LKP: begin
        if (head_stride_rem_q == 4'd0) begin
          state_d = S_CREDIT_WAIT;
        end
      end

      S_CREDIT_WAIT: begin
        if (credit_ok && (!desc_valid_q)) begin
          state_d = S_ISSUE_KV;
        end
      end

      S_ISSUE_KV: begin
        if (req_fire) begin
          if (is_tail_tile_q && sub_last_q) begin
            state_d = S_IDLE;
          end else begin
            state_d = S_KVPT_LKP;
          end
        end
      end

      S_ERR: begin
        if (i_kvp_start_valid) begin
          state_d = S_KVPT_LKP;
        end
      end

      default: begin
        state_d = S_ERR;
      end
    endcase
  end

  // Control registers on Stage-2 local_rst_n_q (separate synchronous soft-clear).
  always_ff @(posedge i_clk) begin
    if (!local_rst_n_q) begin
      state_q          <= S_IDLE;
      kvp_done_reg_q   <= 1'b0;
      kvp_err_reg_q    <= 1'b0;
      req_valid_q      <= 1'b0;
      desc_valid_q     <= 1'b0;
      inflight_beats_q <= 9'd0;
    end else if (cfg_sw_soft_rst_q) begin
      state_q          <= S_IDLE;
      kvp_done_reg_q   <= 1'b0;
      kvp_err_reg_q    <= 1'b0;
      req_valid_q      <= 1'b0;
      desc_valid_q     <= 1'b0;
      inflight_beats_q <= 9'd0;
    end else begin
      state_q        <= state_d;
      kvp_done_reg_q <= (state_q == S_ISSUE_KV) && req_fire && is_tail_tile_q && sub_last_q;
      kvp_err_reg_q  <= (state_d == S_ERR);

      if ((state_q == S_CREDIT_WAIT) && credit_ok && (!desc_valid_q)) begin
        req_valid_q <= 1'b1;
        if (!tile_desc_sent_q) begin
          desc_valid_q <= 1'b1;
        end
      end else begin
        if (req_fire) begin
          req_valid_q <= 1'b0;
        end
        if (desc_fire) begin
          desc_valid_q <= 1'b0;
        end
      end

      if (inflight_en) begin
        inflight_beats_q <= inflight_beats_q + inflight_delta;
      end
    end
  end

  // Reset-free datapath and single-adder DDR address generation.
  // rtl-quality: allow sequential-block-without-reset -- reset-free prefetch address datapath
  always_ff @(posedge i_clk) begin
    case (state_q)
      S_IDLE: begin
        if (i_kvp_start_valid) begin
          n_hist_pages_q    <= start_n_hist;
          tail_valid_cnt_q  <= {1'b0, i_kvp_start_word[2:0]} + 4'd1;
          tail_valid_m1_q   <= i_kvp_start_word[2:0];
          tail_causal_hi_q  <= start_causal_hi;
          tail_off_hi_q     <= i_kvp_start_word[22]
                               ? {i_kvp_start_word[4:3], 1'b0}
                               : {1'b0, i_kvp_start_word[4:3]};
          kv_head_idx_q     <= i_kvp_start_word[19:16];
          gqa_pass_idx_q    <= i_kvp_start_word[21:20];
          head_dim_128_q    <= i_kvp_start_word[22];
          do_page8_flush_q  <= i_kvp_start_word[23];
          kv_write_en_q     <= i_kvp_start_word[24];
          kv_head_stride_q  <= (i_kv_head_stride_beats != 32'd0)
                               ? i_kv_head_stride_beats
                               : (i_kvp_start_word[22] ? HEAD_STRIDE_D128 : HEAD_STRIDE_D64);
          head_stride_rem_q <= i_kvp_start_word[19:16];
          kv_head_base_q    <= i_kvp_start_word[56:25];
          tile_idx_q        <= 17'd0;
          is_tail_tile_q    <= start_is_tail;
          is_first_tile_q   <= 1'b1;
          sub_rem_q         <= start_is_tail ? i_kvp_start_word[2:0] : 3'd1;
          sub_first_q       <= 1'b1;
          sub_last_q        <= start_is_tail && (i_kvp_start_word[2:0] == 3'd0);
          tile_desc_sent_q  <= 1'b0;
        end
      end

      S_KVPT_LKP: begin
        if (stride_step_en) begin
          head_stride_rem_q <= head_stride_rem_q - 4'd1;
          kv_head_base_q    <= addr_add_sum;
        end else begin
          req_beat_q     <= addr_add_sum;
          req_beats_q    <= next_req_beats;
          req_beats_m1_q <= next_req_beats - 5'd1;
          req_fence_q    <= is_tail_tile_q && sub_first_q && kv_write_en_q;
        end
      end

      S_CREDIT_WAIT: begin
        if (credit_ok && (!desc_valid_q)) begin
          req_pkt_q <= mem_req_build;
          if (!tile_desc_sent_q) begin
            desc_word_q <= {10'd0, gqa_pass_idx_q, kv_head_idx_q,
                            is_tail_tile_q ? {tail_causal_hi_q, 1'b0} : 8'h00,
                            is_tail_tile_q ? tail_valid_cnt_q : 4'd8,
                            is_tail_tile_q && do_page8_flush_q,
                            is_tail_tile_q,
                            is_first_tile_q,
                            is_tail_tile_q};
            tile_desc_sent_q <= 1'b1;
          end
        end
      end

      S_ISSUE_KV: begin
        if (req_fire) begin
          if (sub_last_q) begin
            tile_idx_q       <= tile_idx_next;
            is_first_tile_q  <= 1'b0;
            is_tail_tile_q   <= next_is_tail;
            sub_rem_q        <= next_is_tail ? tail_valid_m1_q : 3'd1;
            sub_first_q      <= 1'b1;
            sub_last_q       <= next_is_tail && (tail_valid_m1_q == 3'd0);
            tile_desc_sent_q <= 1'b0;
          end else begin
            sub_rem_q   <= sub_rem_q - 3'd1;
            sub_first_q <= 1'b0;
            sub_last_q  <= (sub_rem_q == 3'd1);
          end
        end
      end

      default: begin
        tile_desc_sent_q <= 1'b0;
      end
    endcase
  end

  assign o_kvp_done_q        = kvp_done_reg_q;
  assign o_kvp_err_q         = kvp_err_reg_q;
  assign o_tile_desc_valid   = desc_valid_q;
  assign o_tile_desc_word    = desc_word_q;
  assign o_fa2_mem_req_valid = req_valid_q;
  assign o_fa2_mem_req_pkt   = req_pkt_q;
endmodule
