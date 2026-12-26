// Clean-room NormQuant Stage-3 core (BF16 RCP ROM, 8-lane quant, streaming emit, 0-ULP).
// RTL_STRUCTURE: behavioral
// RTL_CHILD_INSTANCE_SITES: 0
module airtllm_nq_quant_bcast_core (
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic         i_clk,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         i_rst_n,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         i_hub_cfg_valid,
  /* verilator lint_off UNUSEDSIGNAL */
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic [127:0] i_hub_cfg_word,
  /* verilator lint_on UNUSEDSIGNAL */
  // Upstream status aggregation
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         i_s1_busy,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         i_s2_busy,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         i_s1_err,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         i_s2_err,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         o_nq_busy_q,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         o_nq_err_q,
  // Stage-2 normalized 8xFP32 input stream
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         i_norm_valid,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         o_norm_ready,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic [255:0] i_norm_data,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic [5:0]   i_norm_row_idx,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         i_norm_last,
  // MoE 64-row random gather slot interface
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         i_gather_slot_valid,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic [15:0]  i_gather_slot_id,
  // Quantized activation broadcast AXIS output (100% registered)
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         m_axis_act_out_tvalid,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         m_axis_act_out_tready,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  output logic [127:0] m_axis_act_out_tdata,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  output logic [3:0]   m_axis_act_out_tuser,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  output logic         m_axis_act_out_tlast,
  // 16-URAM288 row_buf interface (5-cycle read latency)
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         o_row_wr_en_q,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  output logic [13:0]  o_row_wr_addr_q,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  output logic [255:0] o_row_wr_data_q,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         o_row_rd_en_q,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  output logic [13:0]  o_row_rd_addr_q,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         i_row_rd_valid_q,
  // Pipelined 8/16-way DAZ amax tree control & shared Stage-0 BF16 tap
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         o_amax_soft_clr,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         o_in_is_gather_q,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         o_amax_norm_valid,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         o_amax_norm_bf16,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         o_amax_norm_half_q,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  output logic [16:0]  o_amax_norm_meta_q,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         o_amax_gath_valid,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         o_amax_gath_bf16,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         o_amax_gath_half_q,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  output logic [16:0]  o_amax_gath_meta_q,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         i_s0_bf16_valid_q,
  /* verilator lint_off UNUSEDSIGNAL */
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic [9:0]   i_s0_bf16_meta_q,
  /* verilator lint_on UNUSEDSIGNAL */
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic [255:0] i_s0_vec_q,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         i_amax16_valid_q,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic [31:0]  i_amax16_fp32_q,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic [16:0]  i_amax16_meta_q,
  // BRAM36 buffer control & readback (y_dly read, sc_buf rw, q_buf rw)
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         o_y_rd_en_q,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  output logic [6:0]   o_y_rd_addr_q,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         i_y_rd_valid_q,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic [255:0] i_y_rd_data_q,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         o_sc_wr_en_q,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  output logic [5:0]   o_sc_wr_addr_q,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  output logic [127:0] o_sc_wr_data_q,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         o_sc_rd_en_q,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  output logic [5:0]   o_sc_rd_addr_q,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         i_sc_rd_valid_q,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic [127:0] i_sc_rd_data_q,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         o_q_wr_en_q,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  output logic [8:0]   o_q_wr_addr_q,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  output logic [128:0] o_q_wr_data_q,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         o_q_rd_en_q,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  output logic [8:0]   o_q_rd_addr_q,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         i_q_rd_valid_q,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic [128:0] i_q_rd_data_q,
  // Registered Stage-3 FP32 operator & BF16 RCP ROM interface
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         o_sc_valid_q,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  output logic [31:0]  o_amax_fp32_q,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  output logic [31:0]  o_q_inv_fp32_q,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         i_sc_valid_q,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic [31:0]  i_sc_fp32_q,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         o_rom_valid_q,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  output logic [8:0]   o_rom_addr_q,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  output logic [7:0]   o_rom_exp_q,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  output logic         o_rom_zero_q,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  output logic         o_rom_direct_q,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         i_rcp_valid_q,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic [31:0]  i_rcp_fp32_q,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         o_qmul_valid_q,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  output logic [255:0] o_qmul_y_vec_q,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  output logic [31:0]  o_q_inv_sc_q,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  output logic [10:0]  o_qmul_meta_q,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         i_qrne_valid_q,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic [63:0]  i_qrne_i8_q,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic [31:0]  i_qrne_i4_q,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic [10:0]  i_qrne_meta_q
);
  localparam bit [31:0] FP32_INV_7      = 32'h3E12_4925;
  localparam bit [5:0]  TILE_MAX_ROW_U6 = 6'd42;
  localparam bit [3:0]  EMIT_DEPTH_U4   = 4'd8;
  localparam bit [7:0]  YDLY_CRED_INIT  = 8'd124;
  localparam int unsigned RCP_SB_DEPTH  = 4;

  // 5-state one-hot emit FSM (streaming E_SCALES/E_DATA behind 8-lane quantizer).
  typedef enum logic [4:0] {
    E_IDLE   = 5'b00001,
    E_MASK   = 5'b00010,
    E_SCALES = 5'b00100,
    E_DATA   = 5'b01000,
    E_DRAIN  = 5'b10000
  } emit_state_e;

  // Exact IEEE-754 RNE FP32 -> BF16 conversion (FTZ/DAZ, matches Golden fp32_to_bf16_u16).
  function automatic logic [15:0] fp32_to_bf16_rne(input logic [31:0] x);
    logic [7:0]  exp_u;
    logic [22:0] mant_u;
    logic [15:0] hi_u;
    logic        round_up;
    exp_u  = x[30:23];
    mant_u = x[22:0];
    if (exp_u == 8'hFF) begin
      fp32_to_bf16_rne = (mant_u != 23'd0) ? 16'h7FC0 : x[31:16];
    end else if (exp_u == 8'h00) begin
      fp32_to_bf16_rne = {x[31], 15'd0};
    end else begin
      round_up         = x[15] && ((x[14:0] != 15'd0) || x[16]);
      hi_u             = x[31:16] + {15'd0, round_up};
      fp32_to_bf16_rne = hi_u;
    end
  endfunction

  // Stage-2 local synchronous reset.
  (* CLOCK_BUFFER_TYPE = "NONE", equivalent_register_removal = "no",
     shreg_extract = "no", keep = "true" *)
  logic local_rst_n_q;
  logic rst_released_q;
  logic nq_busy_q;
  logic nq_err_q;

  // Configuration registers (Stage-2 local reset on mode/stored_dim_k, reset-free on active dims).
  logic        in_is_gather_q;
  logic [15:0] stored_dim_k_q;
  (* direct_reset = "no", extract_reset = "no" *)
  logic [1:0]  cfg_act_fmt_q;
  (* direct_reset = "no", extract_reset = "no" *)
  logic [15:0] cfg_dim_k_q;
  (* direct_reset = "no", extract_reset = "no" *)
  logic [8:0]  cfg_vbeats_m1_q;
  (* direct_reset = "no", extract_reset = "no" *)
  logic [7:0]  cfg_grps_m1_q;
  (* direct_reset = "no", extract_reset = "no" *)
  logic [4:0]  cfg_sc_beats_m1_q;
  (* direct_reset = "no", extract_reset = "no" *)
  logic [31:0] cfg_thresh_l1_q;

  // Input stream, credit flow control, and ping-pong bank allocation registers.
  logic        in_bank_q;
  logic [1:0]  bank_busy_q;
  logic [1:0]  bank_sc_done_q;
  logic [5:0]  bank_a_sc_cnt_q;
  logic [5:0]  bank_b_sc_cnt_q;
  logic [9:0]  bank_a_q_cnt_q;
  logic [9:0]  bank_b_q_cnt_q;
  logic [8:0]  norm_beat_q;
  logic        norm_last_q;
  logic        norm_skip_q;
  logic [6:0]  y_wr_ptr_q;
  logic [7:0]  y_dly_credit_q;

  // Per-bank immutable row metadata (explicit scalars -> pure FFs, 0 wasted LUTRAM).
  (* direct_reset = "no", extract_reset = "no" *)
  logic [5:0]   bank_a_dst_row_q;
  (* direct_reset = "no", extract_reset = "no" *)
  logic [5:0]   bank_b_dst_row_q;
  (* direct_reset = "no", extract_reset = "no" *)
  logic [1:0]   bank_a_act_fmt_q;
  (* direct_reset = "no", extract_reset = "no" *)
  logic [1:0]   bank_b_act_fmt_q;
  (* direct_reset = "no", extract_reset = "no" *)
  logic [15:0]  bank_a_dim_k_q;
  (* direct_reset = "no", extract_reset = "no" *)
  logic [15:0]  bank_b_dim_k_q;
  (* direct_reset = "no", extract_reset = "no" *)
  logic [8:0]   bank_a_vbeats_m1_q;
  (* direct_reset = "no", extract_reset = "no" *)
  logic [8:0]   bank_b_vbeats_m1_q;
  (* direct_reset = "no", extract_reset = "no" *)
  logic [7:0]   bank_a_grps_m1_q;
  (* direct_reset = "no", extract_reset = "no" *)
  logic [7:0]   bank_b_grps_m1_q;
  (* direct_reset = "no", extract_reset = "no" *)
  logic [4:0]   bank_a_sc_beats_m1_q;
  (* direct_reset = "no", extract_reset = "no" *)
  logic [4:0]   bank_b_sc_beats_m1_q;
  (* direct_reset = "no", extract_reset = "no" *)
  logic [31:0]  bank_a_thresh_q;
  (* direct_reset = "no", extract_reset = "no" *)
  logic [31:0]  bank_b_thresh_q;
  (* direct_reset = "no", extract_reset = "no" *)
  logic [127:0] bank_a_a4_mask_lo_q;
  (* direct_reset = "no", extract_reset = "no" *)
  logic [127:0] bank_b_a4_mask_lo_q;
  (* direct_reset = "no", extract_reset = "no" *)
  logic [127:0] bank_a_a4_mask_hi_q;
  (* direct_reset = "no", extract_reset = "no" *)
  logic [127:0] bank_b_a4_mask_hi_q;

  // 64 x 32b single-write distributed LUTRAM for per-row thresh_l1 (direct async read).
  (* ram_style = "distributed" *)
  logic [31:0] thresh_l1_mem [0:63];

  // 64 x 16b single-write distributed LUTRAM gather slot FIFO (direct async read).
  (* ram_style = "distributed" *)
  logic [15:0] gath_fifo_mem [0:63];
  logic [5:0]  gath_wr_ptr_q;
  logic [5:0]  gath_rd_ptr_q;
  logic [6:0]  gath_cnt_q;
  logic        gath_row_active_q;
  logic [5:0]  gath_src_row_q;
  logic [8:0]  gath_beat_q;
  logic        gath_bank_q;
  logic        gath_is_bf16_q;

  // 6-stage gather sideband plain FF pipeline matching 1c rd_addr FF + 5c u_row_uram:
  // {is_bf16[11], last[10], bank[9], beat[8:0]} (0 short SRLs).
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [11:0] gath_sb_pipe_q [0:4];
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [11:0] gath_sb_out_q;

  // Registered u_row_uram write & read outputs.
  logic         row_wr_en_q;
  (* direct_reset = "no", extract_reset = "no" *)
  logic [13:0]  row_wr_addr_q;
  (* direct_reset = "no", extract_reset = "no" *)
  logic [255:0] row_wr_data_q;
  logic         row_rd_en_q;
  (* direct_reset = "no", extract_reset = "no" *)
  logic [13:0]  row_rd_addr_q;

  // Registered u_s3_ops.u_mul_scale inputs + 3-stage sideband pipe:
  // {last_grp[17], bank[16], is_a4[15], grp[14:7], y_even_ptr[6:0]} (18 bits).
  logic        sc_valid_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [31:0] sc_amax_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [31:0] sc_qinv_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [17:0] sc_sb_pipe_q [0:2];

  // Scale packer, 8-bit a4_mask shift accumulator, and registered sc_buf_mem write outputs.
  (* direct_reset = "no", extract_reset = "no" *)
  logic [127:0] sc_pack_q;
  (* direct_reset = "no", extract_reset = "no" *)
  logic [7:0]   a4_byte_q;
  logic         sc_wr_en_q;
  logic         sc_wr_last_q;
  logic         sc_wr_bank_q;
  (* direct_reset = "no", extract_reset = "no" *)
  logic [5:0]   sc_wr_addr_q;
  (* direct_reset = "no", extract_reset = "no" *)
  logic [127:0] sc_wr_data_q;

  // Registered u_bf16_rcp_rom inputs + 4-stage sideband pipe (1c reg + 3c ROM):
  // {bank[16], is_a4[15], grp[14:7], y_even_ptr[6:0]} (17 bits).
  logic        rom_valid_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [8:0]  rom_addr_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [7:0]  rom_exp_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic        rom_zero_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic        rom_direct_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [16:0] rcp_sb_pipe_q [0:RCP_SB_DEPTH-1];

  // 2-half-per-group y_dly_mem reader (direct II=1 locked to 8-lane Stage-2 rate; 0 group FIFO).
  logic         y_odd_pend_q;
  (* direct_reset = "no", extract_reset = "no" *)
  logic [6:0]   y_odd_addr_q;
  (* direct_reset = "no", extract_reset = "no" *)
  logic [31:0]  y_odd_inv_sc_q;
  (* direct_reset = "no", extract_reset = "no" *)
  logic [9:0]   y_odd_meta_q;
  logic         y_rd_en_q;
  (* direct_reset = "no", extract_reset = "no" *)
  logic [6:0]   y_rd_addr_q;
  // ydly_sb_pipe: {half[10], bank[9], is_a4[8], grp[7:0]} (11 bits).
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [10:0]  ydly_sb_pipe_q [0:2];
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [31:0]  ydly_inv_sa_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [31:0]  ydly_inv_sb_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [31:0]  ydly_inv_sc_q;

  // Registered 8-lane qmul operands (plain FFs, 0 keep LUT1s) + 3-stage sideband pipe.
  logic         qmul_valid_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [255:0] qmul_y_vec_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [31:0]  qmul_inv_sc_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [10:0]  qmul_sb_pipe_q [0:2];

  // 2-half quantize output packer & single q_buf_mem write registers.
  (* direct_reset = "no", extract_reset = "no" *)
  logic [63:0]  q_lo_hold_q;
  logic         q_wr_en_q;
  (* direct_reset = "no", extract_reset = "no" *)
  logic [8:0]   q_wr_addr_q;
  (* direct_reset = "no", extract_reset = "no" *)
  logic [128:0] q_wr_data_q;
  logic         q_wr_bank_q;

  // Emit FSM & single-write 8 x 133b distributed LUTRAM output FIFO (direct async read).
  (* ram_style = "distributed" *)
  logic [132:0] emit_fifo_mem [0:7];
  emit_state_e  emit_state_q;
  logic         emit_bank_q;
  logic [8:0]   emit_idx_q;
  logic         emit_mask_hi_q;
  logic [1:0]   emit_bram_inflight_q;
  logic [2:0]   emit_wr_ptr_q;
  logic [2:0]   emit_rd_ptr_q;
  logic [3:0]   emit_cnt_q;
  logic [3:0]   emit_credit_q;
  logic         sc_rd_en_q;
  (* direct_reset = "no", extract_reset = "no" *)
  logic [5:0]   sc_rd_addr_q;
  logic         q_rd_en_q;
  (* direct_reset = "no", extract_reset = "no" *)
  logic [8:0]   q_rd_addr_q;
  // 3-stage BRAM emit sideband: {is_bf16[1], is_last[0]} aligned with 1c rd_en_q + 2c BRAM read.
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [1:0]   emit_bram_sb_q [0:2];

  // Registered AXIS output slice.
  logic         act_out_valid_q;
  (* direct_reset = "no", extract_reset = "no" *)
  logic [127:0] act_out_data_q;
  (* direct_reset = "no", extract_reset = "no" *)
  logic [3:0]   act_out_user_q;
  (* direct_reset = "no", extract_reset = "no" *)
  logic         act_out_last_q;

  // Combinational helper signals.
  logic         cfg_soft_clr;
  logic [4:0]   cfg_in_opcode;
  logic [1:0]   cfg_in_act_fmt;
  logic         cfg_in_store_only;
  logic         cfg_in_gather;
  logic [15:0]  cfg_in_dim_k;
  logic [15:0]  cfg_eff_dim_k;
  logic [8:0]   cfg_eff_vbeats_m1;
  logic [7:0]   cfg_eff_grps_m1;
  logic [7:0]   cfg_eff_sc_beats;
  logic [4:0]   cfg_eff_sc_beats_m1;
  logic         cfg_start_norm;
  logic         cfg_start_gather;
  logic         norm_fire;
  logic         norm_skip_eff;
  logic         norm_is_bf16;
  logic         norm_active;
  logic         norm_amax_fire;
  logic         gath_fifo_push;
  logic         gath_fifo_pop;
  /* verilator lint_off UNUSEDSIGNAL */
  logic [15:0]  gath_slot_head;
  /* verilator lint_on UNUSEDSIGNAL */
  logic [31:0]  gath_thresh_rd;
  logic         gath_issue_rd;
  logic         gath_rd_is_bf16;
  logic         gath_active;
  logic         gath_amax_fire;
  logic         y_cred_dec;
  logic [127:0] bf16_packed_word;
  logic         amax_bk;
  logic [1:0]   amax_act_fmt;
  logic [31:0]  amax_thresh;
  logic         amax_is_a4;
  logic [5:0]   emit_dst_row;
  logic [1:0]   emit_act_fmt;
  logic [15:0]  emit_dim_k;
  logic [8:0]   emit_vbeats_m1;
  logic [7:0]   emit_grps_m1;
  logic [4:0]   emit_sc_beats_m1;
  logic [127:0] emit_a4_mask_lo;
  logic [127:0] emit_a4_mask_hi;
  logic [5:0]   emit_sc_cnt;
  logic         emit_sc_avail;
  logic         emit_bank_ready;
  logic [9:0]   emit_q_cnt;
  logic         emit_q_avail;
  logic [15:0]  sc_bf16_val;
  logic [7:0]   sc_bf16_exp;
  logic [6:0]   sc_bf16_mant;
  logic [8:0]   sc_rom_addr;
  logic         sc_rom_zero;
  logic         sc_rom_direct;
  logic [127:0] sc_pack_base;
  logic [127:0] sc_pack_next;
  logic [7:0]   a4_byte_base;
  logic [7:0]   a4_byte_next;
  logic         sc_commit;
  logic         emit_start_meta;
  logic         emit_push_mask;
  logic         emit_issue_sc;
  logic         emit_issue_q;
  logic         emit_fifo_wr_en;
  logic [132:0] emit_fifo_wr_word;
  logic         emit_has_data;
  logic         emit_fifo_pop;
  logic [132:0] emit_fifo_rd_word;
  logic [127:0] emit_meta_word;
  logic [3:0]   emit_meta_user;
  logic [3:0]   emit_q_user;
  logic         emit_bram_issue;
  logic         emit_bram_ret;
  logic         s3_active;

  // Stage-2 local synchronous reset FF.
  // rtl-quality: allow sequential-block-without-reset -- Stage-2 synchronous reset register
  always_ff @(posedge i_clk) begin
    local_rst_n_q <= i_rst_n;
  end

  // Config decode.
  assign cfg_soft_clr      = i_hub_cfg_valid && i_hub_cfg_word[19];
  assign cfg_in_opcode     = i_hub_cfg_word[4:0];
  assign cfg_in_act_fmt    = i_hub_cfg_word[6:5];
  assign cfg_in_store_only = i_hub_cfg_word[14];
  assign cfg_in_gather     = i_hub_cfg_word[15];
  assign cfg_in_dim_k      = i_hub_cfg_word[53:38];
  assign cfg_start_norm    = i_hub_cfg_valid && (!cfg_soft_clr) &&
      (cfg_in_opcode == airtllm_pkg::OP_RMSNORM_QUANT) &&
      (!cfg_in_store_only) && (!cfg_in_gather);
  assign cfg_start_gather  = i_hub_cfg_valid && (!cfg_soft_clr) && cfg_in_gather &&
      ((cfg_in_opcode == airtllm_pkg::OP_MOE_LAYER) ||
       (cfg_in_opcode == airtllm_pkg::OP_RMSNORM_QUANT));

  assign cfg_eff_dim_k       = (cfg_in_dim_k != 16'd0) ? cfg_in_dim_k :
      ((stored_dim_k_q != 16'd0) ? stored_dim_k_q : 16'd1024);
  assign cfg_eff_vbeats_m1   = (cfg_eff_dim_k[12:3] == 10'd0) ? 9'd7 :
      9'(cfg_eff_dim_k[12:3] - 10'd1);
  assign cfg_eff_grps_m1     = (cfg_eff_dim_k[12:4] == 9'd0) ? 8'd3 :
      8'(cfg_eff_dim_k[12:4] - 9'd1);
  assign cfg_eff_sc_beats    = 8'(({1'b0, cfg_eff_grps_m1} + 9'd8) >> 3);
  assign cfg_eff_sc_beats_m1 = (cfg_eff_sc_beats == 8'd0) ? 5'd0 : 5'(cfg_eff_sc_beats - 8'd1);

  // Pure-FF backpressure on Stage-2 input (credit-protected for 128-deep y_dly_mem).
  assign norm_is_bf16   = (cfg_act_fmt_q == airtllm_pkg::ACT_FMT_BF16);
  assign o_norm_ready   = rst_released_q && (!in_is_gather_q) &&
      ((norm_beat_q != 9'd0) || (!bank_busy_q[in_bank_q])) &&
      (norm_is_bf16 || (y_dly_credit_q != 8'd0));
  assign norm_fire      = i_norm_valid && o_norm_ready;
  assign norm_skip_eff  = (norm_beat_q == 9'd0) ? (i_norm_row_idx >= TILE_MAX_ROW_U6) : norm_skip_q;
  assign norm_active    = norm_fire && (!norm_skip_eff);
  assign norm_amax_fire = norm_active && (!norm_is_bf16);

  // Gather distributed LUTRAM FIFO (direct async read) and credit-gated URAM reader controls.
  assign gath_fifo_push  = rst_released_q && i_gather_slot_valid && (gath_cnt_q < 7'd64);
  assign gath_slot_head  = gath_fifo_mem[gath_rd_ptr_q];
  assign gath_thresh_rd  = thresh_l1_mem[gath_slot_head[5:0]];
  assign gath_fifo_pop   = rst_released_q && in_is_gather_q && (!gath_row_active_q) &&
      (gath_cnt_q != 7'd0) && (!bank_busy_q[in_bank_q]);
  assign gath_issue_rd   = gath_row_active_q && (gath_is_bf16_q || (y_dly_credit_q != 8'd0));
  assign gath_rd_is_bf16 = gath_sb_out_q[11];
  assign gath_active     = in_is_gather_q && i_row_rd_valid_q;
  assign gath_amax_fire  = gath_active && (!gath_rd_is_bf16);
  assign y_cred_dec      = norm_amax_fire || (gath_issue_rd && (!gath_is_bf16_q));

  // Shared Stage-0 registered vector tap for BF16 conversion (zero duplicate 256b mux).
  always_comb begin
    for (int lane = 0; lane < 8; lane = lane + 1) begin
      bf16_packed_word[lane * 16 +: 16] = fp32_to_bf16_rne(i_s0_vec_q[lane * 32 +: 32]);
    end
  end

  // Scalar per-bank metadata selectors (2:1 pure FF mux).
  assign amax_bk          = i_amax16_meta_q[15];
  assign amax_act_fmt     = amax_bk ? bank_b_act_fmt_q : bank_a_act_fmt_q;
  assign amax_thresh      = amax_bk ? bank_b_thresh_q : bank_a_thresh_q;
  assign emit_dst_row     = emit_bank_q ? bank_b_dst_row_q : bank_a_dst_row_q;
  assign emit_act_fmt     = emit_bank_q ? bank_b_act_fmt_q : bank_a_act_fmt_q;
  assign emit_dim_k       = emit_bank_q ? bank_b_dim_k_q : bank_a_dim_k_q;
  assign emit_vbeats_m1   = emit_bank_q ? bank_b_vbeats_m1_q : bank_a_vbeats_m1_q;
  assign emit_grps_m1     = emit_bank_q ? bank_b_grps_m1_q : bank_a_grps_m1_q;
  assign emit_sc_beats_m1 = emit_bank_q ? bank_b_sc_beats_m1_q : bank_a_sc_beats_m1_q;
  assign emit_a4_mask_lo  = emit_bank_q ? bank_b_a4_mask_lo_q : bank_a_a4_mask_lo_q;
  assign emit_a4_mask_hi  = emit_bank_q ? bank_b_a4_mask_hi_q : bank_a_a4_mask_hi_q;
  assign emit_sc_cnt      = emit_bank_q ? bank_b_sc_cnt_q : bank_a_sc_cnt_q;
  assign emit_sc_avail    = ({1'b0, emit_idx_q[4:0]} < emit_sc_cnt) ||
      (sc_wr_en_q && (sc_wr_bank_q == emit_bank_q) && ({1'b0, emit_idx_q[4:0]} == emit_sc_cnt));
  assign emit_bank_ready  = (emit_act_fmt == airtllm_pkg::ACT_FMT_MIXED_A4A8) ?
      bank_sc_done_q[emit_bank_q] : bank_busy_q[emit_bank_q];
  assign emit_q_cnt       = emit_bank_q ? bank_b_q_cnt_q : bank_a_q_cnt_q;
  assign emit_q_avail     = ({1'b0, emit_idx_q} < emit_q_cnt) ||
      (q_wr_en_q && (q_wr_bank_q == emit_bank_q) && ({1'b0, emit_idx_q} == emit_q_cnt));

  // Amax -> scale multiply A4/A8 decision (exact uint32 compare matching Golden).
  always_comb begin
    case (amax_act_fmt)
      airtllm_pkg::ACT_FMT_PURE_A4: begin
        amax_is_a4 = 1'b1;
      end
      airtllm_pkg::ACT_FMT_MIXED_A4A8: begin
        amax_is_a4 = !(i_amax16_fp32_q > amax_thresh);
      end
      default: begin
        amax_is_a4 = 1'b0;
      end
    endcase
  end

  // Scale BF16 RNE rounding, ROM address decode, explicit 8-way scale/a4_mask packers.
  assign sc_bf16_val   = fp32_to_bf16_rne(i_sc_fp32_q);
  assign sc_bf16_exp   = sc_bf16_val[14:7];
  assign sc_bf16_mant  = sc_bf16_val[6:0];
  assign sc_rom_zero   = (sc_bf16_exp == 8'd0) || (sc_bf16_exp == 8'd253) ||
      (sc_bf16_exp == 8'd255);
  assign sc_rom_direct = (sc_bf16_exp == 8'd1) || (sc_bf16_exp == 8'd254);
  assign sc_rom_addr   = (sc_bf16_exp == 8'd1)   ? {2'b10, sc_bf16_mant} :
                         (sc_bf16_exp == 8'd254) ? {2'b11, sc_bf16_mant} :
                                                   {1'b0, sc_bf16_exp[0], sc_bf16_mant};

  assign sc_pack_base = (sc_sb_pipe_q[2][9:7] == 3'd0) ? 128'd0 : sc_pack_q;
  assign a4_byte_base = (sc_sb_pipe_q[2][9:7] == 3'd0) ? 8'd0 : a4_byte_q;
  assign sc_commit    = i_sc_valid_q && ((sc_sb_pipe_q[2][9:7] == 3'd7) || sc_sb_pipe_q[2][17]);

  always_comb begin
    sc_pack_next = sc_pack_base;
    a4_byte_next = a4_byte_base;
    case (sc_sb_pipe_q[2][9:7])
      3'd0: begin
        sc_pack_next[15:0]  = sc_bf16_val;
        a4_byte_next[0]     = sc_sb_pipe_q[2][15];
      end
      3'd1: begin
        sc_pack_next[31:16] = sc_bf16_val;
        a4_byte_next[1]     = sc_sb_pipe_q[2][15];
      end
      3'd2: begin
        sc_pack_next[47:32] = sc_bf16_val;
        a4_byte_next[2]     = sc_sb_pipe_q[2][15];
      end
      3'd3: begin
        sc_pack_next[63:48] = sc_bf16_val;
        a4_byte_next[3]     = sc_sb_pipe_q[2][15];
      end
      3'd4: begin
        sc_pack_next[79:64] = sc_bf16_val;
        a4_byte_next[4]     = sc_sb_pipe_q[2][15];
      end
      3'd5: begin
        sc_pack_next[95:80] = sc_bf16_val;
        a4_byte_next[5]     = sc_sb_pipe_q[2][15];
      end
      3'd6: begin
        sc_pack_next[111:96] = sc_bf16_val;
        a4_byte_next[6]      = sc_sb_pipe_q[2][15];
      end
      default: begin
        sc_pack_next[127:112] = sc_bf16_val;
        a4_byte_next[7]       = sc_sb_pipe_q[2][15];
      end
    endcase
  end

  // Emit FSM combinational controls & metadata beat construction (streaming SCALES/DATA).
  assign emit_start_meta = (emit_state_q == E_IDLE) && emit_bank_ready &&
      (emit_credit_q != 4'd0);
  assign emit_push_mask  = (emit_state_q == E_MASK) && (emit_credit_q != 4'd0);
  assign emit_issue_sc   = (emit_state_q == E_SCALES) && emit_sc_avail &&
      (emit_credit_q != 4'd0);
  assign emit_issue_q    = (emit_state_q == E_DATA) && emit_q_avail && (emit_credit_q != 4'd0);
  assign emit_bram_issue = emit_issue_sc || emit_issue_q;
  assign emit_bram_ret   = i_sc_rd_valid_q || i_q_rd_valid_q;

  always_comb begin
    if (emit_act_fmt == airtllm_pkg::ACT_FMT_BF16) begin
      emit_meta_user = airtllm_pkg::TUSER_ACT_BF16_META;
      emit_meta_word = {
          108'd0,
          emit_dim_k,
          emit_dst_row[3:0]
      };
    end else begin
      emit_meta_user = airtllm_pkg::TUSER_ACT_META;
      emit_meta_word = {
          100'd0,
          (emit_act_fmt == airtllm_pkg::ACT_FMT_MIXED_A4A8),
          1'b0,
          emit_act_fmt,
          emit_dim_k,
          2'd0,
          emit_dst_row
      };
    end

    if (emit_bram_sb_q[2][1]) begin
      emit_q_user = airtllm_pkg::TUSER_ACT_BF16_DATA;
    end else if (i_q_rd_data_q[128]) begin
      emit_q_user = airtllm_pkg::TUSER_ACT_A4_DATA;
    end else begin
      emit_q_user = airtllm_pkg::TUSER_ACT_A8_DATA;
    end

    emit_fifo_wr_en   = 1'b0;
    emit_fifo_wr_word = 133'd0;
    if (emit_start_meta) begin
      emit_fifo_wr_en   = 1'b1;
      emit_fifo_wr_word = {1'b0, emit_meta_user, emit_meta_word};
    end else if (emit_push_mask) begin
      emit_fifo_wr_en   = 1'b1;
      emit_fifo_wr_word = {
          1'b0,
          airtllm_pkg::TUSER_ACT_META,
          emit_mask_hi_q ? emit_a4_mask_hi : emit_a4_mask_lo
      };
    end else if (i_sc_rd_valid_q) begin
      emit_fifo_wr_en   = 1'b1;
      emit_fifo_wr_word = {1'b0, airtllm_pkg::TUSER_ACT_SCALES, i_sc_rd_data_q};
    end else if (i_q_rd_valid_q) begin
      emit_fifo_wr_en   = 1'b1;
      emit_fifo_wr_word = {emit_bram_sb_q[2][0], emit_q_user, i_q_rd_data_q[127:0]};
    end
  end

  assign emit_fifo_rd_word = emit_fifo_mem[emit_rd_ptr_q];
  assign emit_has_data     = (emit_cnt_q != 4'd0);
  assign emit_fifo_pop     = emit_has_data && ((!act_out_valid_q) || m_axis_act_out_tready);

  assign s3_active = (bank_busy_q != 2'b00) || (gath_cnt_q != 7'd0) || gath_row_active_q ||
      sc_valid_q || rom_valid_q || y_odd_pend_q || y_rd_en_q || i_y_rd_valid_q || qmul_valid_q ||
      i_qrne_valid_q || (emit_cnt_q != 4'd0) || act_out_valid_q || row_wr_en_q || q_wr_en_q;

  // Stage-3 control FSM, pointers, credits, and valid registers (Stage-2 local reset).
  always_ff @(posedge i_clk) begin
    if (!local_rst_n_q) begin
      rst_released_q       <= 1'b0;
      nq_busy_q            <= 1'b0;
      nq_err_q             <= 1'b0;
      in_is_gather_q       <= 1'b0;
      stored_dim_k_q       <= 16'd1024;
      in_bank_q            <= 1'b0;
      bank_busy_q          <= 2'b00;
      bank_sc_done_q       <= 2'b00;
      bank_a_sc_cnt_q      <= 6'd0;
      bank_b_sc_cnt_q      <= 6'd0;
      bank_a_q_cnt_q       <= 10'd0;
      bank_b_q_cnt_q       <= 10'd0;
      norm_beat_q          <= 9'd0;
      norm_last_q          <= 1'b0;
      norm_skip_q          <= 1'b0;
      y_wr_ptr_q           <= 7'd0;
      y_dly_credit_q       <= YDLY_CRED_INIT;
      gath_wr_ptr_q        <= 6'd0;
      gath_rd_ptr_q        <= 6'd0;
      gath_cnt_q           <= 7'd0;
      gath_row_active_q    <= 1'b0;
      gath_src_row_q       <= 6'd0;
      gath_beat_q          <= 9'd0;
      gath_bank_q          <= 1'b0;
      gath_is_bf16_q       <= 1'b0;
      row_wr_en_q          <= 1'b0;
      row_rd_en_q          <= 1'b0;
      sc_valid_q           <= 1'b0;
      sc_wr_en_q           <= 1'b0;
      sc_wr_last_q         <= 1'b0;
      sc_wr_bank_q         <= 1'b0;
      rom_valid_q          <= 1'b0;
      y_odd_pend_q         <= 1'b0;
      y_rd_en_q            <= 1'b0;
      qmul_valid_q         <= 1'b0;
      q_wr_en_q            <= 1'b0;
      q_wr_bank_q          <= 1'b0;
      emit_state_q         <= E_IDLE;
      emit_bank_q          <= 1'b0;
      emit_idx_q           <= 9'd0;
      emit_mask_hi_q       <= 1'b0;
      emit_bram_inflight_q <= 2'd0;
      emit_wr_ptr_q        <= 3'd0;
      emit_rd_ptr_q        <= 3'd0;
      emit_cnt_q           <= 4'd0;
      emit_credit_q        <= EMIT_DEPTH_U4;
      sc_rd_en_q           <= 1'b0;
      q_rd_en_q            <= 1'b0;
      act_out_valid_q      <= 1'b0;
    end else if (cfg_soft_clr) begin
      rst_released_q       <= 1'b0;
      nq_busy_q            <= 1'b0;
      nq_err_q             <= 1'b0;
      in_is_gather_q       <= 1'b0;
      stored_dim_k_q       <= 16'd1024;
      in_bank_q            <= 1'b0;
      bank_busy_q          <= 2'b00;
      bank_sc_done_q       <= 2'b00;
      bank_a_sc_cnt_q      <= 6'd0;
      bank_b_sc_cnt_q      <= 6'd0;
      bank_a_q_cnt_q       <= 10'd0;
      bank_b_q_cnt_q       <= 10'd0;
      norm_beat_q          <= 9'd0;
      norm_last_q          <= 1'b0;
      norm_skip_q          <= 1'b0;
      y_wr_ptr_q           <= 7'd0;
      y_dly_credit_q       <= YDLY_CRED_INIT;
      gath_wr_ptr_q        <= 6'd0;
      gath_rd_ptr_q        <= 6'd0;
      gath_cnt_q           <= 7'd0;
      gath_row_active_q    <= 1'b0;
      gath_src_row_q       <= 6'd0;
      gath_beat_q          <= 9'd0;
      gath_bank_q          <= 1'b0;
      gath_is_bf16_q       <= 1'b0;
      row_wr_en_q          <= 1'b0;
      row_rd_en_q          <= 1'b0;
      sc_valid_q           <= 1'b0;
      sc_wr_en_q           <= 1'b0;
      sc_wr_last_q         <= 1'b0;
      sc_wr_bank_q         <= 1'b0;
      rom_valid_q          <= 1'b0;
      y_odd_pend_q         <= 1'b0;
      y_rd_en_q            <= 1'b0;
      qmul_valid_q         <= 1'b0;
      q_wr_en_q            <= 1'b0;
      q_wr_bank_q          <= 1'b0;
      emit_state_q         <= E_IDLE;
      emit_bank_q          <= 1'b0;
      emit_idx_q           <= 9'd0;
      emit_mask_hi_q       <= 1'b0;
      emit_bram_inflight_q <= 2'd0;
      emit_wr_ptr_q        <= 3'd0;
      emit_rd_ptr_q        <= 3'd0;
      emit_cnt_q           <= 4'd0;
      emit_credit_q        <= EMIT_DEPTH_U4;
      sc_rd_en_q           <= 1'b0;
      q_rd_en_q            <= 1'b0;
      act_out_valid_q      <= 1'b0;
    end else begin
      rst_released_q <= 1'b1;
      nq_busy_q      <= i_s1_busy || i_s2_busy || s3_active;
      nq_err_q       <= nq_err_q || i_s1_err || i_s2_err;

      row_wr_en_q    <= norm_fire;
      row_rd_en_q    <= gath_issue_rd;
      sc_valid_q     <= i_amax16_valid_q;
      sc_wr_en_q     <= sc_commit;
      sc_wr_last_q   <= sc_commit && sc_sb_pipe_q[2][17];
      sc_wr_bank_q   <= sc_sb_pipe_q[2][16];
      rom_valid_q    <= i_sc_valid_q;
      sc_rd_en_q     <= emit_issue_sc;
      q_rd_en_q      <= emit_issue_q;
      qmul_valid_q   <= i_y_rd_valid_q;

      // Config updates for normal NormQuant vs Gather mode.
      if (cfg_start_norm) begin
        in_is_gather_q    <= 1'b0;
        stored_dim_k_q    <= cfg_eff_dim_k;
        norm_beat_q       <= 9'd0;
        norm_last_q       <= 1'b0;
        norm_skip_q       <= 1'b0;
        gath_wr_ptr_q     <= 6'd0;
        gath_rd_ptr_q     <= 6'd0;
        gath_cnt_q        <= 7'd0;
        gath_row_active_q <= 1'b0;
      end else if (cfg_start_gather) begin
        in_is_gather_q    <= 1'b1;
      end

      // Stage-2 non-gather row/beat tracking & bank allocation.
      if (norm_fire) begin
        if (norm_beat_q == 9'd0) begin
          norm_skip_q <= (i_norm_row_idx >= TILE_MAX_ROW_U6);
          if (i_norm_row_idx < TILE_MAX_ROW_U6) begin
            bank_busy_q[in_bank_q] <= 1'b1;
          end
        end

        if (norm_last_q || i_norm_last) begin
          norm_beat_q <= 9'd0;
          norm_last_q <= 1'b0;
          norm_skip_q <= 1'b0;
          if (!norm_skip_eff) begin
            in_bank_q <= ~in_bank_q;
          end
        end else begin
          norm_beat_q <= norm_beat_q + 9'd1;
          norm_last_q <= ((norm_beat_q + 9'd1) == cfg_vbeats_m1_q);
        end
      end

      // Gather slot distributed FIFO pointers and count.
      if (gath_fifo_push) begin
        gath_wr_ptr_q <= gath_wr_ptr_q + 6'd1;
      end
      if (gath_fifo_pop && (!cfg_start_norm)) begin
        gath_rd_ptr_q          <= gath_rd_ptr_q + 6'd1;
        gath_row_active_q      <= 1'b1;
        gath_src_row_q         <= gath_slot_head[5:0];
        gath_beat_q            <= 9'd0;
        gath_bank_q            <= in_bank_q;
        gath_is_bf16_q         <= (cfg_act_fmt_q == airtllm_pkg::ACT_FMT_BF16);
        bank_busy_q[in_bank_q] <= 1'b1;
        in_bank_q              <= ~in_bank_q;
      end
      if (!cfg_start_norm) begin
        case ({gath_fifo_push, gath_fifo_pop})
          2'b10:   gath_cnt_q <= gath_cnt_q + 7'd1;
          2'b01:   gath_cnt_q <= gath_cnt_q - 7'd1;
          default: gath_cnt_q <= gath_cnt_q;
        endcase
      end

      // Active gather URAM reader beat stepping.
      if (gath_issue_rd) begin
        if (gath_beat_q == cfg_vbeats_m1_q) begin
          gath_row_active_q <= 1'b0;
          gath_beat_q       <= 9'd0;
        end else begin
          gath_beat_q <= gath_beat_q + 9'd1;
        end
      end

      // Circular y_dly_mem write pointer and credit flow control.
      if (norm_amax_fire || gath_amax_fire) begin
        y_wr_ptr_q <= y_wr_ptr_q + 7'd1;
      end
      case ({y_cred_dec, y_rd_en_q})
        2'b10:   y_dly_credit_q <= y_dly_credit_q - 8'd1;
        2'b01:   y_dly_credit_q <= y_dly_credit_q + 8'd1;
        default: y_dly_credit_q <= y_dly_credit_q;
      endcase

      // 2-half-per-group y_dly_mem reader (even beat on i_rcp_valid_q, odd beat next cycle).
      y_rd_en_q <= 1'b0;
      if (i_rcp_valid_q) begin
        y_rd_en_q    <= 1'b1;
        y_odd_pend_q <= 1'b1;
      end else if (y_odd_pend_q) begin
        y_rd_en_q    <= 1'b1;
        y_odd_pend_q <= 1'b0;
      end

      // q_buf_mem write enable (BF16 Stage-0 tap OR 2-half 8-lane quantized commit).
      if (i_s0_bf16_valid_q) begin
        q_wr_en_q   <= 1'b1;
        q_wr_bank_q <= i_s0_bf16_meta_q[8];
      end else if (i_qrne_valid_q && i_qrne_meta_q[10]) begin
        q_wr_en_q   <= 1'b1;
        q_wr_bank_q <= i_qrne_meta_q[9];
      end else begin
        q_wr_en_q <= 1'b0;
      end

      // Per-bank scale & quantized progress counters (drive streaming E_SCALES & E_DATA).
      if (sc_wr_en_q) begin
        if (!sc_wr_bank_q) begin
          bank_a_sc_cnt_q <= bank_a_sc_cnt_q + 6'd1;
        end else begin
          bank_b_sc_cnt_q <= bank_b_sc_cnt_q + 6'd1;
        end
      end
      if (q_wr_en_q) begin
        if (!q_wr_bank_q) begin
          bank_a_q_cnt_q <= bank_a_q_cnt_q + 10'd1;
        end else begin
          bank_b_q_cnt_q <= bank_b_q_cnt_q + 10'd1;
        end
      end

      // Mark bank ready for MIXED_A4A8 E_MASK once final scale & a4_mask byte commit.
      if (sc_wr_en_q && sc_wr_last_q) begin
        bank_sc_done_q[sc_wr_bank_q] <= 1'b1;
      end

      // Emit BRAM inflight counter, FIFO pointers, count, and credit tracking.
      case ({emit_bram_issue, emit_bram_ret})
        2'b10:   emit_bram_inflight_q <= emit_bram_inflight_q + 2'd1;
        2'b01:   emit_bram_inflight_q <= emit_bram_inflight_q - 2'd1;
        default: emit_bram_inflight_q <= emit_bram_inflight_q;
      endcase

      if (emit_fifo_wr_en) begin
        emit_wr_ptr_q <= emit_wr_ptr_q + 3'd1;
      end
      if (emit_fifo_pop) begin
        emit_rd_ptr_q <= emit_rd_ptr_q + 3'd1;
      end
      case ({emit_fifo_wr_en, emit_fifo_pop})
        2'b10:   emit_cnt_q <= emit_cnt_q + 4'd1;
        2'b01:   emit_cnt_q <= emit_cnt_q - 4'd1;
        default: emit_cnt_q <= emit_cnt_q;
      endcase
      case ({(emit_start_meta || emit_push_mask || emit_bram_issue), emit_fifo_pop})
        2'b10:   emit_credit_q <= emit_credit_q - 4'd1;
        2'b01:   emit_credit_q <= emit_credit_q + 4'd1;
        default: emit_credit_q <= emit_credit_q;
      endcase

      // Registered AXIS output valid handshake.
      if (emit_fifo_pop) begin
        act_out_valid_q <= 1'b1;
      end else if (m_axis_act_out_tready) begin
        act_out_valid_q <= 1'b0;
      end

      // 5-state one-hot Emit FSM (streaming E_SCALES/E_DATA behind 8-lane quantizer).
      case (emit_state_q)
        E_IDLE: begin
          if (emit_start_meta) begin
            emit_idx_q     <= 9'd0;
            emit_mask_hi_q <= 1'b0;
            if (emit_act_fmt == airtllm_pkg::ACT_FMT_MIXED_A4A8) begin
              emit_state_q <= E_MASK;
            end else if (emit_act_fmt == airtllm_pkg::ACT_FMT_BF16) begin
              emit_state_q <= E_DATA;
            end else begin
              emit_state_q <= E_SCALES;
            end
          end
        end

        E_MASK: begin
          if (emit_push_mask) begin
            if ((!emit_mask_hi_q) && (emit_dim_k[15:4] > 12'd128)) begin
              emit_mask_hi_q <= 1'b1;
            end else begin
              emit_mask_hi_q <= 1'b0;
              emit_idx_q     <= 9'd0;
              emit_state_q   <= E_SCALES;
            end
          end
        end

        E_SCALES: begin
          if (emit_issue_sc) begin
            if (emit_idx_q[4:0] == emit_sc_beats_m1) begin
              emit_idx_q   <= 9'd0;
              emit_state_q <= E_DATA;
            end else begin
              emit_idx_q <= emit_idx_q + 9'd1;
            end
          end
        end

        E_DATA: begin
          if (emit_issue_q) begin
            if ((emit_act_fmt == airtllm_pkg::ACT_FMT_BF16) ?
                (emit_idx_q == emit_vbeats_m1) :
                (emit_idx_q[7:0] == emit_grps_m1)) begin
              emit_idx_q   <= 9'd0;
              emit_state_q <= E_DRAIN;
            end else begin
              emit_idx_q <= emit_idx_q + 9'd1;
            end
          end
        end

        E_DRAIN: begin
          if ((emit_bram_inflight_q == 2'd0) && (!sc_rd_en_q) && (!q_rd_en_q)) begin
            bank_sc_done_q[emit_bank_q] <= 1'b0;
            bank_busy_q[emit_bank_q]    <= 1'b0;
            if (!emit_bank_q) begin
              bank_a_sc_cnt_q <= 6'd0;
              bank_a_q_cnt_q  <= 10'd0;
            end else begin
              bank_b_sc_cnt_q <= 6'd0;
              bank_b_q_cnt_q  <= 10'd0;
            end
            emit_bank_q  <= ~emit_bank_q;
            emit_state_q <= E_IDLE;
          end
        end

        default: begin
          emit_state_q <= E_IDLE;
        end
      endcase
    end
  end

  // Isolated single-write-port 64 x 32b distributed LUTRAM for per-row thresh_l1.
  // rtl-quality: allow sequential-block-without-reset -- distributed LUTRAM thresh_l1 RAM
  always_ff @(posedge i_clk) begin
    if (norm_fire && (norm_beat_q == 9'd0)) begin
      thresh_l1_mem[i_norm_row_idx] <= cfg_thresh_l1_q;
    end
  end

  // Isolated single-write-port 64 x 16b distributed LUTRAM for gather slot FIFO.
  // rtl-quality: allow sequential-block-without-reset -- distributed LUTRAM gather slot FIFO
  always_ff @(posedge i_clk) begin
    if (gath_fifo_push) begin
      gath_fifo_mem[gath_wr_ptr_q] <= i_gather_slot_id;
    end
  end

  // Isolated single-write-port 8 x 133b distributed LUTRAM for emit decoupling FIFO.
  // rtl-quality: allow sequential-block-without-reset -- distributed LUTRAM emit output FIFO
  always_ff @(posedge i_clk) begin
    if (emit_fifo_wr_en) begin
      emit_fifo_mem[emit_wr_ptr_q] <= emit_fifo_wr_word;
    end
  end

  // Reset-free datapath, pipeline sidebands, BRAM/URAM addresses, and operator operand FFs.
  // rtl-quality: allow sequential-block-without-reset -- reset-free Stage-3 quant datapath FFs
  always_ff @(posedge i_clk) begin
    if (cfg_start_norm || cfg_start_gather) begin
      cfg_act_fmt_q     <= cfg_in_act_fmt;
      cfg_dim_k_q       <= cfg_eff_dim_k;
      cfg_vbeats_m1_q   <= cfg_eff_vbeats_m1;
      cfg_grps_m1_q     <= cfg_eff_grps_m1;
      cfg_sc_beats_m1_q <= cfg_eff_sc_beats_m1;
    end
    if (cfg_start_norm) begin
      cfg_thresh_l1_q <= i_hub_cfg_word[127:96];
    end

    // Latch per-bank immutable row metadata into explicit scalar FFs when bank is allocated.
    if (norm_fire && (norm_beat_q == 9'd0) && (i_norm_row_idx < TILE_MAX_ROW_U6)) begin
      if (!in_bank_q) begin
        bank_a_dst_row_q     <= i_norm_row_idx;
        bank_a_act_fmt_q     <= cfg_act_fmt_q;
        bank_a_dim_k_q       <= cfg_dim_k_q;
        bank_a_vbeats_m1_q   <= cfg_vbeats_m1_q;
        bank_a_grps_m1_q     <= cfg_grps_m1_q;
        bank_a_sc_beats_m1_q <= cfg_sc_beats_m1_q;
        bank_a_thresh_q      <= cfg_thresh_l1_q;
      end else begin
        bank_b_dst_row_q     <= i_norm_row_idx;
        bank_b_act_fmt_q     <= cfg_act_fmt_q;
        bank_b_dim_k_q       <= cfg_dim_k_q;
        bank_b_vbeats_m1_q   <= cfg_vbeats_m1_q;
        bank_b_grps_m1_q     <= cfg_grps_m1_q;
        bank_b_sc_beats_m1_q <= cfg_sc_beats_m1_q;
        bank_b_thresh_q      <= cfg_thresh_l1_q;
      end
    end else if (gath_fifo_pop && (!cfg_start_norm)) begin
      if (!in_bank_q) begin
        bank_a_dst_row_q     <= gath_slot_head[13:8];
        bank_a_act_fmt_q     <= cfg_act_fmt_q;
        bank_a_dim_k_q       <= cfg_dim_k_q;
        bank_a_vbeats_m1_q   <= cfg_vbeats_m1_q;
        bank_a_grps_m1_q     <= cfg_grps_m1_q;
        bank_a_sc_beats_m1_q <= cfg_sc_beats_m1_q;
        bank_a_thresh_q      <= gath_thresh_rd;
      end else begin
        bank_b_dst_row_q     <= gath_slot_head[13:8];
        bank_b_act_fmt_q     <= cfg_act_fmt_q;
        bank_b_dim_k_q       <= cfg_dim_k_q;
        bank_b_vbeats_m1_q   <= cfg_vbeats_m1_q;
        bank_b_grps_m1_q     <= cfg_grps_m1_q;
        bank_b_sc_beats_m1_q <= cfg_sc_beats_m1_q;
        bank_b_thresh_q      <= gath_thresh_rd;
      end
    end

    // u_row_uram write & read address/data registers.
    if (norm_fire) begin
      row_wr_addr_q <= {i_norm_row_idx, norm_beat_q[7:0]};
      row_wr_data_q <= i_norm_data;
    end
    if (gath_issue_rd) begin
      row_rd_addr_q <= {gath_src_row_q, gath_beat_q[7:0]};
    end

    // Gather 6-stage sideband plain FF pipeline (0 short SRLs).
    gath_sb_pipe_q[0] <= {
        gath_is_bf16_q,
        (gath_beat_q == cfg_vbeats_m1_q),
        gath_bank_q,
        gath_beat_q
    };
    for (int st = 1; st < 5; st = st + 1) begin
      gath_sb_pipe_q[st] <= gath_sb_pipe_q[st - 1];
    end
    gath_sb_out_q <= gath_sb_pipe_q[4];

    // Scale multiply operand FFs + 3-stage sideband pipe.
    if (i_amax16_valid_q) begin
      sc_amax_q <= i_amax16_fp32_q;
      sc_qinv_q <= amax_is_a4 ? FP32_INV_7 : airtllm_pkg::FP32_Q_INV_A8;
    end
    sc_sb_pipe_q[0] <= {
        i_amax16_meta_q[16],
        i_amax16_meta_q[15],
        amax_is_a4,
        i_amax16_meta_q[14:7],
        7'(i_amax16_meta_q[6:0] - 7'd1)
    };
    sc_sb_pipe_q[1] <= sc_sb_pipe_q[0];
    sc_sb_pipe_q[2] <= sc_sb_pipe_q[1];

    // Scale beat packer, 8-bit shift-commit a4_mask, sc_buf_mem write, and BF16 RCP ROM inputs.
    if (i_sc_valid_q) begin
      sc_pack_q    <= sc_pack_next;
      a4_byte_q    <= a4_byte_next;
      rom_addr_q   <= sc_rom_addr;
      rom_exp_q    <= sc_bf16_exp;
      rom_zero_q   <= sc_rom_zero;
      rom_direct_q <= sc_rom_direct;

      // Clear target bank's a4_mask on group 0 (disjoint from sc_commit since dim_k >= 64).
      if (sc_sb_pipe_q[2][14:7] == 8'd0) begin
        if (!sc_sb_pipe_q[2][16]) begin
          bank_a_a4_mask_lo_q <= 128'd0;
          bank_a_a4_mask_hi_q <= 128'd0;
        end else begin
          bank_b_a4_mask_lo_q <= 128'd0;
          bank_b_a4_mask_hi_q <= 128'd0;
        end
      end
    end
    if (sc_commit) begin
      sc_wr_addr_q <= {sc_sb_pipe_q[2][16], sc_sb_pipe_q[2][14:10]};
      sc_wr_data_q <= sc_pack_next;

      // 16-way byte-enable commit into bank a4_mask_lo / a4_mask_hi (0 128-way bit decoders).
      if (!sc_sb_pipe_q[2][16]) begin
        if (!sc_sb_pipe_q[2][14]) begin
          case (sc_sb_pipe_q[2][13:10])
            4'd0:    bank_a_a4_mask_lo_q[7:0]     <= a4_byte_next;
            4'd1:    bank_a_a4_mask_lo_q[15:8]    <= a4_byte_next;
            4'd2:    bank_a_a4_mask_lo_q[23:16]   <= a4_byte_next;
            4'd3:    bank_a_a4_mask_lo_q[31:24]   <= a4_byte_next;
            4'd4:    bank_a_a4_mask_lo_q[39:32]   <= a4_byte_next;
            4'd5:    bank_a_a4_mask_lo_q[47:40]   <= a4_byte_next;
            4'd6:    bank_a_a4_mask_lo_q[55:48]   <= a4_byte_next;
            4'd7:    bank_a_a4_mask_lo_q[63:56]   <= a4_byte_next;
            4'd8:    bank_a_a4_mask_lo_q[71:64]   <= a4_byte_next;
            4'd9:    bank_a_a4_mask_lo_q[79:72]   <= a4_byte_next;
            4'd10:   bank_a_a4_mask_lo_q[87:80]   <= a4_byte_next;
            4'd11:   bank_a_a4_mask_lo_q[95:88]   <= a4_byte_next;
            4'd12:   bank_a_a4_mask_lo_q[103:96]  <= a4_byte_next;
            4'd13:   bank_a_a4_mask_lo_q[111:104] <= a4_byte_next;
            4'd14:   bank_a_a4_mask_lo_q[119:112] <= a4_byte_next;
            default: bank_a_a4_mask_lo_q[127:120] <= a4_byte_next;
          endcase
        end else begin
          case (sc_sb_pipe_q[2][13:10])
            4'd0:    bank_a_a4_mask_hi_q[7:0]     <= a4_byte_next;
            4'd1:    bank_a_a4_mask_hi_q[15:8]    <= a4_byte_next;
            4'd2:    bank_a_a4_mask_hi_q[23:16]   <= a4_byte_next;
            4'd3:    bank_a_a4_mask_hi_q[31:24]   <= a4_byte_next;
            4'd4:    bank_a_a4_mask_hi_q[39:32]   <= a4_byte_next;
            4'd5:    bank_a_a4_mask_hi_q[47:40]   <= a4_byte_next;
            4'd6:    bank_a_a4_mask_hi_q[55:48]   <= a4_byte_next;
            4'd7:    bank_a_a4_mask_hi_q[63:56]   <= a4_byte_next;
            4'd8:    bank_a_a4_mask_hi_q[71:64]   <= a4_byte_next;
            4'd9:    bank_a_a4_mask_hi_q[79:72]   <= a4_byte_next;
            4'd10:   bank_a_a4_mask_hi_q[87:80]   <= a4_byte_next;
            4'd11:   bank_a_a4_mask_hi_q[95:88]   <= a4_byte_next;
            4'd12:   bank_a_a4_mask_hi_q[103:96]  <= a4_byte_next;
            4'd13:   bank_a_a4_mask_hi_q[111:104] <= a4_byte_next;
            4'd14:   bank_a_a4_mask_hi_q[119:112] <= a4_byte_next;
            default: bank_a_a4_mask_hi_q[127:120] <= a4_byte_next;
          endcase
        end
      end else begin
        if (!sc_sb_pipe_q[2][14]) begin
          case (sc_sb_pipe_q[2][13:10])
            4'd0:    bank_b_a4_mask_lo_q[7:0]     <= a4_byte_next;
            4'd1:    bank_b_a4_mask_lo_q[15:8]    <= a4_byte_next;
            4'd2:    bank_b_a4_mask_lo_q[23:16]   <= a4_byte_next;
            4'd3:    bank_b_a4_mask_lo_q[31:24]   <= a4_byte_next;
            4'd4:    bank_b_a4_mask_lo_q[39:32]   <= a4_byte_next;
            4'd5:    bank_b_a4_mask_lo_q[47:40]   <= a4_byte_next;
            4'd6:    bank_b_a4_mask_lo_q[55:48]   <= a4_byte_next;
            4'd7:    bank_b_a4_mask_lo_q[63:56]   <= a4_byte_next;
            4'd8:    bank_b_a4_mask_lo_q[71:64]   <= a4_byte_next;
            4'd9:    bank_b_a4_mask_lo_q[79:72]   <= a4_byte_next;
            4'd10:   bank_b_a4_mask_lo_q[87:80]   <= a4_byte_next;
            4'd11:   bank_b_a4_mask_lo_q[95:88]   <= a4_byte_next;
            4'd12:   bank_b_a4_mask_lo_q[103:96]  <= a4_byte_next;
            4'd13:   bank_b_a4_mask_lo_q[111:104] <= a4_byte_next;
            4'd14:   bank_b_a4_mask_lo_q[119:112] <= a4_byte_next;
            default: bank_b_a4_mask_lo_q[127:120] <= a4_byte_next;
          endcase
        end else begin
          case (sc_sb_pipe_q[2][13:10])
            4'd0:    bank_b_a4_mask_hi_q[7:0]     <= a4_byte_next;
            4'd1:    bank_b_a4_mask_hi_q[15:8]    <= a4_byte_next;
            4'd2:    bank_b_a4_mask_hi_q[23:16]   <= a4_byte_next;
            4'd3:    bank_b_a4_mask_hi_q[31:24]   <= a4_byte_next;
            4'd4:    bank_b_a4_mask_hi_q[39:32]   <= a4_byte_next;
            4'd5:    bank_b_a4_mask_hi_q[47:40]   <= a4_byte_next;
            4'd6:    bank_b_a4_mask_hi_q[55:48]   <= a4_byte_next;
            4'd7:    bank_b_a4_mask_hi_q[63:56]   <= a4_byte_next;
            4'd8:    bank_b_a4_mask_hi_q[71:64]   <= a4_byte_next;
            4'd9:    bank_b_a4_mask_hi_q[79:72]   <= a4_byte_next;
            4'd10:   bank_b_a4_mask_hi_q[87:80]   <= a4_byte_next;
            4'd11:   bank_b_a4_mask_hi_q[95:88]   <= a4_byte_next;
            4'd12:   bank_b_a4_mask_hi_q[103:96]  <= a4_byte_next;
            4'd13:   bank_b_a4_mask_hi_q[111:104] <= a4_byte_next;
            4'd14:   bank_b_a4_mask_hi_q[119:112] <= a4_byte_next;
            default: bank_b_a4_mask_hi_q[127:120] <= a4_byte_next;
          endcase
        end
      end
    end

    // 4-stage BF16 RCP ROM sideband pipe (1c reg + 3c RAMB18E2 ROM).
    rcp_sb_pipe_q[0] <= sc_sb_pipe_q[2][16:0];
    for (int st = 1; st < RCP_SB_DEPTH; st = st + 1) begin
      rcp_sb_pipe_q[st] <= rcp_sb_pipe_q[st - 1];
    end

    // 2-half y_dly_mem address + inv_sc alignment (1c rd_addr FF + 2c BRAM read).
    if (i_rcp_valid_q) begin
      y_rd_addr_q       <= rcp_sb_pipe_q[RCP_SB_DEPTH-1][6:0];
      y_odd_addr_q      <= rcp_sb_pipe_q[RCP_SB_DEPTH-1][6:0] + 7'd1;
      y_odd_inv_sc_q    <= i_rcp_fp32_q;
      y_odd_meta_q      <= rcp_sb_pipe_q[RCP_SB_DEPTH-1][16:7];
      ydly_sb_pipe_q[0] <= {1'b0, rcp_sb_pipe_q[RCP_SB_DEPTH-1][16:7]};
      ydly_inv_sa_q     <= i_rcp_fp32_q;
    end else if (y_odd_pend_q) begin
      y_rd_addr_q       <= y_odd_addr_q;
      ydly_sb_pipe_q[0] <= {1'b1, y_odd_meta_q};
      ydly_inv_sa_q     <= y_odd_inv_sc_q;
    end
    ydly_sb_pipe_q[1] <= ydly_sb_pipe_q[0];
    ydly_sb_pipe_q[2] <= ydly_sb_pipe_q[1];
    ydly_inv_sb_q     <= ydly_inv_sa_q;
    ydly_inv_sc_q     <= ydly_inv_sb_q;

    // Registered 8-lane qmul operands (direct BRAM OREG -> qmul FF, 0 hold mux).
    if (i_y_rd_valid_q) begin
      qmul_y_vec_q  <= i_y_rd_data_q;
      qmul_inv_sc_q <= ydly_inv_sc_q;
    end

    // 3-stage qmul sideband matching 1c qmul_*_q + 2c u_qmul_a..h.
    qmul_sb_pipe_q[0] <= ydly_sb_pipe_q[2];
    qmul_sb_pipe_q[1] <= qmul_sb_pipe_q[0];
    qmul_sb_pipe_q[2] <= qmul_sb_pipe_q[1];

    // 2-half 8-lane quantize packer & single q_buf_mem write registers (BF16 or u_q_rne_pipe).
    if (i_qrne_valid_q && (!i_qrne_meta_q[10])) begin
      q_lo_hold_q <= i_qrne_meta_q[8] ? {32'd0, i_qrne_i4_q} : i_qrne_i8_q;
    end
    if (i_s0_bf16_valid_q) begin
      q_wr_addr_q <= {i_s0_bf16_meta_q[8], i_s0_bf16_meta_q[7:0]};
      q_wr_data_q <= {1'b0, bf16_packed_word};
    end else if (i_qrne_valid_q && i_qrne_meta_q[10]) begin
      q_wr_addr_q <= {i_qrne_meta_q[9], i_qrne_meta_q[7:0]};
      q_wr_data_q <= i_qrne_meta_q[8] ?
          {1'b1, 64'd0, i_qrne_i4_q, q_lo_hold_q[31:0]} :
          {1'b0, i_qrne_i8_q, q_lo_hold_q};
    end

    // Emit BRAM read addresses & 3-stage sideband (1c rd_en_q + 2c BRAM read).
    if (emit_issue_sc) begin
      sc_rd_addr_q <= {emit_bank_q, emit_idx_q[4:0]};
    end
    if (emit_issue_q) begin
      q_rd_addr_q <= {emit_bank_q, emit_idx_q[7:0]};
    end
    emit_bram_sb_q[0] <= {
        (emit_act_fmt == airtllm_pkg::ACT_FMT_BF16),
        emit_issue_q && ((emit_act_fmt == airtllm_pkg::ACT_FMT_BF16) ?
            (emit_idx_q == emit_vbeats_m1) :
            (emit_idx_q[7:0] == emit_grps_m1))
    };
    emit_bram_sb_q[1] <= emit_bram_sb_q[0];
    emit_bram_sb_q[2] <= emit_bram_sb_q[1];

    // Registered AXIS output payload slice.
    if (emit_fifo_pop) begin
      act_out_data_q <= emit_fifo_rd_word[127:0];
      act_out_user_q <= emit_fifo_rd_word[131:128];
      act_out_last_q <= emit_fifo_rd_word[132];
    end
  end

  // Pure registered outputs.
  assign o_nq_busy_q           = nq_busy_q;
  assign o_nq_err_q            = nq_err_q;
  assign m_axis_act_out_tvalid = act_out_valid_q;
  assign m_axis_act_out_tdata  = act_out_data_q;
  assign m_axis_act_out_tuser  = act_out_user_q;
  assign m_axis_act_out_tlast  = act_out_last_q;

  assign o_row_wr_en_q         = row_wr_en_q;
  assign o_row_wr_addr_q       = row_wr_addr_q;
  assign o_row_wr_data_q       = row_wr_data_q;
  assign o_row_rd_en_q         = row_rd_en_q;
  assign o_row_rd_addr_q       = row_rd_addr_q;

  assign o_amax_soft_clr       = cfg_soft_clr;
  assign o_in_is_gather_q      = in_is_gather_q;
  assign o_amax_norm_valid     = norm_active;
  assign o_amax_norm_bf16      = norm_is_bf16;
  assign o_amax_norm_half_q    = norm_beat_q[0];
  assign o_amax_norm_meta_q    = norm_is_bf16 ?
      {(norm_last_q || i_norm_last), in_bank_q, 7'd0, norm_beat_q[7:0]} :
      {(norm_last_q || i_norm_last), in_bank_q, norm_beat_q[8:1], y_wr_ptr_q};
  assign o_amax_gath_valid     = gath_active;
  assign o_amax_gath_bf16      = gath_rd_is_bf16;
  assign o_amax_gath_half_q    = gath_sb_out_q[0];
  assign o_amax_gath_meta_q    = gath_rd_is_bf16 ?
      {gath_sb_out_q[10], gath_sb_out_q[9], 7'd0, gath_sb_out_q[7:0]} :
      {gath_sb_out_q[10], gath_sb_out_q[9], gath_sb_out_q[8:1], y_wr_ptr_q};

  assign o_y_rd_en_q           = y_rd_en_q;
  assign o_y_rd_addr_q         = y_rd_addr_q;
  assign o_sc_wr_en_q          = sc_wr_en_q;
  assign o_sc_wr_addr_q        = sc_wr_addr_q;
  assign o_sc_wr_data_q        = sc_wr_data_q;
  assign o_sc_rd_en_q          = sc_rd_en_q;
  assign o_sc_rd_addr_q        = sc_rd_addr_q;
  assign o_q_wr_en_q           = q_wr_en_q;
  assign o_q_wr_addr_q         = q_wr_addr_q;
  assign o_q_wr_data_q         = q_wr_data_q;
  assign o_q_rd_en_q           = q_rd_en_q;
  assign o_q_rd_addr_q         = q_rd_addr_q;

  assign o_sc_valid_q          = sc_valid_q;
  assign o_amax_fp32_q         = sc_amax_q;
  assign o_q_inv_fp32_q        = sc_qinv_q;
  assign o_rom_valid_q         = rom_valid_q;
  assign o_rom_addr_q          = rom_addr_q;
  assign o_rom_exp_q           = rom_exp_q;
  assign o_rom_zero_q          = rom_zero_q;
  assign o_rom_direct_q        = rom_direct_q;
  assign o_qmul_valid_q        = qmul_valid_q;
  assign o_qmul_y_vec_q        = qmul_y_vec_q;
  assign o_q_inv_sc_q          = qmul_inv_sc_q;
  assign o_qmul_meta_q         = qmul_sb_pipe_q[2];
endmodule
