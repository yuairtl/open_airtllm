// Wiring-only 2-step (28-cycle) Newton-Raphson rsqrt cascade.
// RTL_STRUCTURE: wiring
// RTL_CHILD_INSTANCE_SITES: 2
module airtllm_fp32_nr_pair (
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic        i_clk,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic        i_nr_valid,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic [31:0] i_y_seed,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic [31:0] i_half_x,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  output logic        o_nr_valid_q,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  output logic [31:0] o_y_final_q
);
  logic        step_a_valid_q;
  logic [31:0] step_a_y_q;
  logic [31:0] step_a_hx_q;
  /* verilator lint_off UNUSEDSIGNAL */
  logic [31:0] step_b_hx_unused_q;
  /* verilator lint_on UNUSEDSIGNAL */

  airtllm_fp32_nr_step u_nr_step_a (
    .i_clk          (i_clk),
    .i_nr_valid     (i_nr_valid),
    .i_y_in         (i_y_seed),
    .i_half_x_in    (i_half_x),
    .o_nr_valid_q   (step_a_valid_q),
    .o_y_out_q      (step_a_y_q),
    .o_half_x_out_q (step_a_hx_q)
  );

  airtllm_fp32_nr_step u_nr_step_b (
    .i_clk          (i_clk),
    .i_nr_valid     (step_a_valid_q),
    .i_y_in         (step_a_y_q),
    .i_half_x_in    (step_a_hx_q),
    .o_nr_valid_q   (o_nr_valid_q),
    .o_y_out_q      (o_y_final_q),
    .o_half_x_out_q (step_b_hx_unused_q)
  );
endmodule
