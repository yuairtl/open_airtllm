// Pure wiring 1-lane fast math stage (core + fast_ops + exp2_prep).
// RTL_STRUCTURE: wiring
// RTL_CHILD_INSTANCE_SITES: 3
module airtllm_fp32_fast_stage (
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic         i_clk,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic         i_rst_n,
  // Registered Stage-0 request and QKN/gamma-write inputs from stream_pipe_core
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
  // Registered fast-op completion output (E24)
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         o_fast_valid_q,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [1:0]   o_fast_client_q,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         o_fast_last_q,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [63:0]  o_fast_res_q,
  // Registered handoff to slow_stage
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
  logic        sub_valid_q;
  logic [31:0] sub_a_q;
  logic [31:0] sub_b_q;
  logic [31:0] sub_sum_q;
  logic        m0_valid_q;
  logic [31:0] m0_a_q;
  logic [31:0] m0_b_q;
  logic [31:0] m0_prod_q;
  logic        m0b_valid_q;
  logic [31:0] m0b_a_q;
  logic [31:0] m0b_b_q;
  logic [31:0] m0b_prod_q;
  logic        prep_valid_q;
  logic [31:0] prep_x_q;
  logic [31:0] prep_c0_q;
  logic [31:0] prep_c1_q;
  logic [31:0] prep_c2_q;
  logic [31:0] prep_df_q;
  logic [8:0]  prep_int_k_q;
  logic [1:0]  prep_clamp_q;
  logic        bf16_ge_valid_q;
  logic [31:0] bf16_ge_fp32_q;
  logic [15:0] bf16_ge_bf16_q;
  logic [31:0] bf16_ge_prod_q;
  logic        bf16_go_valid_q;
  logic [31:0] bf16_go_fp32_q;
  logic [15:0] bf16_go_bf16_q;
  logic [31:0] bf16_go_prod_q;
  logic        h1_valid_q;
  logic [31:0] h1_a_q;
  logic [31:0] h1_b_q;
  logic [31:0] h1_prod_q;
  logic        q1_valid_q;
  logic [31:0] q1_a_q;
  logic [31:0] q1_b_q;
  logic [31:0] q1_prod_q;
  logic        a1_valid_q;
  logic [31:0] a1_a_q;
  logic [31:0] a1_b_q;
  logic [31:0] a1_sum_q;
  logic        h2_valid_q;
  logic [31:0] h2_a_q;
  logic [31:0] h2_b_q;
  logic [31:0] h2_prod_q;
  logic        q2_valid_q;
  logic [31:0] q2_a_q;
  logic [31:0] q2_b_q;
  logic [31:0] q2_prod_q;
  logic        a2_valid_q;
  logic [31:0] a2_a_q;
  logic [31:0] a2_b_q;
  logic [31:0] a2_sum_q;

  /* verilator lint_off UNUSEDSIGNAL */
  logic        prep_vld_unused_q;
  /* verilator lint_on UNUSEDSIGNAL */

  airtllm_fp32_fast_stage_core u_core (
    .i_clk             (i_clk),
    .i_rst_n           (i_rst_n),
    .i_s0_valid        (i_s0_valid),
    .i_s0_client       (i_s0_client),
    .i_s0_last         (i_s0_last),
    .i_s0_req0         (i_s0_req0),
    .i_s0_qkn_hi       (i_s0_qkn_hi),
    .i_s0_gwr_en       (i_s0_gwr_en),
    .i_s0_gwr_addr     (i_s0_gwr_addr),
    .i_s0_gwr_data     (i_s0_gwr_data),
    .o_sub_valid_q     (sub_valid_q),
    .o_sub_a_q         (sub_a_q),
    .o_sub_b_q         (sub_b_q),
    .i_sub_sum_q       (sub_sum_q),
    .o_m0_valid_q      (m0_valid_q),
    .o_m0_a_q          (m0_a_q),
    .o_m0_b_q          (m0_b_q),
    .i_m0_prod_q       (m0_prod_q),
    .o_m0b_valid_q     (m0b_valid_q),
    .o_m0b_a_q         (m0b_a_q),
    .o_m0b_b_q         (m0b_b_q),
    .i_m0b_prod_q      (m0b_prod_q),
    .o_prep_valid_q    (prep_valid_q),
    .o_prep_x_q        (prep_x_q),
    .i_prep_c0_q       (prep_c0_q),
    .i_prep_c1_q       (prep_c1_q),
    .i_prep_c2_q       (prep_c2_q),
    .i_prep_df_q       (prep_df_q),
    .i_prep_int_k_q    (prep_int_k_q),
    .i_prep_clamp_q    (prep_clamp_q),
    .o_bf16_ge_valid_q (bf16_ge_valid_q),
    .o_bf16_ge_fp32_q  (bf16_ge_fp32_q),
    .o_bf16_ge_bf16_q  (bf16_ge_bf16_q),
    .i_bf16_ge_prod_q  (bf16_ge_prod_q),
    .o_bf16_go_valid_q (bf16_go_valid_q),
    .o_bf16_go_fp32_q  (bf16_go_fp32_q),
    .o_bf16_go_bf16_q  (bf16_go_bf16_q),
    .i_bf16_go_prod_q  (bf16_go_prod_q),
    .o_h1_valid_q      (h1_valid_q),
    .o_h1_a_q          (h1_a_q),
    .o_h1_b_q          (h1_b_q),
    .i_h1_prod_q       (h1_prod_q),
    .o_q1_valid_q      (q1_valid_q),
    .o_q1_a_q          (q1_a_q),
    .o_q1_b_q          (q1_b_q),
    .i_q1_prod_q       (q1_prod_q),
    .o_a1_valid_q      (a1_valid_q),
    .o_a1_a_q          (a1_a_q),
    .o_a1_b_q          (a1_b_q),
    .i_a1_sum_q        (a1_sum_q),
    .o_h2_valid_q      (h2_valid_q),
    .o_h2_a_q          (h2_a_q),
    .o_h2_b_q          (h2_b_q),
    .i_h2_prod_q       (h2_prod_q),
    .o_q2_valid_q      (q2_valid_q),
    .o_q2_a_q          (q2_a_q),
    .o_q2_b_q          (q2_b_q),
    .i_q2_prod_q       (q2_prod_q),
    .o_a2_valid_q      (a2_valid_q),
    .o_a2_a_q          (a2_a_q),
    .o_a2_b_q          (a2_b_q),
    .i_a2_sum_q        (a2_sum_q),
    .o_fast_valid_q    (o_fast_valid_q),
    .o_fast_client_q   (o_fast_client_q),
    .o_fast_last_q     (o_fast_last_q),
    .o_fast_res_q      (o_fast_res_q),
    .o_slow_valid_q    (o_slow_valid_q),
    .o_slow_client_q   (o_slow_client_q),
    .o_slow_op_q       (o_slow_op_q),
    .o_slow_tag_q      (o_slow_tag_q),
    .o_slow_last_q     (o_slow_last_q),
    .o_slow_a_q        (o_slow_a_q),
    .o_slow_gate_q     (o_slow_gate_q),
    .o_slow_up_q       (o_slow_up_q)
  );

  airtllm_fp32_fast_ops u_fast_ops (
    .i_clk            (i_clk),
    .i_sub_valid      (sub_valid_q),
    .i_sub_a          (sub_a_q),
    .i_sub_b          (sub_b_q),
    .o_sub_sum_q      (sub_sum_q),
    .i_m0_valid       (m0_valid_q),
    .i_m0_a           (m0_a_q),
    .i_m0_b           (m0_b_q),
    .o_m0_prod_q      (m0_prod_q),
    .i_m0b_valid      (m0b_valid_q),
    .i_m0b_a          (m0b_a_q),
    .i_m0b_b          (m0b_b_q),
    .o_m0b_prod_q     (m0b_prod_q),
    .i_bf16_ge_valid  (bf16_ge_valid_q),
    .i_bf16_ge_fp32   (bf16_ge_fp32_q),
    .i_bf16_ge_bf16   (bf16_ge_bf16_q),
    .o_bf16_ge_prod_q (bf16_ge_prod_q),
    .i_bf16_go_valid  (bf16_go_valid_q),
    .i_bf16_go_fp32   (bf16_go_fp32_q),
    .i_bf16_go_bf16   (bf16_go_bf16_q),
    .o_bf16_go_prod_q (bf16_go_prod_q),
    .i_h1_valid       (h1_valid_q),
    .i_h1_a           (h1_a_q),
    .i_h1_b           (h1_b_q),
    .o_h1_prod_q      (h1_prod_q),
    .i_q1_valid       (q1_valid_q),
    .i_q1_a           (q1_a_q),
    .i_q1_b           (q1_b_q),
    .o_q1_prod_q      (q1_prod_q),
    .i_a1_valid       (a1_valid_q),
    .i_a1_a           (a1_a_q),
    .i_a1_b           (a1_b_q),
    .o_a1_sum_q       (a1_sum_q),
    .i_h2_valid       (h2_valid_q),
    .i_h2_a           (h2_a_q),
    .i_h2_b           (h2_b_q),
    .o_h2_prod_q      (h2_prod_q),
    .i_q2_valid       (q2_valid_q),
    .i_q2_a           (q2_a_q),
    .i_q2_b           (q2_b_q),
    .o_q2_prod_q      (q2_prod_q),
    .i_a2_valid       (a2_valid_q),
    .i_a2_a           (a2_a_q),
    .i_a2_b           (a2_b_q),
    .o_a2_sum_q       (a2_sum_q)
  );

  airtllm_fp32_exp2_prep u_exp2_prep (
    .i_clk          (i_clk),
    .i_op_valid     (prep_valid_q),
    .i_x_fp32       (prep_x_q),
    .o_prep_valid_q (prep_vld_unused_q),
    .o_c0_fp32_q    (prep_c0_q),
    .o_c1_fp32_q    (prep_c1_q),
    .o_c2_fp32_q    (prep_c2_q),
    .o_df_fp32_q    (prep_df_q),
    .o_int_k_q      (prep_int_k_q),
    .o_clamp_mode_q (prep_clamp_q)
  );
endmodule
