// Behavioral fast-stage control (E39 add_p8), registered op boundaries, and 4-BRAM QKN-gamma.
// RTL_STRUCTURE: behavioral
// RTL_CHILD_INSTANCE_SITES: 0
module airtllm_fp32_fast_stage_core (
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic         i_clk,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic         i_rst_n,
  // Registered arbitrated Stage-0 request from stream_pipe_core
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         i_s0_valid,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic [1:0]   i_s0_client,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         i_s0_last,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic [95:0]  i_s0_req0,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic [159:0] i_s0_qkn_hi,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         i_s0_gwr_en,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic [10:0]  i_s0_gwr_addr,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic [63:0]  i_s0_gwr_data,
  // Registered operator inputs to airtllm_fp32_fast_ops and airtllm_fp32_exp2_prep
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         o_sub_valid_q,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [31:0]  o_sub_a_q,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [31:0]  o_sub_b_q,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic [31:0]  i_sub_sum_q,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         o_m0_valid_q,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [31:0]  o_m0_a_q,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [31:0]  o_m0_b_q,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic [31:0]  i_m0_prod_q,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         o_m0b_valid_q,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [31:0]  o_m0b_a_q,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [31:0]  o_m0b_b_q,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic [31:0]  i_m0b_prod_q,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         o_prep_valid_q,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [31:0]  o_prep_x_q,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic [31:0]  i_prep_c0_q,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic [31:0]  i_prep_c1_q,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic [31:0]  i_prep_c2_q,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic [31:0]  i_prep_df_q,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic [8:0]   i_prep_int_k_q,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic [1:0]   i_prep_clamp_q,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         o_bf16_ge_valid_q,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [31:0]  o_bf16_ge_fp32_q,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [15:0]  o_bf16_ge_bf16_q,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic [31:0]  i_bf16_ge_prod_q,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         o_bf16_go_valid_q,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [31:0]  o_bf16_go_fp32_q,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [15:0]  o_bf16_go_bf16_q,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic [31:0]  i_bf16_go_prod_q,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         o_h1_valid_q,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [31:0]  o_h1_a_q,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [31:0]  o_h1_b_q,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic [31:0]  i_h1_prod_q,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         o_q1_valid_q,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [31:0]  o_q1_a_q,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [31:0]  o_q1_b_q,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic [31:0]  i_q1_prod_q,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         o_a1_valid_q,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [31:0]  o_a1_a_q,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [31:0]  o_a1_b_q,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic [31:0]  i_a1_sum_q,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         o_h2_valid_q,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [31:0]  o_h2_a_q,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [31:0]  o_h2_b_q,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic [31:0]  i_h2_prod_q,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         o_q2_valid_q,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [31:0]  o_q2_a_q,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [31:0]  o_q2_b_q,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic [31:0]  i_q2_prod_q,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         o_a2_valid_q,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [31:0]  o_a2_a_q,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [31:0]  o_a2_b_q,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic [31:0]  i_a2_sum_q,
  // Registered fast-op completion output (E39)
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         o_fast_valid_q,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [1:0]   o_fast_client_q,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         o_fast_last_q,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [63:0]  o_fast_res_q,
  // Registered handoff to slow_stage (RSQRT, RCP, SILU_MUL at E39)
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         o_slow_valid_q,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [1:0]   o_slow_client_q,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [2:0]   o_slow_op_q,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [12:0]  o_slow_tag_q,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         o_slow_last_q,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [31:0]  o_slow_a_q,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [31:0]  o_slow_gate_q,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [31:0]  o_slow_up_q
);
  localparam int unsigned GAMMA_DEPTH = 2048;
  localparam bit [1:0]    CLAMP_ZERO  = 2'd1;
  localparam bit [1:0]    CLAMP_INF   = 2'd2;
  localparam bit [1:0]    CLAMP_NAN   = 2'd3;
  localparam bit [31:0]   FP32_QNAN   = 32'h7FC0_0000;

  // Stage-2 local synchronous reset leaf for control valid chain only.
  (* CLOCK_BUFFER_TYPE = "NONE", equivalent_register_removal = "no",
     shreg_extract = "no", keep = "true" *)
  logic local_rst_n_q;

  (* shreg_extract = "no" *)
  logic [38:0] st_vld_q;
  (* shreg_extract = "no" *)
  logic        fast_valid_out_q;
  (* shreg_extract = "no" *)
  logic        slow_valid_out_q;

  // 4-BRAM resident QKN-gamma memory (2048x64b = 128 Kb, single-write-port, DOA_REG=1, reset-free).
  (* ram_style = "block", rw_addr_collision = "no" *)
  logic [63:0] qkn_gamma_ram [0:GAMMA_DEPTH-1];
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [63:0] gamma_rd_s1_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [63:0] gamma_rd_s2_q;

  // Single-tap fixed delay segments use srl_reg + tail FDRE; multi-tap/short chains use FFs.
  (* direct_reset = "no", extract_reset = "no", srl_style = "srl_reg" *)
  logic [1:0]  st_client_dly_q   [0:37];
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [1:0]  st_client_s38_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [2:0]  st_op_q           [0:38];
  (* direct_reset = "no", extract_reset = "no", srl_style = "srl_reg" *)
  logic [12:0] st_tag_dly_q      [0:37];
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [12:0] st_tag_s38_q;
  (* direct_reset = "no", extract_reset = "no", srl_style = "srl_reg" *)
  logic        st_last_dly_q     [0:37];
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic        st_last_s38_q;

  (* direct_reset = "no", extract_reset = "no", srl_style = "srl_reg" *)
  logic [31:0] st_arg_a_p1_dly_q [0:7];
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [31:0] st_arg_a_s8_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [31:0] st_arg_a_s9_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [31:0] st_arg_a_s10_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [31:0] st_arg_a_s11_q;
  (* direct_reset = "no", extract_reset = "no", srl_style = "srl_reg" *)
  logic [31:0] st_arg_a_tail_q   [0:25];
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [31:0] st_arg_a_s38_q;

  (* direct_reset = "no", extract_reset = "no", srl_style = "srl_reg" *)
  logic [31:0] st_arg_b_p1_dly_q [0:7];
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [31:0] st_arg_b_s8_q;
  (* direct_reset = "no", extract_reset = "no", srl_style = "srl_reg" *)
  logic [31:0] st_arg_b_p2_dly_q [0:7];
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [31:0] st_arg_b_s17_q;
  (* direct_reset = "no", extract_reset = "no", srl_style = "srl_reg" *)
  logic [31:0] st_arg_b_tail_q   [0:19];
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [31:0] st_arg_b_s38_q;

  (* direct_reset = "no", extract_reset = "no", srl_style = "srl_reg" *)
  logic [15:0] st_imm_dly_q      [0:10];
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [15:0] st_imm_s11_q;
  (* direct_reset = "no", extract_reset = "no", srl_style = "srl_reg" *)
  logic [31:0] st_inv_rms_dly_q  [0:7];
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [31:0] st_inv_rms_s8_q;
  (* direct_reset = "no", extract_reset = "no", srl_style = "srl_reg" *)
  logic [31:0] st_cos_p1_dly_q   [0:13];
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [31:0] st_cos_s14_q;
  (* direct_reset = "no", extract_reset = "no", srl_style = "srl_reg" *)
  logic [31:0] st_cos_p2_dly_q   [0:10];
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [31:0] st_cos_s26_q;
  (* direct_reset = "no", extract_reset = "no", srl_style = "srl_reg" *)
  logic [31:0] st_sin_p1_dly_q   [0:13];
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [31:0] st_sin_s14_q;
  (* direct_reset = "no", extract_reset = "no", srl_style = "srl_reg" *)
  logic [31:0] st_sin_p2_dly_q   [0:10];
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [31:0] st_sin_s26_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic        st_gsel_q         [0:1];
  (* direct_reset = "no", extract_reset = "no", srl_style = "srl_reg" *)
  logic [15:0] st_ge_dly_q       [0:8];
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [15:0] st_ge_s9_q;
  (* direct_reset = "no", extract_reset = "no", srl_style = "srl_reg" *)
  logic [15:0] st_go_dly_q       [0:8];
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [15:0] st_go_s9_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [31:0] exp_c1_q          [0:2];
  (* direct_reset = "no", extract_reset = "no", srl_style = "srl_reg" *)
  logic [31:0] exp_df_dly_q      [0:10];
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [31:0] exp_df_s11_q;
  (* direct_reset = "no", extract_reset = "no", srl_style = "srl_reg" *)
  logic [31:0] exp_c0_dly_q      [0:13];
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [31:0] exp_c0_s14_q;
  (* direct_reset = "no", extract_reset = "no", srl_style = "srl_reg" *)
  logic [8:0]  exp_int_k_dly_q   [0:22];
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [8:0]  exp_int_k_s23_q;
  (* direct_reset = "no", extract_reset = "no", srl_style = "srl_reg" *)
  logic [1:0]  exp_clamp_dly_q   [0:22];
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [1:0]  exp_clamp_s23_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [31:0] norm_xe_q         [0:2];
  (* direct_reset = "no", extract_reset = "no", srl_style = "srl_reg" *)
  logic [31:0] norm_xe_tail_q    [0:7];
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [31:0] norm_xe_s11_q;
  (* direct_reset = "no", extract_reset = "no", srl_style = "srl_reg" *)
  logic [31:0] norm_xo_dly_q     [0:10];
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [31:0] norm_xo_s11_q;
  (* direct_reset = "no", extract_reset = "no", srl_style = "srl_reg" *)
  logic [31:0] a1_save_dly_q     [0:10];
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [31:0] a1_save_s11_q;

  // Registered isolated operator input boundaries (NO keep -> 0 LUT1s, clean DSP reg packing).
  (* shreg_extract = "no" *)
  logic        sub_vld_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [31:0] sub_a_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [31:0] sub_b_q;
  (* shreg_extract = "no" *)
  logic        m0_vld_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [31:0] m0_a_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [31:0] m0_b_q;
  (* shreg_extract = "no" *)
  logic        m0b_vld_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [31:0] m0b_a_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [31:0] m0b_b_q;
  (* shreg_extract = "no" *)
  logic        prep_vld_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [31:0] prep_x_q;
  (* shreg_extract = "no" *)
  logic        bf16_ge_vld_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [31:0] bf16_ge_fp32_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [15:0] bf16_ge_bf16_q;
  (* shreg_extract = "no" *)
  logic        bf16_go_vld_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [31:0] bf16_go_fp32_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [15:0] bf16_go_bf16_q;
  (* shreg_extract = "no" *)
  logic        h1_vld_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [31:0] h1_a_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [31:0] h1_b_q;
  (* shreg_extract = "no" *)
  logic        q1_vld_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [31:0] q1_a_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [31:0] q1_b_q;
  (* shreg_extract = "no" *)
  logic        a1_vld_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [31:0] a1_a_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [31:0] a1_b_q;
  (* shreg_extract = "no" *)
  logic        h2_vld_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [31:0] h2_a_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [31:0] h2_b_q;
  (* shreg_extract = "no" *)
  logic        q2_vld_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [31:0] q2_a_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [31:0] q2_b_q;
  (* shreg_extract = "no" *)
  logic        a2_vld_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [31:0] a2_a_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [31:0] a2_b_q;

  // Registered outputs (E39).
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [1:0]  fast_client_out_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic        fast_last_out_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [63:0] fast_res_out_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [2:0]  slow_op_out_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [12:0] slow_tag_out_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [31:0] slow_a_out_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [31:0] slow_gate_out_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [31:0] slow_up_out_q;

  logic [2:0]  s0_op;
  logic [12:0] s0_tag;
  logic [15:0] s0_imm;
  logic [31:0] s0_arg_a;
  logic [31:0] s0_arg_b;
  logic [31:0] s0_inv_rms;
  logic [31:0] s0_cos;
  logic [31:0] s0_sin;
  logic [11:0] s0_gaddr;
  logic        s38_is_slow;
  logic [31:0] exp2_scaled_d;
  logic [63:0] fast_res_d;

  /* verilator lint_off UNUSEDSIGNAL */
  logic [51:0] qkn_hi_unused;
  /* verilator lint_on UNUSEDSIGNAL */

  assign s0_op         = i_s0_req0[2:0];
  assign s0_tag        = i_s0_req0[15:3];
  assign s0_imm        = i_s0_req0[31:16];
  assign s0_arg_a      = i_s0_req0[63:32];
  assign s0_arg_b      = i_s0_req0[95:64];
  assign s0_inv_rms    = i_s0_qkn_hi[31:0];
  assign s0_cos        = i_s0_qkn_hi[63:32];
  assign s0_sin        = i_s0_qkn_hi[95:64];
  assign s0_gaddr      = i_s0_qkn_hi[107:96];
  assign qkn_hi_unused = i_s0_qkn_hi[159:108];

  assign s38_is_slow   = (st_op_q[38] == airtllm_pkg::MATH_OP_RSQRT) ||
      (st_op_q[38] == airtllm_pkg::MATH_OP_RCP) ||
      (st_op_q[38] == airtllm_pkg::MATH_OP_SILU_MUL);

  // Stage-2 local synchronous reset register.
  // rtl-quality: allow sequential-block-without-reset -- Stage-2 synchronous reset register
  always_ff @(posedge i_clk) begin
    local_rst_n_q <= i_rst_n;
  end

  // Exact FP32 exponent scale poly * 2^int_k with special clamp overrides (0-ULP Golden).
  always_comb begin
    logic               poly_sign;
    logic [7:0]         poly_exp;
    logic [22:0]        poly_frac;
    logic signed [9:0]  exp_sum;
    logic [8:0]         k_val;
    logic [1:0]         cl_val;

    poly_sign = i_a2_sum_q[31];
    poly_exp  = i_a2_sum_q[30:23];
    poly_frac = i_a2_sum_q[22:0];
    k_val     = exp_int_k_s23_q;
    cl_val    = exp_clamp_s23_q;
    exp_sum   = $signed({2'b00, poly_exp}) + $signed({k_val[8], k_val});

    if (cl_val == CLAMP_NAN) begin
      exp2_scaled_d = FP32_QNAN;
    end else if (cl_val == CLAMP_ZERO) begin
      exp2_scaled_d = airtllm_pkg::FP32_ZERO;
    end else if (cl_val == CLAMP_INF) begin
      exp2_scaled_d = airtllm_pkg::FP32_POS_INF;
    end else if (poly_exp == 8'h00) begin
      exp2_scaled_d = {poly_sign, 31'd0};
    end else if (poly_exp == 8'hFF) begin
      exp2_scaled_d = i_a2_sum_q;
    end else if (exp_sum[9] || (exp_sum == 10'sd0)) begin
      exp2_scaled_d = {poly_sign, 31'd0};
    end else if (exp_sum >= 10'sd255) begin
      exp2_scaled_d = {poly_sign, 8'hFF, 23'd0};
    end else begin
      exp2_scaled_d = {poly_sign, exp_sum[7:0], poly_frac};
    end

    case (st_op_q[38])
      airtllm_pkg::MATH_OP_QKN_ROPE: fast_res_d = {i_a2_sum_q, a1_save_s11_q};
      airtllm_pkg::MATH_OP_SC_MAC:   fast_res_d = {19'd0, st_tag_s38_q, a1_save_s11_q};
      default:                       fast_res_d = {19'd0, st_tag_s38_q, exp2_scaled_d};
    endcase
  end

  // Control-only valid shift chain on Stage-2 local_rst_n_q.
  always_ff @(posedge i_clk) begin
    if (!local_rst_n_q) begin
      st_vld_q         <= 39'd0;
      sub_vld_q        <= 1'b0;
      m0_vld_q         <= 1'b0;
      m0b_vld_q        <= 1'b0;
      prep_vld_q       <= 1'b0;
      bf16_ge_vld_q    <= 1'b0;
      bf16_go_vld_q    <= 1'b0;
      h1_vld_q         <= 1'b0;
      q1_vld_q         <= 1'b0;
      a1_vld_q         <= 1'b0;
      h2_vld_q         <= 1'b0;
      q2_vld_q         <= 1'b0;
      a2_vld_q         <= 1'b0;
      fast_valid_out_q <= 1'b0;
      slow_valid_out_q <= 1'b0;
    end else begin
      st_vld_q         <= {st_vld_q[37:0], i_s0_valid};
      sub_vld_q        <= i_s0_valid && (s0_op == airtllm_pkg::MATH_OP_SUB_SCALE);
      m0_vld_q         <= st_vld_q[8] &&
          ((st_op_q[8] == airtllm_pkg::MATH_OP_SUB_SCALE) ||
           (st_op_q[8] == airtllm_pkg::MATH_OP_SILU_MUL) ||
           (st_op_q[8] == airtllm_pkg::MATH_OP_QKN_ROPE));
      m0b_vld_q        <= st_vld_q[8] && (st_op_q[8] == airtllm_pkg::MATH_OP_QKN_ROPE);
      prep_vld_q       <= st_vld_q[11] &&
          ((st_op_q[11] == airtllm_pkg::MATH_OP_SUB_SCALE) ||
           (st_op_q[11] == airtllm_pkg::MATH_OP_EXP2) ||
           (st_op_q[11] == airtllm_pkg::MATH_OP_SILU_MUL));
      bf16_ge_vld_q    <= st_vld_q[11] &&
          ((st_op_q[11] == airtllm_pkg::MATH_OP_SC_MAC) ||
           (st_op_q[11] == airtllm_pkg::MATH_OP_QKN_ROPE));
      bf16_go_vld_q    <= st_vld_q[11] && (st_op_q[11] == airtllm_pkg::MATH_OP_QKN_ROPE);
      h1_vld_q         <= st_vld_q[14] &&
          ((st_op_q[14] == airtllm_pkg::MATH_OP_SUB_SCALE) ||
           (st_op_q[14] == airtllm_pkg::MATH_OP_EXP2) ||
           (st_op_q[14] == airtllm_pkg::MATH_OP_SILU_MUL) ||
           (st_op_q[14] == airtllm_pkg::MATH_OP_QKN_ROPE));
      q1_vld_q         <= st_vld_q[14] && (st_op_q[14] == airtllm_pkg::MATH_OP_QKN_ROPE);
      a1_vld_q         <= st_vld_q[17] &&
          ((st_op_q[17] == airtllm_pkg::MATH_OP_SUB_SCALE) ||
           (st_op_q[17] == airtllm_pkg::MATH_OP_EXP2) ||
           (st_op_q[17] == airtllm_pkg::MATH_OP_SILU_MUL) ||
           (st_op_q[17] == airtllm_pkg::MATH_OP_SC_MAC) ||
           (st_op_q[17] == airtllm_pkg::MATH_OP_QKN_ROPE));
      h2_vld_q         <= st_vld_q[26] &&
          ((st_op_q[26] == airtllm_pkg::MATH_OP_SUB_SCALE) ||
           (st_op_q[26] == airtllm_pkg::MATH_OP_EXP2) ||
           (st_op_q[26] == airtllm_pkg::MATH_OP_SILU_MUL) ||
           (st_op_q[26] == airtllm_pkg::MATH_OP_QKN_ROPE));
      q2_vld_q         <= st_vld_q[26] && (st_op_q[26] == airtllm_pkg::MATH_OP_QKN_ROPE);
      a2_vld_q         <= st_vld_q[29] &&
          ((st_op_q[29] == airtllm_pkg::MATH_OP_SUB_SCALE) ||
           (st_op_q[29] == airtllm_pkg::MATH_OP_EXP2) ||
           (st_op_q[29] == airtllm_pkg::MATH_OP_SILU_MUL) ||
           (st_op_q[29] == airtllm_pkg::MATH_OP_QKN_ROPE));
      fast_valid_out_q <= st_vld_q[38] && (!s38_is_slow);
      slow_valid_out_q <= st_vld_q[38] && s38_is_slow;
    end
  end

  // Isolated single-write-port 4-BRAM QKN-gamma storage with DOA_REG=1 (reset-free).
  // rtl-quality: allow sequential-block-without-reset -- reset-free QKN-gamma BRAM
  always_ff @(posedge i_clk) begin
    if (i_s0_gwr_en) begin
      qkn_gamma_ram[i_s0_gwr_addr] <= i_s0_gwr_data;
    end
    gamma_rd_s1_q <= qkn_gamma_ram[s0_gaddr[11:1]];
    gamma_rd_s2_q <= gamma_rd_s1_q;
  end

  // Reset-free datapath, registered operator inputs, and sideband shift chains.
  // rtl-quality: allow sequential-block-without-reset -- reset-free FP32 fast-stage pipeline
  always_ff @(posedge i_clk) begin
    // Stage 0: register SUB operands and entry sideband.
    sub_a_q              <= s0_arg_a;
    sub_b_q              <= {~s0_arg_b[31], s0_arg_b[30:0]};
    st_client_dly_q[0]   <= i_s0_client;
    st_op_q[0]           <= s0_op;
    st_tag_dly_q[0]      <= s0_tag;
    st_last_dly_q[0]     <= i_s0_last;
    st_arg_a_p1_dly_q[0] <= s0_arg_a;
    st_arg_b_p1_dly_q[0] <= s0_arg_b;
    st_imm_dly_q[0]      <= s0_imm;
    st_inv_rms_dly_q[0]  <= s0_inv_rms;
    st_cos_p1_dly_q[0]   <= s0_cos;
    st_sin_p1_dly_q[0]   <= s0_sin;
    st_gsel_q[0]         <= s0_gaddr[0];
    st_gsel_q[1]         <= st_gsel_q[0];

    for (int idx = 1; idx < 38; idx = idx + 1) begin
      st_client_dly_q[idx] <= st_client_dly_q[idx - 1];
      st_tag_dly_q[idx]    <= st_tag_dly_q[idx - 1];
      st_last_dly_q[idx]   <= st_last_dly_q[idx - 1];
    end
    st_client_s38_q <= st_client_dly_q[37];
    st_tag_s38_q    <= st_tag_dly_q[37];
    st_last_s38_q   <= st_last_dly_q[37];

    for (int idx = 1; idx < 39; idx = idx + 1) begin
      st_op_q[idx] <= st_op_q[idx - 1];
    end

    for (int idx = 1; idx < 8; idx = idx + 1) begin
      st_arg_a_p1_dly_q[idx] <= st_arg_a_p1_dly_q[idx - 1];
      st_arg_b_p1_dly_q[idx] <= st_arg_b_p1_dly_q[idx - 1];
      st_inv_rms_dly_q[idx]  <= st_inv_rms_dly_q[idx - 1];
    end
    st_arg_a_s8_q   <= st_arg_a_p1_dly_q[7];
    st_arg_a_s9_q   <= st_arg_a_s8_q;
    st_arg_a_s10_q  <= st_arg_a_s9_q;
    st_arg_a_s11_q  <= st_arg_a_s10_q;
    st_inv_rms_s8_q <= st_inv_rms_dly_q[7];

    st_arg_a_tail_q[0] <= st_arg_a_s11_q;
    for (int idx = 1; idx < 26; idx = idx + 1) begin
      st_arg_a_tail_q[idx] <= st_arg_a_tail_q[idx - 1];
    end
    st_arg_a_s38_q <= st_arg_a_tail_q[25];

    st_arg_b_s8_q        <= st_arg_b_p1_dly_q[7];
    st_arg_b_p2_dly_q[0] <= st_arg_b_s8_q;
    for (int idx = 1; idx < 8; idx = idx + 1) begin
      st_arg_b_p2_dly_q[idx] <= st_arg_b_p2_dly_q[idx - 1];
    end
    st_arg_b_s17_q     <= st_arg_b_p2_dly_q[7];
    st_arg_b_tail_q[0] <= st_arg_b_s17_q;
    for (int idx = 1; idx < 20; idx = idx + 1) begin
      st_arg_b_tail_q[idx] <= st_arg_b_tail_q[idx - 1];
    end
    st_arg_b_s38_q <= st_arg_b_tail_q[19];

    for (int idx = 1; idx < 11; idx = idx + 1) begin
      st_imm_dly_q[idx] <= st_imm_dly_q[idx - 1];
    end
    st_imm_s11_q <= st_imm_dly_q[10];

    for (int idx = 1; idx < 14; idx = idx + 1) begin
      st_cos_p1_dly_q[idx] <= st_cos_p1_dly_q[idx - 1];
      st_sin_p1_dly_q[idx] <= st_sin_p1_dly_q[idx - 1];
    end
    st_cos_s14_q       <= st_cos_p1_dly_q[13];
    st_sin_s14_q       <= st_sin_p1_dly_q[13];
    st_cos_p2_dly_q[0] <= st_cos_s14_q;
    st_sin_p2_dly_q[0] <= st_sin_s14_q;
    for (int idx = 1; idx < 11; idx = idx + 1) begin
      st_cos_p2_dly_q[idx] <= st_cos_p2_dly_q[idx - 1];
      st_sin_p2_dly_q[idx] <= st_sin_p2_dly_q[idx - 1];
    end
    st_cos_s26_q <= st_cos_p2_dly_q[10];
    st_sin_s26_q <= st_sin_p2_dly_q[10];

    // Stage 2: unpack 2xBF16 QKN-gamma pair after DOA_REG=1 BRAM latency.
    st_ge_dly_q[0] <= st_gsel_q[1] ? gamma_rd_s2_q[47:32] : gamma_rd_s2_q[15:0];
    st_go_dly_q[0] <= st_gsel_q[1] ? gamma_rd_s2_q[63:48] : gamma_rd_s2_q[31:16];
    for (int idx = 1; idx < 9; idx = idx + 1) begin
      st_ge_dly_q[idx] <= st_ge_dly_q[idx - 1];
      st_go_dly_q[idx] <= st_go_dly_q[idx - 1];
    end
    st_ge_s9_q <= st_ge_dly_q[8];
    st_go_s9_q <= st_go_dly_q[8];

    // Stage 9: register m0 (scale/QKN-even) and m0b (QKN-odd) operands (post add_p8).
    case (st_op_q[8])
      airtllm_pkg::MATH_OP_SUB_SCALE: begin
        m0_a_q <= i_sub_sum_q;
        m0_b_q <= airtllm_pkg::FP32_LOG2E;
      end
      airtllm_pkg::MATH_OP_SILU_MUL: begin
        m0_a_q <= {~st_arg_a_s8_q[31], st_arg_a_s8_q[30:0]};
        m0_b_q <= airtllm_pkg::FP32_LOG2E;
      end
      default: begin
        m0_a_q <= st_arg_a_s8_q;
        m0_b_q <= st_inv_rms_s8_q;
      end
    endcase
    m0b_a_q <= st_arg_b_s8_q;
    m0b_b_q <= st_inv_rms_s8_q;

    // Stage 12: register EXP2_PREP and BF16 1-DSP multiplier operands.
    prep_x_q <= (st_op_q[11] == airtllm_pkg::MATH_OP_EXP2) ? st_arg_a_s11_q : i_m0_prod_q;
    if (st_op_q[11] == airtllm_pkg::MATH_OP_SC_MAC) begin
      bf16_ge_fp32_q <= st_arg_a_s11_q;
      bf16_ge_bf16_q <= st_imm_s11_q;
    end else begin
      bf16_ge_fp32_q <= i_m0_prod_q;
      bf16_ge_bf16_q <= st_ge_s9_q;
    end
    bf16_go_fp32_q <= i_m0b_prod_q;
    bf16_go_bf16_q <= st_go_s9_q;

    // Stage 15: register Horner-1 / RoPE-1 MUL operands and capture coefficients.
    if (st_op_q[14] == airtllm_pkg::MATH_OP_QKN_ROPE) begin
      h1_a_q <= i_bf16_ge_prod_q;
      h1_b_q <= st_cos_s14_q;
    end else begin
      h1_a_q <= i_prep_df_q;
      h1_b_q <= i_prep_c2_q;
    end
    q1_a_q             <= i_bf16_go_prod_q;
    q1_b_q             <= st_sin_s14_q;
    exp_c1_q[0]        <= i_prep_c1_q;
    exp_df_dly_q[0]    <= i_prep_df_q;
    exp_c0_dly_q[0]    <= i_prep_c0_q;
    exp_int_k_dly_q[0] <= i_prep_int_k_q;
    exp_clamp_dly_q[0] <= i_prep_clamp_q;
    norm_xe_q[0]       <= i_bf16_ge_prod_q;
    norm_xo_dly_q[0]   <= i_bf16_go_prod_q;

    for (int idx = 1; idx < 3; idx = idx + 1) begin
      exp_c1_q[idx]  <= exp_c1_q[idx - 1];
      norm_xe_q[idx] <= norm_xe_q[idx - 1];
    end
    norm_xe_tail_q[0] <= norm_xe_q[2];
    for (int idx = 1; idx < 8; idx = idx + 1) begin
      norm_xe_tail_q[idx] <= norm_xe_tail_q[idx - 1];
    end
    norm_xe_s11_q <= norm_xe_tail_q[7];

    for (int idx = 1; idx < 11; idx = idx + 1) begin
      exp_df_dly_q[idx]  <= exp_df_dly_q[idx - 1];
      norm_xo_dly_q[idx] <= norm_xo_dly_q[idx - 1];
    end
    exp_df_s11_q  <= exp_df_dly_q[10];
    norm_xo_s11_q <= norm_xo_dly_q[10];

    for (int idx = 1; idx < 14; idx = idx + 1) begin
      exp_c0_dly_q[idx] <= exp_c0_dly_q[idx - 1];
    end
    exp_c0_s14_q <= exp_c0_dly_q[13];

    for (int idx = 1; idx < 23; idx = idx + 1) begin
      exp_int_k_dly_q[idx] <= exp_int_k_dly_q[idx - 1];
      exp_clamp_dly_q[idx] <= exp_clamp_dly_q[idx - 1];
    end
    exp_int_k_s23_q <= exp_int_k_dly_q[22];
    exp_clamp_s23_q <= exp_clamp_dly_q[22];

    // Stage 18: register Horner-1 / RoPE-even / SC_MAC ADD operands (add_p8).
    case (st_op_q[17])
      airtllm_pkg::MATH_OP_QKN_ROPE: begin
        a1_a_q <= i_h1_prod_q;
        a1_b_q <= {~i_q1_prod_q[31], i_q1_prod_q[30:0]};
      end
      airtllm_pkg::MATH_OP_SC_MAC: begin
        a1_a_q <= norm_xe_q[2];
        a1_b_q <= st_arg_b_s17_q;
      end
      default: begin
        a1_a_q <= exp_c1_q[2];
        a1_b_q <= i_h1_prod_q;
      end
    endcase

    // Stage 27: register Horner-2 / RoPE-2 MUL operands and save a1 result (y_e / sc_mac).
    a1_save_dly_q[0] <= i_a1_sum_q;
    for (int idx = 1; idx < 11; idx = idx + 1) begin
      a1_save_dly_q[idx] <= a1_save_dly_q[idx - 1];
    end
    a1_save_s11_q <= a1_save_dly_q[10];
    if (st_op_q[26] == airtllm_pkg::MATH_OP_QKN_ROPE) begin
      h2_a_q <= norm_xo_s11_q;
      h2_b_q <= st_cos_s26_q;
    end else begin
      h2_a_q <= exp_df_s11_q;
      h2_b_q <= i_a1_sum_q;
    end
    q2_a_q <= norm_xe_s11_q;
    q2_b_q <= st_sin_s26_q;

    // Stage 30: register Horner-2 / RoPE-odd ADD operands (add_p8).
    if (st_op_q[29] == airtllm_pkg::MATH_OP_QKN_ROPE) begin
      a2_a_q <= i_h2_prod_q;
      a2_b_q <= i_q2_prod_q;
    end else begin
      a2_a_q <= exp_c0_s14_q;
      a2_b_q <= i_h2_prod_q;
    end

    // Stage 39: register final fast response and slow-stage handoff payload.
    fast_client_out_q <= st_client_s38_q;
    fast_last_out_q   <= st_last_s38_q;
    fast_res_out_q    <= fast_res_d;
    slow_op_out_q     <= st_op_q[38];
    slow_tag_out_q    <= st_tag_s38_q;
    slow_a_out_q      <= (st_op_q[38] == airtllm_pkg::MATH_OP_SILU_MUL) ?
        exp2_scaled_d : st_arg_a_s38_q;
    slow_gate_out_q   <= st_arg_a_s38_q;
    slow_up_out_q     <= st_arg_b_s38_q;
  end

  assign o_sub_valid_q     = sub_vld_q;
  assign o_sub_a_q         = sub_a_q;
  assign o_sub_b_q         = sub_b_q;
  assign o_m0_valid_q      = m0_vld_q;
  assign o_m0_a_q          = m0_a_q;
  assign o_m0_b_q          = m0_b_q;
  assign o_m0b_valid_q     = m0b_vld_q;
  assign o_m0b_a_q         = m0b_a_q;
  assign o_m0b_b_q         = m0b_b_q;
  assign o_prep_valid_q    = prep_vld_q;
  assign o_prep_x_q        = prep_x_q;
  assign o_bf16_ge_valid_q = bf16_ge_vld_q;
  assign o_bf16_ge_fp32_q  = bf16_ge_fp32_q;
  assign o_bf16_ge_bf16_q  = bf16_ge_bf16_q;
  assign o_bf16_go_valid_q = bf16_go_vld_q;
  assign o_bf16_go_fp32_q  = bf16_go_fp32_q;
  assign o_bf16_go_bf16_q  = bf16_go_bf16_q;
  assign o_h1_valid_q      = h1_vld_q;
  assign o_h1_a_q          = h1_a_q;
  assign o_h1_b_q          = h1_b_q;
  assign o_q1_valid_q      = q1_vld_q;
  assign o_q1_a_q          = q1_a_q;
  assign o_q1_b_q          = q1_b_q;
  assign o_a1_valid_q      = a1_vld_q;
  assign o_a1_a_q          = a1_a_q;
  assign o_a1_b_q          = a1_b_q;
  assign o_h2_valid_q      = h2_vld_q;
  assign o_h2_a_q          = h2_a_q;
  assign o_h2_b_q          = h2_b_q;
  assign o_q2_valid_q      = q2_vld_q;
  assign o_q2_a_q          = q2_a_q;
  assign o_q2_b_q          = q2_b_q;
  assign o_a2_valid_q      = a2_vld_q;
  assign o_a2_a_q          = a2_a_q;
  assign o_a2_b_q          = a2_b_q;
  assign o_fast_valid_q    = fast_valid_out_q;
  assign o_fast_client_q   = fast_client_out_q;
  assign o_fast_last_q     = fast_last_out_q;
  assign o_fast_res_q      = fast_res_out_q;
  assign o_slow_valid_q    = slow_valid_out_q;
  assign o_slow_client_q   = fast_client_out_q;
  assign o_slow_op_q       = slow_op_out_q;
  assign o_slow_tag_q      = slow_tag_out_q;
  assign o_slow_last_q     = fast_last_out_q;
  assign o_slow_a_q        = slow_a_out_q;
  assign o_slow_gate_q     = slow_gate_out_q;
  assign o_slow_up_q       = slow_up_out_q;
endmodule
