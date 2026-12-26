// 5-state one-hot FA-2 QK-Norm + NeoX RoPE engine + boot QKN-gamma loader + BF16 writer.
// RTL_STRUCTURE: behavioral
// RTL_CHILD_INSTANCE_SITES: 0
module airtllm_fa_qkn_rope_eng_core (
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic         i_clk,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic         i_rst_n,
  // Registered 64b start command and static config from u_fa_macro_fsm
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         i_qkn_start_valid,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic [63:0]  i_qkn_start_word,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic [31:0]  i_rms_eps_fp32,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         i_sw_soft_rst,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         o_qkn_done_q,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         o_qkn_err_q,
  // Boot QKN-gamma 128b stream forwarded from u_fa2_kv_bfp
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         i_gamma_valid,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         o_gamma_ready,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic [127:0] i_gamma_data,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         i_gamma_last,
  // Row-buffer 64b (2xFP32) read port from u_post_fuse (2-cycle DOA_REG=1 latency)
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         o_pf_row_rd_en,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [12:0]  o_pf_row_rd_addr,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic [63:0]  i_pf_row_rd_data,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         i_pf_row_rd_valid,
  // BF16 Q/K/V 128b (8xBF16) write port to u_act_ram
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         o_bf16_wr_en,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [11:0]  o_bf16_wr_addr,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [127:0] o_bf16_wr_data,
  // Dedicated 256b QKN+RoPE client interface to u_fp32_pipe
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         m_axis_qkn_req_tvalid,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         m_axis_qkn_req_tready,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [255:0] m_axis_qkn_req_tdata,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         m_axis_qkn_req_tlast,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         s_axis_qkn_res_tvalid,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         s_axis_qkn_res_tready,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic [63:0]  s_axis_qkn_res_tdata,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         s_axis_qkn_res_tlast,
  // Internal child port links to u_add_sos and u_mul_sos (wired in airtllm_fa_qkn_rope_eng)
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         o_add_valid_q,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [31:0]  o_add_a_q,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [31:0]  o_add_b_q,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         i_add_valid_q,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic [31:0]  i_add_sum_q,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         o_mul_valid_q,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [31:0]  o_mul_a_q,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [31:0]  o_mul_b_q,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         i_mul_valid_q,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic [31:0]  i_mul_prod_q
);
  localparam bit [1:0]  MODE_QKN_ROPE   = 2'd0;
  localparam bit [1:0]  MODE_V_COPY     = 2'd1;
  localparam bit [1:0]  MODE_GAMMA_LOAD = 2'd2;
  localparam bit [28:0] Q28_ONE         = 29'h1000_0000;

  // 64-entry Q0.28 quarter-wave sin(t) 2nd-order Taylor ROM on [0, pi/2) (bit 28 is always 0).
  localparam bit [27:0] SIN_C0_Q28_LUT [0:63] = '{
    28'h0000000, 28'h0648558, 28'h0C8FB30, 28'h12D5209,
    28'h1917A6C, 28'h1F564E5, 28'h259020E, 28'h2BC4289,
    28'h31F1708, 28'h381704D, 28'h3E33F2F, 28'h4447499,
    28'h4A5018C, 28'h504D725, 28'h563E69D, 28'h5C2214C,
    28'h61F78AA, 28'h67BDE51, 28'h6D74402, 28'h7319BA6,
    28'h78AD74E, 28'h7E2E937, 28'h839C3CD, 28'h88F59AA,
    28'h8E39D9D, 28'h93682A6, 28'h987FBFE, 28'h9D7FD15,
    28'hA267993, 28'hA73655E, 28'hABEB49A, 28'hB085BAB,
    28'hB504F33, 28'hB96841C, 28'hBDAEF91, 28'hC1D8706,
    28'hC5E4036, 28'hC9D1125, 28'hCD9F024, 28'hD14D3D0,
    28'hD4DB315, 28'hD84852C, 28'hDB941A3, 28'hDEBE056,
    28'hE1C5979, 28'hE4AA591, 28'hE76BD7A, 28'hEA09A69,
    28'hEC835E8, 28'hEED89DB, 28'hF109082, 28'hF314476,
    28'hF4FA0AB, 28'hF6BA074, 28'hF853F7E, 28'hF9C79D6,
    28'hFB14BE8, 28'hFC3B27D, 28'hFD3AAC0, 28'hFE13238,
    28'hFEC46D2, 28'hFF4E6D7, 28'hFFB10F2, 28'hFFEC430
  };

  localparam bit [23:0] SIN_C1_Q28_LUT [0:63] = '{
    24'h6487ED, 24'h64802D, 24'h6468ED, 24'h644232,
    24'h640C00, 24'h63C662, 24'h637160, 24'h630D09,
    24'h62996B, 24'h621699, 24'h6184A7, 24'h60E3AC,
    24'h6033BF, 24'h5F74FD, 24'h5EA782, 24'h5DCB6F,
    24'h5CE0E5, 24'h5BE809, 24'h5AE101, 24'h59CBF5,
    24'h58A910, 24'h57787F, 24'h563A71, 24'h54EF17,
    24'h5396A4, 24'h52314E, 24'h50BF4A, 24'h4F40D3,
    24'h4DB624, 24'h4C1F79, 24'h4A7D10, 24'h48CF2C,
    24'h47160C, 24'h4551F7, 24'h438331, 24'h41AA02,
    24'h3FC6B3, 24'h3DD98E, 24'h3BE2E0, 24'h39E2F5,
    24'h37DA1D, 24'h35C8A9, 24'h33AEE9, 24'h318D31,
    24'h2F63D5, 24'h2D332A, 24'h2AFB87, 24'h28BD43,
    24'h2678B6, 24'h242E3B, 24'h21DE2C, 24'h1F88E4,
    24'h1D2EBF, 24'h1AD01A, 24'h186D52, 24'h1606C6,
    24'h139CD5, 24'h112FDD, 24'h0EC03F, 24'h0C4E5A,
    24'h09DA90, 24'h076541, 24'h04EECD, 24'h027797
  };

  localparam bit [16:0] SIN_C2_Q28_LUT [0:63] = '{
    17'h00000, 17'h007C0, 17'h00F7F, 17'h0173C,
    17'h01EF5, 17'h026A9, 17'h02E57, 17'h035FF,
    17'h03D9D, 17'h04533, 17'h04CBD, 17'h0543C,
    17'h05BAE, 17'h06312, 17'h06A66, 17'h071AA,
    17'h078DD, 17'h07FFC, 17'h08709, 17'h08E00,
    17'h094E1, 17'h09BAC, 17'h0A25E, 17'h0A8F8,
    17'h0AF77, 17'h0B5DB, 17'h0BC23, 17'h0C24F,
    17'h0C85C, 17'h0CE4A, 17'h0D419, 17'h0D9C7,
    17'h0DF53, 17'h0E4BD, 17'h0EA03, 17'h0EF26,
    17'h0F423, 17'h0F8FB, 17'h0FDAD, 17'h10237,
    17'h1069A, 17'h10AD4, 17'h10EE5, 17'h112CC,
    17'h11689, 17'h11A1B, 17'h11D81, 17'h120BC,
    17'h123C9, 17'h126AA, 17'h1295E, 17'h12BE3,
    17'h12E3A, 17'h13063, 17'h1325D, 17'h13427,
    17'h135C2, 17'h1372D, 17'h13869, 17'h13974,
    17'h13A4E, 17'h13AF9, 17'h13B72, 17'h13BBB
  };

  // Unified 256x32b RAMB18E2 RoPE inv_freq ROM (0:1e6, 64:1e4, 128:5e6, 192:1e6).
  localparam bit [31:0] ROPE_INV_FREQ_ROM [0:255] = '{
    32'h28BE60DC, 32'h20D53D29, 32'h1A754BCE, 32'h15523530,
    32'h112E743F, 32'h0DD875B9, 32'h0B284679, 32'h08FDB506,
    32'h073ED00D, 32'h05D6AFB3, 32'h04B47B37, 32'h03CA9F31,
    32'h030E2B04, 32'h02764DD3, 32'h01FBECF1, 32'h01994ECF,
    32'h0149D668, 32'h0109CC08, 32'h00D630C0, 32'h00AC9A8B,
    32'h008B1761, 32'h007015EE, 32'h005A52C7, 32'h0048C950,
    32'h003AA782, 32'h002F4421, 32'h002616CC, 32'h001EB19A,
    32'h0018BBFD, 32'h0013EE95, 32'h00100FE0, 32'h000CF186,
    32'h000A6E2D, 32'h000867BE, 32'h0006C5F7, 32'h0005754D,
    32'h00046601, 32'h00038B62, 32'h0002DB35, 32'h00024D3D,
    32'h0001DAD5, 32'h00017EA4, 32'h00013459, 32'h0000F87B,
    32'h0000C83C, 32'h0000A15C, 32'h00008207, 32'h000068C8,
    32'h00005470, 32'h0000440B, 32'h000036D5, 32'h00002C30,
    32'h0000239B, 32'h00001CB2, 32'h0000171F, 32'h000012A2,
    32'h00000F04, 32'h00000C1A, 32'h000009C0, 32'h000007DC,
    32'h00000655, 32'h0000051A, 32'h0000041D, 32'h00000350,
    32'h28BE60DC, 32'h234855E5, 32'h1E8DAE2A, 32'h1A754BCE,
    32'h16E96ECB, 32'h13D7416B, 32'h112E743F, 32'h0EE0E781,
    32'h0CE26010, 32'h0B284679, 32'h09A96EB8, 32'h085DE780,
    32'h073ED00D, 32'h0646339E, 32'h056EE9CF, 32'h04B47B37,
    32'h041309B0, 32'h03873BCA, 32'h030E2B04, 32'h02A55461,
    32'h024A8B14, 32'h01FBECF1, 32'h01B7D86D, 32'h017CE3F3,
    32'h0149D668, 32'h011DA0A6, 32'h00F757DF, 32'h00D630C0,
    32'h00B97B35, 32'h00A09EC3, 32'h008B1761, 32'h007872B9,
    32'h00684DC5, 32'h005A52C7, 32'h004E3780, 32'h0043BBA3,
    32'h003AA782, 32'h0032CAE5, 32'h002BFC0B, 32'h002616CC,
    32'h0020FBD7, 32'h001C9011, 32'h0018BBFD, 32'h00156B46,
    32'h00128C52, 32'h00100FE0, 32'h000DE8BD, 32'h000C0B79,
    32'h000A6E2D, 32'h00090847, 32'h0007D25A, 32'h0006C5F7,
    32'h0005DD8D, 32'h0005144A, 32'h00046601, 32'h0003CF14,
    32'h00034C62, 32'h0002DB35, 32'h00027933, 32'h00022454,
    32'h0001DAD5, 32'h00019B30, 32'h00016413, 32'h00013459,
    32'h28BE60DC, 32'h20048107, 32'h19290F00, 32'h13C593B3,
    32'h0F8989F6, 32'h0C35AB59, 32'h09983EA2, 32'h078A30D1,
    32'h05ECCD3D, 32'h04A7F2C1, 32'h03A8AB2F, 32'h02E00FF5,
    32'h02426B7B, 32'h01C68A27, 32'h016530DE, 32'h0118B0FA,
    32'h00DC935E, 32'h00AD55C0, 32'h00883639, 32'h006B0A11,
    32'h00541D5D, 32'h00421990, 32'h0033F179, 32'h0028D18D,
    32'h00201392, 32'h001934E6, 32'h0013CEE2, 32'h000F90DA,
    32'h000C3B6A, 32'h00099CC3, 32'h00078DBD, 32'h0005EF97,
    32'h0004AA24, 32'h0003AA64, 32'h0002E16A, 32'h0002437C,
    32'h0001C760, 32'h000165D9, 32'h00011935, 32'h0000DCFB,
    32'h0000ADA7, 32'h00008876, 32'h00006B3C, 32'h00005445,
    32'h00004239, 32'h0000340A, 32'h000028E5, 32'h00002023,
    32'h00001941, 32'h000013D8, 32'h00000F98, 32'h00000C41,
    32'h000009A1, 32'h00000791, 32'h000005F2, 32'h000004AC,
    32'h000003AC, 32'h000002E3, 32'h00000245, 32'h000001C8,
    32'h00000167, 32'h0000011A, 32'h000000DD, 32'h000000AE,
    32'h28BE60DC, 32'h20D53D29, 32'h1A754BCE, 32'h15523530,
    32'h112E743F, 32'h0DD875B9, 32'h0B284679, 32'h08FDB506,
    32'h073ED00D, 32'h05D6AFB3, 32'h04B47B37, 32'h03CA9F31,
    32'h030E2B04, 32'h02764DD3, 32'h01FBECF1, 32'h01994ECF,
    32'h0149D668, 32'h0109CC08, 32'h00D630C0, 32'h00AC9A8B,
    32'h008B1761, 32'h007015EE, 32'h005A52C7, 32'h0048C950,
    32'h003AA782, 32'h002F4421, 32'h002616CC, 32'h001EB19A,
    32'h0018BBFD, 32'h0013EE95, 32'h00100FE0, 32'h000CF186,
    32'h000A6E2D, 32'h000867BE, 32'h0006C5F7, 32'h0005754D,
    32'h00046601, 32'h00038B62, 32'h0002DB35, 32'h00024D3D,
    32'h0001DAD5, 32'h00017EA4, 32'h00013459, 32'h0000F87B,
    32'h0000C83C, 32'h0000A15C, 32'h00008207, 32'h000068C8,
    32'h00005470, 32'h0000440B, 32'h000036D5, 32'h00002C30,
    32'h0000239B, 32'h00001CB2, 32'h0000171F, 32'h000012A2,
    32'h00000F04, 32'h00000C1A, 32'h000009C0, 32'h000007DC,
    32'h00000655, 32'h0000051A, 32'h0000041D, 32'h00000350
  };

  // Stage-2 synchronous local reset register.
  (* CLOCK_BUFFER_TYPE = "NONE", equivalent_register_removal = "no",
     shreg_extract = "no", keep = "true" *)
  logic local_rst_n_q;

  logic rst_released_q;

  // 5-state one-hot fa_qkn_rope_fsm.
  typedef enum logic [2:0] {
    S_IDLE     = 3'd0,
    S_SOS_PASS = 3'd1,
    S_NR_WAIT  = 3'd2,
    S_ROPE_WR  = 3'd3,
    S_ERR      = 3'd4
  } qkn_state_e;

  (* fsm_encoding = "one_hot" *)
  qkn_state_e state_q;
  qkn_state_e state_d;

  // Control state registers (on local_rst_n_q, LUT D-pin soft-clear).
  logic        qkn_done_reg_q;
  logic        qkn_err_reg_q;
  logic        pf_rd_en_q;
  (* shreg_extract = "no" *)
  logic        pf_rd_d1_valid_q;
  logic        bf16_wr_en_q;
  logic        qkn_req_valid_q;
  logic        gamma_hi_pend_q;
  logic [10:0] gamma_wr_word_q;
  logic [10:0] gamma_beats_rem_q;
  logic        gamma_last_lat_q;
  logic [4:0]  head_idx_q;
  logic [6:0]  rd_pair_idx_q;
  logic        rd_iss_done_q;
  logic [6:0]  rx_pair_idx_q;
  logic        rx_buf_done_q;
  logic [7:0]  sos_elem_idx_q;
  logic        sos_gap_q;
  logic [5:0]  sos_tail_q;
  logic        nr_req_sent_q;
  logic [6:0]  rope_iss_idx_q;
  logic [6:0]  rope_rx_idx_q;
  logic        hi_flush_active_q;
  logic [3:0]  hi_flush_idx_q;
  logic [2:0]  v_pack_cnt_q;
  logic [7:0]  v_beat_idx_q;
  logic [13:0] trig_vld_q;
  logic [4:0]  trig_cred_q;
  logic [4:0]  trig_fifo_wr_ptr_q;
  logic [4:0]  trig_fifo_rd_ptr_q;

  // Latched start parameters (reset-free).
  (* direct_reset = "no", extract_reset = "no" *)
  logic [1:0]  op_mode_q;
  (* direct_reset = "no", extract_reset = "no" *)
  logic        qkn_en_q;
  (* direct_reset = "no", extract_reset = "no" *)
  logic        rope_en_q;
  (* direct_reset = "no", extract_reset = "no" *)
  logic        is_k_q;
  (* direct_reset = "no", extract_reset = "no" *)
  logic        head_dim_128_q;
  (* direct_reset = "no", extract_reset = "no" *)
  logic [1:0]  rope_theta_sel_q;
  (* direct_reset = "no", extract_reset = "no" *)
  logic [4:0]  gamma_slot_q;
  (* direct_reset = "no", extract_reset = "no" *)
  logic [4:0]  n_heads_q;
  (* direct_reset = "no", extract_reset = "no" *)
  logic [2:0]  pf_row_slot_q;
  (* direct_reset = "no", extract_reset = "no" *)
  logic [3:0]  bf16_row_slot_q;
  (* direct_reset = "no", extract_reset = "no" *)
  logic        bf16_half_off_q;
  (* direct_reset = "no", extract_reset = "no" *)
  logic [19:0] q_pos_q;
  (* direct_reset = "no", extract_reset = "no" *)
  logic [31:0] rms_eps_q;

  // 4 x (32x32b) reset-free LUTRAMs for NeoX half-split (x[d], x[d+D/2]) buffering.
  (* ram_style = "distributed" *)
  logic [31:0] head_lo_even [0:31];
  (* ram_style = "distributed" *)
  logic [31:0] head_lo_odd  [0:31];
  (* ram_style = "distributed" *)
  logic [31:0] head_hi_even [0:31];
  (* ram_style = "distributed" *)
  logic [31:0] head_hi_odd  [0:31];

  // 8x128b reset-free LUTRAM staging hi-half BF16 outputs (y[D/2..D-1]).
  (* ram_style = "distributed" *)
  logic [127:0] hi_bf16_ram [0:7];

  // 16x134b reset-free LUTRAM output FIFO decoupling CE=1 14-stage trig pipe from tready.
  (* ram_style = "distributed" *)
  logic [133:0] trig_out_fifo [0:15];

  // Rule-1 8-way interleaved SoS ring (zero mux) + binary tree reduction registers.
  (* direct_reset = "no", extract_reset = "no" *)
  logic [31:0] sos_acc_q [0:7];
  (* direct_reset = "no", extract_reset = "no" *)
  logic [31:0] sos_t1_q  [0:3];
  (* direct_reset = "no", extract_reset = "no" *)
  logic [31:0] sos_t2_q  [0:1];
  (* direct_reset = "no", extract_reset = "no" *)
  logic [31:0] sos_sum_q;
  (* direct_reset = "no", extract_reset = "no" *)
  logic [31:0] var_eps_q;
  (* direct_reset = "no", extract_reset = "no" *)
  logic [31:0] inv_rms_q;

  // Local FP32 add_p8 / mul_p2 pure-FF isolation inputs and exact-latency sidebands (reset-free).
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic        mul_vld_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [31:0] mul_a_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [31:0] mul_b_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [3:0]  mul_tag_sb_q [0:2];
  logic        mul_out_valid_q;
  logic [31:0] mul_out_prod_q;

  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic        add_vld_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [31:0] add_a_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [31:0] add_b_q;
  (* direct_reset = "no", extract_reset = "no", srl_style = "srl_reg" *)
  logic [4:0]  add_tag_srl_q [0:7];
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [4:0]  add_tag_out_q;
  logic        add_out_valid_q;
  logic [31:0] add_out_sum_q;

  // RAMB18E2 RoPE inv_freq ROM + II=1 14-stage free-running (CE=1) DSP48E2 Taylor trig pipe.
  (* direct_reset = "no", extract_reset = "no", srl_style = "srl_reg" *)
  logic [5:0]  trig_idx_srl_q [0:11];
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [5:0]  trig_idx_s12_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [5:0]  trig_idx_s13_q;
  (* rom_style = "block", direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [31:0] inv_freq_s1_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [16:0] inv_freq_lo_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [14:0] inv_freq_hi_q;
  (* direct_reset = "no", extract_reset = "no" *)
  logic [31:0] p1a_lo_q;
  (* direct_reset = "no", extract_reset = "no" *)
  logic [14:0] p1a_hi_q;
  (* direct_reset = "no", extract_reset = "no" *)
  logic [31:0] trig_phase_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [1:0]  trig_quad_dly_q [0:4];
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [1:0]  trig_quad_s4_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic        trig_zero_dly_q [0:3];
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic        trig_zero_s4b_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [23:0] trig_sf_s2_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [23:0] trig_cf_s2_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [27:0] trig_sc0_s2_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [27:0] trig_sc0_dly_q [0:2];
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [23:0] trig_sc1_s2_q;
  (* direct_reset = "no", extract_reset = "no" *)
  logic [16:0] trig_sc2_s2_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [27:0] trig_cc0_s2_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [27:0] trig_cc0_dly_q [0:2];
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [23:0] trig_cc1_s2_q;
  (* direct_reset = "no", extract_reset = "no" *)
  logic [16:0] trig_cc2_s2_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [23:0] trig_sc1_s3a_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [16:0] trig_sf_lo_s3a_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [6:0]  trig_sf_hi_s3a_q;
  (* direct_reset = "no", extract_reset = "no" *)
  logic [16:0] s3a_st2_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [23:0] trig_cc1_s3a_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [16:0] trig_cf_lo_s3a_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [6:0]  trig_cf_hi_s3a_q;
  (* direct_reset = "no", extract_reset = "no" *)
  logic [16:0] s3a_ct2_q;
  (* direct_reset = "no", extract_reset = "no" *)
  logic [23:0] trig_sc1_corr_s3_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [16:0] trig_sf_lo_s3_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [6:0]  trig_sf_hi_s3_q;
  (* direct_reset = "no", extract_reset = "no" *)
  logic [23:0] trig_cc1_corr_s3_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [16:0] trig_cf_lo_s3_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [6:0]  trig_cf_hi_s3_q;
  (* direct_reset = "no", extract_reset = "no" *)
  logic [23:0] s4a_slo_q;
  (* direct_reset = "no", extract_reset = "no" *)
  logic [30:0] s4a_shi_q;
  (* direct_reset = "no", extract_reset = "no" *)
  logic [23:0] s4a_clo_q;
  (* direct_reset = "no", extract_reset = "no" *)
  logic [30:0] s4a_chi_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [27:0] trig_sc0_s4b_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [27:0] trig_cc0_s4b_q;
  (* direct_reset = "no", extract_reset = "no" *)
  logic [23:0] s4b_st1_q;
  (* direct_reset = "no", extract_reset = "no" *)
  logic [23:0] s4b_ct1_q;
  (* direct_reset = "no", extract_reset = "no" *)
  logic [28:0] trig_sin_q28_s4_q;
  (* direct_reset = "no", extract_reset = "no" *)
  logic [28:0] trig_cos_q28_s4_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic        s5a1_cos_zero_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic        s5a1_cos_one_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic        s5a1_cos_sgn_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [4:0]  s5a1_cos_msb_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [26:0] s5a1_cos_mag_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic        s5a1_sin_zero_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic        s5a1_sin_one_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic        s5a1_sin_sgn_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [4:0]  s5a1_sin_msb_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [26:0] s5a1_sin_mag_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic        s5a_cos_zero_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic        s5a_cos_one_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic        s5a_cos_sgn_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [4:0]  s5a_cos_msb_q;
  (* direct_reset = "no", extract_reset = "no" *)
  logic [25:0] s5a_cos_a26_q;
  (* direct_reset = "no", extract_reset = "no" *)
  logic [15:0] s5a_cos_b16_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic        s5a_sin_zero_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic        s5a_sin_one_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic        s5a_sin_sgn_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [4:0]  s5a_sin_msb_q;
  (* direct_reset = "no", extract_reset = "no" *)
  logic [25:0] s5a_sin_a26_q;
  (* direct_reset = "no", extract_reset = "no" *)
  logic [15:0] s5a_sin_b16_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic        s5b_cos_zero_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic        s5b_cos_one_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic        s5b_cos_sgn_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [7:0]  s5b_cos_exp_q;
  (* direct_reset = "no", extract_reset = "no" *)
  logic [22:0] s5b_cos_frac_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic        s5b_sin_zero_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic        s5b_sin_one_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic        s5b_sin_sgn_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [7:0]  s5b_sin_exp_q;
  (* direct_reset = "no", extract_reset = "no" *)
  logic [22:0] s5b_sin_frac_q;
  (* direct_reset = "no", extract_reset = "no" *)
  logic [31:0] rope_cos_fp32_q;
  (* direct_reset = "no", extract_reset = "no" *)
  logic [31:0] rope_sin_fp32_q;
  (* direct_reset = "no", extract_reset = "no" *)
  logic [31:0] head_rd_xe_q;
  (* direct_reset = "no", extract_reset = "no" *)
  logic [31:0] head_rd_xo_q;

  // Output payload and compact shift-packing registers (reset-free).
  (* direct_reset = "no", extract_reset = "no" *)
  logic [63:0]  gamma_hi_data_q;
  (* direct_reset = "no", extract_reset = "no" *)
  logic [12:0]  pf_rd_addr_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [63:0]  pf_rd_d1_data_q;
  (* direct_reset = "no", extract_reset = "no" *)
  logic [11:0]  bf16_wr_addr_q;
  (* direct_reset = "no", extract_reset = "no" *)
  logic [127:0] bf16_wr_data_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [255:0] qkn_req_data_q;
  (* direct_reset = "no", extract_reset = "no" *)
  logic         qkn_req_last_q;
  (* direct_reset = "no", extract_reset = "no" *)
  logic [111:0] lo_bf16_pack_q;
  (* direct_reset = "no", extract_reset = "no" *)
  logic [111:0] hi_bf16_pack_q;
  (* direct_reset = "no", extract_reset = "no" *)
  logic [95:0]  v_bf16_pack_q;

  // Combinational intermediates (zero blocking assignments inside always_ff).
  logic [6:0]   head_pairs;
  logic [7:0]   full_elems;
  logic [3:0]   half_beats;
  logic [6:0]   half_pairs;
  logic [4:0]   rx_hi_idx;
  logic [7:0]   beat_base_head;
  logic [9:0]   pf_pair_base;
  logic         qkn_req_ready_int;
  logic         qkn_res_fire;
  logic         gamma_fire;
  logic [4:0]   head_rd_addr;
  logic [31:0]  head_lo_ev_rd;
  logic [31:0]  head_lo_od_rd;
  logic [31:0]  head_hi_ev_rd;
  logic [31:0]  head_hi_od_rd;
  logic [31:0]  cur_xe_fp32;
  logic [31:0]  cur_xo_fp32;
  logic [31:0]  sos_elem_fp32;
  logic [5:0]   inv_freq_tbl_idx;
  logic [7:0]   inv_freq_rom_addr;
  logic         rope_head_done;
  logic         trig_mode_en;
  logic         rope_iss_fire;
  logic         trig_fifo_wr_en;
  logic         trig_fifo_empty;
  logic [133:0] trig_fifo_rd_word;
  logic         rope_stage6_fire;
  logic [29:0]  trig_u_sin;
  logic [29:0]  trig_u_cos;
  (* rom_style = "distributed" *)
  logic [27:0]  trig_sc0_lut_d;
  (* rom_style = "distributed" *)
  logic [27:0]  trig_cc0_lut_d;
  (* use_dsp = "yes" *)
  logic [31:0]  p1a_lo_p;
  (* use_dsp = "yes" *)
  logic [14:0]  p1a_hi_p;
  /* verilator lint_off UNUSEDSIGNAL */
  (* use_dsp = "yes" *)
  logic [40:0]  trig_st2_p;
  (* use_dsp = "yes" *)
  logic [40:0]  trig_ct2_p;
  (* use_dsp = "yes" *)
  logic [40:0]  trig_s1_lo_p;
  (* use_dsp = "yes" *)
  logic [40:0]  trig_c1_lo_p;
  logic [30:0]  trig_s1_sum;
  logic [30:0]  trig_c1_sum;
  (* use_dsp = "yes" *)
  logic [41:0]  s5b_cos_dsp_p;
  (* use_dsp = "yes" *)
  logic [41:0]  s5b_sin_dsp_p;
  /* verilator lint_on UNUSEDSIGNAL */
  (* use_dsp = "yes" *)
  logic [30:0]  trig_s1_hi_p;
  (* use_dsp = "yes" *)
  logic [30:0]  trig_c1_hi_p;
  logic [28:0]  s5a1_cos_mag;
  logic [28:0]  s5a1_sin_mag;
  logic         s5a1_cos_sgn;
  logic         s5a1_sin_sgn;
  logic [4:0]   s5a1_cos_msb;
  logic [4:0]   s5a1_sin_msb;
  logic [25:0]  s5a_cos_a26;
  logic [15:0]  s5a_cos_b16;
  logic [25:0]  s5a_sin_a26;
  logic [15:0]  s5a_sin_b16;
  logic [11:0]  rope_gamma_addr;
  logic [31:0]  bf16_in_e;
  logic [31:0]  bf16_in_o;
  logic [15:0]  bf16_out_e;
  logic [15:0]  bf16_out_o;
  logic [127:0] next_lo_pack_word;
  logic [127:0] next_hi_pack_word;
  logic [127:0] next_v_pack_word;
  logic         head_lo_wr_en;
  logic         head_hi_wr_en;
  logic         hi_bf16_wr_en;

  /* verilator lint_off UNUSEDSIGNAL */
  logic [17:0]  start_unused;
  logic         qkn_res_last_unused;
  /* verilator lint_on UNUSEDSIGNAL */

  assign start_unused        = i_qkn_start_word[63:46];
  assign qkn_res_last_unused = s_axis_qkn_res_tlast;

  // IEEE-754 RNE FP32 -> BF16 conversion (FTZ/DAZ compliant, 0-ULP exact).
  function automatic logic [15:0] fp32_to_bf16_rne(input logic [31:0] fp32_val);
    logic        sign_b;
    logic [7:0]  exp_b;
    logic [22:0] frac_b;
    logic [15:0] raw_hi;
    logic        round_up;
    begin
      sign_b = fp32_val[31];
      exp_b  = fp32_val[30:23];
      frac_b = fp32_val[22:0];
      raw_hi = fp32_val[31:16];
      if (exp_b == 8'h00) begin
        fp32_to_bf16_rne = {sign_b, 15'd0};
      end else if (exp_b == 8'hFF) begin
        fp32_to_bf16_rne = (frac_b != 23'd0) ? 16'h7FC0 : raw_hi;
      end else begin
        round_up         = fp32_val[15] && (fp32_val[16] || (fp32_val[14:0] != 15'd0));
        fp32_to_bf16_rne = raw_hi + {15'd0, round_up};
      end
    end
  endfunction

  // Balanced 28-bit MSB priority encoder for pipelined DSP48E2 Q0.28 -> FP32 Stage 5a.
  function automatic logic [4:0] find_msb28(input logic [27:0] mag_v);
    logic [4:0] idx;
    begin
      casez (mag_v)
        28'b1???????????????????????????: idx = 5'd27;
        28'b01??????????????????????????: idx = 5'd26;
        28'b001?????????????????????????: idx = 5'd25;
        28'b0001????????????????????????: idx = 5'd24;
        28'b00001???????????????????????: idx = 5'd23;
        28'b000001??????????????????????: idx = 5'd22;
        28'b0000001?????????????????????: idx = 5'd21;
        28'b00000001????????????????????: idx = 5'd20;
        28'b000000001???????????????????: idx = 5'd19;
        28'b0000000001??????????????????: idx = 5'd18;
        28'b00000000001?????????????????: idx = 5'd17;
        28'b000000000001????????????????: idx = 5'd16;
        28'b0000000000001???????????????: idx = 5'd15;
        28'b00000000000001??????????????: idx = 5'd14;
        28'b000000000000001?????????????: idx = 5'd13;
        28'b0000000000000001????????????: idx = 5'd12;
        28'b00000000000000001???????????: idx = 5'd11;
        28'b000000000000000001??????????: idx = 5'd10;
        28'b0000000000000000001?????????: idx = 5'd9;
        28'b00000000000000000001????????: idx = 5'd8;
        28'b000000000000000000001???????: idx = 5'd7;
        28'b0000000000000000000001??????: idx = 5'd6;
        28'b00000000000000000000001?????: idx = 5'd5;
        28'b000000000000000000000001????: idx = 5'd4;
        28'b0000000000000000000000001???: idx = 5'd3;
        28'b00000000000000000000000001??: idx = 5'd2;
        28'b000000000000000000000000001?: idx = 5'd1;
        default:                          idx = 5'd0;
      endcase
      find_msb28 = idx;
    end
  endfunction

  // 16-entry one-hot power-of-2 decoder for DSP48E2 Q0.28 -> FP32 left-shift operand B.
  function automatic logic [15:0] dec_onehot16(input logic [3:0] sh_v);
    begin
      case (sh_v)
        4'd0:    dec_onehot16 = 16'h0001;
        4'd1:    dec_onehot16 = 16'h0002;
        4'd2:    dec_onehot16 = 16'h0004;
        4'd3:    dec_onehot16 = 16'h0008;
        4'd4:    dec_onehot16 = 16'h0010;
        4'd5:    dec_onehot16 = 16'h0020;
        4'd6:    dec_onehot16 = 16'h0040;
        4'd7:    dec_onehot16 = 16'h0080;
        4'd8:    dec_onehot16 = 16'h0100;
        4'd9:    dec_onehot16 = 16'h0200;
        4'd10:   dec_onehot16 = 16'h0400;
        4'd11:   dec_onehot16 = 16'h0800;
        4'd12:   dec_onehot16 = 16'h1000;
        4'd13:   dec_onehot16 = 16'h2000;
        4'd14:   dec_onehot16 = 16'h4000;
        default: dec_onehot16 = 16'h8000;
      endcase
    end
  endfunction

  // Stage-2 local synchronous reset register.
  // rtl-quality: allow sequential-block-without-reset -- Stage-2 synchronous reset register
  always_ff @(posedge i_clk) begin
    local_rst_n_q <= i_rst_n;
  end

  assign head_pairs        = head_dim_128_q ? 7'd64 : 7'd32;
  assign half_pairs        = head_dim_128_q ? 7'd32 : 7'd16;
  assign full_elems        = head_dim_128_q ? 8'd128 : 8'd64;
  assign half_beats        = head_dim_128_q ? 4'd8 : 4'd4;
  assign rx_hi_idx         = rx_pair_idx_q[4:0] - half_pairs[4:0];
  assign beat_base_head    = head_dim_128_q ? {head_idx_q[3:0], 4'd0} : {head_idx_q[4:0], 3'd0};
  assign pf_pair_base      = head_dim_128_q ? {head_idx_q[3:0], 6'd0} : {head_idx_q[4:0], 5'd0};
  assign qkn_req_ready_int = (!qkn_req_valid_q) || m_axis_qkn_req_tready;

  // Handshakes gated by rst_released_q (boot gamma load decouples ready from downstream tready).
  assign o_gamma_ready         = rst_released_q && (!i_sw_soft_rst) &&
                                 (state_q == S_ROPE_WR) && (op_mode_q == MODE_GAMMA_LOAD) &&
                                 (!gamma_hi_pend_q) && (!qkn_req_valid_q);
  assign gamma_fire            = i_gamma_valid && o_gamma_ready;
  assign s_axis_qkn_res_tready = rst_released_q && (!i_sw_soft_rst);
  assign qkn_res_fire          = s_axis_qkn_res_tvalid && s_axis_qkn_res_tready;

  // Single-read-port LUTRAM read mux (S_SOS_PASS & S_ROPE_WR are mutually exclusive).
  assign head_rd_addr      = (state_q == S_SOS_PASS)
                             ? (head_dim_128_q ? sos_elem_idx_q[5:1] : {1'b0, sos_elem_idx_q[4:1]})
                             : trig_idx_s12_q[5:1];
  assign head_lo_ev_rd     = head_lo_even[head_rd_addr];
  assign head_lo_od_rd     = head_lo_odd[head_rd_addr];
  assign head_hi_ev_rd     = head_hi_even[head_rd_addr];
  assign head_hi_od_rd     = head_hi_odd[head_rd_addr];
  assign cur_xe_fp32       = trig_idx_s12_q[0] ? head_lo_od_rd : head_lo_ev_rd;
  assign cur_xo_fp32       = trig_idx_s12_q[0] ? head_hi_od_rd : head_hi_ev_rd;
  assign inv_freq_tbl_idx  = head_dim_128_q ? rope_iss_idx_q[5:0] : {rope_iss_idx_q[4:0], 1'b0};
  assign inv_freq_rom_addr = {rope_theta_sel_q, inv_freq_tbl_idx};
  assign rope_head_done    = (rope_rx_idx_q == head_pairs) && (!hi_flush_active_q);
  assign trig_mode_en      = (state_q == S_ROPE_WR) && (op_mode_q == MODE_QKN_ROPE);
  assign rope_iss_fire     = trig_mode_en && (rope_iss_idx_q < head_pairs) &&
                             (trig_cred_q != 5'd0);
  assign trig_fifo_wr_en   = trig_mode_en && trig_vld_q[13];
  assign trig_fifo_empty   = (trig_fifo_wr_ptr_q == trig_fifo_rd_ptr_q);
  assign trig_fifo_rd_word = trig_out_fifo[trig_fifo_rd_ptr_q[3:0]];
  assign rope_stage6_fire  = trig_mode_en && (!trig_fifo_empty) && qkn_req_ready_int;
  assign rope_gamma_addr   = {gamma_slot_q, is_k_q, trig_fifo_rd_word[133:128]};

  // Combinational RoPE arithmetic intermediates (100% single-DSP48E2 PREG=1 partial products).
  assign p1a_lo_p       = {12'd0, q_pos_q} * {15'd0, inv_freq_lo_q};
  assign p1a_hi_p       = q_pos_q[14:0] * inv_freq_hi_q;
  assign trig_u_sin     = trig_phase_q[29:0];
  assign trig_u_cos     = 30'd0 - trig_phase_q[29:0];
  // rtl-quality: allow wide-comb-mux -- 64-entry constant quarter-wave sin LUT6 ROM
  assign trig_sc0_lut_d = SIN_C0_Q28_LUT[trig_u_sin[29:24]];
  // rtl-quality: allow wide-comb-mux -- 64-entry constant quarter-wave cos LUT6 ROM
  assign trig_cc0_lut_d = SIN_C0_Q28_LUT[trig_u_cos[29:24]];
  assign trig_st2_p    = {24'd0, trig_sc2_s2_q} * {17'd0, trig_sf_s2_q};
  assign trig_ct2_p    = {24'd0, trig_cc2_s2_q} * {17'd0, trig_cf_s2_q};
  assign trig_s1_lo_p  = {17'd0, trig_sc1_corr_s3_q} * {24'd0, trig_sf_lo_s3_q};
  assign trig_s1_hi_p  = {7'd0, trig_sc1_corr_s3_q}  * {24'd0, trig_sf_hi_s3_q};
  assign trig_c1_lo_p  = {17'd0, trig_cc1_corr_s3_q} * {24'd0, trig_cf_lo_s3_q};
  assign trig_c1_hi_p  = {7'd0, trig_cc1_corr_s3_q}  * {24'd0, trig_cf_hi_s3_q};
  assign trig_s1_sum   = s4a_shi_q + {7'd0, s4a_slo_q};
  assign trig_c1_sum   = s4a_chi_q + {7'd0, s4a_clo_q};

  // Stage-5a1 quadrant swap + MSB decode, Stage-5a2 DSP48E2 A/B prep (zero barrel shifters).
  assign s5a1_cos_mag  = trig_quad_s4_q[0] ? trig_sin_q28_s4_q : trig_cos_q28_s4_q;
  assign s5a1_sin_mag  = trig_quad_s4_q[0] ? trig_cos_q28_s4_q : trig_sin_q28_s4_q;
  assign s5a1_cos_sgn  = (trig_quad_s4_q == 2'd1) || (trig_quad_s4_q == 2'd2);
  assign s5a1_sin_sgn  = trig_quad_s4_q[1];
  assign s5a1_cos_msb  = find_msb28(s5a1_cos_mag[27:0]);
  assign s5a1_sin_msb  = find_msb28(s5a1_sin_mag[27:0]);

  always_comb begin
    logic [3:0] cos_sh;
    logic [3:0] sin_sh;

    if (s5a1_cos_msb_q[4:3] == 2'b11) begin
      s5a_cos_a26 = s5a1_cos_mag_q[26:1];
      cos_sh      = 4'(5'd27 - s5a1_cos_msb_q);
    end else if (s5a1_cos_msb_q >= 5'd12) begin
      s5a_cos_a26 = {2'b00, s5a1_cos_mag_q[23:0]};
      cos_sh      = 4'(5'd26 - s5a1_cos_msb_q);
    end else begin
      s5a_cos_a26 = {1'b0, s5a1_cos_mag_q[11:0], 13'd0};
      cos_sh      = 4'(5'd13 - s5a1_cos_msb_q);
    end
    s5a_cos_b16 = dec_onehot16(cos_sh);

    if (s5a1_sin_msb_q[4:3] == 2'b11) begin
      s5a_sin_a26 = s5a1_sin_mag_q[26:1];
      sin_sh      = 4'(5'd27 - s5a1_sin_msb_q);
    end else if (s5a1_sin_msb_q >= 5'd12) begin
      s5a_sin_a26 = {2'b00, s5a1_sin_mag_q[23:0]};
      sin_sh      = 4'(5'd26 - s5a1_sin_msb_q);
    end else begin
      s5a_sin_a26 = {1'b0, s5a1_sin_mag_q[11:0], 13'd0};
      sin_sh      = 4'(5'd13 - s5a1_sin_msb_q);
    end
    s5a_sin_b16 = dec_onehot16(sin_sh);
  end

  // Stage-5b 2x DSP48E2 26x16 unsigned Q0.28 left-shift normalizer (fits single 27x18 DSP48E2).
  assign s5b_cos_dsp_p = {16'd0, s5a_cos_a26_q} * {26'd0, s5a_cos_b16_q};
  assign s5b_sin_dsp_p = {16'd0, s5a_sin_a26_q} * {26'd0, s5a_sin_b16_q};

  // Shared 2-lane FP32 -> BF16 RNE rounder (MODE_V_COPY and MODE_QKN_ROPE are exclusive).
  assign bf16_in_e         = (op_mode_q == MODE_V_COPY)
                             ? pf_rd_d1_data_q[31:0]  : s_axis_qkn_res_tdata[31:0];
  assign bf16_in_o         = (op_mode_q == MODE_V_COPY)
                             ? pf_rd_d1_data_q[63:32] : s_axis_qkn_res_tdata[63:32];
  assign bf16_out_e        = fp32_to_bf16_rne(bf16_in_e);
  assign bf16_out_o        = fp32_to_bf16_rne(bf16_in_o);
  assign next_lo_pack_word = {bf16_out_e, lo_bf16_pack_q};
  assign next_hi_pack_word = {bf16_out_o, hi_bf16_pack_q};
  assign next_v_pack_word  = {bf16_out_o, bf16_out_e, v_bf16_pack_q};

  // Single-write-port LUTRAM write enables.
  assign head_lo_wr_en = (state_q == S_SOS_PASS) && pf_rd_d1_valid_q &&
                         (!rx_buf_done_q) && (rx_pair_idx_q < half_pairs);
  assign head_hi_wr_en = (state_q == S_SOS_PASS) && pf_rd_d1_valid_q &&
                         (!rx_buf_done_q) && (!(rx_pair_idx_q < half_pairs));
  assign hi_bf16_wr_en = (state_q == S_ROPE_WR) && (op_mode_q == MODE_QKN_ROPE) &&
                         qkn_res_fire && (rope_rx_idx_q < head_pairs) &&
                         (rope_rx_idx_q[2:0] == 3'd7);

  // Read sequential element x[k] during Rule-1 8-way interleaved SoS pass (shared single-rd port).
  always_comb begin
    logic is_hi_half;
    is_hi_half = head_dim_128_q ? sos_elem_idx_q[6] : sos_elem_idx_q[5];
    if (!is_hi_half) begin
      sos_elem_fp32 = sos_elem_idx_q[0] ? head_lo_od_rd : head_lo_ev_rd;
    end else begin
      sos_elem_fp32 = sos_elem_idx_q[0] ? head_hi_od_rd : head_hi_ev_rd;
    end
  end

  // Next-state logic for 5-state one-hot QKN+RoPE FSM.
  always_comb begin
    state_d = state_q;
    case (state_q)
      S_IDLE: begin
        if (i_qkn_start_valid) begin
          case (i_qkn_start_word[1:0])
            MODE_QKN_ROPE:   state_d = S_SOS_PASS;
            MODE_V_COPY,
            MODE_GAMMA_LOAD: state_d = S_ROPE_WR;
            default:         state_d = S_ERR;
          endcase
        end
      end

      S_SOS_PASS: begin
        if (rx_buf_done_q) begin
          if (!qkn_en_q) begin
            state_d = S_ROPE_WR;
          end else if ((sos_elem_idx_q == full_elems) && (sos_tail_q == 6'd55)) begin
            state_d = S_NR_WAIT;
          end
        end
      end

      S_NR_WAIT: begin
        if (nr_req_sent_q && qkn_res_fire) begin
          state_d = S_ROPE_WR;
        end
      end

      S_ROPE_WR: begin
        if (op_mode_q == MODE_GAMMA_LOAD) begin
          if (gamma_hi_pend_q && qkn_req_ready_int && gamma_last_lat_q) begin
            state_d = S_IDLE;
          end
        end else if (op_mode_q == MODE_V_COPY) begin
          if (rx_buf_done_q && ((head_idx_q + 5'd1) >= n_heads_q)) begin
            state_d = S_IDLE;
          end
        end else begin
          if (rope_head_done) begin
            if ((head_idx_q + 5'd1) >= n_heads_q) begin
              state_d = S_IDLE;
            end else begin
              state_d = S_SOS_PASS;
            end
          end
        end
      end

      S_ERR: begin
        if (i_qkn_start_valid) begin
          state_d = S_IDLE;
        end
      end

      default: begin
        state_d = S_ERR;
      end
    endcase
  end

  // Control registers on Stage-2 local_rst_n_q (separate domain reset & synchronous soft clear).
  always_ff @(posedge i_clk) begin
    if (!local_rst_n_q) begin
      rst_released_q    <= 1'b0;
      state_q           <= S_IDLE;
      qkn_done_reg_q    <= 1'b0;
      qkn_err_reg_q     <= 1'b0;
      pf_rd_en_q        <= 1'b0;
      pf_rd_d1_valid_q  <= 1'b0;
      bf16_wr_en_q      <= 1'b0;
      qkn_req_valid_q   <= 1'b0;
      gamma_hi_pend_q   <= 1'b0;
      gamma_wr_word_q   <= 11'd0;
      gamma_beats_rem_q <= 11'd0;
      gamma_last_lat_q  <= 1'b0;
      head_idx_q        <= 5'd0;
      rd_pair_idx_q     <= 7'd0;
      rd_iss_done_q     <= 1'b0;
      rx_pair_idx_q     <= 7'd0;
      rx_buf_done_q     <= 1'b0;
      sos_elem_idx_q    <= 8'd0;
      sos_gap_q         <= 1'b0;
      sos_tail_q        <= 6'd0;
      nr_req_sent_q     <= 1'b0;
      rope_iss_idx_q    <= 7'd0;
      rope_rx_idx_q     <= 7'd0;
      hi_flush_active_q <= 1'b0;
      hi_flush_idx_q    <= 4'd0;
      v_pack_cnt_q      <= 3'd0;
      v_beat_idx_q       <= 8'd0;
      trig_vld_q         <= 14'd0;
      trig_cred_q        <= 5'd16;
      trig_fifo_wr_ptr_q <= 5'd0;
      trig_fifo_rd_ptr_q <= 5'd0;
    end else if (i_sw_soft_rst) begin
      rst_released_q    <= 1'b0;
      state_q           <= S_IDLE;
      qkn_done_reg_q    <= 1'b0;
      qkn_err_reg_q     <= 1'b0;
      pf_rd_en_q        <= 1'b0;
      pf_rd_d1_valid_q  <= 1'b0;
      bf16_wr_en_q      <= 1'b0;
      qkn_req_valid_q   <= 1'b0;
      gamma_hi_pend_q   <= 1'b0;
      gamma_wr_word_q   <= 11'd0;
      gamma_beats_rem_q <= 11'd0;
      gamma_last_lat_q  <= 1'b0;
      head_idx_q        <= 5'd0;
      rd_pair_idx_q     <= 7'd0;
      rd_iss_done_q     <= 1'b0;
      rx_pair_idx_q     <= 7'd0;
      rx_buf_done_q     <= 1'b0;
      sos_elem_idx_q    <= 8'd0;
      sos_gap_q         <= 1'b0;
      sos_tail_q        <= 6'd0;
      nr_req_sent_q     <= 1'b0;
      rope_iss_idx_q    <= 7'd0;
      rope_rx_idx_q     <= 7'd0;
      hi_flush_active_q <= 1'b0;
      hi_flush_idx_q    <= 4'd0;
      v_pack_cnt_q      <= 3'd0;
      v_beat_idx_q       <= 8'd0;
      trig_vld_q         <= 14'd0;
      trig_cred_q        <= 5'd16;
      trig_fifo_wr_ptr_q <= 5'd0;
      trig_fifo_rd_ptr_q <= 5'd0;
    end else begin
      rst_released_q <= 1'b1;
      state_q        <= state_d;
      qkn_done_reg_q   <= 1'b0;
      qkn_err_reg_q    <= (state_d == S_ERR);
      pf_rd_en_q       <= 1'b0;
      pf_rd_d1_valid_q <= i_pf_row_rd_valid;
      bf16_wr_en_q     <= 1'b0;

      if (qkn_req_valid_q && m_axis_qkn_req_tready) begin
        qkn_req_valid_q <= 1'b0;
      end

      case (state_q)
        S_IDLE: begin
          if (i_qkn_start_valid) begin
            head_idx_q        <= 5'd0;
            rd_pair_idx_q     <= 7'd0;
            rd_iss_done_q     <= 1'b0;
            rx_pair_idx_q     <= 7'd0;
            rx_buf_done_q     <= 1'b0;
            sos_elem_idx_q    <= 8'd0;
            sos_gap_q         <= 1'b0;
            sos_tail_q        <= 6'd0;
            nr_req_sent_q     <= 1'b0;
            rope_iss_idx_q    <= 7'd0;
            rope_rx_idx_q     <= 7'd0;
            hi_flush_active_q <= 1'b0;
            hi_flush_idx_q    <= 4'd0;
            gamma_hi_pend_q   <= 1'b0;
            gamma_wr_word_q   <= 11'd0;
            gamma_beats_rem_q <= i_qkn_start_word[12:2];
            gamma_last_lat_q  <= 1'b0;
            v_pack_cnt_q      <= 3'd0;
            v_beat_idx_q       <= 8'd0;
            trig_vld_q         <= 14'd0;
            trig_cred_q        <= 5'd16;
            trig_fifo_wr_ptr_q <= 5'd0;
            trig_fifo_rd_ptr_q <= 5'd0;
          end
        end

        S_SOS_PASS: begin
          if (!rd_iss_done_q) begin
            pf_rd_en_q <= 1'b1;
            if ((rd_pair_idx_q + 7'd1) == head_pairs) begin
              rd_iss_done_q <= 1'b1;
            end else begin
              rd_pair_idx_q <= rd_pair_idx_q + 7'd1;
            end
          end

          if (pf_rd_d1_valid_q && (!rx_buf_done_q)) begin
            if ((rx_pair_idx_q + 7'd1) == head_pairs) begin
              rx_buf_done_q  <= 1'b1;
              sos_elem_idx_q <= 8'd0;
              sos_gap_q      <= 1'b0;
              sos_tail_q     <= 6'd0;
            end else begin
              rx_pair_idx_q <= rx_pair_idx_q + 7'd1;
            end
          end

          if (rx_buf_done_q && qkn_en_q) begin
            if (sos_elem_idx_q < full_elems) begin
              if (sos_gap_q) begin
                sos_gap_q <= 1'b0;
              end else begin
                sos_elem_idx_q <= sos_elem_idx_q + 8'd1;
                if ((sos_elem_idx_q[2:0] == 3'd7) && ((sos_elem_idx_q + 8'd1) < full_elems)) begin
                  sos_gap_q <= 1'b1;
                end
              end
            end else if (sos_tail_q == 6'd55) begin
              nr_req_sent_q <= 1'b0;
            end else begin
              sos_tail_q <= sos_tail_q + 6'd1;
            end
          end else if (rx_buf_done_q && (!qkn_en_q)) begin
            rope_iss_idx_q    <= 7'd0;
            rope_rx_idx_q     <= 7'd0;
            hi_flush_active_q <= 1'b0;
            hi_flush_idx_q     <= 4'd0;
            trig_vld_q         <= 14'd0;
            trig_cred_q        <= 5'd16;
            trig_fifo_wr_ptr_q <= 5'd0;
            trig_fifo_rd_ptr_q <= 5'd0;
          end
        end

        S_NR_WAIT: begin
          if ((!nr_req_sent_q) && qkn_req_ready_int) begin
            qkn_req_valid_q <= 1'b1;
            nr_req_sent_q   <= 1'b1;
          end
          if (nr_req_sent_q && qkn_res_fire) begin
            rope_iss_idx_q     <= 7'd0;
            rope_rx_idx_q      <= 7'd0;
            hi_flush_active_q  <= 1'b0;
            hi_flush_idx_q     <= 4'd0;
            trig_vld_q         <= 14'd0;
            trig_cred_q        <= 5'd16;
            trig_fifo_wr_ptr_q <= 5'd0;
            trig_fifo_rd_ptr_q <= 5'd0;
          end
        end

        S_ROPE_WR: begin
          if (op_mode_q == MODE_GAMMA_LOAD) begin
            if (gamma_fire) begin
              qkn_req_valid_q  <= 1'b1;
              gamma_hi_pend_q  <= 1'b1;
              gamma_wr_word_q  <= gamma_wr_word_q + 11'd1;
              gamma_last_lat_q <= (gamma_beats_rem_q != 11'd0)
                                  ? (gamma_beats_rem_q == 11'd1)
                                  : i_gamma_last;
              if (gamma_beats_rem_q != 11'd0) begin
                gamma_beats_rem_q <= gamma_beats_rem_q - 11'd1;
              end
            end else if (gamma_hi_pend_q && qkn_req_ready_int) begin
              qkn_req_valid_q <= 1'b1;
              gamma_hi_pend_q <= 1'b0;
              gamma_wr_word_q <= gamma_wr_word_q + 11'd1;
              if (gamma_last_lat_q) begin
                qkn_done_reg_q <= 1'b1;
              end
            end
          end else if (op_mode_q == MODE_V_COPY) begin
            if (!rd_iss_done_q) begin
              pf_rd_en_q <= 1'b1;
              if ((rd_pair_idx_q + 7'd1) == head_pairs) begin
                rd_iss_done_q <= 1'b1;
              end else begin
                rd_pair_idx_q <= rd_pair_idx_q + 7'd1;
              end
            end
            if (pf_rd_d1_valid_q && (!rx_buf_done_q)) begin
              if (v_pack_cnt_q == 3'd3) begin
                bf16_wr_en_q <= 1'b1;
                v_pack_cnt_q <= 3'd0;
                v_beat_idx_q <= v_beat_idx_q + 8'd1;
              end else begin
                v_pack_cnt_q <= v_pack_cnt_q + 3'd1;
              end
              if ((rx_pair_idx_q + 7'd1) == head_pairs) begin
                rx_buf_done_q <= 1'b1;
              end else begin
                rx_pair_idx_q <= rx_pair_idx_q + 7'd1;
              end
            end
            if (rx_buf_done_q) begin
              if ((head_idx_q + 5'd1) >= n_heads_q) begin
                qkn_done_reg_q <= 1'b1;
              end else begin
                head_idx_q    <= head_idx_q + 5'd1;
                rd_pair_idx_q <= 7'd0;
                rd_iss_done_q <= 1'b0;
                rx_pair_idx_q <= 7'd0;
                rx_buf_done_q <= 1'b0;
                v_pack_cnt_q  <= 3'd0;
              end
            end
          end else begin
            // II=1 free-running (CE=1) 14-stage RoPE trig pipe -> credit-gated 16-deep FIFO.
            trig_vld_q[0]    <= rope_iss_fire;
            trig_vld_q[13:1] <= trig_vld_q[12:0];
            if (rope_iss_fire) begin
              rope_iss_idx_q <= rope_iss_idx_q + 7'd1;
            end
            if (trig_vld_q[13]) begin
              trig_fifo_wr_ptr_q <= trig_fifo_wr_ptr_q + 5'd1;
            end
            if (rope_stage6_fire) begin
              qkn_req_valid_q    <= 1'b1;
              trig_fifo_rd_ptr_q <= trig_fifo_rd_ptr_q + 5'd1;
            end
            trig_cred_q <= trig_cred_q + {4'd0, rope_stage6_fire} - {4'd0, rope_iss_fire};

            if (qkn_res_fire && (rope_rx_idx_q < head_pairs)) begin
              rope_rx_idx_q <= rope_rx_idx_q + 7'd1;
              if (rope_rx_idx_q[2:0] == 3'd7) begin
                bf16_wr_en_q <= 1'b1;
              end
              if ((rope_rx_idx_q + 7'd1) == head_pairs) begin
                hi_flush_active_q <= 1'b1;
                hi_flush_idx_q    <= 4'd0;
              end
            end else if (hi_flush_active_q) begin
              bf16_wr_en_q <= 1'b1;
              if ((hi_flush_idx_q + 4'd1) == half_beats) begin
                hi_flush_active_q <= 1'b0;
              end else begin
                hi_flush_idx_q <= hi_flush_idx_q + 4'd1;
              end
            end

            if (rope_head_done) begin
              if ((head_idx_q + 5'd1) >= n_heads_q) begin
                qkn_done_reg_q <= 1'b1;
              end else begin
                head_idx_q    <= head_idx_q + 5'd1;
                rd_pair_idx_q <= 7'd0;
                rd_iss_done_q <= 1'b0;
                rx_pair_idx_q <= 7'd0;
                rx_buf_done_q  <= 1'b0;
                sos_elem_idx_q <= 8'd0;
                sos_gap_q      <= 1'b0;
                sos_tail_q     <= 6'd0;
              end
            end
          end
        end

        default: begin
          qkn_done_reg_q <= 1'b0;
        end
      endcase
    end
  end

  // Reset-free datapath: LUTRAMs, 8-way SoS, registered ROM + Taylor trig, RNE BF16 pack.
  // rtl-quality: allow sequential-block-without-reset -- reset-free QKN+RoPE datapath & LUTRAMs
  always_ff @(posedge i_clk) begin
    pf_rd_d1_data_q <= i_pf_row_rd_data;

    if ((state_q == S_IDLE) && i_qkn_start_valid) begin
      op_mode_q        <= i_qkn_start_word[1:0];
      qkn_en_q         <= i_qkn_start_word[2];
      rope_en_q        <= i_qkn_start_word[3];
      is_k_q           <= i_qkn_start_word[4];
      head_dim_128_q   <= i_qkn_start_word[5];
      rope_theta_sel_q <= i_qkn_start_word[7:6];
      gamma_slot_q     <= i_qkn_start_word[12:8];
      n_heads_q        <= i_qkn_start_word[17:13];
      pf_row_slot_q    <= i_qkn_start_word[20:18];
      bf16_row_slot_q  <= i_qkn_start_word[24:21];
      q_pos_q          <= {i_qkn_start_word[45:42], i_qkn_start_word[40:25]};
      bf16_half_off_q  <= i_qkn_start_word[41];
      rms_eps_q        <= i_rms_eps_fp32;
    end

    if (((state_q == S_SOS_PASS) || ((state_q == S_ROPE_WR) && (op_mode_q == MODE_V_COPY))) &&
        (!rd_iss_done_q)) begin
      pf_rd_addr_q <= {pf_row_slot_q, pf_pair_base + {3'd0, rd_pair_idx_q}};
    end

    mul_vld_q        <= 1'b0;
    add_vld_q        <= 1'b0;
    add_tag_srl_q[0] <= 5'd0;
    if ((state_q == S_SOS_PASS) && rx_buf_done_q && qkn_en_q) begin
      if ((sos_elem_idx_q < full_elems) && (!sos_gap_q)) begin
        mul_vld_q       <= 1'b1;
        mul_a_q         <= sos_elem_fp32;
        mul_b_q         <= sos_elem_fp32;
        mul_tag_sb_q[0] <= {1'b0, sos_elem_idx_q[2:0]};
      end else if ((sos_elem_idx_q == full_elems) && (sos_tail_q == 6'd42)) begin
        mul_vld_q       <= 1'b1;
        mul_a_q         <= sos_sum_q;
        mul_b_q         <= head_dim_128_q ? airtllm_pkg::INV_K_LUT[1] : airtllm_pkg::INV_K_LUT[0];
        mul_tag_sb_q[0] <= 4'h8;
      end

      if (sos_elem_idx_q == full_elems) begin
        if (sos_tail_q == 6'd9) begin
          add_vld_q        <= 1'b1;
          add_a_q          <= sos_acc_q[0];
          add_b_q          <= sos_acc_q[1];
          add_tag_srl_q[0] <= 5'd16;
        end else if (sos_tail_q == 6'd10) begin
          add_vld_q        <= 1'b1;
          add_a_q          <= sos_acc_q[2];
          add_b_q          <= sos_acc_q[3];
          add_tag_srl_q[0] <= 5'd17;
        end else if (sos_tail_q == 6'd11) begin
          add_vld_q        <= 1'b1;
          add_a_q          <= sos_acc_q[4];
          add_b_q          <= sos_acc_q[5];
          add_tag_srl_q[0] <= 5'd18;
        end else if (sos_tail_q == 6'd12) begin
          add_vld_q        <= 1'b1;
          add_a_q          <= sos_acc_q[6];
          add_b_q          <= sos_acc_q[7];
          add_tag_srl_q[0] <= 5'd19;
        end else if (sos_tail_q == 6'd21) begin
          add_vld_q        <= 1'b1;
          add_a_q          <= sos_t1_q[0];
          add_b_q          <= sos_t1_q[1];
          add_tag_srl_q[0] <= 5'd20;
        end else if (sos_tail_q == 6'd22) begin
          add_vld_q        <= 1'b1;
          add_a_q          <= sos_t1_q[2];
          add_b_q          <= sos_t1_q[3];
          add_tag_srl_q[0] <= 5'd21;
        end else if (sos_tail_q == 6'd32) begin
          add_vld_q        <= 1'b1;
          add_a_q          <= sos_t2_q[0];
          add_b_q          <= sos_t2_q[1];
          add_tag_srl_q[0] <= 5'd22;
        end
      end
    end

    if ((state_q == S_SOS_PASS) && rx_buf_done_q && (sos_elem_idx_q == 8'd0) && (!sos_gap_q)) begin
      for (int lane = 0; lane < 8; lane = lane + 1) begin
        sos_acc_q[lane] <= airtllm_pkg::FP32_ZERO;
      end
    end

    mul_tag_sb_q[1] <= mul_tag_sb_q[0];
    mul_tag_sb_q[2] <= mul_tag_sb_q[1];
    if ((state_q == S_SOS_PASS) && rx_buf_done_q && mul_out_valid_q) begin
      if (mul_tag_sb_q[2] == 4'h8) begin
        add_vld_q        <= 1'b1;
        add_a_q          <= mul_out_prod_q;
        add_b_q          <= rms_eps_q;
        add_tag_srl_q[0] <= 5'd23;
      end else begin
        add_vld_q        <= 1'b1;
        add_a_q          <= (add_out_valid_q &&
                             (add_tag_out_q == {2'd0, mul_tag_sb_q[2][2:0]}))
                            ? add_out_sum_q : sos_acc_q[mul_tag_sb_q[2][2:0]];
        add_b_q          <= mul_out_prod_q;
        add_tag_srl_q[0] <= {2'd0, mul_tag_sb_q[2][2:0]};
      end
    end

    for (int stg = 1; stg < 8; stg = stg + 1) begin
      add_tag_srl_q[stg] <= add_tag_srl_q[stg - 1];
    end
    add_tag_out_q <= add_tag_srl_q[7];
    if ((state_q == S_SOS_PASS) && rx_buf_done_q && add_out_valid_q) begin
      if (add_tag_out_q < 5'd8) begin
        sos_acc_q[add_tag_out_q[2:0]] <= add_out_sum_q;
      end else if (add_tag_out_q == 5'd16) begin
        sos_t1_q[0] <= add_out_sum_q;
      end else if (add_tag_out_q == 5'd17) begin
        sos_t1_q[1] <= add_out_sum_q;
      end else if (add_tag_out_q == 5'd18) begin
        sos_t1_q[2] <= add_out_sum_q;
      end else if (add_tag_out_q == 5'd19) begin
        sos_t1_q[3] <= add_out_sum_q;
      end else if (add_tag_out_q == 5'd20) begin
        sos_t2_q[0] <= add_out_sum_q;
      end else if (add_tag_out_q == 5'd21) begin
        sos_t2_q[1] <= add_out_sum_q;
      end else if (add_tag_out_q == 5'd22) begin
        sos_sum_q <= add_out_sum_q;
      end else if (add_tag_out_q == 5'd23) begin
        var_eps_q <= add_out_sum_q;
      end
    end

    if ((state_q == S_SOS_PASS) && rx_buf_done_q && (!qkn_en_q)) begin
      inv_rms_q <= airtllm_pkg::FP32_ONE;
    end

    if ((state_q == S_NR_WAIT) && (!nr_req_sent_q) && qkn_req_ready_int) begin
      qkn_req_data_q <= {192'd0, var_eps_q, 29'd0, airtllm_pkg::MATH_OP_RSQRT};
      qkn_req_last_q <= 1'b1;
    end
    if ((state_q == S_NR_WAIT) && nr_req_sent_q && qkn_res_fire) begin
      inv_rms_q <= s_axis_qkn_res_tdata[31:0];
    end

    // II=1 free-running (CE=1) 14-stage all-PREG=1 DSP48E2 RoPE Taylor trig pipeline.
    // Stages 2-3: phase = (pos * inv_freq) mod 2^32.
    p1a_lo_q     <= p1a_lo_p;
    p1a_hi_q     <= p1a_hi_p;
    trig_phase_q <= p1a_lo_q + {p1a_hi_q, 17'd0};

    // Index SRL16E chain (depth 12, CE=1) + quad/zero/c0 delay chains.
    trig_idx_srl_q[0] <= rope_iss_idx_q[5:0];
    for (int stg = 1; stg < 12; stg = stg + 1) begin
      trig_idx_srl_q[stg] <= trig_idx_srl_q[stg - 1];
    end
    trig_idx_s12_q <= trig_idx_srl_q[11];
    trig_idx_s13_q <= trig_idx_s12_q;

    trig_quad_dly_q[0] <= trig_phase_q[31:30];
    trig_zero_dly_q[0] <= (trig_u_sin == 30'd0);
    for (int stg = 1; stg < 5; stg = stg + 1) begin
      trig_quad_dly_q[stg] <= trig_quad_dly_q[stg - 1];
    end
    trig_quad_s4_q <= trig_quad_dly_q[4];

    for (int stg = 1; stg < 4; stg = stg + 1) begin
      trig_zero_dly_q[stg] <= trig_zero_dly_q[stg - 1];
    end
    trig_zero_s4b_q <= trig_zero_dly_q[3];

    trig_sc0_s2_q     <= trig_sc0_lut_d;
    trig_sc0_dly_q[0] <= trig_sc0_s2_q;
    trig_sc0_dly_q[1] <= trig_sc0_dly_q[0];
    trig_sc0_dly_q[2] <= trig_sc0_dly_q[1];
    trig_sc0_s4b_q    <= trig_sc0_dly_q[2];

    trig_cc0_s2_q     <= trig_cc0_lut_d;
    trig_cc0_dly_q[0] <= trig_cc0_s2_q;
    trig_cc0_dly_q[1] <= trig_cc0_dly_q[0];
    trig_cc0_dly_q[2] <= trig_cc0_dly_q[1];
    trig_cc0_s4b_q    <= trig_cc0_dly_q[2];

    // Stage 4: Taylor c1/c2/frac ROM registers.
    trig_sf_s2_q  <= trig_u_sin[23:0];
    trig_cf_s2_q  <= trig_u_cos[23:0];
    // rtl-quality: allow wide-comb-mux -- registered 64-entry constant quarter-wave sin ROM
    trig_sc1_s2_q <= SIN_C1_Q28_LUT[trig_u_sin[29:24]];
    // rtl-quality: allow wide-comb-mux -- registered 64-entry constant quarter-wave sin ROM
    trig_sc2_s2_q <= SIN_C2_Q28_LUT[trig_u_sin[29:24]];
    // rtl-quality: allow wide-comb-mux -- registered 64-entry constant quarter-wave cos ROM
    trig_cc1_s2_q <= SIN_C1_Q28_LUT[trig_u_cos[29:24]];
    // rtl-quality: allow wide-comb-mux -- registered 64-entry constant quarter-wave cos ROM
    trig_cc2_s2_q <= SIN_C2_Q28_LUT[trig_u_cos[29:24]];

    // Stage 5 (S3a) + Stage 7 (S4a) DSP48E2 PREG=1 stages.
    trig_sc1_s3a_q   <= trig_sc1_s2_q;
    trig_sf_lo_s3a_q <= trig_sf_s2_q[16:0];
    trig_sf_hi_s3a_q <= trig_sf_s2_q[23:17];
    s3a_st2_q        <= trig_st2_p[40:24];
    trig_cc1_s3a_q   <= trig_cc1_s2_q;
    trig_cf_lo_s3a_q <= trig_cf_s2_q[16:0];
    trig_cf_hi_s3a_q <= trig_cf_s2_q[23:17];
    s3a_ct2_q        <= trig_ct2_p[40:24];

    s4a_slo_q        <= trig_s1_lo_p[40:17];
    s4a_shi_q        <= trig_s1_hi_p;
    s4a_clo_q        <= trig_c1_lo_p[40:17];
    s4a_chi_q        <= trig_c1_hi_p;

    // Stage 6 (S3b) Horner inner sub + Stage 8 (S4b1) partial sums.
    trig_sc1_corr_s3_q <= trig_sc1_s3a_q - {7'd0, s3a_st2_q};
    trig_cc1_corr_s3_q <= trig_cc1_s3a_q - {7'd0, s3a_ct2_q};
    trig_sf_lo_s3_q    <= trig_sf_lo_s3a_q;
    trig_sf_hi_s3_q    <= trig_sf_hi_s3a_q;
    trig_cf_lo_s3_q    <= trig_cf_lo_s3a_q;
    trig_cf_hi_s3_q    <= trig_cf_hi_s3a_q;

    s4b_st1_q          <= trig_s1_sum[30:7];
    s4b_ct1_q          <= trig_c1_sum[30:7];

    // Stage 9 (S4b2) Horner outer sums.
    trig_sin_q28_s4_q <= trig_zero_s4b_q ? 29'd0 : ({1'b0, trig_sc0_s4b_q} + {5'd0, s4b_st1_q});
    trig_cos_q28_s4_q <= trig_zero_s4b_q ? Q28_ONE : ({1'b0, trig_cc0_s4b_q} + {5'd0, s4b_ct1_q});

    // Stage 10 (S5a1) quadrant/MSB + Stage 11 (S5a2) DSP prep + Stage 12 (S5b) normalizer.
    s5a1_cos_zero_q <= (s5a1_cos_mag == 29'd0);
    s5a1_cos_one_q  <= s5a1_cos_mag[28];
    s5a1_cos_sgn_q  <= s5a1_cos_sgn;
    s5a1_cos_msb_q  <= s5a1_cos_msb;
    s5a1_cos_mag_q  <= s5a1_cos_mag[26:0];
    s5a1_sin_zero_q <= (s5a1_sin_mag == 29'd0);
    s5a1_sin_one_q  <= s5a1_sin_mag[28];
    s5a1_sin_sgn_q  <= s5a1_sin_sgn;
    s5a1_sin_msb_q  <= s5a1_sin_msb;
    s5a1_sin_mag_q  <= s5a1_sin_mag[26:0];

    s5a_cos_zero_q <= s5a1_cos_zero_q;
    s5a_cos_one_q  <= s5a1_cos_one_q;
    s5a_cos_sgn_q  <= s5a1_cos_sgn_q;
    s5a_cos_msb_q  <= s5a1_cos_msb_q;
    s5a_cos_a26_q  <= s5a_cos_a26;
    s5a_cos_b16_q  <= s5a_cos_b16;
    s5a_sin_zero_q <= s5a1_sin_zero_q;
    s5a_sin_one_q  <= s5a1_sin_one_q;
    s5a_sin_sgn_q  <= s5a1_sin_sgn_q;
    s5a_sin_msb_q  <= s5a1_sin_msb_q;
    s5a_sin_a26_q  <= s5a_sin_a26;
    s5a_sin_b16_q  <= s5a_sin_b16;

    s5b_cos_zero_q <= s5a_cos_zero_q;
    s5b_cos_one_q  <= s5a_cos_one_q;
    s5b_cos_sgn_q  <= s5a_cos_sgn_q;
    s5b_cos_exp_q  <= 8'd99 + {3'd0, s5a_cos_msb_q};
    s5b_cos_frac_q <= s5b_cos_dsp_p[25:3];
    s5b_sin_zero_q <= s5a_sin_zero_q;
    s5b_sin_one_q  <= s5a_sin_one_q;
    s5b_sin_sgn_q  <= s5a_sin_sgn_q;
    s5b_sin_exp_q  <= 8'd99 + {3'd0, s5a_sin_msb_q};
    s5b_sin_frac_q <= s5b_sin_dsp_p[25:3];

    // Stage 13 (S5c) IEEE-754 FP32 cos/sin pack + registered LUTRAM head read.
    head_rd_xe_q <= cur_xe_fp32;
    head_rd_xo_q <= cur_xo_fp32;
    if (!rope_en_q) begin
      rope_cos_fp32_q <= airtllm_pkg::FP32_ONE;
      rope_sin_fp32_q <= airtllm_pkg::FP32_ZERO;
    end else begin
      if (s5b_cos_zero_q) begin
        rope_cos_fp32_q <= airtllm_pkg::FP32_ZERO;
      end else if (s5b_cos_one_q) begin
        rope_cos_fp32_q <= {s5b_cos_sgn_q, 8'd127, 23'd0};
      end else begin
        rope_cos_fp32_q <= {s5b_cos_sgn_q, s5b_cos_exp_q, s5b_cos_frac_q};
      end

      if (s5b_sin_zero_q) begin
        rope_sin_fp32_q <= airtllm_pkg::FP32_ZERO;
      end else if (s5b_sin_one_q) begin
        rope_sin_fp32_q <= {s5b_sin_sgn_q, 8'd127, 23'd0};
      end else begin
        rope_sin_fp32_q <= {s5b_sin_sgn_q, s5b_sin_exp_q, s5b_sin_frac_q};
      end
    end

    // Stage 6: pop 134b LUTRAM FIFO -> emit 256b MATH_OP_QKN_ROPE beat at II=1 to u_fp32_pipe.
    if (rope_stage6_fire) begin
      qkn_req_data_q <= {47'd0, 1'b0, 4'd0, rope_gamma_addr, trig_fifo_rd_word[127:96],
                         trig_fifo_rd_word[95:64], inv_rms_q, trig_fifo_rd_word[63:32],
                         trig_fifo_rd_word[31:0], 16'd0, head_idx_q, trig_fifo_rd_word[133:128],
                         2'd0, airtllm_pkg::MATH_OP_QKN_ROPE};
      qkn_req_last_q <= ({1'b0, trig_fifo_rd_word[133:128]} + 7'd1 == head_pairs);
    end

    // Boot QKN-gamma load 256b write requests (gamma_wr_en = [208] = 1, data = [127:64]).
    if ((state_q == S_ROPE_WR) && (op_mode_q == MODE_GAMMA_LOAD)) begin
      if (gamma_fire) begin
        gamma_hi_data_q <= i_gamma_data[127:64];
        qkn_req_data_q  <= {47'd0, 1'b1, 4'd0, gamma_wr_word_q, 1'b0, 64'd0,
                            i_gamma_data[63:0], 64'd0};
        qkn_req_last_q  <= 1'b0;
      end else if (gamma_hi_pend_q && qkn_req_ready_int) begin
        qkn_req_data_q <= {47'd0, 1'b1, 4'd0, gamma_wr_word_q, 1'b0, 64'd0,
                           gamma_hi_data_q, 64'd0};
        qkn_req_last_q <= gamma_last_lat_q;
      end
    end

    // Collect QKN+RoPE (ye, yo) -> RNE BF16 pack -> linear write to u_act_bf16_buf.
    if ((state_q == S_ROPE_WR) && (op_mode_q == MODE_QKN_ROPE)) begin
      if (qkn_res_fire && (rope_rx_idx_q < head_pairs)) begin
        lo_bf16_pack_q <= {bf16_out_e, lo_bf16_pack_q[111:16]};
        hi_bf16_pack_q <= {bf16_out_o, hi_bf16_pack_q[111:16]};
        if (rope_rx_idx_q[2:0] == 3'd7) begin
          bf16_wr_addr_q <= {bf16_row_slot_q,
                             {1'b0, bf16_half_off_q, 6'd0} +
                             beat_base_head + {5'd0, rope_rx_idx_q[5:3]}};
          bf16_wr_data_q <= next_lo_pack_word;
        end
      end else if (hi_flush_active_q) begin
        bf16_wr_addr_q <= {bf16_row_slot_q,
                           {1'b0, bf16_half_off_q, 6'd0} +
                           beat_base_head + {4'd0, half_beats} + {4'd0, hi_flush_idx_q}};
        bf16_wr_data_q <= hi_bf16_ram[hi_flush_idx_q[2:0]];
      end
    end

    // MODE_V_COPY: RNE FP32->BF16 direct pack (4 pairs = 8xBF16 = 128b) into u_act_bf16_buf.
    if ((state_q == S_ROPE_WR) && (op_mode_q == MODE_V_COPY) &&
        pf_rd_d1_valid_q && (!rx_buf_done_q)) begin
      v_bf16_pack_q <= {bf16_out_o, bf16_out_e, v_bf16_pack_q[95:32]};
      if (v_pack_cnt_q == 3'd3) begin
        bf16_wr_addr_q <= {bf16_row_slot_q, {1'b0, bf16_half_off_q, 6'd0} + v_beat_idx_q};
        bf16_wr_data_q <= next_v_pack_word;
      end
    end
  end

  // Isolated free-running (CE=1) RAMB18E2 256x32b RoPE inv_freq ROM + split lo17/hi15 BREGs.
  // rtl-quality: allow sequential-block-without-reset -- reset-free RAMB18E2 inv_freq ROM
  always_ff @(posedge i_clk) begin
    // rtl-quality: allow wide-comb-mux -- registered 256x32b RAMB18E2 constant ROM
    inv_freq_s1_q <= ROPE_INV_FREQ_ROM[inv_freq_rom_addr];
    inv_freq_lo_q <= inv_freq_s1_q[16:0];
    inv_freq_hi_q <= inv_freq_s1_q[31:17];
  end

  // 6 isolated single-write-port distributed LUTRAMs (zero [Synth 8-4767]).
  // rtl-quality: allow sequential-block-without-reset -- canonical single-write distributed RAM
  always_ff @(posedge i_clk) begin
    if (trig_fifo_wr_en) begin
      trig_out_fifo[trig_fifo_wr_ptr_q[3:0]] <= {
        trig_idx_s13_q, rope_sin_fp32_q, rope_cos_fp32_q, head_rd_xo_q, head_rd_xe_q
      };
    end
  end
  // rtl-quality: allow sequential-block-without-reset -- canonical single-write distributed RAM
  always_ff @(posedge i_clk) begin
    if (head_lo_wr_en) head_lo_even[rx_pair_idx_q[4:0]] <= pf_rd_d1_data_q[31:0];
  end

  // rtl-quality: allow sequential-block-without-reset -- canonical single-write distributed RAM
  always_ff @(posedge i_clk) begin
    if (head_lo_wr_en) head_lo_odd[rx_pair_idx_q[4:0]] <= pf_rd_d1_data_q[63:32];
  end

  // rtl-quality: allow sequential-block-without-reset -- canonical single-write distributed RAM
  always_ff @(posedge i_clk) begin
    if (head_hi_wr_en) head_hi_even[rx_hi_idx] <= pf_rd_d1_data_q[31:0];
  end

  // rtl-quality: allow sequential-block-without-reset -- canonical single-write distributed RAM
  always_ff @(posedge i_clk) begin
    if (head_hi_wr_en) head_hi_odd[rx_hi_idx] <= pf_rd_d1_data_q[63:32];
  end

  // rtl-quality: allow sequential-block-without-reset -- canonical single-write distributed RAM
  always_ff @(posedge i_clk) begin
    if (hi_bf16_wr_en) hi_bf16_ram[rope_rx_idx_q[5:3]] <= next_hi_pack_word;
  end

  assign o_add_valid_q   = add_vld_q;
  assign o_add_a_q       = add_a_q;
  assign o_add_b_q       = add_b_q;
  assign add_out_valid_q = i_add_valid_q;
  assign add_out_sum_q   = i_add_sum_q;

  assign o_mul_valid_q   = mul_vld_q;
  assign o_mul_a_q       = mul_a_q;
  assign o_mul_b_q       = mul_b_q;
  assign mul_out_valid_q = i_mul_valid_q;
  assign mul_out_prod_q  = i_mul_prod_q;

  assign o_qkn_done_q          = qkn_done_reg_q;
  assign o_qkn_err_q           = qkn_err_reg_q;
  assign o_pf_row_rd_en        = pf_rd_en_q;
  assign o_pf_row_rd_addr      = pf_rd_addr_q;
  assign o_bf16_wr_en          = bf16_wr_en_q;
  assign o_bf16_wr_addr        = bf16_wr_addr_q;
  assign o_bf16_wr_data        = bf16_wr_data_q;
  assign m_axis_qkn_req_tvalid = qkn_req_valid_q;
  assign m_axis_qkn_req_tdata  = qkn_req_data_q;
  assign m_axis_qkn_req_tlast  = qkn_req_last_q;
endmodule
