// Compact BF16 tail BFP9 quantizer, 2x(256x32b) RAMB18E2 V transposer, and Page-8 LUTRAM flush.
// RTL_STRUCTURE: behavioral
// RTL_CHILD_INSTANCE_SITES: 0
module airtllm_fa2_kv_tail_flush (
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic         i_clk,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic         i_rst_n,
  // Registered static config from u_kv_ctrl
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         i_hd128_en,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         i_sw_soft_rst,
  // Tail tile start & native 128b BF16 K/V streams from u_kv_ctrl / u_kv_unpack_out
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         i_tail_start,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic [31:0]  i_tail_desc,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         i_tail_k_valid,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         o_tail_k_ready,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic [127:0] i_tail_k_data,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         i_tail_v_valid,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         o_tail_v_ready,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic [127:0] i_tail_v_data,
  // Quantized 160b (2g/cyc) tail K and VT streams back to u_kv_ctrl / u_kv_unpack_out
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         o_tail_qk_valid_q,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         i_tail_qk_ready,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [159:0] o_tail_qk_data_q,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [15:0]  o_tail_qk_user_q,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         o_tail_qk_last_q,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         o_tail_vt_valid_q,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         i_tail_vt_ready,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [159:0] o_tail_vt_data_q,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [15:0]  o_tail_vt_user_q,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         o_tail_vt_last_q,
  // 128b Page-8 SoA 1+4 flush stream (4 hdr + 16 pay per micro-block) to u_fa_kv_writer
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         m_axis_page8_wr_tvalid,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         m_axis_page8_wr_tready,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [127:0] m_axis_page8_wr_tdata,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         m_axis_page8_wr_tlast
);
  localparam int unsigned VTB_BANK_DEP   = 256;
  localparam int unsigned FLUSH_RAM_DEP  = 32;
  localparam bit [2:0]    MBS_D128       = 3'd4;
  localparam bit [2:0]    MBS_D64        = 3'd2;
  localparam bit [2:0]    V_BEATS_D128   = 3'd4;
  localparam bit [2:0]    V_BEATS_D64    = 3'd2;
  localparam bit [4:0]    FLUSH_BEAT_MAX = 5'd19;

  typedef enum logic [4:0] {
    S_IDLE     = 5'b00001,
    S_K_RUN    = 5'b00010,
    S_V_LOAD   = 5'b00100,
    S_V_RUN    = 5'b01000,
    S_MB_FLUSH = 5'b10000
  } tail_state_e;

  // Stage-2 local synchronous reset register.
  (* CLOCK_BUFFER_TYPE = "NONE", equivalent_register_removal = "no",
     shreg_extract = "no", keep = "true" *)
  logic local_rst_n_q;

  (* fsm_encoding = "one_hot" *)
  tail_state_e state_q;

  // Unified hard + soft reset control registers (100% aligned reset sets).
  logic       rst_released_q;
  logic [2:0] mb_idx_q;
  logic [4:0] grp_iss_q;
  logic       mb_iss_done_q;
  // Concurrent 2-cycle/128b V-load control (writes 64b/cyc across 2x RAMB18E2, 0 crossbar).
  logic       v_load_active_q;
  logic       v_load_done_q;
  logic       v_ld_hi_pend_q;
  logic [2:0] v_ld_tok_q;
  logic [2:0] v_ld_beat_q;
  logic [1:0] v_ld_sub_q;
  // Compact 2x RAMB18E2 V-run quad reader & 4-dim shift-emit pipeline control.
  logic [2:0] v_rd_q_q;
  logic [2:0] v_rd_tok_q;
  logic       v_rd_done_q;
  logic       v_r0_valid_q;
  logic       v_r0b_valid_q;
  logic [1:0] v_emit_rem_q;
  logic [1:0] v_emit_sub_q;
  // 3-stage shared BFP9 quantizer pipeline control.
  logic       q_s1a_valid_q;
  logic       q_s1_valid_q;
  logic       q_s2_valid_q;
  // 1-cycle deferred header write into unified flush_ram (mutually exclusive with odd pay writes).
  logic       hdr_wr_pend_q;
  logic       flush_is_v_q;
  logic [4:0] flush_rd_idx_q;
  logic       flush_rd_done_q;
  logic       flush_p1_valid_q;
  logic       flush_p1_last_q;
  logic       p8_out_valid_q;
  logic       p8_out_last_q;
  logic       tail_qk_valid_q;
  logic       tail_qk_last_q;
  logic       tail_vt_valid_q;
  logic       tail_vt_last_q;

  // Reset-free tile config & datapath registers (latched on i_tail_start before read).
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic         hd128_local_q;
  (* direct_reset = "no", extract_reset = "no" *)
  logic         tail_tile_first_q;
  (* direct_reset = "no", extract_reset = "no" *)
  logic         tail_tile_last_q;
  (* direct_reset = "no", extract_reset = "no" *)
  logic         tail_flush_en_q;
  (* direct_reset = "no", extract_reset = "no" *)
  logic [3:0]   tail_valid_cnt_q;
  (* direct_reset = "no", extract_reset = "no" *)
  logic [7:0]   tail_causal_mask_q;
  (* direct_reset = "no", extract_reset = "no" *)
  logic [2:0]   total_mbs_q;
  (* direct_reset = "no", extract_reset = "no" *)
  logic [2:0]   v_beats_per_tok_q;
  (* direct_reset = "no", extract_reset = "no" *)
  logic         v_rd_tok8_q;

  (* direct_reset = "no", extract_reset = "no" *)
  logic [63:0]  v_ld_hi64_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [2:0]   v_r0_q_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [2:0]   v_r0_tok_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [2:0]   v_r0_mb_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [2:0]   v_r0b_q_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [2:0]   v_r0b_tok_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [2:0]   v_r0b_mb_q;
  (* direct_reset = "no", extract_reset = "no" *)
  logic [2:0]   v_emit_q_q;
  (* direct_reset = "no", extract_reset = "no" *)
  logic [2:0]   v_emit_mb_q;

  // 4-dim parallel shift accumulators (7x16b = 112b) + 3-dim emit shift queue (zero mux!).
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [111:0] v_sh0_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [111:0] v_sh1_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [111:0] v_sh2_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [111:0] v_sh3_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [127:0] v_emit1_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [127:0] v_emit2_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [127:0] v_emit3_q;

  (* direct_reset = "no", extract_reset = "no" *)
  logic [31:0]  q_s1a_emax_l1_q;
  (* direct_reset = "no", extract_reset = "no" *)
  logic [7:0]   q_s1a_sign_q;
  (* direct_reset = "no", extract_reset = "no" *)
  logic [63:0]  q_s1a_exp_q;
  (* direct_reset = "no", extract_reset = "no" *)
  logic [63:0]  q_s1a_m8_q;
  (* direct_reset = "no", extract_reset = "no" *)
  logic         q_s1a_is_v_q;
  (* direct_reset = "no", extract_reset = "no" *)
  logic [2:0]   q_s1a_mb_q;
  (* direct_reset = "no", extract_reset = "no" *)
  logic [4:0]   q_s1a_g_q;

  (* direct_reset = "no", extract_reset = "no" *)
  logic [7:0]   q_s1_emax_q;
  (* direct_reset = "no", extract_reset = "no" *)
  logic [7:0]   q_s1_sign_q;
  (* direct_reset = "no", extract_reset = "no" *)
  logic [63:0]  q_s1_exp_q;
  (* direct_reset = "no", extract_reset = "no" *)
  logic [63:0]  q_s1_m8_q;
  (* direct_reset = "no", extract_reset = "no" *)
  logic         q_s1_is_v_q;
  (* direct_reset = "no", extract_reset = "no" *)
  logic [2:0]   q_s1_mb_q;
  (* direct_reset = "no", extract_reset = "no" *)
  logic [4:0]   q_s1_g_q;

  (* direct_reset = "no", extract_reset = "no" *)
  logic [79:0]  q_s2_grp_q;
  (* direct_reset = "no", extract_reset = "no" *)
  logic         q_s2_is_v_q;
  (* direct_reset = "no", extract_reset = "no" *)
  logic [2:0]   q_s2_mb_q;
  (* direct_reset = "no", extract_reset = "no" *)
  logic [4:0]   q_s2_g_q;

  // 1-group even hold -> odd group joins combinationally into registered 160b (2g/cyc) output.
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [79:0]  pair_pack_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [111:0] hdr_pack_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [63:0]  pay_even_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [1:0]   hdr_wr_addr_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [127:0] hdr_wr_data_q;

  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [159:0] tail_qk_data_q;
  (* direct_reset = "no", extract_reset = "no" *)
  logic [15:0]  tail_qk_user_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [159:0] tail_vt_data_q;
  (* direct_reset = "no", extract_reset = "no" *)
  logic [15:0]  tail_vt_user_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [127:0] flush_p1_data_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [127:0] p8_out_data_q;

  // Compact 2x(256x32b) SDP RAMB18E2 V transpose banks (addr = {quad[4:0], tok[2:0]}).
  (* ram_style = "block", rw_addr_collision = "no" *)
  logic [31:0] vtb_b0_ram [0:VTB_BANK_DEP-1];
  (* ram_style = "block", rw_addr_collision = "no" *)
  logic [31:0] vtb_b1_ram [0:VTB_BANK_DEP-1];

  // Stage-1 latch + Stage-2 DOA_REG=1 output registers for the 2 RAMB18E2 banks (no keep).
  (* direct_reset = "no", extract_reset = "no" *)
  logic [31:0] vtb_s1_b0_q;
  (* direct_reset = "no", extract_reset = "no" *)
  logic [31:0] vtb_s1_b1_q;
  (* direct_reset = "no", extract_reset = "no" *)
  logic [31:0] vtb_s2_b0_q;
  (* direct_reset = "no", extract_reset = "no" *)
  logic [31:0] vtb_s2_b1_q;

  // Unified 32x128b distributed RAM (0 BRAM) for Page-8 flush (0..3 hdr, 4..19 pay).
  (* ram_style = "distributed" *)
  logic [127:0] flush_ram [0:FLUSH_RAM_DEP-1];

  // Combinational intermediates.
  logic         ctrl_en;
  logic         q_pipe_en;
  logic [2:0]   k_iss_tok;
  logic         k_iss_tok_valid;
  logic         tail_v_fire;
  logic         v_ld_sub_last;
  logic         vtb_wr_en;
  logic [7:0]   vtb_wr_addr;
  logic [31:0]  vtb_wr_b0;
  logic [31:0]  vtb_wr_b1;
  logic         vtb_rd_ce;
  logic         v_rd_issue;
  logic [2:0]   v_rd_tok_last;
  logic [7:0]   vtb_rd_addr;
  logic         v_r0b_tok_ok;
  logic [15:0]  v_d0_lane;
  logic [15:0]  v_d1_lane;
  logic [15:0]  v_d2_lane;
  logic [15:0]  v_d3_lane;
  logic [127:0] v_d0_word;
  logic [127:0] v_d1_word;
  logic [127:0] v_d2_word;
  logic [127:0] v_d3_word;
  logic         v_quad_done;
  logic         k_quant_fire;
  logic         v_quant_fire;
  logic         quant_in_fire;
  logic [127:0] quant_in_bf16;
  logic [7:0]   q_in_sign;
  logic [7:0]   q_in_exp [0:7];
  logic [7:0]   q_in_m8  [0:7];
  logic [7:0]   emax_l1  [0:3];
  logic [7:0]   emax_l2  [0:1];
  logic [7:0]   q_s1_emax_d;
  logic [79:0]  q_s2_grp_d;
  logic [15:0]  s2_hdr16;
  logic [63:0]  s2_pay64;
  logic [2:0]   s2_k_tok;
  logic [2:0]   s2_k_pair;
  logic         s2_mb_last_grp;
  logic         s2_all_last_grp;
  logic         flush_hdr_arm;
  logic         flush_pay_wr_en;
  logic [4:0]   flush_pay_wr_addr;
  logic [127:0] flush_pay_wr_data;
  logic         flush_ram_wr_en;
  logic [4:0]   flush_ram_wr_addr;
  logic [127:0] flush_ram_wr_data;
  logic         p8_out_rdy_int;
  logic         flush_p1_consume;
  logic         flush_rd_step;
  logic         flush_beat_is_last;
  logic [127:0] flush_rd_word;

  /* verilator lint_off UNUSEDSIGNAL */
  logic [16:0] desc_unused_bits;
  /* verilator lint_on UNUSEDSIGNAL */

  assign desc_unused_bits = {i_tail_desc[31:16], i_tail_desc[2]};

  // Stage-2 local synchronous reset leaf.
  // rtl-quality: allow sequential-block-without-reset -- Stage-2 synchronous reset register
  always_ff @(posedge i_clk) begin
    local_rst_n_q <= i_rst_n;
  end

  assign ctrl_en = rst_released_q && (!i_sw_soft_rst);

  // K-path token index and direct 128b/cyc beat pull control.
  assign k_iss_tok       = hd128_local_q ? {mb_idx_q[1:0], grp_iss_q[4]}
                                         : {mb_idx_q[0], grp_iss_q[4:3]};
  assign k_iss_tok_valid = ({1'b0, k_iss_tok} < tail_valid_cnt_q);
  assign o_tail_k_ready  = ctrl_en && (state_q == S_K_RUN) && (!mb_iss_done_q) &&
                           q_pipe_en && k_iss_tok_valid;

  // Concurrent 2-cycle/128b V-load pull (64b/cyc into 2x 256x32b RAMB18E2, zero XOR crossbar).
  assign v_ld_sub_last  = (v_ld_sub_q == 2'd3);
  assign o_tail_v_ready = ctrl_en && v_load_active_q && (!v_ld_hi_pend_q);
  assign tail_v_fire    = i_tail_v_valid && o_tail_v_ready;

  assign vtb_wr_en   = tail_v_fire || (ctrl_en && v_ld_hi_pend_q);
  assign vtb_wr_addr = {v_ld_beat_q[1:0], v_ld_sub_q, v_ld_hi_pend_q, v_ld_tok_q};
  assign vtb_wr_b0   = v_ld_hi_pend_q ? v_ld_hi64_q[31:0]  : i_tail_v_data[31:0];
  assign vtb_wr_b1   = v_ld_hi_pend_q ? v_ld_hi64_q[63:32] : i_tail_v_data[63:32];

  // Shared 3-stage BFP9 quantizer flow control.
  assign q_pipe_en = (state_q == S_K_RUN)
      ? ((!tail_qk_valid_q) || i_tail_qk_ready)
      : ((!tail_vt_valid_q) || i_tail_vt_ready);

  // Compact 2x RAMB18E2 V-run quad reader (4 dims x 4/8 toks; 1.0 c/dim for <=4 toks!).
  assign vtb_rd_ce     = (state_q == S_V_RUN) && q_pipe_en;
  assign v_rd_issue    = ctrl_en && vtb_rd_ce && (!v_rd_done_q);
  assign v_rd_tok_last = {v_rd_tok8_q, 2'b11};
  assign vtb_rd_addr   = {mb_idx_q[1:0], v_rd_q_q, v_rd_tok_q};

  assign v_r0b_tok_ok = ({1'b0, v_r0b_tok_q} < tail_valid_cnt_q);
  assign v_d0_lane    = v_r0b_tok_ok ? vtb_s2_b0_q[15:0]  : airtllm_pkg::BF16_ZERO;
  assign v_d1_lane    = v_r0b_tok_ok ? vtb_s2_b0_q[31:16] : airtllm_pkg::BF16_ZERO;
  assign v_d2_lane    = v_r0b_tok_ok ? vtb_s2_b1_q[15:0]  : airtllm_pkg::BF16_ZERO;
  assign v_d3_lane    = v_r0b_tok_ok ? vtb_s2_b1_q[31:16] : airtllm_pkg::BF16_ZERO;

  assign v_d0_word = v_rd_tok8_q
      ? {v_d0_lane, v_sh0_q} : {64'd0, v_d0_lane, v_sh0_q[111:64]};
  assign v_d1_word = v_rd_tok8_q
      ? {v_d1_lane, v_sh1_q} : {64'd0, v_d1_lane, v_sh1_q[111:64]};
  assign v_d2_word = v_rd_tok8_q
      ? {v_d2_lane, v_sh2_q} : {64'd0, v_d2_lane, v_sh2_q[111:64]};
  assign v_d3_word = v_rd_tok8_q
      ? {v_d3_lane, v_sh3_q} : {64'd0, v_d3_lane, v_sh3_q[111:64]};

  assign v_quad_done   = v_r0b_valid_q && (v_r0b_tok_q == v_rd_tok_last);
  assign k_quant_fire  = ctrl_en && (state_q == S_K_RUN) && (!mb_iss_done_q) && q_pipe_en &&
                         ((!k_iss_tok_valid) || i_tail_k_valid);
  assign v_quant_fire  = ctrl_en && (state_q == S_V_RUN) && q_pipe_en &&
                         (v_quad_done || (v_emit_rem_q != 2'd0));
  assign quant_in_fire = k_quant_fire || v_quant_fire;

  assign quant_in_bf16 = (state_q == S_V_RUN)
      ? (v_quad_done ? v_d0_word : v_emit1_q)
      : (k_iss_tok_valid ? i_tail_k_data : 128'd0);

  // BFP9 Quantizer Stage 1a: unpack 8xBF16 (DAZ on exp==0) + Level-1 pairwise 8-bit emax.
  always_comb begin
    for (int i = 0; i < 8; i = i + 1) begin
      logic [15:0] b_val;
      b_val        = quant_in_bf16[i * 16 +: 16];
      q_in_sign[i] = b_val[15];
      q_in_exp[i]  = b_val[14:7];
      q_in_m8[i]   = (b_val[14:7] != 8'd0) ? {1'b1, b_val[6:0]} : 8'd0;
    end
    for (int p = 0; p < 4; p = p + 1) begin
      emax_l1[p] = (q_in_exp[2 * p] >= q_in_exp[(2 * p) + 1])
          ? q_in_exp[2 * p] : q_in_exp[(2 * p) + 1];
    end
  end

  // BFP9 Quantizer Stage 1b: Level-2/3 8-bit emax reduction from registered Stage-1a values.
  always_comb begin
    emax_l2[0] = (q_s1a_emax_l1_q[7:0] >= q_s1a_emax_l1_q[15:8])
        ? q_s1a_emax_l1_q[7:0] : q_s1a_emax_l1_q[15:8];
    emax_l2[1] = (q_s1a_emax_l1_q[23:16] >= q_s1a_emax_l1_q[31:24])
        ? q_s1a_emax_l1_q[23:16] : q_s1a_emax_l1_q[31:24];
    q_s1_emax_d = (emax_l2[0] >= emax_l2[1]) ? emax_l2[0] : emax_l2[1];
  end

  // BFP9 Quantizer Stage 2: constant-shift round-half-up + signed 9b negate (zero barrel shift).
  always_comb begin
    q_s2_grp_d[7:0] = q_s1_emax_q;
    for (int i = 0; i < 8; i = i + 1) begin
      logic [7:0] e_i;
      logic [7:0] m_i;
      logic [7:0] sh_i;
      /* verilator lint_off UNUSEDSIGNAL */
      logic [8:0] rnd_sum;
      /* verilator lint_on UNUSEDSIGNAL */
      logic [7:0] mag_i;
      logic [8:0] s9_i;
      e_i     = q_s1_exp_q[i * 8 +: 8];
      m_i     = q_s1_m8_q[i * 8 +: 8];
      sh_i    = q_s1_emax_q - e_i;
      rnd_sum = 9'd0;
      case (sh_i)
        8'd0:    mag_i = m_i;
        8'd1: begin
          rnd_sum = {1'b0, m_i} + 9'd1;
          mag_i   = rnd_sum[8:1];
        end
        8'd2: begin
          rnd_sum = {1'b0, m_i} + 9'd2;
          mag_i   = {1'b0, rnd_sum[8:2]};
        end
        8'd3: begin
          rnd_sum = {1'b0, m_i} + 9'd4;
          mag_i   = {2'd0, rnd_sum[8:3]};
        end
        8'd4: begin
          rnd_sum = {1'b0, m_i} + 9'd8;
          mag_i   = {3'd0, rnd_sum[8:4]};
        end
        8'd5: begin
          rnd_sum = {1'b0, m_i} + 9'd16;
          mag_i   = {4'd0, rnd_sum[8:5]};
        end
        8'd6: begin
          rnd_sum = {1'b0, m_i} + 9'd32;
          mag_i   = {5'd0, rnd_sum[8:6]};
        end
        8'd7: begin
          rnd_sum = {1'b0, m_i} + 9'd64;
          mag_i   = {6'd0, rnd_sum[8:7]};
        end
        8'd8: begin
          rnd_sum = {1'b0, m_i} + 9'd128;
          mag_i   = {7'd0, rnd_sum[8]};
        end
        default: mag_i = 8'd0;
      endcase
      s9_i = q_s1_sign_q[i] ? (9'd0 - {1'b0, mag_i}) : {1'b0, mag_i};
      q_s2_grp_d[8 + (i * 9) +: 9] = s9_i;
    end
  end

  // Extract SoA 1+4 16b header and 64b low-mantissa payload from Stage-2 80b BFP9 group.
  always_comb begin
    s2_hdr16[7:0] = q_s2_grp_q[7:0];
    for (int i = 0; i < 8; i = i + 1) begin
      s2_hdr16[8 + i]      = q_s2_grp_q[16 + (i * 9)];
      s2_pay64[i * 8 +: 8] = q_s2_grp_q[8 + (i * 9) +: 8];
    end
  end

  assign s2_k_tok        = hd128_local_q ? {q_s2_mb_q[1:0], q_s2_g_q[4]}
                                         : {q_s2_mb_q[0], q_s2_g_q[4:3]};
  assign s2_k_pair       = hd128_local_q ? q_s2_g_q[3:1] : {1'b0, q_s2_g_q[2:1]};
  assign s2_mb_last_grp  = q_s2_valid_q && q_pipe_en && (q_s2_g_q == 5'd31);
  assign s2_all_last_grp = s2_mb_last_grp && ((q_s2_mb_q + 3'd1) == total_mbs_q);

  // Unified single-write-port controls for flush_ram (0..3 hdr via 1-cyc defer, 4..19 odd pay).
  assign flush_hdr_arm     = ctrl_en && tail_flush_en_q && q_s2_valid_q && q_pipe_en &&
                             (q_s2_g_q[2:0] == 3'd7);
  assign flush_pay_wr_en   = ctrl_en && tail_flush_en_q && q_s2_valid_q && q_pipe_en &&
                             q_s2_g_q[0];
  assign flush_pay_wr_addr = {1'b0, q_s2_g_q[4:1]} + 5'd4;
  assign flush_pay_wr_data = {s2_pay64, pay_even_q};
  assign flush_ram_wr_en   = ctrl_en && (hdr_wr_pend_q || flush_pay_wr_en);
  assign flush_ram_wr_addr = hdr_wr_pend_q ? {3'd0, hdr_wr_addr_q} : flush_pay_wr_addr;
  assign flush_ram_wr_data = hdr_wr_pend_q ? hdr_wr_data_q         : flush_pay_wr_data;

  // Page-8 micro-block flush read pipeline (4 header beats + 16 payload beats = 20 x 128b).
  assign p8_out_rdy_int     = (!p8_out_valid_q) || m_axis_page8_wr_tready;
  assign flush_p1_consume   = flush_p1_valid_q && p8_out_rdy_int;
  assign flush_rd_step      = ctrl_en && (state_q == S_MB_FLUSH) && (!flush_rd_done_q) &&
                              ((!flush_p1_valid_q) || p8_out_rdy_int);
  assign flush_beat_is_last = flush_is_v_q && ((mb_idx_q + 3'd1) == total_mbs_q) &&
                              (flush_rd_idx_q == FLUSH_BEAT_MAX);
  assign flush_rd_word      = flush_ram[flush_rd_idx_q];

  // Unified hard + soft reset control registers (100% identical register sets).
  always_ff @(posedge i_clk) begin
    if (!local_rst_n_q) begin
      rst_released_q   <= 1'b0;
      state_q          <= S_IDLE;
      mb_idx_q         <= 3'd0;
      grp_iss_q        <= 5'd0;
      mb_iss_done_q    <= 1'b0;
      v_load_active_q  <= 1'b0;
      v_load_done_q    <= 1'b0;
      v_ld_hi_pend_q   <= 1'b0;
      v_ld_tok_q       <= 3'd0;
      v_ld_beat_q      <= 3'd0;
      v_ld_sub_q       <= 2'd0;
      v_rd_q_q         <= 3'd0;
      v_rd_tok_q       <= 3'd0;
      v_rd_done_q      <= 1'b0;
      v_r0_valid_q     <= 1'b0;
      v_r0b_valid_q    <= 1'b0;
      v_emit_rem_q     <= 2'd0;
      v_emit_sub_q     <= 2'd0;
      q_s1a_valid_q    <= 1'b0;
      q_s1_valid_q     <= 1'b0;
      q_s2_valid_q     <= 1'b0;
      hdr_wr_pend_q    <= 1'b0;
      flush_is_v_q     <= 1'b0;
      flush_rd_idx_q   <= 5'd0;
      flush_rd_done_q  <= 1'b0;
      flush_p1_valid_q <= 1'b0;
      flush_p1_last_q  <= 1'b0;
      p8_out_valid_q   <= 1'b0;
      p8_out_last_q    <= 1'b0;
      tail_qk_valid_q  <= 1'b0;
      tail_qk_last_q   <= 1'b0;
      tail_vt_valid_q  <= 1'b0;
      tail_vt_last_q   <= 1'b0;
    end else if (i_sw_soft_rst) begin
      rst_released_q   <= 1'b0;
      state_q          <= S_IDLE;
      mb_idx_q         <= 3'd0;
      grp_iss_q        <= 5'd0;
      mb_iss_done_q    <= 1'b0;
      v_load_active_q  <= 1'b0;
      v_load_done_q    <= 1'b0;
      v_ld_hi_pend_q   <= 1'b0;
      v_ld_tok_q       <= 3'd0;
      v_ld_beat_q      <= 3'd0;
      v_ld_sub_q       <= 2'd0;
      v_rd_q_q         <= 3'd0;
      v_rd_tok_q       <= 3'd0;
      v_rd_done_q      <= 1'b0;
      v_r0_valid_q     <= 1'b0;
      v_r0b_valid_q    <= 1'b0;
      v_emit_rem_q     <= 2'd0;
      v_emit_sub_q     <= 2'd0;
      q_s1a_valid_q    <= 1'b0;
      q_s1_valid_q     <= 1'b0;
      q_s2_valid_q     <= 1'b0;
      hdr_wr_pend_q    <= 1'b0;
      flush_is_v_q     <= 1'b0;
      flush_rd_idx_q   <= 5'd0;
      flush_rd_done_q  <= 1'b0;
      flush_p1_valid_q <= 1'b0;
      flush_p1_last_q  <= 1'b0;
      p8_out_valid_q   <= 1'b0;
      p8_out_last_q    <= 1'b0;
      tail_qk_valid_q  <= 1'b0;
      tail_qk_last_q   <= 1'b0;
      tail_vt_valid_q  <= 1'b0;
      tail_vt_last_q   <= 1'b0;
    end else begin
      rst_released_q <= 1'b1;
      hdr_wr_pend_q  <= flush_hdr_arm;

      // Output valid handshake clears.
      if (tail_qk_valid_q && i_tail_qk_ready) begin
        tail_qk_valid_q <= 1'b0;
      end
      if (tail_vt_valid_q && i_tail_vt_ready) begin
        tail_vt_valid_q <= 1'b0;
      end
      if (p8_out_valid_q && m_axis_page8_wr_tready) begin
        p8_out_valid_q <= 1'b0;
      end

      // Independent concurrent 2-cycle/128b V-load into 2x(256x32b) RAMB18E2 banks.
      if (tail_v_fire) begin
        v_ld_hi_pend_q <= 1'b1;
      end else if (v_ld_hi_pend_q) begin
        v_ld_hi_pend_q <= 1'b0;
        if (v_ld_sub_last) begin
          v_ld_sub_q <= 2'd0;
          if ((v_ld_beat_q + 3'd1) == v_beats_per_tok_q) begin
            v_ld_beat_q <= 3'd0;
            if (({1'b0, v_ld_tok_q} + 4'd1) >= tail_valid_cnt_q) begin
              v_load_active_q <= 1'b0;
              v_load_done_q   <= 1'b1;
            end else begin
              v_ld_tok_q <= v_ld_tok_q + 3'd1;
            end
          end else begin
            v_ld_beat_q <= v_ld_beat_q + 3'd1;
          end
        end else begin
          v_ld_sub_q <= v_ld_sub_q + 2'd1;
        end
      end

      // Quantizer & V-read/emit pipeline advance in lockstep on q_pipe_en.
      if ((state_q == S_K_RUN) || (state_q == S_V_RUN)) begin
        if (q_pipe_en) begin
          v_r0_valid_q  <= v_rd_issue;
          v_r0b_valid_q <= (state_q == S_V_RUN) && v_r0_valid_q;
          if (state_q == S_V_RUN) begin
            if (v_quad_done) begin
              v_emit_rem_q <= 2'd3;
              v_emit_sub_q <= 2'd1;
            end else if (v_emit_rem_q != 2'd0) begin
              v_emit_rem_q <= v_emit_rem_q - 2'd1;
              v_emit_sub_q <= v_emit_sub_q + 2'd1;
            end
          end else begin
            v_emit_rem_q <= 2'd0;
            v_emit_sub_q <= 2'd0;
          end

          q_s1a_valid_q <= quant_in_fire;
          q_s1_valid_q  <= q_s1a_valid_q;
          q_s2_valid_q  <= q_s1_valid_q;
          if (q_s2_valid_q && q_s2_g_q[0]) begin
            if (!q_s2_is_v_q) begin
              tail_qk_valid_q <= 1'b1;
              tail_qk_last_q  <= s2_all_last_grp;
            end else begin
              tail_vt_valid_q <= 1'b1;
              tail_vt_last_q  <= s2_all_last_grp;
            end
          end
        end
      end else begin
        v_r0_valid_q  <= 1'b0;
        v_r0b_valid_q <= 1'b0;
        v_emit_rem_q  <= 2'd0;
        v_emit_sub_q  <= 2'd0;
        q_s1a_valid_q <= 1'b0;
        q_s1_valid_q  <= 1'b0;
        q_s2_valid_q  <= 1'b0;
      end

      case (state_q)
        S_IDLE: begin
          if (i_tail_start) begin
            state_q         <= S_K_RUN;
            mb_idx_q        <= 3'd0;
            grp_iss_q       <= 5'd0;
            mb_iss_done_q   <= 1'b0;
            v_load_active_q <= 1'b1;
            v_load_done_q   <= 1'b0;
            v_ld_hi_pend_q  <= 1'b0;
            v_ld_tok_q      <= 3'd0;
            v_ld_beat_q     <= 3'd0;
            v_ld_sub_q      <= 2'd0;
            v_rd_q_q        <= 3'd0;
            v_rd_tok_q      <= 3'd0;
            v_rd_done_q     <= 1'b0;
          end
        end

        S_K_RUN: begin
          if (k_quant_fire) begin
            if (grp_iss_q == 5'd31) begin
              mb_iss_done_q <= 1'b1;
            end else begin
              grp_iss_q <= grp_iss_q + 5'd1;
            end
          end

          if (s2_mb_last_grp) begin
            grp_iss_q     <= 5'd0;
            mb_iss_done_q <= 1'b0;
            if (tail_flush_en_q) begin
              state_q          <= S_MB_FLUSH;
              flush_is_v_q     <= 1'b0;
              flush_rd_idx_q   <= 5'd0;
              flush_rd_done_q  <= 1'b0;
              flush_p1_valid_q <= 1'b0;
            end else if ((mb_idx_q + 3'd1) == total_mbs_q) begin
              mb_idx_q    <= 3'd0;
              v_rd_q_q    <= 3'd0;
              v_rd_tok_q  <= 3'd0;
              v_rd_done_q <= 1'b0;
              state_q     <= v_load_done_q ? S_V_RUN : S_V_LOAD;
            end else begin
              mb_idx_q <= mb_idx_q + 3'd1;
            end
          end
        end

        S_V_LOAD: begin
          if (v_load_done_q) begin
            state_q       <= S_V_RUN;
            mb_idx_q      <= 3'd0;
            grp_iss_q     <= 5'd0;
            mb_iss_done_q <= 1'b0;
            v_rd_q_q      <= 3'd0;
            v_rd_tok_q    <= 3'd0;
            v_rd_done_q   <= 1'b0;
          end
        end

        S_V_RUN: begin
          if (v_rd_issue) begin
            if (v_rd_tok_q == v_rd_tok_last) begin
              v_rd_tok_q <= 3'd0;
              if (v_rd_q_q == 3'd7) begin
                v_rd_done_q <= 1'b1;
              end else begin
                v_rd_q_q <= v_rd_q_q + 3'd1;
              end
            end else begin
              v_rd_tok_q <= v_rd_tok_q + 3'd1;
            end
          end

          if (s2_mb_last_grp) begin
            v_rd_q_q      <= 3'd0;
            v_rd_tok_q    <= 3'd0;
            v_rd_done_q   <= 1'b0;
            grp_iss_q     <= 5'd0;
            mb_iss_done_q <= 1'b0;
            if (tail_flush_en_q) begin
              state_q          <= S_MB_FLUSH;
              flush_is_v_q     <= 1'b1;
              flush_rd_idx_q   <= 5'd0;
              flush_rd_done_q  <= 1'b0;
              flush_p1_valid_q <= 1'b0;
            end else if ((mb_idx_q + 3'd1) == total_mbs_q) begin
              state_q <= S_IDLE;
            end else begin
              mb_idx_q <= mb_idx_q + 3'd1;
            end
          end
        end

        S_MB_FLUSH: begin
          if (flush_rd_step) begin
            flush_p1_valid_q <= 1'b1;
            flush_p1_last_q  <= flush_beat_is_last;
            if (flush_rd_idx_q == FLUSH_BEAT_MAX) begin
              flush_rd_done_q <= 1'b1;
            end else begin
              flush_rd_idx_q <= flush_rd_idx_q + 5'd1;
            end
          end else if (flush_p1_consume) begin
            flush_p1_valid_q <= 1'b0;
          end

          if (flush_p1_consume) begin
            p8_out_valid_q <= 1'b1;
            p8_out_last_q  <= flush_p1_last_q;
          end

          if (flush_rd_done_q && (!flush_p1_valid_q) &&
              ((!p8_out_valid_q) || m_axis_page8_wr_tready)) begin
            if (!flush_is_v_q) begin
              if ((mb_idx_q + 3'd1) == total_mbs_q) begin
                mb_idx_q      <= 3'd0;
                grp_iss_q     <= 5'd0;
                mb_iss_done_q <= 1'b0;
                v_rd_q_q      <= 3'd0;
                v_rd_tok_q    <= 3'd0;
                v_rd_done_q   <= 1'b0;
                state_q       <= v_load_done_q ? S_V_RUN : S_V_LOAD;
              end else begin
                state_q       <= S_K_RUN;
                mb_idx_q      <= mb_idx_q + 3'd1;
                grp_iss_q     <= 5'd0;
                mb_iss_done_q <= 1'b0;
              end
            end else begin
              if ((mb_idx_q + 3'd1) == total_mbs_q) begin
                state_q <= S_IDLE;
              end else begin
                state_q       <= S_V_RUN;
                mb_idx_q      <= mb_idx_q + 3'd1;
                grp_iss_q     <= 5'd0;
                mb_iss_done_q <= 1'b0;
                v_rd_q_q      <= 3'd0;
                v_rd_tok_q    <= 3'd0;
                v_rd_done_q   <= 1'b0;
              end
            end
          end
        end

        default: begin
          state_q <= S_IDLE;
        end
      endcase
    end
  end

  // Reset-free tile config & datapath: V transpose shift/emit, BFP9 quantizer, and outputs.
  // rtl-quality: allow sequential-block-without-reset -- reset-free tail quant & flush datapath
  always_ff @(posedge i_clk) begin
    hd128_local_q <= i_hd128_en;

    if ((state_q == S_IDLE) && i_tail_start) begin
      tail_tile_last_q   <= i_tail_desc[0];
      tail_tile_first_q  <= i_tail_desc[1];
      tail_flush_en_q    <= i_tail_desc[3];
      tail_valid_cnt_q   <= i_tail_desc[7:4];
      tail_causal_mask_q <= i_tail_desc[15:8];
      total_mbs_q        <= hd128_local_q ? MBS_D128 : MBS_D64;
      v_beats_per_tok_q  <= hd128_local_q ? V_BEATS_D128 : V_BEATS_D64;
      v_rd_tok8_q        <= (i_tail_desc[7:4] > 4'd4);
    end

    if (tail_v_fire) begin
      v_ld_hi64_q <= i_tail_v_data[127:64];
    end

    if (vtb_rd_ce) begin
      if (v_rd_issue) begin
        v_r0_q_q   <= v_rd_q_q;
        v_r0_tok_q <= v_rd_tok_q;
        v_r0_mb_q  <= mb_idx_q;
      end
      if (v_r0_valid_q) begin
        v_r0b_q_q   <= v_r0_q_q;
        v_r0b_tok_q <= v_r0_tok_q;
        v_r0b_mb_q  <= v_r0_mb_q;
      end
      if (v_r0b_valid_q) begin
        v_sh0_q <= {v_d0_lane, v_sh0_q[111:16]};
        v_sh1_q <= {v_d1_lane, v_sh1_q[111:16]};
        v_sh2_q <= {v_d2_lane, v_sh2_q[111:16]};
        v_sh3_q <= {v_d3_lane, v_sh3_q[111:16]};
      end
      if (v_quad_done) begin
        v_emit1_q   <= v_d1_word;
        v_emit2_q   <= v_d2_word;
        v_emit3_q   <= v_d3_word;
        v_emit_q_q  <= v_r0b_q_q;
        v_emit_mb_q <= v_r0b_mb_q;
      end else if (v_emit_rem_q != 2'd0) begin
        v_emit1_q <= v_emit2_q;
        v_emit2_q <= v_emit3_q;
      end
    end

    if (((state_q == S_K_RUN) || (state_q == S_V_RUN)) && q_pipe_en) begin
      if (quant_in_fire) begin
        for (int p = 0; p < 4; p = p + 1) begin
          q_s1a_emax_l1_q[p * 8 +: 8] <= emax_l1[p];
        end
        q_s1a_sign_q <= q_in_sign;
        for (int i = 0; i < 8; i = i + 1) begin
          q_s1a_exp_q[i * 8 +: 8] <= q_in_exp[i];
          q_s1a_m8_q[i * 8 +: 8]  <= q_in_m8[i];
        end
        q_s1a_is_v_q <= (state_q == S_V_RUN);
        q_s1a_mb_q   <= (state_q == S_V_RUN)
            ? (v_quad_done ? v_r0b_mb_q : v_emit_mb_q) : mb_idx_q;
        q_s1a_g_q    <= (state_q == S_V_RUN)
            ? (v_quad_done ? {v_r0b_q_q, 2'd0} : {v_emit_q_q, v_emit_sub_q}) : grp_iss_q;
      end

      if (q_s1a_valid_q) begin
        q_s1_emax_q <= q_s1_emax_d;
        q_s1_sign_q <= q_s1a_sign_q;
        q_s1_exp_q  <= q_s1a_exp_q;
        q_s1_m8_q   <= q_s1a_m8_q;
        q_s1_is_v_q <= q_s1a_is_v_q;
        q_s1_mb_q   <= q_s1a_mb_q;
        q_s1_g_q    <= q_s1a_g_q;
      end

      if (q_s1_valid_q) begin
        q_s2_grp_q  <= q_s2_grp_d;
        q_s2_is_v_q <= q_s1_is_v_q;
        q_s2_mb_q   <= q_s1_mb_q;
        q_s2_g_q    <= q_s1_g_q;
      end

      if (q_s2_valid_q) begin
        if (!q_s2_g_q[0]) begin
          pair_pack_q <= q_s2_grp_q;
        end else if (!q_s2_is_v_q) begin
          tail_qk_data_q <= {q_s2_grp_q, pair_pack_q};
          tail_qk_user_q <= {
            tail_causal_mask_q,
            s2_k_pair,
            s2_k_tok,
            tail_tile_last_q,
            tail_tile_first_q
          };
        end else begin
          tail_vt_data_q <= {q_s2_grp_q, pair_pack_q};
          tail_vt_user_q <= {
            8'd0,
            q_s2_mb_q[1:0],
            q_s2_g_q[4:1],
            tail_tile_last_q,
            tail_tile_first_q
          };
        end

        if (q_s2_g_q[2:0] != 3'd7) begin
          hdr_pack_q <= {s2_hdr16, hdr_pack_q[111:16]};
        end else if (tail_flush_en_q) begin
          hdr_wr_addr_q <= q_s2_g_q[4:3];
          hdr_wr_data_q <= {s2_hdr16, hdr_pack_q};
        end
        if (!q_s2_g_q[0]) begin
          pay_even_q <= s2_pay64;
        end
      end
    end
  end

  // 2 canonical SDP RAMB18E2 blocks (256x32b, DOA_REG=1) for compact V transpose (-6 RAMB18/tile).
  // rtl-quality: allow sequential-block-without-reset -- canonical SDP RAMB18E2 with DOA_REG=1
  always_ff @(posedge i_clk) begin
    if (vtb_wr_en) begin
      vtb_b0_ram[vtb_wr_addr] <= vtb_wr_b0;
    end
    if (vtb_rd_ce) begin
      vtb_s1_b0_q <= vtb_b0_ram[vtb_rd_addr];
      vtb_s2_b0_q <= vtb_s1_b0_q;
    end
  end

  // rtl-quality: allow sequential-block-without-reset -- canonical SDP RAMB18E2 with DOA_REG=1
  always_ff @(posedge i_clk) begin
    if (vtb_wr_en) begin
      vtb_b1_ram[vtb_wr_addr] <= vtb_wr_b1;
    end
    if (vtb_rd_ce) begin
      vtb_s1_b1_q <= vtb_b1_ram[vtb_rd_addr];
      vtb_s2_b1_q <= vtb_s1_b1_q;
    end
  end

  // Isolated single-write-port 32x128b distributed Page-8 flush RAM (zero [Synth 8-4767]).
  // rtl-quality: allow sequential-block-without-reset -- isolated single-write-port flush RAM
  always_ff @(posedge i_clk) begin
    if (flush_ram_wr_en) begin
      flush_ram[flush_ram_wr_addr] <= flush_ram_wr_data;
    end
  end

  // Reset-free 2-stage registered Page-8 flush readout pipeline.
  // rtl-quality: allow sequential-block-without-reset -- reset-free Page-8 flush readout regs
  always_ff @(posedge i_clk) begin
    if (flush_rd_step) begin
      flush_p1_data_q <= flush_rd_word;
    end
    if (flush_p1_consume) begin
      p8_out_data_q <= flush_p1_data_q;
    end
  end

  // Registered outputs.
  assign o_tail_qk_valid_q      = tail_qk_valid_q;
  assign o_tail_qk_data_q       = tail_qk_data_q;
  assign o_tail_qk_user_q       = tail_qk_user_q;
  assign o_tail_qk_last_q       = tail_qk_last_q;
  assign o_tail_vt_valid_q      = tail_vt_valid_q;
  assign o_tail_vt_data_q       = tail_vt_data_q;
  assign o_tail_vt_user_q       = tail_vt_user_q;
  assign o_tail_vt_last_q       = tail_vt_last_q;
  assign m_axis_page8_wr_tvalid = p8_out_valid_q;
  assign m_axis_page8_wr_tdata  = p8_out_data_q;
  assign m_axis_page8_wr_tlast  = p8_out_last_q;
endmodule
