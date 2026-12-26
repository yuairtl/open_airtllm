// LUTRAM-backed 1-comparator TopK-16 engine with II=1 fast reject and monotonic tie-breaking.
// RTL_STRUCTURE: behavioral
// RTL_CHILD_INSTANCE_SITES: 0
module airtllm_pf_topk16_eng (
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic         i_clk,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic         i_rst_n,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         i_tk_clear,
  // Registered monotonic sortable-key candidate stream from airtllm_pf_drain_core
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         i_cand_valid,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         o_cand_ready,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic [31:0]  i_cand_key,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         i_cand_nz,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic [17:0]  i_cand_id,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         i_cand_last,
  // 8-beat descending TopK-16 AXI-Stream output (2 entries per 128-bit beat)
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         o_out_valid_q,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         i_out_ready,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [127:0] o_out_data_q,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         o_out_last_q,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         o_tk_busy_q
);
  localparam bit [31:0] KEY_NEG_INF  = 32'h007F_FFFF;
  localparam bit [17:0] ID_SENTINEL  = 18'h3_FFFF;
  localparam bit [31:0] FP32_NEG_ZR  = 32'h8000_0000;
  localparam bit [50:0] SENTINEL_ENT = {KEY_NEG_INF, ID_SENTINEL, 1'b0};
  localparam int unsigned SLOT_DEPTH = 16;

  typedef enum logic [3:0] {
    TK_IDLE     = 4'b0001,
    TK_INS      = 4'b0010,
    TK_INS_ZERO = 4'b0100,
    TK_EMIT     = 4'b1000
  } topk_state_e;

  // Reconstruct exact original IEEE-754 FP32 score from sortable key + neg-zero bit.
  function automatic logic [31:0] key_to_fp32(
    input logic [31:0] key_val,
    input logic        nz_flag
  );
    begin
      if (nz_flag) begin
        key_to_fp32 = FP32_NEG_ZR;
      end else if (key_val[31]) begin
        key_to_fp32 = {1'b0, key_val[30:0]};
      end else begin
        key_to_fp32 = ~key_val;
      end
    end
  endfunction

  // Stage-2 local reset leaf (tiny leaf: allow merge to avoid SR CS bloat).
  (* CLOCK_BUFFER_TYPE = "NONE", shreg_extract = "no" *)
  logic local_rst_n_q;

  (* fsm_encoding = "one_hot" *)
  topk_state_e state_q;

  // Single-write-port 16x51b distributed LUTRAM storing descending TopK-16 slots (0.8 Kb).
  (* ram_style = "distributed" *)
  logic [50:0] slot_mem [0:SLOT_DEPTH-1];

  // Cached fill count & rank-15 threshold for 0-cycle clear and II=1 fast reject.
  logic [4:0]  fill_cnt_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [31:0] min_key_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [50:0] hold_cand_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic        hold_last_q;
  logic [3:0]  scan_idx_q;

  // Registered 8-beat output emitter state (2 sequential LUTRAM reads per 128-bit beat).
  logic         emit_valid_q;
  logic         emit_hi_phase_q;
  logic         emit_done_load_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [50:0]  emit_lo_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [127:0] emit_data_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic         emit_last_q;
  logic         tk_busy_q;

  // Shared single 32-bit comparator and LUTRAM port signals.
  logic        cand_fire;
  logic [50:0] cand_ent;
  logic [50:0] slot_rd_word;
  logic [50:0] emit_rd_ent;
  logic [31:0] cmp_a;
  logic [31:0] cmp_b;
  logic        cmp_gt;
  logic        ram_wr_en;
  logic [3:0]  ram_wr_addr;
  logic [50:0] ram_wr_din;
  logic        emit_hs;
  logic        emit_load_lo;
  logic        emit_load_hi;
  logic [31:0] emit_score_lo;
  logic [31:0] emit_score_hi;

  assign o_cand_ready  = (state_q == TK_IDLE);
  assign o_out_valid_q = emit_valid_q;
  assign o_out_data_q  = emit_data_q;
  assign o_out_last_q  = emit_last_q;
  assign o_tk_busy_q   = tk_busy_q;

  assign cand_fire    = (state_q == TK_IDLE) && i_cand_valid;
  assign cand_ent     = {i_cand_key, i_cand_id, i_cand_nz};
  assign slot_rd_word = slot_mem[scan_idx_q];
  assign emit_rd_ent  = ({1'b0, scan_idx_q} < fill_cnt_q) ? slot_rd_word : SENTINEL_ENT;

  assign cmp_a  = (state_q == TK_IDLE) ? i_cand_key : hold_cand_q[50:19];
  assign cmp_b  = (state_q == TK_IDLE) ? min_key_q : slot_rd_word[50:19];
  assign cmp_gt = (cmp_a > cmp_b);

  assign emit_hs      = emit_valid_q && i_out_ready;
  assign emit_load_lo = (state_q == TK_EMIT) && (!emit_done_load_q) && (!emit_hi_phase_q);
  assign emit_load_hi = (state_q == TK_EMIT) && (!emit_done_load_q) && emit_hi_phase_q &&
      ((!emit_valid_q) || i_out_ready);

  assign emit_score_lo = key_to_fp32(emit_lo_q[50:19], emit_lo_q[0]);
  assign emit_score_hi = key_to_fp32(emit_rd_ent[50:19], emit_rd_ent[0]);

  // Single-write-port LUTRAM write address/data mux.
  always_comb begin
    ram_wr_en   = 1'b0;
    ram_wr_addr = 4'd0;
    ram_wr_din  = hold_cand_q;

    case (state_q)
      TK_IDLE: begin
        if (cand_fire && cmp_gt && (fill_cnt_q == 5'd0)) begin
          ram_wr_en   = 1'b1;
          ram_wr_addr = 4'd0;
          ram_wr_din  = cand_ent;
        end
      end
      TK_INS: begin
        ram_wr_en   = 1'b1;
        ram_wr_addr = scan_idx_q + 4'd1;
        ram_wr_din  = cmp_gt ? slot_rd_word : hold_cand_q;
      end
      TK_INS_ZERO: begin
        ram_wr_en   = 1'b1;
        ram_wr_addr = 4'd0;
        ram_wr_din  = hold_cand_q;
      end
      default: begin
        ram_wr_en = 1'b0;
      end
    endcase
  end

  // Stage-2 local reset FF.
  // rtl-quality: allow sequential-block-without-reset -- Stage-2 local reset pipeline FF
  always_ff @(posedge i_clk) begin
    local_rst_n_q <= i_rst_n;
  end

  // Dedicated single-write-port 16x51b distributed LUTRAM storage.
  // rtl-quality: allow sequential-block-without-reset -- TopK-16 LUTRAM gated by fill_cnt_q
  always_ff @(posedge i_clk) begin
    if (ram_wr_en) begin
      slot_mem[ram_wr_addr] <= ram_wr_din;
    end
  end

  // Control-only sequential FSM and emit handshakes.
  always_ff @(posedge i_clk) begin
    if (!local_rst_n_q) begin
      state_q          <= TK_IDLE;
      fill_cnt_q       <= 5'd0;
      scan_idx_q       <= 4'd0;
      emit_valid_q     <= 1'b0;
      emit_hi_phase_q  <= 1'b0;
      emit_done_load_q <= 1'b0;
      tk_busy_q        <= 1'b0;
    end else if (i_tk_clear) begin
      state_q          <= TK_IDLE;
      fill_cnt_q       <= 5'd0;
      scan_idx_q       <= 4'd0;
      emit_valid_q     <= 1'b0;
      emit_hi_phase_q  <= 1'b0;
      emit_done_load_q <= 1'b0;
      tk_busy_q        <= 1'b0;
    end else begin
      case (state_q)
        TK_IDLE: begin
          if (cand_fire) begin
            if (cmp_gt) begin
              if (fill_cnt_q == 5'd0) begin
                fill_cnt_q <= 5'd1;
                if (i_cand_last) begin
                  scan_idx_q       <= 4'd0;
                  emit_hi_phase_q  <= 1'b0;
                  emit_done_load_q <= 1'b0;
                  state_q          <= TK_EMIT;
                end
              end else begin
                scan_idx_q <= (fill_cnt_q == 5'd16) ? 4'd14 : (fill_cnt_q[3:0] - 4'd1);
                if (fill_cnt_q < 5'd16) begin
                  fill_cnt_q <= fill_cnt_q + 5'd1;
                end
                state_q <= TK_INS;
              end
            end else if (i_cand_last) begin
              scan_idx_q       <= 4'd0;
              emit_hi_phase_q  <= 1'b0;
              emit_done_load_q <= 1'b0;
              state_q          <= TK_EMIT;
            end
          end
        end

        TK_INS: begin
          if (cmp_gt) begin
            if (scan_idx_q == 4'd0) begin
              state_q <= TK_INS_ZERO;
            end else begin
              scan_idx_q <= scan_idx_q - 4'd1;
            end
          end else if (hold_last_q) begin
            scan_idx_q       <= 4'd0;
            emit_hi_phase_q  <= 1'b0;
            emit_done_load_q <= 1'b0;
            state_q          <= TK_EMIT;
          end else begin
            state_q <= TK_IDLE;
          end
        end

        TK_INS_ZERO: begin
          if (hold_last_q) begin
            scan_idx_q       <= 4'd0;
            emit_hi_phase_q  <= 1'b0;
            emit_done_load_q <= 1'b0;
            state_q          <= TK_EMIT;
          end else begin
            state_q <= TK_IDLE;
          end
        end

        TK_EMIT: begin
          if (emit_load_hi) begin
            emit_valid_q <= 1'b1;
          end else if (emit_hs) begin
            emit_valid_q <= 1'b0;
          end

          if (emit_load_lo) begin
            emit_hi_phase_q <= 1'b1;
            scan_idx_q      <= scan_idx_q + 4'd1;
          end else if (emit_load_hi) begin
            emit_hi_phase_q <= 1'b0;
            if (scan_idx_q == 4'd15) begin
              emit_done_load_q <= 1'b1;
            end else begin
              scan_idx_q <= scan_idx_q + 4'd1;
            end
          end else if (emit_hs && emit_done_load_q) begin
            emit_done_load_q <= 1'b0;
            state_q          <= TK_IDLE;
          end
        end

        default: begin
          state_q <= TK_IDLE;
        end
      endcase

      tk_busy_q <= (state_q != TK_IDLE) || cand_fire || emit_valid_q;
    end
  end

  // Reset-free datapath registers for cached min_key_q, hold candidate, and emit staging.
  // rtl-quality: allow sequential-block-without-reset -- reset-free TopK datapath registers
  always_ff @(posedge i_clk) begin
    if (i_tk_clear) begin
      min_key_q <= KEY_NEG_INF;
    end else if ((state_q == TK_INS) && (scan_idx_q == 4'd14)) begin
      min_key_q <= cmp_gt ? slot_rd_word[50:19] : hold_cand_q[50:19];
    end

    if (cand_fire && cmp_gt && (fill_cnt_q != 5'd0)) begin
      hold_cand_q <= cand_ent;
      hold_last_q <= i_cand_last;
    end

    if (emit_load_lo) begin
      emit_lo_q <= emit_rd_ent;
    end

    if (emit_load_hi) begin
      emit_data_q <= {
        emit_score_hi,
        14'd0,
        emit_rd_ent[18:1],
        emit_score_lo,
        14'd0,
        emit_lo_q[18:1]
      };
      emit_last_q <= (scan_idx_q == 4'd15);
    end
  end
endmodule
