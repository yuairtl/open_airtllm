// Pure wiring F-Compact 1x FA-2 pipeline top connecting macro FSM, QKN+RoPE, KV, QK, Softmax, PV.
// RTL_STRUCTURE: wiring
// RTL_CHILD_INSTANCE_SITES: 8
module airtllm_fa2_pipe (
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic         i_clk,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic         i_rst_n,
  // Command from u_tile_cmd_fsm
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         i_fa2_cmd_valid,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         o_fa2_cmd_ready,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic [95:0]  i_fa2_cmd_word,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         o_fa2_cmd_done,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         o_fa2_cmd_err,
  // Sub-GEMM requests to u_tile_gemm_sched (Q/K/V projections)
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         o_fa2_sub_valid,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         i_fa2_sub_ready,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [95:0]  o_fa2_sub_word,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         i_fa2_sub_done,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         i_fa2_sub_err,
  // KV DDR memory read req, 512b read return, and native 128b write stream (via u_tile_mem_mux)
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         o_fa2_mem_req_valid,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         i_fa2_mem_req_ready,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [95:0]  o_fa2_mem_req_pkt,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         i_kv_rd_valid,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         o_kv_rd_ready,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic [511:0] i_kv_rd_data,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         i_kv_rd_last,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         o_kv_wr_valid,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         i_kv_wr_ready,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [31:0]  o_kv_wr_beat,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [5:0]   o_kv_wr_len,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [127:0] o_kv_wr_data,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         o_kv_wr_last,
  // BF16 Q/K/V read & write ports to u_act_ram
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         o_bf16_qkv_rd_en,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [11:0]  o_bf16_qkv_rd_addr,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic [127:0] i_bf16_qkv_rd_data,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         i_bf16_qkv_rd_valid,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         o_bf16_wr_en,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [11:0]  o_bf16_wr_addr,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [127:0] o_bf16_wr_data,
  // Row-buffer read port from u_post_fuse (for background QK-Norm+RoPE)
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         o_pf_row_rd_en,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [12:0]  o_pf_row_rd_addr,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic [63:0]  i_pf_row_rd_data,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         i_pf_row_rd_valid,
  // F-Compact 1-lane u_fp32_pipe Softmax (96b->64b) and dedicated QKN+RoPE (256b->64b)
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         m_axis_math_req_tvalid,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         m_axis_math_req_tready,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [95:0]  m_axis_math_req_tdata,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         m_axis_math_req_tlast,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         s_axis_math_res_tvalid,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         s_axis_math_res_tready,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic [63:0]  s_axis_math_res_tdata,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         s_axis_math_res_tlast,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         m_axis_qkn_req_tvalid,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         m_axis_qkn_req_tready,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [255:0] m_axis_qkn_req_tdata,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         m_axis_qkn_req_tlast,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         s_axis_qkn_res_tvalid,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         s_axis_qkn_res_tready,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic [63:0]  s_axis_qkn_res_tdata,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         s_axis_qkn_res_tlast,
  // Attention output 133b stream to u_post_fuse (2:1 bypass to m_res)
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         m_axis_fa_out_tvalid,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         m_axis_fa_out_tready,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [127:0] m_axis_fa_out_tdata,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [3:0]   m_axis_fa_out_tuser,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         m_axis_fa_out_tlast
);
  // Broadcast static pipe configuration from u_fa_macro_fsm
  logic         pipe_cfg_valid_q;
  logic [95:0]  pipe_cfg_word_q;

  // Control hooks: u_fa_macro_fsm <-> u_fa_qkn_rope_eng / u_fa_kv_writer / u_fa_kv_prefetch
  logic         qkn_start_valid_q;
  logic [63:0]  qkn_start_word_q;
  logic [31:0]  rms_eps_fp32_q;
  logic         sw_soft_rst_q;
  logic         qkn_done_q;
  logic         qkn_err_q;

  logic         kvw_start_valid_q;
  logic [63:0]  kvw_start_word_q;
  logic [31:0]  kv_base_beat_q;
  logic [31:0]  kv_head_stride_q;
  logic         kvw_done_q;
  logic         kvw_err_q;

  logic         kvp_start_valid_q;
  logic [63:0]  kvp_start_word_q;
  logic         kvp_done_q;
  logic         kvp_err_q;

  logic         q_load_start_q;
  logic         q_load_done_q;
  logic [7:0]   pv_done_evt_q;

  // KV prefetch <-> KV BFP unpacker
  logic [7:0]   fifo_credit_q;
  logic         kv_beat_accepted_q;
  logic         tile_desc_valid;
  logic         tile_desc_ready;
  logic [31:0]  tile_desc_word;

  // Boot QKN-gamma bypass: u_fa2_kv_bfp -> u_fa_qkn_rope_eng
  logic         gamma_valid;
  logic         gamma_ready;
  logic [127:0] gamma_data;
  logic         gamma_last;

  // Page-8 SoA 1+4 flush: u_fa2_kv_bfp -> u_fa_kv_writer
  logic         m_kvbfp_axis_page8_tvalid;
  logic         m_kvbfp_axis_page8_tready;
  logic [127:0] m_kvbfp_axis_page8_tdata;
  logic         m_kvbfp_axis_page8_tlast;

  // Subordinate BF16 Q read: u_fa2_qk_dot <-> u_fa_kv_writer
  logic         q_bf16_rd_en;
  logic [11:0]  q_bf16_rd_addr;
  logic [127:0] q_bf16_rd_data;
  logic         q_bf16_rd_valid;

  // F-Compact 160b K & VT streams, 128b QK score stream, and 128b P_bfp8 stream
  logic         m_kvbfp_axis_qk_tvalid;
  logic         m_kvbfp_axis_qk_tready;
  logic [159:0] m_kvbfp_axis_qk_tdata;
  logic [15:0]  m_kvbfp_axis_qk_tuser;
  logic         m_kvbfp_axis_qk_tlast;

  logic         m_kvbfp_axis_vt_tvalid;
  logic         m_kvbfp_axis_vt_tready;
  logic [159:0] m_kvbfp_axis_vt_tdata;
  logic [15:0]  m_kvbfp_axis_vt_tuser;
  logic         m_kvbfp_axis_vt_tlast;

  logic         m_qk_axis_score_tvalid;
  logic         m_qk_axis_score_tready;
  logic [127:0] m_qk_axis_score_tdata;
  logic [15:0]  m_qk_axis_score_tuser;
  logic         m_qk_axis_score_tlast;

  logic         m_sm_axis_p_tvalid;
  logic         m_sm_axis_p_tready;
  logic [127:0] m_sm_axis_p_tdata;
  logic         m_sm_axis_p_tlast;

  // Child 1: FA-2 macro sequencer FSM
  airtllm_fa_macro_fsm u_fa_macro_fsm (
    .i_clk               (i_clk),
    .i_rst_n             (i_rst_n),
    .i_fa2_cmd_valid     (i_fa2_cmd_valid),
    .o_fa2_cmd_ready     (o_fa2_cmd_ready),
    .i_fa2_cmd_word      (i_fa2_cmd_word),
    .o_fa2_cmd_done_q    (o_fa2_cmd_done),
    .o_fa2_cmd_err_q     (o_fa2_cmd_err),
    .o_fa2_sub_valid     (o_fa2_sub_valid),
    .i_fa2_sub_ready     (i_fa2_sub_ready),
    .o_fa2_sub_word      (o_fa2_sub_word),
    .i_fa2_sub_done      (i_fa2_sub_done),
    .i_fa2_sub_err       (i_fa2_sub_err),
    .o_pipe_cfg_valid_q  (pipe_cfg_valid_q),
    .o_pipe_cfg_word_q   (pipe_cfg_word_q),
    .o_qkn_start_valid_q (qkn_start_valid_q),
    .o_qkn_start_word_q  (qkn_start_word_q),
    .o_rms_eps_fp32_q    (rms_eps_fp32_q),
    .o_sw_soft_rst_q     (sw_soft_rst_q),
    .i_qkn_done          (qkn_done_q),
    .i_qkn_err           (qkn_err_q),
    .o_kvw_start_valid_q (kvw_start_valid_q),
    .o_kvw_start_word_q  (kvw_start_word_q),
    .o_kv_base_beat_q    (kv_base_beat_q),
    .o_kv_head_stride_q  (kv_head_stride_q),
    .i_kvw_done          (kvw_done_q),
    .i_kvw_err           (kvw_err_q),
    .o_kvp_start_valid_q (kvp_start_valid_q),
    .o_kvp_start_word_q  (kvp_start_word_q),
    .i_kvp_done          (kvp_done_q),
    .i_kvp_err           (kvp_err_q),
    .o_q_load_start_q    (q_load_start_q),
    .i_q_load_done       (q_load_done_q),
    .i_pv_done_evt       (pv_done_evt_q)
  );

  // Child 2: QK-Norm + NeoX RoPE + V-copy + boot QKN-gamma engine
  airtllm_fa_qkn_rope_eng u_fa_qkn_rope_eng (
    .i_clk                 (i_clk),
    .i_rst_n               (i_rst_n),
    .i_qkn_start_valid     (qkn_start_valid_q),
    .i_qkn_start_word      (qkn_start_word_q),
    .i_rms_eps_fp32        (rms_eps_fp32_q),
    .i_sw_soft_rst         (sw_soft_rst_q),
    .o_qkn_done_q          (qkn_done_q),
    .o_qkn_err_q           (qkn_err_q),
    .i_gamma_valid         (gamma_valid),
    .o_gamma_ready         (gamma_ready),
    .i_gamma_data          (gamma_data),
    .i_gamma_last          (gamma_last),
    .o_pf_row_rd_en        (o_pf_row_rd_en),
    .o_pf_row_rd_addr      (o_pf_row_rd_addr),
    .i_pf_row_rd_data      (i_pf_row_rd_data),
    .i_pf_row_rd_valid     (i_pf_row_rd_valid),
    .o_bf16_wr_en          (o_bf16_wr_en),
    .o_bf16_wr_addr        (o_bf16_wr_addr),
    .o_bf16_wr_data        (o_bf16_wr_data),
    .m_axis_qkn_req_tvalid (m_axis_qkn_req_tvalid),
    .m_axis_qkn_req_tready (m_axis_qkn_req_tready),
    .m_axis_qkn_req_tdata  (m_axis_qkn_req_tdata),
    .m_axis_qkn_req_tlast  (m_axis_qkn_req_tlast),
    .s_axis_qkn_res_tvalid (s_axis_qkn_res_tvalid),
    .s_axis_qkn_res_tready (s_axis_qkn_res_tready),
    .s_axis_qkn_res_tdata  (s_axis_qkn_res_tdata),
    .s_axis_qkn_res_tlast  (s_axis_qkn_res_tlast)
  );

  // Child 3: KV DDR writer (tail ring + Page-8 flush + subordinate Q BF16 read mux)
  airtllm_fa_kv_writer u_fa_kv_writer (
    .i_clk                  (i_clk),
    .i_rst_n                (i_rst_n),
    .i_kvw_start_valid      (kvw_start_valid_q),
    .i_kvw_start_word       (kvw_start_word_q),
    .i_kv_base_beat         (kv_base_beat_q),
    .i_kv_head_stride_beats (kv_head_stride_q),
    .i_sw_soft_rst          (sw_soft_rst_q),
    .o_kvw_done_q           (kvw_done_q),
    .o_kvw_err_q            (kvw_err_q),
    .s_axis_page8_wr_tvalid (m_kvbfp_axis_page8_tvalid),
    .s_axis_page8_wr_tready (m_kvbfp_axis_page8_tready),
    .s_axis_page8_wr_tdata  (m_kvbfp_axis_page8_tdata),
    .s_axis_page8_wr_tlast  (m_kvbfp_axis_page8_tlast),
    .i_q_bf16_rd_en         (q_bf16_rd_en),
    .i_q_bf16_rd_addr       (q_bf16_rd_addr),
    .o_q_bf16_rd_data       (q_bf16_rd_data),
    .o_q_bf16_rd_valid      (q_bf16_rd_valid),
    .o_bf16_qkv_rd_en       (o_bf16_qkv_rd_en),
    .o_bf16_qkv_rd_addr     (o_bf16_qkv_rd_addr),
    .i_bf16_qkv_rd_data     (i_bf16_qkv_rd_data),
    .i_bf16_qkv_rd_valid    (i_bf16_qkv_rd_valid),
    .o_kv_wr_valid          (o_kv_wr_valid),
    .i_kv_wr_ready          (i_kv_wr_ready),
    .o_kv_wr_beat           (o_kv_wr_beat),
    .o_kv_wr_len            (o_kv_wr_len),
    .o_kv_wr_data           (o_kv_wr_data),
    .o_kv_wr_last           (o_kv_wr_last)
  );

  // Child 4: Credit-driven lookahead KV prefetcher
  airtllm_fa_kv_prefetch u_fa_kv_prefetch (
    .i_clk                  (i_clk),
    .i_rst_n                (i_rst_n),
    .i_kvp_start_valid      (kvp_start_valid_q),
    .i_kvp_start_word       (kvp_start_word_q),
    .i_kv_head_stride_beats (kv_head_stride_q),
    .o_kvp_done_q           (kvp_done_q),
    .o_kvp_err_q            (kvp_err_q),
    .i_pipe_cfg_valid       (pipe_cfg_valid_q),
    .i_pipe_cfg_word        (pipe_cfg_word_q),
    .i_fifo_credit          (fifo_credit_q),
    .i_kv_beat_accepted     (kv_beat_accepted_q),
    .o_tile_desc_valid      (tile_desc_valid),
    .i_tile_desc_ready      (tile_desc_ready),
    .o_tile_desc_word       (tile_desc_word),
    .o_fa2_mem_req_valid    (o_fa2_mem_req_valid),
    .i_fa2_mem_req_ready    (i_fa2_mem_req_ready),
    .o_fa2_mem_req_pkt      (o_fa2_mem_req_pkt)
  );

  // Child 5: F-Compact 2-group/cyc KV BFP9 unpacker + 4x128b BRAM FIFO + tail flush
  airtllm_fa2_kv_bfp u_fa2_kv_bfp (
    .i_clk                  (i_clk),
    .i_rst_n                (i_rst_n),
    .i_pipe_cfg_valid       (pipe_cfg_valid_q),
    .i_pipe_cfg_word        (pipe_cfg_word_q),
    .i_tile_desc_valid      (tile_desc_valid),
    .o_tile_desc_ready      (tile_desc_ready),
    .i_tile_desc_word       (tile_desc_word),
    .i_kv_rd_valid          (i_kv_rd_valid),
    .o_kv_rd_ready          (o_kv_rd_ready),
    .i_kv_rd_data           (i_kv_rd_data),
    .i_kv_rd_last           (i_kv_rd_last),
    .o_fifo_credit_q        (fifo_credit_q),
    .o_kv_beat_accepted_q   (kv_beat_accepted_q),
    .o_gamma_valid          (gamma_valid),
    .i_gamma_ready          (gamma_ready),
    .o_gamma_data           (gamma_data),
    .o_gamma_last           (gamma_last),
    .m_axis_qk_bfp_tvalid   (m_kvbfp_axis_qk_tvalid),
    .m_axis_qk_bfp_tready   (m_kvbfp_axis_qk_tready),
    .m_axis_qk_bfp_tdata    (m_kvbfp_axis_qk_tdata),
    .m_axis_qk_bfp_tuser    (m_kvbfp_axis_qk_tuser),
    .m_axis_qk_bfp_tlast    (m_kvbfp_axis_qk_tlast),
    .m_axis_vt_bfp9_tvalid  (m_kvbfp_axis_vt_tvalid),
    .m_axis_vt_bfp9_tready  (m_kvbfp_axis_vt_tready),
    .m_axis_vt_bfp9_tdata   (m_kvbfp_axis_vt_tdata),
    .m_axis_vt_bfp9_tuser   (m_kvbfp_axis_vt_tuser),
    .m_axis_vt_bfp9_tlast   (m_kvbfp_axis_vt_tlast),
    .m_axis_page8_wr_tvalid (m_kvbfp_axis_page8_tvalid),
    .m_axis_page8_wr_tready (m_kvbfp_axis_page8_tready),
    .m_axis_page8_wr_tdata  (m_kvbfp_axis_page8_tdata),
    .m_axis_page8_wr_tlast  (m_kvbfp_axis_page8_tlast)
  );

  // Child 6: F-Compact 16-DSP FA-2 QK dot-product engine (160b K -> 128b 4-head score)
  airtllm_fa2_qk_dot u_fa2_qk_dot (
    .i_clk                  (i_clk),
    .i_rst_n                (i_rst_n),
    .i_pipe_cfg_valid       (pipe_cfg_valid_q),
    .i_pipe_cfg_word        (pipe_cfg_word_q),
    .i_q_load_start         (q_load_start_q),
    .o_q_load_done_q        (q_load_done_q),
    .o_q_bf16_rd_en         (q_bf16_rd_en),
    .o_q_bf16_rd_addr       (q_bf16_rd_addr),
    .i_q_bf16_rd_data       (q_bf16_rd_data),
    .i_q_bf16_rd_valid      (q_bf16_rd_valid),
    .s_axis_qk_bfp_tvalid   (m_kvbfp_axis_qk_tvalid),
    .s_axis_qk_bfp_tready   (m_kvbfp_axis_qk_tready),
    .s_axis_qk_bfp_tdata    (m_kvbfp_axis_qk_tdata),
    .s_axis_qk_bfp_tuser    (m_kvbfp_axis_qk_tuser),
    .s_axis_qk_bfp_tlast    (m_kvbfp_axis_qk_tlast),
    .m_axis_qk_score_tvalid (m_qk_axis_score_tvalid),
    .m_axis_qk_score_tready (m_qk_axis_score_tready),
    .m_axis_qk_score_tdata  (m_qk_axis_score_tdata),
    .m_axis_qk_score_tuser  (m_qk_axis_score_tuser),
    .m_axis_qk_score_tlast  (m_qk_axis_score_tlast)
  );

  // Child 7: F-Compact 1-lane FA-2 online softmax & pipelined P_bfp8 quantizer
  airtllm_fa2_softmax u_fa2_softmax (
    .i_clk                  (i_clk),
    .i_rst_n                (i_rst_n),
    .i_pipe_cfg_valid       (pipe_cfg_valid_q),
    .i_pipe_cfg_word        (pipe_cfg_word_q),
    .s_axis_qk_score_tvalid (m_qk_axis_score_tvalid),
    .s_axis_qk_score_tready (m_qk_axis_score_tready),
    .s_axis_qk_score_tdata  (m_qk_axis_score_tdata),
    .s_axis_qk_score_tuser  (m_qk_axis_score_tuser),
    .s_axis_qk_score_tlast  (m_qk_axis_score_tlast),
    .m_axis_math_req_tvalid (m_axis_math_req_tvalid),
    .m_axis_math_req_tready (m_axis_math_req_tready),
    .m_axis_math_req_tdata  (m_axis_math_req_tdata),
    .m_axis_math_req_tlast  (m_axis_math_req_tlast),
    .s_axis_math_res_tvalid (s_axis_math_res_tvalid),
    .s_axis_math_res_tready (s_axis_math_res_tready),
    .s_axis_math_res_tdata  (s_axis_math_res_tdata),
    .s_axis_math_res_tlast  (s_axis_math_res_tlast),
    .m_axis_p_bfp8_tvalid   (m_sm_axis_p_tvalid),
    .m_axis_p_bfp8_tready   (m_sm_axis_p_tready),
    .m_axis_p_bfp8_tdata    (m_sm_axis_p_tdata),
    .m_axis_p_bfp8_tlast    (m_sm_axis_p_tlast)
  );

  // Child 8: F-Compact 16-DSP FA-2 PV accumulator & single-write output FIFO
  airtllm_fa2_pv_acc u_fa2_pv_acc (
    .i_clk                 (i_clk),
    .i_rst_n               (i_rst_n),
    .i_pipe_cfg_valid      (pipe_cfg_valid_q),
    .i_pipe_cfg_word       (pipe_cfg_word_q),
    .s_axis_p_bfp8_tvalid  (m_sm_axis_p_tvalid),
    .s_axis_p_bfp8_tready  (m_sm_axis_p_tready),
    .s_axis_p_bfp8_tdata   (m_sm_axis_p_tdata),
    .s_axis_p_bfp8_tlast   (m_sm_axis_p_tlast),
    .s_axis_vt_bfp9_tvalid (m_kvbfp_axis_vt_tvalid),
    .s_axis_vt_bfp9_tready (m_kvbfp_axis_vt_tready),
    .s_axis_vt_bfp9_tdata  (m_kvbfp_axis_vt_tdata),
    .s_axis_vt_bfp9_tuser  (m_kvbfp_axis_vt_tuser),
    .s_axis_vt_bfp9_tlast  (m_kvbfp_axis_vt_tlast),
    .m_axis_fa_out_tvalid  (m_axis_fa_out_tvalid),
    .m_axis_fa_out_tready  (m_axis_fa_out_tready),
    .m_axis_fa_out_tdata   (m_axis_fa_out_tdata),
    .m_axis_fa_out_tuser   (m_axis_fa_out_tuser),
    .m_axis_fa_out_tlast   (m_axis_fa_out_tlast),
    .o_pv_done_evt_q       (pv_done_evt_q)
  );
endmodule
