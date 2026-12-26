// Pure-wiring F-Compact 2g/cyc FA-2 KV 4x128b LUTRAM/BRAM FIFO, unpacker, and tail-flush wrapper.
// RTL_STRUCTURE: wiring
// RTL_CHILD_INSTANCE_SITES: 4
module airtllm_fa2_kv_bfp (
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic         i_clk,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic         i_rst_n,
  // 1-cycle static pipe configuration broadcast from u_fa_macro_fsm
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         i_pipe_cfg_valid,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic [95:0]  i_pipe_cfg_word,
  // Tile descriptor stream from u_fa_kv_prefetch
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         i_tile_desc_valid,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         o_tile_desc_ready,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic [31:0]  i_tile_desc_word,
  // 512b KV DDR read return (also carries TUSER_QKN_GAMMA 128b beats on boot load)
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         i_kv_rd_valid,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         o_kv_rd_ready,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic [511:0] i_kv_rd_data,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         i_kv_rd_last,
  // FIFO credit and accepted-beat pulse to u_fa_kv_prefetch
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [7:0]   o_fifo_credit_q,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         o_kv_beat_accepted_q,
  // Boot QKN-gamma 128b bypass stream to u_fa_qkn_rope_eng
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         o_gamma_valid,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         i_gamma_ready,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [127:0] o_gamma_data,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         o_gamma_last,
  // 160b (2 BFP9 groups/cyc) K stream to u_fa2_qk_dot
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         m_axis_qk_bfp_tvalid,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         m_axis_qk_bfp_tready,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [159:0] m_axis_qk_bfp_tdata,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [15:0]  m_axis_qk_bfp_tuser,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         m_axis_qk_bfp_tlast,
  // 160b (2 BFP9 V-dims/cyc) VT stream to u_fa2_pv_acc
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         m_axis_vt_bfp9_tvalid,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         m_axis_vt_bfp9_tready,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [159:0] m_axis_vt_bfp9_tdata,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [15:0]  m_axis_vt_bfp9_tuser,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         m_axis_vt_bfp9_tlast,
  // 128b Page-8 SoA 1+4 flush stream (4 hdr + 16 pay per micro-block) to u_fa_kv_writer
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         m_axis_page8_wr_tvalid,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         m_axis_page8_wr_tready,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [127:0] m_axis_page8_wr_tdata,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         m_axis_page8_wr_tlast
);
  logic         hd128_en_q;
  logic         sw_soft_rst_q;

  logic         rx_wr_en;
  logic [1:0]   rx_wr_ptr;
  logic [1:0]   rx_rd_ptr;
  logic         gamma_push;
  logic         k_wr_en;
  logic         k_bram_rd;
  logic         k_s1_move;
  logic         k_pay_wr_en;
  logic [1:0]   k_pay_wr_ptr;
  logic [1:0]   k_pay_rd_ptr;
  logic         v_wr_en;
  logic         v_bram_rd;
  logic         v_s1_move;
  logic         v_pay_wr_en;
  logic [1:0]   v_pay_wr_ptr;
  logic [1:0]   v_pay_rd_ptr;

  logic         k_hdr_wr_en;
  logic         k_hdr_wr_bank;
  logic [1:0]   k_hdr_wr_sub;
  logic         k_hdr_rd_bank;
  logic [1:0]   k_hdr_rd_hi;
  logic [1:0]   k_hdr_rd_lo;
  logic [1:0]   k_pay_sub_sel;
  logic         k_page_emit_fire;
  logic         k_tail_qk_fire;
  logic         k_tail_fwd_fire;
  logic [15:0]  k_page_user;
  logic         v_hdr_wr_en;
  logic         v_hdr_wr_bank;
  logic [1:0]   v_hdr_wr_sub;
  logic         v_hdr_rd_bank;
  logic [1:0]   v_hdr_rd_hi;
  logic [1:0]   v_hdr_rd_lo;
  logic [1:0]   v_pay_sub_sel;
  logic         v_page_emit_fire;
  logic         v_tail_vt_fire;
  logic         v_tail_fwd_fire;
  logic [15:0]  v_page_user;

  logic [127:0] gamma_slice_data [0:3];
  logic [127:0] k_d2_slice       [0:3];
  logic [127:0] k_pay_slice      [0:3];
  logic [127:0] v_d2_slice       [0:3];
  logic [127:0] v_pay_slice      [0:3];

  logic         tail_start_q;
  logic [31:0]  tail_desc_q;
  logic         tail_k_valid_q;
  logic         tail_k_ready;
  logic [127:0] tail_k_data_q;
  logic         tail_v_valid_q;
  logic         tail_v_ready;
  logic [127:0] tail_v_data_q;

  logic         tail_qk_valid_q;
  logic         tail_qk_ready;
  logic [159:0] tail_qk_data_q;
  logic [15:0]  tail_qk_user_q;
  logic         tail_qk_last_q;

  logic         tail_vt_valid_q;
  logic         tail_vt_ready;
  logic [159:0] tail_vt_data_q;
  logic [15:0]  tail_vt_user_q;
  logic         tail_vt_last_q;

  /* verilator lint_off UNUSEDSIGNAL */
  logic [127:0] gamma_unused_s1;
  logic [127:0] gamma_unused_s2;
  logic [127:0] gamma_unused_s3;
  /* verilator lint_on UNUSEDSIGNAL */

  assign o_gamma_data    = gamma_slice_data[0];
  assign gamma_unused_s1 = gamma_slice_data[1];
  assign gamma_unused_s2 = gamma_slice_data[2];
  assign gamma_unused_s3 = gamma_slice_data[3];

  airtllm_fa2_kv_ctrl u_kv_ctrl (
    .i_clk                (i_clk),
    .i_rst_n              (i_rst_n),
    .i_pipe_cfg_valid     (i_pipe_cfg_valid),
    .i_pipe_cfg_word      (i_pipe_cfg_word),
    .i_tile_desc_valid    (i_tile_desc_valid),
    .o_tile_desc_ready    (o_tile_desc_ready),
    .i_tile_desc_word     (i_tile_desc_word),
    .i_kv_rd_valid        (i_kv_rd_valid),
    .o_kv_rd_ready        (o_kv_rd_ready),
    .i_kv_rd_last         (i_kv_rd_last),
    .o_fifo_credit_q      (o_fifo_credit_q),
    .o_kv_beat_accepted_q (o_kv_beat_accepted_q),
    .o_gamma_valid        (o_gamma_valid),
    .i_gamma_ready        (i_gamma_ready),
    .o_gamma_last         (o_gamma_last),
    .o_hd128_en_q         (hd128_en_q),
    .o_sw_soft_rst_q      (sw_soft_rst_q),
    .o_rx_wr_en           (rx_wr_en),
    .o_rx_wr_ptr          (rx_wr_ptr),
    .o_rx_rd_ptr          (rx_rd_ptr),
    .o_gamma_push         (gamma_push),
    .o_k_wr_en            (k_wr_en),
    .o_k_bram_rd          (k_bram_rd),
    .o_k_s1_move          (k_s1_move),
    .o_k_pay_wr_en        (k_pay_wr_en),
    .o_k_pay_wr_ptr       (k_pay_wr_ptr),
    .o_k_pay_rd_ptr       (k_pay_rd_ptr),
    .o_v_wr_en            (v_wr_en),
    .o_v_bram_rd          (v_bram_rd),
    .o_v_s1_move          (v_s1_move),
    .o_v_pay_wr_en        (v_pay_wr_en),
    .o_v_pay_wr_ptr       (v_pay_wr_ptr),
    .o_v_pay_rd_ptr       (v_pay_rd_ptr),
    .o_k_hdr_wr_en        (k_hdr_wr_en),
    .o_k_hdr_wr_bank      (k_hdr_wr_bank),
    .o_k_hdr_wr_sub       (k_hdr_wr_sub),
    .o_k_hdr_rd_bank      (k_hdr_rd_bank),
    .o_k_hdr_rd_hi        (k_hdr_rd_hi),
    .o_k_hdr_rd_lo        (k_hdr_rd_lo),
    .o_k_pay_sub_sel      (k_pay_sub_sel),
    .o_k_page_emit_fire   (k_page_emit_fire),
    .o_k_tail_qk_fire     (k_tail_qk_fire),
    .o_k_tail_fwd_fire    (k_tail_fwd_fire),
    .o_k_page_user        (k_page_user),
    .o_v_hdr_wr_en        (v_hdr_wr_en),
    .o_v_hdr_wr_bank      (v_hdr_wr_bank),
    .o_v_hdr_wr_sub       (v_hdr_wr_sub),
    .o_v_hdr_rd_bank      (v_hdr_rd_bank),
    .o_v_hdr_rd_hi        (v_hdr_rd_hi),
    .o_v_hdr_rd_lo        (v_hdr_rd_lo),
    .o_v_pay_sub_sel      (v_pay_sub_sel),
    .o_v_page_emit_fire   (v_page_emit_fire),
    .o_v_tail_vt_fire     (v_tail_vt_fire),
    .o_v_tail_fwd_fire    (v_tail_fwd_fire),
    .o_v_page_user        (v_page_user),
    .o_tail_start_q       (tail_start_q),
    .o_tail_desc_q        (tail_desc_q),
    .o_tail_k_valid_q     (tail_k_valid_q),
    .i_tail_k_ready       (tail_k_ready),
    .o_tail_v_valid_q     (tail_v_valid_q),
    .i_tail_v_ready       (tail_v_ready),
    .i_tail_qk_valid      (tail_qk_valid_q),
    .o_tail_qk_ready      (tail_qk_ready),
    .i_tail_qk_last       (tail_qk_last_q),
    .i_tail_vt_valid      (tail_vt_valid_q),
    .o_tail_vt_ready      (tail_vt_ready),
    .i_tail_vt_last       (tail_vt_last_q),
    .m_axis_qk_bfp_tvalid (m_axis_qk_bfp_tvalid),
    .m_axis_qk_bfp_tready (m_axis_qk_bfp_tready),
    .m_axis_qk_bfp_tlast  (m_axis_qk_bfp_tlast),
    .m_axis_vt_bfp9_tvalid(m_axis_vt_bfp9_tvalid),
    .m_axis_vt_bfp9_tready(m_axis_vt_bfp9_tready),
    .m_axis_vt_bfp9_tlast (m_axis_vt_bfp9_tlast)
  );

  genvar s;
  generate
    for (s = 0; s < 4; s = s + 1) begin : gen_kv_slice
      airtllm_fa2_kv_slice128 #(
        .SLICE_ID (s)
      ) u_kv_slice128 (
        .i_clk          (i_clk),
        .i_rst_n        (i_rst_n),
        .i_sw_soft_rst  (sw_soft_rst_q),
        .i_rx_wr_en     (rx_wr_en),
        .i_rx_wr_ptr    (rx_wr_ptr),
        .i_rx_rd_ptr    (rx_rd_ptr),
        .i_gamma_push   (gamma_push),
        .i_kv_rd_slice  (i_kv_rd_data[s * 128 +: 128]),
        .o_gamma_data   (gamma_slice_data[s]),
        .i_k_wr_en      (k_wr_en),
        .i_k_bram_rd    (k_bram_rd),
        .i_k_s1_move    (k_s1_move),
        .i_k_pay_wr_en  (k_pay_wr_en),
        .i_k_pay_wr_ptr (k_pay_wr_ptr),
        .i_k_pay_rd_ptr (k_pay_rd_ptr),
        .o_k_d2_w128_q  (k_d2_slice[s]),
        .o_k_pay_w128   (k_pay_slice[s]),
        .i_v_wr_en      (v_wr_en),
        .i_v_bram_rd    (v_bram_rd),
        .i_v_s1_move    (v_s1_move),
        .i_v_pay_wr_en  (v_pay_wr_en),
        .i_v_pay_wr_ptr (v_pay_wr_ptr),
        .i_v_pay_rd_ptr (v_pay_rd_ptr),
        .o_v_d2_w128_q  (v_d2_slice[s]),
        .o_v_pay_w128   (v_pay_slice[s])
      );
    end
  endgenerate

  airtllm_fa2_kv_unpack_out u_kv_unpack_out (
    .i_clk               (i_clk),
    .i_k_hdr_wr_en       (k_hdr_wr_en),
    .i_k_hdr_wr_bank     (k_hdr_wr_bank),
    .i_k_hdr_wr_sub      (k_hdr_wr_sub),
    .i_k_hdr_rd_bank     (k_hdr_rd_bank),
    .i_k_hdr_rd_hi       (k_hdr_rd_hi),
    .i_k_hdr_rd_lo       (k_hdr_rd_lo),
    .i_k_pay_sub_sel     (k_pay_sub_sel),
    .i_k_page_emit_fire  (k_page_emit_fire),
    .i_k_tail_qk_fire    (k_tail_qk_fire),
    .i_k_tail_fwd_fire   (k_tail_fwd_fire),
    .i_k_page_user       (k_page_user),
    .i_k_d2_s0           (k_d2_slice[0]),
    .i_k_d2_s1           (k_d2_slice[1]),
    .i_k_d2_s2           (k_d2_slice[2]),
    .i_k_d2_s3           (k_d2_slice[3]),
    .i_k_pay_s0          (k_pay_slice[0]),
    .i_k_pay_s1          (k_pay_slice[1]),
    .i_k_pay_s2          (k_pay_slice[2]),
    .i_k_pay_s3          (k_pay_slice[3]),
    .i_tail_qk_data      (tail_qk_data_q),
    .i_tail_qk_user      (tail_qk_user_q),
    .i_v_hdr_wr_en       (v_hdr_wr_en),
    .i_v_hdr_wr_bank     (v_hdr_wr_bank),
    .i_v_hdr_wr_sub      (v_hdr_wr_sub),
    .i_v_hdr_rd_bank     (v_hdr_rd_bank),
    .i_v_hdr_rd_hi       (v_hdr_rd_hi),
    .i_v_hdr_rd_lo       (v_hdr_rd_lo),
    .i_v_pay_sub_sel     (v_pay_sub_sel),
    .i_v_page_emit_fire  (v_page_emit_fire),
    .i_v_tail_vt_fire    (v_tail_vt_fire),
    .i_v_tail_fwd_fire   (v_tail_fwd_fire),
    .i_v_page_user       (v_page_user),
    .i_v_d2_s0           (v_d2_slice[0]),
    .i_v_d2_s1           (v_d2_slice[1]),
    .i_v_d2_s2           (v_d2_slice[2]),
    .i_v_d2_s3           (v_d2_slice[3]),
    .i_v_pay_s0          (v_pay_slice[0]),
    .i_v_pay_s1          (v_pay_slice[1]),
    .i_v_pay_s2          (v_pay_slice[2]),
    .i_v_pay_s3          (v_pay_slice[3]),
    .i_tail_vt_data      (tail_vt_data_q),
    .i_tail_vt_user      (tail_vt_user_q),
    .o_tail_k_data_q     (tail_k_data_q),
    .o_tail_v_data_q     (tail_v_data_q),
    .m_axis_qk_bfp_tdata (m_axis_qk_bfp_tdata),
    .m_axis_qk_bfp_tuser (m_axis_qk_bfp_tuser),
    .m_axis_vt_bfp9_tdata(m_axis_vt_bfp9_tdata),
    .m_axis_vt_bfp9_tuser(m_axis_vt_bfp9_tuser)
  );

  airtllm_fa2_kv_tail_flush u_kv_tail_flush (
    .i_clk                 (i_clk),
    .i_rst_n               (i_rst_n),
    .i_hd128_en            (hd128_en_q),
    .i_sw_soft_rst         (sw_soft_rst_q),
    .i_tail_start          (tail_start_q),
    .i_tail_desc           (tail_desc_q),
    .i_tail_k_valid        (tail_k_valid_q),
    .o_tail_k_ready        (tail_k_ready),
    .i_tail_k_data         (tail_k_data_q),
    .i_tail_v_valid        (tail_v_valid_q),
    .o_tail_v_ready        (tail_v_ready),
    .i_tail_v_data         (tail_v_data_q),
    .o_tail_qk_valid_q     (tail_qk_valid_q),
    .i_tail_qk_ready       (tail_qk_ready),
    .o_tail_qk_data_q      (tail_qk_data_q),
    .o_tail_qk_user_q      (tail_qk_user_q),
    .o_tail_qk_last_q      (tail_qk_last_q),
    .o_tail_vt_valid_q     (tail_vt_valid_q),
    .i_tail_vt_ready       (tail_vt_ready),
    .o_tail_vt_data_q      (tail_vt_data_q),
    .o_tail_vt_user_q      (tail_vt_user_q),
    .o_tail_vt_last_q      (tail_vt_last_q),
    .m_axis_page8_wr_tvalid(m_axis_page8_wr_tvalid),
    .m_axis_page8_wr_tready(m_axis_page8_wr_tready),
    .m_axis_page8_wr_tdata (m_axis_page8_wr_tdata),
    .m_axis_page8_wr_tlast (m_axis_page8_wr_tlast)
  );
endmodule
