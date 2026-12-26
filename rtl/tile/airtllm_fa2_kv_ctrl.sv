// Lean FA-2 KV descriptor, credit, gamma, and LUTRAM/BRAM F-Compact 2g/cyc controller.
// RTL_STRUCTURE: behavioral
// RTL_CHILD_INSTANCE_SITES: 0
module airtllm_fa2_kv_ctrl (
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic        i_clk,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic        i_rst_n,
  // 1-cycle static pipe configuration broadcast from u_fa_macro_fsm
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic        i_pipe_cfg_valid,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic [95:0] i_pipe_cfg_word,
  // Tile descriptor stream from u_fa_kv_prefetch
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic        i_tile_desc_valid,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic        o_tile_desc_ready,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic [31:0] i_tile_desc_word,
  // 512b KV DDR read return handshake (data flows directly into 4x u_kv_slice128)
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic        i_kv_rd_valid,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic        o_kv_rd_ready,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic        i_kv_rd_last,
  // Credit and accepted-beat feedback to u_fa_kv_prefetch
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [7:0]  o_fifo_credit_q,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic        o_kv_beat_accepted_q,
  // Boot QKN-gamma 128b bypass handshake to u_fa_qkn_rope_eng (data from slice 0)
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic        o_gamma_valid,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic        i_gamma_ready,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic        o_gamma_last,
  // Registered static config outputs to sibling leaves
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic        o_hd128_en_q,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic        o_sw_soft_rst_q,
  // Clean single-signal LUTRAM/BRAM controls to 4x u_kv_slice128
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic        o_rx_wr_en,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [1:0]  o_rx_wr_ptr,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [1:0]  o_rx_rd_ptr,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic        o_gamma_push,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic        o_k_wr_en,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic        o_k_bram_rd,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic        o_k_s1_move,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic        o_k_pay_wr_en,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [1:0]  o_k_pay_wr_ptr,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [1:0]  o_k_pay_rd_ptr,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic        o_v_wr_en,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic        o_v_bram_rd,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic        o_v_s1_move,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic        o_v_pay_wr_en,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [1:0]  o_v_pay_wr_ptr,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [1:0]  o_v_pay_rd_ptr,
  // Header LUTRAM & payload unpack controls to u_kv_unpack_out
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic        o_k_hdr_wr_en,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic        o_k_hdr_wr_bank,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [1:0]  o_k_hdr_wr_sub,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic        o_k_hdr_rd_bank,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [1:0]  o_k_hdr_rd_hi,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [1:0]  o_k_hdr_rd_lo,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [1:0]  o_k_pay_sub_sel,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic        o_k_page_emit_fire,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic        o_k_tail_qk_fire,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic        o_k_tail_fwd_fire,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [15:0] o_k_page_user,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic        o_v_hdr_wr_en,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic        o_v_hdr_wr_bank,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [1:0]  o_v_hdr_wr_sub,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic        o_v_hdr_rd_bank,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [1:0]  o_v_hdr_rd_hi,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [1:0]  o_v_hdr_rd_lo,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [1:0]  o_v_pay_sub_sel,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic        o_v_page_emit_fire,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic        o_v_tail_vt_fire,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic        o_v_tail_fwd_fire,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [15:0] o_v_page_user,
  // BF16 tail tile control handoff to/from u_kv_tail_flush
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic        o_tail_start_q,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [31:0] o_tail_desc_q,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic        o_tail_k_valid_q,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic        i_tail_k_ready,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic        o_tail_v_valid_q,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic        i_tail_v_ready,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic        i_tail_qk_valid,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic        o_tail_qk_ready,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic        i_tail_qk_last,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic        i_tail_vt_valid,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic        o_tail_vt_ready,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic        i_tail_vt_last,
  // 160b K and VT AXIS output valid/ready/last control
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic        m_axis_qk_bfp_tvalid,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic        m_axis_qk_bfp_tready,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic        m_axis_qk_bfp_tlast,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic        m_axis_vt_bfp9_tvalid,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic        m_axis_vt_bfp9_tready,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic        m_axis_vt_bfp9_tlast
);
  localparam int unsigned DESC_DEPTH      = 16;
  localparam bit [7:0]    K_DEPTH_U8      = 8'd128;
  localparam bit [8:0]    V_DEPTH_U9      = 9'd256;
  localparam bit [7:0]    CRED_MARGIN_U8  = 8'd8;
  localparam bit [4:0]    IN_PAGE_REM_128 = 5'd19;
  localparam bit [4:0]    IN_PAGE_REM_64  = 5'd9;
  localparam bit [4:0]    IN_TAIL_REM_128 = 5'd3;
  localparam bit [4:0]    IN_TAIL_REM_64  = 5'd1;
  localparam bit [5:0]    ISS_PAGE_REM128 = 6'd19;
  localparam bit [5:0]    ISS_PAGE_REM64  = 6'd9;
  localparam bit [5:0]    EMIT_LAST_128   = 6'd63;
  localparam bit [5:0]    EMIT_LAST_64    = 6'd31;

  // Stage-2 local synchronous reset leaf.
  (* CLOCK_BUFFER_TYPE = "NONE", equivalent_register_removal = "no",
     shreg_extract = "no", keep = "true" *)
  logic local_rst_n_q;

  // Hard-reset-only 3-FF reset/config pulse capture.
  logic        rst_released_q;
  logic        cfg_apply_q;
  logic        cfg_soft_rst_q;

  // Unified hard + soft reset control registers (100% aligned reset sets).
  logic        gamma_bypass_q;
  logic        tail_ready_q;
  logic [16:0] hist_pages_rem_q;
  logic        hist_pages_done_q;
  logic [7:0]  k_free_q;
  logic [8:0]  v_free_q;
  logic        k_has_room_q;
  logic        v_has_room_q;
  logic [7:0]  min_free_q;
  logic [7:0]  fifo_credit_reg_q;
  logic        kv_beat_acc_q;

  logic [2:0]  rx_wr_ptr_q;
  logic [2:0]  rx_rd_ptr_q;
  logic        gamma_valid_q;
  logic        gamma_last_q;
  logic [4:0]  desc_wr_ptr_q;
  logic [4:0]  in_desc_rd_ptr_q;
  logic [4:0]  k_desc_rd_ptr_q;
  logic [4:0]  v_desc_rd_ptr_q;
  logic        in_desc_valid_q;
  logic        k_desc_valid_q;
  logic        v_desc_valid_q;
  logic        k_rd_vld_d1_q;
  logic        k_rd_vld_d2_q;
  logic        v_rd_vld_d1_q;
  logic        v_rd_vld_d2_q;

  // K-channel LUTRAM header/payload ring & emit control registers.
  logic        k_iss_active_q;
  logic        k_iss_is_tail_q;
  logic        k_hdr_wr_bank_q;
  logic [1:0]  k_hdr_wr_sub_q;
  logic        k_hdr_rd_bank_q;
  logic [1:0]  k_hdr_cnt_q;
  logic [1:0]  k_pay_wr_ptr_q;
  logic [1:0]  k_pay_rd_ptr_q;
  logic [2:0]  k_pay_cnt_q;
  logic        k_emit_active_q;
  logic        k_emit_is_tail_q;
  logic        k_pend_valid_q;
  logic        k_tail_k_done_q;
  logic        k_tail_out_done_q;
  logic        tail_start_q;
  logic        tail_k_valid_q;
  logic        qk_out_valid_q;
  logic        qk_out_last_q;

  // V-channel LUTRAM header/payload ring & emit control registers.
  logic        v_iss_active_q;
  logic        v_iss_is_tail_q;
  logic        v_hdr_wr_bank_q;
  logic [1:0]  v_hdr_wr_sub_q;
  logic        v_hdr_rd_bank_q;
  logic [1:0]  v_hdr_cnt_q;
  logic [1:0]  v_pay_wr_ptr_q;
  logic [1:0]  v_pay_rd_ptr_q;
  logic [2:0]  v_pay_cnt_q;
  logic        v_emit_active_q;
  logic        v_emit_is_tail_q;
  logic        v_pend_valid_q;
  logic        v_tail_v_done_q;
  logic        v_tail_out_done_q;
  logic        tail_v_valid_q;
  logic        vt_out_valid_q;
  logic        vt_out_last_q;

  // Reset-free static config shadow registers (written on i_pipe_cfg_valid before pass use).
  (* direct_reset = "no", extract_reset = "no" *)
  logic        cfg_tail_only_q;
  (* direct_reset = "no", extract_reset = "no" *)
  logic        cfg_hd128_q;
  (* direct_reset = "no", extract_reset = "no" *)
  logic        cfg_gamma_q;
  (* direct_reset = "no", extract_reset = "no" *)
  logic        cfg_tail_rdy_q;
  (* direct_reset = "no", extract_reset = "no" *)
  logic [16:0] cfg_nhist_q;
  (* direct_reset = "no", extract_reset = "no" *)
  logic        cfg_nhist_zero_q;
  (* direct_reset = "no", extract_reset = "no" *)
  logic        hd128_en_q;

  // Reset-free ingress last bits, counters, and descriptor metadata latches.
  (* direct_reset = "no", extract_reset = "no" *)
  logic [3:0]  rx_last_mem_q;
  (* direct_reset = "no", extract_reset = "no" *)
  logic [4:0]  in_beat_rem_q;
  (* direct_reset = "no", extract_reset = "no" *)
  logic        in_beat_last_q;
  (* direct_reset = "no", extract_reset = "no" *)
  logic        in_phase_v_q;
  (* direct_reset = "no", extract_reset = "no" *)
  logic [2:0]  in_tok_rem_q;
  (* direct_reset = "no", extract_reset = "no" *)
  logic        in_tok_last_q;

  (* direct_reset = "no", extract_reset = "no" *)
  logic [5:0]  k_iss_rem_q;
  (* direct_reset = "no", extract_reset = "no" *)
  logic        k_iss_at_last_q;
  (* direct_reset = "no", extract_reset = "no" *)
  logic [4:0]  k_iss_mb_oh_q;
  (* direct_reset = "no", extract_reset = "no" *)
  logic [5:0]  k_emit_cnt_q;
  (* direct_reset = "no", extract_reset = "no" *)
  logic        k_emit_last_q;
  (* direct_reset = "no", extract_reset = "no" *)
  logic [1:0]  k_tail_sub_q;

  (* direct_reset = "no", extract_reset = "no" *)
  logic [5:0]  v_iss_rem_q;
  (* direct_reset = "no", extract_reset = "no" *)
  logic        v_iss_at_last_q;
  (* direct_reset = "no", extract_reset = "no" *)
  logic [4:0]  v_iss_mb_oh_q;
  (* direct_reset = "no", extract_reset = "no" *)
  logic [5:0]  v_emit_cnt_q;
  (* direct_reset = "no", extract_reset = "no" *)
  logic        v_emit_last_q;
  (* direct_reset = "no", extract_reset = "no" *)
  logic [1:0]  v_tail_sub_q;

  (* direct_reset = "no", extract_reset = "no" *)
  logic        in_is_tail_q;
  (* direct_reset = "no", extract_reset = "no" *)
  logic [15:0] k_desc_q;
  (* direct_reset = "no", extract_reset = "no" *)
  logic [6:0]  v_desc_q;
  (* direct_reset = "no", extract_reset = "no" *)
  logic [9:0]  k_emit_meta_q;
  (* direct_reset = "no", extract_reset = "no" *)
  logic [9:0]  k_pend_meta_q;
  (* direct_reset = "no", extract_reset = "no" *)
  logic [1:0]  v_emit_fl_q;
  (* direct_reset = "no", extract_reset = "no" *)
  logic [1:0]  v_pend_fl_q;
  (* direct_reset = "no", extract_reset = "no" *)
  logic [15:0] tail_desc_q;

  // Three isolated single-write-port 16-deep distributed descriptor FIFOs.
  (* ram_style = "distributed" *)
  logic [4:0]  in_desc_mem [0:DESC_DEPTH-1];
  (* ram_style = "distributed" *)
  logic [15:0] k_desc_mem  [0:DESC_DEPTH-1];
  (* ram_style = "distributed" *)
  logic [6:0]  v_desc_mem  [0:DESC_DEPTH-1];

  // Combinational intermediates.
  logic        run_en;
  logic        cfg_blocking;
  logic        hd128_cfg_we;
  logic        rx_full;
  logic        rx_empty;
  logic        rx_valid;
  logic        in_desc_full;
  logic        k_desc_full;
  logic        v_desc_full;
  logic        in_desc_empty;
  logic        k_desc_empty;
  logic        v_desc_empty;
  logic        desc_fire;
  logic        in_desc_load;
  logic        k_desc_load;
  logic        v_desc_load;
  logic [4:0]  in_desc_rd_w;
  logic [15:0] k_desc_rd_w;
  logic [6:0]  v_desc_rd_w;
  logic [4:0]  in_init_rem;
  logic [2:0]  in_init_tok_rem;
  logic        in_tile_last_beat;
  logic        target_has_room;
  logic        kv_route_fire;
  logic        k_wr_en;
  logic        v_wr_en;
  logic        gamma_pop;
  logic        gamma_push;
  logic        rx_consume;
  logic        kv_rd_fire;
  logic [7:0]  min_free_d;
  logic        next_hist_done;
  logic        next_tail_ready;

  logic [5:0]  k_init_rem;
  logic        k_iss_is_hdr;
  logic        k_hdr_wr_fire;
  logic        k_hdr_wr_done;
  logic        k_pay_wr_fire;
  logic        k_fwft_pop;
  logic        k_s1_move;
  logic        k_bram_rd;
  logic        k_iss_last_beat;
  logic        qk_out_rdy_int;
  logic        k_page_emit_fire;
  logic        k_pay_sub_last;
  logic        k_page_mb_end;
  logic        k_hdr_pop;
  logic        k_tail_fwd_fire;
  logic        k_pay_pop;
  logic        k_tail_qk_fire;
  logic        k_tile_done;
  logic        k_can_pop_desc;
  logic        k_desc_pop;
  logic [2:0]  k_tok_idx;
  logic [2:0]  k_pair_idx;

  logic [5:0]  v_init_rem;
  logic        v_iss_is_hdr;
  logic        v_hdr_wr_fire;
  logic        v_hdr_wr_done;
  logic        v_pay_wr_fire;
  logic        v_fwft_pop;
  logic        v_s1_move;
  logic        v_bram_rd;
  logic        v_iss_last_beat;
  logic        vt_out_rdy_int;
  logic        v_page_emit_fire;
  logic        v_pay_sub_last;
  logic        v_page_mb_end;
  logic        v_hdr_pop;
  logic        v_tail_fwd_fire;
  logic        v_pay_pop;
  logic        v_tail_vt_fire;
  logic        v_tile_done;
  logic        v_can_pop_desc;
  logic        v_desc_pop;

  /* verilator lint_off UNUSEDSIGNAL */
  logic [73:0] pipe_cfg_unused;
  logic [15:0] tile_desc_hi_unused;
  logic [3:0]  k_desc_unused_bits;
  /* verilator lint_on UNUSEDSIGNAL */

  assign pipe_cfg_unused = {
    i_pipe_cfg_word[95:51],
    i_pipe_cfg_word[32:24],
    i_pipe_cfg_word[20:1]
  };
  assign tile_desc_hi_unused = i_tile_desc_word[31:16];
  assign k_desc_unused_bits  = {k_desc_q[3], k_desc_q[2:0]};

  // Stage-2 local synchronous reset leaf.
  // rtl-quality: allow sequential-block-without-reset -- Stage-2 synchronous reset register
  always_ff @(posedge i_clk) begin
    local_rst_n_q <= i_rst_n;
  end

  assign run_en       = !cfg_soft_rst_q;
  assign cfg_blocking = cfg_apply_q && (!cfg_tail_only_q);
  assign hd128_cfg_we = run_en && cfg_apply_q && (!cfg_tail_only_q);

  // 4-entry LUTRAM ingress FIFO full/empty via 1-bit wrap equality (registered ready!).
  assign rx_full       = (rx_wr_ptr_q[1:0] == rx_rd_ptr_q[1:0]) &&
                         (rx_wr_ptr_q[2]   != rx_rd_ptr_q[2]);
  assign rx_empty      = (rx_wr_ptr_q == rx_rd_ptr_q);
  assign rx_valid      = !rx_empty;
  assign o_kv_rd_ready = rst_released_q && run_en && (!cfg_blocking) && (!rx_full);
  assign kv_rd_fire    = i_kv_rd_valid && o_kv_rd_ready;

  // Descriptor queue full/empty checks via 1-bit wrap equality (zero 5b subtractors).
  assign in_desc_full  = (desc_wr_ptr_q[3:0] == in_desc_rd_ptr_q[3:0]) &&
                         (desc_wr_ptr_q[4]   != in_desc_rd_ptr_q[4]);
  assign k_desc_full   = (desc_wr_ptr_q[3:0] == k_desc_rd_ptr_q[3:0]) &&
                         (desc_wr_ptr_q[4]   != k_desc_rd_ptr_q[4]);
  assign v_desc_full   = (desc_wr_ptr_q[3:0] == v_desc_rd_ptr_q[3:0]) &&
                         (desc_wr_ptr_q[4]   != v_desc_rd_ptr_q[4]);
  assign in_desc_empty = (desc_wr_ptr_q == in_desc_rd_ptr_q);
  assign k_desc_empty  = (desc_wr_ptr_q == k_desc_rd_ptr_q);
  assign v_desc_empty  = (desc_wr_ptr_q == v_desc_rd_ptr_q);

  assign o_tile_desc_ready = rst_released_q && run_en && (!cfg_blocking) &&
                             (!in_desc_full) && (!k_desc_full) && (!v_desc_full);
  assign desc_fire         = i_tile_desc_valid && o_tile_desc_ready;

  // Async read taps from the three 16-deep distributed descriptor queues.
  assign in_desc_rd_w = in_desc_mem[in_desc_rd_ptr_q[3:0]];
  assign k_desc_rd_w  = k_desc_mem[k_desc_rd_ptr_q[3:0]];
  assign v_desc_rd_w  = v_desc_mem[v_desc_rd_ptr_q[3:0]];

  // Ingress K/V beat classification from registered down-counters.
  assign in_init_rem       = in_desc_rd_w[0]
      ? (hd128_en_q ? IN_TAIL_REM_128 : IN_TAIL_REM_64)
      : (hd128_en_q ? IN_PAGE_REM_128 : IN_PAGE_REM_64);
  assign in_init_tok_rem   = 3'(in_desc_rd_w[4:1] - 4'd1);
  assign in_tile_last_beat = in_beat_last_q && in_phase_v_q && ((!in_is_tail_q) || in_tok_last_q);

  assign target_has_room = in_phase_v_q ? v_has_room_q : k_has_room_q;
  assign kv_route_fire   = run_en && (!cfg_blocking) && (!gamma_bypass_q) && rx_valid &&
                           in_desc_valid_q && target_has_room;
  assign k_wr_en         = kv_route_fire && (!in_phase_v_q);
  assign v_wr_en         = kv_route_fire && in_phase_v_q;

  assign gamma_pop  = gamma_valid_q && i_gamma_ready;
  assign gamma_push = run_en && (!cfg_blocking) && gamma_bypass_q && rx_valid &&
                      (!gamma_valid_q);
  assign rx_consume = gamma_bypass_q ? gamma_push : kv_route_fire;

  // 2-stage registered credit: k_free_q <= 128, so v_free_q >= 128 directly picks k_free_q.
  assign min_free_d = (v_free_q[8] || v_free_q[7] || (k_free_q <= {1'b0, v_free_q[6:0]}))
      ? k_free_q : {1'b0, v_free_q[6:0]};

  always_comb begin
    next_tail_ready = tail_ready_q;
    next_hist_done  = hist_pages_done_q;
    if (cfg_apply_q) begin
      next_tail_ready = cfg_tail_rdy_q;
      if (!cfg_tail_only_q) begin
        next_hist_done = cfg_nhist_zero_q;
      end
    end else if (desc_fire && (!i_tile_desc_word[2])) begin
      next_hist_done = hist_pages_done_q || (hist_pages_rem_q == 17'd1);
    end
  end

  // K-channel: decoupled 2-level BRAM FWFT -> 8x128b hdr LUTRAM + 4x512b pay LUTRAM (0 tready!).
  assign k_init_rem      = k_desc_q[2]
      ? ((hd128_en_q ? {k_desc_q[7:4], 2'b00} : {1'b0, k_desc_q[7:4], 1'b0}) - 6'd1)
      : (hd128_en_q ? ISS_PAGE_REM128 : ISS_PAGE_REM64);
  assign k_iss_is_hdr    = (!k_iss_is_tail_q) && k_iss_mb_oh_q[0];
  assign k_hdr_wr_fire   = run_en && k_iss_active_q && k_iss_is_hdr &&
                           k_rd_vld_d2_q && (!k_hdr_cnt_q[1]);
  assign k_hdr_wr_done   = k_hdr_wr_fire && (k_hdr_wr_sub_q == 2'd3);
  assign k_pay_wr_fire   = run_en && k_iss_active_q && (!k_iss_is_hdr) &&
                           k_rd_vld_d2_q && (!k_pay_cnt_q[2]);
  assign k_fwft_pop      = k_hdr_wr_done || k_pay_wr_fire;
  assign k_s1_move       = k_rd_vld_d1_q && ((!k_rd_vld_d2_q) || k_fwft_pop);
  assign k_bram_rd       = run_en && (!k_free_q[7]) && ((!k_rd_vld_d1_q) || k_s1_move);
  assign k_iss_last_beat = k_fwft_pop && k_iss_at_last_q;

  assign qk_out_rdy_int   = (!qk_out_valid_q) || m_axis_qk_bfp_tready;
  assign k_page_emit_fire = run_en && k_emit_active_q && (!k_emit_is_tail_q) &&
                            (k_hdr_cnt_q != 2'd0) && (k_pay_cnt_q != 3'd0) && qk_out_rdy_int;
  assign k_pay_sub_last   = (k_emit_cnt_q[1:0] == 2'd3);
  assign k_page_mb_end    = (k_emit_cnt_q[3:0] == 4'hF);
  assign k_hdr_pop        = k_page_emit_fire && k_page_mb_end;
  assign k_tail_fwd_fire  = run_en && k_emit_active_q && k_emit_is_tail_q &&
                            (!k_tail_k_done_q) && (k_pay_cnt_q != 3'd0) &&
                            ((!tail_k_valid_q) || i_tail_k_ready);
  assign k_pay_pop        = (k_page_emit_fire && k_pay_sub_last) ||
                            (k_tail_fwd_fire && (k_tail_sub_q == 2'd3));
  assign o_tail_qk_ready  = rst_released_q && run_en && k_emit_active_q && k_emit_is_tail_q &&
                            (!k_tail_out_done_q) && qk_out_rdy_int;
  assign k_tail_qk_fire   = i_tail_qk_valid && o_tail_qk_ready;
  assign k_tile_done      = (k_page_emit_fire && k_emit_last_q) ||
                            (k_emit_active_q && k_emit_is_tail_q && k_tail_k_done_q &&
                             (k_tail_out_done_q || (k_tail_qk_fire && i_tail_qk_last)));
  assign k_can_pop_desc   = (!k_iss_active_q) && (!k_pend_valid_q) &&
                            ((!k_emit_active_q) || ((!k_desc_q[2]) && (!k_emit_is_tail_q)));
  assign k_desc_pop       = run_en && k_desc_valid_q && k_can_pop_desc;
  assign k_tok_idx        = hd128_en_q ? k_emit_cnt_q[5:3] : k_emit_cnt_q[4:2];
  assign k_pair_idx       = hd128_en_q ? k_emit_cnt_q[2:0] : {1'b0, k_emit_cnt_q[1:0]};

  // V-channel: identical decoupled 2-level BRAM FWFT -> LUTRAM header/payload rings.
  assign v_init_rem      = v_desc_q[2]
      ? ((hd128_en_q ? {v_desc_q[6:3], 2'b00} : {1'b0, v_desc_q[6:3], 1'b0}) - 6'd1)
      : (hd128_en_q ? ISS_PAGE_REM128 : ISS_PAGE_REM64);
  assign v_iss_is_hdr    = (!v_iss_is_tail_q) && v_iss_mb_oh_q[0];
  assign v_hdr_wr_fire   = run_en && v_iss_active_q && v_iss_is_hdr &&
                           v_rd_vld_d2_q && (!v_hdr_cnt_q[1]);
  assign v_hdr_wr_done   = v_hdr_wr_fire && (v_hdr_wr_sub_q == 2'd3);
  assign v_pay_wr_fire   = run_en && v_iss_active_q && (!v_iss_is_hdr) &&
                           v_rd_vld_d2_q && (!v_pay_cnt_q[2]);
  assign v_fwft_pop      = v_hdr_wr_done || v_pay_wr_fire;
  assign v_s1_move       = v_rd_vld_d1_q && ((!v_rd_vld_d2_q) || v_fwft_pop);
  assign v_bram_rd       = run_en && (!v_free_q[8]) && ((!v_rd_vld_d1_q) || v_s1_move);
  assign v_iss_last_beat = v_fwft_pop && v_iss_at_last_q;

  assign vt_out_rdy_int   = (!vt_out_valid_q) || m_axis_vt_bfp9_tready;
  assign v_page_emit_fire = run_en && v_emit_active_q && (!v_emit_is_tail_q) &&
                            (v_hdr_cnt_q != 2'd0) && (v_pay_cnt_q != 3'd0) && vt_out_rdy_int;
  assign v_pay_sub_last   = (v_emit_cnt_q[1:0] == 2'd3);
  assign v_page_mb_end    = (v_emit_cnt_q[3:0] == 4'hF);
  assign v_hdr_pop        = v_page_emit_fire && v_page_mb_end;
  assign v_tail_fwd_fire  = run_en && v_emit_active_q && v_emit_is_tail_q &&
                            (!v_tail_v_done_q) && (v_pay_cnt_q != 3'd0) &&
                            ((!tail_v_valid_q) || i_tail_v_ready);
  assign v_pay_pop        = (v_page_emit_fire && v_pay_sub_last) ||
                            (v_tail_fwd_fire && (v_tail_sub_q == 2'd3));
  assign o_tail_vt_ready  = rst_released_q && run_en && v_emit_active_q && v_emit_is_tail_q &&
                            (!v_tail_out_done_q) && vt_out_rdy_int;
  assign v_tail_vt_fire   = i_tail_vt_valid && o_tail_vt_ready;
  assign v_tile_done      = (v_page_emit_fire && v_emit_last_q) ||
                            (v_emit_active_q && v_emit_is_tail_q && v_tail_v_done_q &&
                             (v_tail_out_done_q || (v_tail_vt_fire && i_tail_vt_last)));
  assign v_can_pop_desc   = (!v_iss_active_q) && (!v_pend_valid_q) &&
                            ((!v_emit_active_q) || ((!v_desc_q[2]) && (!v_emit_is_tail_q)));
  assign v_desc_pop       = run_en && v_desc_valid_q && v_can_pop_desc;

  // Descriptor table 1-entry output prefetch triggers.
  assign in_desc_load = (!in_desc_empty) &&
                        ((!in_desc_valid_q) || (kv_route_fire && in_tile_last_beat));
  assign k_desc_load  = (!k_desc_empty) && ((!k_desc_valid_q) || k_desc_pop);
  assign v_desc_load  = (!v_desc_empty) && ((!v_desc_valid_q) || v_desc_pop);

  // Block 1: Hard-reset-only 3-FF reset release & 1-cycle config/soft-reset strobe capture.
  always_ff @(posedge i_clk) begin
    if (!local_rst_n_q) begin
      rst_released_q <= 1'b0;
      cfg_apply_q    <= 1'b0;
      cfg_soft_rst_q <= 1'b0;
    end else begin
      rst_released_q <= 1'b1;
      cfg_soft_rst_q <= i_pipe_cfg_valid && i_pipe_cfg_word[50];
      cfg_apply_q    <= i_pipe_cfg_valid && (!i_pipe_cfg_word[50]);
    end
  end

  // Block 2: Unified hard + soft reset control registers (100% identical register sets).
  always_ff @(posedge i_clk) begin
    if (!local_rst_n_q) begin
      gamma_bypass_q    <= 1'b0;
      tail_ready_q      <= 1'b1;
      hist_pages_rem_q  <= 17'd0;
      hist_pages_done_q <= 1'b1;
      k_free_q          <= K_DEPTH_U8;
      v_free_q          <= V_DEPTH_U9;
      k_has_room_q      <= 1'b1;
      v_has_room_q      <= 1'b1;
      min_free_q        <= K_DEPTH_U8;
      fifo_credit_reg_q <= 8'd0;
      kv_beat_acc_q     <= 1'b0;
      rx_wr_ptr_q       <= 3'd0;
      rx_rd_ptr_q       <= 3'd0;
      gamma_valid_q     <= 1'b0;
      gamma_last_q      <= 1'b0;
      desc_wr_ptr_q     <= 5'd0;
      in_desc_rd_ptr_q  <= 5'd0;
      k_desc_rd_ptr_q   <= 5'd0;
      v_desc_rd_ptr_q   <= 5'd0;
      in_desc_valid_q   <= 1'b0;
      k_desc_valid_q    <= 1'b0;
      v_desc_valid_q    <= 1'b0;
      k_rd_vld_d1_q     <= 1'b0;
      k_rd_vld_d2_q     <= 1'b0;
      v_rd_vld_d1_q     <= 1'b0;
      v_rd_vld_d2_q     <= 1'b0;
      k_iss_active_q    <= 1'b0;
      k_iss_is_tail_q   <= 1'b0;
      k_hdr_wr_bank_q   <= 1'b0;
      k_hdr_wr_sub_q    <= 2'd0;
      k_hdr_rd_bank_q   <= 1'b0;
      k_hdr_cnt_q       <= 2'd0;
      k_pay_wr_ptr_q    <= 2'd0;
      k_pay_rd_ptr_q    <= 2'd0;
      k_pay_cnt_q       <= 3'd0;
      k_emit_active_q   <= 1'b0;
      k_emit_is_tail_q  <= 1'b0;
      k_pend_valid_q    <= 1'b0;
      k_tail_k_done_q   <= 1'b0;
      k_tail_out_done_q <= 1'b0;
      tail_start_q      <= 1'b0;
      tail_k_valid_q    <= 1'b0;
      qk_out_valid_q    <= 1'b0;
      qk_out_last_q     <= 1'b0;
      v_iss_active_q    <= 1'b0;
      v_iss_is_tail_q   <= 1'b0;
      v_hdr_wr_bank_q   <= 1'b0;
      v_hdr_wr_sub_q    <= 2'd0;
      v_hdr_rd_bank_q   <= 1'b0;
      v_hdr_cnt_q       <= 2'd0;
      v_pay_wr_ptr_q    <= 2'd0;
      v_pay_rd_ptr_q    <= 2'd0;
      v_pay_cnt_q       <= 3'd0;
      v_emit_active_q   <= 1'b0;
      v_emit_is_tail_q  <= 1'b0;
      v_pend_valid_q    <= 1'b0;
      v_tail_v_done_q   <= 1'b0;
      v_tail_out_done_q <= 1'b0;
      tail_v_valid_q    <= 1'b0;
      vt_out_valid_q    <= 1'b0;
      vt_out_last_q     <= 1'b0;
    end else if (cfg_soft_rst_q) begin
      gamma_bypass_q    <= 1'b0;
      tail_ready_q      <= 1'b1;
      hist_pages_rem_q  <= 17'd0;
      hist_pages_done_q <= 1'b1;
      k_free_q          <= K_DEPTH_U8;
      v_free_q          <= V_DEPTH_U9;
      k_has_room_q      <= 1'b1;
      v_has_room_q      <= 1'b1;
      min_free_q        <= K_DEPTH_U8;
      fifo_credit_reg_q <= 8'd0;
      kv_beat_acc_q     <= 1'b0;
      rx_wr_ptr_q       <= 3'd0;
      rx_rd_ptr_q       <= 3'd0;
      gamma_valid_q     <= 1'b0;
      gamma_last_q      <= 1'b0;
      desc_wr_ptr_q     <= 5'd0;
      in_desc_rd_ptr_q  <= 5'd0;
      k_desc_rd_ptr_q   <= 5'd0;
      v_desc_rd_ptr_q   <= 5'd0;
      in_desc_valid_q   <= 1'b0;
      k_desc_valid_q    <= 1'b0;
      v_desc_valid_q    <= 1'b0;
      k_rd_vld_d1_q     <= 1'b0;
      k_rd_vld_d2_q     <= 1'b0;
      v_rd_vld_d1_q     <= 1'b0;
      v_rd_vld_d2_q     <= 1'b0;
      k_iss_active_q    <= 1'b0;
      k_iss_is_tail_q   <= 1'b0;
      k_hdr_wr_bank_q   <= 1'b0;
      k_hdr_wr_sub_q    <= 2'd0;
      k_hdr_rd_bank_q   <= 1'b0;
      k_hdr_cnt_q       <= 2'd0;
      k_pay_wr_ptr_q    <= 2'd0;
      k_pay_rd_ptr_q    <= 2'd0;
      k_pay_cnt_q       <= 3'd0;
      k_emit_active_q   <= 1'b0;
      k_emit_is_tail_q  <= 1'b0;
      k_pend_valid_q    <= 1'b0;
      k_tail_k_done_q   <= 1'b0;
      k_tail_out_done_q <= 1'b0;
      tail_start_q      <= 1'b0;
      tail_k_valid_q    <= 1'b0;
      qk_out_valid_q    <= 1'b0;
      qk_out_last_q     <= 1'b0;
      v_iss_active_q    <= 1'b0;
      v_iss_is_tail_q   <= 1'b0;
      v_hdr_wr_bank_q   <= 1'b0;
      v_hdr_wr_sub_q    <= 2'd0;
      v_hdr_rd_bank_q   <= 1'b0;
      v_hdr_cnt_q       <= 2'd0;
      v_pay_wr_ptr_q    <= 2'd0;
      v_pay_rd_ptr_q    <= 2'd0;
      v_pay_cnt_q       <= 3'd0;
      v_emit_active_q   <= 1'b0;
      v_emit_is_tail_q  <= 1'b0;
      v_pend_valid_q    <= 1'b0;
      v_tail_v_done_q   <= 1'b0;
      v_tail_out_done_q <= 1'b0;
      tail_v_valid_q    <= 1'b0;
      vt_out_valid_q    <= 1'b0;
      vt_out_last_q     <= 1'b0;
    end else begin
      tail_start_q <= 1'b0;

      // Active pass config & overlap tail-credit gate.
      if (cfg_apply_q) begin
        tail_ready_q <= cfg_tail_rdy_q;
        if (!cfg_tail_only_q) begin
          gamma_bypass_q    <= cfg_gamma_q;
          hist_pages_rem_q  <= cfg_nhist_q;
          hist_pages_done_q <= cfg_nhist_zero_q;
        end
      end else if (desc_fire && (!i_tile_desc_word[2]) && (!hist_pages_done_q)) begin
        hist_pages_rem_q  <= hist_pages_rem_q - 17'd1;
        hist_pages_done_q <= (hist_pages_rem_q == 17'd1);
      end

      if ((!next_tail_ready) && next_hist_done) begin
        fifo_credit_reg_q <= 8'd0;
      end else if (min_free_q > CRED_MARGIN_U8) begin
        fifo_credit_reg_q <= min_free_q - CRED_MARGIN_U8;
      end else begin
        fifo_credit_reg_q <= 8'd0;
      end
      kv_beat_acc_q <= (!gamma_bypass_q) && kv_rd_fire;

      // Free-slot up/down counters, pre-decoded non-zero flags, & Stage-1 min pipeline.
      if (k_wr_en && (!k_bram_rd)) begin
        k_free_q     <= k_free_q - 8'd1;
        k_has_room_q <= (k_free_q != 8'd1);
      end else if ((!k_wr_en) && k_bram_rd) begin
        k_free_q     <= k_free_q + 8'd1;
        k_has_room_q <= 1'b1;
      end
      if (v_wr_en && (!v_bram_rd)) begin
        v_free_q     <= v_free_q - 9'd1;
        v_has_room_q <= (v_free_q != 9'd1);
      end else if ((!v_wr_en) && v_bram_rd) begin
        v_free_q     <= v_free_q + 9'd1;
        v_has_room_q <= 1'b1;
      end
      min_free_q <= min_free_d;

      // 4-entry LUTRAM ingress FIFO pointers & boot gamma valids.
      if (kv_rd_fire) begin
        rx_wr_ptr_q <= rx_wr_ptr_q + 3'd1;
      end
      if (rx_consume) begin
        rx_rd_ptr_q <= rx_rd_ptr_q + 3'd1;
      end
      if (gamma_push) begin
        gamma_valid_q <= 1'b1;
        gamma_last_q  <= rx_last_mem_q[rx_rd_ptr_q[1:0]];
      end else if (gamma_pop) begin
        gamma_valid_q <= 1'b0;
      end

      // Descriptor queue pointers & 1-entry prefetched valids.
      if (desc_fire) begin
        desc_wr_ptr_q <= desc_wr_ptr_q + 5'd1;
      end
      if (in_desc_load) begin
        in_desc_rd_ptr_q <= in_desc_rd_ptr_q + 5'd1;
        in_desc_valid_q  <= 1'b1;
      end else if (kv_route_fire && in_tile_last_beat) begin
        in_desc_valid_q <= 1'b0;
      end
      if (k_desc_load) begin
        k_desc_rd_ptr_q <= k_desc_rd_ptr_q + 5'd1;
        k_desc_valid_q  <= 1'b1;
      end else if (k_desc_pop) begin
        k_desc_valid_q <= 1'b0;
      end
      if (v_desc_load) begin
        v_desc_rd_ptr_q <= v_desc_rd_ptr_q + 5'd1;
        v_desc_valid_q  <= 1'b1;
      end else if (v_desc_pop) begin
        v_desc_valid_q <= 1'b0;
      end

      // Decoupled 2-stage BRAM FWFT valids (zero tready dependency).
      if (k_bram_rd) begin
        k_rd_vld_d1_q <= 1'b1;
      end else if (k_s1_move) begin
        k_rd_vld_d1_q <= 1'b0;
      end
      if (k_s1_move) begin
        k_rd_vld_d2_q <= 1'b1;
      end else if (k_fwft_pop) begin
        k_rd_vld_d2_q <= 1'b0;
      end

      if (v_bram_rd) begin
        v_rd_vld_d1_q <= 1'b1;
      end else if (v_s1_move) begin
        v_rd_vld_d1_q <= 1'b0;
      end
      if (v_s1_move) begin
        v_rd_vld_d2_q <= 1'b1;
      end else if (v_fwft_pop) begin
        v_rd_vld_d2_q <= 1'b0;
      end

      // K-channel issue, 2-bank LUTRAM header ring, 4-entry LUTRAM payload ring, & emit valids.
      if (k_desc_pop) begin
        k_iss_active_q  <= 1'b1;
        k_iss_is_tail_q <= k_desc_q[2];
        if (k_desc_q[2]) begin
          tail_start_q <= 1'b1;
        end
      end else if (k_iss_last_beat) begin
        k_iss_active_q <= 1'b0;
      end

      if (k_hdr_wr_fire) begin
        k_hdr_wr_sub_q <= k_hdr_wr_sub_q + 2'd1;
      end
      if (k_hdr_wr_done) begin
        k_hdr_wr_bank_q <= ~k_hdr_wr_bank_q;
      end
      if (k_hdr_pop) begin
        k_hdr_rd_bank_q <= ~k_hdr_rd_bank_q;
      end
      if (k_hdr_wr_done && (!k_hdr_pop)) begin
        k_hdr_cnt_q <= k_hdr_cnt_q + 2'd1;
      end else if ((!k_hdr_wr_done) && k_hdr_pop) begin
        k_hdr_cnt_q <= k_hdr_cnt_q - 2'd1;
      end

      if (k_pay_wr_fire) begin
        k_pay_wr_ptr_q <= k_pay_wr_ptr_q + 2'd1;
      end
      if (k_pay_pop) begin
        k_pay_rd_ptr_q <= k_pay_rd_ptr_q + 2'd1;
      end
      if (k_pay_wr_fire && (!k_pay_pop)) begin
        k_pay_cnt_q <= k_pay_cnt_q + 3'd1;
      end else if ((!k_pay_wr_fire) && k_pay_pop) begin
        k_pay_cnt_q <= k_pay_cnt_q - 3'd1;
      end

      if (k_tile_done) begin
        k_tail_k_done_q   <= 1'b0;
        k_tail_out_done_q <= 1'b0;
        if (k_pend_valid_q) begin
          k_emit_active_q  <= 1'b1;
          k_emit_is_tail_q <= 1'b0;
          k_pend_valid_q   <= 1'b0;
        end else if (k_desc_pop) begin
          k_emit_active_q  <= 1'b1;
          k_emit_is_tail_q <= k_desc_q[2];
          k_pend_valid_q   <= 1'b0;
        end else begin
          k_emit_active_q  <= 1'b0;
          k_emit_is_tail_q <= 1'b0;
        end
      end else begin
        if (k_desc_pop) begin
          if (!k_emit_active_q) begin
            k_emit_active_q   <= 1'b1;
            k_emit_is_tail_q  <= k_desc_q[2];
            k_tail_k_done_q   <= 1'b0;
            k_tail_out_done_q <= 1'b0;
          end else begin
            k_pend_valid_q <= 1'b1;
          end
        end
        if (k_tail_fwd_fire && (k_tail_sub_q == 2'd3) &&
            (!k_iss_active_q) && (k_pay_cnt_q == 3'd1)) begin
          k_tail_k_done_q <= 1'b1;
        end
        if (k_tail_qk_fire && i_tail_qk_last) begin
          k_tail_out_done_q <= 1'b1;
        end
      end

      if (k_tail_fwd_fire) begin
        tail_k_valid_q <= 1'b1;
      end else if (tail_k_valid_q && i_tail_k_ready) begin
        tail_k_valid_q <= 1'b0;
      end
      if (k_page_emit_fire) begin
        qk_out_valid_q <= 1'b1;
        qk_out_last_q  <= k_emit_last_q;
      end else if (k_tail_qk_fire) begin
        qk_out_valid_q <= 1'b1;
        qk_out_last_q  <= i_tail_qk_last;
      end else if (qk_out_valid_q && m_axis_qk_bfp_tready) begin
        qk_out_valid_q <= 1'b0;
      end

      // V-channel issue, 2-bank LUTRAM header ring, 4-entry LUTRAM payload ring, & emit valids.
      if (v_desc_pop) begin
        v_iss_active_q  <= 1'b1;
        v_iss_is_tail_q <= v_desc_q[2];
      end else if (v_iss_last_beat) begin
        v_iss_active_q <= 1'b0;
      end

      if (v_hdr_wr_fire) begin
        v_hdr_wr_sub_q <= v_hdr_wr_sub_q + 2'd1;
      end
      if (v_hdr_wr_done) begin
        v_hdr_wr_bank_q <= ~v_hdr_wr_bank_q;
      end
      if (v_hdr_pop) begin
        v_hdr_rd_bank_q <= ~v_hdr_rd_bank_q;
      end
      if (v_hdr_wr_done && (!v_hdr_pop)) begin
        v_hdr_cnt_q <= v_hdr_cnt_q + 2'd1;
      end else if ((!v_hdr_wr_done) && v_hdr_pop) begin
        v_hdr_cnt_q <= v_hdr_cnt_q - 2'd1;
      end

      if (v_pay_wr_fire) begin
        v_pay_wr_ptr_q <= v_pay_wr_ptr_q + 2'd1;
      end
      if (v_pay_pop) begin
        v_pay_rd_ptr_q <= v_pay_rd_ptr_q + 2'd1;
      end
      if (v_pay_wr_fire && (!v_pay_pop)) begin
        v_pay_cnt_q <= v_pay_cnt_q + 3'd1;
      end else if ((!v_pay_wr_fire) && v_pay_pop) begin
        v_pay_cnt_q <= v_pay_cnt_q - 3'd1;
      end

      if (v_tile_done) begin
        v_tail_v_done_q   <= 1'b0;
        v_tail_out_done_q <= 1'b0;
        if (v_pend_valid_q) begin
          v_emit_active_q  <= 1'b1;
          v_emit_is_tail_q <= 1'b0;
          v_pend_valid_q   <= 1'b0;
        end else if (v_desc_pop) begin
          v_emit_active_q  <= 1'b1;
          v_emit_is_tail_q <= v_desc_q[2];
          v_pend_valid_q   <= 1'b0;
        end else begin
          v_emit_active_q  <= 1'b0;
          v_emit_is_tail_q <= 1'b0;
        end
      end else begin
        if (v_desc_pop) begin
          if (!v_emit_active_q) begin
            v_emit_active_q   <= 1'b1;
            v_emit_is_tail_q  <= v_desc_q[2];
            v_tail_v_done_q   <= 1'b0;
            v_tail_out_done_q <= 1'b0;
          end else begin
            v_pend_valid_q <= 1'b1;
          end
        end
        if (v_tail_fwd_fire && (v_tail_sub_q == 2'd3) &&
            (!v_iss_active_q) && (v_pay_cnt_q == 3'd1)) begin
          v_tail_v_done_q <= 1'b1;
        end
        if (v_tail_vt_fire && i_tail_vt_last) begin
          v_tail_out_done_q <= 1'b1;
        end
      end

      if (v_tail_fwd_fire) begin
        tail_v_valid_q <= 1'b1;
      end else if (tail_v_valid_q && i_tail_v_ready) begin
        tail_v_valid_q <= 1'b0;
      end
      if (v_page_emit_fire) begin
        vt_out_valid_q <= 1'b1;
        vt_out_last_q  <= v_emit_last_q;
      end else if (v_tail_vt_fire) begin
        vt_out_valid_q <= 1'b1;
        vt_out_last_q  <= i_tail_vt_last;
      end else if (vt_out_valid_q && m_axis_vt_bfp9_tready) begin
        vt_out_valid_q <= 1'b0;
      end
    end
  end

  // Block 3: Isolated single-write-port exact-width distributed descriptor FIFOs.
  // rtl-quality: allow sequential-block-without-reset -- isolated 1R1W distributed desc RAMs
  always_ff @(posedge i_clk) begin
    if (desc_fire) begin
      in_desc_mem[desc_wr_ptr_q[3:0]] <= {i_tile_desc_word[7:4], i_tile_desc_word[2]};
      k_desc_mem[desc_wr_ptr_q[3:0]]  <= i_tile_desc_word[15:0];
      v_desc_mem[desc_wr_ptr_q[3:0]]  <= {i_tile_desc_word[7:4], i_tile_desc_word[2:0]};
    end
  end

  // Block 4: Reset-free static cfg registers, ingress last bits, counters, & desc latches.
  // rtl-quality: allow sequential-block-without-reset -- reset-free static cfg & counters
  always_ff @(posedge i_clk) begin
    if (i_pipe_cfg_valid && (!i_pipe_cfg_word[50])) begin
      cfg_tail_only_q <= i_pipe_cfg_word[23];
      cfg_tail_rdy_q  <= i_pipe_cfg_word[22];
      if (!i_pipe_cfg_word[23]) begin
        cfg_hd128_q      <= i_pipe_cfg_word[0];
        cfg_gamma_q      <= i_pipe_cfg_word[21];
        cfg_nhist_q      <= i_pipe_cfg_word[49:33];
        cfg_nhist_zero_q <= (i_pipe_cfg_word[49:33] == 17'd0);
      end
    end
    if (hd128_cfg_we) begin
      hd128_en_q <= cfg_hd128_q;
    end

    if (kv_rd_fire) begin
      rx_last_mem_q[rx_wr_ptr_q[1:0]] <= i_kv_rd_last;
    end

    // Prefetch descriptor latches & ingress down-counters (initialized on in_desc_load).
    if (in_desc_load) begin
      in_is_tail_q   <= in_desc_rd_w[0];
      in_beat_rem_q  <= in_init_rem;
      in_beat_last_q <= (in_init_rem == 5'd0);
      in_phase_v_q   <= 1'b0;
      in_tok_rem_q   <= in_init_tok_rem;
      in_tok_last_q  <= (in_init_tok_rem == 3'd0);
    end else if (kv_route_fire) begin
      if (in_beat_last_q) begin
        in_beat_rem_q  <= in_is_tail_q
            ? (hd128_en_q ? IN_TAIL_REM_128 : IN_TAIL_REM_64)
            : (hd128_en_q ? IN_PAGE_REM_128 : IN_PAGE_REM_64);
        in_beat_last_q <= 1'b0;
        if (!in_phase_v_q) begin
          in_phase_v_q <= 1'b1;
        end else begin
          in_phase_v_q <= 1'b0;
          if (in_is_tail_q && (!in_tok_last_q)) begin
            in_tok_rem_q  <= in_tok_rem_q - 3'd1;
            in_tok_last_q <= (in_tok_rem_q == 3'd1);
          end
        end
      end else begin
        in_beat_rem_q  <= in_beat_rem_q - 5'd1;
        in_beat_last_q <= (in_beat_rem_q == 5'd1);
      end
    end

    if (k_desc_load) begin
      k_desc_q <= k_desc_rd_w;
    end
    if (v_desc_load) begin
      v_desc_q <= v_desc_rd_w;
    end

    // K-channel reset-free issue & emit counters (initialized on k_desc_pop / k_tile_done).
    if (k_desc_pop) begin
      k_iss_rem_q     <= k_init_rem;
      k_iss_at_last_q <= (k_init_rem == 6'd0);
      k_iss_mb_oh_q   <= 5'b00001;
    end else if (k_fwft_pop) begin
      k_iss_rem_q     <= k_iss_rem_q - 6'd1;
      k_iss_at_last_q <= (k_iss_rem_q == 6'd1);
      k_iss_mb_oh_q   <= {k_iss_mb_oh_q[3:0], k_iss_mb_oh_q[4]};
    end

    if (k_tile_done || (k_desc_pop && (!k_emit_active_q))) begin
      k_emit_cnt_q  <= 6'd0;
      k_emit_last_q <= 1'b0;
      k_tail_sub_q  <= 2'd0;
    end else begin
      if (k_page_emit_fire) begin
        k_emit_cnt_q  <= k_emit_cnt_q + 6'd1;
        k_emit_last_q <= (k_emit_cnt_q == (hd128_en_q ? (EMIT_LAST_128 - 6'd1)
                                                      : (EMIT_LAST_64 - 6'd1)));
      end
      if (k_tail_fwd_fire) begin
        k_tail_sub_q <= k_tail_sub_q + 2'd1;
      end
    end

    if (k_tile_done) begin
      if (k_pend_valid_q) begin
        k_emit_meta_q <= k_pend_meta_q;
      end else if (k_desc_pop) begin
        k_emit_meta_q <= {k_desc_q[15:8], k_desc_q[1:0]};
      end
    end else if (k_desc_pop) begin
      if (!k_emit_active_q) begin
        k_emit_meta_q <= {k_desc_q[15:8], k_desc_q[1:0]};
      end else begin
        k_pend_meta_q <= {k_desc_q[15:8], k_desc_q[1:0]};
      end
    end
    if (k_desc_pop && k_desc_q[2]) begin
      tail_desc_q <= k_desc_q;
    end

    // V-channel reset-free issue & emit counters (initialized on v_desc_pop / v_tile_done).
    if (v_desc_pop) begin
      v_iss_rem_q     <= v_init_rem;
      v_iss_at_last_q <= (v_init_rem == 6'd0);
      v_iss_mb_oh_q   <= 5'b00001;
    end else if (v_fwft_pop) begin
      v_iss_rem_q     <= v_iss_rem_q - 6'd1;
      v_iss_at_last_q <= (v_iss_rem_q == 6'd1);
      v_iss_mb_oh_q   <= {v_iss_mb_oh_q[3:0], v_iss_mb_oh_q[4]};
    end

    if (v_tile_done || (v_desc_pop && (!v_emit_active_q))) begin
      v_emit_cnt_q  <= 6'd0;
      v_emit_last_q <= 1'b0;
      v_tail_sub_q  <= 2'd0;
    end else begin
      if (v_page_emit_fire) begin
        v_emit_cnt_q  <= v_emit_cnt_q + 6'd1;
        v_emit_last_q <= (v_emit_cnt_q == (hd128_en_q ? (EMIT_LAST_128 - 6'd1)
                                                      : (EMIT_LAST_64 - 6'd1)));
      end
      if (v_tail_fwd_fire) begin
        v_tail_sub_q <= v_tail_sub_q + 2'd1;
      end
    end

    if (v_tile_done) begin
      if (v_pend_valid_q) begin
        v_emit_fl_q <= v_pend_fl_q;
      end else if (v_desc_pop) begin
        v_emit_fl_q <= v_desc_q[1:0];
      end
    end else if (v_desc_pop) begin
      if (!v_emit_active_q) begin
        v_emit_fl_q <= v_desc_q[1:0];
      end else begin
        v_pend_fl_q <= v_desc_q[1:0];
      end
    end
  end

  // Outputs.
  assign o_fifo_credit_q      = fifo_credit_reg_q;
  assign o_kv_beat_accepted_q = kv_beat_acc_q;
  assign o_gamma_valid        = gamma_valid_q;
  assign o_gamma_last         = gamma_last_q;
  assign o_hd128_en_q         = hd128_en_q;
  assign o_sw_soft_rst_q      = cfg_soft_rst_q;

  assign o_rx_wr_en     = kv_rd_fire;
  assign o_rx_wr_ptr    = rx_wr_ptr_q[1:0];
  assign o_rx_rd_ptr    = rx_rd_ptr_q[1:0];
  assign o_gamma_push   = gamma_push;
  assign o_k_wr_en      = k_wr_en;
  assign o_k_bram_rd    = k_bram_rd;
  assign o_k_s1_move    = k_s1_move;
  assign o_k_pay_wr_en  = k_pay_wr_fire;
  assign o_k_pay_wr_ptr = k_pay_wr_ptr_q;
  assign o_k_pay_rd_ptr = k_pay_rd_ptr_q;
  assign o_v_wr_en      = v_wr_en;
  assign o_v_bram_rd    = v_bram_rd;
  assign o_v_s1_move    = v_s1_move;
  assign o_v_pay_wr_en  = v_pay_wr_fire;
  assign o_v_pay_wr_ptr = v_pay_wr_ptr_q;
  assign o_v_pay_rd_ptr = v_pay_rd_ptr_q;

  assign o_k_hdr_wr_en      = k_hdr_wr_fire;
  assign o_k_hdr_wr_bank    = k_hdr_wr_bank_q;
  assign o_k_hdr_wr_sub     = k_hdr_wr_sub_q;
  assign o_k_hdr_rd_bank    = k_hdr_rd_bank_q;
  assign o_k_hdr_rd_hi      = k_emit_cnt_q[3:2];
  assign o_k_hdr_rd_lo      = k_emit_cnt_q[1:0];
  assign o_k_pay_sub_sel    = k_emit_is_tail_q ? k_tail_sub_q : k_emit_cnt_q[1:0];
  assign o_k_page_emit_fire = k_page_emit_fire;
  assign o_k_tail_qk_fire   = k_tail_qk_fire;
  assign o_k_tail_fwd_fire  = k_tail_fwd_fire;
  assign o_k_page_user      = {
    k_emit_meta_q[9:2],
    k_pair_idx,
    k_tok_idx,
    k_emit_meta_q[0],
    k_emit_meta_q[1]
  };

  assign o_v_hdr_wr_en      = v_hdr_wr_fire;
  assign o_v_hdr_wr_bank    = v_hdr_wr_bank_q;
  assign o_v_hdr_wr_sub     = v_hdr_wr_sub_q;
  assign o_v_hdr_rd_bank    = v_hdr_rd_bank_q;
  assign o_v_hdr_rd_hi      = v_emit_cnt_q[3:2];
  assign o_v_hdr_rd_lo      = v_emit_cnt_q[1:0];
  assign o_v_pay_sub_sel    = v_emit_is_tail_q ? v_tail_sub_q : v_emit_cnt_q[1:0];
  assign o_v_page_emit_fire = v_page_emit_fire;
  assign o_v_tail_vt_fire   = v_tail_vt_fire;
  assign o_v_tail_fwd_fire  = v_tail_fwd_fire;
  assign o_v_page_user      = {
    8'd0,
    v_emit_cnt_q,
    v_emit_fl_q[0],
    v_emit_fl_q[1]
  };

  assign o_tail_start_q        = tail_start_q;
  assign o_tail_desc_q         = {16'd0, tail_desc_q};
  assign o_tail_k_valid_q      = tail_k_valid_q;
  assign o_tail_v_valid_q      = tail_v_valid_q;
  assign m_axis_qk_bfp_tvalid  = qk_out_valid_q;
  assign m_axis_qk_bfp_tlast   = qk_out_last_q;
  assign m_axis_vt_bfp9_tvalid = vt_out_valid_q;
  assign m_axis_vt_bfp9_tlast  = vt_out_last_q;
endmodule
