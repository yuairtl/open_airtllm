// Pure wiring Compute Tile wrapper connecting all 10 subsystems (F-Compact 96b/64b FA2 math).
// RTL_STRUCTURE: wiring
// RTL_CHILD_INSTANCE_SITES: 10
module airtllm_compute_tile #(
  parameter bit PF_DSP_ALU_EN = 1'b1
) (
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic         i_clk,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic         i_rst_n,
  // 4-beat command in (128b) and 3-beat event out (64b)
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         s_axis_cmd_tvalid,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         s_axis_cmd_tready,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic [127:0] s_axis_cmd_tdata,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         s_axis_cmd_tlast,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         m_axis_evt_tvalid,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         m_axis_evt_tready,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [63:0]  m_axis_evt_tdata,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         m_axis_evt_tlast,
  // 133b activation/boot-weight stream in and 133b result/TopK stream out
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         s_axis_act_tvalid,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         s_axis_act_tready,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic [127:0] s_axis_act_tdata,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic [3:0]   s_axis_act_tuser,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         s_axis_act_tlast,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         m_axis_res_tvalid,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         m_axis_res_tready,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [127:0] m_axis_res_tdata,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [3:0]   m_axis_res_tuser,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         m_axis_res_tlast,
  // Native memory interface to PL MIG (CH0/CH1) or PS HP (CH2)
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         o_mem_rd_req_valid,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         i_mem_rd_req_ready,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [95:0]  o_mem_rd_req_pkt,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         i_mem_rd_ret_valid,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         o_mem_rd_ret_ready,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic [511:0] i_mem_rd_ret_data,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         i_mem_rd_ret_last,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         o_mem_wr_valid,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         i_mem_wr_ready,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [39:0]  o_mem_wr_addr,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [15:0]  o_mem_wr_len,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [511:0] o_mem_wr_data,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         o_mem_wr_last,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         o_mem_wr_is_kv,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         o_mem_wr_is_boot,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic [1:0]   i_mem_wr_done_evt
);
  // Software soft reset and command dispatch buses from u_tile_cmd_fsm.
  logic         cmd_sw_soft_rst;
  logic         cmd_gemm_valid;
  logic         gemm_cmd_ready;
  logic [95:0]  cmd_gemm_word;
  logic         gemm_cmd_done;
  logic         gemm_cmd_err;
  logic         cmd_fa2_valid;
  logic         fa2_cmd_ready;
  logic [95:0]  cmd_fa2_word;
  logic         fa2_cmd_done;
  logic         fa2_cmd_err;
  logic         cmd_fu_valid;
  logic         fu_cmd_ready;
  logic [95:0]  cmd_fu_word;
  logic         fu_cmd_done;
  logic         fu_cmd_err;

  // FA-2 local quantization and boot config sidebands.
  logic         cmd_fa_quant_en;
  logic         cmd_fa_qwr_start;
  logic [7:0]   cmd_fa_qwr_row_base;
  logic [7:0]   cmd_fa_qwr_rows;
  logic [15:0]  cmd_fa_qwr_dim_k;
  logic         fu_fa_qwr_done;
  logic         fu_fa_qwr_err;
  logic         cmd_boot_cfg_valid;
  logic [63:0]  cmd_boot_cfg_word;
  logic         mux_boot_done;
  logic         mux_boot_err;
  logic [15:0]  mux_boot_beats_done;
  logic         mux_mem_wr_idle;
  logic         mux_mem_wr_err;

  // Sub-GEMM requests from u_fa2_pipe and u_fused_mlp into u_tile_gemm_sched.
  logic         fa2_sub_valid;
  logic         sched_fa2_sub_ready;
  logic [95:0]  fa2_sub_word;
  logic         sched_fa2_sub_done;
  logic         sched_fa2_sub_err;
  logic         fu_sub_valid;
  logic         sched_fu_sub_ready;
  logic [95:0]  fu_sub_word;
  logic         sched_fu_sub_done;
  logic         sched_fu_sub_err;

  // Beat-0 control tokens and status links from/to u_tile_gemm_sched.
  logic         sched_wbuf_ctrl_valid;
  logic [63:0]  sched_wbuf_ctrl_word;
  logic         wbuf_slot_ready;
  logic         wbuf_err;
  logic         sched_act_ctrl_valid;
  logic [63:0]  sched_act_ctrl_word;
  logic [7:0]   act_rows_loaded;
  logic         act_err;
  logic         sched_pf_ctrl_valid;
  logic [63:0]  sched_pf_ctrl_word;
  logic         pf_drain_idle;
  logic         pf_deq_drain_busy;
  logic         pf_err;
  logic         sched_perf_dsp_active;
  logic         sched_perf_dma_stall;
  logic         sched_perf_pf_stall;

  // Memory mux <-> WBUF, FA-2 KV, and ShortConv links.
  logic         sched_wbuf_mem_req_valid;
  logic         mux_wbuf_rd_req_ready;
  logic [95:0]  sched_wbuf_mem_req_pkt;
  logic         mux_wbuf_rd_ret_valid;
  logic         wbuf_dma_ready;
  logic [511:0] mux_wbuf_rd_ret_data;
  logic         mux_wbuf_rd_ret_last;

  logic         fa2_mem_req_valid;
  logic         mux_fa2_rd_req_ready;
  logic [95:0]  fa2_mem_req_pkt;
  logic         mux_fa2_rd_ret_valid;
  logic         fa2_kv_rd_ready;
  logic [511:0] mux_fa2_rd_ret_data;
  logic         mux_fa2_rd_ret_last;
  logic         fa2_kv_wr_valid;
  logic         mux_kv_wr_ready;
  logic [31:0]  fa2_kv_wr_beat;
  logic [5:0]   fa2_kv_wr_len;
  logic [127:0] fa2_kv_wr_data;
  logic         fa2_kv_wr_last;

  logic         fu_sc_rd_req_valid;
  logic         mux_sc_rd_req_ready;
  logic [95:0]  fu_sc_rd_req_pkt;
  logic         mux_sc_rd_ret_valid;
  logic         fu_sc_rd_ready;
  logic [127:0] mux_sc_rd_ret_data;
  logic         mux_sc_rd_ret_last;
  logic         fu_sc_wr_valid;
  logic         mux_sc_wr_ready;
  logic [39:0]  fu_sc_wr_addr;
  logic [15:0]  fu_sc_wr_len;
  logic [127:0] fu_sc_wr_data;
  logic         fu_sc_wr_last;

  // Wide systolic datapath buses: u_wbuf_replay / u_act_ram -> u_dsp_bank -> u_post_fuse.
  logic [1791:0] wbuf_dsp_wgt_bus;
  logic [767:0]  wbuf_wscale_bus;
  logic [1535:0] act_dsp_act_bus;
  logic [95:0]   act_ascale_bus;
  logic [3071:0] dsp_acc_bus;

  // BF16 Q/K/V and Post-Fuse row_buf read/write ports.
  logic         fa2_bf16_qkv_rd_en;
  logic [11:0]  fa2_bf16_qkv_rd_addr;
  logic [127:0] act_bf16_rd_data;
  logic         act_bf16_rd_valid;
  logic         fa2_bf16_wr_en;
  logic [11:0]  fa2_bf16_wr_addr;
  logic [127:0] fa2_bf16_wr_data;

  logic         fu_pf_row_rd_en;
  logic [12:0]  fu_pf_row_rd_addr;
  logic [63:0]  pf_fu_row_rd_data;
  logic         pf_fu_row_rd_valid;
  logic         fa2_pf_row_rd_en;
  logic [12:0]  fa2_pf_row_rd_addr;
  logic [63:0]  pf_fa2_row_rd_data;
  logic         pf_fa2_row_rd_valid;

  // Internal AXI-Stream interconnects (activation, FA-2 bypass/quant, scratch write, FP32 pipe).
  logic         m_mux_axis_act_tvalid;
  logic         m_mux_axis_act_tready;
  logic [127:0] m_mux_axis_act_tdata;
  logic [3:0]   m_mux_axis_act_tuser;
  logic         m_mux_axis_act_tlast;

  logic         m_fa2_axis_out_tvalid;
  logic         m_fa2_axis_out_tready;
  logic [127:0] m_fa2_axis_out_tdata;
  logic [3:0]   m_fa2_axis_out_tuser;
  logic         m_fa2_axis_out_tlast;

  logic         m_mux_axis_fa_pf_tvalid;
  logic         m_mux_axis_fa_pf_tready;
  logic [127:0] m_mux_axis_fa_pf_tdata;
  logic [3:0]   m_mux_axis_fa_pf_tuser;
  logic         m_mux_axis_fa_pf_tlast;

  logic         m_mux_axis_fa_fu_tvalid;
  logic         m_mux_axis_fa_fu_tready;
  logic [127:0] m_mux_axis_fa_fu_tdata;
  logic [3:0]   m_mux_axis_fa_fu_tuser;
  logic         m_mux_axis_fa_fu_tlast;

  logic         m_fu_axis_scr_tvalid;
  logic         m_fu_axis_scr_tready;
  logic [127:0] m_fu_axis_scr_tdata;
  logic [3:0]   m_fu_axis_scr_tuser;
  logic         m_fu_axis_scr_tlast;

  // F-Compact 1-lane FA-2 Softmax <-> u_fp32_pipe (96b req -> 64b res).
  logic         m_fa2_axis_math_req_tvalid;
  logic         m_fa2_axis_math_req_tready;
  logic [95:0]  m_fa2_axis_math_req_tdata;
  logic         m_fa2_axis_math_req_tlast;
  logic         m_fp32_axis_fa2_res_tvalid;
  logic         m_fp32_axis_fa2_res_tready;
  logic [63:0]  m_fp32_axis_fa2_res_tdata;
  logic         m_fp32_axis_fa2_res_tlast;

  // Fused-MLP / ShortConv <-> u_fp32_pipe (96b req -> 64b res).
  logic         m_fu_axis_math_req_tvalid;
  logic         m_fu_axis_math_req_tready;
  logic [95:0]  m_fu_axis_math_req_tdata;
  logic         m_fu_axis_math_req_tlast;
  logic         m_fp32_axis_fu_res_tvalid;
  logic         m_fp32_axis_fu_res_tready;
  logic [63:0]  m_fp32_axis_fu_res_tdata;
  logic         m_fp32_axis_fu_res_tlast;

  // FA-2 QKN + RoPE <-> u_fp32_pipe (256b req -> 64b res).
  logic         m_fa2_axis_qkn_req_tvalid;
  logic         m_fa2_axis_qkn_req_tready;
  logic [255:0] m_fa2_axis_qkn_req_tdata;
  logic         m_fa2_axis_qkn_req_tlast;
  logic         m_fp32_axis_qkn_res_tvalid;
  logic         m_fp32_axis_qkn_res_tready;
  logic [63:0]  m_fp32_axis_qkn_res_tdata;
  logic         m_fp32_axis_qkn_res_tlast;

  airtllm_tile_cmd_fsm u_tile_cmd_fsm (
    .i_clk             (i_clk),
    .i_rst_n           (i_rst_n),
    .s_axis_cmd_tvalid (s_axis_cmd_tvalid),
    .s_axis_cmd_tready (s_axis_cmd_tready),
    .s_axis_cmd_tdata  (s_axis_cmd_tdata),
    .s_axis_cmd_tlast  (s_axis_cmd_tlast),
    .m_axis_evt_tvalid (m_axis_evt_tvalid),
    .m_axis_evt_tready (m_axis_evt_tready),
    .m_axis_evt_tdata  (m_axis_evt_tdata),
    .m_axis_evt_tlast  (m_axis_evt_tlast),
    .o_sw_soft_rst     (cmd_sw_soft_rst),
    .o_gemm_cmd_valid  (cmd_gemm_valid),
    .i_gemm_cmd_ready  (gemm_cmd_ready),
    .o_gemm_cmd_word   (cmd_gemm_word),
    .i_gemm_cmd_done   (gemm_cmd_done),
    .i_gemm_cmd_err    (gemm_cmd_err),
    .o_fa2_cmd_valid   (cmd_fa2_valid),
    .i_fa2_cmd_ready   (fa2_cmd_ready),
    .o_fa2_cmd_word    (cmd_fa2_word),
    .i_fa2_cmd_done    (fa2_cmd_done),
    .i_fa2_cmd_err     (fa2_cmd_err),
    .o_fu_cmd_valid    (cmd_fu_valid),
    .i_fu_cmd_ready    (fu_cmd_ready),
    .o_fu_cmd_word     (cmd_fu_word),
    .i_fu_cmd_done     (fu_cmd_done),
    .i_fu_cmd_err      (fu_cmd_err),
    .o_fa_quant_en     (cmd_fa_quant_en),
    .o_fa_qwr_start    (cmd_fa_qwr_start),
    .o_fa_qwr_row_base (cmd_fa_qwr_row_base),
    .o_fa_qwr_rows     (cmd_fa_qwr_rows),
    .o_fa_qwr_dim_k    (cmd_fa_qwr_dim_k),
    .i_fa_qwr_done     (fu_fa_qwr_done),
    .i_fa_qwr_err      (fu_fa_qwr_err),
    .o_boot_cfg_valid  (cmd_boot_cfg_valid),
    .o_boot_cfg_word   (cmd_boot_cfg_word),
    .i_boot_done       (mux_boot_done),
    .i_boot_err        (mux_boot_err),
    .i_boot_beats_done (mux_boot_beats_done),
    .i_mem_wr_done_evt (i_mem_wr_done_evt),
    .i_mem_wr_idle     (mux_mem_wr_idle),
    .i_mem_wr_err      (mux_mem_wr_err),
    .i_wbuf_err        (wbuf_err),
    .i_act_err         (act_err),
    .i_pf_err          (pf_err),
    .i_perf_dsp_active (sched_perf_dsp_active),
    .i_perf_dma_stall  (sched_perf_dma_stall),
    .i_perf_pf_stall   (sched_perf_pf_stall)
  );

  airtllm_tile_gemm_sched u_tile_gemm_sched (
    .i_clk                (i_clk),
    .i_rst_n              (i_rst_n),
    .i_sw_soft_rst        (cmd_sw_soft_rst),
    .i_tile_cmd_valid     (cmd_gemm_valid),
    .o_tile_cmd_ready     (gemm_cmd_ready),
    .i_tile_cmd_word      (cmd_gemm_word),
    .o_tile_cmd_done      (gemm_cmd_done),
    .o_tile_cmd_err       (gemm_cmd_err),
    .i_fa2_sub_valid      (fa2_sub_valid),
    .o_fa2_sub_ready      (sched_fa2_sub_ready),
    .i_fa2_sub_word       (fa2_sub_word),
    .o_fa2_sub_done       (sched_fa2_sub_done),
    .o_fa2_sub_err        (sched_fa2_sub_err),
    .i_fu_sub_valid       (fu_sub_valid),
    .o_fu_sub_ready       (sched_fu_sub_ready),
    .i_fu_sub_word        (fu_sub_word),
    .o_fu_sub_done        (sched_fu_sub_done),
    .o_fu_sub_err         (sched_fu_sub_err),
    .o_wbuf_ctrl_valid    (sched_wbuf_ctrl_valid),
    .o_wbuf_ctrl_word     (sched_wbuf_ctrl_word),
    .i_wbuf_slot_ready    (wbuf_slot_ready),
    .i_wbuf_err           (wbuf_err),
    .o_act_ctrl_valid     (sched_act_ctrl_valid),
    .o_act_ctrl_word      (sched_act_ctrl_word),
    .i_act_rows_loaded    (act_rows_loaded),
    .i_act_err            (act_err),
    .o_pf_ctrl_valid      (sched_pf_ctrl_valid),
    .o_pf_ctrl_word       (sched_pf_ctrl_word),
    .i_pf_drain_idle      (pf_drain_idle),
    .i_pf_deq_drain_busy  (pf_deq_drain_busy),
    .i_pf_err             (pf_err),
    .o_wbuf_mem_req_valid (sched_wbuf_mem_req_valid),
    .i_wbuf_mem_req_ready (mux_wbuf_rd_req_ready),
    .o_wbuf_mem_req_pkt   (sched_wbuf_mem_req_pkt),
    .o_perf_dsp_active    (sched_perf_dsp_active),
    .o_perf_dma_stall     (sched_perf_dma_stall),
    .o_perf_pf_stall      (sched_perf_pf_stall)
  );

  airtllm_tile_mem_mux u_tile_mem_mux (
    .i_clk               (i_clk),
    .i_rst_n             (i_rst_n),
    .i_sw_soft_rst       (cmd_sw_soft_rst),
    .i_boot_cfg_valid    (cmd_boot_cfg_valid),
    .i_boot_cfg_word     (cmd_boot_cfg_word),
    .o_boot_done         (mux_boot_done),
    .o_boot_err          (mux_boot_err),
    .o_boot_beats_done   (mux_boot_beats_done),
    .o_mem_wr_idle       (mux_mem_wr_idle),
    .o_mem_wr_err        (mux_mem_wr_err),
    .s_axis_act_tvalid   (s_axis_act_tvalid),
    .s_axis_act_tready   (s_axis_act_tready),
    .s_axis_act_tdata    (s_axis_act_tdata),
    .s_axis_act_tuser    (s_axis_act_tuser),
    .s_axis_act_tlast    (s_axis_act_tlast),
    .m_axis_act_tvalid   (m_mux_axis_act_tvalid),
    .m_axis_act_tready   (m_mux_axis_act_tready),
    .m_axis_act_tdata    (m_mux_axis_act_tdata),
    .m_axis_act_tuser    (m_mux_axis_act_tuser),
    .m_axis_act_tlast    (m_mux_axis_act_tlast),
    .i_fa_quant_en       (cmd_fa_quant_en),
    .s_axis_fa_out_tvalid(m_fa2_axis_out_tvalid),
    .s_axis_fa_out_tready(m_fa2_axis_out_tready),
    .s_axis_fa_out_tdata (m_fa2_axis_out_tdata),
    .s_axis_fa_out_tuser (m_fa2_axis_out_tuser),
    .s_axis_fa_out_tlast (m_fa2_axis_out_tlast),
    .m_axis_fa_pf_tvalid (m_mux_axis_fa_pf_tvalid),
    .m_axis_fa_pf_tready (m_mux_axis_fa_pf_tready),
    .m_axis_fa_pf_tdata  (m_mux_axis_fa_pf_tdata),
    .m_axis_fa_pf_tuser  (m_mux_axis_fa_pf_tuser),
    .m_axis_fa_pf_tlast  (m_mux_axis_fa_pf_tlast),
    .m_axis_fa_fu_tvalid (m_mux_axis_fa_fu_tvalid),
    .m_axis_fa_fu_tready (m_mux_axis_fa_fu_tready),
    .m_axis_fa_fu_tdata  (m_mux_axis_fa_fu_tdata),
    .m_axis_fa_fu_tuser  (m_mux_axis_fa_fu_tuser),
    .m_axis_fa_fu_tlast  (m_mux_axis_fa_fu_tlast),
    .i_wbuf_rd_req_valid (sched_wbuf_mem_req_valid),
    .o_wbuf_rd_req_ready (mux_wbuf_rd_req_ready),
    .i_wbuf_rd_req_pkt   (sched_wbuf_mem_req_pkt),
    .o_wbuf_rd_ret_valid (mux_wbuf_rd_ret_valid),
    .i_wbuf_rd_ret_ready (wbuf_dma_ready),
    .o_wbuf_rd_ret_data  (mux_wbuf_rd_ret_data),
    .o_wbuf_rd_ret_last  (mux_wbuf_rd_ret_last),
    .i_fa2_rd_req_valid  (fa2_mem_req_valid),
    .o_fa2_rd_req_ready  (mux_fa2_rd_req_ready),
    .i_fa2_rd_req_pkt    (fa2_mem_req_pkt),
    .o_fa2_rd_ret_valid  (mux_fa2_rd_ret_valid),
    .i_fa2_rd_ret_ready  (fa2_kv_rd_ready),
    .o_fa2_rd_ret_data   (mux_fa2_rd_ret_data),
    .o_fa2_rd_ret_last   (mux_fa2_rd_ret_last),
    .i_kv_wr_valid       (fa2_kv_wr_valid),
    .o_kv_wr_ready       (mux_kv_wr_ready),
    .i_kv_wr_addr        ({2'd0, fa2_kv_wr_beat, 6'd0}),
    .i_kv_wr_len         ({10'd0, fa2_kv_wr_len}),
    .i_kv_wr_data        (fa2_kv_wr_data),
    .i_kv_wr_last        (fa2_kv_wr_last),
    .i_sc_rd_req_valid   (fu_sc_rd_req_valid),
    .o_sc_rd_req_ready   (mux_sc_rd_req_ready),
    .i_sc_rd_req_pkt     (fu_sc_rd_req_pkt),
    .o_sc_rd_ret_valid   (mux_sc_rd_ret_valid),
    .i_sc_rd_ret_ready   (fu_sc_rd_ready),
    .o_sc_rd_ret_data    (mux_sc_rd_ret_data),
    .o_sc_rd_ret_last    (mux_sc_rd_ret_last),
    .i_sc_wr_valid       (fu_sc_wr_valid),
    .o_sc_wr_ready       (mux_sc_wr_ready),
    .i_sc_wr_addr        (fu_sc_wr_addr),
    .i_sc_wr_len         (fu_sc_wr_len),
    .i_sc_wr_data        (fu_sc_wr_data),
    .i_sc_wr_last        (fu_sc_wr_last),
    .o_mem_rd_req_valid  (o_mem_rd_req_valid),
    .i_mem_rd_req_ready  (i_mem_rd_req_ready),
    .o_mem_rd_req_pkt    (o_mem_rd_req_pkt),
    .i_mem_rd_ret_valid  (i_mem_rd_ret_valid),
    .o_mem_rd_ret_ready  (o_mem_rd_ret_ready),
    .i_mem_rd_ret_data   (i_mem_rd_ret_data),
    .i_mem_rd_ret_last   (i_mem_rd_ret_last),
    .o_mem_wr_valid      (o_mem_wr_valid),
    .i_mem_wr_ready      (i_mem_wr_ready),
    .o_mem_wr_addr       (o_mem_wr_addr),
    .o_mem_wr_len        (o_mem_wr_len),
    .o_mem_wr_data       (o_mem_wr_data),
    .o_mem_wr_last       (o_mem_wr_last),
    .o_mem_wr_is_kv      (o_mem_wr_is_kv),
    .o_mem_wr_is_boot    (o_mem_wr_is_boot),
    .i_mem_wr_done_evt   (i_mem_wr_done_evt)
  );

  airtllm_wbuf_replay u_wbuf_replay (
    .i_clk             (i_clk),
    .i_rst_n           (i_rst_n),
    .i_wbuf_ctrl_valid (sched_wbuf_ctrl_valid),
    .i_wbuf_ctrl_word  (sched_wbuf_ctrl_word),
    .o_wbuf_slot_ready (wbuf_slot_ready),
    .o_wbuf_err        (wbuf_err),
    .i_dma_wgt_valid   (mux_wbuf_rd_ret_valid),
    .o_dma_wgt_ready   (wbuf_dma_ready),
    .i_dma_wgt_data    (mux_wbuf_rd_ret_data),
    .i_dma_wgt_last    (mux_wbuf_rd_ret_last),
    .o_dsp_wgt_bus     (wbuf_dsp_wgt_bus),
    .o_wscale_bus      (wbuf_wscale_bus)
  );

  airtllm_act_ram u_act_ram (
    .i_clk                (i_clk),
    .i_rst_n              (i_rst_n),
    .i_act_ctrl_valid     (sched_act_ctrl_valid),
    .i_act_ctrl_word      (sched_act_ctrl_word),
    .o_act_rows_loaded    (act_rows_loaded),
    .o_act_err            (act_err),
    .s_axis_act_tvalid    (m_mux_axis_act_tvalid),
    .s_axis_act_tready    (m_mux_axis_act_tready),
    .s_axis_act_tdata     (m_mux_axis_act_tdata),
    .s_axis_act_tuser     (m_mux_axis_act_tuser),
    .s_axis_act_tlast     (m_mux_axis_act_tlast),
    .s_axis_int_wr_tvalid (m_fu_axis_scr_tvalid),
    .s_axis_int_wr_tready (m_fu_axis_scr_tready),
    .s_axis_int_wr_tdata  (m_fu_axis_scr_tdata),
    .s_axis_int_wr_tuser  (m_fu_axis_scr_tuser),
    .s_axis_int_wr_tlast  (m_fu_axis_scr_tlast),
    .o_dsp_act_bus        (act_dsp_act_bus),
    .o_ascale_bus         (act_ascale_bus),
    .i_bf16_rd_en         (fa2_bf16_qkv_rd_en),
    .i_bf16_rd_addr       (fa2_bf16_qkv_rd_addr),
    .o_bf16_rd_data       (act_bf16_rd_data),
    .o_bf16_rd_valid      (act_bf16_rd_valid),
    .i_fa2_bf16_wr_en     (fa2_bf16_wr_en),
    .i_fa2_bf16_wr_addr   (fa2_bf16_wr_addr),
    .i_fa2_bf16_wr_data   (fa2_bf16_wr_data)
  );

  airtllm_dsp_bank u_dsp_bank (
    .i_clk         (i_clk),
    .i_dsp_act_bus (act_dsp_act_bus),
    .i_dsp_wgt_bus (wbuf_dsp_wgt_bus),
    .o_dsp_acc_bus (dsp_acc_bus)
  );

  airtllm_post_fuse #(
    .PF_DSP_ALU_EN (PF_DSP_ALU_EN)
  ) u_post_fuse (
    .i_clk               (i_clk),
    .i_rst_n             (i_rst_n),
    .i_pf_ctrl_valid     (sched_pf_ctrl_valid),
    .i_pf_ctrl_word      (sched_pf_ctrl_word),
    .o_pf_drain_idle     (pf_drain_idle),
    .o_pf_deq_drain_busy (pf_deq_drain_busy),
    .o_pf_err            (pf_err),
    .i_dsp_acc_bus       (dsp_acc_bus),
    .i_ascale_bus        (act_ascale_bus),
    .i_wscale_bus        (wbuf_wscale_bus),
    .s_axis_fa_in_tvalid (m_mux_axis_fa_pf_tvalid),
    .s_axis_fa_in_tready (m_mux_axis_fa_pf_tready),
    .s_axis_fa_in_tdata  (m_mux_axis_fa_pf_tdata),
    .s_axis_fa_in_tuser  (m_mux_axis_fa_pf_tuser),
    .s_axis_fa_in_tlast  (m_mux_axis_fa_pf_tlast),
    .i_fu_row_rd_en      (fu_pf_row_rd_en),
    .i_fu_row_rd_addr    (fu_pf_row_rd_addr),
    .o_fu_row_rd_data    (pf_fu_row_rd_data),
    .o_fu_row_rd_valid   (pf_fu_row_rd_valid),
    .i_fa2_row_rd_en     (fa2_pf_row_rd_en),
    .i_fa2_row_rd_addr   (fa2_pf_row_rd_addr),
    .o_fa2_row_rd_data   (pf_fa2_row_rd_data),
    .o_fa2_row_rd_valid  (pf_fa2_row_rd_valid),
    .m_axis_res_tvalid   (m_axis_res_tvalid),
    .m_axis_res_tready   (m_axis_res_tready),
    .m_axis_res_tdata    (m_axis_res_tdata),
    .m_axis_res_tuser    (m_axis_res_tuser),
    .m_axis_res_tlast    (m_axis_res_tlast)
  );

  airtllm_fused_mlp u_fused_mlp (
    .i_clk                    (i_clk),
    .i_rst_n                  (i_rst_n),
    .i_sw_soft_rst            (cmd_sw_soft_rst),
    .i_fu_cmd_valid           (cmd_fu_valid),
    .o_fu_cmd_ready           (fu_cmd_ready),
    .i_fu_cmd_word            (cmd_fu_word),
    .o_fu_cmd_done            (fu_cmd_done),
    .o_fu_cmd_err             (fu_cmd_err),
    .o_fu_sub_valid           (fu_sub_valid),
    .i_fu_sub_ready           (sched_fu_sub_ready),
    .o_fu_sub_word            (fu_sub_word),
    .i_fu_sub_done            (sched_fu_sub_done),
    .i_fu_sub_err             (sched_fu_sub_err),
    .o_pf_row_rd_en           (fu_pf_row_rd_en),
    .o_pf_row_rd_addr         (fu_pf_row_rd_addr),
    .i_pf_row_rd_data         (pf_fu_row_rd_data),
    .i_pf_row_rd_valid        (pf_fu_row_rd_valid),
    .m_axis_scratch_wr_tvalid (m_fu_axis_scr_tvalid),
    .m_axis_scratch_wr_tready (m_fu_axis_scr_tready),
    .m_axis_scratch_wr_tdata  (m_fu_axis_scr_tdata),
    .m_axis_scratch_wr_tuser  (m_fu_axis_scr_tuser),
    .m_axis_scratch_wr_tlast  (m_fu_axis_scr_tlast),
    .m_axis_math_req_tvalid   (m_fu_axis_math_req_tvalid),
    .m_axis_math_req_tready   (m_fu_axis_math_req_tready),
    .m_axis_math_req_tdata    (m_fu_axis_math_req_tdata),
    .m_axis_math_req_tlast    (m_fu_axis_math_req_tlast),
    .s_axis_math_res_tvalid   (m_fp32_axis_fu_res_tvalid),
    .s_axis_math_res_tready   (m_fp32_axis_fu_res_tready),
    .s_axis_math_res_tdata    (m_fp32_axis_fu_res_tdata),
    .s_axis_math_res_tlast    (m_fp32_axis_fu_res_tlast),
    .i_fa_qwr_start           (cmd_fa_qwr_start),
    .i_fa_qwr_row_base        (cmd_fa_qwr_row_base),
    .i_fa_qwr_rows            (cmd_fa_qwr_rows),
    .i_fa_qwr_dim_k           (cmd_fa_qwr_dim_k),
    .o_fa_qwr_done            (fu_fa_qwr_done),
    .o_fa_qwr_err             (fu_fa_qwr_err),
    .s_axis_fa_tvalid         (m_mux_axis_fa_fu_tvalid),
    .s_axis_fa_tready         (m_mux_axis_fa_fu_tready),
    .s_axis_fa_tdata          (m_mux_axis_fa_fu_tdata),
    .s_axis_fa_tuser          (m_mux_axis_fa_fu_tuser),
    .s_axis_fa_tlast          (m_mux_axis_fa_fu_tlast),
    .o_sc_rd_req_valid        (fu_sc_rd_req_valid),
    .i_sc_rd_req_ready        (mux_sc_rd_req_ready),
    .o_sc_rd_req_pkt          (fu_sc_rd_req_pkt),
    .i_sc_rd_valid            (mux_sc_rd_ret_valid),
    .o_sc_rd_ready            (fu_sc_rd_ready),
    .i_sc_rd_data             (mux_sc_rd_ret_data),
    .i_sc_rd_last             (mux_sc_rd_ret_last),
    .o_sc_wr_valid            (fu_sc_wr_valid),
    .i_sc_wr_ready            (mux_sc_wr_ready),
    .o_sc_wr_addr             (fu_sc_wr_addr),
    .o_sc_wr_len              (fu_sc_wr_len),
    .o_sc_wr_data             (fu_sc_wr_data),
    .o_sc_wr_last             (fu_sc_wr_last)
  );

  airtllm_fa2_pipe u_fa2_pipe (
    .i_clk                  (i_clk),
    .i_rst_n                (i_rst_n),
    .i_fa2_cmd_valid        (cmd_fa2_valid),
    .o_fa2_cmd_ready        (fa2_cmd_ready),
    .i_fa2_cmd_word         (cmd_fa2_word),
    .o_fa2_cmd_done         (fa2_cmd_done),
    .o_fa2_cmd_err          (fa2_cmd_err),
    .o_fa2_sub_valid        (fa2_sub_valid),
    .i_fa2_sub_ready        (sched_fa2_sub_ready),
    .o_fa2_sub_word         (fa2_sub_word),
    .i_fa2_sub_done         (sched_fa2_sub_done),
    .i_fa2_sub_err          (sched_fa2_sub_err),
    .o_fa2_mem_req_valid    (fa2_mem_req_valid),
    .i_fa2_mem_req_ready    (mux_fa2_rd_req_ready),
    .o_fa2_mem_req_pkt      (fa2_mem_req_pkt),
    .i_kv_rd_valid          (mux_fa2_rd_ret_valid),
    .o_kv_rd_ready          (fa2_kv_rd_ready),
    .i_kv_rd_data           (mux_fa2_rd_ret_data),
    .i_kv_rd_last           (mux_fa2_rd_ret_last),
    .o_kv_wr_valid          (fa2_kv_wr_valid),
    .i_kv_wr_ready          (mux_kv_wr_ready),
    .o_kv_wr_beat           (fa2_kv_wr_beat),
    .o_kv_wr_len            (fa2_kv_wr_len),
    .o_kv_wr_data           (fa2_kv_wr_data),
    .o_kv_wr_last           (fa2_kv_wr_last),
    .o_bf16_qkv_rd_en       (fa2_bf16_qkv_rd_en),
    .o_bf16_qkv_rd_addr     (fa2_bf16_qkv_rd_addr),
    .i_bf16_qkv_rd_data     (act_bf16_rd_data),
    .i_bf16_qkv_rd_valid    (act_bf16_rd_valid),
    .o_bf16_wr_en           (fa2_bf16_wr_en),
    .o_bf16_wr_addr         (fa2_bf16_wr_addr),
    .o_bf16_wr_data         (fa2_bf16_wr_data),
    .o_pf_row_rd_en         (fa2_pf_row_rd_en),
    .o_pf_row_rd_addr       (fa2_pf_row_rd_addr),
    .i_pf_row_rd_data       (pf_fa2_row_rd_data),
    .i_pf_row_rd_valid      (pf_fa2_row_rd_valid),
    .m_axis_math_req_tvalid (m_fa2_axis_math_req_tvalid),
    .m_axis_math_req_tready (m_fa2_axis_math_req_tready),
    .m_axis_math_req_tdata  (m_fa2_axis_math_req_tdata),
    .m_axis_math_req_tlast  (m_fa2_axis_math_req_tlast),
    .s_axis_math_res_tvalid (m_fp32_axis_fa2_res_tvalid),
    .s_axis_math_res_tready (m_fp32_axis_fa2_res_tready),
    .s_axis_math_res_tdata  (m_fp32_axis_fa2_res_tdata),
    .s_axis_math_res_tlast  (m_fp32_axis_fa2_res_tlast),
    .m_axis_qkn_req_tvalid  (m_fa2_axis_qkn_req_tvalid),
    .m_axis_qkn_req_tready  (m_fa2_axis_qkn_req_tready),
    .m_axis_qkn_req_tdata   (m_fa2_axis_qkn_req_tdata),
    .m_axis_qkn_req_tlast   (m_fa2_axis_qkn_req_tlast),
    .s_axis_qkn_res_tvalid  (m_fp32_axis_qkn_res_tvalid),
    .s_axis_qkn_res_tready  (m_fp32_axis_qkn_res_tready),
    .s_axis_qkn_res_tdata   (m_fp32_axis_qkn_res_tdata),
    .s_axis_qkn_res_tlast   (m_fp32_axis_qkn_res_tlast),
    .m_axis_fa_out_tvalid   (m_fa2_axis_out_tvalid),
    .m_axis_fa_out_tready   (m_fa2_axis_out_tready),
    .m_axis_fa_out_tdata    (m_fa2_axis_out_tdata),
    .m_axis_fa_out_tuser    (m_fa2_axis_out_tuser),
    .m_axis_fa_out_tlast    (m_fa2_axis_out_tlast)
  );

  airtllm_fp32_stream_pipe u_fp32_pipe (
    .i_clk             (i_clk),
    .i_rst_n           (i_rst_n),
    .s_axis_fa2_tvalid (m_fa2_axis_math_req_tvalid),
    .s_axis_fa2_tready (m_fa2_axis_math_req_tready),
    .s_axis_fa2_tdata  (m_fa2_axis_math_req_tdata),
    .s_axis_fa2_tlast  (m_fa2_axis_math_req_tlast),
    .m_axis_fa2_tvalid (m_fp32_axis_fa2_res_tvalid),
    .m_axis_fa2_tready (m_fp32_axis_fa2_res_tready),
    .m_axis_fa2_tdata  (m_fp32_axis_fa2_res_tdata),
    .m_axis_fa2_tlast  (m_fp32_axis_fa2_res_tlast),
    .s_axis_fu_tvalid  (m_fu_axis_math_req_tvalid),
    .s_axis_fu_tready  (m_fu_axis_math_req_tready),
    .s_axis_fu_tdata   (m_fu_axis_math_req_tdata),
    .s_axis_fu_tlast   (m_fu_axis_math_req_tlast),
    .m_axis_fu_tvalid  (m_fp32_axis_fu_res_tvalid),
    .m_axis_fu_tready  (m_fp32_axis_fu_res_tready),
    .m_axis_fu_tdata   (m_fp32_axis_fu_res_tdata),
    .m_axis_fu_tlast   (m_fp32_axis_fu_res_tlast),
    .s_axis_qkn_tvalid (m_fa2_axis_qkn_req_tvalid),
    .s_axis_qkn_tready (m_fa2_axis_qkn_req_tready),
    .s_axis_qkn_tdata  (m_fa2_axis_qkn_req_tdata),
    .s_axis_qkn_tlast  (m_fa2_axis_qkn_req_tlast),
    .m_axis_qkn_tvalid (m_fp32_axis_qkn_res_tvalid),
    .m_axis_qkn_tready (m_fp32_axis_qkn_res_tready),
    .m_axis_qkn_tdata  (m_fp32_axis_qkn_res_tdata),
    .m_axis_qkn_tlast  (m_fp32_axis_qkn_res_tlast)
  );
endmodule
