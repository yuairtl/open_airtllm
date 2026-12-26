// Full-tile (16-col) folded BFP41 control aligner, 4-lane RNE+FTZ dequantizer, and drain core.
// RTL_STRUCTURE: behavioral
// RTL_CHILD_INSTANCE_SITES: 0
module airtllm_pf_drain_deq_core (
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic         i_clk,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic         i_rst_n,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         i_pf_ctrl_valid,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic [63:0]  i_pf_ctrl_word,
  // Direct activation and full 16-col weight scale buses (aligned to t0+13 DSP arrival)
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic [95:0]  i_ascale_bus,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic [767:0] i_wscale_bus,
  // Registered broadcast & bank-localized control/scales to u_pf_bfp_lo & u_pf_bfp_hi
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [5:0]   o_lane_soft_clr_q,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [5:0]   o_lane_w8_lo_we_lo_q,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [5:0]   o_lane_w8_lo_we_hi_q,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [5:0]   o_lane_cap_we_lo_q,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [5:0]   o_lane_cap_we_hi_q,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [5:0]   o_lane_step_valid_q,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [5:0]   o_lane_step_sel_rb_lo_q,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [5:0]   o_lane_step_sel_rb_hi_q,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [5:0]   o_lane_step_w8_lo_q,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [5:0]   o_lane_step_w8_hi_q,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [5:0]   o_lane_step_first_k_q,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [5:0]   o_lane_step_k_last_q,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [44:0]  o_lane_ascale_mag_q,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [87:0]  o_lane_wscale_ef_lo_q,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [87:0]  o_lane_wscale_ef_hi_q,
  // Per-bank snapshot pop strobes, spatial mux selects, and narrowed 208b snapshot buses
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [5:0]   o_snap_pop_lo_bus,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [5:0]   o_snap_pop_hi_bus,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [2:0]   o_drain_half_sel_lo_q,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [2:0]   o_drain_half_sel_hi_q,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [1:0]   o_drain_band_sel_lo_q,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [1:0]   o_drain_band_sel_hi_q,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic [163:0] i_snap_lo_mant_vec,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic [39:0]  i_snap_lo_exp_vec,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic [3:0]   i_snap_lo_valid_vec,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic [163:0] i_snap_hi_mant_vec,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic [39:0]  i_snap_hi_exp_vec,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic [3:0]   i_snap_hi_valid_vec,
  // Strictly registered operand boundary to 4x airtllm_fp32_mul_p2 (2-cycle latency)
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         o_mul_valid_q,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [127:0] o_mul_a_vec_q,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [127:0] o_mul_b_vec_q,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         i_mul_valid,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic [127:0] i_mul_prod_vec,
  // Single monotonic 128-bit output stream to airtllm_pf_row_buf (drain_mode == ROW_BUF_STORE)
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         o_row_blk_valid_q,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [127:0] o_row_blk_data_q,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [2:0]   o_row_blk_row_q,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [8:0]   o_row_blk_word_q,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         o_row_blk_half_q,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         o_row_blk_rmw_q,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         o_row_blk_op_last_q,
  // Single monotonic 128-bit direct-bypass stream to airtllm_pf_drain_topk (DIRECT / LMH_TOPK)
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         o_direct_valid_q,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [127:0] o_direct_data_q,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         o_direct_last_q,
  // Status and short-K backpressure guard outputs
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         o_deq_busy_q,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         o_deq_drain_busy_q,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         o_deq_err_q
);
  localparam int unsigned N_COLS         = airtllm_pkg::N_COLS;
  localparam int unsigned HALF_COLS      = airtllm_pkg::HALF_COLS;
  localparam int unsigned WSC_COL_W      = airtllm_pkg::WSCALE_COL_W;
  localparam int unsigned SRL_DEPTH      = 12;
  localparam int unsigned RUN_META_W     = 29;
  localparam int unsigned KDONE_LAT      = 10;
  localparam bit [2:0]    CFG_BEAT_ZERO  = 3'b001;
  localparam bit [2:0]    CFG_BEAT_ONE   = 3'b101;
  localparam bit [1:0]    RUN_BEAT_HDR   = 2'b10;
  localparam bit [1:0]    DRAIN_ROW_BUF  = 2'd0;
  localparam bit [1:0]    DRAIN_DIRECT   = 2'd1;
  localparam bit [1:0]    DRAIN_LMH_TOPK = 2'd2;
  localparam bit [5:0]    ROW_MASK_EMPTY = 6'd0;
  localparam bit [5:0]    ROW_MASK_ONE   = 6'b00_0001;
  localparam bit [7:0]    MAX_CHUNK_ROWS = 8'd6;
  localparam bit [31:0]   FP32_ONE_VAL   = airtllm_pkg::FP32_ONE;

  typedef struct packed {
    logic [15:0] n_blk_idx;
    logic [5:0]  row_mask;
    logic        w8_mode;
    logic [1:0]  drain_mode;
    logic        rmw_acc_en;
  } pf_nblk_meta_t;

  typedef struct packed {
    logic [15:0] n_blk_idx;
    logic [2:0]  row_slot;
    logic        bank_sel;
    logic        half_sel;
    logic        sub_idx;
    logic        w8_mode;
    logic [1:0]  drain_mode;
    logic        rmw_acc_en;
    logic        op_last;
  } pf_beat_meta_t;

  // Priority-encode highest set bit in upper 7 bits of a byte (else 0).
  function automatic logic [2:0] find_msb_u8(
    input logic [7:1] v
  );
    begin
      if (v[7]) begin
        find_msb_u8 = 3'd7;
      end else if (v[6]) begin
        find_msb_u8 = 3'd6;
      end else if (v[5]) begin
        find_msb_u8 = 3'd5;
      end else if (v[4]) begin
        find_msb_u8 = 3'd4;
      end else if (v[3]) begin
        find_msb_u8 = 3'd3;
      end else if (v[2]) begin
        find_msb_u8 = 3'd2;
      end else if (v[1]) begin
        find_msb_u8 = 3'd1;
      end else begin
        find_msb_u8 = 3'd0;
      end
    end
  endfunction

  // 2-level byte-tree MSB finder for 41-bit unsigned magnitude (upper [40:1]; else 0).
  function automatic logic [5:0] find_msb_u41(
    input logic [40:1] val
  );
    logic [4:1] byte_nz;
    begin
      byte_nz[4] = |val[39:32];
      byte_nz[3] = |val[31:24];
      byte_nz[2] = |val[23:16];
      byte_nz[1] = |val[15:8];
      if (val[40]) begin
        find_msb_u41 = 6'd40;
      end else if (byte_nz[4]) begin
        find_msb_u41 = {3'd4, find_msb_u8(val[39:33])};
      end else if (byte_nz[3]) begin
        find_msb_u41 = {3'd3, find_msb_u8(val[31:25])};
      end else if (byte_nz[2]) begin
        find_msb_u41 = {3'd2, find_msb_u8(val[23:17])};
      end else if (byte_nz[1]) begin
        find_msb_u41 = {3'd1, find_msb_u8(val[15:9])};
      end else begin
        find_msb_u41 = {3'd0, find_msb_u8(val[7:1])};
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

  logic        is_cfg_beat_a;
  logic        is_cfg_beat_b;
  logic        is_run_beat;
  logic        soft_clear_pulse;
  logic        run_w8_mode;
  logic        run_subcol_pass;
  logic        run_grp_last;
  logic        run_k_last;
  logic [1:0]  run_drain_mode;
  logic        run_rmw_acc_en;
  logic [2:0]  run_band_en;
  logic [5:0]  run_row_base;
  logic [15:0] run_n_blk_idx;
  logic        run_fire;
  logic        run_nblk_kdone;

  // Latched config shadow registers (total_n_blks, last_n_blk, tscale, batch_m).
  logic        cfg_batch_valid_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [7:0]  cfg_batch_m_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [11:0] cfg_total_n_blks_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [15:0] cfg_last_n_blk_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [31:0] cfg_tscale_fp32_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic        cfg_tscale_is_one_q;

  // 12-cycle t0+1 -> t0+13 alignment chain (single-tap SRL16E + dedicated FDRE tap 11).
  (* shreg_extract = "no" *)
  logic [SRL_DEPTH-1:0]  dly_vld_q;
  (* srl_style = "srl_reg", direct_reset = "no", extract_reset = "no" *)
  logic [RUN_META_W-1:0] dly_meta_srl_q [0:SRL_DEPTH-2];
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [RUN_META_W-1:0] dly_meta_out_q;

  // Per-sub first_k trackers and strictly registered lane broadcast outputs.
  logic        first_k_sub_a_q;
  logic        first_k_sub_b_q;
  logic        rb_pend_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [44:0] rb_asc_mag_q;

  // Shared soft-clear & per-band broadcast FFs (0 redundant lo/hi clones, 0 max_fanout).
  (* shreg_extract = "no" *)
  logic        lane_soft_clr_q;
  (* equivalent_register_removal = "no", shreg_extract = "no" *)
  logic [2:0]  lane_w8_lo_we_q;
  (* equivalent_register_removal = "no", shreg_extract = "no" *)
  logic [2:0]  lane_cap_we_q;
  (* shreg_extract = "no" *)
  logic        lane_step_valid_q;
  (* equivalent_register_removal = "no", shreg_extract = "no",
     direct_reset = "no", extract_reset = "no" *)
  logic [2:0]  lane_step_sel_rb_lo_q;
  (* equivalent_register_removal = "no", shreg_extract = "no",
     direct_reset = "no", extract_reset = "no" *)
  logic [2:0]  lane_step_sel_rb_hi_q;
  (* equivalent_register_removal = "no", shreg_extract = "no",
     direct_reset = "no", extract_reset = "no" *)
  logic [2:0]  lane_step_w8_lo_q;
  (* equivalent_register_removal = "no", shreg_extract = "no",
     direct_reset = "no", extract_reset = "no" *)
  logic [2:0]  lane_step_w8_hi_q;
  (* shreg_extract = "no", direct_reset = "no", extract_reset = "no" *)
  logic        lane_step_first_k_q;
  (* shreg_extract = "no", direct_reset = "no", extract_reset = "no" *)
  logic        lane_step_k_last_q;
  (* equivalent_register_removal = "no", shreg_extract = "no",
     direct_reset = "no", extract_reset = "no" *)
  logic [14:0] lane_ascale_mag_ba_q;
  (* equivalent_register_removal = "no", shreg_extract = "no",
     direct_reset = "no", extract_reset = "no" *)
  logic [14:0] lane_ascale_mag_bb_q;
  (* equivalent_register_removal = "no", shreg_extract = "no",
     direct_reset = "no", extract_reset = "no" *)
  logic [14:0] lane_ascale_mag_bc_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [87:0] lane_wscale_ef_lo_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [87:0] lane_wscale_ef_hi_q;

  // 7-cycle lane activity tracker, 10-cycle k_last -> snap_ready chain, and W8 scale bank.
  (* shreg_extract = "no" *)
  logic [6:0]            lane_pipe_vld_q;
  (* shreg_extract = "no" *)
  logic [KDONE_LAT-1:0]  kdone_vld_sr_q;
  (* shreg_extract = "no" *)
  logic [5:0]            w8_wsc_xfer_sr_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  pf_nblk_meta_t         kdone_meta_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [31:0]           kdone_w8_wsc_q [0:N_COLS-1];

  // Folded 4-quarter drain FSM state & active 16-col W_INT8 scale bank (F6.2: read at D3).
  logic          drain_active_q;
  logic [1:0]    w8_align_cnt_q;
  logic          drain_sub_q;
  logic [5:0]    drain_rem_mask_q;
  logic [1:0]    drain_qtr_q;
  (* equivalent_register_removal = "no", shreg_extract = "no" *)
  logic [2:0]    drain_half_rep_lo_q;
  (* equivalent_register_removal = "no", shreg_extract = "no" *)
  logic [2:0]    drain_half_rep_hi_q;
  logic [5:0]    skip_r1_lo_q;
  logic [5:0]    skip_r1_hi_q;
  logic          w8_tsc_pace_q;
  logic [1:0]    pend_nblk_cnt_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  pf_nblk_meta_t drain_meta_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [31:0]   drain_w8_wsc_q [0:N_COLS-1];

  // 4-lane pipelined BFP41 -> FP32 converter regs (D0a -> D0b -> D1 -> D1b -> D2 -> D3 -> M0).
  logic                d0a_valid_q;
  (* shreg_extract = "no", direct_reset = "no", extract_reset = "no" *)
  logic [1:0]          d0a_band_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  pf_beat_meta_t       d0a_meta_q;

  logic                d0b_valid_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  pf_beat_meta_t       d0b_meta_q;

  logic                d1_valid_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [3:0]          d1_zero_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [3:0]          d1_sign_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [40:0]         d1_mag_q     [0:3];
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic signed [9:0]   d1_exp_q     [0:3];
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  pf_beat_meta_t       d1_meta_q;

  logic                d1b_valid_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [3:0]          d1b_zero_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [3:0]          d1b_sign_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [3:0]          d1b_csticky_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [40:0]         d1b_mag_q    [0:3];
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [1:0]          d1b_csel_q   [0:3];
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [2:0]          d1b_fine_q   [0:3];
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic signed [9:0]   d1b_exp_q    [0:3];
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  pf_beat_meta_t       d1b_meta_q;

  logic                d2_valid_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [3:0]          d2_zero_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [3:0]          d2_sign_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [3:0]          d2_csticky_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [31:0]         d2_coarse_q  [0:3];
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [2:0]          d2_fine_q    [0:3];
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic signed [9:0]   d2_exp_q     [0:3];
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  pf_beat_meta_t       d2_meta_q;

  logic                d3_valid_q;
  (* equivalent_register_removal = "no", shreg_extract = "no" *)
  logic                d3_v_a_q;
  (* equivalent_register_removal = "no", shreg_extract = "no" *)
  logic                d3_v_b_q;
  (* equivalent_register_removal = "no", shreg_extract = "no" *)
  logic                d3_v_c_q;
  (* equivalent_register_removal = "no", shreg_extract = "no" *)
  logic                d3_v_d_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [3:0]          d3_zero_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [3:0]          d3_sign_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [3:0]          d3_rs_or_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [24:0]         d3_norm_hi_q [0:3];
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic signed [9:0]   d3_exp_q     [0:3];
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  pf_beat_meta_t       d3_meta_q;

  // Registered operand boundary to 4x airtllm_fp32_mul_p2 (2-cycle lat) + W8 tscale hold.
  (* shreg_extract = "no" *)
  logic                mul_valid_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [127:0]        mul_a_vec_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [127:0]        mul_b_vec_q;
  logic                m_d1_valid_q;
  logic                m_d2_valid_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic                mul_need_tsc_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic                m_d1_need_tsc_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic                m_d2_need_tsc_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  pf_beat_meta_t       mul_meta_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  pf_beat_meta_t       m_d1_meta_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  pf_beat_meta_t       m_d2_meta_q;

  logic                w8_tsc_hold_valid_q;
  (* equivalent_register_removal = "no", shreg_extract = "no" *)
  logic                w8_tsc_v_a_q;
  (* equivalent_register_removal = "no", shreg_extract = "no" *)
  logic                w8_tsc_v_b_q;
  (* equivalent_register_removal = "no", shreg_extract = "no" *)
  logic                w8_tsc_v_c_q;
  (* equivalent_register_removal = "no", shreg_extract = "no" *)
  logic                w8_tsc_v_d_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [127:0]        w8_tsc_hold_data_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  pf_beat_meta_t       w8_tsc_hold_meta_q;

  // Registered downstream outputs to u_pf_row_buf and u_pf_drain_topk.
  logic         row_blk_valid_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [127:0] row_blk_data_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [2:0]   row_blk_row_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [8:0]   row_blk_word_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic         row_blk_half_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic         row_blk_rmw_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic         row_blk_op_last_q;
  logic         direct_valid_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [127:0] direct_data_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic         direct_last_q;
  logic         deq_busy_q;
  logic         deq_drain_busy_q;
  logic         deq_err_q;

  // Combinational intermediates.
  logic [7:0]            rem_rows_raw;
  logic [2:0]            rem_rows_clamped;
  logic [5:0]            run_row_mask;
  logic [RUN_META_W-1:0] run_meta_pack;

  logic                  t12_fire;
  logic                  t12_w8_mode;
  logic                  t12_grp_last;
  logic                  t13_fire;
  logic                  t13_w8_mode;
  logic                  t13_subcol_pass;
  logic                  t13_grp_last;
  logic                  t13_k_last;
  logic [1:0]            t13_drain_mode;
  logic                  t13_rmw_acc_en;
  logic [5:0]            t13_row_mask;
  logic [15:0]           t13_n_blk_idx;
  logic                  t13_cap_fire;
  logic                  t13_first_k;
  logic                  t13_nblk_kdone;
  logic [44:0]           t13_ra_asc_mag;
  logic [44:0]           t13_rb_asc_mag;
  logic [383:0]          wsc_lo_bus;
  logic [383:0]          wsc_hi_bus;
  logic [87:0]           t13_wsc_ef_lo_pack;
  logic [87:0]           t13_wsc_ef_hi_pack;

  logic                  snap_ready_pulse;
  logic                  drain_fire;
  logic                  drain_nblk_done;
  logic [1:0]            pend_nblk_next;
  logic                  drain_overflow_cond;
  logic [2:0]            cur_row_idx;
  logic [5:0]            cur_row_onehot;
  logic [5:0]            next_rem_mask;
  logic [1:0]            cur_band;
  logic                  cur_is_r0;
  logic                  cur_row_is_last;
  logic                  cur_sub_is_last;
  logic                  cur_qtr_is_last;
  logic [1:0]            drain_qtr_next;
  logic                  beat_is_op_last;
  logic [5:0]            pop_lo_fire_mask;
  logic [5:0]            pop_hi_fire_mask;
  logic [5:0]            skip_r1_lo_next;
  logic [5:0]            skip_r1_hi_next;

  pf_beat_meta_t         d0a_meta_d;

  logic [3:0]            d0b_zero_d;
  logic [3:0]            d0b_sign_d;
  logic [40:0]           d0b_mag_d     [0:3];
  logic signed [9:0]     d0b_exp_d     [0:3];

  logic [3:0]            d1a_csticky_d;
  logic [40:0]           d1a_mag_pre_d [0:3];
  logic [1:0]            d1a_csel_d    [0:3];
  logic [2:0]            d1a_fine_d    [0:3];
  logic signed [9:0]     d1a_exp_d     [0:3];

  logic [31:0]           d1b_coarse_d  [0:3];
  logic [24:0]           d2_norm_hi_d  [0:3];
  logic [3:0]            d2_rs_or_d;
  logic [127:0]          d3_fp32_pack;
  logic [127:0]          d3_scale_pack;

  logic                  mul_launch_d3;
  logic                  mul_launch_tsc;
  logic                  mul_launch_any;
  logic                  mul_conflict_cond;
  logic                  emit_now;
  logic [8:0]            emit_row_word;

  assign wsc_lo_bus = i_wscale_bus[383:0];
  assign wsc_hi_bus = i_wscale_bus[767:384];

  /* verilator lint_off UNUSEDSIGNAL */
  logic unused_wsc_upper;
  logic unused_sig_sink;
  always_comb begin
    unused_wsc_upper = 1'b0;
    for (int c = 0; c < HALF_COLS; c++) begin
      unused_wsc_upper ^= ^wsc_lo_bus[(c * WSC_COL_W) + 32 +: 16];
      unused_wsc_upper ^= ^wsc_hi_bus[(c * WSC_COL_W) + 32 +: 16];
    end
  end
  assign unused_sig_sink = i_mul_valid ^ i_ascale_bus[15] ^ i_ascale_bus[31] ^
      i_ascale_bus[47] ^ i_ascale_bus[63] ^ i_ascale_bus[79] ^ i_ascale_bus[95] ^
      unused_wsc_upper ^ (^pf_ctrl_word_q[55:35]);
  /* verilator lint_on UNUSEDSIGNAL */

  // Registered output port assignments (per-band fanout, 0 redundant lo/hi clones).
  assign o_lane_soft_clr_q = {6{lane_soft_clr_q}};
  assign o_lane_w8_lo_we_lo_q = {
    {2{lane_w8_lo_we_q[2]}},
    {2{lane_w8_lo_we_q[1]}},
    {2{lane_w8_lo_we_q[0]}}
  };
  assign o_lane_w8_lo_we_hi_q = {
    {2{lane_w8_lo_we_q[2]}},
    {2{lane_w8_lo_we_q[1]}},
    {2{lane_w8_lo_we_q[0]}}
  };
  assign o_lane_cap_we_lo_q = {
    {2{lane_cap_we_q[2]}},
    {2{lane_cap_we_q[1]}},
    {2{lane_cap_we_q[0]}}
  };
  assign o_lane_cap_we_hi_q = {
    {2{lane_cap_we_q[2]}},
    {2{lane_cap_we_q[1]}},
    {2{lane_cap_we_q[0]}}
  };
  assign o_lane_step_valid_q = {6{lane_step_valid_q}};
  assign o_lane_step_sel_rb_lo_q = {
    {2{lane_step_sel_rb_lo_q[2]}},
    {2{lane_step_sel_rb_lo_q[1]}},
    {2{lane_step_sel_rb_lo_q[0]}}
  };
  assign o_lane_step_sel_rb_hi_q = {
    {2{lane_step_sel_rb_hi_q[2]}},
    {2{lane_step_sel_rb_hi_q[1]}},
    {2{lane_step_sel_rb_hi_q[0]}}
  };
  assign o_lane_step_w8_lo_q = {
    {2{lane_step_w8_lo_q[2]}},
    {2{lane_step_w8_lo_q[1]}},
    {2{lane_step_w8_lo_q[0]}}
  };
  assign o_lane_step_w8_hi_q = {
    {2{lane_step_w8_hi_q[2]}},
    {2{lane_step_w8_hi_q[1]}},
    {2{lane_step_w8_hi_q[0]}}
  };
  assign o_lane_step_first_k_q = {6{lane_step_first_k_q}};
  assign o_lane_step_k_last_q  = {6{lane_step_k_last_q}};
  assign o_lane_ascale_mag_q   = {
    lane_ascale_mag_bc_q,
    lane_ascale_mag_bb_q,
    lane_ascale_mag_ba_q
  };
  assign o_lane_wscale_ef_lo_q = lane_wscale_ef_lo_q;
  assign o_lane_wscale_ef_hi_q = lane_wscale_ef_hi_q;
  assign o_drain_half_sel_lo_q = drain_half_rep_lo_q;
  assign o_drain_half_sel_hi_q = drain_half_rep_hi_q;
  assign o_drain_band_sel_lo_q = d0a_band_q;
  assign o_drain_band_sel_hi_q = d0a_band_q;

  assign o_mul_valid_q       = mul_valid_q;
  assign o_mul_a_vec_q       = mul_a_vec_q;
  assign o_mul_b_vec_q       = mul_b_vec_q;
  assign o_row_blk_valid_q   = row_blk_valid_q;
  assign o_row_blk_data_q    = row_blk_data_q;
  assign o_row_blk_row_q     = row_blk_row_q;
  assign o_row_blk_word_q    = row_blk_word_q;
  assign o_row_blk_half_q    = row_blk_half_q;
  assign o_row_blk_rmw_q     = row_blk_rmw_q;
  assign o_row_blk_op_last_q = row_blk_op_last_q;
  assign o_direct_valid_q    = direct_valid_q;
  assign o_direct_data_q     = direct_data_q;
  assign o_direct_last_q     = direct_last_q;
  assign o_deq_busy_q        = deq_busy_q;
  assign o_deq_drain_busy_q  = deq_drain_busy_q;
  assign o_deq_err_q         = deq_err_q;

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

  assign run_w8_mode     = pf_ctrl_word_q[2];
  assign run_subcol_pass = pf_ctrl_word_q[3];
  assign run_grp_last    = pf_ctrl_word_q[4];
  assign run_k_last      = pf_ctrl_word_q[5];
  assign run_drain_mode  = pf_ctrl_word_q[7:6];
  assign run_rmw_acc_en  = pf_ctrl_word_q[8];
  assign run_band_en     = pf_ctrl_word_q[12:10];
  assign run_row_base    = pf_ctrl_word_q[18:13];
  assign run_n_blk_idx   = pf_ctrl_word_q[34:19];
  assign run_fire        = is_run_beat && (!soft_clear_pulse);
  assign run_nblk_kdone  = run_fire && run_grp_last && run_k_last &&
      (run_w8_mode || run_subcol_pass);

  // Compute exact 6-bit active row mask at t0+1 (matching M=1..6 across all 3 bands).
  always_comb begin
    rem_rows_raw = 8'd6;
    if (cfg_batch_valid_q && (cfg_batch_m_q > {2'd0, run_row_base})) begin
      rem_rows_raw = cfg_batch_m_q - {2'd0, run_row_base};
    end else if (cfg_batch_valid_q && (cfg_batch_m_q != 8'd0)) begin
      rem_rows_raw = 8'd1;
    end

    if (rem_rows_raw >= MAX_CHUNK_ROWS) begin
      rem_rows_clamped = 3'd6;
    end else begin
      rem_rows_clamped = rem_rows_raw[2:0];
    end

    run_row_mask[0] = run_band_en[0] && (rem_rows_clamped >= 3'd1);
    run_row_mask[1] = run_band_en[0] && (rem_rows_clamped >= 3'd2);
    run_row_mask[2] = run_band_en[1] && (rem_rows_clamped >= 3'd3);
    run_row_mask[3] = run_band_en[1] && (rem_rows_clamped >= 3'd4);
    run_row_mask[4] = run_band_en[2] && (rem_rows_clamped >= 3'd5);
    run_row_mask[5] = run_band_en[2] && (rem_rows_clamped >= 3'd6);

    if (run_row_mask == ROW_MASK_EMPTY) begin
      run_row_mask = ROW_MASK_ONE;
    end

    run_meta_pack = {
      run_n_blk_idx,
      run_row_mask,
      run_rmw_acc_en,
      run_drain_mode,
      run_k_last,
      run_grp_last,
      run_subcol_pass,
      run_w8_mode
    };
  end

  // Pre-decode t0+12 tail tap to register lane_w8_lo_we_* & lane_cap_we_* cleanly at t0+13.
  assign t12_fire        = dly_vld_q[SRL_DEPTH-2] && (!soft_clear_pulse);
  assign t12_w8_mode     = dly_meta_srl_q[SRL_DEPTH-2][0];
  assign t12_grp_last    = dly_meta_srl_q[SRL_DEPTH-2][2];

  // Unpack t0+13 aligned trigger and metadata.
  assign t13_fire        = dly_vld_q[SRL_DEPTH-1] && (!soft_clear_pulse);
  assign t13_w8_mode     = dly_meta_out_q[0];
  assign t13_subcol_pass = dly_meta_out_q[1];
  assign t13_grp_last    = dly_meta_out_q[2];
  assign t13_k_last      = dly_meta_out_q[3];
  assign t13_drain_mode  = dly_meta_out_q[5:4];
  assign t13_rmw_acc_en  = dly_meta_out_q[6];
  assign t13_row_mask    = dly_meta_out_q[12:7];
  assign t13_n_blk_idx   = dly_meta_out_q[28:13];

  assign t13_cap_fire    = t13_fire && t13_grp_last;
  assign t13_first_k     = (t13_w8_mode || (!t13_subcol_pass)) ?
      first_k_sub_a_q : first_k_sub_b_q;
  assign t13_nblk_kdone  = t13_cap_fire && t13_k_last && (t13_w8_mode || t13_subcol_pass);

  // Extract per-band row-A/B BF16 magnitudes and per-bank (cols 0..7, 8..15) UE4M3 exp/frac.
  assign t13_ra_asc_mag = {i_ascale_bus[78:64], i_ascale_bus[46:32], i_ascale_bus[14:0]};
  assign t13_rb_asc_mag = {i_ascale_bus[94:80], i_ascale_bus[62:48], i_ascale_bus[30:16]};

  always_comb begin
    for (int c = 0; c < HALF_COLS; c++) begin
      t13_wsc_ef_lo_pack[c * 11 +: 11] = {
        wsc_lo_bus[(c * WSC_COL_W) + 23 +: 8],
        wsc_lo_bus[(c * WSC_COL_W) + 20 +: 3]
      };
      t13_wsc_ef_hi_pack[c * 11 +: 11] = {
        wsc_hi_bus[(c * WSC_COL_W) + 23 +: 8],
        wsc_hi_bus[(c * WSC_COL_W) + 20 +: 3]
      };
    end
  end

  // Folded 4-quarter drain FSM: qtr = {bank_sel, half_sel} iterates 0..3 -> cols 0..15 in order.
  assign snap_ready_pulse    = kdone_vld_sr_q[KDONE_LAT-1] && (!soft_clear_pulse);
  assign drain_fire          = drain_active_q && (w8_align_cnt_q == 2'd0) && (!w8_tsc_pace_q);
  assign drain_overflow_cond = snap_ready_pulse && drain_active_q;

  always_comb begin
    cur_row_idx    = 3'd0;
    cur_row_onehot = 6'b00_0001;
    if (drain_rem_mask_q[0]) begin
      cur_row_idx    = 3'd0;
      cur_row_onehot = 6'b00_0001;
    end else if (drain_rem_mask_q[1]) begin
      cur_row_idx    = 3'd1;
      cur_row_onehot = 6'b00_0010;
    end else if (drain_rem_mask_q[2]) begin
      cur_row_idx    = 3'd2;
      cur_row_onehot = 6'b00_0100;
    end else if (drain_rem_mask_q[3]) begin
      cur_row_idx    = 3'd3;
      cur_row_onehot = 6'b00_1000;
    end else if (drain_rem_mask_q[4]) begin
      cur_row_idx    = 3'd4;
      cur_row_onehot = 6'b01_0000;
    end else begin
      cur_row_idx    = 3'd5;
      cur_row_onehot = 6'b10_0000;
    end

    next_rem_mask   = drain_rem_mask_q & (~cur_row_onehot);
    cur_band        = cur_row_idx[2:1];
    cur_is_r0       = !cur_row_idx[0];
    cur_row_is_last = (next_rem_mask == 6'd0);
    cur_sub_is_last = drain_meta_q.w8_mode || drain_sub_q;
    cur_qtr_is_last = (drain_qtr_q == 2'd3);
    drain_qtr_next  = drain_qtr_q + 2'd1;
    drain_nblk_done = drain_fire && cur_sub_is_last && cur_row_is_last && cur_qtr_is_last;
    beat_is_op_last = (drain_meta_q.n_blk_idx == cfg_last_n_blk_q) &&
        cur_sub_is_last && cur_row_is_last && cur_qtr_is_last;

    case ({run_nblk_kdone, drain_nblk_done})
      2'b10:   pend_nblk_next = pend_nblk_cnt_q + 2'd1;
      2'b01:   pend_nblk_next = (pend_nblk_cnt_q != 2'd0) ? (pend_nblk_cnt_q - 2'd1) : 2'd0;
      default: pend_nblk_next = pend_nblk_cnt_q;
    endcase

    pop_lo_fire_mask = 6'd0;
    pop_hi_fire_mask = 6'd0;
    if (drain_fire) begin
      if (!drain_qtr_q[1]) begin
        pop_lo_fire_mask[{cur_band, drain_qtr_q[0]}] = 1'b1;
      end else begin
        pop_hi_fire_mask[{cur_band, drain_qtr_q[0]}] = 1'b1;
      end
    end

    skip_r1_lo_next = 6'd0;
    skip_r1_hi_next = 6'd0;
    if (drain_fire && (!cur_sub_is_last) && cur_is_r0 &&
        (!drain_meta_q.row_mask[{cur_band, 1'b1}])) begin
      if (!drain_qtr_q[1]) begin
        skip_r1_lo_next[{cur_band, drain_qtr_q[0]}] = 1'b1;
      end else begin
        skip_r1_hi_next[{cur_band, drain_qtr_q[0]}] = 1'b1;
      end
    end

    if (drain_active_q && (w8_align_cnt_q != 2'd0)) begin
      o_snap_pop_lo_bus = 6'b11_1111;
      o_snap_pop_hi_bus = 6'b11_1111;
    end else begin
      o_snap_pop_lo_bus = skip_r1_lo_q | pop_lo_fire_mask;
      o_snap_pop_hi_bus = skip_r1_hi_q | pop_hi_fire_mask;
    end

    d0a_meta_d.n_blk_idx  = drain_meta_q.n_blk_idx;
    d0a_meta_d.row_slot   = cur_row_idx;
    d0a_meta_d.bank_sel   = drain_qtr_q[1];
    d0a_meta_d.half_sel   = drain_qtr_q[0];
    d0a_meta_d.sub_idx    = drain_sub_q;
    d0a_meta_d.w8_mode    = drain_meta_q.w8_mode;
    d0a_meta_d.drain_mode = drain_meta_q.drain_mode;
    d0a_meta_d.rmw_acc_en = drain_meta_q.rmw_acc_en;
    d0a_meta_d.op_last    = beat_is_op_last;
  end

  // Stage D0b -> D1: 2:1 bank select + 4-lane 41-bit signed abs/zero on registered bank_mux outs.
  always_comb begin
    for (int lane = 0; lane < 4; lane++) begin
      logic               sel_hi;
      logic signed [40:0] m_val;
      logic               v_val;
      sel_hi           = d0b_meta_q.bank_sel;
      m_val            = sel_hi ? $signed(i_snap_hi_mant_vec[lane * 41 +: 41]) :
          $signed(i_snap_lo_mant_vec[lane * 41 +: 41]);
      v_val            = sel_hi ? i_snap_hi_valid_vec[lane] : i_snap_lo_valid_vec[lane];
      d0b_zero_d[lane] = (!v_val) || (m_val == 41'sd0);
      d0b_sign_d[lane] = m_val[40];
      d0b_mag_d[lane]  = m_val[40] ? ((~m_val) + 41'd1) : m_val;
      d0b_exp_d[lane]  = sel_hi ? $signed(i_snap_hi_exp_vec[lane * 10 +: 10]) :
          $signed(i_snap_lo_exp_vec[lane * 10 +: 10]);
    end
  end

  // Stage D1a -> D1b: 41-bit MSB finder, <<32 pre-shift, coarse sticky collapse, and exponent.
  always_comb begin
    for (int lane = 0; lane < 4; lane++) begin
      logic [5:0]  msb_pos;
      logic [5:0]  norm_lsh;
      logic [40:0] mag_v;

      mag_v               = d1_mag_q[lane];
      msb_pos             = find_msb_u41(mag_v[40:1]);
      norm_lsh            = 6'd40 - msb_pos;
      d1a_csel_d[lane]    = norm_lsh[4:3];
      d1a_fine_d[lane]    = norm_lsh[2:0];
      d1a_exp_d[lane]     = d1_exp_q[lane] + $signed({4'd0, msb_pos}) - 10'sd137;
      d1a_mag_pre_d[lane] = norm_lsh[5] ? {mag_v[8:0], 32'd0} : mag_v;

      if (norm_lsh[5:3] == 3'd0) begin
        d1a_csticky_d[lane] = |mag_v[8:0];
      end else if (norm_lsh[5:3] == 3'd1) begin
        d1a_csticky_d[lane] = mag_v[0];
      end else begin
        d1a_csticky_d[lane] = 1'b0;
      end
    end
  end

  // Stage D1b -> D2: pure 32-bit 4:1 coarse byte shift of upper [40:9] (1 LUT6/bit, 0 MUXF7/8).
  always_comb begin
    for (int lane = 0; lane < 4; lane++) begin
      logic [40:0] m_pre;
      m_pre = d1b_mag_q[lane];
      case (d1b_csel_q[lane])
        2'd0:    d1b_coarse_d[lane] = m_pre[40:9];
        2'd1:    d1b_coarse_d[lane] = m_pre[32:1];
        2'd2:    d1b_coarse_d[lane] = {m_pre[24:0], 7'd0};
        default: d1b_coarse_d[lane] = {m_pre[16:0], 15'd0};
      endcase
    end
  end

  // Stage D2 -> D3: 32-bit 4:1 + 25-bit 2:1 fine shift (0 MUXF7/8) + sticky OR (~4 LL).
  always_comb begin
    for (int lane = 0; lane < 4; lane++) begin
      logic [31:0] c_val;
      logic [31:0] mid_v;
      logic        fine_st;

      c_val = d2_coarse_q[lane];
      case (d2_fine_q[lane][2:1])
        2'd0:    mid_v = c_val;
        2'd1:    mid_v = {c_val[29:0], 2'd0};
        2'd2:    mid_v = {c_val[27:0], 4'd0};
        default: mid_v = {c_val[25:0], 6'd0};
      endcase

      d2_norm_hi_d[lane] = d2_fine_q[lane][0] ? mid_v[30:6] : mid_v[31:7];
      fine_st            = d2_fine_q[lane][0] ? (|mid_v[5:0]) : (|mid_v[6:0]);
      d2_rs_or_d[lane]   = d2_csticky_q[lane] || fine_st;
    end
  end

  // Stage D3 -> M0: 25-bit IEEE RNE rounding, FP32 pack, and late 4:1 W8 scale mux (F6.2).
  always_comb begin
    for (int lane = 0; lane < 4; lane++) begin
      logic [24:0]       norm_hi;
      logic              g_bit;
      logic              lsb_bit;
      logic              rnd_inc;
      logic [24:0]       mant_rnd;
      logic              rnd_carry;
      logic signed [9:0] exp_fin;
      logic [22:0]       frac_fin;
      logic [31:0]       fp32_res;
      logic [31:0]       w8_sc_qtr;

      norm_hi   = d3_norm_hi_q[lane];
      g_bit     = norm_hi[0];
      lsb_bit   = norm_hi[1];
      rnd_inc   = g_bit && (d3_rs_or_q[lane] || lsb_bit);
      mant_rnd  = {1'b0, norm_hi[24:1]} + {24'd0, rnd_inc};
      rnd_carry = mant_rnd[24];
      exp_fin   = rnd_carry ? (d3_exp_q[lane] + 10'sd1) : d3_exp_q[lane];
      frac_fin  = rnd_carry ? mant_rnd[23:1] : mant_rnd[22:0];

      if (d3_zero_q[lane]) begin
        fp32_res = 32'h0000_0000;
      end else if (exp_fin <= 10'sd0) begin
        fp32_res = {d3_sign_q[lane], 31'd0};
      end else if (exp_fin >= 10'sd255) begin
        fp32_res = {d3_sign_q[lane], 8'hFF, 23'd0};
      end else begin
        fp32_res = {d3_sign_q[lane], exp_fin[7:0], frac_fin};
      end
      d3_fp32_pack[lane * 32 +: 32] = fp32_res;

      case ({d3_meta_q.bank_sel, d3_meta_q.half_sel})
        2'd0:    w8_sc_qtr = drain_w8_wsc_q[lane];
        2'd1:    w8_sc_qtr = drain_w8_wsc_q[lane + 4];
        2'd2:    w8_sc_qtr = drain_w8_wsc_q[lane + 8];
        default: w8_sc_qtr = drain_w8_wsc_q[lane + 12];
      endcase
      d3_scale_pack[lane * 32 +: 32] = d3_meta_q.w8_mode ? w8_sc_qtr : cfg_tscale_fp32_q;
    end
  end

  // Multiplier launch arbitration (1-pass for all NVFP4 & unity-tscale W8; 2-pass if W8 tscale!=1).
  assign mul_launch_d3     = d3_valid_q;
  assign mul_launch_tsc    = w8_tsc_hold_valid_q && (!d3_valid_q);
  assign mul_launch_any    = mul_launch_d3 || mul_launch_tsc;
  assign mul_conflict_cond = w8_tsc_hold_valid_q && d3_valid_q &&
      m_d2_valid_q && m_d2_need_tsc_q;

  assign emit_now = m_d2_valid_q && (!m_d2_need_tsc_q);
  assign emit_row_word = m_d2_meta_q.w8_mode ?
      {m_d2_meta_q.n_blk_idx[7:0], m_d2_meta_q.bank_sel} :
      {m_d2_meta_q.n_blk_idx[6:0], m_d2_meta_q.sub_idx, m_d2_meta_q.bank_sel};

  // Control-only sequential block with Stage-2 local reset & synchronous soft_clear_pulse.
  always_ff @(posedge i_clk) begin
    if (!local_rst_n_q) begin
      cfg_batch_valid_q   <= 1'b0;
      dly_vld_q           <= '0;
      first_k_sub_a_q     <= 1'b1;
      first_k_sub_b_q     <= 1'b1;
      rb_pend_q           <= 1'b0;
      lane_soft_clr_q     <= 1'b1;
      lane_w8_lo_we_q     <= 3'd0;
      lane_cap_we_q       <= 3'd0;
      lane_step_valid_q   <= 1'b0;
      lane_pipe_vld_q     <= 7'd0;
      kdone_vld_sr_q      <= '0;
      w8_wsc_xfer_sr_q    <= 6'd0;
      drain_active_q      <= 1'b0;
      w8_align_cnt_q      <= 2'd0;
      drain_sub_q         <= 1'b0;
      drain_rem_mask_q    <= 6'd0;
      drain_qtr_q         <= 2'd0;
      drain_half_rep_lo_q <= 3'd0;
      drain_half_rep_hi_q <= 3'd0;
      skip_r1_lo_q        <= 6'd0;
      skip_r1_hi_q        <= 6'd0;
      w8_tsc_pace_q       <= 1'b0;
      pend_nblk_cnt_q     <= 2'd0;
      d0a_valid_q         <= 1'b0;
      d0b_valid_q         <= 1'b0;
      d1_valid_q          <= 1'b0;
      d1b_valid_q         <= 1'b0;
      d2_valid_q          <= 1'b0;
      d3_valid_q          <= 1'b0;
      d3_v_a_q            <= 1'b0;
      d3_v_b_q            <= 1'b0;
      d3_v_c_q            <= 1'b0;
      d3_v_d_q            <= 1'b0;
      mul_valid_q         <= 1'b0;
      m_d1_valid_q        <= 1'b0;
      m_d2_valid_q        <= 1'b0;
      w8_tsc_hold_valid_q <= 1'b0;
      w8_tsc_v_a_q        <= 1'b0;
      w8_tsc_v_b_q        <= 1'b0;
      w8_tsc_v_c_q        <= 1'b0;
      w8_tsc_v_d_q        <= 1'b0;
      row_blk_valid_q     <= 1'b0;
      direct_valid_q      <= 1'b0;
      deq_busy_q          <= 1'b0;
      deq_drain_busy_q    <= 1'b0;
      deq_err_q           <= 1'b0;
    end else if (soft_clear_pulse) begin
      cfg_batch_valid_q   <= 1'b0;
      dly_vld_q           <= '0;
      first_k_sub_a_q     <= 1'b1;
      first_k_sub_b_q     <= 1'b1;
      rb_pend_q           <= 1'b0;
      lane_soft_clr_q     <= 1'b1;
      lane_w8_lo_we_q     <= 3'd0;
      lane_cap_we_q       <= 3'd0;
      lane_step_valid_q   <= 1'b0;
      lane_pipe_vld_q     <= 7'd0;
      kdone_vld_sr_q      <= '0;
      w8_wsc_xfer_sr_q    <= 6'd0;
      drain_active_q      <= 1'b0;
      w8_align_cnt_q      <= 2'd0;
      drain_sub_q         <= 1'b0;
      drain_rem_mask_q    <= 6'd0;
      drain_qtr_q         <= 2'd0;
      drain_half_rep_lo_q <= 3'd0;
      drain_half_rep_hi_q <= 3'd0;
      skip_r1_lo_q        <= 6'd0;
      skip_r1_hi_q        <= 6'd0;
      w8_tsc_pace_q       <= 1'b0;
      pend_nblk_cnt_q     <= 2'd0;
      d0a_valid_q         <= 1'b0;
      d0b_valid_q         <= 1'b0;
      d1_valid_q          <= 1'b0;
      d1b_valid_q         <= 1'b0;
      d2_valid_q          <= 1'b0;
      d3_valid_q          <= 1'b0;
      d3_v_a_q            <= 1'b0;
      d3_v_b_q            <= 1'b0;
      d3_v_c_q            <= 1'b0;
      d3_v_d_q            <= 1'b0;
      mul_valid_q         <= 1'b0;
      m_d1_valid_q        <= 1'b0;
      m_d2_valid_q        <= 1'b0;
      w8_tsc_hold_valid_q <= 1'b0;
      w8_tsc_v_a_q        <= 1'b0;
      w8_tsc_v_b_q        <= 1'b0;
      w8_tsc_v_c_q        <= 1'b0;
      w8_tsc_v_d_q        <= 1'b0;
      row_blk_valid_q     <= 1'b0;
      direct_valid_q      <= 1'b0;
      deq_busy_q          <= 1'b0;
      deq_drain_busy_q    <= 1'b0;
      deq_err_q           <= 1'b0;
    end else begin
      lane_soft_clr_q <= 1'b0;

      if (is_cfg_beat_a) begin
        cfg_batch_valid_q <= 1'b0;
        first_k_sub_a_q   <= 1'b1;
        first_k_sub_b_q   <= 1'b1;
      end else if (is_cfg_beat_b) begin
        cfg_batch_valid_q <= 1'b1;
      end

      dly_vld_q       <= {dly_vld_q[SRL_DEPTH-2:0], run_fire};
      lane_w8_lo_we_q <= {3{t12_fire && t12_w8_mode && (!t12_grp_last)}};
      lane_cap_we_q   <= {3{t12_fire && t12_grp_last}};

      if (t13_cap_fire) begin
        if (t13_w8_mode || (!t13_subcol_pass)) begin
          first_k_sub_a_q <= t13_k_last;
        end else begin
          first_k_sub_b_q <= t13_k_last;
        end
      end

      rb_pend_q         <= t13_cap_fire;
      lane_step_valid_q <= t13_cap_fire || rb_pend_q;
      lane_pipe_vld_q   <= {lane_pipe_vld_q[5:0], lane_step_valid_q};
      kdone_vld_sr_q    <= {kdone_vld_sr_q[KDONE_LAT-2:0], t13_nblk_kdone};
      w8_wsc_xfer_sr_q  <= {w8_wsc_xfer_sr_q[4:0], snap_ready_pulse && kdone_meta_q.w8_mode};

      skip_r1_lo_q      <= skip_r1_lo_next;
      skip_r1_hi_q      <= skip_r1_hi_next;
      pend_nblk_cnt_q   <= pend_nblk_next;
      deq_drain_busy_q  <= (pend_nblk_next != 2'd0);

      if (snap_ready_pulse) begin
        drain_active_q      <= 1'b1;
        w8_align_cnt_q      <= kdone_meta_q.w8_mode ? 2'd2 : 2'd0;
        drain_sub_q         <= 1'b0;
        drain_rem_mask_q    <= kdone_meta_q.row_mask;
        drain_qtr_q         <= 2'd0;
        drain_half_rep_lo_q <= 3'd0;
        drain_half_rep_hi_q <= 3'd0;
        w8_tsc_pace_q       <= 1'b0;
      end else if (drain_active_q) begin
        if (w8_align_cnt_q != 2'd0) begin
          w8_align_cnt_q <= w8_align_cnt_q - 2'd1;
        end else if (w8_tsc_pace_q) begin
          w8_tsc_pace_q <= 1'b0;
        end else begin
          w8_tsc_pace_q       <= drain_meta_q.w8_mode && (!cfg_tscale_is_one_q);
          drain_qtr_q         <= drain_qtr_next;
          drain_half_rep_lo_q <= {3{drain_qtr_next[0]}};
          drain_half_rep_hi_q <= {3{drain_qtr_next[0]}};
          if (cur_qtr_is_last) begin
            if (!cur_row_is_last) begin
              drain_rem_mask_q <= next_rem_mask;
            end else if (!cur_sub_is_last) begin
              drain_sub_q      <= 1'b1;
              drain_rem_mask_q <= drain_meta_q.row_mask;
            end else begin
              drain_active_q <= 1'b0;
            end
          end
        end
      end

      d0a_valid_q  <= drain_fire;
      d0b_valid_q  <= d0a_valid_q;
      d1_valid_q   <= d0b_valid_q;
      d1b_valid_q  <= d1_valid_q;
      d2_valid_q   <= d1b_valid_q;
      d3_valid_q   <= d2_valid_q;
      d3_v_a_q     <= d2_valid_q;
      d3_v_b_q     <= d2_valid_q;
      d3_v_c_q     <= d2_valid_q;
      d3_v_d_q     <= d2_valid_q;
      mul_valid_q  <= mul_launch_any;
      m_d1_valid_q <= mul_valid_q;
      m_d2_valid_q <= m_d1_valid_q;

      if (m_d2_valid_q && m_d2_need_tsc_q) begin
        w8_tsc_hold_valid_q <= 1'b1;
        w8_tsc_v_a_q        <= 1'b1;
        w8_tsc_v_b_q        <= 1'b1;
        w8_tsc_v_c_q        <= 1'b1;
        w8_tsc_v_d_q        <= 1'b1;
      end else if (mul_launch_tsc) begin
        w8_tsc_hold_valid_q <= 1'b0;
        w8_tsc_v_a_q        <= 1'b0;
        w8_tsc_v_b_q        <= 1'b0;
        w8_tsc_v_c_q        <= 1'b0;
        w8_tsc_v_d_q        <= 1'b0;
      end

      row_blk_valid_q <= emit_now && (m_d2_meta_q.drain_mode == DRAIN_ROW_BUF);
      direct_valid_q  <= emit_now && ((m_d2_meta_q.drain_mode == DRAIN_DIRECT) ||
          (m_d2_meta_q.drain_mode == DRAIN_LMH_TOPK));

      deq_busy_q <= run_fire || (|dly_vld_q) || rb_pend_q || lane_step_valid_q ||
          (|lane_pipe_vld_q) || (|kdone_vld_sr_q) || drain_active_q || (|skip_r1_lo_q) ||
          (|skip_r1_hi_q) || d0a_valid_q || d0b_valid_q || d1_valid_q || d1b_valid_q ||
          d2_valid_q || d3_valid_q || mul_valid_q || m_d1_valid_q || m_d2_valid_q ||
          w8_tsc_hold_valid_q || row_blk_valid_q || direct_valid_q;

      if (drain_overflow_cond || mul_conflict_cond) begin
        deq_err_q <= 1'b1;
      end
    end
  end

  // Reset-free SRL alignment chain, scale snapshots, BFP41->FP32 pipeline, and output payloads.
  // rtl-quality: allow sequential-block-without-reset -- reset-free SRL + BFP41->FP32 datapath
  always_ff @(posedge i_clk) begin
    if (is_cfg_beat_a) begin
      cfg_total_n_blks_q  <= pf_ctrl_word_q[28:17];
      cfg_last_n_blk_q    <= {4'd0, pf_ctrl_word_q[28:17]} - 16'd1;
      cfg_tscale_fp32_q   <= pf_ctrl_word_q[63:32];
      cfg_tscale_is_one_q <= (pf_ctrl_word_q[63:32] == FP32_ONE_VAL);
    end else if (is_cfg_beat_b) begin
      cfg_last_n_blk_q <= pf_ctrl_word_q[55:40] + {4'd0, cfg_total_n_blks_q} - 16'd1;
      cfg_batch_m_q    <= pf_ctrl_word_q[63:56];
    end

    // 11-tap SRL16E + 1-tap FDRE alignment for t0+1 -> t0+13.
    dly_meta_srl_q[0] <= run_meta_pack;
    for (int i = 1; i < SRL_DEPTH - 1; i++) begin
      dly_meta_srl_q[i] <= dly_meta_srl_q[i - 1];
    end
    dly_meta_out_q <= dly_meta_srl_q[SRL_DEPTH - 2];

    // Registered lane broadcast payloads (Row-A at t0+14, Row-B at t0+15).
    if (t13_cap_fire) begin
      lane_step_sel_rb_lo_q <= 3'd0;
      lane_step_sel_rb_hi_q <= 3'd0;
      lane_step_w8_lo_q     <= {3{t13_w8_mode}};
      lane_step_w8_hi_q     <= {3{t13_w8_mode}};
      lane_step_first_k_q   <= t13_first_k;
      lane_step_k_last_q    <= t13_k_last;
      lane_ascale_mag_ba_q  <= t13_ra_asc_mag[14:0];
      lane_ascale_mag_bb_q  <= t13_ra_asc_mag[29:15];
      lane_ascale_mag_bc_q  <= t13_ra_asc_mag[44:30];
      lane_wscale_ef_lo_q   <= t13_wsc_ef_lo_pack;
      lane_wscale_ef_hi_q   <= t13_wsc_ef_hi_pack;
      rb_asc_mag_q          <= t13_rb_asc_mag;
    end else if (rb_pend_q) begin
      lane_step_sel_rb_lo_q <= 3'b111;
      lane_step_sel_rb_hi_q <= 3'b111;
      lane_ascale_mag_ba_q  <= rb_asc_mag_q[14:0];
      lane_ascale_mag_bb_q  <= rb_asc_mag_q[29:15];
      lane_ascale_mag_bc_q  <= rb_asc_mag_q[44:30];
    end

    // Latch n_blk drain metadata and all 16 W_INT8 per-column FP32 scales at t13_nblk_kdone.
    if (t13_nblk_kdone) begin
      kdone_meta_q.n_blk_idx  <= t13_n_blk_idx;
      kdone_meta_q.row_mask   <= t13_row_mask;
      kdone_meta_q.w8_mode    <= t13_w8_mode;
      kdone_meta_q.drain_mode <= t13_drain_mode;
      kdone_meta_q.rmw_acc_en <= t13_rmw_acc_en;
      if (t13_w8_mode) begin
        for (int c = 0; c < HALF_COLS; c++) begin
          kdone_w8_wsc_q[c]             <= wsc_lo_bus[c * WSC_COL_W +: 32];
          kdone_w8_wsc_q[c + HALF_COLS] <= wsc_hi_bus[c * WSC_COL_W +: 32];
        end
      end
    end

    // Transfer n_blk metadata at snap_ready_pulse; delay W8 scale transfer 6c to protect D0..D3.
    if (snap_ready_pulse) begin
      drain_meta_q <= kdone_meta_q;
    end
    if (w8_wsc_xfer_sr_q[5]) begin
      for (int c = 0; c < N_COLS; c++) begin
        drain_w8_wsc_q[c] <= kdone_w8_wsc_q[c];
      end
    end

    // Free-running streaming BFP41->FP32 pipeline (D0a -> D0b -> D1 -> D1b -> D2 -> D3, 0 CE).
    d0a_band_q <= cur_band;
    d0a_meta_q <= d0a_meta_d;

    d0b_meta_q <= d0a_meta_q;

    for (int lane = 0; lane < 4; lane++) begin
      d1_zero_q[lane] <= d0b_zero_d[lane];
      d1_sign_q[lane] <= d0b_sign_d[lane];
      d1_mag_q[lane]  <= d0b_mag_d[lane];
      d1_exp_q[lane]  <= d0b_exp_d[lane];
    end
    d1_meta_q <= d0b_meta_q;

    for (int lane = 0; lane < 4; lane++) begin
      d1b_zero_q[lane]    <= d1_zero_q[lane];
      d1b_sign_q[lane]    <= d1_sign_q[lane];
      d1b_csticky_q[lane] <= d1a_csticky_d[lane];
      d1b_mag_q[lane]     <= d1a_mag_pre_d[lane];
      d1b_csel_q[lane]    <= d1a_csel_d[lane];
      d1b_fine_q[lane]    <= d1a_fine_d[lane];
      d1b_exp_q[lane]     <= d1a_exp_d[lane];
    end
    d1b_meta_q <= d1_meta_q;

    for (int lane = 0; lane < 4; lane++) begin
      d2_zero_q[lane]    <= d1b_zero_q[lane];
      d2_sign_q[lane]    <= d1b_sign_q[lane];
      d2_csticky_q[lane] <= d1b_csticky_q[lane];
      d2_coarse_q[lane]  <= d1b_coarse_d[lane];
      d2_fine_q[lane]    <= d1b_fine_q[lane];
      d2_exp_q[lane]     <= d1b_exp_q[lane];
    end
    d2_meta_q <= d1b_meta_q;

    for (int lane = 0; lane < 4; lane++) begin
      d3_zero_q[lane]    <= d2_zero_q[lane];
      d3_sign_q[lane]    <= d2_sign_q[lane];
      d3_rs_or_q[lane]   <= d2_rs_or_d[lane];
      d3_norm_hi_q[lane] <= d2_norm_hi_d[lane];
      d3_exp_q[lane]     <= d2_exp_q[lane];
    end
    d3_meta_q <= d2_meta_q;

    // Stage D3 -> M0: 4-lane isolated operand boundary to 4x airtllm_fp32_mul_p2 (<= 64 FO/lane).
    if (d3_v_a_q) begin
      mul_a_vec_q[31:0] <= d3_fp32_pack[31:0];
      mul_b_vec_q[31:0] <= d3_scale_pack[31:0];
      mul_need_tsc_q    <= d3_meta_q.w8_mode && (!cfg_tscale_is_one_q);
      mul_meta_q        <= d3_meta_q;
    end else if (w8_tsc_v_a_q) begin
      mul_a_vec_q[31:0] <= w8_tsc_hold_data_q[31:0];
      mul_b_vec_q[31:0] <= cfg_tscale_fp32_q;
      mul_need_tsc_q    <= 1'b0;
      mul_meta_q        <= w8_tsc_hold_meta_q;
    end
    if (d3_v_b_q) begin
      mul_a_vec_q[63:32] <= d3_fp32_pack[63:32];
      mul_b_vec_q[63:32] <= d3_scale_pack[63:32];
    end else if (w8_tsc_v_b_q) begin
      mul_a_vec_q[63:32] <= w8_tsc_hold_data_q[63:32];
      mul_b_vec_q[63:32] <= cfg_tscale_fp32_q;
    end
    if (d3_v_c_q) begin
      mul_a_vec_q[95:64] <= d3_fp32_pack[95:64];
      mul_b_vec_q[95:64] <= d3_scale_pack[95:64];
    end else if (w8_tsc_v_c_q) begin
      mul_a_vec_q[95:64] <= w8_tsc_hold_data_q[95:64];
      mul_b_vec_q[95:64] <= cfg_tscale_fp32_q;
    end
    if (d3_v_d_q) begin
      mul_a_vec_q[127:96] <= d3_fp32_pack[127:96];
      mul_b_vec_q[127:96] <= d3_scale_pack[127:96];
    end else if (w8_tsc_v_d_q) begin
      mul_a_vec_q[127:96] <= w8_tsc_hold_data_q[127:96];
      mul_b_vec_q[127:96] <= cfg_tscale_fp32_q;
    end

    m_d1_need_tsc_q <= mul_need_tsc_q;
    m_d2_need_tsc_q <= m_d1_need_tsc_q;
    m_d1_meta_q     <= mul_meta_q;
    m_d2_meta_q     <= m_d1_meta_q;

    if (m_d2_valid_q && m_d2_need_tsc_q) begin
      w8_tsc_hold_data_q <= i_mul_prod_vec;
      w8_tsc_hold_meta_q <= m_d2_meta_q;
    end

    // Registered downstream output beats to u_pf_row_buf & u_pf_drain_topk.
    if (emit_now && (m_d2_meta_q.drain_mode == DRAIN_ROW_BUF)) begin
      row_blk_data_q    <= i_mul_prod_vec;
      row_blk_row_q     <= m_d2_meta_q.row_slot;
      row_blk_word_q    <= emit_row_word;
      row_blk_half_q    <= m_d2_meta_q.half_sel;
      row_blk_rmw_q     <= m_d2_meta_q.rmw_acc_en;
      row_blk_op_last_q <= m_d2_meta_q.op_last;
    end

    if (emit_now && ((m_d2_meta_q.drain_mode == DRAIN_DIRECT) ||
        (m_d2_meta_q.drain_mode == DRAIN_LMH_TOPK))) begin
      direct_data_q <= i_mul_prod_vec;
      direct_last_q <= m_d2_meta_q.op_last;
    end
  end
endmodule
