// Behavioral F-Compact 1-lane FA-2 online softmax (0 MUXF8, key-max, 32c l_acc, P_bfp8 quant).
// RTL_STRUCTURE: behavioral
// RTL_CHILD_INSTANCE_SITES: 0
module airtllm_fa2_softmax_core (
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic         i_clk,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic         i_rst_n,
  // 1-cycle static pipe configuration broadcast from u_fa_macro_fsm
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         i_pipe_cfg_valid,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic [95:0]  i_pipe_cfg_word,
  // 128b (4-head FP32) score stream from u_fa2_qk_dot (8 beats/tile)
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         s_axis_qk_score_tvalid,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         s_axis_qk_score_tready,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic [127:0] s_axis_qk_score_tdata,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic [15:0]  s_axis_qk_score_tuser,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         s_axis_qk_score_tlast,
  // F-Compact 1-lane shared u_fp32_pipe Softmax client (96b req -> 64b res)
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         m_axis_math_req_tvalid,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         m_axis_math_req_tready,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [95:0]  m_axis_math_req_tdata,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         m_axis_math_req_tlast,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         s_axis_math_res_tvalid,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         s_axis_math_res_tready,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic [63:0]  s_axis_math_res_tdata,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         s_axis_math_res_tlast,
  // 128b {alpha_fp32, p_bfp8} (+ inv_l beat on tile_last) stream to u_fa2_pv_acc
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         m_axis_p_bfp8_tvalid,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         m_axis_p_bfp8_tready,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [127:0] m_axis_p_bfp8_tdata,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         m_axis_p_bfp8_tlast,
  // Registered distributed memory interfaces to u_sm_mem (2-stage decoupled read)
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         o_sc_wr_en_q,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [3:0]   o_sc_wr_addr_q,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [31:0]  o_sc_wr_h0_q,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [31:0]  o_sc_wr_h1_q,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [31:0]  o_sc_wr_h2_q,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [31:0]  o_sc_wr_h3_q,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [3:0]   o_sc_rd_addr_q,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [1:0]   o_sc_rd_head_q,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic [31:0]  i_sc_rd_val_q,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         o_alpha_wr_en_q,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [3:0]   o_alpha_wr_addr_q,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [31:0]  o_alpha_wr_data_q,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         o_emax_wr_en_q,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [3:0]   o_emax_wr_addr_q,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [7:0]   o_emax_wr_data_q,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         o_p_wr_en_q,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [1:0]   o_p_wr_bank_q,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [1:0]   o_p_wr_head_q,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [2:0]   o_p_wr_tok_q,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [15:0]  o_p_wr_q_q,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [31:0]  o_p_wr_fp_q,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [5:0]   o_pq_rd_addr_q,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic [15:0]  i_pq_even_q,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic [15:0]  i_pq_odd_q,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [3:0]   o_q_meta_rd_addr_q,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic [31:0]  i_q_alpha_q,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic [7:0]   i_q_emax_q,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [6:0]   o_pf_rd_addr_q,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic [31:0]  i_pf_rd_val_q,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [3:0]   o_l_meta_rd_addr_q,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic [31:0]  i_l_alpha_q,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic [31:0]  i_l_tok0_q,
  // Registered 1-lane FP32 operator interfaces to u_sm_ops
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         o_add_valid_q,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [31:0]  o_add_a_q,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [31:0]  o_add_b_q,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic [31:0]  i_add_sum_q,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         o_mul_valid_q,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [31:0]  o_mul_a_q,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [31:0]  o_mul_b_q,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic [31:0]  i_mul_prod_q
);
  localparam bit [1:0]  TAG_ALPHA   = 2'd0;
  localparam bit [1:0]  TAG_P_TOK   = 2'd1;
  localparam bit [1:0]  TAG_RCP     = 2'd2;
  localparam bit [31:0] KEY_NEG_INF = 32'h007F_FFFF;

  typedef enum logic [2:0] {
    S_ISS_IDLE  = 3'd0,
    S_ISS_PREP  = 3'd1,
    S_ISS_ALPHA = 3'd2,
    S_ISS_TOK   = 3'd3,
    S_ISS_RCP   = 3'd4
  } iss_state_e;

  // Stage-2 local synchronous reset leaf (control FFs only).
  (* CLOCK_BUFFER_TYPE = "NONE", equivalent_register_removal = "no",
     shreg_extract = "no", keep = "true" *)
  logic local_rst_n_q;

  logic       rst_released_q;
  logic       cfg_sw_soft_rst_q;
  logic [2:0] cfg_active_heads_q;

  // Score ping-pong bank control.
  logic       sc_wr_bank_q;
  logic [1:0] sc_bank_full_q;
  logic [1:0] sc_bank_rdy_q;
  logic       sc_wr_en_reg_q;
  logic       sc_commit_en_q;
  logic       sc_commit_bank_q;

  // Math issuer 5-state one-hot FSM and p_bank allocation.
  (* fsm_encoding = "one_hot" *)
  iss_state_e iss_state_q;
  iss_state_e iss_state_d;

  logic       sc_rd_bank_q;
  logic [1:0] p_alloc_bank_q;
  logic [3:0] p_bank_alloc_q;
  logic [3:0] p_bank_q_done_q;
  logic [3:0] p_bank_l_done_q;
  logic [1:0] iss_head_q;
  logic [2:0] iss_tok_q;
  (* shreg_extract = "no" *)
  logic [1:0] iss_tok_load_q;
  logic [1:0] iss_rcp_head_q;
  logic       tile_last_hold_q;
  logic       rcp_req_pend_q;
  logic       math_req_vld_q;

  // 2-stage Response collector control (C1 decouples 4:1 bank mask from C2 8:1 tok -> 0 MUXF8).
  logic       c1_vld_q;
  logic       alpha_wr_en_reg_q;
  logic       emax_wr_en_reg_q;
  logic       p_wr_en_reg_q;
  logic       p_tile_done_d1_q;
  logic [1:0] p_tile_done_bank_q;
  logic [3:0] quant_pend_q;
  logic [3:0] lacc_pend_q;
  logic       inv_l_ready_q;

  // Stage D1: 2-stage pipelined P_bfp8 quantizer control (2-cycle decoupled LUTRAM read).
  logic       q_active_q;
  logic [1:0] q_bank_q;
  logic [1:0] q_head_q;
  logic [2:0] q_step_q;
  logic       q_wait_inv_l_q;
  logic       p_out_vld_q;

  // Stage D2: 32-cycle interleaved 1-lane l_new accumulator control (2-cycle LUTRAM read).
  logic       l_prefetch_q;
  logic       l_prefetch2_q;
  logic       l_active_q;
  logic [1:0] l_bank_q;
  logic [4:0] l_step_q;
  (* shreg_extract = "no" *)
  logic [3:0] l_wr_vld_pipe_q;
  (* shreg_extract = "no" *)
  logic [3:0] l_last_pipe_q;
  logic       add_vld_reg_q;
  logic       mul_vld_reg_q;

  // Reset-free datapath registers (packed vectors -> 100% pure FFs in Vivado, 0 LUTRAM).
  (* direct_reset = "no", extract_reset = "no" *)
  logic [3:0]       sc_wr_addr_reg_q;
  (* direct_reset = "no", extract_reset = "no" *)
  logic [31:0]      sc_wr_h0_reg_q;
  (* direct_reset = "no", extract_reset = "no" *)
  logic [31:0]      sc_wr_h1_reg_q;
  (* direct_reset = "no", extract_reset = "no" *)
  logic [31:0]      sc_wr_h2_reg_q;
  (* direct_reset = "no", extract_reset = "no" *)
  logic [31:0]      sc_wr_h3_reg_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [31:0]      sc_wr_key_h0_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [31:0]      sc_wr_key_h1_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [31:0]      sc_wr_key_h2_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [31:0]      sc_wr_key_h3_q;
  (* direct_reset = "no", extract_reset = "no" *)
  logic [3:0]       sc_rd_addr_reg_q;
  (* direct_reset = "no", extract_reset = "no" *)
  logic [1:0]       sc_rd_head_reg_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [1:0]       sc_meta_first_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [1:0]       sc_meta_last_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [1:0][7:0]  sc_meta_cmask_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [3:0][31:0] sc_cur_key_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [3:0][31:0] tile_key_b0_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [3:0][31:0] tile_key_b1_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [3:0][31:0] m_run_key_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [31:0]      iss_alpha_old_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [31:0]      iss_alpha_new_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [31:0]      iss_m_new_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [95:0]      math_req_data_q;
  (* direct_reset = "no", extract_reset = "no" *)
  logic             math_req_last_q;

  // Stage C1 collector capture registers (breaks 32:1 bank*tok mask mux -> 0 MUXF8).
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [1:0]       c1_kind_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [1:0]       c1_bank_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [1:0]       c1_head_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [2:0]       c1_tok_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [31:0]      c1_val_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [7:0]       c1_cmask_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [3:0]       c1_azero4_q;

  // Per-p_bank (4 banks) compact metadata + running collector emax + l_acc state (pure FFs).
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [3:0]       pb_first_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [3:0]       pb_last_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [3:0][7:0]  pb_cmask_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [3:0][3:0]  pb_azero_q;
  (* direct_reset = "no", extract_reset = "no" *)
  logic [7:0]       cur_emax_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [3:0][31:0] l_run_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [3:0][31:0] l_scaled_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [3:0][31:0] inv_l_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [1:0]       l_wr_head_pipe_q [0:3];

  // Registered u_sm_mem write payloads and read addresses (reset-free).
  (* direct_reset = "no", extract_reset = "no" *)
  logic [3:0]       alpha_wr_addr_reg_q;
  (* direct_reset = "no", extract_reset = "no" *)
  logic [31:0]      alpha_wr_data_reg_q;
  (* direct_reset = "no", extract_reset = "no" *)
  logic [3:0]       emax_wr_addr_reg_q;
  (* direct_reset = "no", extract_reset = "no" *)
  logic [7:0]       emax_wr_data_reg_q;
  (* direct_reset = "no", extract_reset = "no" *)
  logic [1:0]       p_wr_bank_reg_q;
  (* direct_reset = "no", extract_reset = "no" *)
  logic [1:0]       p_wr_head_reg_q;
  (* direct_reset = "no", extract_reset = "no" *)
  logic [2:0]       p_wr_tok_reg_q;
  (* direct_reset = "no", extract_reset = "no" *)
  logic [15:0]      p_wr_q_reg_q;
  (* direct_reset = "no", extract_reset = "no" *)
  logic [31:0]      p_wr_fp_reg_q;
  (* direct_reset = "no", extract_reset = "no" *)
  logic [5:0]       pq_rd_addr_reg_q;
  (* direct_reset = "no", extract_reset = "no" *)
  logic [3:0]       q_meta_rd_addr_reg_q;
  (* direct_reset = "no", extract_reset = "no" *)
  logic [6:0]       pf_rd_addr_reg_q;
  (* direct_reset = "no", extract_reset = "no" *)
  logic [3:0]       l_meta_rd_addr_reg_q;

  // Stage D1: 2-stage pipelined P_bfp8 quantizer registers (pre-clamped 4b shift).
  (* direct_reset = "no", extract_reset = "no" *)
  logic             q1_zero_e_q;
  (* direct_reset = "no", extract_reset = "no" *)
  logic             q1_zero_o_q;
  (* direct_reset = "no", extract_reset = "no" *)
  logic [3:0]       q1_sh_e_q;
  (* direct_reset = "no", extract_reset = "no" *)
  logic [3:0]       q1_sh_o_q;
  (* direct_reset = "no", extract_reset = "no" *)
  logic [7:0]       q1_m8_e_q;
  (* direct_reset = "no", extract_reset = "no" *)
  logic [7:0]       q1_m8_o_q;
  (* direct_reset = "no", extract_reset = "no" *)
  logic [47:0]      q2_pack_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [127:0]     p_out_data_q;
  (* direct_reset = "no", extract_reset = "no" *)
  logic             p_out_last_q;

  // Registered isolated 1-lane FP32 operator operands to u_sm_ops (NO keep -> 0 LUT1s).
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [31:0]      add_a_reg_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [31:0]      add_b_reg_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [31:0]      mul_a_reg_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [31:0]      mul_b_reg_q;

  // Combinational helpers.
  logic [1:0]       last_head_idx;
  logic             sc_fire;
  logic [2:0]       sc_tok;
  logic [7:0]       sc_cmask;
  logic             sc_tok_masked;
  logic [31:0]      sc_eff_h0;
  logic [31:0]      sc_eff_h1;
  logic [31:0]      sc_eff_h2;
  logic [31:0]      sc_eff_h3;
  logic             sc_a2_tok0;
  logic [31:0]      sc_next_key_h0;
  logic [31:0]      sc_next_key_h1;
  logic [31:0]      sc_next_key_h2;
  logic [31:0]      sc_next_key_h3;
  logic [31:0]      iss_cur_tile_key;
  logic [31:0]      iss_cur_m_key;
  logic [31:0]      iss_cur_next_key;
  logic [31:0]      iss_cur_m_fp32;
  logic [31:0]      iss_cur_next_fp32;
  logic [1:0]       iss_next_head;
  logic             math_req_ready_int;
  logic             res_fire;
  logic [1:0]       res_kind;
  logic [1:0]       res_bank;
  logic [1:0]       res_head;
  logic [2:0]       res_tok;
  logic [3:0]       c2_slot;
  logic             c2_mask_lo;
  logic             c2_mask_hi;
  logic             c2_masked;
  logic             c2_azero;
  logic [31:0]      c2_alpha_val;
  logic [31:0]      c2_p;
  logic [7:0]       c2_exp;
  logic [7:0]       c2_m8;
  logic [7:0]       c2_emax_next;
  logic             p_out_ready_int;
  logic [7:0]       q1_sh_e_full;
  logic [7:0]       q1_sh_o_full;
  logic [7:0]       q2_u8_even;
  logic [7:0]       q2_u8_odd;
  logic [63:0]      q2_pack_next;
  logic [1:0]       l_sub;
  logic [2:0]       l_grp;
  logic [4:0]       l_step_p3;
  logic [1:0]       l_sub_p3;
  logic [2:0]       l_grp_p3;
  logic [1:0]       l_bank_next;
  logic             l_start_from_idle;
  logic             l_chain_next_tile;
  logic             l_head_active;
  logic             l_mul_cap_en;
  logic [1:0]       l_mul_cap_head;
  logic [31:0]      l_old_val;

  /* verilator lint_off UNUSEDSIGNAL */
  logic [91:0]      cfg_word_unused;
  logic [2:0]       sc_tuser_unused;
  logic             sc_tlast_unused;
  logic [22:0]      res_hi_unused;
  logic             res_tlast_unused;
  /* verilator lint_on UNUSEDSIGNAL */

  assign cfg_word_unused  = {i_pipe_cfg_word[95:51], i_pipe_cfg_word[49:4], i_pipe_cfg_word[0]};
  assign sc_tuser_unused  = s_axis_qk_score_tuser[4:2];
  assign sc_tlast_unused  = s_axis_qk_score_tlast;
  assign res_hi_unused    = {s_axis_math_res_tdata[63:45], s_axis_math_res_tdata[38:35]};
  assign res_tlast_unused = s_axis_math_res_tlast;

  // Stage-2 local synchronous reset register.
  // rtl-quality: allow sequential-block-without-reset -- Stage-2 synchronous reset register
  always_ff @(posedge i_clk) begin
    local_rst_n_q <= i_rst_n;
  end

  // Local 1-stage shadow config latch (never resets running state on mid-pass re-pulse).
  // rtl-quality: allow sequential-block-without-reset -- 1-stage local shadow config latch
  always_ff @(posedge i_clk) begin
    if (!local_rst_n_q) begin
      cfg_sw_soft_rst_q  <= 1'b0;
      cfg_active_heads_q <= 3'd2;
    end else if (i_pipe_cfg_valid) begin
      cfg_sw_soft_rst_q  <= i_pipe_cfg_word[50];
      cfg_active_heads_q <= (i_pipe_cfg_word[3:1] == 3'd0) ? 3'd1 : i_pipe_cfg_word[3:1];
    end else begin
      cfg_sw_soft_rst_q  <= 1'b0;
    end
  end

  // Bijective FTZ IEEE-754 FP32 <-> unsigned sortable key (1 LUT6/bit encode, 1 LUT2/bit decode).
  function automatic logic [31:0] fp32_to_key(input logic [31:0] val_fp32);
    begin
      if (val_fp32[30:23] == 8'd0) begin
        fp32_to_key = 32'h8000_0000;
      end else if (val_fp32[31]) begin
        fp32_to_key = ~val_fp32;
      end else begin
        fp32_to_key = val_fp32 | 32'h8000_0000;
      end
    end
  endfunction

  function automatic logic [31:0] key_to_fp32(input logic [31:0] key_u32);
    begin
      key_to_fp32 = key_u32[31] ? {1'b0, key_u32[30:0]} : (~key_u32);
    end
  endfunction

  // Constant-shift RHU BFP8 unsigned quantizer stage (pre-clamped 4-bit shift, 0-ULP).
  function automatic logic [7:0] bfp8_shift_round(
    input logic       zero_out,
    input logic [3:0] sh_amt,
    input logic [7:0] m8_val
  );
    logic [7:0] shifted_val;
    logic       round_bit;
    begin
      if (zero_out) begin
        shifted_val = 8'd0;
        round_bit   = 1'b0;
      end else begin
        case (sh_amt)
          4'd0: begin
            shifted_val = m8_val;
            round_bit   = 1'b0;
          end
          4'd1: begin
            shifted_val = {1'b0, m8_val[7:1]};
            round_bit   = m8_val[0];
          end
          4'd2: begin
            shifted_val = {2'd0, m8_val[7:2]};
            round_bit   = m8_val[1];
          end
          4'd3: begin
            shifted_val = {3'd0, m8_val[7:3]};
            round_bit   = m8_val[2];
          end
          4'd4: begin
            shifted_val = {4'd0, m8_val[7:4]};
            round_bit   = m8_val[3];
          end
          4'd5: begin
            shifted_val = {5'd0, m8_val[7:5]};
            round_bit   = m8_val[4];
          end
          4'd6: begin
            shifted_val = {6'd0, m8_val[7:6]};
            round_bit   = m8_val[5];
          end
          4'd7: begin
            shifted_val = {7'd0, m8_val[7]};
            round_bit   = m8_val[6];
          end
          default: begin
            shifted_val = 8'd0;
            round_bit   = m8_val[7];
          end
        endcase
      end
      bfp8_shift_round = shifted_val + {7'd0, round_bit};
    end
  endfunction

  always_comb begin
    case (cfg_active_heads_q)
      3'd1:    last_head_idx = 2'd0;
      3'd2:    last_head_idx = 2'd1;
      3'd3:    last_head_idx = 2'd2;
      default: last_head_idx = 2'd3;
    endcase
  end

  // Stage A1: Score ingest handshakes, causal masking, and 1-time sortable key conversion.
  assign s_axis_qk_score_tready = rst_released_q && (!cfg_sw_soft_rst_q) &&
      (!sc_bank_full_q[sc_wr_bank_q]);
  assign sc_fire       = s_axis_qk_score_tvalid && s_axis_qk_score_tready;
  assign sc_tok        = s_axis_qk_score_tuser[7:5];
  assign sc_cmask      = s_axis_qk_score_tuser[15:8];
  assign sc_tok_masked = sc_cmask[sc_tok];
  assign sc_eff_h0     = sc_tok_masked ? airtllm_pkg::FP32_NEG_INF : s_axis_qk_score_tdata[31:0];
  assign sc_eff_h1     = sc_tok_masked ? airtllm_pkg::FP32_NEG_INF : s_axis_qk_score_tdata[63:32];
  assign sc_eff_h2     = sc_tok_masked ? airtllm_pkg::FP32_NEG_INF : s_axis_qk_score_tdata[95:64];
  assign sc_eff_h3     = sc_tok_masked ? airtllm_pkg::FP32_NEG_INF : s_axis_qk_score_tdata[127:96];

  // Stage A2: Pipelined pure unsigned 32-bit key max on registered sc_wr_key_h0..3_q.
  assign sc_a2_tok0     = (sc_wr_addr_reg_q[2:0] == 3'd0);
  assign sc_next_key_h0 = (sc_a2_tok0 || (sc_wr_key_h0_q > sc_cur_key_q[0])) ?
      sc_wr_key_h0_q : sc_cur_key_q[0];
  assign sc_next_key_h1 = (sc_a2_tok0 || (sc_wr_key_h1_q > sc_cur_key_q[1])) ?
      sc_wr_key_h1_q : sc_cur_key_q[1];
  assign sc_next_key_h2 = (sc_a2_tok0 || (sc_wr_key_h2_q > sc_cur_key_q[2])) ?
      sc_wr_key_h2_q : sc_cur_key_q[2];
  assign sc_next_key_h3 = (sc_a2_tok0 || (sc_wr_key_h3_q > sc_cur_key_q[3])) ?
      sc_wr_key_h3_q : sc_cur_key_q[3];

  // Stage B: 1-head-at-a-time online running max (1 single 32b unsigned comparator).
  assign iss_cur_tile_key  = sc_rd_bank_q ? tile_key_b1_q[iss_head_q] : tile_key_b0_q[iss_head_q];
  assign iss_cur_m_key     = m_run_key_q[iss_head_q];
  assign iss_cur_next_key  = (sc_meta_first_q[sc_rd_bank_q] ||
      (iss_cur_tile_key > iss_cur_m_key)) ? iss_cur_tile_key : iss_cur_m_key;
  assign iss_cur_m_fp32    = key_to_fp32(iss_cur_m_key);
  assign iss_cur_next_fp32 = key_to_fp32(iss_cur_next_key);

  assign iss_next_head      = iss_head_q + 2'd1;
  assign math_req_ready_int = (!math_req_vld_q) || m_axis_math_req_tready;

  always_comb begin
    iss_state_d = iss_state_q;
    case (iss_state_q)
      S_ISS_IDLE: begin
        if (rcp_req_pend_q) begin
          iss_state_d = S_ISS_RCP;
        end else if ((!tile_last_hold_q) && sc_bank_rdy_q[sc_rd_bank_q] &&
            (!p_bank_alloc_q[p_alloc_bank_q])) begin
          iss_state_d = S_ISS_PREP;
        end
      end

      S_ISS_PREP: begin
        iss_state_d = S_ISS_ALPHA;
      end

      S_ISS_ALPHA: begin
        if (math_req_ready_int) begin
          iss_state_d = S_ISS_TOK;
        end
      end

      S_ISS_TOK: begin
        if ((iss_tok_load_q == 2'd2) && math_req_ready_int && (iss_tok_q == 3'd7)) begin
          iss_state_d = (iss_head_q == last_head_idx) ? S_ISS_IDLE : S_ISS_PREP;
        end
      end

      S_ISS_RCP: begin
        if (math_req_ready_int && (iss_rcp_head_q == last_head_idx)) begin
          iss_state_d = S_ISS_IDLE;
        end
      end

      default: begin
        iss_state_d = S_ISS_IDLE;
      end
    endcase
  end

  // Stage C1: capture math response & 4:1 bank mask (Stage C2 applies 8:1 tok -> 0 MUXF8).
  assign s_axis_math_res_tready = rst_released_q && (!cfg_sw_soft_rst_q);
  assign res_fire  = s_axis_math_res_tvalid && s_axis_math_res_tready;
  assign res_kind  = s_axis_math_res_tdata[44:43];
  assign res_bank  = s_axis_math_res_tdata[42:41];
  assign res_head  = s_axis_math_res_tdata[40:39];
  assign res_tok   = s_axis_math_res_tdata[34:32];

  // Stage C2: 2-level nibble decode on registered 8b c1_cmask_q (0 MUXF8) + m8 round + emax.
  assign c2_slot      = {c1_bank_q, c1_head_q};
  assign c2_mask_lo   = c1_cmask_q[{1'b0, c1_tok_q[1:0]}];
  assign c2_mask_hi   = c1_cmask_q[{1'b1, c1_tok_q[1:0]}];
  assign c2_masked    = c1_tok_q[2] ? c2_mask_hi : c2_mask_lo;
  assign c2_azero     = c1_azero4_q[c1_head_q];
  assign c2_alpha_val = c2_azero ? airtllm_pkg::FP32_ZERO : c1_val_q;
  assign c2_p         = (c2_masked || (c1_val_q[30:23] == 8'd0)) ?
      airtllm_pkg::FP32_ZERO : c1_val_q;
  assign c2_exp       = c2_p[30:23];
  assign c2_m8        = (c2_exp == 8'd0) ? 8'd0 :
      (((c2_p[22:16] == 7'h7F) && c2_p[15]) ? 8'd255 :
      ({1'b1, c2_p[22:16]} + {7'd0, c2_p[15]}));

  always_comb begin
    if (c1_tok_q == 3'd0) begin
      c2_emax_next = c2_exp;
    end else if (c2_exp > cur_emax_q) begin
      c2_emax_next = c2_exp;
    end else begin
      c2_emax_next = cur_emax_q;
    end
  end

  // Stage D1: Pipelined P_bfp8 quantizer intermediates.
  assign p_out_ready_int = (!p_out_vld_q) || m_axis_p_bfp8_tready;
  assign q1_sh_e_full    = i_q_emax_q - i_pq_even_q[15:8];
  assign q1_sh_o_full    = i_q_emax_q - i_pq_odd_q[15:8];
  assign q2_u8_even      = bfp8_shift_round(q1_zero_e_q, q1_sh_e_q, q1_m8_e_q);
  assign q2_u8_odd       = bfp8_shift_round(q1_zero_o_q, q1_sh_o_q, q1_m8_o_q);
  assign q2_pack_next    = {q2_u8_odd, q2_u8_even, q2_pack_q};

  // Stage D2: 32-cycle interleaved 1-lane l_new accumulator intermediates (2c LUTRAM read).
  assign l_sub             = l_step_q[1:0];
  assign l_grp             = l_step_q[4:2];
  assign l_step_p3         = l_step_q + 5'd3;
  assign l_sub_p3          = l_step_p3[1:0];
  assign l_grp_p3          = l_step_p3[4:2];
  assign l_bank_next       = l_bank_q + 2'd1;
  assign l_start_from_idle = (!l_active_q) && (!l_prefetch_q) && (!l_prefetch2_q) &&
      lacc_pend_q[l_bank_q];
  assign l_chain_next_tile = l_active_q && (l_step_q == 5'd31) && lacc_pend_q[l_bank_next];
  assign l_head_active     = ({1'b0, l_sub} < cfg_active_heads_q);
  assign l_mul_cap_en      = l_active_q && (l_step_q >= 5'd3) && (l_step_q < 5'd7);
  assign l_mul_cap_head    = l_step_q[1:0] + 2'd1;

  always_comb begin
    if (pb_first_q[l_bank_q]) begin
      l_old_val = airtllm_pkg::FP32_ZERO;
    end else if (l_wr_vld_pipe_q[3] && (l_wr_head_pipe_q[3] == l_sub)) begin
      l_old_val = i_add_sum_q;
    end else begin
      l_old_val = l_run_q[l_sub];
    end
  end

  // Control registers on Stage-2 local_rst_n_q (separate synchronous software soft reset).
  always_ff @(posedge i_clk) begin
    if (!local_rst_n_q) begin
      rst_released_q     <= 1'b0;
      sc_wr_bank_q       <= 1'b0;
      sc_bank_full_q     <= 2'b00;
      sc_bank_rdy_q      <= 2'b00;
      sc_wr_en_reg_q     <= 1'b0;
      sc_commit_en_q     <= 1'b0;
      sc_commit_bank_q   <= 1'b0;
      iss_state_q        <= S_ISS_IDLE;
      sc_rd_bank_q       <= 1'b0;
      p_alloc_bank_q     <= 2'd0;
      p_bank_alloc_q     <= 4'b0000;
      p_bank_q_done_q    <= 4'b0000;
      p_bank_l_done_q    <= 4'b0000;
      iss_head_q         <= 2'd0;
      iss_tok_q          <= 3'd0;
      iss_tok_load_q     <= 2'd0;
      iss_rcp_head_q     <= 2'd0;
      tile_last_hold_q   <= 1'b0;
      rcp_req_pend_q     <= 1'b0;
      math_req_vld_q     <= 1'b0;
      c1_vld_q           <= 1'b0;
      alpha_wr_en_reg_q  <= 1'b0;
      emax_wr_en_reg_q   <= 1'b0;
      p_wr_en_reg_q      <= 1'b0;
      p_tile_done_d1_q   <= 1'b0;
      p_tile_done_bank_q <= 2'd0;
      quant_pend_q       <= 4'b0000;
      lacc_pend_q        <= 4'b0000;
      inv_l_ready_q      <= 1'b0;
      q_active_q         <= 1'b0;
      q_bank_q           <= 2'd0;
      q_head_q           <= 2'd0;
      q_step_q           <= 3'd0;
      q_wait_inv_l_q     <= 1'b0;
      p_out_vld_q        <= 1'b0;
      l_prefetch_q       <= 1'b0;
      l_prefetch2_q      <= 1'b0;
      l_active_q         <= 1'b0;
      l_bank_q           <= 2'd0;
      l_step_q           <= 5'd0;
      l_wr_vld_pipe_q    <= 4'd0;
      l_last_pipe_q      <= 4'd0;
      add_vld_reg_q      <= 1'b0;
      mul_vld_reg_q      <= 1'b0;
    end else if (cfg_sw_soft_rst_q) begin
      rst_released_q     <= 1'b0;
      sc_wr_bank_q       <= 1'b0;
      sc_bank_full_q     <= 2'b00;
      sc_bank_rdy_q      <= 2'b00;
      sc_wr_en_reg_q     <= 1'b0;
      sc_commit_en_q     <= 1'b0;
      sc_commit_bank_q   <= 1'b0;
      iss_state_q        <= S_ISS_IDLE;
      sc_rd_bank_q       <= 1'b0;
      p_alloc_bank_q     <= 2'd0;
      p_bank_alloc_q     <= 4'b0000;
      p_bank_q_done_q    <= 4'b0000;
      p_bank_l_done_q    <= 4'b0000;
      iss_head_q         <= 2'd0;
      iss_tok_q          <= 3'd0;
      iss_tok_load_q     <= 2'd0;
      iss_rcp_head_q     <= 2'd0;
      tile_last_hold_q   <= 1'b0;
      rcp_req_pend_q     <= 1'b0;
      math_req_vld_q     <= 1'b0;
      c1_vld_q           <= 1'b0;
      alpha_wr_en_reg_q  <= 1'b0;
      emax_wr_en_reg_q   <= 1'b0;
      p_wr_en_reg_q      <= 1'b0;
      p_tile_done_d1_q   <= 1'b0;
      p_tile_done_bank_q <= 2'd0;
      quant_pend_q       <= 4'b0000;
      lacc_pend_q        <= 4'b0000;
      inv_l_ready_q      <= 1'b0;
      q_active_q         <= 1'b0;
      q_bank_q           <= 2'd0;
      q_head_q           <= 2'd0;
      q_step_q           <= 3'd0;
      q_wait_inv_l_q     <= 1'b0;
      p_out_vld_q        <= 1'b0;
      l_prefetch_q       <= 1'b0;
      l_prefetch2_q      <= 1'b0;
      l_active_q         <= 1'b0;
      l_bank_q           <= 2'd0;
      l_step_q           <= 5'd0;
      l_wr_vld_pipe_q    <= 4'd0;
      l_last_pipe_q      <= 4'd0;
      add_vld_reg_q      <= 1'b0;
      mul_vld_reg_q      <= 1'b0;
    end else begin
      rst_released_q    <= 1'b1;
      sc_wr_en_reg_q    <= sc_fire;
      sc_commit_en_q    <= sc_fire && (sc_tok == 3'd7);
      sc_commit_bank_q  <= sc_wr_bank_q;
      iss_state_q       <= iss_state_d;
      c1_vld_q          <= res_fire;
      alpha_wr_en_reg_q <= c1_vld_q && (c1_kind_q == TAG_ALPHA);
      emax_wr_en_reg_q  <= c1_vld_q && (c1_kind_q == TAG_P_TOK) && (c1_tok_q == 3'd7);
      p_wr_en_reg_q     <= c1_vld_q && (c1_kind_q == TAG_P_TOK);
      p_tile_done_d1_q  <= c1_vld_q && (c1_kind_q == TAG_P_TOK) &&
          (c1_tok_q == 3'd7) && (c1_head_q == last_head_idx);
      if (c1_vld_q && (c1_kind_q == TAG_P_TOK)) begin
        p_tile_done_bank_q <= c1_bank_q;
      end

      // Stage A: commit full score bank 1 cycle after final write so LUTRAM & tile_key settle.
      if (sc_fire && (sc_tok == 3'd7)) begin
        sc_bank_full_q[sc_wr_bank_q] <= 1'b1;
        sc_wr_bank_q                 <= ~sc_wr_bank_q;
      end
      if (sc_commit_en_q) begin
        sc_bank_rdy_q[sc_commit_bank_q] <= 1'b1;
      end

      // Math request output valid clear on handshake.
      if (math_req_vld_q && m_axis_math_req_tready) begin
        math_req_vld_q <= 1'b0;
      end

      // Stage B: 1-lane head-major issue FSM control (2-stage decoupled u_sm_mem).
      case (iss_state_q)
        S_ISS_IDLE: begin
          iss_head_q     <= 2'd0;
          iss_tok_q      <= 3'd0;
          iss_tok_load_q <= 2'd0;
          iss_rcp_head_q <= 2'd0;
          if ((!rcp_req_pend_q) && (!tile_last_hold_q) && sc_bank_rdy_q[sc_rd_bank_q] &&
              (!p_bank_alloc_q[p_alloc_bank_q])) begin
            p_bank_alloc_q[p_alloc_bank_q]  <= 1'b1;
            p_bank_q_done_q[p_alloc_bank_q] <= 1'b0;
            p_bank_l_done_q[p_alloc_bank_q] <= 1'b0;
          end
        end

        S_ISS_PREP: begin
          iss_tok_q      <= 3'd0;
          iss_tok_load_q <= 2'd0;
        end

        S_ISS_ALPHA: begin
          if (math_req_ready_int) begin
            math_req_vld_q <= 1'b1;
            iss_tok_q      <= 3'd0;
            // 2c u_sm_mem: tok0 entered Stage-1 on this edge -> 1 load cycle to Stage-2.
            iss_tok_load_q <= 2'd1;
          end
        end

        S_ISS_TOK: begin
          if (iss_tok_load_q != 2'd2) begin
            iss_tok_load_q <= iss_tok_load_q + 2'd1;
          end else if (math_req_ready_int) begin
            math_req_vld_q <= 1'b1;
            if (iss_tok_q == 3'd7) begin
              iss_tok_q      <= 3'd0;
              iss_tok_load_q <= 2'd0;
              if (iss_head_q == last_head_idx) begin
                sc_bank_full_q[sc_rd_bank_q] <= 1'b0;
                sc_bank_rdy_q[sc_rd_bank_q]  <= 1'b0;
                sc_rd_bank_q                 <= ~sc_rd_bank_q;
                p_alloc_bank_q               <= p_alloc_bank_q + 2'd1;
                if (sc_meta_last_q[sc_rd_bank_q]) begin
                  tile_last_hold_q <= 1'b1;
                end
              end else begin
                iss_head_q <= iss_next_head;
              end
            end else begin
              iss_tok_q <= iss_tok_q + 3'd1;
            end
          end else begin
            // Downstream stalled: rewind 2-stage LUTRAM prefetch cleanly to current token.
            iss_tok_load_q <= 2'd0;
          end
        end

        S_ISS_RCP: begin
          if (math_req_ready_int) begin
            math_req_vld_q <= 1'b1;
            if (iss_rcp_head_q == last_head_idx) begin
              rcp_req_pend_q <= 1'b0;
            end else begin
              iss_rcp_head_q <= iss_rcp_head_q + 2'd1;
            end
          end
        end

        default: begin
          iss_tok_load_q <= 2'd0;
        end
      endcase

      // Stage C2: release collected p_bank to Stage D1 (quant) and Stage D2 (l_acc).
      if (p_tile_done_d1_q) begin
        quant_pend_q[p_tile_done_bank_q] <= 1'b1;
        lacc_pend_q[p_tile_done_bank_q]  <= 1'b1;
      end
      if (c1_vld_q && (c1_kind_q == TAG_RCP) && (c1_head_q == last_head_idx)) begin
        inv_l_ready_q <= 1'b1;
      end

      // Stage D1: P_bfp8 output handshake & 2-stage quantizer sequencing (2c LUTRAM read).
      if (p_out_vld_q && m_axis_p_bfp8_tready) begin
        p_out_vld_q <= 1'b0;
      end

      if (q_wait_inv_l_q) begin
        if (inv_l_ready_q && p_out_ready_int) begin
          p_out_vld_q      <= 1'b1;
          inv_l_ready_q    <= 1'b0;
          q_wait_inv_l_q   <= 1'b0;
          tile_last_hold_q <= 1'b0;
        end
      end else if (!q_active_q) begin
        if (quant_pend_q[q_bank_q] && p_out_ready_int) begin
          q_active_q <= 1'b1;
          q_step_q   <= 3'd0;
        end
      end else begin
        if (q_step_q == 3'd6) begin
          p_out_vld_q <= 1'b1;
          q_active_q  <= 1'b0;
          if (q_head_q == last_head_idx) begin
            q_head_q                  <= 2'd0;
            quant_pend_q[q_bank_q]    <= 1'b0;
            p_bank_q_done_q[q_bank_q] <= 1'b1;
            q_bank_q                  <= q_bank_q + 2'd1;
            if (pb_last_q[q_bank_q]) begin
              q_wait_inv_l_q <= 1'b1;
            end
          end else begin
            q_head_q <= q_head_q + 2'd1;
          end
        end else begin
          q_step_q <= q_step_q + 3'd1;
        end
      end

      // Stage D2: 32-cycle interleaved 1-lane l_new accumulator control (2c LUTRAM read).
      add_vld_reg_q   <= 1'b0;
      mul_vld_reg_q   <= 1'b0;
      l_wr_vld_pipe_q <= {l_wr_vld_pipe_q[2:0], 1'b0};
      l_last_pipe_q   <= {l_last_pipe_q[2:0], 1'b0};

      if (l_start_from_idle) begin
        l_prefetch_q <= 1'b1;
      end else if (l_prefetch_q) begin
        l_prefetch_q  <= 1'b0;
        l_prefetch2_q <= 1'b1;
      end else if (l_prefetch2_q) begin
        l_prefetch2_q <= 1'b0;
        l_active_q    <= 1'b1;
        l_step_q      <= 5'd0;
      end else if (l_active_q) begin
        add_vld_reg_q <= l_head_active;
        if (l_grp == 3'd0) begin
          mul_vld_reg_q <= l_head_active;
        end
        if (l_grp == 3'd7) begin
          l_wr_vld_pipe_q[0] <= l_head_active;
          if (l_sub == last_head_idx) begin
            l_last_pipe_q[0] <= pb_last_q[l_bank_q];
          end
        end

        if (l_step_q == 5'd31) begin
          lacc_pend_q[l_bank_q]     <= 1'b0;
          p_bank_l_done_q[l_bank_q] <= 1'b1;
          l_bank_q                  <= l_bank_next;
          l_step_q                  <= 5'd0;
          l_active_q                <= l_chain_next_tile;
        end else begin
          l_step_q <= l_step_q + 5'd1;
        end
      end

      if (l_last_pipe_q[3]) begin
        rcp_req_pend_q <= 1'b1;
      end

      // Free p_bank once both quantizer and l_acc have finished reading it.
      for (int b = 0; b < 4; b = b + 1) begin
        if (p_bank_alloc_q[b] && p_bank_q_done_q[b] && p_bank_l_done_q[b]) begin
          p_bank_alloc_q[b] <= 1'b0;
        end
      end
    end
  end

  // Reset-free datapath: score ingest max, math req builder, collector, quantizer, and l_acc.
  // rtl-quality: allow sequential-block-without-reset -- reset-free Softmax datapath registers
  always_ff @(posedge i_clk) begin
    // Stage A1: capture masked scores and pre-encoded sortable keys.
    if (sc_fire) begin
      sc_wr_addr_reg_q <= {sc_wr_bank_q, sc_tok};
      sc_wr_h0_reg_q   <= sc_eff_h0;
      sc_wr_h1_reg_q   <= sc_eff_h1;
      sc_wr_h2_reg_q   <= sc_eff_h2;
      sc_wr_h3_reg_q   <= sc_eff_h3;
      sc_wr_key_h0_q   <= fp32_to_key(sc_eff_h0);
      sc_wr_key_h1_q   <= fp32_to_key(sc_eff_h1);
      sc_wr_key_h2_q   <= fp32_to_key(sc_eff_h2);
      sc_wr_key_h3_q   <= fp32_to_key(sc_eff_h3);
      if (sc_tok == 3'd0) begin
        sc_meta_first_q[sc_wr_bank_q] <= s_axis_qk_score_tuser[0];
        sc_meta_last_q[sc_wr_bank_q]  <= s_axis_qk_score_tuser[1];
        sc_meta_cmask_q[sc_wr_bank_q] <= sc_cmask;
      end
    end

    // Stage A2: pipelined pure unsigned 32-bit key max on registered sc_wr_key_h0..3_q.
    if (sc_wr_en_reg_q) begin
      sc_cur_key_q[0] <= sc_next_key_h0;
      sc_cur_key_q[1] <= sc_next_key_h1;
      sc_cur_key_q[2] <= sc_next_key_h2;
      sc_cur_key_q[3] <= sc_next_key_h3;
      if (sc_wr_addr_reg_q[2:0] == 3'd7) begin
        if (!sc_wr_addr_reg_q[3]) begin
          tile_key_b0_q[0] <= sc_next_key_h0;
          tile_key_b0_q[1] <= sc_next_key_h1;
          tile_key_b0_q[2] <= sc_next_key_h2;
          tile_key_b0_q[3] <= sc_next_key_h3;
        end else begin
          tile_key_b1_q[0] <= sc_next_key_h0;
          tile_key_b1_q[1] <= sc_next_key_h1;
          tile_key_b1_q[2] <= sc_next_key_h2;
          tile_key_b1_q[3] <= sc_next_key_h3;
        end
      end
    end

    // Stage B: 1-head-at-a-time m_new prep and scalar 96b math request builder (2c u_sm_mem).
    if (iss_state_q == S_ISS_PREP) begin
      if (iss_head_q == 2'd0) begin
        pb_first_q[p_alloc_bank_q] <= sc_meta_first_q[sc_rd_bank_q];
        pb_last_q[p_alloc_bank_q]  <= sc_meta_last_q[sc_rd_bank_q];
        pb_cmask_q[p_alloc_bank_q] <= sc_meta_cmask_q[sc_rd_bank_q];
      end
      sc_rd_addr_reg_q        <= {sc_rd_bank_q, 3'd0};
      sc_rd_head_reg_q        <= iss_head_q;
      iss_m_new_q             <= iss_cur_next_fp32;
      m_run_key_q[iss_head_q] <= iss_cur_next_key;
      if (sc_meta_first_q[sc_rd_bank_q] || (iss_cur_m_key == KEY_NEG_INF)) begin
        iss_alpha_old_q                        <= airtllm_pkg::FP32_ZERO;
        iss_alpha_new_q                        <= airtllm_pkg::FP32_ZERO;
        pb_azero_q[p_alloc_bank_q][iss_head_q] <= 1'b1;
      end else begin
        iss_alpha_old_q                        <= iss_cur_m_fp32;
        iss_alpha_new_q                        <= iss_cur_next_fp32;
        pb_azero_q[p_alloc_bank_q][iss_head_q] <= 1'b0;
      end
    end else if ((iss_state_q == S_ISS_ALPHA) && math_req_ready_int) begin
      sc_rd_addr_reg_q <= {sc_rd_bank_q, 3'd1};
      sc_rd_head_reg_q <= iss_head_q;
      math_req_last_q  <= 1'b0;
      math_req_data_q  <= {
        iss_alpha_new_q, iss_alpha_old_q, 16'd0,
        TAG_ALPHA, p_alloc_bank_q, iss_head_q, 4'd0, 3'd0, airtllm_pkg::MATH_OP_SUB_SCALE
      };
    end else if (iss_state_q == S_ISS_TOK) begin
      if (iss_tok_load_q == 2'd0) begin
        sc_rd_addr_reg_q <= {sc_rd_bank_q, (iss_tok_q + 3'd1)};
        sc_rd_head_reg_q <= iss_head_q;
      end else if (iss_tok_load_q == 2'd1) begin
        sc_rd_addr_reg_q <= {sc_rd_bank_q, (iss_tok_q + 3'd2)};
        sc_rd_head_reg_q <= iss_head_q;
      end else if (math_req_ready_int) begin
        if (iss_tok_q < 3'd5) begin
          sc_rd_addr_reg_q <= {sc_rd_bank_q, (iss_tok_q + 3'd3)};
          sc_rd_head_reg_q <= iss_head_q;
        end
        math_req_last_q <= (iss_tok_q == 3'd7) && (iss_head_q == last_head_idx);
        math_req_data_q <= {
          iss_m_new_q, i_sc_rd_val_q, 16'd0,
          TAG_P_TOK, p_alloc_bank_q, iss_head_q, 4'd0, iss_tok_q, airtllm_pkg::MATH_OP_SUB_SCALE
        };
      end else begin
        sc_rd_addr_reg_q <= {sc_rd_bank_q, iss_tok_q};
        sc_rd_head_reg_q <= iss_head_q;
      end
    end else if ((iss_state_q == S_ISS_RCP) && math_req_ready_int) begin
      math_req_data_q <= {
        32'd0, l_run_q[iss_rcp_head_q], 16'd0,
        TAG_RCP, 2'd0, iss_rcp_head_q, 4'd0, 3'd0, airtllm_pkg::MATH_OP_RCP
      };
      math_req_last_q <= (iss_rcp_head_q == last_head_idx);
    end

    // Stage C1: register incoming math response and 4:1 bank mask (decouples from tok mux).
    if (res_fire) begin
      c1_kind_q   <= res_kind;
      c1_bank_q   <= res_bank;
      c1_head_q   <= res_head;
      c1_tok_q    <= res_tok;
      c1_val_q    <= s_axis_math_res_tdata[31:0];
      c1_cmask_q  <= pb_cmask_q[res_bank];
      c1_azero4_q <= pb_azero_q[res_bank];
    end

    // Stage C2: collect 1-lane math responses into u_sm_mem, running cur_emax_q, and inv_l.
    if (c1_vld_q) begin
      if (c1_kind_q == TAG_ALPHA) begin
        alpha_wr_addr_reg_q <= c2_slot;
        alpha_wr_data_reg_q <= c2_alpha_val;
      end else if (c1_kind_q == TAG_P_TOK) begin
        p_wr_bank_reg_q <= c1_bank_q;
        p_wr_head_reg_q <= c1_head_q;
        p_wr_tok_reg_q  <= c1_tok_q;
        p_wr_q_reg_q    <= {c2_exp, c2_m8};
        p_wr_fp_reg_q   <= c2_p;
        cur_emax_q      <= c2_emax_next;
        if (c1_tok_q == 3'd7) begin
          emax_wr_addr_reg_q <= c2_slot;
          emax_wr_data_reg_q <= c2_emax_next;
        end
      end else if (c1_kind_q == TAG_RCP) begin
        inv_l_q[c1_head_q] <= c1_val_q;
      end
    end

    // Stage D1: 2-stage pipelined P_bfp8 quantizer (aligned to 2-cycle decoupled u_sm_mem).
    if (q_wait_inv_l_q) begin
      if (inv_l_ready_q && p_out_ready_int) begin
        p_out_data_q <= {inv_l_q[3], inv_l_q[2], inv_l_q[1], inv_l_q[0]};
        p_out_last_q <= 1'b1;
      end
    end else if (!q_active_q) begin
      if (quant_pend_q[q_bank_q] && p_out_ready_int) begin
        pq_rd_addr_reg_q     <= {q_bank_q, q_head_q, 2'd0};
        q_meta_rd_addr_reg_q <= {q_bank_q, q_head_q};
      end
    end else begin
      // Issue RAM read addresses for pairs 1..3 during steps 0..2.
      if (q_step_q < 3'd3) begin
        pq_rd_addr_reg_q <= {q_bank_q, q_head_q, (q_step_q[1:0] + 2'd1)};
      end
      // Stage Q1 (steps 2..5): register clamped 4b shift and zero flag after 2c u_sm_mem.
      if ((q_step_q >= 3'd2) && (q_step_q < 3'd6)) begin
        q1_zero_e_q <= (i_pq_even_q[15:8] == 8'd0) || (q1_sh_e_full >= 8'd9);
        q1_zero_o_q <= (i_pq_odd_q[15:8] == 8'd0) || (q1_sh_o_full >= 8'd9);
        q1_sh_e_q   <= q1_sh_e_full[3:0];
        q1_sh_o_q   <= q1_sh_o_full[3:0];
        q1_m8_e_q   <= i_pq_even_q[7:0];
        q1_m8_o_q   <= i_pq_odd_q[7:0];
      end
      // Stage Q2 (steps 3..6): constant-shift RHU + 16b shift-pack into 64b P_bfp8.
      if ((q_step_q >= 3'd3) && (q_step_q < 3'd6)) begin
        q2_pack_q <= {q2_u8_odd, q2_u8_even, q2_pack_q[47:16]};
      end
      if (q_step_q == 3'd6) begin
        p_out_data_q <= {
          i_q_alpha_q,
          19'd0,
          1'b0,
          pb_last_q[q_bank_q],
          pb_first_q[q_bank_q],
          q_head_q,
          i_q_emax_q,
          q2_pack_next
        };
        p_out_last_q <= (q_head_q == last_head_idx) && (!pb_last_q[q_bank_q]);
      end
    end

    // Stage D2: 32-cycle interleaved 1-lane l_new accumulator (aligned to 2c LUTRAM reads).
    l_wr_head_pipe_q[0] <= l_sub;
    l_wr_head_pipe_q[1] <= l_wr_head_pipe_q[0];
    l_wr_head_pipe_q[2] <= l_wr_head_pipe_q[1];
    l_wr_head_pipe_q[3] <= l_wr_head_pipe_q[2];

    if (l_start_from_idle) begin
      pf_rd_addr_reg_q     <= {1'b0, l_bank_q, 1'b0, 3'd1};
      l_meta_rd_addr_reg_q <= {l_bank_q, 2'd0};
    end else if (l_prefetch_q) begin
      pf_rd_addr_reg_q     <= {1'b0, l_bank_q, 1'b1, 3'd1};
      l_meta_rd_addr_reg_q <= {l_bank_q, 2'd1};
    end else if (l_prefetch2_q) begin
      pf_rd_addr_reg_q     <= {1'b1, l_bank_q, 1'b0, 3'd1};
      l_meta_rd_addr_reg_q <= {l_bank_q, 2'd2};
    end else if (l_active_q) begin
      if (l_step_q < 5'd25) begin
        pf_rd_addr_reg_q     <= {l_sub_p3[1], l_bank_q, l_sub_p3[0], (l_grp_p3 + 3'd1)};
        l_meta_rd_addr_reg_q <= {l_bank_q, l_sub_p3};
      end else if (l_step_q == 5'd29) begin
        pf_rd_addr_reg_q     <= {1'b0, l_bank_next, 1'b0, 3'd1};
        l_meta_rd_addr_reg_q <= {l_bank_next, 2'd0};
      end else if (l_step_q == 5'd30) begin
        pf_rd_addr_reg_q     <= {1'b0, l_bank_next, 1'b1, 3'd1};
        l_meta_rd_addr_reg_q <= {l_bank_next, 2'd1};
      end else if (l_step_q == 5'd31) begin
        pf_rd_addr_reg_q     <= {1'b1, l_bank_next, 1'b0, 3'd1};
        l_meta_rd_addr_reg_q <= {l_bank_next, 2'd2};
      end

      if (l_grp < 3'd7) begin
        add_a_reg_q <= (l_grp == 3'd0) ? i_l_tok0_q : i_add_sum_q;
        add_b_reg_q <= i_pf_rd_val_q;
      end else begin
        add_a_reg_q <= l_scaled_q[l_sub];
        add_b_reg_q <= i_add_sum_q;
      end

      if (l_grp == 3'd0) begin
        mul_a_reg_q <= l_old_val;
        mul_b_reg_q <= i_l_alpha_q;
      end

      if (l_mul_cap_en) begin
        l_scaled_q[l_mul_cap_head] <= i_mul_prod_q;
      end
    end

    if (l_wr_vld_pipe_q[3]) begin
      l_run_q[l_wr_head_pipe_q[3]] <= i_add_sum_q;
    end
  end

  assign m_axis_math_req_tvalid = math_req_vld_q;
  assign m_axis_math_req_tdata  = math_req_data_q;
  assign m_axis_math_req_tlast  = math_req_last_q;
  assign m_axis_p_bfp8_tvalid   = p_out_vld_q;
  assign m_axis_p_bfp8_tdata    = p_out_data_q;
  assign m_axis_p_bfp8_tlast    = p_out_last_q;

  assign o_sc_wr_en_q       = sc_wr_en_reg_q;
  assign o_sc_wr_addr_q     = sc_wr_addr_reg_q;
  assign o_sc_wr_h0_q       = sc_wr_h0_reg_q;
  assign o_sc_wr_h1_q       = sc_wr_h1_reg_q;
  assign o_sc_wr_h2_q       = sc_wr_h2_reg_q;
  assign o_sc_wr_h3_q       = sc_wr_h3_reg_q;
  assign o_sc_rd_addr_q     = sc_rd_addr_reg_q;
  assign o_sc_rd_head_q     = sc_rd_head_reg_q;
  assign o_alpha_wr_en_q    = alpha_wr_en_reg_q;
  assign o_alpha_wr_addr_q  = alpha_wr_addr_reg_q;
  assign o_alpha_wr_data_q  = alpha_wr_data_reg_q;
  assign o_emax_wr_en_q     = emax_wr_en_reg_q;
  assign o_emax_wr_addr_q   = emax_wr_addr_reg_q;
  assign o_emax_wr_data_q   = emax_wr_data_reg_q;
  assign o_p_wr_en_q        = p_wr_en_reg_q;
  assign o_p_wr_bank_q      = p_wr_bank_reg_q;
  assign o_p_wr_head_q      = p_wr_head_reg_q;
  assign o_p_wr_tok_q       = p_wr_tok_reg_q;
  assign o_p_wr_q_q         = p_wr_q_reg_q;
  assign o_p_wr_fp_q        = p_wr_fp_reg_q;
  assign o_pq_rd_addr_q     = pq_rd_addr_reg_q;
  assign o_q_meta_rd_addr_q = q_meta_rd_addr_reg_q;
  assign o_pf_rd_addr_q     = pf_rd_addr_reg_q;
  assign o_l_meta_rd_addr_q = l_meta_rd_addr_reg_q;
  assign o_add_valid_q      = add_vld_reg_q;
  assign o_add_a_q          = add_a_reg_q;
  assign o_add_b_q          = add_b_reg_q;
  assign o_mul_valid_q      = mul_vld_reg_q;
  assign o_mul_a_q          = mul_a_reg_q;
  assign o_mul_b_q          = mul_b_reg_q;
endmodule
