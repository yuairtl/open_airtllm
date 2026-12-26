// Wiring-only 8x FP32 adder bank computing ((ch0 + ch1) + ch2_d8) over 16 cycles.
// RTL_STRUCTURE: wiring
// RTL_CHILD_INSTANCE_SITES: 8
module airtllm_ar_fp32_bank (
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic         i_clk,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic         i_s0_valid,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic [127:0] i_ch0_data,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic [127:0] i_ch1_data,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic [127:0] i_ch2_d3_data,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  output logic [3:0]   o_sum_valid_q,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  output logic [127:0] o_sum_data_q
);
  logic [3:0]   s0_valid_q;
  logic [127:0] s0_sum_q;

  // Stage 0: 4-lane FP32 sum (ch0 + ch1), 8-cycle latency (add_p8).
  airtllm_fp32_add_p8 u_add_s0_l0 (
    .i_clk         (i_clk),
    .i_op_valid    (i_s0_valid),
    .i_op_a        (i_ch0_data[31:0]),
    .i_op_b        (i_ch1_data[31:0]),
    .o_sum_valid_q (s0_valid_q[0]),
    .o_sum_fp32_q  (s0_sum_q[31:0])
  );

  airtllm_fp32_add_p8 u_add_s0_l1 (
    .i_clk         (i_clk),
    .i_op_valid    (i_s0_valid),
    .i_op_a        (i_ch0_data[63:32]),
    .i_op_b        (i_ch1_data[63:32]),
    .o_sum_valid_q (s0_valid_q[1]),
    .o_sum_fp32_q  (s0_sum_q[63:32])
  );

  airtllm_fp32_add_p8 u_add_s0_l2 (
    .i_clk         (i_clk),
    .i_op_valid    (i_s0_valid),
    .i_op_a        (i_ch0_data[95:64]),
    .i_op_b        (i_ch1_data[95:64]),
    .o_sum_valid_q (s0_valid_q[2]),
    .o_sum_fp32_q  (s0_sum_q[95:64])
  );

  airtllm_fp32_add_p8 u_add_s0_l3 (
    .i_clk         (i_clk),
    .i_op_valid    (i_s0_valid),
    .i_op_a        (i_ch0_data[127:96]),
    .i_op_b        (i_ch1_data[127:96]),
    .o_sum_valid_q (s0_valid_q[3]),
    .o_sum_fp32_q  (s0_sum_q[127:96])
  );

  // Stage 1: 4-lane FP32 sum ((ch0 + ch1) + ch2_d8), 8-cycle latency (add_p8).
  airtllm_fp32_add_p8 u_add_s1_l0 (
    .i_clk         (i_clk),
    .i_op_valid    (s0_valid_q[0]),
    .i_op_a        (s0_sum_q[31:0]),
    .i_op_b        (i_ch2_d3_data[31:0]),
    .o_sum_valid_q (o_sum_valid_q[0]),
    .o_sum_fp32_q  (o_sum_data_q[31:0])
  );

  airtllm_fp32_add_p8 u_add_s1_l1 (
    .i_clk         (i_clk),
    .i_op_valid    (s0_valid_q[1]),
    .i_op_a        (s0_sum_q[63:32]),
    .i_op_b        (i_ch2_d3_data[63:32]),
    .o_sum_valid_q (o_sum_valid_q[1]),
    .o_sum_fp32_q  (o_sum_data_q[63:32])
  );

  airtllm_fp32_add_p8 u_add_s1_l2 (
    .i_clk         (i_clk),
    .i_op_valid    (s0_valid_q[2]),
    .i_op_a        (s0_sum_q[95:64]),
    .i_op_b        (i_ch2_d3_data[95:64]),
    .o_sum_valid_q (o_sum_valid_q[2]),
    .o_sum_fp32_q  (o_sum_data_q[95:64])
  );

  airtllm_fp32_add_p8 u_add_s1_l3 (
    .i_clk         (i_clk),
    .i_op_valid    (s0_valid_q[3]),
    .i_op_a        (s0_sum_q[127:96]),
    .i_op_b        (i_ch2_d3_data[127:96]),
    .o_sum_valid_q (o_sum_valid_q[3]),
    .o_sum_fp32_q  (o_sum_data_q[127:96])
  );
endmodule
