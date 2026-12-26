// Pure-wiring Stage-1 NormQuant wrapper (core + 16U res_buf + 4B h_buf + FP32 s1_ops).
// RTL_STRUCTURE: wiring
// RTL_CHILD_INSTANCE_SITES: 4
module airtllm_nq_res_sos (
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic         i_clk,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic         i_rst_n,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         i_hub_cfg_valid,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic [127:0] i_hub_cfg_word,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         o_s1_busy_q,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         o_s1_err_q,
  // 3:1 entry streams: AllReduce, PS-Emb, MoE-drain
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         s_axis_ar_in_tvalid,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         s_axis_ar_in_tready,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic [127:0] s_axis_ar_in_tdata,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic [3:0]   s_axis_ar_in_tuser,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         s_axis_ar_in_tlast,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         s_axis_emb_in_tvalid,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         s_axis_emb_in_tready,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic [127:0] s_axis_emb_in_tdata,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic [3:0]   s_axis_emb_in_tuser,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         s_axis_emb_in_tlast,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         s_axis_moe_drain_tvalid,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         s_axis_moe_drain_tready,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic [127:0] s_axis_moe_drain_tdata,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic [3:0]   s_axis_moe_drain_tuser,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         s_axis_moe_drain_tlast,
  // Handshake and 4-BRAM ping-pong h_buf read port to Stage-2 (8xFP32/cyc)
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         o_sos_valid_q,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         i_sos_ready,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [31:0]  o_sos_fp32_q,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [5:0]   o_sos_row_idx_q,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         o_sos_bank_q,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         i_h_bank_done,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         i_h_rd_bank,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         i_h_rd_en,
  /* verilator lint_off UNUSEDSIGNAL */
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic [8:0]   i_h_rd_addr,
  /* verilator lint_on UNUSEDSIGNAL */
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         o_h_rd_valid_q,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [255:0] o_h_rd_data_q
);
  logic         uram_wr_en_q;
  logic [14:0]  uram_wr_addr_q;
  logic [127:0] uram_wr_data_q;
  logic         uram_rd_en_q;
  logic [14:0]  uram_rd_addr_q;
  logic         uram_rd_valid_q;
  logic [127:0] uram_rd_data_q;

  logic         hbuf_wr_en_q;
  logic [8:0]   hbuf_wr_addr_q;
  logic [255:0] hbuf_wr_data_q;
  logic [8:0]   hbuf_rd_addr;

  logic         res_valid_q;
  logic [127:0] res_a_q;
  logic [127:0] res_b_q;
  logic         res_sum_valid_q;
  logic [127:0] res_sum_q;
  logic         sq_valid_q;
  logic [127:0] sq_h_q;
  logic         sq_prod_valid_q;
  logic [127:0] sq_prod_q;
  logic         acc_valid;
  logic [127:0] acc_prev;
  logic         acc_sum_valid_q;
  logic [127:0] acc_sum_q;
  logic         tree_valid_q;
  logic [31:0]  tree_a_q;
  logic [31:0]  tree_b_q;
  logic         tree_out_valid_q;
  logic [31:0]  tree_sum_q;

  assign hbuf_rd_addr = {i_h_rd_bank, i_h_rd_addr[7:0]};

  // Child 1: Behavioral Stage-1 control and SoS pipeline core.
  airtllm_nq_res_sos_core u_core (
    .i_clk                   (i_clk),
    .i_rst_n                 (i_rst_n),
    .i_hub_cfg_valid         (i_hub_cfg_valid),
    .i_hub_cfg_word          (i_hub_cfg_word),
    .o_s1_busy_q             (o_s1_busy_q),
    .o_s1_err_q              (o_s1_err_q),
    .s_axis_ar_in_tvalid     (s_axis_ar_in_tvalid),
    .s_axis_ar_in_tready     (s_axis_ar_in_tready),
    .s_axis_ar_in_tdata      (s_axis_ar_in_tdata),
    .s_axis_ar_in_tuser      (s_axis_ar_in_tuser),
    .s_axis_ar_in_tlast      (s_axis_ar_in_tlast),
    .s_axis_emb_in_tvalid    (s_axis_emb_in_tvalid),
    .s_axis_emb_in_tready    (s_axis_emb_in_tready),
    .s_axis_emb_in_tdata     (s_axis_emb_in_tdata),
    .s_axis_emb_in_tuser     (s_axis_emb_in_tuser),
    .s_axis_emb_in_tlast     (s_axis_emb_in_tlast),
    .s_axis_moe_drain_tvalid (s_axis_moe_drain_tvalid),
    .s_axis_moe_drain_tready (s_axis_moe_drain_tready),
    .s_axis_moe_drain_tdata  (s_axis_moe_drain_tdata),
    .s_axis_moe_drain_tuser  (s_axis_moe_drain_tuser),
    .s_axis_moe_drain_tlast  (s_axis_moe_drain_tlast),
    .o_sos_valid_q           (o_sos_valid_q),
    .i_sos_ready             (i_sos_ready),
    .o_sos_fp32_q            (o_sos_fp32_q),
    .o_sos_row_idx_q         (o_sos_row_idx_q),
    .o_sos_bank_q            (o_sos_bank_q),
    .i_h_bank_done           (i_h_bank_done),
    .i_h_rd_bank             (i_h_rd_bank),
    .o_uram_wr_en_q          (uram_wr_en_q),
    .o_uram_wr_addr_q        (uram_wr_addr_q),
    .o_uram_wr_data_q        (uram_wr_data_q),
    .o_uram_rd_en_q          (uram_rd_en_q),
    .o_uram_rd_addr_q        (uram_rd_addr_q),
    .i_uram_rd_valid         (uram_rd_valid_q),
    .i_uram_rd_data          (uram_rd_data_q),
    .o_hbuf_wr_en_q          (hbuf_wr_en_q),
    .o_hbuf_wr_addr_q        (hbuf_wr_addr_q),
    .o_hbuf_wr_data_q        (hbuf_wr_data_q),
    .o_res_valid_q           (res_valid_q),
    .o_res_a_q               (res_a_q),
    .o_res_b_q               (res_b_q),
    .i_res_valid_q           (res_sum_valid_q),
    .i_res_sum_q             (res_sum_q),
    .o_sq_valid_q            (sq_valid_q),
    .o_sq_h_q                (sq_h_q),
    .i_sq_valid_q            (sq_prod_valid_q),
    .o_acc_valid             (acc_valid),
    .o_acc_prev              (acc_prev),
    .i_acc_valid_q           (acc_sum_valid_q),
    .i_acc_sum_q             (acc_sum_q),
    .o_tree_valid_q          (tree_valid_q),
    .o_tree_a_q              (tree_a_q),
    .o_tree_b_q              (tree_b_q),
    .i_tree_valid_q          (tree_out_valid_q),
    .i_tree_sum_q            (tree_sum_q)
  );

  // Child 2: 16-URAM288 (32768x128b) CH=4+OREG residual buffer.
  airtllm_nq_uram_16u u_res_uram (
    .i_clk        (i_clk),
    .i_wr_en      (uram_wr_en_q),
    .i_wr_addr    (uram_wr_addr_q),
    .i_wr_data    (uram_wr_data_q),
    .i_rd_en      (uram_rd_en_q),
    .i_rd_addr    (uram_rd_addr_q),
    .o_rd_valid_q (uram_rd_valid_q),
    .o_rd_data_q  (uram_rd_data_q)
  );

  // Child 3: 4-BRAM36 (512x256b) ping-pong h_buf feeding Stage-2.
  airtllm_nq_res_sos_hbuf u_hbuf (
    .i_clk        (i_clk),
    .i_wr_en      (hbuf_wr_en_q),
    .i_wr_addr    (hbuf_wr_addr_q),
    .i_wr_data    (hbuf_wr_data_q),
    .i_rd_en      (i_h_rd_en),
    .i_rd_addr    (hbuf_rd_addr),
    .o_rd_valid_q (o_h_rd_valid_q),
    .o_rd_data_q  (o_h_rd_data_q)
  );

  // Child 4: Stage-1 FP32 operator bank (4x res add, 4x sq mul, 4x acc add, 1x shared tree add).
  airtllm_nq_s1_ops u_s1_ops (
    .i_clk          (i_clk),
    .i_res_valid    (res_valid_q),
    .i_res_a        (res_a_q),
    .i_res_b        (res_b_q),
    .o_res_valid_q  (res_sum_valid_q),
    .o_res_sum_q    (res_sum_q),
    .i_sq_valid     (sq_valid_q),
    .i_sq_h         (sq_h_q),
    .o_sq_valid_q   (sq_prod_valid_q),
    .o_sq_prod_q    (sq_prod_q),
    .i_acc_valid    (acc_valid),
    .i_acc_prev     (acc_prev),
    .i_acc_sq       (sq_prod_q),
    .o_acc_valid_q  (acc_sum_valid_q),
    .o_acc_sum_q    (acc_sum_q),
    .i_tree_valid   (tree_valid_q),
    .i_tree_a       (tree_a_q),
    .i_tree_b       (tree_b_q),
    .o_tree_valid_q (tree_out_valid_q),
    .o_tree_sum_q   (tree_sum_q)
  );
endmodule
