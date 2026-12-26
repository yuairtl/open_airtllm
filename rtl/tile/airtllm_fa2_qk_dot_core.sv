// F-Compact 1x 9-phase 16-slot zero-acc_mem FA-2 QK dot core (160b 2g/cyc K, 16-DSP MAC).
// RTL_STRUCTURE: behavioral
// RTL_CHILD_INSTANCE_SITES: 0
module airtllm_fa2_qk_dot_core (
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic               i_clk,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic               i_rst_n,
  // 1-cycle static pipe configuration broadcast from u_fa_macro_fsm
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic               i_pipe_cfg_valid,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic [95:0]        i_pipe_cfg_word,
  // Q-load trigger & completion pulse with u_fa_macro_fsm
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic               i_q_load_start,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic               o_q_load_done_q,
  // Subordinate BF16 Q read port (muxed to u_act_bf16_buf via u_fa_kv_writer)
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic               o_q_bf16_rd_en,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [11:0]        o_q_bf16_rd_addr,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic [127:0]       i_q_bf16_rd_data,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic               i_q_bf16_rd_valid,
  // 160b (2 K groups/cyc) BFP9 stream from u_fa2_kv_bfp
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic               s_axis_qk_bfp_tvalid,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic               s_axis_qk_bfp_tready,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic [159:0]       s_axis_qk_bfp_tdata,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic [15:0]        s_axis_qk_bfp_tuser,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic               s_axis_qk_bfp_tlast,
  // Registered static config & soft clear shared with sibling leaves
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic               o_soft_clr_q,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic               o_cfg_gqa_hi_q,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [2:0]         o_cfg_active_heads_q,
  // Registered write & read controls to u_q_ram
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic               o_q_wr_en_q,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [1:0]         o_q_wr_head_q,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [3:0]         o_q_wr_grp_b0_q,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [3:0]         o_q_wr_grp_b1_q,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [3:0]         o_q_wr_grp_b2_q,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [3:0]         o_q_wr_grp_b3_q,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic               o_q_wr_g0_b0_q,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic               o_q_wr_g0_b2_q,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [71:0]        o_q_wr_word_q,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic               o_q_rd_sub_hi_q,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [2:0]         o_q_rd_pair_q,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic [31:0]        i_mac_q_em,
  // Registered 16-DSP MAC / 4-lane FP32 operator handshake with u_qk_ops
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic               o_mac_valid_q,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [71:0]        o_mac_k_lo_q,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [71:0]        o_mac_k_hi_q,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic               o_add_valid_q,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [31:0]        o_add_a_l0_q,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [31:0]        o_add_a_l1_q,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [31:0]        o_add_a_l2_q,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [31:0]        o_add_a_l3_q,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [31:0]        o_add_b_l0_q,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [31:0]        o_add_b_l1_q,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [31:0]        o_add_b_l2_q,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [31:0]        o_add_b_l3_q,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic               i_add_valid,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic [31:0]        i_add_sum_l0,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic [31:0]        i_add_sum_l1,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic [31:0]        i_add_sum_l2,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic [31:0]        i_add_sum_l3,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic               o_mul_valid_q,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [31:0]        o_mul_a_q,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [31:0]        o_mul_b_q,
  // Registered MAC delay metadata/shifts to u_i21_fp32 and slot-fill completion back
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic               o_mac_dly_valid_q,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [9:0]         o_mac_dly_tag_q,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [39:0]        o_mac_dly_sh_q,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic               i_i21_valid,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic               i_i21_slot_last,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic [3:0]         i_i21_slot,
  // Narrow read controls to u_gbank_ram and raw DOA_REG=1 s2 bank words back
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic               o_gb_rd_en,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [3:0]         o_gb_rd_slot,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [3:0]         o_gb_rd_g,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic [63:0]        i_gbank0_s2,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic [63:0]        i_gbank1_s2,
  // Score drain handoff to u_sc_fifo and credit pop pulse back
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic               o_sc_in_valid_q,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [1:0]         o_sc_in_lane_q,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [12:0]        o_sc_in_meta_q,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic               i_sc_pop
);
  localparam int unsigned MAC_PIPE_LAT     = 7;
  localparam bit [31:0]   FP32_ZERO        = 32'h0000_0000;
  localparam bit [31:0]   FP32_INV_SQRT128 = 32'h3DB5_04F3;
  localparam bit [31:0]   FP32_INV_SQRT64  = 32'h3E00_0000;
  localparam bit [5:0]    SC_DEPTH_U6      = 6'd32;

  // Constant-shift signed BFP8 ([-127, +127]) quantizer for 1 lane (zero barrel shifter).
  function automatic logic [7:0] quant_bfp8_s_lane(
    input logic       sgn,
    input logic [7:0] exp_v,
    input logic [7:0] m8_v,
    input logic [7:0] emax_v
  );
    logic [7:0] diff_v;
    logic [8:0] rounded;
    logic [7:0] mag_clamped;
    begin
      diff_v = emax_v - exp_v;
      case (diff_v)
        8'd0:    rounded = ({1'b0, m8_v} + 9'd1)   >> 1;
        8'd1:    rounded = ({1'b0, m8_v} + 9'd2)   >> 2;
        8'd2:    rounded = ({1'b0, m8_v} + 9'd4)   >> 3;
        8'd3:    rounded = ({1'b0, m8_v} + 9'd8)   >> 4;
        8'd4:    rounded = ({1'b0, m8_v} + 9'd16)  >> 5;
        8'd5:    rounded = ({1'b0, m8_v} + 9'd32)  >> 6;
        8'd6:    rounded = ({1'b0, m8_v} + 9'd64)  >> 7;
        8'd7:    rounded = ({1'b0, m8_v} + 9'd128) >> 8;
        default: rounded = 9'd0;
      endcase
      mag_clamped = (rounded > 9'd127) ? 8'd127 : rounded[7:0];
      quant_bfp8_s_lane = sgn ? (8'd0 - mag_clamped) : mag_clamped;
    end
  endfunction

  // Stage-2 local synchronous reset register.
  (* CLOCK_BUFFER_TYPE = "NONE", equivalent_register_removal = "no",
     shreg_extract = "no", keep = "true" *)
  logic local_rst_n_q;

  // Static pipe config & Q-loader control registers.
  logic        rst_released_q;
  logic        cfg_head_dim_128_q;
  logic [2:0]  cfg_active_heads_q;
  logic        cfg_gqa_hi_q;
  logic [3:0]  cfg_q_row_slot_q;
  logic        cfg_q_half_off_q;
  logic [4:0]  cfg_q_head_base_q;
  logic        cfg_sw_soft_rst_q;

  logic        q_loading_q;
  logic        q_iss_done_q;
  logic [1:0]  q_iss_head_q;
  logic [3:0]  q_iss_grp_q;
  logic [1:0]  q_rx_head_q;
  logic [3:0]  q_rx_grp_q;
  logic        q_bf16_rd_en_q;
  logic [11:0] q_bf16_rd_addr_q;
  logic        q_s1a_valid_q;
  logic        q_s1a_last_q;
  logic [1:0]  q_s1a_head_q;
  logic [3:0]  q_s1a_grp_q;
  logic        q_s1_valid_q;
  logic        q_s1_last_q;
  logic [1:0]  q_s1_head_q;
  logic [3:0]  q_s1_grp_q;
  logic        q_wr_en_reg_q;
  logic        q_s2_last_q;
  logic        q_load_done_reg_q;

  // Q quantizer datapath registers (reset-free; S1a L1 max -> S1b L2/L3 max -> S2 pack).
  (* direct_reset = "no", extract_reset = "no" *)
  logic [31:0] q_s1a_emax_l1_q;
  (* direct_reset = "no", extract_reset = "no" *)
  logic [7:0]  q_s1a_sgn_q;
  (* direct_reset = "no", extract_reset = "no" *)
  logic [7:0]  q_s1a_exp_q [0:7];
  (* direct_reset = "no", extract_reset = "no" *)
  logic [7:0]  q_s1a_m8_q  [0:7];
  (* direct_reset = "no", extract_reset = "no" *)
  logic [7:0]  q_s1_emax_q;
  (* direct_reset = "no", extract_reset = "no" *)
  logic [7:0]  q_s1_sgn_q;
  (* direct_reset = "no", extract_reset = "no" *)
  logic [7:0]  q_s1_exp_q [0:7];
  (* direct_reset = "no", extract_reset = "no" *)
  logic [7:0]  q_s1_m8_q  [0:7];
  (* direct_reset = "no", extract_reset = "no" *)
  logic [1:0]  q_wr_head_reg_q;
  // 4 per-bank write-group addr regs + 2 scalar g0 mux regs (<= 86 FO each across 4 LUTRAM banks).
  (* direct_reset = "no", extract_reset = "no", equivalent_register_removal = "no",
     shreg_extract = "no" *)
  logic [3:0]  q_wr_grp_b0_q;
  (* direct_reset = "no", extract_reset = "no", equivalent_register_removal = "no",
     shreg_extract = "no" *)
  logic [3:0]  q_wr_grp_b1_q;
  (* direct_reset = "no", extract_reset = "no", equivalent_register_removal = "no",
     shreg_extract = "no" *)
  logic [3:0]  q_wr_grp_b2_q;
  (* direct_reset = "no", extract_reset = "no", equivalent_register_removal = "no",
     shreg_extract = "no" *)
  logic [3:0]  q_wr_grp_b3_q;
  (* direct_reset = "no", extract_reset = "no", equivalent_register_removal = "no",
     shreg_extract = "no" *)
  logic        q_wr_g0_b0_q;
  (* direct_reset = "no", extract_reset = "no", equivalent_register_removal = "no",
     shreg_extract = "no" *)
  logic        q_wr_g0_b2_q;
  (* direct_reset = "no", extract_reset = "no" *)
  logic [71:0] q_wr_word_reg_q;

  // 1-stage registered 160b K ingress buffer and 16-slot writer / 9-phase launcher control.
  logic        k_buf_valid_q;
  logic        k_sub_hi_q;
  logic [3:0]  wr_slot_q;
  logic        wr_slot_open_q;
  logic        wr_slot_free_q;
  logic [15:0] slot_busy_q;
  logic [15:0] slot_filled_q;
  logic [3:0]  launch_slot_q;
  logic [1:0]  launch_gap_q;
  logic [3:0]  phase_q;
  logic [8:0]  ph_active_q;
  (* direct_reset = "no", extract_reset = "no" *)
  logic [3:0]  ph_slot_q [0:8];
  (* direct_reset = "no", extract_reset = "no" *)
  logic [3:0]  ph_g_q    [0:8];
  logic        rd_s1_valid_q;
  logic        rd_s2_valid_q;
  logic        mac_p0_valid_q;
  logic        mac_valid_reg_q;
  logic        mac_s0_valid_q;
  logic [MAC_PIPE_LAT-1:0] mac_dly_vld_q;
  logic        add_valid_reg_q;
  logic [8:0]  add_dly_last_q;
  logic        sc_ser_active_q;
  logic [1:0]  sc_ser_cnt_q;
  logic        mul_valid_reg_q;
  logic [2:0]  mul_dly_vld_q;
  logic [5:0]  sc_reserved_q;

  // Reset-free datapath & metadata registers.
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [159:0] k_buf_data_q;
  (* direct_reset = "no", extract_reset = "no" *)
  logic [15:0]  k_buf_user_q;
  // Slot metadata: [0]=tile_first, [1]=tile_last, [4:2]=tok_base[2:0], [12:5]=causal_mask[7:0].
  (* direct_reset = "no", extract_reset = "no" *)
  logic [12:0]  slot_meta_q [0:15];
  (* direct_reset = "no", extract_reset = "no" *)
  logic [12:0]  ph_meta_q   [0:8];

  // Stage-1 K operand alignment regs (matched with 2-stage u_q_ram read pipeline).
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [71:0]  mac_p0_k_lo_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [71:0]  mac_p0_k_hi_q;
  (* direct_reset = "no", extract_reset = "no" *)
  logic [9:0]   mac_p0_tag_q;
  (* direct_reset = "no", extract_reset = "no" *)
  logic [15:0]  mac_p0_kem_q;

  // Registered K operands driving u_qk_ops 16-DSP MAC quad directly.
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [71:0]  mac_k_lo_reg_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [71:0]  mac_k_hi_reg_q;

  // MAC delay metadata: {slot_last(1), slot(4), tok_sub(1), pair(3), sub_hi(1)} = 10b.
  // Selective SRL16E on fixed-length sideband delay chains (final stage kept as FDRE).
  (* direct_reset = "no", extract_reset = "no" *)
  logic [9:0]   mac_s0_tag_q;
  (* direct_reset = "no", extract_reset = "no" *)
  logic [15:0]  mac_s0_kem_q;
  (* direct_reset = "no", extract_reset = "no", srl_style = "srl_reg" *)
  logic [9:0]   mac_dly_tag_srl_q [0:MAC_PIPE_LAT-2];
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [9:0]   mac_dly_tag_out_q;
  (* direct_reset = "no", extract_reset = "no", srl_style = "srl_reg" *)
  logic [39:0]  mac_dly_sh_srl_q  [0:MAC_PIPE_LAT-2];
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [39:0]  mac_dly_sh_out_q;

  // 2-cycle gbank read alignment metadata (aligned with u_gbank_ram s1/s2 DOA_REG stages).
  (* direct_reset = "no", extract_reset = "no" *)
  logic         rd_s1_g_is0_q;
  (* direct_reset = "no", extract_reset = "no" *)
  logic         rd_s1_g_last_q;
  (* direct_reset = "no", extract_reset = "no" *)
  logic         rd_s1_g_lo_q;
  (* direct_reset = "no", extract_reset = "no" *)
  logic [12:0]  rd_s1_meta_q;
  (* direct_reset = "no", extract_reset = "no" *)
  logic         rd_s2_g_is0_q;
  (* direct_reset = "no", extract_reset = "no" *)
  logic         rd_s2_g_last_q;
  (* direct_reset = "no", extract_reset = "no" *)
  logic         rd_s2_g_lo_q;
  (* direct_reset = "no", extract_reset = "no" *)
  logic [12:0]  rd_s2_meta_q;

  // Registered 4-lane FP32 add & mul operands driving u_qk_ops directly.
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [31:0]  add_a_reg_q [0:3];
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [31:0]  add_b_reg_q [0:3];
  (* direct_reset = "no", extract_reset = "no", srl_style = "srl_reg" *)
  logic [12:0]  add_dly_meta_srl_q [0:7];
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [12:0]  add_dly_meta_out_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [31:0]  sc_ser_sum_q [0:2];
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [12:0]  sc_ser_meta_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [31:0]  mul_a_reg_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [31:0]  mul_b_reg_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [1:0]   mul_dly_lane_q [0:2];
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [12:0]  mul_dly_meta_q [0:2];

  // Combinational helpers.
  logic        soft_clr;
  logic [3:0]  last_grp_idx;
  logic [2:0]  qk_pair_last;
  logic [1:0]  last_q_head;
  logic [4:0]  q_iss_head_abs;
  logic [7:0]  q_iss_head_off;
  logic [7:0]  q_in_exp [0:7];
  logic [7:0]  q_in_m8  [0:7];
  logic [7:0]  q_in_sgn;
  logic [7:0]  q_max_l1 [0:3];
  logic [7:0]  q_max_l2 [0:1];
  logic [7:0]  q_emax_c;
  logic [71:0] q_s2_pack;

  logic        k_slot_avail;
  logic        k_issue;
  logic        k_beat_consume;
  logic        k_slot_last;
  logic [15:0] next_slot_busy;
  logic [15:0] next_slot_filled;
  logic [3:0]  next_wr_slot;
  logic [2:0]  k_buf_tok;
  logic [2:0]  k_buf_pair;
  logic [7:0]  k_em [0:1];
  logic [71:0] k_m9 [0:1];
  logic [39:0] mac_sh_s0_pack;

  logic [1:0]  slot_beats_u2;
  logic        launch_credit_ok;
  logic        launch_fire;
  logic        mul_issue;
  logic [1:0]  mul_lane_d;
  logic [31:0] mul_a_d;
  logic [12:0] mul_meta_d;
  logic        ph_cur_active;
  logic        gb_rd_en;
  logic [3:0]  gb_rd_slot;
  logic [3:0]  gb_rd_g;
  logic [12:0] gb_rd_meta;
  logic [127:0] unsw_bus;
  logic [31:0] add_b_unsw [0:3];
  logic [31:0] add_sum_in [0:3];
  logic [31:0] inv_sqrt_d_fp32;
  logic        slot_free_en;
  logic [3:0]  slot_free_idx;

  /* verilator lint_off UNUSEDSIGNAL */
  logic        unused_k_last;
  logic        unused_add_valid;
  logic        unused_cfg_bits;
  /* verilator lint_on UNUSEDSIGNAL */

  assign unused_k_last    = s_axis_qk_bfp_tlast;
  assign unused_add_valid = i_add_valid;
  assign unused_cfg_bits  = |i_pipe_cfg_word[95:51] ^ |i_pipe_cfg_word[49:24] ^
                            |i_pipe_cfg_word[22:21] ^ |i_pipe_cfg_word[10:4];

  assign soft_clr        = cfg_sw_soft_rst_q;
  assign last_grp_idx    = cfg_head_dim_128_q ? 4'd15 : 4'd7;
  assign qk_pair_last    = cfg_head_dim_128_q ? 3'd7 : 3'd3;
  assign last_q_head     = cfg_active_heads_q[1:0] - 2'd1;
  assign inv_sqrt_d_fp32 = cfg_head_dim_128_q ? FP32_INV_SQRT128 : FP32_INV_SQRT64;
  assign slot_beats_u2   = cfg_gqa_hi_q ? 2'd1 : 2'd2;

  // Stage-2 local synchronous reset pipeline.
  // rtl-quality: allow sequential-block-without-reset -- Stage-2 synchronous reset register
  always_ff @(posedge i_clk) begin
    local_rst_n_q <= i_rst_n;
  end

  // Q BF16 read address decode.
  assign q_iss_head_abs = cfg_q_head_base_q + {3'd0, q_iss_head_q};
  assign q_iss_head_off = cfg_head_dim_128_q ? {q_iss_head_abs[3:0], 4'd0}
                                             : {q_iss_head_abs[4:0], 3'd0};

  // Q BFP8 Stage-1a unpack + Level-1 pairwise max, Stage-1b Level-2/3 reduction.
  always_comb begin
    for (int i = 0; i < 8; i = i + 1) begin
      logic [15:0] b16;
      b16         = i_q_bf16_rd_data[i * 16 +: 16];
      q_in_sgn[i] = b16[15];
      q_in_exp[i] = b16[14:7];
      q_in_m8[i]  = (b16[14:7] != 8'd0) ? {1'b1, b16[6:0]} : 8'd0;
    end
    for (int p = 0; p < 4; p = p + 1) begin
      q_max_l1[p] = (q_in_exp[2 * p] >= q_in_exp[2 * p + 1])
                    ? q_in_exp[2 * p] : q_in_exp[2 * p + 1];
    end
    q_max_l2[0] = (q_s1a_emax_l1_q[7:0] >= q_s1a_emax_l1_q[15:8])
                  ? q_s1a_emax_l1_q[7:0] : q_s1a_emax_l1_q[15:8];
    q_max_l2[1] = (q_s1a_emax_l1_q[23:16] >= q_s1a_emax_l1_q[31:24])
                  ? q_s1a_emax_l1_q[23:16] : q_s1a_emax_l1_q[31:24];
    q_emax_c    = (q_max_l2[0] >= q_max_l2[1]) ? q_max_l2[0] : q_max_l2[1];
  end

  // Q BFP8 Stage-2 constant-shift mantissa quantization.
  always_comb begin
    q_s2_pack[7:0] = q_s1_emax_q;
    for (int i = 0; i < 8; i = i + 1) begin
      q_s2_pack[8 + i * 8 +: 8] = quant_bfp8_s_lane(
        q_s1_sgn_q[i], q_s1_exp_q[i], q_s1_m8_q[i], q_s1_emax_q
      );
    end
  end

  // 160b (2g/cyc) K stream decode and 16-slot MAC issue control.
  assign k_buf_tok  = k_buf_user_q[4:2];
  assign k_buf_pair = k_buf_user_q[7:5];
  assign k_em[0]    = k_buf_data_q[7:0];
  assign k_m9[0]    = k_buf_data_q[79:8];
  assign k_em[1]    = k_buf_data_q[87:80];
  assign k_m9[1]    = k_buf_data_q[159:88];

  // Pre-registered 1-bit wr_slot_free_q cuts 16:1 muxes off s_axis_qk_bfp_tready handshake.
  assign k_slot_avail   = wr_slot_open_q || wr_slot_free_q;
  assign k_issue        = rst_released_q && (!soft_clr) && (!q_loading_q) &&
                          k_buf_valid_q && k_slot_avail;
  assign k_beat_consume = k_issue && ((!cfg_gqa_hi_q) || k_sub_hi_q);
  assign k_slot_last    = cfg_gqa_hi_q
                          ? ((k_buf_pair == qk_pair_last) && k_sub_hi_q)
                          : (k_buf_tok[0] && (k_buf_pair == qk_pair_last));

  always_comb begin
    next_slot_busy   = slot_busy_q;
    next_slot_filled = slot_filled_q;
    if (k_issue && (!wr_slot_open_q)) begin
      next_slot_busy[wr_slot_q] = 1'b1;
    end
    if (slot_free_en) begin
      next_slot_busy[slot_free_idx] = 1'b0;
    end
    if (i_i21_valid && i_i21_slot_last) begin
      next_slot_filled[i_i21_slot] = 1'b1;
    end
    if ((!ph_cur_active) && launch_fire) begin
      next_slot_filled[launch_slot_q] = 1'b0;
    end
    next_wr_slot = (k_issue && k_slot_last) ? (wr_slot_q + 4'd1) : wr_slot_q;
  end

  assign s_axis_qk_bfp_tready = rst_released_q && (!soft_clr) && (!q_loading_q) &&
                                ((!k_buf_valid_q) || k_beat_consume);

  // Compute exact 10-bit signed ldexp shift (q_em - 133) + (k_em - 134) = q_em + k_em - 267.
  always_comb begin
    logic [7:0]        kem_lane;
    logic [7:0]        qem_lane;
    logic signed [9:0] sh_lane;
    for (int i = 0; i < 4; i = i + 1) begin
      qem_lane = i_mac_q_em[i * 8 +: 8];
      if (!cfg_gqa_hi_q) begin
        kem_lane = (i < 2) ? mac_s0_kem_q[7:0] : mac_s0_kem_q[15:8];
      end else begin
        kem_lane = mac_s0_kem_q[7:0];
      end
      sh_lane = $signed({2'b00, qem_lane}) + $signed({2'b00, kem_lane}) - 10'sd267;
      mac_sh_s0_pack[i * 10 +: 10] = sh_lane;
    end
  end

  // 9-phase launcher & narrow gbank read controls (swizzle lives in u_gbank_ram).
  assign ph_cur_active    = ph_active_q[phase_q];
  assign launch_credit_ok = ({1'b0, sc_reserved_q} + {5'd0, slot_beats_u2}) <= {1'b0, SC_DEPTH_U6};
  assign launch_fire      = rst_released_q && (!soft_clr) && (!ph_cur_active) &&
                            slot_filled_q[launch_slot_q] && (launch_gap_q == 2'd0) &&
                            launch_credit_ok;
  assign gb_rd_en         = ph_cur_active || launch_fire;
  assign gb_rd_slot       = ph_cur_active ? ph_slot_q[phase_q] : launch_slot_q;
  assign gb_rd_g          = ph_cur_active ? ph_g_q[phase_q]    : 4'd0;
  assign gb_rd_meta       = ph_cur_active ? ph_meta_q[phase_q] : slot_meta_q[launch_slot_q];
  assign slot_free_en     = ph_cur_active && (ph_g_q[phase_q] == last_grp_idx);
  assign slot_free_idx    = ph_slot_q[phase_q];

  // Compact 2:1 un-swizzle of raw DOA_REG=1 gbank outputs into the 4 FP32 adder B lanes.
  always_comb begin
    logic        swap_b;
    logic [63:0] w0;
    logic [63:0] w1;

    swap_b   = (!cfg_gqa_hi_q) && rd_s2_g_lo_q;
    w0       = swap_b ? i_gbank1_s2 : i_gbank0_s2;
    w1       = swap_b ? i_gbank0_s2 : i_gbank1_s2;
    unsw_bus = {w1, w0};
    for (int i = 0; i < 4; i = i + 1) begin
      add_b_unsw[i] = unsw_bus[i * 32 +: 32];
    end
  end

  assign add_sum_in[0] = i_add_sum_l0;
  assign add_sum_in[1] = i_add_sum_l1;
  assign add_sum_in[2] = i_add_sum_l2;
  assign add_sum_in[3] = i_add_sum_l3;

  // 4-cycle single-multiplier (* 1/sqrt(D)) serializer (gap>=4 guarantees zero collision).
  assign mul_issue = add_dly_last_q[8] || sc_ser_active_q;
  always_comb begin
    if (add_dly_last_q[8]) begin
      mul_lane_d = 2'd0;
      mul_a_d    = add_sum_in[0];
      mul_meta_d = add_dly_meta_out_q;
    end else begin
      mul_lane_d = sc_ser_cnt_q;
      mul_meta_d = sc_ser_meta_q;
      case (sc_ser_cnt_q)
        2'd1:    mul_a_d = sc_ser_sum_q[0];
        2'd2:    mul_a_d = sc_ser_sum_q[1];
        default: mul_a_d = sc_ser_sum_q[2];
      endcase
    end
  end

  // Control registers (Stage-2 local synchronous reset + synchronous soft clear).
  always_ff @(posedge i_clk) begin
    if (!local_rst_n_q) begin
      rst_released_q     <= 1'b0;
      cfg_head_dim_128_q <= 1'b1;
      cfg_active_heads_q <= 3'd2;
      cfg_gqa_hi_q       <= 1'b0;
      cfg_q_row_slot_q   <= 4'd0;
      cfg_q_half_off_q   <= 1'b0;
      cfg_q_head_base_q  <= 5'd0;
      cfg_sw_soft_rst_q  <= 1'b0;
      q_loading_q        <= 1'b0;
      q_iss_done_q       <= 1'b0;
      q_iss_head_q       <= 2'd0;
      q_iss_grp_q        <= 4'd0;
      q_rx_head_q        <= 2'd0;
      q_rx_grp_q         <= 4'd0;
      q_bf16_rd_en_q     <= 1'b0;
      q_bf16_rd_addr_q   <= 12'd0;
      q_s1a_valid_q      <= 1'b0;
      q_s1a_last_q       <= 1'b0;
      q_s1a_head_q       <= 2'd0;
      q_s1a_grp_q        <= 4'd0;
      q_s1_valid_q       <= 1'b0;
      q_s1_last_q        <= 1'b0;
      q_s1_head_q        <= 2'd0;
      q_s1_grp_q         <= 4'd0;
      q_wr_en_reg_q      <= 1'b0;
      q_s2_last_q        <= 1'b0;
      q_load_done_reg_q  <= 1'b0;
      k_buf_valid_q      <= 1'b0;
      k_sub_hi_q         <= 1'b0;
      wr_slot_q          <= 4'd0;
      wr_slot_open_q     <= 1'b0;
      wr_slot_free_q     <= 1'b1;
      slot_busy_q        <= 16'd0;
      slot_filled_q      <= 16'd0;
      launch_slot_q      <= 4'd0;
      launch_gap_q       <= 2'd0;
      phase_q            <= 4'd0;
      ph_active_q        <= 9'd0;
      rd_s1_valid_q      <= 1'b0;
      rd_s2_valid_q      <= 1'b0;
      mac_p0_valid_q     <= 1'b0;
      mac_valid_reg_q    <= 1'b0;
      mac_s0_valid_q     <= 1'b0;
      mac_dly_vld_q      <= '0;
      add_valid_reg_q    <= 1'b0;
      add_dly_last_q     <= 9'd0;
      sc_ser_active_q    <= 1'b0;
      sc_ser_cnt_q       <= 2'd0;
      mul_valid_reg_q    <= 1'b0;
      mul_dly_vld_q      <= 3'd0;
      sc_reserved_q      <= 6'd0;
    end else begin
      rst_released_q    <= 1'b1;
      q_bf16_rd_en_q    <= 1'b0;
      q_load_done_reg_q <= 1'b0;
      cfg_sw_soft_rst_q <= 1'b0;

      // Latch static pipe config (skip mid-pass tail_unlock_only broadcast when bit [23]==1).
      if (i_pipe_cfg_valid) begin
        cfg_sw_soft_rst_q <= i_pipe_cfg_word[50];
        if (!i_pipe_cfg_word[23]) begin
          cfg_head_dim_128_q <= i_pipe_cfg_word[0];
          cfg_active_heads_q <= (i_pipe_cfg_word[3:1] == 3'd0) ? 3'd1 : i_pipe_cfg_word[3:1];
          cfg_gqa_hi_q       <= (i_pipe_cfg_word[3:1] > 3'd2);
          cfg_q_row_slot_q   <= i_pipe_cfg_word[14:11];
          cfg_q_half_off_q   <= i_pipe_cfg_word[15];
          cfg_q_head_base_q  <= i_pipe_cfg_word[20:16];
        end
      end

      if (soft_clr) begin
        q_loading_q       <= 1'b0;
        q_iss_done_q      <= 1'b0;
        q_iss_head_q      <= 2'd0;
        q_iss_grp_q       <= 4'd0;
        q_rx_head_q       <= 2'd0;
        q_rx_grp_q        <= 4'd0;
        q_s1a_valid_q     <= 1'b0;
        q_s1a_last_q      <= 1'b0;
        q_s1_valid_q      <= 1'b0;
        q_s1_last_q       <= 1'b0;
        q_wr_en_reg_q     <= 1'b0;
        q_s2_last_q       <= 1'b0;
        k_buf_valid_q     <= 1'b0;
        k_sub_hi_q        <= 1'b0;
        wr_slot_q         <= 4'd0;
        wr_slot_open_q    <= 1'b0;
        wr_slot_free_q    <= 1'b1;
        slot_busy_q       <= 16'd0;
        slot_filled_q     <= 16'd0;
        launch_slot_q     <= 4'd0;
        launch_gap_q      <= 2'd0;
        phase_q           <= 4'd0;
        ph_active_q       <= 9'd0;
        rd_s1_valid_q     <= 1'b0;
        rd_s2_valid_q     <= 1'b0;
        mac_p0_valid_q    <= 1'b0;
        mac_valid_reg_q   <= 1'b0;
        mac_s0_valid_q    <= 1'b0;
        mac_dly_vld_q     <= '0;
        add_valid_reg_q   <= 1'b0;
        add_dly_last_q    <= 9'd0;
        sc_ser_active_q   <= 1'b0;
        sc_ser_cnt_q      <= 2'd0;
        mul_valid_reg_q   <= 1'b0;
        mul_dly_vld_q     <= 3'd0;
        sc_reserved_q     <= 6'd0;
      end else begin
        // 1. Q BF16 load & 2-stage signed BFP8 quantization.
        if (i_q_load_start && (!q_loading_q)) begin
          q_loading_q  <= 1'b1;
          q_iss_done_q <= 1'b0;
          q_iss_head_q <= 2'd0;
          q_iss_grp_q  <= 4'd0;
          q_rx_head_q  <= 2'd0;
          q_rx_grp_q   <= 4'd0;
        end else if (q_loading_q && (!q_iss_done_q)) begin
          q_bf16_rd_en_q   <= 1'b1;
          q_bf16_rd_addr_q <= {cfg_q_row_slot_q,
                               {1'b0, cfg_q_half_off_q, 6'd0} + q_iss_head_off +
                               {4'd0, q_iss_grp_q}};
          if (q_iss_grp_q == last_grp_idx) begin
            q_iss_grp_q <= 4'd0;
            if (q_iss_head_q == last_q_head) begin
              q_iss_done_q <= 1'b1;
            end else begin
              q_iss_head_q <= q_iss_head_q + 2'd1;
            end
          end else begin
            q_iss_grp_q <= q_iss_grp_q + 4'd1;
          end
        end

        q_s1a_valid_q <= q_loading_q && i_q_bf16_rd_valid;
        if (q_loading_q && i_q_bf16_rd_valid) begin
          q_s1a_head_q <= q_rx_head_q;
          q_s1a_grp_q  <= q_rx_grp_q;
          q_s1a_last_q <= (q_rx_head_q == last_q_head) && (q_rx_grp_q == last_grp_idx);
          if (q_rx_grp_q == last_grp_idx) begin
            q_rx_grp_q <= 4'd0;
            if (q_rx_head_q != last_q_head) begin
              q_rx_head_q <= q_rx_head_q + 2'd1;
            end
          end else begin
            q_rx_grp_q <= q_rx_grp_q + 4'd1;
          end
        end else begin
          q_s1a_last_q <= 1'b0;
        end

        q_s1_valid_q <= q_s1a_valid_q;
        q_s1_head_q  <= q_s1a_head_q;
        q_s1_grp_q   <= q_s1a_grp_q;
        q_s1_last_q  <= q_s1a_valid_q && q_s1a_last_q;

        q_wr_en_reg_q <= q_s1_valid_q;
        q_s2_last_q   <= q_s1_valid_q && q_s1_last_q;
        if (q_s2_last_q) begin
          q_loading_q       <= 1'b0;
          q_load_done_reg_q <= 1'b1;
        end

        // 2. 1-stage K ingress buffer + 16-slot writer + 2-stage aligned 16-DSP MAC launch.
        if (s_axis_qk_bfp_tvalid && s_axis_qk_bfp_tready) begin
          k_buf_valid_q <= 1'b1;
          k_sub_hi_q    <= 1'b0;
        end else if (k_beat_consume) begin
          k_buf_valid_q <= 1'b0;
          k_sub_hi_q    <= 1'b0;
        end else if (k_issue && cfg_gqa_hi_q) begin
          k_sub_hi_q <= 1'b1;
        end

        mac_p0_valid_q  <= k_issue;
        mac_valid_reg_q <= mac_p0_valid_q;
        mac_s0_valid_q  <= mac_p0_valid_q;
        if (k_issue) begin
          if (!wr_slot_open_q) begin
            slot_busy_q[wr_slot_q] <= 1'b1;
          end
          if (k_slot_last) begin
            wr_slot_open_q <= 1'b0;
            wr_slot_q      <= wr_slot_q + 4'd1;
          end else begin
            wr_slot_open_q <= 1'b1;
          end
        end

        mac_dly_vld_q <= {mac_dly_vld_q[MAC_PIPE_LAT - 2:0], mac_s0_valid_q};

        // Mark slot filled on the same clock edge that u_gbank_ram commits its final beat.
        if (i_i21_valid && i_i21_slot_last) begin
          slot_filled_q[i_i21_slot] <= 1'b1;
        end

        // 3. 9-phase zero-acc_mem scheduler (add_p8 1+8=9c loop) & gbank DOA_REG alignment.
        phase_q <= (phase_q == 4'd8) ? 4'd0 : (phase_q + 4'd1);
        if (launch_fire) begin
          launch_gap_q <= 2'd3;
        end else if (launch_gap_q != 2'd0) begin
          launch_gap_q <= launch_gap_q - 2'd1;
        end

        if (ph_cur_active) begin
          if (ph_g_q[phase_q] == last_grp_idx) begin
            ph_active_q[phase_q] <= 1'b0;
          end
        end else if (launch_fire) begin
          ph_active_q[phase_q]         <= 1'b1;
          slot_filled_q[launch_slot_q] <= 1'b0;
          launch_slot_q                <= launch_slot_q + 4'd1;
        end

        if (slot_free_en) begin
          slot_busy_q[slot_free_idx] <= 1'b0;
        end
        wr_slot_free_q <= (!next_slot_busy[next_wr_slot]) && (!next_slot_filled[next_wr_slot]);

        rd_s1_valid_q   <= gb_rd_en;
        rd_s2_valid_q   <= rd_s1_valid_q;
        add_valid_reg_q <= rd_s2_valid_q;
        add_dly_last_q  <= {add_dly_last_q[7:0], rd_s2_valid_q && rd_s2_g_last_q};
        if (add_dly_last_q[8]) begin
          sc_ser_active_q <= 1'b1;
          sc_ser_cnt_q    <= 2'd1;
        end else if (sc_ser_active_q) begin
          if (sc_ser_cnt_q == 2'd3) begin
            sc_ser_active_q <= 1'b0;
            sc_ser_cnt_q    <= 2'd0;
          end else begin
            sc_ser_cnt_q <= sc_ser_cnt_q + 2'd1;
          end
        end
        mul_valid_reg_q <= mul_issue;
        mul_dly_vld_q   <= {mul_dly_vld_q[1:0], mul_issue};

        // 4. Score FIFO launch-credit accounting (credits returned via u_sc_fifo pop pulse).
        sc_reserved_q <= sc_reserved_q + (launch_fire ? {4'd0, slot_beats_u2} : 6'd0) -
                         {5'd0, i_sc_pop};
      end
    end
  end

  // Reset-free datapath, pipeline sideband, and isolated operator boundary registers.
  // rtl-quality: allow sequential-block-without-reset -- reset-free datapath and pipeline regs
  always_ff @(posedge i_clk) begin
    // Q quantizer datapath (S1a L1 max -> S1b L2/L3 max -> S2 pack).
    if (q_loading_q && i_q_bf16_rd_valid) begin
      for (int p = 0; p < 4; p = p + 1) begin
        q_s1a_emax_l1_q[p * 8 +: 8] <= q_max_l1[p];
      end
      q_s1a_sgn_q <= q_in_sgn;
      for (int i = 0; i < 8; i = i + 1) begin
        q_s1a_exp_q[i] <= q_in_exp[i];
        q_s1a_m8_q[i]  <= q_in_m8[i];
      end
    end
    if (q_s1a_valid_q) begin
      q_s1_emax_q <= q_emax_c;
      q_s1_sgn_q  <= q_s1a_sgn_q;
      for (int i = 0; i < 8; i = i + 1) begin
        q_s1_exp_q[i] <= q_s1a_exp_q[i];
        q_s1_m8_q[i]  <= q_s1a_m8_q[i];
      end
    end
    if (q_s1_valid_q) begin
      q_wr_head_reg_q <= q_s1_head_q;
      q_wr_grp_b0_q   <= q_s1_grp_q;
      q_wr_grp_b1_q   <= q_s1_grp_q;
      q_wr_grp_b2_q   <= q_s1_grp_q;
      q_wr_grp_b3_q   <= q_s1_grp_q;
      q_wr_g0_b0_q    <= q_s1_grp_q[0];
      q_wr_g0_b2_q    <= q_s1_grp_q[0];
      q_wr_word_reg_q <= q_s2_pack;
    end

    // K ingress capture.
    if (s_axis_qk_bfp_tvalid && s_axis_qk_bfp_tready) begin
      k_buf_data_q <= s_axis_qk_bfp_tdata;
      k_buf_user_q <= s_axis_qk_bfp_tuser;
    end

    // 2-stage K operand & tag launch (aligned 1:1 with 2-stage u_q_ram registered outputs).
    if (k_issue) begin
      if (!wr_slot_open_q) begin
        slot_meta_q[wr_slot_q] <= {
          k_buf_user_q[15:8],
          cfg_gqa_hi_q ? k_buf_tok : {k_buf_tok[2:1], 1'b0},
          k_buf_user_q[1:0]
        };
      end
      mac_p0_tag_q <= {k_slot_last, wr_slot_q, k_buf_tok[0], k_buf_pair, k_sub_hi_q};
      if (!cfg_gqa_hi_q) begin
        mac_p0_k_lo_q <= k_m9[0];
        mac_p0_k_hi_q <= k_m9[1];
        mac_p0_kem_q  <= {k_em[1], k_em[0]};
      end else if (!k_sub_hi_q) begin
        mac_p0_k_lo_q <= k_m9[0];
        mac_p0_k_hi_q <= k_m9[0];
        mac_p0_kem_q  <= {8'd0, k_em[0]};
      end else begin
        mac_p0_k_lo_q <= k_m9[1];
        mac_p0_k_hi_q <= k_m9[1];
        mac_p0_kem_q  <= {8'd0, k_em[1]};
      end
    end

    if (mac_p0_valid_q) begin
      mac_k_lo_reg_q <= mac_p0_k_lo_q;
      mac_k_hi_reg_q <= mac_p0_k_hi_q;
      mac_s0_tag_q   <= mac_p0_tag_q;
      mac_s0_kem_q   <= mac_p0_kem_q;
    end

    // 7-cycle MAC delay metadata & packed 4x10b ldexp shifts (SRL16E + FDRE output stage).
    mac_dly_tag_srl_q[0] <= mac_s0_tag_q;
    mac_dly_sh_srl_q[0]  <= mac_sh_s0_pack;
    for (int stg = 1; stg < (MAC_PIPE_LAT - 1); stg = stg + 1) begin
      mac_dly_tag_srl_q[stg] <= mac_dly_tag_srl_q[stg - 1];
      mac_dly_sh_srl_q[stg]  <= mac_dly_sh_srl_q[stg - 1];
    end
    mac_dly_tag_out_q <= mac_dly_tag_srl_q[MAC_PIPE_LAT - 2];
    mac_dly_sh_out_q  <= mac_dly_sh_srl_q[MAC_PIPE_LAT - 2];

    // Phase metadata & reset-free slot/group counters (gated by ph_cur_active / launch_fire).
    if (ph_cur_active) begin
      if (ph_g_q[phase_q] != last_grp_idx) begin
        ph_g_q[phase_q] <= ph_g_q[phase_q] + 4'd1;
      end
    end else if (launch_fire) begin
      ph_slot_q[phase_q] <= launch_slot_q;
      ph_g_q[phase_q]    <= 4'd1;
      ph_meta_q[phase_q] <= slot_meta_q[launch_slot_q];
    end
    rd_s1_g_is0_q  <= (gb_rd_g == 4'd0);
    rd_s1_g_last_q <= (gb_rd_g == last_grp_idx);
    rd_s1_g_lo_q   <= gb_rd_g[0];
    rd_s1_meta_q   <= gb_rd_meta;

    rd_s2_g_is0_q  <= rd_s1_g_is0_q;
    rd_s2_g_last_q <= rd_s1_g_last_q;
    rd_s2_g_lo_q   <= rd_s1_g_lo_q;
    rd_s2_meta_q   <= rd_s1_meta_q;

    // Registered 4-lane FP32 adder operands (exact 9-cycle registered feedback loop for add_p8).
    for (int i = 0; i < 4; i = i + 1) begin
      add_a_reg_q[i] <= rd_s2_g_is0_q ? FP32_ZERO : add_sum_in[i];
      add_b_reg_q[i] <= add_b_unsw[i];
    end
    add_dly_meta_srl_q[0] <= rd_s2_meta_q;
    for (int stg = 1; stg < 8; stg = stg + 1) begin
      add_dly_meta_srl_q[stg] <= add_dly_meta_srl_q[stg - 1];
    end
    add_dly_meta_out_q <= add_dly_meta_srl_q[7];

    // Registered single shared FP32 multiplier (* 1/sqrt(D)) over 4 serialized cycles/slot.
    if (add_dly_last_q[8]) begin
      sc_ser_sum_q[0] <= add_sum_in[1];
      sc_ser_sum_q[1] <= add_sum_in[2];
      sc_ser_sum_q[2] <= add_sum_in[3];
      sc_ser_meta_q   <= add_dly_meta_out_q;
    end
    mul_a_reg_q       <= mul_a_d;
    mul_b_reg_q       <= inv_sqrt_d_fp32;
    mul_dly_lane_q[0] <= mul_lane_d;
    mul_dly_lane_q[1] <= mul_dly_lane_q[0];
    mul_dly_lane_q[2] <= mul_dly_lane_q[1];
    mul_dly_meta_q[0] <= mul_meta_d;
    mul_dly_meta_q[1] <= mul_dly_meta_q[0];
    mul_dly_meta_q[2] <= mul_dly_meta_q[1];
  end

  // Pure wire-out assignments from registered FFs (and narrow gbank read controls).
  assign o_q_load_done_q      = q_load_done_reg_q;
  assign o_q_bf16_rd_en       = q_bf16_rd_en_q;
  assign o_q_bf16_rd_addr     = q_bf16_rd_addr_q;
  assign o_soft_clr_q         = cfg_sw_soft_rst_q;
  assign o_cfg_gqa_hi_q       = cfg_gqa_hi_q;
  assign o_cfg_active_heads_q = cfg_active_heads_q;
  assign o_q_wr_en_q          = q_wr_en_reg_q;
  assign o_q_wr_head_q        = q_wr_head_reg_q;
  assign o_q_wr_grp_b0_q      = q_wr_grp_b0_q;
  assign o_q_wr_grp_b1_q      = q_wr_grp_b1_q;
  assign o_q_wr_grp_b2_q      = q_wr_grp_b2_q;
  assign o_q_wr_grp_b3_q      = q_wr_grp_b3_q;
  assign o_q_wr_g0_b0_q       = q_wr_g0_b0_q;
  assign o_q_wr_g0_b2_q       = q_wr_g0_b2_q;
  assign o_q_wr_word_q        = q_wr_word_reg_q;
  assign o_q_rd_sub_hi_q      = k_sub_hi_q;
  assign o_q_rd_pair_q        = k_buf_pair;

  assign o_mac_valid_q        = mac_valid_reg_q;
  assign o_mac_k_lo_q         = mac_k_lo_reg_q;
  assign o_mac_k_hi_q         = mac_k_hi_reg_q;

  assign o_add_valid_q        = add_valid_reg_q;
  assign o_add_a_l0_q         = add_a_reg_q[0];
  assign o_add_a_l1_q         = add_a_reg_q[1];
  assign o_add_a_l2_q         = add_a_reg_q[2];
  assign o_add_a_l3_q         = add_a_reg_q[3];
  assign o_add_b_l0_q         = add_b_reg_q[0];
  assign o_add_b_l1_q         = add_b_reg_q[1];
  assign o_add_b_l2_q         = add_b_reg_q[2];
  assign o_add_b_l3_q         = add_b_reg_q[3];

  assign o_mul_valid_q        = mul_valid_reg_q;
  assign o_mul_a_q            = mul_a_reg_q;
  assign o_mul_b_q            = mul_b_reg_q;

  assign o_mac_dly_valid_q    = mac_dly_vld_q[MAC_PIPE_LAT - 1];
  assign o_mac_dly_tag_q      = mac_dly_tag_out_q;
  assign o_mac_dly_sh_q       = mac_dly_sh_out_q;

  assign o_gb_rd_en           = gb_rd_en;
  assign o_gb_rd_slot         = gb_rd_slot;
  assign o_gb_rd_g            = gb_rd_g;

  assign o_sc_in_valid_q      = mul_dly_vld_q[2];
  assign o_sc_in_lane_q       = mul_dly_lane_q[2];
  assign o_sc_in_meta_q       = mul_dly_meta_q[2];
endmodule
