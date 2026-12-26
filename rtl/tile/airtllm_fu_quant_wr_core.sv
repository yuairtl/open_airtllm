// 5-state one_hot 1-elem/cyc ping-pong PURE_A8 quantizer behavioral core.
// RTL_STRUCTURE: behavioral
// RTL_CHILD_INSTANCE_SITES: 0
module airtllm_fu_quant_wr_core (
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic         i_clk,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic         i_rst_n,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         i_sw_soft_rst,
  // Row quantization control from u_fu_ctrl (SwiGLU/ShortConv scratch rows 42..47)
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         i_qwr_start,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic [7:0]   i_qwr_row_idx,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic [15:0]  i_qwr_dim_k,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic [7:0]   i_qwr_k_grp_base,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic [15:0]  i_qwr_total_dim_k,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         o_qwr_done,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         o_qwr_err,
  // FA-2 local attn_o multi-row PURE_A8 quantization control from u_tile_cmd_fsm (rows 0..41)
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         i_fa_qwr_start,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic [7:0]   i_fa_qwr_row_base,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic [7:0]   i_fa_qwr_rows,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic [15:0]  i_fa_qwr_dim_k,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         o_fa_qwr_done,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         o_fa_qwr_err,
  // 1-elem/cyc FP32 input stream from u_fu_math_stage
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         s_axis_fp32_tvalid,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         s_axis_fp32_tready,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic [31:0]  s_axis_fp32_tdata,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         s_axis_fp32_tlast,
  // 4xFP32/beat 128b attention output stream from u_fa2_pipe (via u_tile_mem_mux)
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         s_axis_fa_tvalid,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         s_axis_fa_tready,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic [127:0] s_axis_fa_tdata,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic [3:0]   s_axis_fa_tuser,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         s_axis_fa_tlast,
  // Quantized PURE_A8 132b scratch row write stream to u_act_ram
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         m_axis_scratch_wr_tvalid,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         m_axis_scratch_wr_tready,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [127:0] m_axis_scratch_wr_tdata,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [3:0]   m_axis_scratch_wr_tuser,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         m_axis_scratch_wr_tlast,
  // External Wave 1 FP32 multipliers (wired to u_mul_scale & u_mul_quant in wrapper)
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         o_mul_scl_valid,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [31:0]  o_mul_scl_a,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         i_mul_scl_valid,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic [31:0]  i_mul_scl_prod,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         o_mul_q_valid,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [31:0]  o_mul_q_a,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [31:0]  o_mul_q_b,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         i_mul_q_valid,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic [31:0]  i_mul_q_prod
);
  localparam int unsigned ELEM_RAM_DEPTH = 32;
  localparam bit [5:0]    RING_HIGH_MARK = 6'd28;
  localparam bit [3:0]    GRP_ELEM_LAST  = 4'd15;
  localparam bit [2:0]    KBLK_GRP_LAST  = 3'd7;
  localparam bit [7:0]    FP32_EXP_ZERO  = 8'h00;
  localparam bit [7:0]    FP32_EXP_HALF  = 8'd126;
  localparam bit [7:0]    FP32_EXP_BIAS  = 8'd127;
  localparam bit [7:0]    FP32_EXP_SAT   = 8'd134;
  localparam bit [7:0]    FP32_EXP_RCPHI = 8'd253;
  localparam bit [7:0]    FP32_EXP_INF   = 8'hFF;
  localparam bit [7:0]    I8_MAG_MAX     = 8'd127;
  localparam bit [15:0]   BF16_QNAN      = 16'h7FC0;
  localparam bit [15:0]   BF16_POS_INF   = 16'h7F80;

  // 256-entry 0-ULP exact RCP({exp_norm, frac[6:0], 16'h0}) LUT matching u_fp32_pipe rsqrt_nr2^2.
  localparam bit [31:0] BF16_RCP_LUT [0:255] = '{
    32'h3F800000, 32'h3F7E03F9, 32'h3F7C0FC0, 32'h3F7A232D,
    32'h3F783E0F, 32'h3F76603E, 32'h3F74898B, 32'h3F72B9D7,
    32'h3F70F0F0, 32'h3F6F2EB7, 32'h3F6D7304, 32'h3F6BBDB3,
    32'h3F6A0E9F, 32'h3F6865AD, 32'h3F66C2B3, 32'h3F652598,
    32'h3F638E39, 32'h3F61FC77, 32'h3F607037, 32'h3F5EE95D,
    32'h3F5D67C9, 32'h3F5BEB61, 32'h3F5A740F, 32'h3F5901B1,
    32'h3F579435, 32'h3F562B80, 32'h3F54C77D, 32'h3F53680C,
    32'h3F520D22, 32'h3F50B69F, 32'h3F4F6474, 32'h3F4E168B,
    32'h3F4CCCCE, 32'h3F4B8728, 32'h3F4A4586, 32'h3F4907DB,
    32'h3F47CE0D, 32'h3F46980D, 32'h3F4565C9, 32'h3F443730,
    32'h3F430C31, 32'h3F41E4BC, 32'h3F40C0C0, 32'h3F3FA030,
    32'h3F3E82FC, 32'h3F3D6911, 32'h3F3C5264, 32'h3F3B3EE6,
    32'h3F3A2E8C, 32'h3F392143, 32'h3F381702, 32'h3F370FBC,
    32'h3F360B5F, 32'h3F3509E6, 32'h3F340B43, 32'h3F330F63,
    32'h3F321642, 32'h3F311FD4, 32'h3F302C09, 32'h3F2F3ADE,
    32'h3F2E4C40, 32'h3F2D602B, 32'h3F2C7691, 32'h3F2B8F6A,
    32'h3F2AAAAB, 32'h3F29C84A, 32'h3F28E840, 32'h3F280A81,
    32'h3F272F05, 32'h3F2655C4, 32'h3F257EB5, 32'h3F24A9CE,
    32'h3F23D70B, 32'h3F23065D, 32'h3F2237C3, 32'h3F216B31,
    32'h3F20A0A0, 32'h3F1FD80A, 32'h3F1F1166, 32'h3F1E4CAD,
    32'h3F1D89D7, 32'h3F1CC8E1, 32'h3F1C09BF, 32'h3F1B4C70,
    32'h3F1A90E8, 32'h3F19D722, 32'h3F191F1B, 32'h3F1868C8,
    32'h3F17B428, 32'h3F17012E, 32'h3F164FDB, 32'h3F15A025,
    32'h3F14F209, 32'h3F144581, 32'h3F139A86, 32'h3F12F113,
    32'h3F124924, 32'h3F11A2B4, 32'h3F10FDBC, 32'h3F105A38,
    32'h3F0FB824, 32'h3F0F177A, 32'h3F0E7834, 32'h3F0DDA51,
    32'h3F0D3DCC, 32'h3F0CA29B, 32'h3F0C08C0, 32'h3F0B7034,
    32'h3F0AD8F4, 32'h3F0A42F9, 32'h3F09AE42, 32'h3F091AC7,
    32'h3F088888, 32'h3F07F781, 32'h3F0767AD, 32'h3F06D904,
    32'h3F064B8A, 32'h3F05BF38, 32'h3F053408, 32'h3F04A9FA,
    32'h3F042107, 32'h3F039930, 32'h3F03126F, 32'h3F028CC0,
    32'h3F020821, 32'h3F01848E, 32'h3F010203, 32'h3F008081,
    32'h3F000001, 32'h3EFE03F8, 32'h3EFC0FC2, 32'h3EFA232C,
    32'h3EF83E0D, 32'h3EF6603E, 32'h3EF4898E, 32'h3EF2B9D7,
    32'h3EF0F0F0, 32'h3EEF2EB6, 32'h3EED7304, 32'h3EEBBDB2,
    32'h3EEA0EA0, 32'h3EE865AD, 32'h3EE6C2B6, 32'h3EE52597,
    32'h3EE38E3A, 32'h3EE1FC76, 32'h3EE07035, 32'h3EDEE95D,
    32'h3EDD67CB, 32'h3EDBEB60, 32'h3EDA740F, 32'h3ED901B0,
    32'h3ED79435, 32'h3ED62B80, 32'h3ED4C77C, 32'h3ED3680C,
    32'h3ED20D20, 32'h3ED0B6A0, 32'h3ECF6474, 32'h3ECE168A,
    32'h3ECCCCCD, 32'h3ECB8728, 32'h3ECA4586, 32'h3EC907DB,
    32'h3EC7CE0D, 32'h3EC6980D, 32'h3EC565C8, 32'h3EC43730,
    32'h3EC30C2F, 32'h3EC1E4BA, 32'h3EC0C0C1, 32'h3EBFA02F,
    32'h3EBE82FA, 32'h3EBD6911, 32'h3EBC5265, 32'h3EBB3EE6,
    32'h3EBA2E8C, 32'h3EB92143, 32'h3EB81703, 32'h3EB70FBB,
    32'h3EB60B5F, 32'h3EB509E6, 32'h3EB40B41, 32'h3EB30F63,
    32'h3EB21645, 32'h3EB11FD2, 32'h3EB02C0D, 32'h3EAF3ADD,
    32'h3EAE4C42, 32'h3EAD602B, 32'h3EAC7693, 32'h3EAB8F6A,
    32'h3EAAAAAA, 32'h3EA9C849, 32'h3EA8E83F, 32'h3EA80A80,
    32'h3EA72F06, 32'h3EA655C4, 32'h3EA57EB6, 32'h3EA4A9CE,
    32'h3EA3D70B, 32'h3EA3065D, 32'h3EA237C2, 32'h3EA16B32,
    32'h3EA0A0A2, 32'h3E9FD80B, 32'h3E9F1165, 32'h3E9E4CAD,
    32'h3E9D89D9, 32'h3E9CC8E1, 32'h3E9C09C0, 32'h3E9B4C6F,
    32'h3E9A90E9, 32'h3E99D722, 32'h3E991F1A, 32'h3E9868C8,
    32'h3E97B427, 32'h3E97012E, 32'h3E964FD9, 32'h3E95A024,
    32'h3E94F208, 32'h3E944580, 32'h3E939A86, 32'h3E92F114,
    32'h3E924924, 32'h3E91A2B3, 32'h3E90FDBB, 32'h3E905A37,
    32'h3E8FB826, 32'h3E8F177A, 32'h3E8E7836, 32'h3E8DDA52,
    32'h3E8D3DCC, 32'h3E8CA29B, 32'h3E8C08C2, 32'h3E8B7034,
    32'h3E8AD8F3, 32'h3E8A42F8, 32'h3E89AE40, 32'h3E891AC7,
    32'h3E888888, 32'h3E87F781, 32'h3E8767AD, 32'h3E86D905,
    32'h3E864B89, 32'h3E85BF37, 32'h3E853409, 32'h3E84A9F9,
    32'h3E84210A, 32'h3E839931, 32'h3E831270, 32'h3E828CC0,
    32'h3E820820, 32'h3E81848D, 32'h3E810204, 32'h3E808080
  };

  typedef enum logic [4:0] {
    S_IDLE       = 5'b00001,
    S_PRIME_AMAX = 5'b00010,
    S_QUANT_II1  = 5'b00100,
    S_WAIT_LAST  = 5'b01000,
    S_ERR        = 5'b10000
  } fu_quant_state_e;

  // Stage-2 local synchronous reset leaf for control registers only.
  (* CLOCK_BUFFER_TYPE = "NONE", equivalent_register_removal = "no", shreg_extract = "no",
     keep = "true" *)
  logic local_rst_n_q;

  (* fsm_encoding = "one_hot" *)
  fu_quant_state_e state_q;
  fu_quant_state_e state_d;

  // Control registers (Stage-2 local reset + synchronous software soft reset).
  logic        rst_released_q;
  logic [5:0]  wr_ptr_q;
  logic [5:0]  rd_ptr_q;
  logic [3:0]  rx_elem_cnt_q;
  logic [11:0] rx_grp_cnt_q;
  logic [11:0] scl_grp_cnt_q;
  logic [11:0] out_a8_grp_cnt_q;
  logic        rx_all_done_q;
  logic        in_s0_valid_q;
  logic        scl_s2_valid_q;
  logic        scl_s3_valid_q;
  logic        scl_s4_valid_q;
  logic        scl_emit_d1_q;
  logic [1:0]  grp_q_cnt_q;
  logic        grp_q_wr_q;
  logic        grp_q_rd_q;
  logic        q_s1_valid_q;
  logic        q_s2_valid_q;
  logic [3:0]  a8_elem_cnt_q;
  logic        meta_pend_q;
  logic        scl_pend_q;
  logic        a8_pend_q;
  logic        out_valid_q;
  logic        qwr_done_q;
  logic        qwr_err_q;
  logic        fa_mode_q;
  logic [7:0]  fa_rows_rem_q;
  logic [2:0]  fa_shift_cnt_q;
  logic        fa_qwr_done_q;
  logic        fa_qwr_err_q;
  (* shreg_extract = "no" *)
  logic        mul_scl_in_v_q;
  (* shreg_extract = "no" *)
  logic        mul_q_in_v_q;

  // Reset-free 32x32b RAM32M ping-pong ring, amax, scale/RCP pipe, and output buffers.
  (* ram_style = "distributed" *)
  logic [31:0] elem_ram [0:ELEM_RAM_DEPTH-1];

  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [31:0]  mul_scl_in_a_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [31:0]  mul_q_in_a_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [31:0]  mul_q_in_b_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [7:0]   cfg_row_idx_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [15:0]  cfg_dim_k_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [7:0]   cfg_k_grp_base_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [15:0]  cfg_total_dim_k_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [11:0]  cfg_last_grp_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic         cfg_is_scratch_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [127:0] fa_shift_data_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [31:0]  in_s0_data_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [30:0]  in_s0_abs_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [31:0]  amax_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [15:0]  scale_bf16_s2_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [15:0]  scale_bf16_s3_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [15:0]  scale_bf16_s4_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [9:0]   rcp_two_k_s3_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [9:0]   rcp_two_k_s4_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic         rcp_s_oob_s3_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic         rcp_s_oob_s4_q;
  // 256x31b BF16_RCP_LUT in RAMB18E2 (DOA_REG=1, sign bit always 0; 0 LUTROM, 0 MUXF7).
  (* rom_style = "block", direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [30:0]  rcp_base_s3_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [30:0]  rcp_base_s4_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [31:0]  grp_q_inv_q [0:1];
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [15:0]  scl_buf_q [0:7];
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [127:0] scl_pend_data_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic         q_s1_sign_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [7:0]   q_s1_int_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic         q_s1_rb_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic         q_s1_st_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [7:0]   q_s2_i8_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [119:0] a8_pack_shift_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [127:0] a8_pend_data_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic         a8_pend_last_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [127:0] out_data_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [3:0]   out_user_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic         out_last_q;

  /* verilator lint_off UNUSEDSIGNAL */
  logic        fp32_tlast_unused;
  logic [4:0]  fa_sideband_unused;
  /* verilator lint_on UNUSEDSIGNAL */
  assign fp32_tlast_unused  = s_axis_fp32_tlast;
  assign fa_sideband_unused = {s_axis_fa_tlast, s_axis_fa_tuser};

  // IEEE-754 RNE round non-negative FP32 to BF16 (DAZ/FTZ).
  function automatic logic [15:0] fp32_to_bf16_rne(input logic [31:0] fp_in);
    logic [7:0]  exp_f;
    logic [22:0] frac_f;
    logic        round_bit;
    logic        sticky_bit;
    logic        round_up;
    logic [14:0] mag_sum;
    begin
      exp_f  = fp_in[30:23];
      frac_f = fp_in[22:0];
      if (exp_f == FP32_EXP_INF) begin
        fp32_to_bf16_rne = (frac_f != 23'd0) ? BF16_QNAN : {fp_in[31], BF16_POS_INF[14:0]};
      end else if (exp_f == FP32_EXP_ZERO) begin
        fp32_to_bf16_rne = 16'h0000;
      end else begin
        round_bit  = frac_f[15];
        sticky_bit = |frac_f[14:0];
        round_up   = round_bit && (sticky_bit || frac_f[16]);
        mag_sum    = fp_in[30:16] + {14'd0, round_up};
        if (mag_sum[14:7] == FP32_EXP_INF) begin
          fp32_to_bf16_rne = {fp_in[31], BF16_POS_INF[14:0]};
        end else begin
          fp32_to_bf16_rne = {fp_in[31], mag_sum};
        end
      end
    end
  endfunction

  // Stage-1 FP32 exponent/mantissa extraction for 2-stage IEEE-754 RNE INT8 quantizer.
  // Returns {int_part[7:0], round_bit, sticky_bit}.
  function automatic logic [9:0] fp32_i8_stage1_extract(input logic [30:0] fp_mag);
    logic [7:0]  exp_f;
    logic [22:0] frac_f;
    logic [23:0] sig_f;
    logic [2:0]  e_unb;
    logic        st_lo;
    logic [7:0]  int_part;
    logic        rb;
    logic        st;
    begin
      exp_f    = fp_mag[30:23];
      frac_f   = fp_mag[22:0];
      sig_f    = {1'b1, frac_f};
      e_unb    = exp_f[2:0] - 3'd7;
      st_lo    = |sig_f[15:0];
      int_part = 8'd0;
      rb       = 1'b0;
      st       = 1'b0;

      if (exp_f < FP32_EXP_HALF) begin
        int_part = 8'd0;
      end else if (exp_f == FP32_EXP_HALF) begin
        int_part = (frac_f != 23'd0) ? 8'd1 : 8'd0;
      end else if (exp_f >= FP32_EXP_SAT) begin
        if ((exp_f == FP32_EXP_INF) && (frac_f != 23'd0)) begin
          int_part = 8'd0;
        end else begin
          int_part = I8_MAG_MAX;
        end
      end else begin
        case (e_unb)
          3'd0: begin
            int_part = {7'd0, sig_f[23]};
            rb       = sig_f[22];
            st       = st_lo || (|sig_f[21:16]);
          end
          3'd1: begin
            int_part = {6'd0, sig_f[23:22]};
            rb       = sig_f[21];
            st       = st_lo || (|sig_f[20:16]);
          end
          3'd2: begin
            int_part = {5'd0, sig_f[23:21]};
            rb       = sig_f[20];
            st       = st_lo || (|sig_f[19:16]);
          end
          3'd3: begin
            int_part = {4'd0, sig_f[23:20]};
            rb       = sig_f[19];
            st       = st_lo || (|sig_f[18:16]);
          end
          3'd4: begin
            int_part = {3'd0, sig_f[23:19]};
            rb       = sig_f[18];
            st       = st_lo || (|sig_f[17:16]);
          end
          3'd5: begin
            int_part = {2'd0, sig_f[23:18]};
            rb       = sig_f[17];
            st       = st_lo || sig_f[16];
          end
          default: begin
            int_part = {1'd0, sig_f[23:17]};
            rb       = sig_f[16];
            st       = st_lo;
          end
        endcase
      end

      fp32_i8_stage1_extract = {int_part, rb, st};
    end
  endfunction

  // Combinational intermediates and FP32 multiplier interconnect.
  logic        ctrl_ready_en;
  logic [5:0]  ring_used;
  logic        fill_active;
  logic        in_ready_core;
  logic        in_valid_mux;
  logic [31:0] in_data_mux;
  logic        in_rx_fire;
  logic        in_commit;
  logic        fa_row_last_elem;
  logic        fa_rx_fire;
  logic        fa_next_row;
  logic [30:0] in_abs_mag;
  logic [31:0] grp_amax_next;
  logic        grp_fill_done;

  logic [15:0] scl_bf16_d;
  logic [7:0]  rcp_lut_idx_s2;
  logic [7:0]  rcp_s_exp;
  logic [8:0]  rcp_unb_e;
  logic [9:0]  rcp_two_k_d;
  logic        rcp_s_oob_d;
  logic [9:0]  rcp_out_exp;
  logic [31:0] rcp_inv_scale;
  logic        scl_is_last_grp;
  logic        scl_emit_beat;

  logic        quant_can_issue;
  logic        quant_issue;
  logic        quant_grp_pop;
  logic [31:0] elem_rd_data;
  logic [31:0] cur_inv_scale;
  logic [9:0]  q_s1_ext_d;
  logic        q_s2_inc;
  logic [7:0]  q_s2_rounded;
  logic [7:0]  q_s2_mag;
  logic [7:0]  q_s2_i8_d;
  logic [127:0] a8_shifted_next;
  logic        a8_emit_beat;
  logic        a8_beat_is_last;

  logic        out_can_load;
  logic        out_fire;
  logic        out_take_meta;
  logic        out_take_scl;
  logic        out_take_a8;
  logic        out_last_accepted;

  // Stage-2 local synchronous reset leaf.
  always_ff @(posedge i_clk) begin
    if (!i_rst_n) begin
      local_rst_n_q <= 1'b0;
    end else begin
      local_rst_n_q <= 1'b1;
    end
  end

  assign ctrl_ready_en    = rst_released_q && (!i_sw_soft_rst);
  assign ring_used        = wr_ptr_q - rd_ptr_q;
  assign fill_active      = ((state_q == S_PRIME_AMAX) || (state_q == S_QUANT_II1)) &&
      (!rx_all_done_q);
  assign in_ready_core    = ctrl_ready_en && fill_active && (ring_used < RING_HIGH_MARK);
  assign fa_row_last_elem = (rx_elem_cnt_q == GRP_ELEM_LAST) &&
      (rx_grp_cnt_q == cfg_last_grp_q);
  assign s_axis_fp32_tready = (!fa_mode_q) && in_ready_core;
  assign s_axis_fa_tready   = ctrl_ready_en && fa_mode_q && fill_active &&
      ((fa_shift_cnt_q == 3'd0) ||
       ((fa_shift_cnt_q == 3'd1) && in_ready_core && (!fa_row_last_elem)));
  assign fa_rx_fire   = s_axis_fa_tvalid && s_axis_fa_tready;
  assign in_valid_mux = fa_mode_q ? (fa_shift_cnt_q != 3'd0) : s_axis_fp32_tvalid;
  assign in_data_mux  = fa_mode_q ? fa_shift_data_q[31:0] : s_axis_fp32_tdata;
  assign in_rx_fire   = in_valid_mux && in_ready_core;
  assign in_abs_mag   = (in_data_mux[30:23] == FP32_EXP_ZERO) ? 31'd0 : in_data_mux[30:0];
  assign in_commit    = in_s0_valid_q;

  // Stage S1: local FF 31-bit amax compare (decoupled from u_fu_math/fa_mode_q mux -> <= 4 LL).
  always_comb begin
    if (wr_ptr_q[3:0] == 4'd0) begin
      grp_amax_next = {1'b0, in_s0_abs_q};
    end else if (in_s0_abs_q > amax_q[30:0]) begin
      grp_amax_next = {1'b0, in_s0_abs_q};
    end else begin
      grp_amax_next = amax_q;
    end
  end

  assign grp_fill_done = in_commit && (wr_ptr_q[3:0] == GRP_ELEM_LAST);

  // Scale BF16 RNE (registered s2) -> 2-stage RAMB18E2 (DOA_REG=1) 0-ULP exact RCP lookup.
  assign scl_bf16_d     = fp32_to_bf16_rne(i_mul_scl_prod);
  assign rcp_lut_idx_s2 = {~scale_bf16_s2_q[7], scale_bf16_s2_q[6:0]};
  assign rcp_s_exp      = scale_bf16_s2_q[14:7];
  assign rcp_unb_e      = {1'b0, rcp_s_exp} - {1'b0, FP32_EXP_BIAS};
  assign rcp_two_k_d    = {rcp_unb_e[8], rcp_unb_e[8:1], 1'b0};
  assign rcp_s_oob_d    = (rcp_s_exp == FP32_EXP_ZERO) || (rcp_s_exp >= FP32_EXP_RCPHI);
  assign rcp_out_exp    = {2'b00, rcp_base_s4_q[30:23]} - rcp_two_k_s4_q;
  /* verilator lint_off UNUSEDSIGNAL */
  logic rcp_unb_lsb_unused;
  /* verilator lint_on UNUSEDSIGNAL */
  assign rcp_unb_lsb_unused = rcp_unb_e[0];

  always_comb begin
    if (rcp_s_oob_s4_q || rcp_out_exp[9] || (rcp_out_exp == 10'd0)) begin
      rcp_inv_scale = airtllm_pkg::FP32_ZERO;
    end else if (rcp_out_exp >= 10'd255) begin
      rcp_inv_scale = airtllm_pkg::FP32_POS_INF;
    end else begin
      rcp_inv_scale = {1'b0, rcp_out_exp[7:0], rcp_base_s4_q[22:0]};
    end
  end

  assign scl_is_last_grp = (scl_grp_cnt_q == cfg_last_grp_q);
  assign scl_emit_beat   = scl_s4_valid_q &&
      ((scl_grp_cnt_q[2:0] == KBLK_GRP_LAST) || scl_is_last_grp);

  // Quantizer element read, 1-elem/cyc multiplier launch, and 2-stage RNE INT8 clamp.
  assign quant_can_issue = (state_q == S_QUANT_II1) && (grp_q_cnt_q != 2'd0) &&
      (!a8_pend_q) && (!meta_pend_q) && (!scl_pend_q);
  assign quant_issue   = quant_can_issue;
  assign quant_grp_pop = quant_issue && (rd_ptr_q[3:0] == GRP_ELEM_LAST);
  assign elem_rd_data  = elem_ram[rd_ptr_q[4:0]];
  assign cur_inv_scale = grp_q_inv_q[grp_q_rd_q];

  assign q_s1_ext_d      = fp32_i8_stage1_extract(i_mul_q_prod[30:0]);
  assign q_s2_inc        = q_s1_rb_q && (q_s1_st_q || q_s1_int_q[0]);
  assign q_s2_rounded    = q_s1_int_q + {7'd0, q_s2_inc};
  assign q_s2_mag        = (q_s2_rounded > I8_MAG_MAX) ? I8_MAG_MAX : q_s2_rounded;
  assign q_s2_i8_d       = q_s1_sign_q ? (8'd0 - q_s2_mag) : q_s2_mag;
  assign a8_shifted_next = {q_s2_i8_q, a8_pack_shift_q};
  assign a8_emit_beat    = q_s2_valid_q && (a8_elem_cnt_q == GRP_ELEM_LAST);
  assign a8_beat_is_last = (out_a8_grp_cnt_q == cfg_last_grp_q);

  // Output priority arbitration onto registered m_axis_scratch_wr (META > SCALES > A8).
  assign out_fire          = out_valid_q && m_axis_scratch_wr_tready;
  assign out_can_load      = (!out_valid_q) || m_axis_scratch_wr_tready;
  assign out_take_meta     = out_can_load && meta_pend_q && (wr_ptr_q != 6'd0);
  assign out_take_scl      = out_can_load && (!meta_pend_q) && scl_pend_q;
  assign out_take_a8       = out_can_load && (!meta_pend_q) && (!scl_pend_q) && a8_pend_q;
  assign out_last_accepted = out_fire && out_last_q;
  assign fa_next_row       = (state_q == S_WAIT_LAST) && out_last_accepted &&
      fa_mode_q && (fa_rows_rem_q > 8'd1);

  // 5-state one_hot fu_quant_ii1_fsm next-state logic.
  always_comb begin
    state_d = state_q;

    case (state_q)
      S_IDLE: begin
        if (i_qwr_start) begin
          if (i_qwr_dim_k[15:4] == 12'd0) begin
            state_d = S_ERR;
          end else begin
            state_d = S_PRIME_AMAX;
          end
        end else if (i_fa_qwr_start) begin
          if ((i_fa_qwr_dim_k[15:4] == 12'd0) || (i_fa_qwr_rows == 8'd0)) begin
            state_d = S_ERR;
          end else begin
            state_d = S_PRIME_AMAX;
          end
        end
      end

      S_PRIME_AMAX: begin
        if (grp_fill_done) begin
          state_d = S_QUANT_II1;
        end
      end

      S_QUANT_II1: begin
        if (a8_emit_beat && a8_beat_is_last) begin
          state_d = S_WAIT_LAST;
        end
      end

      S_WAIT_LAST: begin
        if (out_last_accepted) begin
          state_d = (fa_mode_q && (fa_rows_rem_q > 8'd1)) ? S_PRIME_AMAX : S_IDLE;
        end
      end

      S_ERR: begin
        state_d = S_IDLE;
      end

      default: begin
        state_d = S_ERR;
      end
    endcase
  end

  // Control registers (Stage-2 local reset + synchronous software soft reset).
  always_ff @(posedge i_clk) begin
    if (!local_rst_n_q) begin
      state_q          <= S_IDLE;
      rst_released_q   <= 1'b0;
      wr_ptr_q         <= 6'd0;
      rd_ptr_q         <= 6'd0;
      rx_elem_cnt_q    <= 4'd0;
      rx_grp_cnt_q     <= 12'd0;
      scl_grp_cnt_q    <= 12'd0;
      out_a8_grp_cnt_q <= 12'd0;
      rx_all_done_q    <= 1'b0;
      in_s0_valid_q    <= 1'b0;
      scl_s2_valid_q   <= 1'b0;
      scl_s3_valid_q   <= 1'b0;
      scl_s4_valid_q   <= 1'b0;
      scl_emit_d1_q    <= 1'b0;
      grp_q_cnt_q      <= 2'd0;
      grp_q_wr_q       <= 1'b0;
      grp_q_rd_q       <= 1'b0;
      q_s1_valid_q     <= 1'b0;
      q_s2_valid_q     <= 1'b0;
      a8_elem_cnt_q    <= 4'd0;
      meta_pend_q      <= 1'b0;
      scl_pend_q       <= 1'b0;
      a8_pend_q        <= 1'b0;
      out_valid_q      <= 1'b0;
      qwr_done_q       <= 1'b0;
      qwr_err_q        <= 1'b0;
      fa_mode_q        <= 1'b0;
      fa_rows_rem_q    <= 8'd0;
      fa_shift_cnt_q   <= 3'd0;
      fa_qwr_done_q    <= 1'b0;
      fa_qwr_err_q     <= 1'b0;
      mul_scl_in_v_q   <= 1'b0;
      mul_q_in_v_q     <= 1'b0;
    end else if (i_sw_soft_rst) begin
      state_q          <= S_IDLE;
      rst_released_q   <= 1'b0;
      wr_ptr_q         <= 6'd0;
      rd_ptr_q         <= 6'd0;
      rx_elem_cnt_q    <= 4'd0;
      rx_grp_cnt_q     <= 12'd0;
      scl_grp_cnt_q    <= 12'd0;
      out_a8_grp_cnt_q <= 12'd0;
      rx_all_done_q    <= 1'b0;
      in_s0_valid_q    <= 1'b0;
      scl_s2_valid_q   <= 1'b0;
      scl_s3_valid_q   <= 1'b0;
      scl_s4_valid_q   <= 1'b0;
      scl_emit_d1_q    <= 1'b0;
      grp_q_cnt_q      <= 2'd0;
      grp_q_wr_q       <= 1'b0;
      grp_q_rd_q       <= 1'b0;
      q_s1_valid_q     <= 1'b0;
      q_s2_valid_q     <= 1'b0;
      a8_elem_cnt_q    <= 4'd0;
      meta_pend_q      <= 1'b0;
      scl_pend_q       <= 1'b0;
      a8_pend_q        <= 1'b0;
      out_valid_q      <= 1'b0;
      qwr_done_q       <= 1'b0;
      qwr_err_q        <= 1'b0;
      fa_mode_q        <= 1'b0;
      fa_rows_rem_q    <= 8'd0;
      fa_shift_cnt_q   <= 3'd0;
      fa_qwr_done_q    <= 1'b0;
      fa_qwr_err_q     <= 1'b0;
      mul_scl_in_v_q   <= 1'b0;
      mul_q_in_v_q     <= 1'b0;
    end else begin
      rst_released_q <= 1'b1;
      qwr_done_q     <= 1'b0;
      qwr_err_q      <= 1'b0;
      fa_qwr_done_q  <= 1'b0;
      fa_qwr_err_q   <= 1'b0;
      mul_scl_in_v_q <= grp_fill_done;
      mul_q_in_v_q   <= quant_issue;
      state_q        <= state_d;

      if ((state_q == S_IDLE) && (i_qwr_start || i_fa_qwr_start)) begin
        wr_ptr_q         <= 6'd0;
        rd_ptr_q         <= 6'd0;
        rx_elem_cnt_q    <= 4'd0;
        rx_grp_cnt_q     <= 12'd0;
        scl_grp_cnt_q    <= 12'd0;
        out_a8_grp_cnt_q <= 12'd0;
        rx_all_done_q    <= 1'b0;
        in_s0_valid_q    <= 1'b0;
        scl_s2_valid_q   <= 1'b0;
        scl_s3_valid_q   <= 1'b0;
        scl_s4_valid_q   <= 1'b0;
        scl_emit_d1_q    <= 1'b0;
        grp_q_cnt_q      <= 2'd0;
        grp_q_wr_q       <= 1'b0;
        grp_q_rd_q       <= 1'b0;
        q_s1_valid_q     <= 1'b0;
        q_s2_valid_q     <= 1'b0;
        a8_elem_cnt_q    <= 4'd0;
        scl_pend_q       <= 1'b0;
        a8_pend_q        <= 1'b0;
        fa_shift_cnt_q   <= 3'd0;
        if (i_qwr_start) begin
          fa_mode_q     <= 1'b0;
          fa_rows_rem_q <= 8'd1;
          meta_pend_q   <= (i_qwr_dim_k[15:4] != 12'd0);
        end else begin
          fa_mode_q     <= 1'b1;
          fa_rows_rem_q <= i_fa_qwr_rows;
          meta_pend_q   <= (i_fa_qwr_dim_k[15:4] != 12'd0) && (i_fa_qwr_rows != 8'd0);
        end
      end else if (fa_next_row) begin
        wr_ptr_q         <= 6'd0;
        rd_ptr_q         <= 6'd0;
        rx_elem_cnt_q    <= 4'd0;
        rx_grp_cnt_q     <= 12'd0;
        scl_grp_cnt_q    <= 12'd0;
        out_a8_grp_cnt_q <= 12'd0;
        rx_all_done_q    <= 1'b0;
        in_s0_valid_q    <= 1'b0;
        scl_s2_valid_q   <= 1'b0;
        scl_s3_valid_q   <= 1'b0;
        scl_s4_valid_q   <= 1'b0;
        scl_emit_d1_q    <= 1'b0;
        grp_q_cnt_q      <= 2'd0;
        grp_q_wr_q       <= 1'b0;
        grp_q_rd_q       <= 1'b0;
        q_s1_valid_q     <= 1'b0;
        q_s2_valid_q     <= 1'b0;
        a8_elem_cnt_q    <= 4'd0;
        scl_pend_q       <= 1'b0;
        a8_pend_q        <= 1'b0;
        meta_pend_q      <= 1'b1;
        out_valid_q      <= 1'b0;
        fa_shift_cnt_q   <= 3'd0;
        fa_rows_rem_q    <= fa_rows_rem_q - 8'd1;
      end else begin
        // 4xFP32 -> 1xFP32 shift unpack counter for FA-2 attn_o mode.
        if (fa_rx_fire) begin
          fa_shift_cnt_q <= 3'd4;
        end else if (fa_mode_q && in_rx_fire) begin
          fa_shift_cnt_q <= fa_shift_cnt_q - 3'd1;
        end

        // Stage S0 accept tracking & S1 commit pointer (1-stage capture cuts amax 9 LL -> 4 LL).
        in_s0_valid_q <= in_rx_fire;
        if (in_rx_fire) begin
          rx_elem_cnt_q <= rx_elem_cnt_q + 4'd1;
          if (rx_elem_cnt_q == GRP_ELEM_LAST) begin
            rx_grp_cnt_q <= rx_grp_cnt_q + 12'd1;
            if (rx_grp_cnt_q == cfg_last_grp_q) begin
              rx_all_done_q <= 1'b1;
            end
          end
        end
        if (in_commit) begin
          wr_ptr_q <= wr_ptr_q + 6'd1;
        end

        // Scale/RCP registered s2 -> 2-stage RAMB18E2 (DOA_REG=1) pipeline and inv_scale queue.
        scl_s2_valid_q <= i_mul_scl_valid && (state_q != S_IDLE);
        scl_s3_valid_q <= scl_s2_valid_q;
        scl_s4_valid_q <= scl_s3_valid_q;
        scl_emit_d1_q  <= scl_emit_beat;
        if (scl_s4_valid_q) begin
          scl_grp_cnt_q <= scl_grp_cnt_q + 12'd1;
          grp_q_wr_q    <= ~grp_q_wr_q;
        end
        if (quant_grp_pop) begin
          grp_q_rd_q <= ~grp_q_rd_q;
        end
        if (scl_s4_valid_q && (!quant_grp_pop)) begin
          grp_q_cnt_q <= grp_q_cnt_q + 2'd1;
        end else if ((!scl_s4_valid_q) && quant_grp_pop) begin
          grp_q_cnt_q <= grp_q_cnt_q - 2'd1;
        end

        // Quantizer element read pointer, 2-stage RNE INT8 valids, and packed A8 beat counter.
        if (quant_issue) begin
          rd_ptr_q <= rd_ptr_q + 6'd1;
        end
        q_s1_valid_q <= i_mul_q_valid && (state_q != S_IDLE);
        q_s2_valid_q <= q_s1_valid_q;
        if (q_s2_valid_q && (state_q != S_IDLE)) begin
          if (a8_elem_cnt_q == GRP_ELEM_LAST) begin
            a8_elem_cnt_q    <= 4'd0;
            out_a8_grp_cnt_q <= out_a8_grp_cnt_q + 12'd1;
          end else begin
            a8_elem_cnt_q <= a8_elem_cnt_q + 4'd1;
          end
        end

        // Pending output beat flags (META, SCALES, A8) and registered AXIS valid.
        if (out_take_meta) begin
          meta_pend_q <= 1'b0;
        end
        if (scl_emit_d1_q) begin
          scl_pend_q <= 1'b1;
        end else if (out_take_scl) begin
          scl_pend_q <= 1'b0;
        end
        if (a8_emit_beat) begin
          a8_pend_q <= 1'b1;
        end else if (out_take_a8) begin
          a8_pend_q <= 1'b0;
        end

        if (out_take_meta || out_take_scl || out_take_a8) begin
          out_valid_q <= 1'b1;
        end else if (out_fire) begin
          out_valid_q <= 1'b0;
        end

        if ((state_q == S_WAIT_LAST) && out_last_accepted) begin
          if (fa_mode_q) begin
            fa_qwr_done_q <= 1'b1;
            fa_mode_q     <= 1'b0;
          end else begin
            qwr_done_q <= 1'b1;
          end
        end
        if (state_q == S_ERR) begin
          if (fa_mode_q) begin
            fa_qwr_done_q <= 1'b1;
            fa_qwr_err_q  <= 1'b1;
            fa_mode_q     <= 1'b0;
          end else begin
            qwr_done_q <= 1'b1;
            qwr_err_q  <= 1'b1;
          end
        end
      end
    end
  end

  // Isolated 2-stage RAMB18E2 (DOA_REG=1) read for 256x31b BF16_RCP_LUT (reset-free, 0 LUTROM).
  // rtl-quality: allow sequential-block-without-reset -- reset-free RAMB18E2 BF16_RCP_LUT ROM
  always_ff @(posedge i_clk) begin
    // rtl-quality: allow wide-comb-mux -- 256x31b constant ROM inferred into RAMB18E2 (DOA_REG=1)
    rcp_base_s3_q <= BF16_RCP_LUT[rcp_lut_idx_s2][30:0];
    rcp_base_s4_q <= rcp_base_s3_q;
  end

  // Isolated single-write 32x32b RAM32M ping-pong element ring (reset-free, 0 control coupling).
  // rtl-quality: allow sequential-block-without-reset -- isolated 32x32b distributed LUTRAM ring
  always_ff @(posedge i_clk) begin
    if (in_commit) begin
      elem_ram[wr_ptr_q[4:0]] <= in_s0_data_q;
    end
  end

  // Reset-free config latches, amax, scale/RCP pipe, 8-lane scale buffer, and A8 packer.
  // Decoupled from start/fa_next_row so every CE net stays <= 133 loads (eliminates FO 468).
  // rtl-quality: allow sequential-block-without-reset -- reset-free decoupled quant datapath regs
  always_ff @(posedge i_clk) begin
    if ((state_q == S_IDLE) && (i_qwr_start || i_fa_qwr_start)) begin
      if (i_qwr_start) begin
        cfg_row_idx_q     <= i_qwr_row_idx;
        cfg_dim_k_q       <= i_qwr_dim_k;
        cfg_k_grp_base_q  <= i_qwr_k_grp_base;
        cfg_total_dim_k_q <= i_qwr_total_dim_k;
        cfg_last_grp_q    <= i_qwr_dim_k[15:4] - 12'd1;
        cfg_is_scratch_q  <= 1'b1;
      end else begin
        cfg_row_idx_q     <= i_fa_qwr_row_base;
        cfg_dim_k_q       <= i_fa_qwr_dim_k;
        cfg_k_grp_base_q  <= 8'd0;
        cfg_total_dim_k_q <= 16'd0;
        cfg_last_grp_q    <= i_fa_qwr_dim_k[15:4] - 12'd1;
        cfg_is_scratch_q  <= 1'b0;
      end
    end else if (fa_next_row) begin
      cfg_row_idx_q <= cfg_row_idx_q + 8'd1;
    end

    if (fa_rx_fire) begin
      fa_shift_data_q <= s_axis_fa_tdata;
    end else if (fa_mode_q && in_rx_fire) begin
      fa_shift_data_q <= {32'd0, fa_shift_data_q[127:32]};
    end

    // Free-running Stage S0 input capture (0 CE net).
    in_s0_data_q <= in_data_mux;
    in_s0_abs_q  <= in_abs_mag;

    if (in_commit) begin
      amax_q <= grp_amax_next;
    end
    if (grp_fill_done) begin
      mul_scl_in_a_q <= grp_amax_next;
    end
    if (quant_issue) begin
      mul_q_in_a_q <= elem_rd_data;
      mul_q_in_b_q <= cur_inv_scale;
    end

    // Free-running scale/RCP pipeline aligned to RAMB18E2 DOA_REG=1 (0 CE net).
    scale_bf16_s2_q <= scl_bf16_d;
    scale_bf16_s3_q <= scale_bf16_s2_q;
    rcp_two_k_s3_q  <= rcp_two_k_d;
    rcp_s_oob_s3_q  <= rcp_s_oob_d;
    scale_bf16_s4_q <= scale_bf16_s3_q;
    rcp_two_k_s4_q  <= rcp_two_k_s3_q;
    rcp_s_oob_s4_q  <= rcp_s_oob_s3_q;

    if (scl_s4_valid_q) begin
      grp_q_inv_q[grp_q_wr_q] <= rcp_inv_scale;
      if (scl_grp_cnt_q[2:0] == 3'd0) begin
        scl_buf_q[0] <= scale_bf16_s4_q;
        for (int lane_i = 1; lane_i < 8; lane_i++) begin
          scl_buf_q[lane_i] <= 16'd0;
        end
      end else begin
        case (scl_grp_cnt_q[2:0])
          3'd1:    scl_buf_q[1] <= scale_bf16_s4_q;
          3'd2:    scl_buf_q[2] <= scale_bf16_s4_q;
          3'd3:    scl_buf_q[3] <= scale_bf16_s4_q;
          3'd4:    scl_buf_q[4] <= scale_bf16_s4_q;
          3'd5:    scl_buf_q[5] <= scale_bf16_s4_q;
          3'd6:    scl_buf_q[6] <= scale_bf16_s4_q;
          default: scl_buf_q[7] <= scale_bf16_s4_q;
        endcase
      end
    end

    if (scl_emit_d1_q) begin
      scl_pend_data_q <= {
        scl_buf_q[7], scl_buf_q[6], scl_buf_q[5], scl_buf_q[4],
        scl_buf_q[3], scl_buf_q[2], scl_buf_q[1], scl_buf_q[0]
      };
    end

    // Free-running 2-stage RNE INT8 converter (0 CE net).
    q_s1_sign_q <= i_mul_q_prod[31];
    q_s1_int_q  <= q_s1_ext_d[9:2];
    q_s1_rb_q   <= q_s1_ext_d[1];
    q_s1_st_q   <= q_s1_ext_d[0];
    q_s2_i8_q   <= q_s2_i8_d;

    if (q_s2_valid_q) begin
      a8_pack_shift_q <= a8_shifted_next[127:8];
    end
    if (a8_emit_beat) begin
      a8_pend_data_q <= a8_shifted_next;
      a8_pend_last_q <= a8_beat_is_last;
    end

    if (out_take_meta) begin
      out_data_q <= {
        76'd0,
        cfg_total_dim_k_q,
        cfg_k_grp_base_q,
        1'b0,
        cfg_is_scratch_q,
        airtllm_pkg::ACT_FMT_PURE_A8,
        cfg_dim_k_q,
        cfg_row_idx_q
      };
      out_user_q <= airtllm_pkg::TUSER_ACT_META;
      out_last_q <= 1'b0;
    end else if (out_take_scl) begin
      out_data_q <= scl_pend_data_q;
      out_user_q <= airtllm_pkg::TUSER_ACT_SCALES;
      out_last_q <= 1'b0;
    end else if (out_take_a8) begin
      out_data_q <= a8_pend_data_q;
      out_user_q <= airtllm_pkg::TUSER_ACT_A8_DATA;
      out_last_q <= a8_pend_last_q;
    end
  end

  // Registered FF isolation outputs to external u_mul_scale and u_mul_quant.
  assign o_mul_scl_valid = mul_scl_in_v_q;
  assign o_mul_scl_a     = mul_scl_in_a_q;
  assign o_mul_q_valid   = mul_q_in_v_q;
  assign o_mul_q_a       = mul_q_in_a_q;
  assign o_mul_q_b       = mul_q_in_b_q;

  // Registered outputs.
  assign o_qwr_done               = qwr_done_q;
  assign o_qwr_err                = qwr_err_q;
  assign o_fa_qwr_done            = fa_qwr_done_q;
  assign o_fa_qwr_err             = fa_qwr_err_q;
  assign m_axis_scratch_wr_tvalid = out_valid_q;
  assign m_axis_scratch_wr_tdata  = out_data_q;
  assign m_axis_scratch_wr_tuser  = out_user_q;
  assign m_axis_scratch_wr_tlast  = out_last_q;
endmodule
