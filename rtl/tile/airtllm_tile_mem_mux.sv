// Pure wiring 4x128-bit contiguous spatial slice shell for Tile memory mux.
// RTL_STRUCTURE: wiring
// RTL_CHILD_INSTANCE_SITES: 2
module airtllm_tile_mem_mux (
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic         i_clk,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic         i_rst_n,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         i_sw_soft_rst,
  // Boot weight load config from u_tile_cmd_fsm ({boot_beats[31:0], wgt_base_beat[31:0]})
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         i_boot_cfg_valid,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic [63:0]  i_boot_cfg_word,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         o_boot_done,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         o_boot_err,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [15:0]  o_boot_beats_done,
  // Write completion idle and error summary to u_tile_cmd_fsm
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         o_mem_wr_idle,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         o_mem_wr_err,
  // Tile external 133b activation, QKN-gamma, and boot-weight stream in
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
  // Demuxed 133b activation stream to u_act_ram
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         m_axis_act_tvalid,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         m_axis_act_tready,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [127:0] m_axis_act_tdata,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [3:0]   m_axis_act_tuser,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         m_axis_act_tlast,
  // FA-2 133b attention output 1:2 demux (0 -> u_post_fuse, 1 -> u_fused_mlp PURE_A8 quant)
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         i_fa_quant_en,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         s_axis_fa_out_tvalid,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         s_axis_fa_out_tready,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic [127:0] s_axis_fa_out_tdata,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic [3:0]   s_axis_fa_out_tuser,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         s_axis_fa_out_tlast,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         m_axis_fa_pf_tvalid,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         m_axis_fa_pf_tready,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [127:0] m_axis_fa_pf_tdata,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [3:0]   m_axis_fa_pf_tuser,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         m_axis_fa_pf_tlast,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         m_axis_fa_fu_tvalid,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         m_axis_fa_fu_tready,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [127:0] m_axis_fa_fu_tdata,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [3:0]   m_axis_fa_fu_tuser,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         m_axis_fa_fu_tlast,
  // Client 0 (WBUF): 96b read request and 512b read return
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         i_wbuf_rd_req_valid,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         o_wbuf_rd_req_ready,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic [95:0]  i_wbuf_rd_req_pkt,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         o_wbuf_rd_ret_valid,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         i_wbuf_rd_ret_ready,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [511:0] o_wbuf_rd_ret_data,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         o_wbuf_rd_ret_last,
  // Client 1 (FA-2 KV / QKN-gamma): 96b read request, 512b return, and 128b KV write
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         i_fa2_rd_req_valid,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         o_fa2_rd_req_ready,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic [95:0]  i_fa2_rd_req_pkt,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         o_fa2_rd_ret_valid,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         i_fa2_rd_ret_ready,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [511:0] o_fa2_rd_ret_data,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         o_fa2_rd_ret_last,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         i_kv_wr_valid,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         o_kv_wr_ready,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic [39:0]  i_kv_wr_addr,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic [15:0]  i_kv_wr_len,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic [127:0] i_kv_wr_data,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         i_kv_wr_last,
  // Client 2 (ShortConv): 96b read request, 128b unpacked return, and 128b write
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         i_sc_rd_req_valid,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         o_sc_rd_req_ready,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic [95:0]  i_sc_rd_req_pkt,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         o_sc_rd_ret_valid,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         i_sc_rd_ret_ready,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [127:0] o_sc_rd_ret_data,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         o_sc_rd_ret_last,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         i_sc_wr_valid,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         o_sc_wr_ready,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic [39:0]  i_sc_wr_addr,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic [15:0]  i_sc_wr_len,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic [127:0] i_sc_wr_data,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         i_sc_wr_last,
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
  logic [3:0]   slice_rd_out_we;
  logic [3:0]   slice_rd_skid_sel;
  logic [3:0]   slice_rd_load_skid;
  logic         ret_is_qkn;
  logic [3:0]   slice_pack_we;
  logic [3:0]   slice_wr_out_we;
  logic [3:0]   slice_wr_skid_sel;
  logic [3:0]   slice_wr_load_skid;
  logic [127:0] pack_in_data;

  logic [127:0] mem_rd_ret_stripe [0:3];
  logic [127:0] slice_rd_ret_data [0:3];
  logic [127:0] slice_wr_out_data [0:3];

  assign mem_rd_ret_stripe[0] = i_mem_rd_ret_data[127:0];
  assign mem_rd_ret_stripe[1] = i_mem_rd_ret_data[255:128];
  assign mem_rd_ret_stripe[2] = i_mem_rd_ret_data[383:256];
  assign mem_rd_ret_stripe[3] = i_mem_rd_ret_data[511:384];

  airtllm_mem_mux_ctrl u_mem_mux_ctrl (
    .i_clk                (i_clk),
    .i_rst_n              (i_rst_n),
    .i_sw_soft_rst        (i_sw_soft_rst),
    .i_boot_cfg_valid     (i_boot_cfg_valid),
    .i_boot_cfg_word      (i_boot_cfg_word),
    .o_boot_done          (o_boot_done),
    .o_boot_err           (o_boot_err),
    .o_boot_beats_done    (o_boot_beats_done),
    .o_mem_wr_idle        (o_mem_wr_idle),
    .o_mem_wr_err         (o_mem_wr_err),
    .s_axis_act_tvalid    (s_axis_act_tvalid),
    .s_axis_act_tready    (s_axis_act_tready),
    .s_axis_act_tdata     (s_axis_act_tdata),
    .s_axis_act_tuser     (s_axis_act_tuser),
    .s_axis_act_tlast     (s_axis_act_tlast),
    .m_axis_act_tvalid    (m_axis_act_tvalid),
    .m_axis_act_tready    (m_axis_act_tready),
    .m_axis_act_tdata     (m_axis_act_tdata),
    .m_axis_act_tuser     (m_axis_act_tuser),
    .m_axis_act_tlast     (m_axis_act_tlast),
    .i_fa_quant_en        (i_fa_quant_en),
    .s_axis_fa_out_tvalid (s_axis_fa_out_tvalid),
    .s_axis_fa_out_tready (s_axis_fa_out_tready),
    .s_axis_fa_out_tdata  (s_axis_fa_out_tdata),
    .s_axis_fa_out_tuser  (s_axis_fa_out_tuser),
    .s_axis_fa_out_tlast  (s_axis_fa_out_tlast),
    .m_axis_fa_pf_tvalid  (m_axis_fa_pf_tvalid),
    .m_axis_fa_pf_tready  (m_axis_fa_pf_tready),
    .m_axis_fa_pf_tdata   (m_axis_fa_pf_tdata),
    .m_axis_fa_pf_tuser   (m_axis_fa_pf_tuser),
    .m_axis_fa_pf_tlast   (m_axis_fa_pf_tlast),
    .m_axis_fa_fu_tvalid  (m_axis_fa_fu_tvalid),
    .m_axis_fa_fu_tready  (m_axis_fa_fu_tready),
    .m_axis_fa_fu_tdata   (m_axis_fa_fu_tdata),
    .m_axis_fa_fu_tuser   (m_axis_fa_fu_tuser),
    .m_axis_fa_fu_tlast   (m_axis_fa_fu_tlast),
    .i_wbuf_rd_req_valid  (i_wbuf_rd_req_valid),
    .o_wbuf_rd_req_ready  (o_wbuf_rd_req_ready),
    .i_wbuf_rd_req_pkt    (i_wbuf_rd_req_pkt),
    .o_wbuf_rd_ret_valid  (o_wbuf_rd_ret_valid),
    .i_wbuf_rd_ret_ready  (i_wbuf_rd_ret_ready),
    .o_wbuf_rd_ret_last   (o_wbuf_rd_ret_last),
    .i_fa2_rd_req_valid   (i_fa2_rd_req_valid),
    .o_fa2_rd_req_ready   (o_fa2_rd_req_ready),
    .i_fa2_rd_req_pkt     (i_fa2_rd_req_pkt),
    .o_fa2_rd_ret_valid   (o_fa2_rd_ret_valid),
    .i_fa2_rd_ret_ready   (i_fa2_rd_ret_ready),
    .o_fa2_rd_ret_last    (o_fa2_rd_ret_last),
    .i_kv_wr_valid        (i_kv_wr_valid),
    .o_kv_wr_ready        (o_kv_wr_ready),
    .i_kv_wr_addr         (i_kv_wr_addr),
    .i_kv_wr_len          (i_kv_wr_len),
    .i_kv_wr_data         (i_kv_wr_data),
    .i_kv_wr_last         (i_kv_wr_last),
    .i_sc_rd_req_valid    (i_sc_rd_req_valid),
    .o_sc_rd_req_ready    (o_sc_rd_req_ready),
    .i_sc_rd_req_pkt      (i_sc_rd_req_pkt),
    .o_sc_rd_ret_valid    (o_sc_rd_ret_valid),
    .i_sc_rd_ret_ready    (i_sc_rd_ret_ready),
    .o_sc_rd_ret_data     (o_sc_rd_ret_data),
    .o_sc_rd_ret_last     (o_sc_rd_ret_last),
    .i_sc_wr_valid        (i_sc_wr_valid),
    .o_sc_wr_ready        (o_sc_wr_ready),
    .i_sc_wr_addr         (i_sc_wr_addr),
    .i_sc_wr_len          (i_sc_wr_len),
    .i_sc_wr_data         (i_sc_wr_data),
    .i_sc_wr_last         (i_sc_wr_last),
    .o_mem_rd_req_valid   (o_mem_rd_req_valid),
    .i_mem_rd_req_ready   (i_mem_rd_req_ready),
    .o_mem_rd_req_pkt     (o_mem_rd_req_pkt),
    .i_mem_rd_ret_valid   (i_mem_rd_ret_valid),
    .o_mem_rd_ret_ready   (o_mem_rd_ret_ready),
    .i_mem_rd_ret_last    (i_mem_rd_ret_last),
    .o_mem_wr_valid       (o_mem_wr_valid),
    .i_mem_wr_ready       (i_mem_wr_ready),
    .o_mem_wr_addr        (o_mem_wr_addr),
    .o_mem_wr_len         (o_mem_wr_len),
    .o_mem_wr_last        (o_mem_wr_last),
    .o_mem_wr_is_kv       (o_mem_wr_is_kv),
    .o_mem_wr_is_boot     (o_mem_wr_is_boot),
    .i_mem_wr_done_evt    (i_mem_wr_done_evt),
    .o_slice_rd_out_we    (slice_rd_out_we),
    .o_slice_rd_skid_sel  (slice_rd_skid_sel),
    .o_slice_rd_load_skid (slice_rd_load_skid),
    .o_ret_is_qkn         (ret_is_qkn),
    .o_slice_pack_we      (slice_pack_we),
    .o_slice_wr_out_we    (slice_wr_out_we),
    .o_slice_wr_skid_sel  (slice_wr_skid_sel),
    .o_slice_wr_load_skid (slice_wr_load_skid),
    .o_pack_in_data_q     (pack_in_data),
    .i_sc_slice_a         (slice_rd_ret_data[0]),
    .i_sc_slice_b         (slice_rd_ret_data[1]),
    .i_sc_slice_c         (slice_rd_ret_data[2]),
    .i_sc_slice_d         (slice_rd_ret_data[3])
  );

  generate
    for (genvar s = 0; s < 4; s = s + 1) begin : gen_slice
      airtllm_mem_mux_slice128 #(
        .SLICE_ID (s)
      ) u_slice128 (
        .i_clk              (i_clk),
        .i_mem_rd_ret_slice (mem_rd_ret_stripe[s]),
        .i_act_qkn_data     (s_axis_act_tdata),
        .i_ret_is_qkn       (ret_is_qkn),
        .i_rd_out_we        (slice_rd_out_we[s]),
        .i_rd_skid_sel      (slice_rd_skid_sel[s]),
        .i_rd_load_skid     (slice_rd_load_skid[s]),
        .o_rd_ret_slice_q   (slice_rd_ret_data[s]),
        .i_pack_in_data     (pack_in_data),
        .i_pack_hold_we     (slice_pack_we[s]),
        .i_wr_out_we        (slice_wr_out_we[s]),
        .i_wr_skid_sel      (slice_wr_skid_sel[s]),
        .i_wr_load_skid     (slice_wr_load_skid[s]),
        .o_mem_wr_slice_q   (slice_wr_out_data[s])
      );
    end
  endgenerate

  assign o_wbuf_rd_ret_data = {
    slice_rd_ret_data[3], slice_rd_ret_data[2], slice_rd_ret_data[1], slice_rd_ret_data[0]
  };
  assign o_fa2_rd_ret_data = {
    slice_rd_ret_data[3], slice_rd_ret_data[2], slice_rd_ret_data[1], slice_rd_ret_data[0]
  };
  assign o_mem_wr_data = {
    slice_wr_out_data[3], slice_wr_out_data[2], slice_wr_out_data[1], slice_wr_out_data[0]
  };
endmodule
