// Pure-wiring VecHub top integrating CSR, DescSeq, AllReduce/TopK, Xbar, NormQuant, and MoE.
// RTL_STRUCTURE: wiring
// RTL_CHILD_INSTANCE_SITES: 7
module airtllm_vec_hub (
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic         i_clk,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic         i_rst_n,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         o_irq,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         o_sw_soft_rst,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [39:0]  o_ch2_base,
  // Unified AXI4-Lite CSR slave (0xA000_0000, clk_hp domain).
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic [15:0]  s_axi_ctrl_awaddr,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic [2:0]   s_axi_ctrl_awprot,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         s_axi_ctrl_awvalid,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         s_axi_ctrl_awready,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic [31:0]  s_axi_ctrl_wdata,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic [3:0]   s_axi_ctrl_wstrb,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         s_axi_ctrl_wvalid,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         s_axi_ctrl_wready,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [1:0]   s_axi_ctrl_bresp,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         s_axi_ctrl_bvalid,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         s_axi_ctrl_bready,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic [15:0]  s_axi_ctrl_araddr,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic [2:0]   s_axi_ctrl_arprot,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         s_axi_ctrl_arvalid,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         s_axi_ctrl_arready,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [31:0]  s_axi_ctrl_rdata,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [1:0]   s_axi_ctrl_rresp,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         s_axi_ctrl_rvalid,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         s_axi_ctrl_rready,
  // Command out (4x128b) and Event in (3x64b) to/from CH0, CH1, and CH2.
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         m_axis_cmd_ch0_tvalid,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         m_axis_cmd_ch0_tready,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [127:0] m_axis_cmd_ch0_tdata,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         m_axis_cmd_ch0_tlast,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         m_axis_cmd_ch1_tvalid,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         m_axis_cmd_ch1_tready,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [127:0] m_axis_cmd_ch1_tdata,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         m_axis_cmd_ch1_tlast,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         m_axis_cmd_ch2_tvalid,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         m_axis_cmd_ch2_tready,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [127:0] m_axis_cmd_ch2_tdata,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         m_axis_cmd_ch2_tlast,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         s_axis_evt_ch0_tvalid,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         s_axis_evt_ch0_tready,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic [63:0]  s_axis_evt_ch0_tdata,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         s_axis_evt_ch0_tlast,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         s_axis_evt_ch1_tvalid,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         s_axis_evt_ch1_tready,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic [63:0]  s_axis_evt_ch1_tdata,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         s_axis_evt_ch1_tlast,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         s_axis_evt_ch2_tvalid,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         s_axis_evt_ch2_tready,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic [63:0]  s_axis_evt_ch2_tdata,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         s_axis_evt_ch2_tlast,
  // Broadcast activation/boot streams out (133b) and result/TopK streams in (133b).
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         m_axis_act_ch0_tvalid,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         m_axis_act_ch0_tready,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [127:0] m_axis_act_ch0_tdata,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [3:0]   m_axis_act_ch0_tuser,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         m_axis_act_ch0_tlast,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         m_axis_act_ch1_tvalid,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         m_axis_act_ch1_tready,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [127:0] m_axis_act_ch1_tdata,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [3:0]   m_axis_act_ch1_tuser,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         m_axis_act_ch1_tlast,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         m_axis_act_ch2_tvalid,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         m_axis_act_ch2_tready,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [127:0] m_axis_act_ch2_tdata,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [3:0]   m_axis_act_ch2_tuser,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         m_axis_act_ch2_tlast,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         s_axis_res_ch0_tvalid,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         s_axis_res_ch0_tready,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic [127:0] s_axis_res_ch0_tdata,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic [3:0]   s_axis_res_ch0_tuser,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         s_axis_res_ch0_tlast,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         s_axis_res_ch1_tvalid,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         s_axis_res_ch1_tready,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic [127:0] s_axis_res_ch1_tdata,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic [3:0]   s_axis_res_ch1_tuser,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         s_axis_res_ch1_tlast,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         s_axis_res_ch2_tvalid,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         s_axis_res_ch2_tready,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic [127:0] s_axis_res_ch2_tdata,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic [3:0]   s_axis_res_ch2_tuser,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         s_axis_res_ch2_tlast,
  // PS-HP 4xHP Mode A / Mode C read interface and OCM write stream.
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         o_ps_rd_req_valid,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         i_ps_rd_req_ready,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [95:0]  o_ps_rd_req_pkt,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         i_ps_rd_ret_valid,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         o_ps_rd_ret_ready,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic [255:0] i_ps_rd_ret_data,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         i_ps_rd_ret_last,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         m_axis_ocm_wr_tvalid,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         m_axis_ocm_wr_tready,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [127:0] m_axis_ocm_wr_tdata,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         m_axis_ocm_wr_tlast,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic [1:0]   i_ocm_wr_done_evt
);
  // CSR <-> DescSeq internal control and status wires.
  logic         seq_desc_rd_en;
  logic [8:0]   seq_desc_rd_addr;
  logic         csr_cmd_valid;
  logic [255:0] csr_cmd_word;
  logic         csr_start_pulse;
  logic         csr_soft_rst;
  logic [39:0]  csr_ch2_base;
  logic [295:0] csr_step_bus;
  logic [63:0]  seq_stat_raw;
  logic [63:0]  csr_stat_word;

  // Broadcast 128b hub config and status/event feedback wires.
  logic         seq_hub_cfg_valid;
  logic [127:0] seq_hub_cfg_word;
  logic         ar_tlast_idle;
  logic         ar_ch2_align_wait;
  logic [31:0]  moe_route_evt;
  logic [31:0]  seq_moe_route_evt;
  logic         nq_busy;
  logic         nq_err;
  logic         moe_gather_valid;
  logic [15:0]  moe_gather_slot_id;
  logic         ar_topk_snoop_valid;

  // Internal AXIS interconnects between Hub subsystems.
  logic         m_ar_axis_red_tvalid;
  logic         m_ar_axis_red_tready;
  logic [127:0] m_ar_axis_red_tdata;
  logic [3:0]   m_ar_axis_red_tuser;
  logic         m_ar_axis_red_tlast;

  logic         m_ar_axis_topk_tvalid;
  logic         m_ar_axis_topk_tready;
  logic [127:0] m_ar_axis_topk_tdata;
  logic         m_ar_axis_topk_tlast;

  logic         m_ar_axis_moe_tvalid;
  logic         m_ar_axis_moe_tready;
  logic [127:0] m_ar_axis_moe_tdata;
  logic [3:0]   m_ar_axis_moe_tuser;
  logic         m_ar_axis_moe_tlast;

  logic         m_seq_axis_ocm_tvalid;
  logic         m_seq_axis_ocm_tready;
  logic [127:0] m_seq_axis_ocm_tdata;
  logic         m_seq_axis_ocm_tlast;

  logic         m_nq_axis_act_tvalid;
  logic         m_nq_axis_act_tready;
  logic [127:0] m_nq_axis_act_tdata;
  logic [3:0]   m_nq_axis_act_tuser;
  logic         m_nq_axis_act_tlast;

  logic         m_nq_axis_moe_tvalid;
  logic         m_nq_axis_moe_tready;
  logic [127:0] m_nq_axis_moe_tdata;
  logic [3:0]   m_nq_axis_moe_tuser;
  logic         m_nq_axis_moe_tlast;

  logic         m_moe_axis_tok_tvalid;
  logic         m_moe_axis_tok_tready;
  logic [127:0] m_moe_axis_tok_tdata;
  logic [3:0]   m_moe_axis_tok_tuser;
  logic         m_moe_axis_tok_tlast;

  logic         m_moe_axis_drain_tvalid;
  logic         m_moe_axis_drain_tready;
  logic [127:0] m_moe_axis_drain_tdata;
  logic [3:0]   m_moe_axis_drain_tuser;
  logic         m_moe_axis_drain_tlast;

  logic         m_xbar_axis_emb_tvalid;
  logic         m_xbar_axis_emb_tready;
  logic [127:0] m_xbar_axis_emb_tdata;
  logic [3:0]   m_xbar_axis_emb_tuser;
  logic         m_xbar_axis_emb_tlast;

  logic         m_xbar_axis_gamma_tvalid;
  logic         m_xbar_axis_gamma_tready;
  logic [127:0] m_xbar_axis_gamma_tdata;
  logic         m_xbar_axis_gamma_tlast;

  logic         m_xbar_axis_bias_tvalid;
  logic         m_xbar_axis_bias_tready;
  logic [127:0] m_xbar_axis_bias_tdata;
  logic         m_xbar_axis_bias_tlast;

  logic         m_xbar_axis_desc_tvalid;
  logic         m_xbar_axis_desc_tready;
  logic [127:0] m_xbar_axis_desc_tdata;
  logic         m_xbar_axis_desc_tlast;

  assign o_sw_soft_rst = csr_soft_rst;
  assign o_ch2_base    = csr_ch2_base;

  // Child 1: Status/perf probe join, TopK snoop qualifier, and MoE bias done pulse.
  airtllm_hub_stat_join u_hub_stat_join (
    .i_seq_stat_word     (seq_stat_raw),
    .i_ar_ch2_align_wait (ar_ch2_align_wait),
    .i_nq_busy           (nq_busy),
    .i_nq_err            (nq_err),
    .i_topk_valid        (m_ar_axis_topk_tvalid),
    .i_topk_ready        (m_ar_axis_topk_tready),
    .i_moe_route_evt     (moe_route_evt),
    .i_bias_valid        (m_xbar_axis_bias_tvalid),
    .i_bias_ready        (m_xbar_axis_bias_tready),
    .i_bias_last         (m_xbar_axis_bias_tlast),
    .o_csr_stat_word     (csr_stat_word),
    .o_topk_snoop_we     (ar_topk_snoop_valid),
    .o_seq_moe_evt       (seq_moe_route_evt)
  );

  // Child 2: Zero-FSM AXI4-Lite CSR bank and 4.0-BRAM resident descriptor RAM.
  airtllm_hub_csr_axil_reg u_csr_axil_reg (
    .i_clk                   (i_clk),
    .i_rst_n                 (i_rst_n),
    .s_axi_ctrl_awaddr       (s_axi_ctrl_awaddr),
    .s_axi_ctrl_awprot       (s_axi_ctrl_awprot),
    .s_axi_ctrl_awvalid      (s_axi_ctrl_awvalid),
    .s_axi_ctrl_awready      (s_axi_ctrl_awready),
    .s_axi_ctrl_wdata        (s_axi_ctrl_wdata),
    .s_axi_ctrl_wstrb        (s_axi_ctrl_wstrb),
    .s_axi_ctrl_wvalid       (s_axi_ctrl_wvalid),
    .s_axi_ctrl_wready       (s_axi_ctrl_wready),
    .s_axi_ctrl_bresp        (s_axi_ctrl_bresp),
    .s_axi_ctrl_bvalid       (s_axi_ctrl_bvalid),
    .s_axi_ctrl_bready       (s_axi_ctrl_bready),
    .s_axi_ctrl_araddr       (s_axi_ctrl_araddr),
    .s_axi_ctrl_arprot       (s_axi_ctrl_arprot),
    .s_axi_ctrl_arvalid      (s_axi_ctrl_arvalid),
    .s_axi_ctrl_arready      (s_axi_ctrl_arready),
    .s_axi_ctrl_rdata        (s_axi_ctrl_rdata),
    .s_axi_ctrl_rresp        (s_axi_ctrl_rresp),
    .s_axi_ctrl_rvalid       (s_axi_ctrl_rvalid),
    .s_axi_ctrl_rready       (s_axi_ctrl_rready),
    .s_axis_desc_load_tvalid (m_xbar_axis_desc_tvalid),
    .s_axis_desc_load_tready (m_xbar_axis_desc_tready),
    .s_axis_desc_load_tdata  (m_xbar_axis_desc_tdata),
    .s_axis_desc_load_tlast  (m_xbar_axis_desc_tlast),
    .i_topk_snoop_valid      (ar_topk_snoop_valid),
    .i_topk_snoop_data       (m_ar_axis_topk_tdata),
    .i_topk_snoop_last       (m_ar_axis_topk_tlast),
    .o_irq                   (o_irq),
    .i_desc_rd_en            (seq_desc_rd_en),
    .i_desc_rd_addr          (seq_desc_rd_addr),
    .o_csr_cmd_valid         (csr_cmd_valid),
    .o_csr_cmd_word          (csr_cmd_word),
    .o_csr_start_pulse       (csr_start_pulse),
    .o_csr_soft_rst          (csr_soft_rst),
    .o_csr_step_bus          (csr_step_bus),
    .i_seq_stat_word         (csr_stat_word),
    .o_ch2_base              (csr_ch2_base)
  );

  // Child 3: Seven-state one-hot macro descriptor sequencer.
  airtllm_desc_seq u_desc_seq (
    .i_clk                 (i_clk),
    .i_rst_n               (i_rst_n),
    .o_desc_rd_en          (seq_desc_rd_en),
    .o_desc_rd_addr        (seq_desc_rd_addr),
    .i_csr_cmd_valid       (csr_cmd_valid),
    .i_csr_cmd_word        (csr_cmd_word),
    .i_csr_start_pulse     (csr_start_pulse),
    .i_csr_soft_rst        (csr_soft_rst),
    .i_csr_step_bus        (csr_step_bus),
    .i_ch2_base            (csr_ch2_base),
    .o_seq_stat_word       (seq_stat_raw),
    .m_axis_cmd_ch0_tvalid (m_axis_cmd_ch0_tvalid),
    .m_axis_cmd_ch0_tready (m_axis_cmd_ch0_tready),
    .m_axis_cmd_ch0_tdata  (m_axis_cmd_ch0_tdata),
    .m_axis_cmd_ch0_tlast  (m_axis_cmd_ch0_tlast),
    .m_axis_cmd_ch1_tvalid (m_axis_cmd_ch1_tvalid),
    .m_axis_cmd_ch1_tready (m_axis_cmd_ch1_tready),
    .m_axis_cmd_ch1_tdata  (m_axis_cmd_ch1_tdata),
    .m_axis_cmd_ch1_tlast  (m_axis_cmd_ch1_tlast),
    .m_axis_cmd_ch2_tvalid (m_axis_cmd_ch2_tvalid),
    .m_axis_cmd_ch2_tready (m_axis_cmd_ch2_tready),
    .m_axis_cmd_ch2_tdata  (m_axis_cmd_ch2_tdata),
    .m_axis_cmd_ch2_tlast  (m_axis_cmd_ch2_tlast),
    .s_axis_evt_ch0_tvalid (s_axis_evt_ch0_tvalid),
    .s_axis_evt_ch0_tready (s_axis_evt_ch0_tready),
    .s_axis_evt_ch0_tdata  (s_axis_evt_ch0_tdata),
    .s_axis_evt_ch0_tlast  (s_axis_evt_ch0_tlast),
    .s_axis_evt_ch1_tvalid (s_axis_evt_ch1_tvalid),
    .s_axis_evt_ch1_tready (s_axis_evt_ch1_tready),
    .s_axis_evt_ch1_tdata  (s_axis_evt_ch1_tdata),
    .s_axis_evt_ch1_tlast  (s_axis_evt_ch1_tlast),
    .s_axis_evt_ch2_tvalid (s_axis_evt_ch2_tvalid),
    .s_axis_evt_ch2_tready (s_axis_evt_ch2_tready),
    .s_axis_evt_ch2_tdata  (s_axis_evt_ch2_tdata),
    .s_axis_evt_ch2_tlast  (s_axis_evt_ch2_tlast),
    .o_hub_cfg_valid       (seq_hub_cfg_valid),
    .o_hub_cfg_word        (seq_hub_cfg_word),
    .i_ar_tlast_idle       (ar_tlast_idle),
    .i_nq_busy             (nq_busy),
    .i_moe_route_evt       (seq_moe_route_evt),
    .o_ps_rd_req_valid     (o_ps_rd_req_valid),
    .i_ps_rd_req_ready     (i_ps_rd_req_ready),
    .o_ps_rd_req_pkt       (o_ps_rd_req_pkt),
    .m_axis_ocm_cmd_tvalid (m_seq_axis_ocm_tvalid),
    .m_axis_ocm_cmd_tready (m_seq_axis_ocm_tready),
    .m_axis_ocm_cmd_tdata  (m_seq_axis_ocm_tdata),
    .m_axis_ocm_cmd_tlast  (m_seq_axis_ocm_tlast),
    .i_ocm_wr_done_evt     (i_ocm_wr_done_evt)
  );

  // Child 4: 3-way lockstep AllReduce, Concat, and sorted-head Global TopK-16 merger.
  airtllm_hub_allreduce u_hub_allreduce (
    .i_clk                  (i_clk),
    .i_rst_n                (i_rst_n),
    .i_hub_cfg_valid        (seq_hub_cfg_valid),
    .i_hub_cfg_word         (seq_hub_cfg_word),
    .o_ar_tlast_idle        (ar_tlast_idle),
    .o_ch2_align_wait       (ar_ch2_align_wait),
    .s_axis_res_ch0_tvalid  (s_axis_res_ch0_tvalid),
    .s_axis_res_ch0_tready  (s_axis_res_ch0_tready),
    .s_axis_res_ch0_tdata   (s_axis_res_ch0_tdata),
    .s_axis_res_ch0_tuser   (s_axis_res_ch0_tuser),
    .s_axis_res_ch0_tlast   (s_axis_res_ch0_tlast),
    .s_axis_res_ch1_tvalid  (s_axis_res_ch1_tvalid),
    .s_axis_res_ch1_tready  (s_axis_res_ch1_tready),
    .s_axis_res_ch1_tdata   (s_axis_res_ch1_tdata),
    .s_axis_res_ch1_tuser   (s_axis_res_ch1_tuser),
    .s_axis_res_ch1_tlast   (s_axis_res_ch1_tlast),
    .s_axis_res_ch2_tvalid  (s_axis_res_ch2_tvalid),
    .s_axis_res_ch2_tready  (s_axis_res_ch2_tready),
    .s_axis_res_ch2_tdata   (s_axis_res_ch2_tdata),
    .s_axis_res_ch2_tuser   (s_axis_res_ch2_tuser),
    .s_axis_res_ch2_tlast   (s_axis_res_ch2_tlast),
    .m_axis_red_out_tvalid  (m_ar_axis_red_tvalid),
    .m_axis_red_out_tready  (m_ar_axis_red_tready),
    .m_axis_red_out_tdata   (m_ar_axis_red_tdata),
    .m_axis_red_out_tuser   (m_ar_axis_red_tuser),
    .m_axis_red_out_tlast   (m_ar_axis_red_tlast),
    .m_axis_topk_out_tvalid (m_ar_axis_topk_tvalid),
    .m_axis_topk_out_tready (m_ar_axis_topk_tready),
    .m_axis_topk_out_tdata  (m_ar_axis_topk_tdata),
    .m_axis_topk_out_tlast  (m_ar_axis_topk_tlast),
    .m_axis_moe_out_tvalid  (m_ar_axis_moe_tvalid),
    .m_axis_moe_out_tready  (m_ar_axis_moe_tready),
    .m_axis_moe_out_tdata   (m_ar_axis_moe_tdata),
    .m_axis_moe_out_tuser   (m_ar_axis_moe_tuser),
    .m_axis_moe_out_tlast   (m_ar_axis_moe_tlast)
  );

  // Child 5: Hub crossbar with 256b Dual-Ch Scheme A return and 3x isolated 133b slices.
  airtllm_hub_xbar u_hub_xbar (
    .i_clk                   (i_clk),
    .i_rst_n                 (i_rst_n),
    .i_hub_cfg_valid         (seq_hub_cfg_valid),
    .i_hub_cfg_word          (seq_hub_cfg_word),
    .s_axis_norm_act_tvalid  (m_nq_axis_act_tvalid),
    .s_axis_norm_act_tready  (m_nq_axis_act_tready),
    .s_axis_norm_act_tdata   (m_nq_axis_act_tdata),
    .s_axis_norm_act_tuser   (m_nq_axis_act_tuser),
    .s_axis_norm_act_tlast   (m_nq_axis_act_tlast),
    .s_axis_moe_act_tvalid   (m_moe_axis_tok_tvalid),
    .s_axis_moe_act_tready   (m_moe_axis_tok_tready),
    .s_axis_moe_act_tdata    (m_moe_axis_tok_tdata),
    .s_axis_moe_act_tuser    (m_moe_axis_tok_tuser),
    .s_axis_moe_act_tlast    (m_moe_axis_tok_tlast),
    .s_axis_topk_tvalid      (m_ar_axis_topk_tvalid),
    .s_axis_topk_tready      (m_ar_axis_topk_tready),
    .s_axis_topk_tdata       (m_ar_axis_topk_tdata),
    .s_axis_topk_tlast       (m_ar_axis_topk_tlast),
    .s_axis_wr_cmd_tvalid    (m_seq_axis_ocm_tvalid),
    .s_axis_wr_cmd_tready    (m_seq_axis_ocm_tready),
    .s_axis_wr_cmd_tdata     (m_seq_axis_ocm_tdata),
    .s_axis_wr_cmd_tlast     (m_seq_axis_ocm_tlast),
    .i_ps_rd_ret_valid       (i_ps_rd_ret_valid),
    .o_ps_rd_ret_ready       (o_ps_rd_ret_ready),
    .i_ps_rd_ret_data        (i_ps_rd_ret_data),
    .i_ps_rd_ret_last        (i_ps_rd_ret_last),
    .m_axis_act_ch0_tvalid   (m_axis_act_ch0_tvalid),
    .m_axis_act_ch0_tready   (m_axis_act_ch0_tready),
    .m_axis_act_ch0_tdata    (m_axis_act_ch0_tdata),
    .m_axis_act_ch0_tuser    (m_axis_act_ch0_tuser),
    .m_axis_act_ch0_tlast    (m_axis_act_ch0_tlast),
    .m_axis_act_ch1_tvalid   (m_axis_act_ch1_tvalid),
    .m_axis_act_ch1_tready   (m_axis_act_ch1_tready),
    .m_axis_act_ch1_tdata    (m_axis_act_ch1_tdata),
    .m_axis_act_ch1_tuser    (m_axis_act_ch1_tuser),
    .m_axis_act_ch1_tlast    (m_axis_act_ch1_tlast),
    .m_axis_act_ch2_tvalid   (m_axis_act_ch2_tvalid),
    .m_axis_act_ch2_tready   (m_axis_act_ch2_tready),
    .m_axis_act_ch2_tdata    (m_axis_act_ch2_tdata),
    .m_axis_act_ch2_tuser    (m_axis_act_ch2_tuser),
    .m_axis_act_ch2_tlast    (m_axis_act_ch2_tlast),
    .m_axis_ocm_wr_tvalid    (m_axis_ocm_wr_tvalid),
    .m_axis_ocm_wr_tready    (m_axis_ocm_wr_tready),
    .m_axis_ocm_wr_tdata     (m_axis_ocm_wr_tdata),
    .m_axis_ocm_wr_tlast     (m_axis_ocm_wr_tlast),
    .m_axis_emb_out_tvalid   (m_xbar_axis_emb_tvalid),
    .m_axis_emb_out_tready   (m_xbar_axis_emb_tready),
    .m_axis_emb_out_tdata    (m_xbar_axis_emb_tdata),
    .m_axis_emb_out_tuser    (m_xbar_axis_emb_tuser),
    .m_axis_emb_out_tlast    (m_xbar_axis_emb_tlast),
    .m_axis_gamma_out_tvalid (m_xbar_axis_gamma_tvalid),
    .m_axis_gamma_out_tready (m_xbar_axis_gamma_tready),
    .m_axis_gamma_out_tdata  (m_xbar_axis_gamma_tdata),
    .m_axis_gamma_out_tlast  (m_xbar_axis_gamma_tlast),
    .m_axis_bias_out_tvalid  (m_xbar_axis_bias_tvalid),
    .m_axis_bias_out_tready  (m_xbar_axis_bias_tready),
    .m_axis_bias_out_tdata   (m_xbar_axis_bias_tdata),
    .m_axis_bias_out_tlast   (m_xbar_axis_bias_tlast),
    .m_axis_desc_load_tvalid (m_xbar_axis_desc_tvalid),
    .m_axis_desc_load_tready (m_xbar_axis_desc_tready),
    .m_axis_desc_load_tdata  (m_xbar_axis_desc_tdata),
    .m_axis_desc_load_tlast  (m_xbar_axis_desc_tlast)
  );

  // Child 6: Zero-conflict 3-stage 40U+4B NormQuant pipeline.
  airtllm_norm_quant u_norm_quant (
    .i_clk                   (i_clk),
    .i_rst_n                 (i_rst_n),
    .i_hub_cfg_valid         (seq_hub_cfg_valid),
    .i_hub_cfg_word          (seq_hub_cfg_word),
    .o_nq_busy               (nq_busy),
    .o_nq_err                (nq_err),
    .s_axis_ar_in_tvalid     (m_ar_axis_red_tvalid),
    .s_axis_ar_in_tready     (m_ar_axis_red_tready),
    .s_axis_ar_in_tdata      (m_ar_axis_red_tdata),
    .s_axis_ar_in_tuser      (m_ar_axis_red_tuser),
    .s_axis_ar_in_tlast      (m_ar_axis_red_tlast),
    .s_axis_emb_in_tvalid    (m_xbar_axis_emb_tvalid),
    .s_axis_emb_in_tready    (m_xbar_axis_emb_tready),
    .s_axis_emb_in_tdata     (m_xbar_axis_emb_tdata),
    .s_axis_emb_in_tuser     (m_xbar_axis_emb_tuser),
    .s_axis_emb_in_tlast     (m_xbar_axis_emb_tlast),
    .s_axis_moe_drain_tvalid (m_moe_axis_drain_tvalid),
    .s_axis_moe_drain_tready (m_moe_axis_drain_tready),
    .s_axis_moe_drain_tdata  (m_moe_axis_drain_tdata),
    .s_axis_moe_drain_tuser  (m_moe_axis_drain_tuser),
    .s_axis_moe_drain_tlast  (m_moe_axis_drain_tlast),
    .s_axis_gamma_rd_tvalid  (m_xbar_axis_gamma_tvalid),
    .s_axis_gamma_rd_tready  (m_xbar_axis_gamma_tready),
    .s_axis_gamma_rd_tdata   (m_xbar_axis_gamma_tdata),
    .s_axis_gamma_rd_tlast   (m_xbar_axis_gamma_tlast),
    .m_axis_moe_in_tvalid    (m_nq_axis_moe_tvalid),
    .m_axis_moe_in_tready    (m_nq_axis_moe_tready),
    .m_axis_moe_in_tdata     (m_nq_axis_moe_tdata),
    .m_axis_moe_in_tuser     (m_nq_axis_moe_tuser),
    .m_axis_moe_in_tlast     (m_nq_axis_moe_tlast),
    .i_gather_slot_valid     (moe_gather_valid),
    .i_gather_slot_id        (moe_gather_slot_id),
    .m_axis_act_out_tvalid   (m_nq_axis_act_tvalid),
    .m_axis_act_out_tready   (m_nq_axis_act_tready),
    .m_axis_act_out_tdata    (m_nq_axis_act_tdata),
    .m_axis_act_out_tuser    (m_nq_axis_act_tuser),
    .m_axis_act_out_tlast    (m_nq_axis_act_tlast)
  );

  // Child 7: 16-URAM MoE Router (Gate Top-4 + Scatter-Add + Drain).
  airtllm_moe_router u_moe_router (
    .i_clk                   (i_clk),
    .i_rst_n                 (i_rst_n),
    .i_hub_cfg_valid         (seq_hub_cfg_valid),
    .i_hub_cfg_word          (seq_hub_cfg_word),
    .s_axis_tok_in_tvalid    (m_nq_axis_moe_tvalid),
    .s_axis_tok_in_tready    (m_nq_axis_moe_tready),
    .s_axis_tok_in_tdata     (m_nq_axis_moe_tdata),
    .s_axis_tok_in_tuser     (m_nq_axis_moe_tuser),
    .s_axis_tok_in_tlast     (m_nq_axis_moe_tlast),
    .m_axis_tok_out_tvalid   (m_moe_axis_tok_tvalid),
    .m_axis_tok_out_tready   (m_moe_axis_tok_tready),
    .m_axis_tok_out_tdata    (m_moe_axis_tok_tdata),
    .m_axis_tok_out_tuser    (m_moe_axis_tok_tuser),
    .m_axis_tok_out_tlast    (m_moe_axis_tok_tlast),
    .o_moe_route_evt         (moe_route_evt),
    .s_axis_ar_in_tvalid     (m_ar_axis_moe_tvalid),
    .s_axis_ar_in_tready     (m_ar_axis_moe_tready),
    .s_axis_ar_in_tdata      (m_ar_axis_moe_tdata),
    .s_axis_ar_in_tuser      (m_ar_axis_moe_tuser),
    .s_axis_ar_in_tlast      (m_ar_axis_moe_tlast),
    .m_axis_res_drain_tvalid (m_moe_axis_drain_tvalid),
    .m_axis_res_drain_tready (m_moe_axis_drain_tready),
    .m_axis_res_drain_tdata  (m_moe_axis_drain_tdata),
    .m_axis_res_drain_tuser  (m_moe_axis_drain_tuser),
    .m_axis_res_drain_tlast  (m_moe_axis_drain_tlast),
    .o_gather_slot_valid     (moe_gather_valid),
    .o_gather_slot_id        (moe_gather_slot_id),
    .s_axis_bias_rd_tvalid   (m_xbar_axis_bias_tvalid),
    .s_axis_bias_rd_tready   (m_xbar_axis_bias_tready),
    .s_axis_bias_rd_tdata    (m_xbar_axis_bias_tdata),
    .s_axis_bias_rd_tlast    (m_xbar_axis_bias_tlast)
  );
endmodule
