// Pure wiring wrapper connecting 12-BRAM36 row buffer core to 8-lane FP32 RMW adder bank.
// RTL_STRUCTURE: wiring
// RTL_CHILD_INSTANCE_SITES: 2
module airtllm_pf_row_buf (
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic         i_clk,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic         i_rst_n,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         i_pf_ctrl_valid,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic [63:0]  i_pf_ctrl_word,
  // Single monotonic 128-bit write stream from folded u_pf_deq
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         i_deq_valid,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic [127:0] i_deq_data,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic [2:0]   i_deq_row,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic [8:0]   i_deq_word,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         i_deq_half,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         i_deq_rmw,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         i_deq_op_last,
  // Fused-MLP 64-bit read port (fixed 2-cycle latency: rd_en @ T -> rd_valid @ T+2)
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         i_fu_row_rd_en,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic [12:0]  i_fu_row_rd_addr,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [63:0]  o_fu_row_rd_data_q,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         o_fu_row_rd_valid_q,
  // FA-2 QK-Norm 64-bit read port (fixed 2-cycle latency: rd_en @ T -> rd_valid @ T+2)
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         i_fa2_row_rd_en,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic [12:0]  i_fa2_row_rd_addr,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [63:0]  o_fa2_row_rd_data_q,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         o_fa2_row_rd_valid_q,
  // Internal 128-bit read port to airtllm_pf_drain_topk (fixed 2-cycle latency)
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         i_drain_rd_en,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic [11:0]  i_drain_rd_addr,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [127:0] o_drain_rd_data_q,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         o_drain_rd_valid_q,
  // Completion pulse and status outputs
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         o_row_store_done_q,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         o_row_buf_busy_q,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         o_row_buf_err_q
);
  logic         rmw_op_valid;
  logic [255:0] rmw_op_a_vec;
  logic [255:0] rmw_op_b_vec;
  logic [255:0] rmw_sum_vec;

  airtllm_pf_row_buf_core u_core (
    .i_clk                (i_clk),
    .i_rst_n              (i_rst_n),
    .i_pf_ctrl_valid      (i_pf_ctrl_valid),
    .i_pf_ctrl_word       (i_pf_ctrl_word),
    .i_deq_valid          (i_deq_valid),
    .i_deq_data           (i_deq_data),
    .i_deq_row            (i_deq_row),
    .i_deq_word           (i_deq_word),
    .i_deq_half           (i_deq_half),
    .i_deq_rmw            (i_deq_rmw),
    .i_deq_op_last        (i_deq_op_last),
    .o_rmw_valid_q        (rmw_op_valid),
    .o_rmw_a_vec_q        (rmw_op_a_vec),
    .o_rmw_b_vec_q        (rmw_op_b_vec),
    .i_rmw_sum_vec        (rmw_sum_vec),
    .i_fu_row_rd_en       (i_fu_row_rd_en),
    .i_fu_row_rd_addr     (i_fu_row_rd_addr),
    .o_fu_row_rd_data_q   (o_fu_row_rd_data_q),
    .o_fu_row_rd_valid_q  (o_fu_row_rd_valid_q),
    .i_fa2_row_rd_en      (i_fa2_row_rd_en),
    .i_fa2_row_rd_addr    (i_fa2_row_rd_addr),
    .o_fa2_row_rd_data_q  (o_fa2_row_rd_data_q),
    .o_fa2_row_rd_valid_q (o_fa2_row_rd_valid_q),
    .i_drain_rd_en        (i_drain_rd_en),
    .i_drain_rd_addr      (i_drain_rd_addr),
    .o_drain_rd_data_q    (o_drain_rd_data_q),
    .o_drain_rd_valid_q   (o_drain_rd_valid_q),
    .o_row_store_done_q   (o_row_store_done_q),
    .o_row_buf_busy_q     (o_row_buf_busy_q),
    .o_row_buf_err_q      (o_row_buf_err_q)
  );

  airtllm_pf_rmw_add8 u_rmw_add8 (
    .i_clk       (i_clk),
    .i_op_valid  (rmw_op_valid),
    .i_op_a_vec  (rmw_op_a_vec),
    .i_op_b_vec  (rmw_op_b_vec),
    .o_sum_vec_q (rmw_sum_vec)
  );
endmodule
