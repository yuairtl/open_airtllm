// 8-cycle pipelined, reset-free IEEE-754 RNE FP32 adder wrapper (AMD floating_point:7.1 IP).
// RTL_STRUCTURE: behavioral
// RTL_CHILD_INSTANCE_SITES: 2
module airtllm_fp32_add_p8 (
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic        i_clk,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic        i_op_valid,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic [31:0] i_op_a,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic [31:0] i_op_b,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  output logic        o_sum_valid_q,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  output logic [31:0] o_sum_fp32_q
);
`ifdef SYNTHESIS
  // Vivado synthesis: AMD floating_point:7.1 (Add_Subtract, Full_Usage, Latency=8, NonBlocking).
  airtllm_fp32_add_ip u_fp_add_ip (
    .aclk                 (i_clk),
    .s_axis_a_tvalid      (i_op_valid),
    .s_axis_a_tdata       (i_op_a),
    .s_axis_b_tvalid      (i_op_valid),
    .s_axis_b_tdata       (i_op_b),
    .m_axis_result_tvalid (o_sum_valid_q),
    .m_axis_result_tdata  (o_sum_fp32_q)
  );
`else
  // Simulation model: exact 8-cycle (3 + 5) IEEE-754 RNE + FTZ 0-ULP behavioral pipeline.
  logic        add_p3_valid_q;
  logic [31:0] add_p3_sum_q;

  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [4:0]  dly_valid_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [31:0] dly_sum_q [0:4];

  airtllm_fp32_add_p3 u_add_ref (
    .i_clk         (i_clk),
    .i_op_valid    (i_op_valid),
    .i_op_a        (i_op_a),
    .i_op_b        (i_op_b),
    .o_sum_valid_q (add_p3_valid_q),
    .o_sum_fp32_q  (add_p3_sum_q)
  );

  // rtl-quality: allow sequential-block-without-reset -- reset-free FP32 simulation delay match
  always_ff @(posedge i_clk) begin
    dly_valid_q <= {dly_valid_q[3:0], add_p3_valid_q};
    dly_sum_q[0] <= add_p3_sum_q;
    for (int idx = 1; idx < 5; idx = idx + 1) begin
      dly_sum_q[idx] <= dly_sum_q[idx - 1];
    end
  end

  assign o_sum_valid_q = dly_valid_q[4];
  assign o_sum_fp32_q  = dly_sum_q[4];
`endif
endmodule
