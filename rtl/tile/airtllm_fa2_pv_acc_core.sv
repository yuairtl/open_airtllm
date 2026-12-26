// Behavioral F-Compact 16-DSP FA-2 PV accumulator core (64c/tile D=128 GQA=2 & D=64 GQA=4).
// RTL_STRUCTURE: behavioral
// RTL_CHILD_INSTANCE_SITES: 0
module airtllm_fa2_pv_acc_core (
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic               i_clk,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic               i_rst_n,
  // 1-cycle static pipe configuration broadcast from u_fa_macro_fsm
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic               i_pipe_cfg_valid,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic [95:0]        i_pipe_cfg_word,
  // 128b {alpha_fp32, p_bfp8} (+ inv_l beat on tile_last) stream from u_fa2_softmax
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic               s_axis_p_bfp8_tvalid,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic               s_axis_p_bfp8_tready,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic [127:0]       s_axis_p_bfp8_tdata,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic               s_axis_p_bfp8_tlast,
  // 160b (2 BFP9 V-dims/cyc) VT stream from u_fa2_kv_bfp
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic               s_axis_vt_bfp9_tvalid,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic               s_axis_vt_bfp9_tready,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic [159:0]       s_axis_vt_bfp9_tdata,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic [15:0]        s_axis_vt_bfp9_tuser,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic               s_axis_vt_bfp9_tlast,
  // Pass completion event to u_fa_macro_fsm ({valid, err, gqa_pass[1:0], kv_head[3:0]})
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [7:0]         o_pv_done_evt_q,
  // Registered constant tuser (TUSER_RES_FP32) for m_axis_fa_out
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [3:0]         o_fa_out_tuser_q,
  // Registered interface to u_o_ram (2x 128x64b SDP RAMB36E2, 2-cycle DOA_REG=1 read)
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic               o_o_wr_en_q,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [6:0]         o_o_wr_addr_q,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [63:0]        o_o_wr_b0_q,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [63:0]        o_o_wr_b1_q,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [6:0]         o_o_rd_addr_q,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic [63:0]        i_o_rd_b0_q,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic [63:0]        i_o_rd_b1_q,
  // Registered interface to u_pv_ops (16-DSP DA MAC quad + 4-lane FP32 bank)
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic               o_mac_valid_q,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [63:0]        o_mac_a_h0_q,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [63:0]        o_mac_a_h1_q,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [63:0]        o_mac_a_h2_q,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [63:0]        o_mac_a_h3_q,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [71:0]        o_mac_b0_q,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [71:0]        o_mac_b1_q,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic               i_mac_valid_q,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic signed [20:0] i_dot_h0_q,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic signed [20:0] i_dot_h1_q,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic signed [20:0] i_dot_h2_q,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic signed [20:0] i_dot_h3_q,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic               o_add_valid_q,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [31:0]        o_add_a0_q,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [31:0]        o_add_a1_q,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [31:0]        o_add_a2_q,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [31:0]        o_add_a3_q,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [31:0]        o_add_b0_q,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [31:0]        o_add_b1_q,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [31:0]        o_add_b2_q,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [31:0]        o_add_b3_q,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic [31:0]        i_add_sum0_q,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic [31:0]        i_add_sum1_q,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic [31:0]        i_add_sum2_q,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic [31:0]        i_add_sum3_q,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic               o_mul_valid_q,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [31:0]        o_mul_a0_q,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [31:0]        o_mul_a1_q,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [31:0]        o_mul_a2_q,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [31:0]        o_mul_a3_q,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [31:0]        o_mul_b0_q,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [31:0]        o_mul_b1_q,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [31:0]        o_mul_b2_q,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [31:0]        o_mul_b3_q,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic [31:0]        i_mul_prod0_q,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic [31:0]        i_mul_prod1_q,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic [31:0]        i_mul_prod2_q,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic [31:0]        i_mul_prod3_q,
  // Registered interface to single-write-port u_out_fifo (128b x 16 distributed LUTRAM)
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic               o_fifo_clear_q,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic               o_fifo_wr_en_q,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [127:0]       o_fifo_wr_data_q,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic               o_fifo_wr_last_q,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic               i_fifo_pop_q,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic               i_fifo_empty_q
);
  localparam bit [4:0] FIFO_CRED_INIT = 5'd15;

  typedef enum logic [1:0] {
    S_PV_RUN       = 2'd0,
    S_PV_WAIT_PIPE = 2'd1,
    S_PV_DRAIN     = 2'd2
  } pv_state_e;

  // Stage-2 local synchronous reset leaf (control FFs only).
  (* CLOCK_BUFFER_TYPE = "NONE", equivalent_register_removal = "no",
     shreg_extract = "no", keep = "true" *)
  logic local_rst_n_q;

  // 1-cycle software soft-reset capture (hard-reset only, 1 FF).
  logic       cfg_sw_soft_rst_q;

  // Static config shadow registers (reset-free, latched on i_pipe_cfg_valid before pass use).
  (* direct_reset = "no", extract_reset = "no" *)
  logic       cfg_head_dim_128_q;
  (* direct_reset = "no", extract_reset = "no" *)
  logic [2:0] cfg_active_heads_q;
  (* direct_reset = "no", extract_reset = "no" *)
  logic [3:0] cfg_kv_head_q;
  (* direct_reset = "no", extract_reset = "no" *)
  logic [1:0] cfg_gqa_pass_q;
  (* direct_reset = "no", extract_reset = "no" *)
  logic       cfg_emit_tlast_q;

  // Control registers (unified Stage-2 local reset + software soft reset).
  (* fsm_encoding = "one_hot" *)
  pv_state_e   pv_state_q;
  pv_state_e   pv_state_d;

  logic        rst_released_q;
  logic        p_wr_bank_q;
  logic        p_rd_bank_q;
  logic [1:0]  p_bank_full_q;
  logic        p_expect_inv_l_q;
  logic        inv_l_valid_q;
  logic        vt_hi_half_q;
  logic        tile_start_q;
  logic        ctx_wr_slot_q;
  (* shreg_extract = "no" *)
  logic [18:0] p_vld_q;
  logic        mac_vld_reg_q;
  logic        mul_vld_reg_q;
  logic        add_vld_reg_q;
  logic        o_wr_en_reg_q;
  logic [1:0]  dr_head_q;
  logic [4:0]  dr_quad_q;
  logic [1:0]  dr_sub_q;
  logic        dr_done_issue_q;
  (* shreg_extract = "no" *)
  logic [2:0]  dr_vld_q;
  (* shreg_extract = "no" *)
  logic [2:0]  dr_mul_vld_q;
  (* shreg_extract = "no" *)
  logic [2:0]  dr_mul_last_q;
  logic        fifo_wr_en_reg_q;
  logic        fifo_wr_last_reg_q;
  logic [4:0]  fifo_cred_q;
  logic [7:0]  pv_done_evt_reg_q;

  // Ping-pong P_bfp8 LUTRAMs (4x 2x64b, zero read muxes!) & scalar tile context (reset-free).
  (* direct_reset = "no", extract_reset = "no" *)
  logic        p_bank_first_q [0:1];
  (* direct_reset = "no", extract_reset = "no" *)
  logic        p_bank_last_q  [0:1];
  (* ram_style = "distributed" *)
  logic [63:0] p_u8_h0_ram    [0:1];
  (* ram_style = "distributed" *)
  logic [63:0] p_u8_h1_ram    [0:1];
  (* ram_style = "distributed" *)
  logic [63:0] p_u8_h2_ram    [0:1];
  (* ram_style = "distributed" *)
  logic [63:0] p_u8_h3_ram    [0:1];
  (* direct_reset = "no", extract_reset = "no" *)
  logic [7:0]  p_emax_b0_q    [0:3];
  (* direct_reset = "no", extract_reset = "no" *)
  logic [7:0]  p_emax_b1_q    [0:3];
  (* direct_reset = "no", extract_reset = "no" *)
  logic [31:0] alpha_b0_q     [0:3];
  (* direct_reset = "no", extract_reset = "no" *)
  logic [31:0] alpha_b1_q     [0:3];
  (* direct_reset = "no", extract_reset = "no" *)
  logic [31:0] inv_l_q        [0:3];

  (* direct_reset = "no", extract_reset = "no" *)
  logic [7:0]  ctx_pe_b0_q    [0:3];
  (* direct_reset = "no", extract_reset = "no" *)
  logic [7:0]  ctx_pe_b1_q    [0:3];
  (* direct_reset = "no", extract_reset = "no" *)
  logic [31:0] ctx_al_b0_q    [0:3];
  (* direct_reset = "no", extract_reset = "no" *)
  logic [31:0] ctx_al_b1_q    [0:3];

  // Held upper half of 160b VT beat for GQA=3..4 mode (reset-free).
  (* direct_reset = "no", extract_reset = "no" *)
  logic [71:0] vt_hold_s9_hi_q;
  (* direct_reset = "no", extract_reset = "no" *)
  logic [7:0]  vt_hold_em1_q;
  (* direct_reset = "no", extract_reset = "no" *)
  logic [5:0]  vt_hold_pair_q;
  (* direct_reset = "no", extract_reset = "no" *)
  logic        vt_hold_last_q;

  // Metadata pipeline aligned with da_mac_quad (7c) + cvt (2c) + add_p8 (8c) = stages 0..18.
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [6:0]  p_addr_s03_q   [0:3];
  (* direct_reset = "no", extract_reset = "no", srl_style = "srl_reg" *)
  logic [6:0]  p_addr_dly_q   [0:13];
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [6:0]  p_addr_s18_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic        p_gqa4_q       [0:18];
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic        p_first_q      [0:6];
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic        p_ctx_q        [0:7];
  (* direct_reset = "no", extract_reset = "no", srl_style = "srl_reg" *)
  logic [7:0]  p_ve0_dly_q    [0:6];
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [7:0]  p_ve0_s7_q;
  (* direct_reset = "no", extract_reset = "no", srl_style = "srl_reg" *)
  logic [7:0]  p_ve1_dly_q    [0:6];
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [7:0]  p_ve1_s7_q;

  // Stage CVT1 & CVT2 (signed 21b dot -> FP32 + ldexp, 2 cycles, 4 lanes).
  (* direct_reset = "no", extract_reset = "no" *)
  logic               cvt1_sgn_q  [0:3];
  (* direct_reset = "no", extract_reset = "no" *)
  logic               cvt1_zero_q [0:3];
  (* direct_reset = "no", extract_reset = "no" *)
  logic [19:0]        cvt1_mag_q  [0:3];
  (* direct_reset = "no", extract_reset = "no" *)
  logic [4:0]         cvt1_lz_q   [0:3];
  (* direct_reset = "no", extract_reset = "no" *)
  logic signed [10:0] cvt1_exp_q  [0:3];
  (* direct_reset = "no", extract_reset = "no" *)
  logic [31:0]        pv_fp32_q   [0:3];

  // Drain pipeline metadata and 3-scalar beat assembly registers (reset-free).
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [1:0]  dr_head_pipe_q [0:2];
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [1:0]  dr_sub_pipe_q  [0:2];
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic        dr_last_pipe_q [0:2];
  (* direct_reset = "no", extract_reset = "no" *)
  logic [31:0] dr_buf0_q;
  (* direct_reset = "no", extract_reset = "no" *)
  logic [31:0] dr_buf1_q;
  (* direct_reset = "no", extract_reset = "no" *)
  logic [31:0] dr_buf2_q;

  // Strictly registered outputs to u_o_ram, u_pv_ops, and u_out_fifo (0 wrapper glue).
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [6:0]   o_wr_addr_reg_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [63:0]  o_wr_b0_reg_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [63:0]  o_wr_b1_reg_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [6:0]   o_rd_addr_reg_q;

  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [63:0]  mac_a_h0_reg_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [63:0]  mac_a_h1_reg_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [63:0]  mac_a_h2_reg_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [63:0]  mac_a_h3_reg_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [71:0]  mac_b0_reg_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [71:0]  mac_b1_reg_q;

  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [31:0]  add_a_reg_q [0:3];
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [31:0]  add_b_reg_q [0:3];
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [31:0]  mul_a_reg_q [0:3];
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [31:0]  mul_b_reg_q [0:3];

  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [127:0] fifo_wr_data_reg_q;

  // Combinational intermediates.
  logic               has_hi_pair;
  logic [1:0]         last_head_idx;
  logic [4:0]         last_quad_idx;
  logic [1:0]         dr_last_sub;
  logic               p_fire;
  logic               p_head_wr_en;
  logic               p_u8_wr_h0;
  logic               p_u8_wr_h1;
  logic               p_u8_wr_h2;
  logic               p_u8_wr_h3;
  logic [1:0]         p_in_head;
  logic               vt_fire;
  logic               mac_launch_lo;
  logic               mac_launch_hi;
  logic               mac_launch_any;
  logic               vt_tile_end;
  logic               pipe_empty;
  logic               dr_is_first_sub;
  logic               dr_is_last_sub;
  logic               dr_is_last_quad;
  logic               dr_is_last_beat;
  logic               dr_issue_go;
  logic               dr_cred_dec;
  logic               dr_mul_fire;
  logic               dr_all_flushed;
  logic signed [20:0] dot_arr    [0:3];
  logic [7:0]         pe_s7      [0:3];
  logic [7:0]         ve_s7      [0:3];
  logic [31:0]        o_old_s6   [0:3];
  logic [31:0]        alpha_s6   [0:3];
  logic [63:0]        dr_pair64;
  logic [63:0]        dr_bank64;
  logic [31:0]        dr_elem32;
  logic               cvt1_sgn_d [0:3];
  logic [20:0]        cvt1_mag_d [0:3];
  logic [4:0]         cvt1_lz_d  [0:3];
  logic signed [10:0] cvt1_exp_d [0:3];

  /* verilator lint_off UNUSEDSIGNAL */
  logic [83:0] cfg_word_unused;
  logic [19:0] p_tdata_unused;
  logic        p_tlast_unused;
  logic [9:0]  vt_tuser_unused;
  logic        mac_valid_unused;
  /* verilator lint_on UNUSEDSIGNAL */

  assign cfg_word_unused  = {i_pipe_cfg_word[95:51], i_pipe_cfg_word[49:11]};
  assign p_tdata_unused   = s_axis_p_bfp8_tdata[95:76];
  assign p_tlast_unused   = s_axis_p_bfp8_tlast;
  assign vt_tuser_unused  = {s_axis_vt_bfp9_tuser[15:8], s_axis_vt_bfp9_tuser[1:0]};
  assign mac_valid_unused = i_mac_valid_q;

  // Stage-2 local synchronous reset leaf.
  // rtl-quality: allow sequential-block-without-reset -- Stage-2 synchronous reset register
  always_ff @(posedge i_clk) begin
    local_rst_n_q <= i_rst_n;
  end

  // 1-FF software soft-reset capture (hard-reset only; static cfg_* regs are reset-free).
  always_ff @(posedge i_clk) begin
    if (!local_rst_n_q) begin
      cfg_sw_soft_rst_q <= 1'b0;
    end else begin
      cfg_sw_soft_rst_q <= i_pipe_cfg_valid && i_pipe_cfg_word[50];
    end
  end

  // 21-bit leading-zero counter for exact signed int21 -> FP32 conversion (<= 3 LUT levels).
  function automatic logic [4:0] lzc21(input logic [20:0] mag);
    logic [4:0] lz;
    begin
      lz = 5'd20;
      for (int bit_i = 0; bit_i < 21; bit_i = bit_i + 1) begin
        if (mag[bit_i]) begin
          lz = 5'd20 - bit_i[4:0];
        end
      end
      lzc21 = lz;
    end
  endfunction

  // Stage-2 exact FP32 + ldexp pack from registered CVT1 fields (<= 3 LUT levels).
  function automatic logic [31:0] pack_cvt2_fp32(
    input logic               sgn,
    input logic               is_zero,
    input logic [19:0]        mag,
    input logic [4:0]         lz,
    input logic signed [10:0] new_exp
  );
    logic [19:0] norm;
    begin
      norm = mag << lz;
      if (is_zero) begin
        pack_cvt2_fp32 = airtllm_pkg::FP32_ZERO;
      end else if (new_exp < 11'sd1) begin
        pack_cvt2_fp32 = {sgn, 31'd0};
      end else if (new_exp >= 11'sd255) begin
        pack_cvt2_fp32 = {sgn, 8'hFF, 23'd0};
      end else begin
        pack_cvt2_fp32 = {sgn, new_exp[7:0], norm, 3'b000};
      end
    end
  endfunction

  assign has_hi_pair   = (cfg_active_heads_q >= 3'd3);
  assign last_quad_idx = cfg_head_dim_128_q ? 5'd31 : 5'd15;
  assign dr_last_sub   = has_hi_pair ? 2'd3 : 2'd1;

  always_comb begin
    case (cfg_active_heads_q)
      3'd1:    last_head_idx = 2'd0;
      3'd2:    last_head_idx = 2'd1;
      3'd3:    last_head_idx = 2'd2;
      default: last_head_idx = 2'd3;
    endcase
  end

  // s_axis_p_bfp8 receiver ready: accepts inv_l during WAIT_PIPE, blocks next pass until drain.
  assign s_axis_p_bfp8_tready = rst_released_q && (!cfg_sw_soft_rst_q) && (
      p_expect_inv_l_q ? (!inv_l_valid_q) :
      ((pv_state_q == S_PV_RUN) && (!inv_l_valid_q) && (!p_bank_full_q[p_wr_bank_q]))
  );
  assign p_fire       = s_axis_p_bfp8_tvalid && s_axis_p_bfp8_tready;
  assign p_in_head    = s_axis_p_bfp8_tdata[73:72];
  assign p_head_wr_en = p_fire && (!p_expect_inv_l_q);
  assign p_u8_wr_h0   = p_head_wr_en && (p_in_head == 2'd0);
  assign p_u8_wr_h1   = p_head_wr_en && (p_in_head == 2'd1);
  assign p_u8_wr_h2   = p_head_wr_en && (has_hi_pair ? (p_in_head == 2'd2) : (p_in_head == 2'd0));
  assign p_u8_wr_h3   = p_head_wr_en && (has_hi_pair ? (p_in_head == 2'd3) : (p_in_head == 2'd1));

  // s_axis_vt_bfp9 (160b) consumer & clean 16-DSP MAC launch handshakes (0 comb pragmas).
  assign s_axis_vt_bfp9_tready = rst_released_q && (!cfg_sw_soft_rst_q) &&
      (pv_state_q == S_PV_RUN) && (!vt_hi_half_q) && p_bank_full_q[p_rd_bank_q];
  assign vt_fire        = s_axis_vt_bfp9_tvalid && s_axis_vt_bfp9_tready;
  assign mac_launch_lo  = vt_fire;
  assign mac_launch_hi  = (pv_state_q == S_PV_RUN) && vt_hi_half_q;
  assign mac_launch_any = mac_launch_lo || mac_launch_hi;
  assign vt_tile_end    = has_hi_pair ? (mac_launch_hi && vt_hold_last_q) :
      (mac_launch_lo && s_axis_vt_bfp9_tlast);

  assign pipe_empty      = (p_vld_q == 19'd0) && (!o_wr_en_reg_q);
  assign dr_is_first_sub = (dr_sub_q == 2'd0);
  assign dr_is_last_sub  = (dr_sub_q == dr_last_sub);
  assign dr_is_last_quad = (dr_quad_q == last_quad_idx);
  assign dr_is_last_beat = (dr_head_q == last_head_idx) && dr_is_last_quad && dr_is_last_sub;
  assign dr_issue_go     = (pv_state_q == S_PV_DRAIN) && (!dr_done_issue_q) &&
      ((!dr_is_first_sub) || (fifo_cred_q >= 5'd1));
  assign dr_cred_dec     = dr_issue_go && dr_is_first_sub;
  assign dr_mul_fire     = (pv_state_q == S_PV_DRAIN) && dr_vld_q[2] &&
      (dr_sub_pipe_q[2] == dr_last_sub);
  assign dr_all_flushed  = (pv_state_q == S_PV_DRAIN) && dr_done_issue_q &&
      (dr_vld_q == 3'd0) && (dr_mul_vld_q == 3'd0) && (!fifo_wr_en_reg_q) &&
      (fifo_cred_q == FIFO_CRED_INIT) && i_fifo_empty_q;

  // Next-state logic for 3-state one-hot PV FSM.
  always_comb begin
    pv_state_d = pv_state_q;
    case (pv_state_q)
      S_PV_RUN: begin
        if (vt_tile_end && p_bank_last_q[p_rd_bank_q]) begin
          pv_state_d = S_PV_WAIT_PIPE;
        end
      end

      S_PV_WAIT_PIPE: begin
        if (pipe_empty && inv_l_valid_q) begin
          pv_state_d = S_PV_DRAIN;
        end
      end

      S_PV_DRAIN: begin
        if (dr_all_flushed) begin
          pv_state_d = S_PV_RUN;
        end
      end

      default: begin
        pv_state_d = S_PV_RUN;
      end
    endcase
  end

  // Map 4 DA-MAC dot outputs and exponents at Stage 7.
  assign dot_arr[0] = i_dot_h0_q;
  assign dot_arr[1] = i_dot_h1_q;
  assign dot_arr[2] = i_dot_h2_q;
  assign dot_arr[3] = i_dot_h3_q;

  assign ve_s7[0] = p_ve0_s7_q;
  assign ve_s7[1] = p_ve0_s7_q;
  assign ve_s7[2] = p_ve1_s7_q;
  assign ve_s7[3] = p_ve1_s7_q;

  always_comb begin
    logic [7:0] pe_h0;
    logic [7:0] pe_h1;
    logic [7:0] pe_h2;
    logic [7:0] pe_h3;
    pe_h0 = p_ctx_q[7] ? ctx_pe_b1_q[0] : ctx_pe_b0_q[0];
    pe_h1 = p_ctx_q[7] ? ctx_pe_b1_q[1] : ctx_pe_b0_q[1];
    pe_h2 = p_ctx_q[7] ? ctx_pe_b1_q[2] : ctx_pe_b0_q[2];
    pe_h3 = p_ctx_q[7] ? ctx_pe_b1_q[3] : ctx_pe_b0_q[3];

    if (p_gqa4_q[7]) begin
      pe_s7[0] = pe_h0;
      pe_s7[1] = pe_h1;
      pe_s7[2] = pe_h2;
      pe_s7[3] = pe_h3;
    end else begin
      pe_s7[0] = pe_h0;
      pe_s7[1] = pe_h1;
      pe_s7[2] = pe_h0;
      pe_s7[3] = pe_h1;
    end
  end

  // Map 2x64b O-RAM read outputs and tile alphas to 4 FP32 multiplier lanes at Stage 6.
  always_comb begin
    logic [31:0] al_h0;
    logic [31:0] al_h1;
    logic [31:0] al_h2;
    logic [31:0] al_h3;
    al_h0 = p_ctx_q[6] ? ctx_al_b1_q[0] : ctx_al_b0_q[0];
    al_h1 = p_ctx_q[6] ? ctx_al_b1_q[1] : ctx_al_b0_q[1];
    al_h2 = p_ctx_q[6] ? ctx_al_b1_q[2] : ctx_al_b0_q[2];
    al_h3 = p_ctx_q[6] ? ctx_al_b1_q[3] : ctx_al_b0_q[3];

    if (p_gqa4_q[6]) begin
      o_old_s6[0] = i_o_rd_b0_q[31:0];
      o_old_s6[1] = i_o_rd_b0_q[63:32];
      o_old_s6[2] = i_o_rd_b1_q[31:0];
      o_old_s6[3] = i_o_rd_b1_q[63:32];
      alpha_s6[0] = al_h0;
      alpha_s6[1] = al_h1;
      alpha_s6[2] = al_h2;
      alpha_s6[3] = al_h3;
    end else begin
      o_old_s6[0] = i_o_rd_b0_q[31:0];
      o_old_s6[1] = i_o_rd_b1_q[31:0];
      o_old_s6[2] = i_o_rd_b0_q[63:32];
      o_old_s6[3] = i_o_rd_b1_q[63:32];
      alpha_s6[0] = al_h0;
      alpha_s6[1] = al_h1;
      alpha_s6[2] = al_h0;
      alpha_s6[3] = al_h1;
    end
  end

  // Drain O-RAM bank and element selectors.
  assign dr_pair64 = dr_head_pipe_q[2][0] ? i_o_rd_b1_q : i_o_rd_b0_q;
  assign dr_bank64 = dr_head_pipe_q[2][1] ? i_o_rd_b1_q : i_o_rd_b0_q;
  assign dr_elem32 = dr_head_pipe_q[2][0] ? dr_bank64[63:32] : dr_bank64[31:0];

  // Combinational CVT1 prep (abs, 21-bit LZC, and shifted FP32 exponent across 4 lanes).
  always_comb begin
    for (int ln = 0; ln < 4; ln = ln + 1) begin
      cvt1_sgn_d[ln] = dot_arr[ln][20];
      cvt1_mag_d[ln] = cvt1_sgn_d[ln] ? (21'd0 - dot_arr[ln]) : dot_arr[ln];
      cvt1_lz_d[ln]  = lzc21(cvt1_mag_d[ln]);
      cvt1_exp_d[ln] = $signed({3'd0, pe_s7[ln]}) + $signed({3'd0, ve_s7[ln]}) -
          $signed({6'd0, cvt1_lz_d[ln]}) - 11'sd121;
    end
  end

  // Control registers on Stage-2 local_rst_n_q (plus synchronous sw_soft_rst).
  always_ff @(posedge i_clk) begin
    if (!local_rst_n_q) begin
      pv_state_q         <= S_PV_RUN;
      rst_released_q     <= 1'b0;
      p_wr_bank_q        <= 1'b0;
      p_rd_bank_q        <= 1'b0;
      p_bank_full_q      <= 2'b00;
      p_expect_inv_l_q   <= 1'b0;
      inv_l_valid_q      <= 1'b0;
      vt_hi_half_q       <= 1'b0;
      tile_start_q       <= 1'b1;
      ctx_wr_slot_q      <= 1'b0;
      p_vld_q            <= 19'd0;
      mac_vld_reg_q      <= 1'b0;
      mul_vld_reg_q      <= 1'b0;
      add_vld_reg_q      <= 1'b0;
      o_wr_en_reg_q      <= 1'b0;
      dr_head_q          <= 2'd0;
      dr_quad_q          <= 5'd0;
      dr_sub_q           <= 2'd0;
      dr_done_issue_q    <= 1'b0;
      dr_vld_q           <= 3'd0;
      dr_mul_vld_q       <= 3'd0;
      dr_mul_last_q      <= 3'd0;
      fifo_wr_en_reg_q   <= 1'b0;
      fifo_wr_last_reg_q <= 1'b0;
      fifo_cred_q        <= FIFO_CRED_INIT;
      pv_done_evt_reg_q  <= 8'd0;
    end else if (cfg_sw_soft_rst_q) begin
      pv_state_q         <= S_PV_RUN;
      rst_released_q     <= 1'b0;
      p_wr_bank_q        <= 1'b0;
      p_rd_bank_q        <= 1'b0;
      p_bank_full_q      <= 2'b00;
      p_expect_inv_l_q   <= 1'b0;
      inv_l_valid_q      <= 1'b0;
      vt_hi_half_q       <= 1'b0;
      tile_start_q       <= 1'b1;
      ctx_wr_slot_q      <= 1'b0;
      p_vld_q            <= 19'd0;
      mac_vld_reg_q      <= 1'b0;
      mul_vld_reg_q      <= 1'b0;
      add_vld_reg_q      <= 1'b0;
      o_wr_en_reg_q      <= 1'b0;
      dr_head_q          <= 2'd0;
      dr_quad_q          <= 5'd0;
      dr_sub_q           <= 2'd0;
      dr_done_issue_q    <= 1'b0;
      dr_vld_q           <= 3'd0;
      dr_mul_vld_q       <= 3'd0;
      dr_mul_last_q      <= 3'd0;
      fifo_wr_en_reg_q   <= 1'b0;
      fifo_wr_last_reg_q <= 1'b0;
      fifo_cred_q        <= FIFO_CRED_INIT;
      pv_done_evt_reg_q  <= 8'd0;
    end else begin
      rst_released_q    <= 1'b1;
      pv_state_q        <= pv_state_d;
      pv_done_evt_reg_q <= 8'd0;

      // P_bfp8 + inv_l receiver control.
      if (p_fire) begin
        if (p_expect_inv_l_q) begin
          inv_l_valid_q    <= 1'b1;
          p_expect_inv_l_q <= 1'b0;
        end else if (p_in_head == last_head_idx) begin
          p_bank_full_q[p_wr_bank_q] <= 1'b1;
          p_wr_bank_q                <= ~p_wr_bank_q;
          if (s_axis_p_bfp8_tdata[75]) begin
            p_expect_inv_l_q <= 1'b1;
          end
        end
      end

      // VT beat splitting & tile context release control.
      if (mac_launch_lo) begin
        tile_start_q <= 1'b0;
        if (has_hi_pair) begin
          vt_hi_half_q <= 1'b1;
        end
      end else if (mac_launch_hi) begin
        vt_hi_half_q <= 1'b0;
      end

      if (vt_tile_end) begin
        p_bank_full_q[p_rd_bank_q] <= 1'b0;
        p_rd_bank_q                <= ~p_rd_bank_q;
        ctx_wr_slot_q              <= ~ctx_wr_slot_q;
        tile_start_q               <= 1'b1;
      end

      // 19-stage MAC + CVT + add_p8 + O-acc valid pipeline.
      p_vld_q       <= {p_vld_q[17:0], mac_launch_any};
      mac_vld_reg_q <= mac_launch_any;
      add_vld_reg_q <= p_vld_q[9];
      o_wr_en_reg_q <= p_vld_q[18];

      // Multiplier valid shared exclusively between RUN (p_vld_q[6]) and DRAIN (dr_mul_fire).
      if (pv_state_q == S_PV_DRAIN) begin
        mul_vld_reg_q <= dr_mul_fire;
      end else begin
        mul_vld_reg_q <= p_vld_q[6];
      end

      // Drain read sequencing and output FIFO credit accounting.
      fifo_cred_q        <= fifo_cred_q + {4'd0, i_fifo_pop_q} - {4'd0, dr_cred_dec};
      dr_vld_q           <= {dr_vld_q[1:0], dr_issue_go};
      dr_mul_vld_q       <= {dr_mul_vld_q[1:0], dr_mul_fire};
      dr_mul_last_q      <= {dr_mul_last_q[1:0], dr_last_pipe_q[2]};
      fifo_wr_en_reg_q   <= dr_mul_vld_q[2];
      fifo_wr_last_reg_q <= dr_mul_last_q[2] && cfg_emit_tlast_q;

      if ((pv_state_q == S_PV_WAIT_PIPE) && pipe_empty && inv_l_valid_q) begin
        dr_head_q       <= 2'd0;
        dr_quad_q       <= 5'd0;
        dr_sub_q        <= 2'd0;
        dr_done_issue_q <= 1'b0;
      end else if (dr_issue_go) begin
        if (!dr_is_last_sub) begin
          dr_sub_q <= dr_sub_q + 2'd1;
        end else begin
          dr_sub_q <= 2'd0;
          if (dr_is_last_quad) begin
            dr_quad_q <= 5'd0;
            if (dr_head_q == last_head_idx) begin
              dr_done_issue_q <= 1'b1;
            end else begin
              dr_head_q <= dr_head_q + 2'd1;
            end
          end else begin
            dr_quad_q <= dr_quad_q + 5'd1;
          end
        end
      end

      if (dr_all_flushed) begin
        inv_l_valid_q     <= 1'b0;
        dr_done_issue_q   <= 1'b0;
        pv_done_evt_reg_q <= {1'b1, 1'b0, cfg_gqa_pass_q, cfg_kv_head_q};
      end
    end
  end

  // 4 isolated single-write-port 2x64b distributed P_u8 LUTRAMs (0 read muxes, 0 [Synth 8-4767]).
  // rtl-quality: allow sequential-block-without-reset -- canonical single-write distributed RAM
  always_ff @(posedge i_clk) begin
    if (p_u8_wr_h0) begin
      p_u8_h0_ram[p_wr_bank_q] <= s_axis_p_bfp8_tdata[63:0];
    end
  end

  // rtl-quality: allow sequential-block-without-reset -- canonical single-write distributed RAM
  always_ff @(posedge i_clk) begin
    if (p_u8_wr_h1) begin
      p_u8_h1_ram[p_wr_bank_q] <= s_axis_p_bfp8_tdata[63:0];
    end
  end

  // rtl-quality: allow sequential-block-without-reset -- canonical single-write distributed RAM
  always_ff @(posedge i_clk) begin
    if (p_u8_wr_h2) begin
      p_u8_h2_ram[p_wr_bank_q] <= s_axis_p_bfp8_tdata[63:0];
    end
  end

  // rtl-quality: allow sequential-block-without-reset -- canonical single-write distributed RAM
  always_ff @(posedge i_clk) begin
    if (p_u8_wr_h3) begin
      p_u8_h3_ram[p_wr_bank_q] <= s_axis_p_bfp8_tdata[63:0];
    end
  end

  // Reset-free datapath: static cfg, alpha/emax, free-running M0 MAC inputs, CVT1/2, O-RAM, Drain.
  // rtl-quality: allow sequential-block-without-reset -- reset-free PV datapath registers
  always_ff @(posedge i_clk) begin
    // Latch static pass config on i_pipe_cfg_valid (never resets running state on mid-pass pulse).
    if (i_pipe_cfg_valid) begin
      cfg_head_dim_128_q <= i_pipe_cfg_word[0];
      cfg_active_heads_q <= (i_pipe_cfg_word[3:1] == 3'd0) ? 3'd1 : i_pipe_cfg_word[3:1];
      cfg_kv_head_q      <= i_pipe_cfg_word[7:4];
      cfg_gqa_pass_q     <= i_pipe_cfg_word[9:8];
      cfg_emit_tlast_q   <= i_pipe_cfg_word[10];
    end

    // Capture incoming P_emax + alpha or inv_l beat.
    if (p_fire) begin
      if (p_expect_inv_l_q) begin
        inv_l_q[0] <= s_axis_p_bfp8_tdata[31:0];
        inv_l_q[1] <= s_axis_p_bfp8_tdata[63:32];
        inv_l_q[2] <= s_axis_p_bfp8_tdata[95:64];
        inv_l_q[3] <= s_axis_p_bfp8_tdata[127:96];
      end else begin
        if (!p_wr_bank_q) begin
          p_emax_b0_q[p_in_head] <= s_axis_p_bfp8_tdata[71:64];
          alpha_b0_q[p_in_head]  <= s_axis_p_bfp8_tdata[127:96];
        end else begin
          p_emax_b1_q[p_in_head] <= s_axis_p_bfp8_tdata[71:64];
          alpha_b1_q[p_in_head]  <= s_axis_p_bfp8_tdata[127:96];
        end
        if (p_in_head == last_head_idx) begin
          p_bank_first_q[p_wr_bank_q] <= s_axis_p_bfp8_tdata[74];
          p_bank_last_q[p_wr_bank_q]  <= s_axis_p_bfp8_tdata[75];
        end
      end
    end

    // Snapshot tile alpha & p_emax into 2-slot pipeline context on beat 0 of each tile.
    if (mac_launch_lo && tile_start_q) begin
      for (int h = 0; h < 4; h = h + 1) begin
        if (!ctx_wr_slot_q) begin
          ctx_pe_b0_q[h] <= p_rd_bank_q ? p_emax_b1_q[h] : p_emax_b0_q[h];
          ctx_al_b0_q[h] <= p_rd_bank_q ? alpha_b1_q[h] : alpha_b0_q[h];
        end else begin
          ctx_pe_b1_q[h] <= p_rd_bank_q ? p_emax_b1_q[h] : p_emax_b0_q[h];
          ctx_al_b1_q[h] <= p_rd_bank_q ? alpha_b1_q[h] : alpha_b0_q[h];
        end
      end
    end

    // Stage M0: free-running CE=1 LUTRAM->FF MAC operands & VE shift chains (zero CE fanout!).
    mac_a_h0_reg_q <= p_u8_h0_ram[p_rd_bank_q];
    mac_a_h1_reg_q <= p_u8_h1_ram[p_rd_bank_q];
    mac_a_h2_reg_q <= p_u8_h2_ram[p_rd_bank_q];
    mac_a_h3_reg_q <= p_u8_h3_ram[p_rd_bank_q];
    if (vt_hi_half_q) begin
      mac_b0_reg_q   <= vt_hold_s9_hi_q;
      mac_b1_reg_q   <= vt_hold_s9_hi_q;
      p_ve0_dly_q[0] <= vt_hold_em1_q;
      p_ve1_dly_q[0] <= vt_hold_em1_q;
    end else begin
      mac_b0_reg_q   <= s_axis_vt_bfp9_tdata[79:8];
      mac_b1_reg_q   <= has_hi_pair ? s_axis_vt_bfp9_tdata[79:8] : s_axis_vt_bfp9_tdata[159:88];
      p_ve0_dly_q[0] <= s_axis_vt_bfp9_tdata[7:0];
      p_ve1_dly_q[0] <= has_hi_pair ? s_axis_vt_bfp9_tdata[7:0] : s_axis_vt_bfp9_tdata[87:80];
    end

    // VT upper-half hold + 10-bit pipeline sideband launch.
    if (mac_launch_lo && has_hi_pair) begin
      vt_hold_s9_hi_q <= s_axis_vt_bfp9_tdata[159:88];
      vt_hold_em1_q   <= s_axis_vt_bfp9_tdata[87:80];
      vt_hold_pair_q  <= s_axis_vt_bfp9_tuser[7:2];
      vt_hold_last_q  <= s_axis_vt_bfp9_tlast;
    end
    if (mac_launch_any) begin
      if (mac_launch_lo) begin
        p_addr_s03_q[0] <= has_hi_pair ? {s_axis_vt_bfp9_tuser[7:2], 1'b0}
                                       : {1'b0, s_axis_vt_bfp9_tuser[7:2]};
        p_gqa4_q[0]     <= has_hi_pair;
      end else begin
        p_addr_s03_q[0] <= {vt_hold_pair_q, 1'b1};
        p_gqa4_q[0]     <= 1'b1;
      end
      p_first_q[0] <= p_bank_first_q[p_rd_bank_q];
      p_ctx_q[0]   <= ctx_wr_slot_q;
    end

    // Advance pipeline metadata (selective srl_reg on fixed-length addr & ve delay chains).
    for (int stg = 1; stg < 4; stg = stg + 1) begin
      p_addr_s03_q[stg] <= p_addr_s03_q[stg - 1];
    end
    p_addr_dly_q[0] <= p_addr_s03_q[3];
    for (int stg = 1; stg < 14; stg = stg + 1) begin
      p_addr_dly_q[stg] <= p_addr_dly_q[stg - 1];
    end
    p_addr_s18_q <= p_addr_dly_q[13];

    for (int stg = 1; stg < 19; stg = stg + 1) begin
      p_gqa4_q[stg] <= p_gqa4_q[stg - 1];
    end
    for (int stg = 1; stg < 7; stg = stg + 1) begin
      p_first_q[stg]   <= p_first_q[stg - 1];
      p_ve0_dly_q[stg] <= p_ve0_dly_q[stg - 1];
      p_ve1_dly_q[stg] <= p_ve1_dly_q[stg - 1];
    end
    p_ve0_s7_q <= p_ve0_dly_q[6];
    p_ve1_s7_q <= p_ve1_dly_q[6];

    for (int stg = 1; stg < 8; stg = stg + 1) begin
      p_ctx_q[stg] <= p_ctx_q[stg - 1];
    end

    // O-RAM read address: Stage 3 during RUN/WAIT_PIPE, or drain counter during DRAIN.
    if (pv_state_q == S_PV_DRAIN) begin
      o_rd_addr_reg_q <= has_hi_pair ? {dr_quad_q, dr_sub_q} : {1'b0, dr_quad_q, dr_sub_q[0]};
    end else begin
      o_rd_addr_reg_q <= p_addr_s03_q[3];
    end

    // Drain metadata delay chain (matches 2-cycle DOA_REG=1 O-RAM read).
    dr_head_pipe_q[0] <= dr_head_q;
    dr_sub_pipe_q[0]  <= dr_sub_q;
    dr_last_pipe_q[0] <= dr_is_last_beat;
    dr_head_pipe_q[1] <= dr_head_pipe_q[0];
    dr_sub_pipe_q[1]  <= dr_sub_pipe_q[0];
    dr_last_pipe_q[1] <= dr_last_pipe_q[0];
    dr_head_pipe_q[2] <= dr_head_pipe_q[1];
    dr_sub_pipe_q[2]  <= dr_sub_pipe_q[1];
    dr_last_pipe_q[2] <= dr_last_pipe_q[1];

    // Stage 6 (RUN) or Stage D3 (DRAIN): register 4-lane multiplier operands.
    if (pv_state_q == S_PV_DRAIN) begin
      if (dr_vld_q[2]) begin
        if (has_hi_pair) begin
          case (dr_sub_pipe_q[2])
            2'd0: begin
              dr_buf0_q <= dr_elem32;
            end
            2'd1: begin
              dr_buf1_q <= dr_elem32;
            end
            2'd2: begin
              dr_buf2_q <= dr_elem32;
            end
            default: begin
              mul_a_reg_q[0] <= dr_buf0_q;
              mul_a_reg_q[1] <= dr_buf1_q;
              mul_a_reg_q[2] <= dr_buf2_q;
              mul_a_reg_q[3] <= dr_elem32;
              mul_b_reg_q[0] <= inv_l_q[dr_head_pipe_q[2]];
              mul_b_reg_q[1] <= inv_l_q[dr_head_pipe_q[2]];
              mul_b_reg_q[2] <= inv_l_q[dr_head_pipe_q[2]];
              mul_b_reg_q[3] <= inv_l_q[dr_head_pipe_q[2]];
            end
          endcase
        end else begin
          if (dr_sub_pipe_q[2] == 2'd0) begin
            dr_buf0_q <= dr_pair64[31:0];
            dr_buf1_q <= dr_pair64[63:32];
          end else begin
            mul_a_reg_q[0] <= dr_buf0_q;
            mul_a_reg_q[1] <= dr_buf1_q;
            mul_a_reg_q[2] <= dr_pair64[31:0];
            mul_a_reg_q[3] <= dr_pair64[63:32];
            mul_b_reg_q[0] <= inv_l_q[dr_head_pipe_q[2]];
            mul_b_reg_q[1] <= inv_l_q[dr_head_pipe_q[2]];
            mul_b_reg_q[2] <= inv_l_q[dr_head_pipe_q[2]];
            mul_b_reg_q[3] <= inv_l_q[dr_head_pipe_q[2]];
          end
        end
      end
    end else begin
      for (int ln = 0; ln < 4; ln = ln + 1) begin
        mul_a_reg_q[ln] <= p_first_q[6] ? airtllm_pkg::FP32_ZERO : o_old_s6[ln];
        mul_b_reg_q[ln] <= alpha_s6[ln];
      end
    end

    // Stage 7 -> Stage 8 (CVT1): register abs, LZC, and shifted FP32 exponent across 4 lanes.
    for (int ln = 0; ln < 4; ln = ln + 1) begin
      cvt1_sgn_q[ln]  <= cvt1_sgn_d[ln];
      cvt1_zero_q[ln] <= (cvt1_mag_d[ln] == 21'd0);
      cvt1_mag_q[ln]  <= cvt1_mag_d[ln][19:0];
      cvt1_lz_q[ln]   <= cvt1_lz_d[ln];
      cvt1_exp_q[ln]  <= cvt1_exp_d[ln];
    end

    // Stage 8 -> Stage 9 (CVT2): barrel-normalize and clamp exact FP32 + ldexp.
    for (int ln = 0; ln < 4; ln = ln + 1) begin
      pv_fp32_q[ln] <= pack_cvt2_fp32(
          cvt1_sgn_q[ln], cvt1_zero_q[ln], cvt1_mag_q[ln], cvt1_lz_q[ln], cvt1_exp_q[ln]);
    end

    // Stage 9 -> Stage 10: launch 4-lane FP32 add (o_scaled + pv_fp32).
    add_a_reg_q[0] <= i_mul_prod0_q;
    add_a_reg_q[1] <= i_mul_prod1_q;
    add_a_reg_q[2] <= i_mul_prod2_q;
    add_a_reg_q[3] <= i_mul_prod3_q;
    for (int ln = 0; ln < 4; ln = ln + 1) begin
      add_b_reg_q[ln] <= pv_fp32_q[ln];
    end

    // Stage 18 -> Stage 19: register 2x64b O-RAM writeback (post add_p8).
    o_wr_addr_reg_q <= p_addr_s18_q;
    if (p_gqa4_q[18]) begin
      o_wr_b0_reg_q <= {i_add_sum1_q, i_add_sum0_q};
      o_wr_b1_reg_q <= {i_add_sum3_q, i_add_sum2_q};
    end else begin
      o_wr_b0_reg_q <= {i_add_sum2_q, i_add_sum0_q};
      o_wr_b1_reg_q <= {i_add_sum3_q, i_add_sum1_q};
    end

    // Stage D6 -> D7: register 128b o_final = o_acc * inv_l into single-write u_out_fifo.
    if (dr_mul_vld_q[2]) begin
      fifo_wr_data_reg_q <= {i_mul_prod3_q, i_mul_prod2_q, i_mul_prod1_q, i_mul_prod0_q};
    end
  end

  assign o_pv_done_evt_q  = pv_done_evt_reg_q;
  assign o_fa_out_tuser_q = airtllm_pkg::TUSER_RES_FP32;
  assign o_o_wr_en_q      = o_wr_en_reg_q;
  assign o_o_wr_addr_q    = o_wr_addr_reg_q;
  assign o_o_wr_b0_q      = o_wr_b0_reg_q;
  assign o_o_wr_b1_q      = o_wr_b1_reg_q;
  assign o_o_rd_addr_q    = o_rd_addr_reg_q;
  assign o_mac_valid_q    = mac_vld_reg_q;
  assign o_mac_a_h0_q     = mac_a_h0_reg_q;
  assign o_mac_a_h1_q     = mac_a_h1_reg_q;
  assign o_mac_a_h2_q     = mac_a_h2_reg_q;
  assign o_mac_a_h3_q     = mac_a_h3_reg_q;
  assign o_mac_b0_q       = mac_b0_reg_q;
  assign o_mac_b1_q       = mac_b1_reg_q;
  assign o_add_valid_q    = add_vld_reg_q;
  assign o_add_a0_q       = add_a_reg_q[0];
  assign o_add_a1_q       = add_a_reg_q[1];
  assign o_add_a2_q       = add_a_reg_q[2];
  assign o_add_a3_q       = add_a_reg_q[3];
  assign o_add_b0_q       = add_b_reg_q[0];
  assign o_add_b1_q       = add_b_reg_q[1];
  assign o_add_b2_q       = add_b_reg_q[2];
  assign o_add_b3_q       = add_b_reg_q[3];
  assign o_mul_valid_q    = mul_vld_reg_q;
  assign o_mul_a0_q       = mul_a_reg_q[0];
  assign o_mul_a1_q       = mul_a_reg_q[1];
  assign o_mul_a2_q       = mul_a_reg_q[2];
  assign o_mul_a3_q       = mul_a_reg_q[3];
  assign o_mul_b0_q       = mul_b_reg_q[0];
  assign o_mul_b1_q       = mul_b_reg_q[1];
  assign o_mul_b2_q       = mul_b_reg_q[2];
  assign o_mul_b3_q       = mul_b_reg_q[3];
  assign o_fifo_clear_q   = cfg_sw_soft_rst_q;
  assign o_fifo_wr_en_q   = fifo_wr_en_reg_q;
  assign o_fifo_wr_data_q = fifo_wr_data_reg_q;
  assign o_fifo_wr_last_q = fifo_wr_last_reg_q;
endmodule
