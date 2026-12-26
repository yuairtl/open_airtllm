// Pure wiring slow math stage (core + 28-cycle nr_pair + slow_ops).
// RTL_STRUCTURE: wiring
// RTL_CHILD_INSTANCE_SITES: 3
module airtllm_fp32_slow_stage (
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic        i_clk,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic        i_rst_n,
  // Registered handoff from fast_stage
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic        i_slow_valid,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic [1:0]  i_slow_client,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic [2:0]  i_slow_op,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic [12:0] i_slow_tag,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic        i_slow_last,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic [31:0] i_slow_a,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic [31:0] i_slow_gate,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic [31:0] i_slow_up,
  // Registered slow completion output
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic        o_slow_valid_q,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [1:0]  o_slow_client_q,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [12:0] o_slow_tag_q,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic        o_slow_last_q,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [31:0] o_slow_res_q
);
  logic        nr_valid_q;
  logic [31:0] nr_y_seed_q;
  logic [31:0] nr_half_x_q;
  logic [31:0] nr_y_final_q;
  logic        denom_valid_q;
  logic [31:0] exp2_val_q;
  logic [31:0] denom_sum_q;
  logic        rcp_valid_q;
  logic [31:0] rsqrt_val_q;
  logic [31:0] rcp_raw_q;
  logic        gs_valid_q;
  logic [31:0] gate_val_q;
  logic [31:0] sig_val_q;
  logic        out_valid_q;
  logic [31:0] up_val_q;
  logic [31:0] silu_prod_q;

  /* verilator lint_off UNUSEDSIGNAL */
  logic        nr_vld_unused_q;
  logic [31:0] gs_prod_unused_q;
  /* verilator lint_on UNUSEDSIGNAL */

  airtllm_fp32_slow_stage_core u_core (
    .i_clk           (i_clk),
    .i_rst_n         (i_rst_n),
    .i_slow_valid    (i_slow_valid),
    .i_slow_client   (i_slow_client),
    .i_slow_op       (i_slow_op),
    .i_slow_tag      (i_slow_tag),
    .i_slow_last     (i_slow_last),
    .i_slow_a        (i_slow_a),
    .i_slow_gate     (i_slow_gate),
    .i_slow_up       (i_slow_up),
    .o_nr_valid_q    (nr_valid_q),
    .o_nr_y_seed_q   (nr_y_seed_q),
    .o_nr_half_x_q   (nr_half_x_q),
    .i_nr_y_final_q  (nr_y_final_q),
    .o_denom_valid_q (denom_valid_q),
    .o_exp2_val_q    (exp2_val_q),
    .i_denom_sum_q   (denom_sum_q),
    .o_rcp_valid_q   (rcp_valid_q),
    .o_rsqrt_val_q   (rsqrt_val_q),
    .i_rcp_raw_q     (rcp_raw_q),
    .o_gs_valid_q    (gs_valid_q),
    .o_gate_val_q    (gate_val_q),
    .o_sig_val_q     (sig_val_q),
    .o_out_valid_q   (out_valid_q),
    .o_up_val_q      (up_val_q),
    .i_silu_prod_q   (silu_prod_q),
    .o_slow_valid_q  (o_slow_valid_q),
    .o_slow_client_q (o_slow_client_q),
    .o_slow_tag_q    (o_slow_tag_q),
    .o_slow_last_q   (o_slow_last_q),
    .o_slow_res_q    (o_slow_res_q)
  );

  airtllm_fp32_nr_pair u_nr_pair (
    .i_clk        (i_clk),
    .i_nr_valid   (nr_valid_q),
    .i_y_seed     (nr_y_seed_q),
    .i_half_x     (nr_half_x_q),
    .o_nr_valid_q (nr_vld_unused_q),
    .o_y_final_q  (nr_y_final_q)
  );

  airtllm_fp32_slow_ops u_slow_ops (
    .i_clk         (i_clk),
    .i_denom_valid (denom_valid_q),
    .i_exp2_val    (exp2_val_q),
    .o_denom_sum_q (denom_sum_q),
    .i_rcp_valid   (rcp_valid_q),
    .i_rsqrt_val   (rsqrt_val_q),
    .o_rcp_raw_q   (rcp_raw_q),
    .i_gs_valid    (gs_valid_q),
    .i_gate_val    (gate_val_q),
    .i_sig_val     (sig_val_q),
    .o_gs_prod_q   (gs_prod_unused_q),
    .i_out_valid   (out_valid_q),
    .i_up_val      (up_val_q),
    .o_silu_prod_q (silu_prod_q)
  );
endmodule
