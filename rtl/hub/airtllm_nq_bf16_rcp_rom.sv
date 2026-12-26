// 3-cycle RAMB18E2 (DOA_REG=1) exact 0-ULP BF16 reciprocal ROM (replaces Stage-3 NR2).
// RTL_STRUCTURE: behavioral
// RTL_CHILD_INSTANCE_SITES: 0
module airtllm_nq_bf16_rcp_rom (
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic        i_clk,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic        i_rst_n,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic        i_soft_clr,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic        i_rom_valid,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic [8:0]  i_rom_addr,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic [7:0]  i_sc_exp,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic        i_sc_zero,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic        i_sc_direct,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic        o_rcp_valid_q,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  output logic [31:0] o_rcp_fp32_q
);
  // 512 x 31b exact fp32_rcp_u32({bf16, 16'h0}) ROM (0-ULP across all 32,768 positive BF16):
  //   [0..127]   : even e (2..252) -> {7'd0, exp_drop[0], mant[22:0]}
  //   [128..255] : odd  e (3..251) -> {7'd0, exp_drop[0], mant[22:0]}
  //   [256..383] : boundary e=1    -> exact 31-bit FP32 magnitude
  //   [384..511] : boundary e=254  -> exact 31-bit FP32 magnitude
  (* rom_style = "block" *)
  localparam bit [30:0] BF16_RCP_LUT [0:511] = '{
      31'h0000_0001, 31'h00FE_03F8, 31'h00FC_0FC2, 31'h00FA_232C,
      31'h00F8_3E0D, 31'h00F6_603E, 31'h00F4_898E, 31'h00F2_B9D7,
      31'h00F0_F0F0, 31'h00EF_2EB6, 31'h00ED_7304, 31'h00EB_BDB2,
      31'h00EA_0EA0, 31'h00E8_65AD, 31'h00E6_C2B6, 31'h00E5_2597,
      31'h00E3_8E3A, 31'h00E1_FC76, 31'h00E0_7035, 31'h00DE_E95D,
      31'h00DD_67CB, 31'h00DB_EB60, 31'h00DA_740F, 31'h00D9_01B0,
      31'h00D7_9435, 31'h00D6_2B80, 31'h00D4_C77C, 31'h00D3_680C,
      31'h00D2_0D20, 31'h00D0_B6A0, 31'h00CF_6474, 31'h00CE_168A,
      31'h00CC_CCCD, 31'h00CB_8728, 31'h00CA_4586, 31'h00C9_07DB,
      31'h00C7_CE0D, 31'h00C6_980D, 31'h00C5_65C8, 31'h00C4_3730,
      31'h00C3_0C2F, 31'h00C1_E4BA, 31'h00C0_C0C1, 31'h00BF_A02F,
      31'h00BE_82FA, 31'h00BD_6911, 31'h00BC_5265, 31'h00BB_3EE6,
      31'h00BA_2E8C, 31'h00B9_2143, 31'h00B8_1703, 31'h00B7_0FBB,
      31'h00B6_0B5F, 31'h00B5_09E6, 31'h00B4_0B41, 31'h00B3_0F63,
      31'h00B2_1645, 31'h00B1_1FD2, 31'h00B0_2C0D, 31'h00AF_3ADD,
      31'h00AE_4C42, 31'h00AD_602B, 31'h00AC_7693, 31'h00AB_8F6A,
      31'h00AA_AAAA, 31'h00A9_C849, 31'h00A8_E83F, 31'h00A8_0A80,
      31'h00A7_2F06, 31'h00A6_55C4, 31'h00A5_7EB6, 31'h00A4_A9CE,
      31'h00A3_D70B, 31'h00A3_065D, 31'h00A2_37C2, 31'h00A1_6B32,
      31'h00A0_A0A2, 31'h009F_D80B, 31'h009F_1165, 31'h009E_4CAD,
      31'h009D_89D9, 31'h009C_C8E1, 31'h009C_09C0, 31'h009B_4C6F,
      31'h009A_90E9, 31'h0099_D722, 31'h0099_1F1A, 31'h0098_68C8,
      31'h0097_B427, 31'h0097_012E, 31'h0096_4FD9, 31'h0095_A024,
      31'h0094_F208, 31'h0094_4580, 31'h0093_9A86, 31'h0092_F114,
      31'h0092_4924, 31'h0091_A2B3, 31'h0090_FDBB, 31'h0090_5A37,
      31'h008F_B826, 31'h008F_177A, 31'h008E_7836, 31'h008D_DA52,
      31'h008D_3DCC, 31'h008C_A29B, 31'h008C_08C2, 31'h008B_7034,
      31'h008A_D8F3, 31'h008A_42F8, 31'h0089_AE40, 31'h0089_1AC7,
      31'h0088_8888, 31'h0087_F781, 31'h0087_67AD, 31'h0086_D905,
      31'h0086_4B89, 31'h0085_BF37, 31'h0085_3409, 31'h0084_A9F9,
      31'h0084_210A, 31'h0083_9931, 31'h0083_1270, 31'h0082_8CC0,
      31'h0082_0820, 31'h0081_848D, 31'h0081_0204, 31'h0080_8080,
      31'h0000_0000, 31'h00FE_03F9, 31'h00FC_0FC0, 31'h00FA_232D,
      31'h00F8_3E0F, 31'h00F6_603E, 31'h00F4_898B, 31'h00F2_B9D7,
      31'h00F0_F0F0, 31'h00EF_2EB7, 31'h00ED_7304, 31'h00EB_BDB3,
      31'h00EA_0E9F, 31'h00E8_65AD, 31'h00E6_C2B3, 31'h00E5_2598,
      31'h00E3_8E39, 31'h00E1_FC77, 31'h00E0_7037, 31'h00DE_E95D,
      31'h00DD_67C9, 31'h00DB_EB61, 31'h00DA_740F, 31'h00D9_01B1,
      31'h00D7_9435, 31'h00D6_2B80, 31'h00D4_C77D, 31'h00D3_680C,
      31'h00D2_0D22, 31'h00D0_B69F, 31'h00CF_6474, 31'h00CE_168B,
      31'h00CC_CCCE, 31'h00CB_8728, 31'h00CA_4586, 31'h00C9_07DB,
      31'h00C7_CE0D, 31'h00C6_980D, 31'h00C5_65C9, 31'h00C4_3730,
      31'h00C3_0C31, 31'h00C1_E4BC, 31'h00C0_C0C0, 31'h00BF_A030,
      31'h00BE_82FC, 31'h00BD_6911, 31'h00BC_5264, 31'h00BB_3EE6,
      31'h00BA_2E8C, 31'h00B9_2143, 31'h00B8_1702, 31'h00B7_0FBC,
      31'h00B6_0B5F, 31'h00B5_09E6, 31'h00B4_0B43, 31'h00B3_0F63,
      31'h00B2_1642, 31'h00B1_1FD4, 31'h00B0_2C09, 31'h00AF_3ADE,
      31'h00AE_4C40, 31'h00AD_602B, 31'h00AC_7691, 31'h00AB_8F6A,
      31'h00AA_AAAB, 31'h00A9_C84A, 31'h00A8_E840, 31'h00A8_0A81,
      31'h00A7_2F05, 31'h00A6_55C4, 31'h00A5_7EB5, 31'h00A4_A9CE,
      31'h00A3_D70B, 31'h00A3_065D, 31'h00A2_37C3, 31'h00A1_6B31,
      31'h00A0_A0A0, 31'h009F_D80A, 31'h009F_1166, 31'h009E_4CAD,
      31'h009D_89D7, 31'h009C_C8E1, 31'h009C_09BF, 31'h009B_4C70,
      31'h009A_90E8, 31'h0099_D722, 31'h0099_1F1B, 31'h0098_68C8,
      31'h0097_B428, 31'h0097_012E, 31'h0096_4FDB, 31'h0095_A025,
      31'h0094_F209, 31'h0094_4581, 31'h0093_9A86, 31'h0092_F113,
      31'h0092_4924, 31'h0091_A2B4, 31'h0090_FDBC, 31'h0090_5A38,
      31'h008F_B824, 31'h008F_177A, 31'h008E_7834, 31'h008D_DA51,
      31'h008D_3DCC, 31'h008C_A29B, 31'h008C_08C0, 31'h008B_7034,
      31'h008A_D8F4, 31'h008A_42F9, 31'h0089_AE42, 31'h0089_1AC7,
      31'h0088_8888, 31'h0087_F781, 31'h0087_67AD, 31'h0086_D904,
      31'h0086_4B8A, 31'h0085_BF38, 31'h0085_3408, 31'h0084_A9FA,
      31'h0084_2107, 31'h0083_9930, 31'h0083_126F, 31'h0082_8CC0,
      31'h0082_0821, 31'h0081_848E, 31'h0081_0203, 31'h0080_8081,
      31'h7F80_0000, 31'h7F80_0000, 31'h7F80_0000, 31'h7F80_0000,
      31'h7F80_0000, 31'h7F80_0000, 31'h7F80_0000, 31'h7F80_0000,
      31'h7F80_0000, 31'h7F80_0000, 31'h7F80_0000, 31'h7F80_0000,
      31'h7F80_0000, 31'h7F80_0000, 31'h7F80_0000, 31'h7F80_0000,
      31'h7F80_0000, 31'h7F80_0000, 31'h7F80_0000, 31'h7F80_0000,
      31'h7F80_0000, 31'h7F80_0000, 31'h7F80_0000, 31'h7F80_0000,
      31'h7F80_0000, 31'h7F80_0000, 31'h7F80_0000, 31'h7F80_0000,
      31'h7F80_0000, 31'h7F80_0000, 31'h7F80_0000, 31'h7F80_0000,
      31'h7F80_0000, 31'h7F80_0000, 31'h7F7E_6DF2, 31'h7F7E_6DF2,
      31'h7F7B_586F, 31'h7F7B_586F, 31'h7F78_55D9, 31'h7F78_55D9,
      31'h7F75_657D, 31'h7F75_657D, 31'h7F72_86BB, 31'h7F72_86BB,
      31'h7F6F_B8FB, 31'h7F6F_B8FB, 31'h7F6C_FB9C, 31'h7F6C_FB9C,
      31'h7F6A_4E1B, 31'h7F6A_4E1B, 31'h7F67_AFEA, 31'h7F67_AFEA,
      31'h7F65_2086, 31'h7F65_2086, 31'h7F62_9F7B, 31'h7F62_9F7B,
      31'h7F60_2C47, 31'h7F60_2C47, 31'h7F5D_C680, 31'h7F5D_C680,
      31'h7F5B_6DB5, 31'h7F5B_6DB5, 31'h7F59_2184, 31'h7F59_2184,
      31'h7F56_E17F, 31'h7F56_E17F, 31'h7F54_AD4A, 31'h7F54_AD4A,
      31'h7F52_848B, 31'h7F52_848B, 31'h7F50_66EA, 31'h7F50_66EA,
      31'h7F4E_5410, 31'h7F4E_5410, 31'h7F4C_4BA9, 31'h7F4C_4BA9,
      31'h7F4A_4D6E, 31'h7F4A_4D6E, 31'h7F48_590B, 31'h7F48_590B,
      31'h7F46_6E3D, 31'h7F46_6E3D, 31'h7F44_8CBF, 31'h7F44_8CBF,
      31'h7F42_B448, 31'h7F42_B448, 31'h7F40_E49C, 31'h7F40_E49C,
      31'h7F3F_1D7F, 31'h7F3F_1D7F, 31'h7F3D_5EAE, 31'h7F3D_5EAE,
      31'h7F3B_A7F8, 31'h7F3B_A7F8, 31'h7F39_F91C, 31'h7F39_F91C,
      31'h7F38_51EC, 31'h7F38_51EC, 31'h7F36_B230, 31'h7F36_B230,
      31'h7F35_19B7, 31'h7F35_19B7, 31'h7F33_8851, 31'h7F33_8851,
      31'h7F31_FDCD, 31'h7F31_FDCD, 31'h7F30_7A01, 31'h7F30_7A01,
      31'h7F2E_FCC4, 31'h7F2E_FCC4, 31'h7F2D_85E4, 31'h7F2D_85E4,
      31'h7F2C_153E, 31'h7F2C_153E, 31'h7F2A_AAAB, 31'h7F2A_AAAB,
      31'h7F29_4601, 31'h7F29_4601, 31'h7F27_E721, 31'h7F27_E721,
      31'h7F26_8DE0, 31'h7F26_8DE0, 31'h7F25_3A24, 31'h7F25_3A24,
      31'h7F23_EBC3, 31'h7F23_EBC3, 31'h7F22_A2A4, 31'h7F22_A2A4,
      31'h0000_0000, 31'h0000_0000, 31'h0000_0000, 31'h0000_0000,
      31'h0000_0000, 31'h0000_0000, 31'h0000_0000, 31'h0000_0000,
      31'h0000_0000, 31'h0000_0000, 31'h0000_0000, 31'h0000_0000,
      31'h0000_0000, 31'h0000_0000, 31'h0000_0000, 31'h0000_0000,
      31'h010F_01C5, 31'h010F_01C5, 31'h010D_0FAE, 31'h010D_0FAE,
      31'h010B_2AF4, 31'h010B_2AF4, 31'h0109_5312, 31'h0109_5312,
      31'h0107_8788, 31'h0107_8788, 31'h0105_C7D7, 31'h0105_C7D7,
      31'h0104_1392, 31'h0104_1392, 31'h0102_6A44, 31'h0102_6A44,
      31'h0100_CB86, 31'h0100_CB86, 31'h00FE_6DF1, 31'h00FE_6DF1,
      31'h00FB_586E, 31'h00FB_586E, 31'h00F8_55D9, 31'h00F8_55D9,
      31'h00F5_657F, 31'h00F5_657F, 31'h00F2_86BD, 31'h00F2_86BD,
      31'h00EF_B8FB, 31'h00EF_B8FB, 31'h00EC_FB9D, 31'h00EC_FB9D,
      31'h00EA_4E1A, 31'h00EA_4E1A, 31'h00E7_AFE9, 31'h00E7_AFE9,
      31'h00E5_2088, 31'h00E5_2088, 31'h00E2_9F7B, 31'h00E2_9F7B,
      31'h00E0_2C4A, 31'h00E0_2C4A, 31'h00DD_C681, 31'h00DD_C681,
      31'h00DB_6DB7, 31'h00DB_6DB7, 31'h00D9_2183, 31'h00D9_2183,
      31'h00D6_E17C, 31'h00D6_E17C, 31'h00D4_AD49, 31'h00D4_AD49,
      31'h00D2_848C, 31'h00D2_848C, 31'h00D0_66E8, 31'h00D0_66E8,
      31'h00CE_5411, 31'h00CE_5411, 31'h00CC_4BAC, 31'h00CC_4BAC,
      31'h00CA_4D6E, 31'h00CA_4D6E, 31'h00C8_590B, 31'h00C8_590B,
      31'h00C6_6E3C, 31'h00C6_6E3C, 31'h00C4_8CBC, 31'h00C4_8CBC,
      31'h00C2_B445, 31'h00C2_B445, 31'h00C0_E49E, 31'h00C0_E49E,
      31'h00BF_1D7F, 31'h00BF_1D7F, 31'h00BD_5EB0, 31'h00BD_5EB0,
      31'h00BB_A7F7, 31'h00BB_A7F7, 31'h00B9_F91E, 31'h00B9_F91E,
      31'h00B8_51EC, 31'h00B8_51EC, 31'h00B6_B22E, 31'h00B6_B22E,
      31'h00B5_19B7, 31'h00B5_19B7, 31'h00B3_8850, 31'h00B3_8850,
      31'h00B1_FDCE, 31'h00B1_FDCE, 31'h00B0_7A02, 31'h00B0_7A02,
      31'h00AE_FCC1, 31'h00AE_FCC1, 31'h00AD_85E2, 31'h00AD_85E2,
      31'h00AC_1540, 31'h00AC_1540, 31'h00AA_AAAA, 31'h00AA_AAAA,
      31'h00A9_4602, 31'h00A9_4602, 31'h00A7_E722, 31'h00A7_E722,
      31'h00A6_8DE2, 31'h00A6_8DE2, 31'h00A5_3A22, 31'h00A5_3A22,
      31'h00A3_EBC1, 31'h00A3_EBC1, 31'h00A2_A2A2, 31'h00A2_A2A2
  };

  // Stage-2 local synchronous reset (valid pipeline only; ROM & datapath reset-free).
  (* CLOCK_BUFFER_TYPE = "NONE", shreg_extract = "no" *)
  logic local_rst_n_q;

  logic s1_valid_q;
  logic s2_valid_q;
  logic s3_valid_q;

  // Stage-1/2 RAMB18E2 ROM read with hard DOA_REG=1 (NO keep on rom_s1_q/rom_s2_q).
  (* rom_style = "block", direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [30:0] rom_s1_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [30:0] rom_s2_q;

  // Aligned exponent and boundary-mode sideband registers (reset-free).
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [7:0]  s1_exp_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [7:0]  s2_exp_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic        s1_zero_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic        s2_zero_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic        s1_direct_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic        s2_direct_q;

  // Stage-3 registered FP32 reciprocal output.
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [31:0] s3_rcp_q;

  logic [7:0]  norm_out_exp;

  assign norm_out_exp = 8'd254 - s2_exp_q - {7'd0, rom_s2_q[23]};

  // Stage-2 local synchronous reset FF.
  // rtl-quality: allow sequential-block-without-reset -- Stage-2 synchronous reset register
  always_ff @(posedge i_clk) begin
    local_rst_n_q <= i_rst_n;
  end

  // Control valid pipeline (Stage-2 local reset).
  always_ff @(posedge i_clk) begin
    if (!local_rst_n_q) begin
      s1_valid_q <= 1'b0;
      s2_valid_q <= 1'b0;
      s3_valid_q <= 1'b0;
    end else if (i_soft_clr) begin
      s1_valid_q <= 1'b0;
      s2_valid_q <= 1'b0;
      s3_valid_q <= 1'b0;
    end else begin
      s1_valid_q <= i_rom_valid;
      s2_valid_q <= s1_valid_q;
      s3_valid_q <= s2_valid_q;
    end
  end

  // Isolated RAMB18E2 BF16_RCP_LUT ROM with hard DOA_REG=1 (reset-free).
  // rtl-quality: allow sequential-block-without-reset -- reset-free RAMB18E2 BF16 RCP ROM
  always_ff @(posedge i_clk) begin
    rom_s1_q <= BF16_RCP_LUT[i_rom_addr];
    rom_s2_q <= rom_s1_q;
  end

  // Reset-free sideband alignment and Stage-3 reciprocal assembly.
  // rtl-quality: allow sequential-block-without-reset -- reset-free BF16 RCP output pipe
  always_ff @(posedge i_clk) begin
    s1_exp_q    <= i_sc_exp;
    s2_exp_q    <= s1_exp_q;
    s1_zero_q   <= i_sc_zero;
    s2_zero_q   <= s1_zero_q;
    s1_direct_q <= i_sc_direct;
    s2_direct_q <= s1_direct_q;

    if (s2_zero_q) begin
      s3_rcp_q <= airtllm_pkg::FP32_ZERO;
    end else if (s2_direct_q) begin
      s3_rcp_q <= {1'b0, rom_s2_q};
    end else begin
      s3_rcp_q <= {1'b0, norm_out_exp, rom_s2_q[22:0]};
    end
  end

  assign o_rcp_valid_q = s3_valid_q;
  assign o_rcp_fp32_q  = s3_rcp_q;
endmodule
