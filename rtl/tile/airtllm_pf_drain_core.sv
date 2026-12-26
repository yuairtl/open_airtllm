// Post-Fuse drain engine, FA-2 2:1 bypass, row_buf prefetch, and unified 32x129b Skid FIFO.
// RTL_STRUCTURE: behavioral
// RTL_CHILD_INSTANCE_SITES: 0
module airtllm_pf_drain_core (
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic         i_clk,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic         i_rst_n,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         i_pf_ctrl_valid,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic [63:0]  i_pf_ctrl_word,
  // Single monotonic 128-bit direct stream from folded u_pf_deq (cols 0..3 -> 4..7 -> 8..15)
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         i_direct_valid,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic [127:0] i_direct_data,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         i_direct_last,
  // Row-buffer 128-bit read interface (fixed 2-cycle read latency)
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         i_row_store_done,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         o_drain_rd_en_q,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [11:0]  o_drain_rd_addr_q,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic [127:0] i_drain_rd_data,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         i_drain_rd_valid,
  // FA-2 2:1 direct bypass AXI-Stream input
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         s_axis_fa_in_tvalid,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         s_axis_fa_in_tready,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic [127:0] s_axis_fa_in_tdata,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic [3:0]   s_axis_fa_in_tuser,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         s_axis_fa_in_tlast,
  // Strictly registered candidate and output interfaces to airtllm_pf_topk16_eng
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         o_tk_clear_q,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         o_tk_cand_valid_q,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         i_tk_cand_ready,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [31:0]  o_tk_cand_key_q,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         o_tk_cand_nz_q,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [17:0]  o_tk_cand_id_q,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         o_tk_cand_last_q,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         i_tk_out_valid,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         o_tk_out_ready,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic [127:0] i_tk_out_data,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         i_tk_out_last,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         i_tk_busy,
  // Upstream submodule busy and error aggregation
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         i_deq_busy,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         i_row_buf_busy,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         i_deq_err,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         i_row_buf_err,
  // Result AXI-Stream output
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         m_axis_res_tvalid,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         m_axis_res_tready,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [127:0] m_axis_res_tdata,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [3:0]   m_axis_res_tuser,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         m_axis_res_tlast,
  // Top-level status outputs
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         o_pf_drain_idle_q,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         o_pf_err_q
);
  localparam bit [2:0]  CFG_BEAT_ZERO   = 3'b001;
  localparam bit [2:0]  CFG_BEAT_ONE    = 3'b101;
  localparam bit [1:0]  RUN_BEAT_HDR    = 2'b10;
  localparam bit [1:0]  DRAIN_ROW_BUF   = 2'd0;
  localparam bit [1:0]  DRAIN_DIRECT    = 2'd1;
  localparam bit [1:0]  DRAIN_LMH_TOPK  = 2'd2;
  localparam bit [7:0]  MAX_CHUNK_ROWS  = 8'd6;
  localparam bit [31:0] FP32_NEG_INF    = airtllm_pkg::FP32_NEG_INF;
  localparam bit [31:0] FP32_NEG_ZERO   = 32'h8000_0000;
  localparam bit [31:0] KEY_ZERO_VAL    = 32'h8000_0000;
  localparam int unsigned SKID_DEPTH    = 32;
  localparam int unsigned RD_SKID_DEPTH = 8;

  typedef enum logic [5:0] {
    S_IDLE       = 6'b000001,
    S_DIRECT_OUT = 6'b000010,
    S_FA2_PASS   = 6'b000100,
    S_ROW_DRAIN  = 6'b001000,
    S_WAIT_HS    = 6'b010000,
    S_ERR        = 6'b100000
  } pf_drain_state_e;

  // Convert IEEE-754 FP32 score to unsigned sortable key matching airtllm_pkg::fp32_gt.
  function automatic logic [31:0] fp32_to_key(
    input logic [31:0] fp32_val
  );
    begin
      if (fp32_val[30:0] == 31'd0) begin
        fp32_to_key = KEY_ZERO_VAL;
      end else if (!fp32_val[31]) begin
        fp32_to_key = {1'b1, fp32_val[30:0]};
      end else begin
        fp32_to_key = ~fp32_val;
      end
    end
  endfunction

  // Stage-2 local reset leaf.
  (* CLOCK_BUFFER_TYPE = "NONE", equivalent_register_removal = "no", shreg_extract = "no",
     keep = "true" *)
  logic local_rst_n_q;

  // 1-stage local shadow register on i_pf_ctrl_valid / i_pf_ctrl_word.
  logic        pf_ctrl_valid_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [63:0] pf_ctrl_word_q;

  logic is_cfg_beat_a;
  logic is_cfg_beat_b;
  logic is_run_beat;
  logic soft_clear_pulse;

  // 6-state one_hot pf_drain_direct_fsm.
  (* fsm_encoding = "one_hot" *)
  pf_drain_state_e state_q;
  pf_drain_state_e state_d;

  // Shadow configuration parameters (static cfg_* reset-free; cfg_batch_valid_q control-reset).
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic        cfg_w8_mode_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [1:0]  cfg_drain_mode_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [2:0]  cfg_band_en_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [5:0]  cfg_row_base_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [8:0]  cfg_total_n_blks_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic        cfg_row_drain_en_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic        cfg_res_moe_gate_q;
  logic        cfg_batch_valid_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [7:0]  cfg_batch_m_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [7:0]  cfg_n_blk_base_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [17:0] cfg_vocab_valid_q;
  logic        drain_now_arm_q;
  logic        drain_now_fire_q;
  logic        tk_clear_q;

  // Unified 32x129b direct Skid FIFO (single LUTRAM bank + 2-stage registered head prefetch).
  (* ram_style = "distributed" *)
  logic [128:0] skid_mem [0:SKID_DEPTH-1];

  logic [4:0]   skid_wr_ptr_q;
  logic [4:0]   skid_rd_ptr_q;
  logic [5:0]   skid_cnt_q;
  logic         skid_s1_valid_q;
  logic         skid_head_valid_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [128:0] skid_s1_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [128:0] skid_head_q;
  logic [1:0]   tk_lane_q;
  logic [17:0]  tk_vocab_id_q;

  // Stage-1 TopK lane unpack + OOB compare pipeline register before fp32_to_key.
  logic         tk_s1_valid_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [31:0]  tk_s1_raw_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic         tk_s1_oob_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [17:0]  tk_s1_id_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic         tk_s1_last_q;

  // Registered TopK-16 candidate output boundary.
  logic         tk_cand_valid_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [31:0]  tk_cand_key_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic         tk_cand_nz_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [17:0]  tk_cand_id_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic         tk_cand_last_q;

  // Row-buffer 2-cycle prefetch controller and 8x129b distributed LUTRAM skid FIFO.
  (* ram_style = "distributed" *)
  logic [128:0] rd_skid_mem [0:RD_SKID_DEPTH-1];

  logic [2:0]   rd_skid_wr_ptr_q;
  logic [2:0]   rd_skid_rd_ptr_q;
  logic [3:0]   rd_skid_cnt_q;
  logic         rd_skid_s1_valid_q;
  logic         rd_skid_head_valid_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [128:0] rd_skid_s1_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [128:0] rd_skid_head_q;
  logic         drain_rd_en_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [11:0]  drain_rd_addr_q;
  logic         rd_vld_d0_q;
  logic         rd_vld_d1_q;
  logic         rd_vld_d2_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic         rd_last_d0_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic         rd_last_d1_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic         rd_last_d2_q;

  logic         drain_issue_done_q;
  logic [2:0]   drain_row_cnt_q;
  logic [10:0]  drain_beat_cnt_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [2:0]   drain_rows_tot_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [10:0]  drain_beats_row_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [9:0]   drain_beat_base_q;

  // 1-stage registered FA-2 bypass input slice (isolates external s_axis_fa_in port).
  logic         fa2_in_valid_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [127:0] fa2_in_data_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [3:0]   fa2_in_user_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic         fa2_in_last_q;

  // 2-stage registered m_axis_res output pipeline (isolates 4-way mux from output pins).
  logic         res_s1_valid_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [127:0] res_s1_data_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [3:0]   res_s1_user_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic         res_s1_last_q;
  logic         res_valid_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [127:0] res_data_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [3:0]   res_user_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic         res_last_q;

  logic         pf_drain_idle_q;
  logic         pf_err_q;

  // Combinational helpers.
  logic         res_can_load;
  logic         res_s1_can_load;
  logic         res_s1_load;
  logic         res_hs;
  logic         res_hs_last;
  logic         row_drain_start;
  logic         direct_has_data;
  logic [7:0]   rem_rows_raw;
  logic [2:0]   rem_rows_clamped;
  logic [5:0]   calc_row_mask;
  logic [2:0]   calc_active_rows;
  logic [10:0]  calc_beats_per_row;
  logic [9:0]   calc_beat_base;

  logic [3:0]   rd_inflight_cnt;
  logic [3:0]   rd_total_used;
  logic         rd_issue_fire;
  logic         rd_is_last_beat_row;
  logic         rd_is_last_row;
  logic         rd_is_final_beat;
  logic [9:0]   rd_abs_beat;
  logic [2:0]   rd_eff_row;
  logic         rd_skid_pop;
  logic         rd_skid_head_can_load;
  logic         rd_skid_ram_pop;

  logic         direct_stream_pop;
  logic         tk_cand_can_load;
  logic         tk_s1_can_load;
  logic         tk_unpack_fire;
  logic         tk_skid_pop;
  logic         skid_pop;
  logic         skid_head_can_load;
  logic         skid_ram_pop;
  logic [31:0]  tk_lane_raw;
  logic         tk_is_oob;
  logic [31:0]  tk_score_clamped;
  logic         tk_cand_last_d;

  logic         fa2_in_accept;
  logic         fa2_accept;
  logic         tk_out_accept;
  logic         skid_overflow_err;
  logic         rd_skid_overflow_err;
  logic         upstream_err_any;
  logic         upstream_busy_any;
  logic [3:0]   res_tuser_norm;

  /* verilator lint_off UNUSEDSIGNAL */
  logic         unused_sig_sink;
  assign unused_sig_sink = (^pf_ctrl_word_q[28:26]) ^ (^pf_ctrl_word_q[55:48]);
  /* verilator lint_on UNUSEDSIGNAL */

  assign o_drain_rd_en_q    = drain_rd_en_q;
  assign o_drain_rd_addr_q  = drain_rd_addr_q;
  assign o_tk_clear_q       = tk_clear_q;
  assign o_tk_cand_valid_q  = tk_cand_valid_q;
  assign o_tk_cand_key_q    = tk_cand_key_q;
  assign o_tk_cand_nz_q     = tk_cand_nz_q;
  assign o_tk_cand_id_q     = tk_cand_id_q;
  assign o_tk_cand_last_q   = tk_cand_last_q;

  assign m_axis_res_tvalid  = res_valid_q;
  assign m_axis_res_tdata   = res_data_q;
  assign m_axis_res_tuser   = res_user_q;
  assign m_axis_res_tlast   = res_last_q;
  assign o_pf_drain_idle_q  = pf_drain_idle_q;
  assign o_pf_err_q         = pf_err_q;

  assign res_can_load    = (!res_valid_q) || m_axis_res_tready;
  assign res_s1_can_load = (!res_s1_valid_q) || res_can_load;
  assign res_hs          = res_valid_q && m_axis_res_tready;
  assign res_hs_last     = res_hs && res_last_q;
  assign res_tuser_norm  = cfg_res_moe_gate_q ?
      airtllm_pkg::TUSER_MOE_GATE : airtllm_pkg::TUSER_RES_FP32;

  // Stage-2 local reset FF.
  // rtl-quality: allow sequential-block-without-reset -- Stage-2 local reset pipeline FF
  always_ff @(posedge i_clk) begin
    local_rst_n_q <= i_rst_n;
  end

  // Local 1-stage shadow register on i_pf_ctrl_valid / i_pf_ctrl_word.
  always_ff @(posedge i_clk) begin
    if (!local_rst_n_q) begin
      pf_ctrl_valid_q <= 1'b0;
    end else begin
      pf_ctrl_valid_q <= i_pf_ctrl_valid;
    end
  end

  // rtl-quality: allow sequential-block-without-reset -- valid-gated shadow config register
  always_ff @(posedge i_clk) begin
    if (i_pf_ctrl_valid) begin
      pf_ctrl_word_q <= i_pf_ctrl_word;
    end
  end

  assign is_cfg_beat_a    = pf_ctrl_valid_q && (pf_ctrl_word_q[2:0] == CFG_BEAT_ZERO);
  assign is_cfg_beat_b    = pf_ctrl_valid_q && (pf_ctrl_word_q[2:0] == CFG_BEAT_ONE);
  assign is_run_beat      = pf_ctrl_valid_q && (pf_ctrl_word_q[1:0] == RUN_BEAT_HDR);
  assign soft_clear_pulse = (is_cfg_beat_a && pf_ctrl_word_q[3]) ||
      (is_cfg_beat_b && pf_ctrl_word_q[3]) || (is_run_beat && pf_ctrl_word_q[9]);

  // Compute active row count and 128-bit beat count per row for S_ROW_DRAIN.
  always_comb begin
    rem_rows_raw = 8'd6;
    if (cfg_batch_valid_q && (cfg_batch_m_q > {2'd0, cfg_row_base_q})) begin
      rem_rows_raw = cfg_batch_m_q - {2'd0, cfg_row_base_q};
    end else if (cfg_batch_valid_q && (cfg_batch_m_q != 8'd0)) begin
      rem_rows_raw = 8'd1;
    end

    if (rem_rows_raw >= MAX_CHUNK_ROWS) begin
      rem_rows_clamped = 3'd6;
    end else begin
      rem_rows_clamped = rem_rows_raw[2:0];
    end

    calc_row_mask[0] = cfg_band_en_q[0] && (rem_rows_clamped >= 3'd1);
    calc_row_mask[1] = cfg_band_en_q[0] && (rem_rows_clamped >= 3'd2);
    calc_row_mask[2] = cfg_band_en_q[1] && (rem_rows_clamped >= 3'd3);
    calc_row_mask[3] = cfg_band_en_q[1] && (rem_rows_clamped >= 3'd4);
    calc_row_mask[4] = cfg_band_en_q[2] && (rem_rows_clamped >= 3'd5);
    calc_row_mask[5] = cfg_band_en_q[2] && (rem_rows_clamped >= 3'd6);

    if (calc_row_mask == 6'd0) begin
      calc_row_mask = 6'b00_0001;
    end

    calc_active_rows = {2'd0, calc_row_mask[0]} + {2'd0, calc_row_mask[1]} +
        {2'd0, calc_row_mask[2]} + {2'd0, calc_row_mask[3]} +
        {2'd0, calc_row_mask[4]} + {2'd0, calc_row_mask[5]};

    calc_beats_per_row = cfg_w8_mode_q ?
        {cfg_total_n_blks_q[8:0], 2'b00} : {cfg_total_n_blks_q[7:0], 3'b000};
    calc_beat_base = cfg_w8_mode_q ?
        {cfg_n_blk_base_q[7:0], 2'b00} : {cfg_n_blk_base_q[6:0], 3'b000};
  end

  // Dedicated single-write-port distributed LUTRAM skid FIFOs (sync 1c read -> head reg).
  // rtl-quality: allow sequential-block-without-reset -- unified 32x129b direct Skid FIFO
  always_ff @(posedge i_clk) begin
    if (i_direct_valid) begin
      skid_mem[skid_wr_ptr_q] <= {i_direct_last, i_direct_data};
    end
    if (skid_ram_pop) begin
      skid_s1_q <= skid_mem[skid_rd_ptr_q];
    end
  end

  // rtl-quality: allow sequential-block-without-reset -- distributed LUTRAM row-drain Skid FIFO
  always_ff @(posedge i_clk) begin
    if (i_drain_rd_valid) begin
      rd_skid_mem[rd_skid_wr_ptr_q] <= {rd_last_d2_q, i_drain_rd_data};
    end
    if (rd_skid_ram_pop) begin
      rd_skid_s1_q <= rd_skid_mem[rd_skid_rd_ptr_q];
    end
  end

  // Row-buffer 2-cycle prefetch issue logic with credit guard and DOA_REG=1 head pipeline.
  assign rd_inflight_cnt       = {3'd0, rd_vld_d0_q} + {3'd0, rd_vld_d1_q} + {3'd0, rd_vld_d2_q};
  assign rd_total_used         = rd_skid_cnt_q + rd_inflight_cnt;
  assign rd_issue_fire         = (state_q == S_ROW_DRAIN) && (!drain_issue_done_q) &&
      (rd_total_used < 4'd6) && (drain_beats_row_q != 11'd0);
  assign rd_is_last_beat_row   = (drain_beat_cnt_q + 11'd1 >= drain_beats_row_q);
  assign rd_is_last_row        = (drain_row_cnt_q + 3'd1 >= drain_rows_tot_q);
  assign rd_is_final_beat      = rd_is_last_beat_row && rd_is_last_row;
  assign rd_abs_beat           = drain_beat_base_q + drain_beat_cnt_q[9:0];
  assign rd_eff_row            = rd_abs_beat[9] ? (drain_row_cnt_q + 3'd3) : drain_row_cnt_q;
  assign rd_skid_pop           = (state_q == S_ROW_DRAIN) && rd_skid_head_valid_q &&
      res_s1_can_load;
  assign rd_skid_head_can_load = (!rd_skid_head_valid_q) || rd_skid_pop;
  assign rd_skid_ram_pop       = (rd_skid_cnt_q != 4'd0) &&
      ((!rd_skid_s1_valid_q) || rd_skid_head_can_load);

  // Unified monotonic direct Skid drain (DIRECT stream or LMH_TOPK 4-lane unpack).
  assign direct_stream_pop = (state_q == S_DIRECT_OUT) && (cfg_drain_mode_q == DRAIN_DIRECT) &&
      skid_head_valid_q && res_s1_can_load;

  assign tk_cand_can_load  = (!tk_cand_valid_q) || i_tk_cand_ready;
  assign tk_s1_can_load    = (!tk_s1_valid_q) || tk_cand_can_load;
  assign tk_unpack_fire    = (state_q == S_DIRECT_OUT) && (cfg_drain_mode_q == DRAIN_LMH_TOPK) &&
      skid_head_valid_q && tk_s1_can_load;
  assign tk_skid_pop       = tk_unpack_fire && (tk_lane_q == 2'd3);

  assign skid_pop           = direct_stream_pop || tk_skid_pop;
  assign skid_head_can_load = (!skid_head_valid_q) || skid_pop;
  assign skid_ram_pop       = (skid_cnt_q != 6'd0) && ((!skid_s1_valid_q) || skid_head_can_load);

  always_comb begin
    case (tk_lane_q)
      2'd0:    tk_lane_raw = skid_head_q[31:0];
      2'd1:    tk_lane_raw = skid_head_q[63:32];
      2'd2:    tk_lane_raw = skid_head_q[95:64];
      default: tk_lane_raw = skid_head_q[127:96];
    endcase
  end

  assign tk_is_oob        = (tk_vocab_id_q >= cfg_vocab_valid_q);
  assign tk_score_clamped = tk_s1_oob_q ? FP32_NEG_INF : tk_s1_raw_q;
  assign tk_cand_last_d   = (tk_lane_q == 2'd3) && skid_head_q[128];

  // FA-2 2:1 bypass (registered input slice) and TopK-16 result output handshakes.
  assign s_axis_fa_in_tready = (state_q == S_FA2_PASS) &&
      (!(fa2_in_valid_q && fa2_in_last_q)) && ((!fa2_in_valid_q) || res_s1_can_load);
  assign fa2_in_accept       = s_axis_fa_in_tvalid && s_axis_fa_in_tready;
  assign fa2_accept          = (state_q == S_FA2_PASS) && fa2_in_valid_q && res_s1_can_load;

  assign o_tk_out_ready      = (state_q == S_DIRECT_OUT) && (cfg_drain_mode_q == DRAIN_LMH_TOPK) &&
      res_s1_can_load;
  assign tk_out_accept       = i_tk_out_valid && o_tk_out_ready;
  assign res_s1_load         = fa2_accept || rd_skid_pop || direct_stream_pop || tk_out_accept;

  // Error and trigger helpers.
  assign direct_has_data      = (skid_cnt_q != 6'd0) || skid_s1_valid_q || skid_head_valid_q;
  assign row_drain_start      = (i_row_store_done && cfg_row_drain_en_q &&
      (cfg_drain_mode_q == DRAIN_ROW_BUF)) || drain_now_fire_q;
  assign skid_overflow_err    = i_direct_valid && (skid_cnt_q == 6'd32) && (!skid_ram_pop);
  assign rd_skid_overflow_err = i_drain_rd_valid && (rd_skid_cnt_q == 4'd8) && (!rd_skid_ram_pop);
  assign upstream_err_any     = i_deq_err || i_row_buf_err;
  assign upstream_busy_any    = i_deq_busy || i_row_buf_busy;

  // 6-state one_hot pf_drain_direct_fsm next-state logic.
  always_comb begin
    state_d = state_q;
    case (state_q)
      S_IDLE: begin
        if (skid_overflow_err || rd_skid_overflow_err) begin
          state_d = S_ERR;
        end else if (s_axis_fa_in_tvalid) begin
          // Enter S_FA2_PASS regardless of cfg_drain_mode_q (Q/K/V leave drain_mode=0).
          state_d = S_FA2_PASS;
        end else if (row_drain_start) begin
          state_d = S_ROW_DRAIN;
        end else if (direct_has_data) begin
          state_d = S_DIRECT_OUT;
        end
      end
      S_FA2_PASS: begin
        if (fa2_accept && fa2_in_last_q) begin
          state_d = S_WAIT_HS;
        end
      end
      S_ROW_DRAIN: begin
        if (rd_skid_overflow_err) begin
          state_d = S_ERR;
        end else if (rd_skid_pop && rd_skid_head_q[128]) begin
          state_d = S_WAIT_HS;
        end
      end
      S_DIRECT_OUT: begin
        if (skid_overflow_err) begin
          state_d = S_ERR;
        end else if (direct_stream_pop && skid_head_q[128]) begin
          state_d = S_WAIT_HS;
        end else if (tk_out_accept && i_tk_out_last) begin
          state_d = S_WAIT_HS;
        end
      end
      S_WAIT_HS: begin
        if (res_hs_last || ((!res_s1_valid_q) && (!res_valid_q))) begin
          state_d = S_IDLE;
        end
      end
      S_ERR: begin
        state_d = S_ERR;
      end
      default: begin
        state_d = S_ERR;
      end
    endcase
  end

  // Control-only sequential block with Stage-2 local reset and soft_clear_pulse.
  always_ff @(posedge i_clk) begin
    if (!local_rst_n_q) begin
      state_q              <= S_IDLE;
      cfg_batch_valid_q    <= 1'b0;
      drain_now_arm_q      <= 1'b0;
      drain_now_fire_q     <= 1'b0;
      tk_clear_q           <= 1'b1;
      skid_wr_ptr_q        <= 5'd0;
      skid_rd_ptr_q        <= 5'd0;
      skid_cnt_q           <= 6'd0;
      skid_s1_valid_q      <= 1'b0;
      skid_head_valid_q    <= 1'b0;
      tk_lane_q            <= 2'd0;
      tk_vocab_id_q        <= 18'd0;
      tk_s1_valid_q        <= 1'b0;
      tk_cand_valid_q      <= 1'b0;
      rd_skid_wr_ptr_q     <= 3'd0;
      rd_skid_rd_ptr_q     <= 3'd0;
      rd_skid_cnt_q        <= 4'd0;
      rd_skid_s1_valid_q   <= 1'b0;
      rd_skid_head_valid_q <= 1'b0;
      drain_rd_en_q        <= 1'b0;
      rd_vld_d0_q          <= 1'b0;
      rd_vld_d1_q          <= 1'b0;
      rd_vld_d2_q          <= 1'b0;
      drain_issue_done_q   <= 1'b1;
      drain_row_cnt_q      <= 3'd0;
      drain_beat_cnt_q     <= 11'd0;
      fa2_in_valid_q       <= 1'b0;
      res_s1_valid_q       <= 1'b0;
      res_valid_q          <= 1'b0;
      pf_drain_idle_q      <= 1'b1;
      pf_err_q             <= 1'b0;
    end else if (soft_clear_pulse) begin
      state_q              <= S_IDLE;
      cfg_batch_valid_q    <= 1'b0;
      drain_now_arm_q      <= 1'b0;
      drain_now_fire_q     <= 1'b0;
      tk_clear_q           <= 1'b1;
      skid_wr_ptr_q        <= 5'd0;
      skid_rd_ptr_q        <= 5'd0;
      skid_cnt_q           <= 6'd0;
      skid_s1_valid_q      <= 1'b0;
      skid_head_valid_q    <= 1'b0;
      tk_lane_q            <= 2'd0;
      tk_vocab_id_q        <= 18'd0;
      tk_s1_valid_q        <= 1'b0;
      tk_cand_valid_q      <= 1'b0;
      rd_skid_wr_ptr_q     <= 3'd0;
      rd_skid_rd_ptr_q     <= 3'd0;
      rd_skid_cnt_q        <= 4'd0;
      rd_skid_s1_valid_q   <= 1'b0;
      rd_skid_head_valid_q <= 1'b0;
      drain_rd_en_q        <= 1'b0;
      rd_vld_d0_q          <= 1'b0;
      rd_vld_d1_q          <= 1'b0;
      rd_vld_d2_q          <= 1'b0;
      drain_issue_done_q   <= 1'b1;
      drain_row_cnt_q      <= 3'd0;
      drain_beat_cnt_q     <= 11'd0;
      fa2_in_valid_q       <= 1'b0;
      res_s1_valid_q       <= 1'b0;
      res_valid_q          <= 1'b0;
      pf_drain_idle_q      <= 1'b1;
      pf_err_q             <= 1'b0;
    end else begin
      state_q          <= state_d;
      tk_clear_q       <= 1'b0;
      drain_now_fire_q <= 1'b0;
      drain_rd_en_q    <= rd_issue_fire;
      rd_vld_d0_q      <= rd_issue_fire;
      rd_vld_d1_q      <= rd_vld_d0_q;
      rd_vld_d2_q      <= rd_vld_d1_q;

      // Config Beat-0 / Beat-1 control flags.
      if (is_cfg_beat_a) begin
        cfg_batch_valid_q <= 1'b0;
        drain_now_arm_q   <= pf_ctrl_word_q[30];
        if (pf_ctrl_word_q[6:5] == DRAIN_LMH_TOPK) begin
          tk_clear_q <= 1'b1;
          tk_lane_q  <= 2'd0;
        end
      end else if (is_cfg_beat_b) begin
        cfg_batch_valid_q <= 1'b1;
        tk_vocab_id_q     <= pf_ctrl_word_q[21:4];
        if (drain_now_arm_q) begin
          drain_now_arm_q  <= 1'b0;
          drain_now_fire_q <= 1'b1;
        end
      end

      // Start S_ROW_DRAIN counters on transition out of S_IDLE.
      if ((state_q == S_IDLE) && (!s_axis_fa_in_tvalid) && row_drain_start) begin
        drain_issue_done_q   <= 1'b0;
        drain_row_cnt_q      <= 3'd0;
        drain_beat_cnt_q     <= 11'd0;
        rd_skid_wr_ptr_q     <= 3'd0;
        rd_skid_rd_ptr_q     <= 3'd0;
        rd_skid_cnt_q        <= 4'd0;
        rd_skid_s1_valid_q   <= 1'b0;
        rd_skid_head_valid_q <= 1'b0;
      end else begin
        if (rd_issue_fire) begin
          if (rd_is_final_beat) begin
            drain_issue_done_q <= 1'b1;
          end else if (rd_is_last_beat_row) begin
            drain_beat_cnt_q <= 11'd0;
            drain_row_cnt_q  <= drain_row_cnt_q + 3'd1;
          end else begin
            drain_beat_cnt_q <= drain_beat_cnt_q + 11'd1;
          end
        end

        if (i_drain_rd_valid) begin
          rd_skid_wr_ptr_q <= rd_skid_wr_ptr_q + 3'd1;
        end
        if (rd_skid_ram_pop) begin
          rd_skid_rd_ptr_q <= rd_skid_rd_ptr_q + 3'd1;
        end
        case ({i_drain_rd_valid, rd_skid_ram_pop})
          2'b10:   rd_skid_cnt_q <= rd_skid_cnt_q + 4'd1;
          2'b01:   rd_skid_cnt_q <= rd_skid_cnt_q - 4'd1;
          default: rd_skid_cnt_q <= rd_skid_cnt_q;
        endcase
        if (rd_skid_ram_pop) begin
          rd_skid_s1_valid_q <= 1'b1;
        end else if (rd_skid_head_can_load) begin
          rd_skid_s1_valid_q <= 1'b0;
        end
        if (rd_skid_s1_valid_q && rd_skid_head_can_load) begin
          rd_skid_head_valid_q <= 1'b1;
        end else if (rd_skid_pop) begin
          rd_skid_head_valid_q <= 1'b0;
        end
      end

      // Unified 32-deep direct Skid FIFO pointers, count, and 2-stage prefetch valid flags.
      if (i_direct_valid) begin
        skid_wr_ptr_q <= skid_wr_ptr_q + 5'd1;
      end
      if (skid_ram_pop) begin
        skid_rd_ptr_q <= skid_rd_ptr_q + 5'd1;
      end
      case ({i_direct_valid, skid_ram_pop})
        2'b10:   skid_cnt_q <= skid_cnt_q + 6'd1;
        2'b01:   skid_cnt_q <= skid_cnt_q - 6'd1;
        default: skid_cnt_q <= skid_cnt_q;
      endcase
      if (skid_ram_pop) begin
        skid_s1_valid_q <= 1'b1;
      end else if (skid_head_can_load) begin
        skid_s1_valid_q <= 1'b0;
      end
      if (skid_s1_valid_q && skid_head_can_load) begin
        skid_head_valid_q <= 1'b1;
      end else if (skid_pop) begin
        skid_head_valid_q <= 1'b0;
      end

      // 1-stage FA-2 bypass input valid flag.
      if (fa2_in_accept) begin
        fa2_in_valid_q <= 1'b1;
      end else if (fa2_accept) begin
        fa2_in_valid_q <= 1'b0;
      end

      // 2-stage TopK candidate unpack pipeline: S1 (lane mux + OOB) -> S2 (clamp + fp32_to_key).
      if (tk_unpack_fire) begin
        tk_lane_q     <= tk_lane_q + 2'd1;
        tk_vocab_id_q <= tk_vocab_id_q + 18'd1;
        tk_s1_valid_q <= 1'b1;
      end else if (tk_cand_can_load) begin
        tk_s1_valid_q <= 1'b0;
      end

      if (tk_s1_valid_q && tk_cand_can_load) begin
        tk_cand_valid_q <= 1'b1;
      end else if (tk_cand_valid_q && i_tk_cand_ready) begin
        tk_cand_valid_q <= 1'b0;
      end

      // 2-stage registered m_axis_res valid handshake (S1 mux reg -> S2 output reg).
      if (res_s1_load) begin
        res_s1_valid_q <= 1'b1;
      end else if (res_can_load) begin
        res_s1_valid_q <= 1'b0;
      end

      if (res_s1_valid_q && res_can_load) begin
        res_valid_q <= 1'b1;
      end else if (res_hs) begin
        res_valid_q <= 1'b0;
      end

      if (upstream_err_any || skid_overflow_err || rd_skid_overflow_err) begin
        pf_err_q <= 1'b1;
      end

      pf_drain_idle_q <= (!upstream_busy_any) && (state_q == S_IDLE) &&
          (!drain_now_arm_q) && (!drain_now_fire_q) && (!fa2_in_valid_q) &&
          (!res_s1_valid_q) && (!res_valid_q) && (!i_tk_busy) &&
          (!tk_s1_valid_q) && (!tk_cand_valid_q) &&
          (!rd_skid_s1_valid_q) && (!rd_skid_head_valid_q) &&
          (rd_skid_cnt_q == 4'd0) && (!direct_has_data) &&
          (!i_row_store_done) && (!i_direct_valid) &&
          (!s_axis_fa_in_tvalid) && (!i_pf_ctrl_valid) && (!pf_ctrl_valid_q);
    end
  end

  // Reset-free configuration shadow, FA-2 slice, TopK candidate, and output payload regs.
  // rtl-quality: allow sequential-block-without-reset -- reset-free drain datapath registers
  always_ff @(posedge i_clk) begin
    if (is_cfg_beat_a) begin
      cfg_w8_mode_q      <= pf_ctrl_word_q[4];
      cfg_drain_mode_q   <= pf_ctrl_word_q[6:5];
      cfg_band_en_q      <= pf_ctrl_word_q[10:8];
      cfg_row_base_q     <= pf_ctrl_word_q[16:11];
      cfg_total_n_blks_q <= pf_ctrl_word_q[25:17];
      cfg_row_drain_en_q <= pf_ctrl_word_q[29];
      cfg_res_moe_gate_q <= pf_ctrl_word_q[31];
      cfg_n_blk_base_q   <= 8'd0;
    end else if (is_cfg_beat_b) begin
      cfg_vocab_valid_q <= pf_ctrl_word_q[39:22];
      cfg_n_blk_base_q  <= pf_ctrl_word_q[47:40];
      cfg_batch_m_q     <= pf_ctrl_word_q[63:56];
    end

    if ((state_q == S_IDLE) && (!s_axis_fa_in_tvalid) && row_drain_start) begin
      drain_rows_tot_q  <= calc_active_rows;
      drain_beats_row_q <= calc_beats_per_row;
      drain_beat_base_q <= calc_beat_base;
    end

    if (rd_issue_fire) begin
      drain_rd_addr_q <= {rd_eff_row, rd_abs_beat[8:0]};
      rd_last_d0_q    <= rd_is_final_beat;
    end
    rd_last_d1_q <= rd_last_d0_q;
    rd_last_d2_q <= rd_last_d1_q;

    // Stage-2 elastic prefetch head registers decoupled from LUTRAM arrays.
    if (skid_s1_valid_q && skid_head_can_load) begin
      skid_head_q <= skid_s1_q;
    end
    if (rd_skid_s1_valid_q && rd_skid_head_can_load) begin
      rd_skid_head_q <= rd_skid_s1_q;
    end

    // 1-stage FA-2 bypass input payload register.
    if (fa2_in_accept) begin
      fa2_in_data_q <= s_axis_fa_in_tdata;
      fa2_in_user_q <= s_axis_fa_in_tuser;
      fa2_in_last_q <= s_axis_fa_in_tlast;
    end

    // Stage-1 TopK unpack register (lane mux + OOB flag).
    if (tk_unpack_fire) begin
      tk_s1_raw_q  <= tk_lane_raw;
      tk_s1_oob_q  <= tk_is_oob;
      tk_s1_id_q   <= tk_vocab_id_q;
      tk_s1_last_q <= tk_cand_last_d;
    end

    // Stage-2 TopK candidate output register (clamp + fp32_to_key).
    if (tk_s1_valid_q && tk_cand_can_load) begin
      tk_cand_key_q  <= fp32_to_key(tk_score_clamped);
      tk_cand_nz_q   <= (tk_score_clamped == FP32_NEG_ZERO);
      tk_cand_id_q   <= tk_s1_id_q;
      tk_cand_last_q <= tk_s1_last_q;
    end

    // Stage-1 m_axis_res payload mux register.
    if (fa2_accept) begin
      res_s1_data_q <= fa2_in_data_q;
      res_s1_user_q <= fa2_in_user_q;
      res_s1_last_q <= fa2_in_last_q;
    end else if (rd_skid_pop) begin
      res_s1_data_q <= rd_skid_head_q[127:0];
      res_s1_user_q <= res_tuser_norm;
      res_s1_last_q <= rd_skid_head_q[128];
    end else if (direct_stream_pop) begin
      res_s1_data_q <= skid_head_q[127:0];
      res_s1_user_q <= res_tuser_norm;
      res_s1_last_q <= skid_head_q[128];
    end else if (tk_out_accept) begin
      res_s1_data_q <= i_tk_out_data;
      res_s1_user_q <= airtllm_pkg::TUSER_RES_TOPK16;
      res_s1_last_q <= i_tk_out_last;
    end

    // Stage-2 m_axis_res output register.
    if (res_s1_valid_q && res_can_load) begin
      res_data_q <= res_s1_data_q;
      res_user_q <= res_s1_user_q;
      res_last_q <= res_s1_last_q;
    end
  end
endmodule
