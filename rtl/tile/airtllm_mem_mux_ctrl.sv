// Orthogonal control plane for 4x128-bit spatially sliced airtllm_tile_mem_mux (0 business FSM).
// RTL_STRUCTURE: behavioral
// RTL_CHILD_INSTANCE_SITES: 0
module airtllm_mem_mux_ctrl (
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
  // Client 0 (WBUF): 96b read request and read return control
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
  output logic         o_wbuf_rd_ret_last,
  // Client 1 (FA-2 KV / QKN-gamma): 96b read request, return control, and 128b KV write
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
  // Native memory control interface to PL MIG (CH0/CH1) or PS HP (CH2)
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
  output logic         o_mem_wr_last,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         o_mem_wr_is_kv,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         o_mem_wr_is_boot,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic [1:0]   i_mem_wr_done_evt,
  // Per-slice replicated control outputs and 128b data links to 4x airtllm_mem_mux_slice128
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [3:0]   o_slice_rd_out_we,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [3:0]   o_slice_rd_skid_sel,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [3:0]   o_slice_rd_load_skid,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         o_ret_is_qkn,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [3:0]   o_slice_pack_we,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [3:0]   o_slice_wr_out_we,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [3:0]   o_slice_wr_skid_sel,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [3:0]   o_slice_wr_load_skid,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [127:0] o_pack_in_data_q,
  // 4x128b registered slice read outputs for ShortConv 4:1 registered unpack
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic [127:0] i_sc_slice_a,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic [127:0] i_sc_slice_b,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic [127:0] i_sc_slice_c,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic [127:0] i_sc_slice_d
);
  localparam int unsigned TAG_FIFO_DEPTH   = 16;
  localparam bit [4:0]    TAG_FIFO_MAX     = 5'd16;
  localparam bit [15:0]   BOOT_MAX_CHUNK   = 16'd16384;
  localparam bit [1:0]    SUB_BEAT_LAST    = 2'd3;
  localparam bit [1:0]    TAG_WBUF         = airtllm_pkg::MEM_TAG_WBUF;
  localparam bit [1:0]    TAG_KV           = airtllm_pkg::MEM_TAG_FA2_KV;
  localparam bit [1:0]    TAG_SC           = airtllm_pkg::MEM_TAG_SC;

  typedef enum logic [1:0] {
    WR_LOCK_NONE = 2'd0,
    WR_LOCK_BOOT = 2'd1,
    WR_LOCK_KV   = 2'd2,
    WR_LOCK_SC   = 2'd3
  } wr_lock_e;

  // Stage-2 local synchronous reset leaf for control registers only.
  (* CLOCK_BUFFER_TYPE = "NONE", equivalent_register_removal = "no", shreg_extract = "no",
     keep = "true" *)
  logic local_rst_n_q;

  logic rst_released_q;

  // 1:3 s_axis_act demux and registered 128b activation skid buffer to u_act_ram.
  logic         act_out_valid_q;
  logic         act_skid_valid_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [127:0] act_out_data_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [3:0]   act_out_user_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic         act_out_last_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [127:0] act_skid_data_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [3:0]   act_skid_user_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic         act_skid_last_q;

  // 3:1 read request arbiter, 16x2b distributed LUTRAM dest_tag FIFO, and 96b output skid.
  logic [1:0]  rd_rr_ptr_q;
  logic        rd_req_out_valid_q;
  logic        rd_req_skid_valid_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [95:0] rd_req_out_pkt_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [95:0] rd_req_skid_pkt_q;

  logic [3:0]  tag_wr_ptr_q;
  logic [3:0]  tag_rd_ptr_q;
  logic [4:0]  tag_fifo_cnt_q;
  (* ram_style = "distributed" *)
  logic [1:0]  dest_tag_fifo_q [0:TAG_FIFO_DEPTH-1];

  // Read-return control, ShortConv 4:1 registered unpack + 2-entry skid, and per-slice flags.
  logic         rd_ret_valid_q;
  logic         rd_ret_skid_valid_q;
  logic [1:0]   sc_unpack_cnt_q;
  logic         sc_ret_out_valid_q;
  logic         sc_ret_skid_valid_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic         rd_ret_last_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [1:0]   rd_ret_tag_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic         rd_ret_skid_last_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [1:0]   rd_ret_skid_tag_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [127:0] sc_ret_out_data_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic         sc_ret_out_last_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [127:0] sc_ret_skid_data_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic         sc_ret_skid_last_q;

  // Separate scalar per-slice validity & unpack-mux FFs (UG901: scalar prevents vector merge).
  (* equivalent_register_removal = "no", shreg_extract = "no" *)
  logic         rd_vld_s0_q;
  (* equivalent_register_removal = "no", shreg_extract = "no" *)
  logic         rd_vld_s1_q;
  (* equivalent_register_removal = "no", shreg_extract = "no" *)
  logic         rd_vld_s2_q;
  (* equivalent_register_removal = "no", shreg_extract = "no" *)
  logic         rd_vld_s3_q;
  (* equivalent_register_removal = "no", shreg_extract = "no" *)
  logic         rd_skid_s0_q;
  (* equivalent_register_removal = "no", shreg_extract = "no" *)
  logic         rd_skid_s1_q;
  (* equivalent_register_removal = "no", shreg_extract = "no" *)
  logic         rd_skid_s2_q;
  (* equivalent_register_removal = "no", shreg_extract = "no" *)
  logic         rd_skid_s3_q;
  (* equivalent_register_removal = "no", shreg_extract = "no" *)
  logic         wr_vld_s0_q;
  (* equivalent_register_removal = "no", shreg_extract = "no" *)
  logic         wr_vld_s1_q;
  (* equivalent_register_removal = "no", shreg_extract = "no" *)
  logic         wr_vld_s2_q;
  (* equivalent_register_removal = "no", shreg_extract = "no" *)
  logic         wr_vld_s3_q;
  (* equivalent_register_removal = "no", shreg_extract = "no" *)
  logic         wr_skid_s0_q;
  (* equivalent_register_removal = "no", shreg_extract = "no" *)
  logic         wr_skid_s1_q;
  (* equivalent_register_removal = "no", shreg_extract = "no" *)
  logic         wr_skid_s2_q;
  (* equivalent_register_removal = "no", shreg_extract = "no" *)
  logic         wr_skid_s3_q;
  (* equivalent_register_removal = "no", shreg_extract = "no" *)
  logic         sc_unp_lo_b0_q;
  (* equivalent_register_removal = "no", shreg_extract = "no" *)
  logic         sc_unp_lo_b1_q;
  (* equivalent_register_removal = "no", shreg_extract = "no" *)
  logic         sc_unp_hi_b0_q;
  (* equivalent_register_removal = "no", shreg_extract = "no" *)
  logic         sc_unp_hi_b1_q;

  // Unified burst-locked 3:1 write arbiter (Boot | KV_128b | SC_128b) + direct 4x128b packer.
  logic         boot_active_q;
  logic         boot_cfg_init_q;
  logic         boot_rem_zero_q;
  logic         boot_done_q;
  logic         boot_err_q;
  logic [15:0]  boot_beats_done_q;
  wr_lock_e     wr_lock_q;
  logic [1:0]   pack_sub_cnt_q;
  logic         pack_pad_q;
  logic         pack_s1_valid_q;
  logic [1:0]   pack_s1_sub_q;
  logic         pack_s1_emit_q;
  logic         pack_s1_boot_final_q;
  logic         wr_out_valid_q;
  logic         wr_skid_valid_q;
  logic         wr_expect_first_q;
  logic [4:0]   wr_inflight_cnt_q;
  logic         wr_err_q;
  logic         mem_wr_idle_q;

  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [31:0]  boot_next_beat_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [31:0]  boot_rem_total_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [39:0]  pack_cur_addr_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [15:0]  pack_cur_len_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [15:0]  pack_rem_beats_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic         pack_rem_one_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [127:0] pack_s1_data_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [39:0]  pack_s1_addr_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [15:0]  pack_s1_len_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic         pack_s1_last_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic         pack_s1_is_kv_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic         pack_s1_is_boot_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [39:0]  wr_out_addr_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [15:0]  wr_out_len_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic         wr_out_last_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic         wr_out_is_kv_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic         wr_out_is_boot_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic         wr_out_is_first_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [39:0]  wr_skid_addr_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [15:0]  wr_skid_len_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic         wr_skid_last_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic         wr_skid_is_kv_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic         wr_skid_is_boot_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic         wr_skid_is_first_q;

  // Combinational intermediates.
  logic         ctrl_ready_en;
  logic         act_is_boot;
  logic         act_is_qkn;
  logic         act_is_norm;
  logic         act_norm_ready;
  logic         act_qkn_ready;
  logic         act_boot_ready;
  logic         act_norm_fire;
  logic         act_qkn_fire;
  logic         act_boot_fire;
  logic         act_out_pop;

  logic         rd_req_stage_rdy;
  logic         tag_fifo_has_room;
  logic         rd_grant_wbuf;
  logic         rd_grant_kv;
  logic         rd_grant_sc;
  logic         rd_req_in_fire;
  logic         rd_req_out_pop;
  logic [1:0]   rd_grant_tag;
  logic [95:0]  rd_grant_pkt_raw;
  logic [95:0]  rd_grant_pkt;
  logic [1:0]   rd_rr_next;

  logic         tag_fifo_not_empty;
  logic [1:0]   tag_head_val;
  logic         ddr_ret_ready;
  logic         ddr_ret_fire;
  logic         ddr_ret_last_fire;
  logic         ret_in_valid;
  logic         ret_in_last;
  logic [1:0]   ret_in_tag;
  logic         wbuf_ret_fire;
  logic         fa2_ret_fire;
  logic         sc_ret_out_can_load;
  logic         sc_ret_out_pop;
  logic         sc_ret_in_last;
  logic         sc_ret_fire;
  logic         sc_unpack_shift;
  logic         rd_ret_consume;
  logic [127:0] sc_rd_ret_slice;

  logic [31:0]  boot_cfg_base_beat;
  logic [31:0]  boot_cfg_total_beats;
  logic         boot_rem_ge_max;
  logic [15:0]  boot_chunk_sel;
  logic [17:0]  boot_rem_hi_dec;
  logic [31:0]  boot_rem_next;
  logic         boot_rem_next_zero;
  logic [15:0]  sc_len_wide;
  logic         pack_s1_can_consume;
  logic         pack_s1_fire;
  logic         pack_can_accept;
  logic         kv_wr_ready_int;
  logic         sc_wr_ready_int;
  logic         kv_wr_fire;
  logic         sc_wr_fire;
  logic         pack_pad_step;
  logic         pack_step_fire;
  logic         pack_s0_emit;
  logic         pack_rem_is_one;
  logic         boot_chunk_next_req;
  logic         boot_load_chunk;
  logic         pack_s0_last;
  logic         pack_s0_is_kv;
  logic         pack_s0_boot_final;
  logic [1:0]   pack_src_sel;
  logic [127:0] pack_in_word;
  logic         wr_in_fire;
  logic         wr_out_pop;
  logic         wr_launch_first;
  logic         wr_bvalid_pulse;
  logic [4:0]   wr_inflight_next;
  logic         wr_idle_next;

  // Per-slice fanout-isolated control strobes (registered skid sel + 1 LUT4 CE/slice, <= 130 FO).
  logic         ret_in_qual;
  logic         wr_in_qual;
  logic [3:0]   slice_rd_out_we_rep;
  logic [3:0]   slice_rd_load_skid_rep;
  logic [3:0]   slice_pack_we_rep;
  logic [3:0]   slice_wr_out_we_rep;
  logic [3:0]   slice_wr_load_skid_rep;

  assign ctrl_ready_en = rst_released_q && (!i_sw_soft_rst);

  // Stage-2 local synchronous reset leaf.
  always_ff @(posedge i_clk) begin
    if (!i_rst_n) begin
      local_rst_n_q <= 1'b0;
    end else begin
      local_rst_n_q <= 1'b1;
    end
  end

  // 1:3 s_axis_act classification (boot weight vs QKN-gamma vs normal activation).
  assign act_is_boot     = boot_active_q || (s_axis_act_tuser == airtllm_pkg::TUSER_BOOT_WGT_DATA);
  assign act_is_qkn      = (!boot_active_q) && (s_axis_act_tuser == airtllm_pkg::TUSER_QKN_GAMMA);
  assign act_is_norm     = (!act_is_boot) && (!act_is_qkn);
  assign act_norm_ready      = ctrl_ready_en && (!act_skid_valid_q);
  assign act_qkn_ready       = ctrl_ready_en && (tag_fifo_cnt_q == 5'd0) && (!rd_ret_skid_valid_q);
  assign pack_s1_can_consume = (!pack_s1_emit_q) || (!wr_skid_valid_q);
  assign pack_s1_fire        = pack_s1_valid_q && pack_s1_can_consume;
  assign pack_can_accept     = ctrl_ready_en && ((!pack_s1_valid_q) || pack_s1_can_consume);
  assign act_boot_ready      = boot_active_q && (!boot_cfg_init_q) && (!pack_pad_q) &&
      pack_can_accept;

  always_comb begin
    if (act_is_boot) begin
      s_axis_act_tready = act_boot_ready;
    end else if (act_is_qkn) begin
      s_axis_act_tready = act_qkn_ready;
    end else begin
      s_axis_act_tready = act_norm_ready;
    end
  end

  assign act_norm_fire = s_axis_act_tvalid && s_axis_act_tready && act_is_norm;
  assign act_qkn_fire  = s_axis_act_tvalid && s_axis_act_tready && act_is_qkn;
  assign act_boot_fire = s_axis_act_tvalid && s_axis_act_tready && act_is_boot;
  assign act_out_pop   = act_out_valid_q && m_axis_act_tready;

  // 3:1 round-robin read request arbitration (wbuf | fa2 | sc) -> 96b skid + dest_tag FIFO.
  assign rd_req_stage_rdy  = ctrl_ready_en && (!rd_req_skid_valid_q);
  assign tag_fifo_has_room = (tag_fifo_cnt_q < TAG_FIFO_MAX);

  always_comb begin
    rd_grant_wbuf    = 1'b0;
    rd_grant_kv      = 1'b0;
    rd_grant_sc      = 1'b0;
    rd_grant_tag     = TAG_WBUF;
    rd_grant_pkt_raw = i_wbuf_rd_req_pkt;
    rd_rr_next       = rd_rr_ptr_q;

    if (rd_req_stage_rdy && tag_fifo_has_room) begin
      case (rd_rr_ptr_q)
        TAG_WBUF: begin
          if (i_wbuf_rd_req_valid) begin
            rd_grant_wbuf = 1'b1;
          end else if (i_fa2_rd_req_valid) begin
            rd_grant_kv = 1'b1;
          end else if (i_sc_rd_req_valid) begin
            rd_grant_sc = 1'b1;
          end
        end
        TAG_KV: begin
          if (i_fa2_rd_req_valid) begin
            rd_grant_kv = 1'b1;
          end else if (i_sc_rd_req_valid) begin
            rd_grant_sc = 1'b1;
          end else if (i_wbuf_rd_req_valid) begin
            rd_grant_wbuf = 1'b1;
          end
        end
        default: begin
          if (i_sc_rd_req_valid) begin
            rd_grant_sc = 1'b1;
          end else if (i_wbuf_rd_req_valid) begin
            rd_grant_wbuf = 1'b1;
          end else if (i_fa2_rd_req_valid) begin
            rd_grant_kv = 1'b1;
          end
        end
      endcase
    end

    if (rd_grant_wbuf) begin
      rd_grant_tag     = TAG_WBUF;
      rd_grant_pkt_raw = i_wbuf_rd_req_pkt;
      rd_rr_next       = TAG_KV;
    end else if (rd_grant_kv) begin
      rd_grant_tag     = TAG_KV;
      rd_grant_pkt_raw = i_fa2_rd_req_pkt;
      rd_rr_next       = TAG_SC;
    end else if (rd_grant_sc) begin
      rd_grant_tag     = TAG_SC;
      rd_grant_pkt_raw = i_sc_rd_req_pkt;
      rd_rr_next       = TAG_WBUF;
    end
  end

  assign rd_grant_pkt = {rd_grant_pkt_raw[95:58], rd_grant_tag, rd_grant_pkt_raw[55:0]};
  /* verilator lint_off UNUSEDSIGNAL */
  logic [1:0] rd_grant_tag_orig_unused;
  /* verilator lint_on UNUSEDSIGNAL */
  assign rd_grant_tag_orig_unused = rd_grant_pkt_raw[57:56];
  assign rd_req_in_fire      = rd_grant_wbuf || rd_grant_kv || rd_grant_sc;
  assign rd_req_out_pop      = rd_req_out_valid_q && i_mem_rd_req_ready;
  assign o_wbuf_rd_req_ready = rd_grant_wbuf;
  assign o_fa2_rd_req_ready  = rd_grant_kv;
  assign o_sc_rd_req_ready   = rd_grant_sc;

  // Read-return handshake and ShortConv 4:1 registered slice unpack.
  assign tag_fifo_not_empty  = (tag_fifo_cnt_q != 5'd0);
  assign tag_head_val        = dest_tag_fifo_q[tag_rd_ptr_q];
  assign ddr_ret_ready       = ctrl_ready_en && tag_fifo_not_empty && (!rd_ret_skid_valid_q);
  assign ddr_ret_fire        = i_mem_rd_ret_valid && ddr_ret_ready;
  assign ddr_ret_last_fire   = ddr_ret_fire && i_mem_rd_ret_last;

  assign ret_in_valid        = ddr_ret_fire || act_qkn_fire;
  assign ret_in_last         = act_qkn_fire ? s_axis_act_tlast : i_mem_rd_ret_last;
  assign ret_in_tag          = act_qkn_fire ? TAG_KV : tag_head_val;

  assign wbuf_ret_fire       = rd_ret_valid_q && (rd_ret_tag_q == TAG_WBUF) && i_wbuf_rd_ret_ready;
  assign fa2_ret_fire        = rd_ret_valid_q && (rd_ret_tag_q == TAG_KV) && i_fa2_rd_ret_ready;
  assign sc_ret_out_can_load = !sc_ret_skid_valid_q;
  assign sc_ret_out_pop      = sc_ret_out_valid_q && i_sc_rd_ret_ready;
  assign sc_ret_in_last      = rd_ret_last_q && (sc_unpack_cnt_q == SUB_BEAT_LAST);
  assign sc_ret_fire         = rd_ret_valid_q && (rd_ret_tag_q == TAG_SC) && sc_ret_out_can_load;
  assign sc_unpack_shift     = sc_ret_fire && (sc_unpack_cnt_q != SUB_BEAT_LAST);
  assign rd_ret_consume      = wbuf_ret_fire || fa2_ret_fire ||
      (sc_ret_fire && (sc_unpack_cnt_q == SUB_BEAT_LAST));

  always_comb begin
    case ({sc_unp_lo_b1_q, sc_unp_lo_b0_q})
      2'd0:    sc_rd_ret_slice[63:0] = i_sc_slice_a[63:0];
      2'd1:    sc_rd_ret_slice[63:0] = i_sc_slice_b[63:0];
      2'd2:    sc_rd_ret_slice[63:0] = i_sc_slice_c[63:0];
      default: sc_rd_ret_slice[63:0] = i_sc_slice_d[63:0];
    endcase
    case ({sc_unp_hi_b1_q, sc_unp_hi_b0_q})
      2'd0:    sc_rd_ret_slice[127:64] = i_sc_slice_a[127:64];
      2'd1:    sc_rd_ret_slice[127:64] = i_sc_slice_b[127:64];
      2'd2:    sc_rd_ret_slice[127:64] = i_sc_slice_c[127:64];
      default: sc_rd_ret_slice[127:64] = i_sc_slice_d[127:64];
    endcase
  end

  // Unified burst-locked 3:1 write arbiter (Boot | KV_128b | SC_128b) + direct 4x128b lane pack.
  assign boot_cfg_base_beat   = i_boot_cfg_word[31:0];
  assign boot_cfg_total_beats = i_boot_cfg_word[63:32];
  assign boot_rem_ge_max      = |boot_rem_total_q[31:14];
  assign boot_chunk_sel       = boot_rem_ge_max ? BOOT_MAX_CHUNK : {2'd0, boot_rem_total_q[13:0]};
  assign boot_rem_hi_dec      = boot_rem_total_q[31:14] - 18'd1;
  assign boot_rem_next        = boot_rem_ge_max ?
      {boot_rem_hi_dec, boot_rem_total_q[13:0]} : 32'd0;
  assign boot_rem_next_zero   = (!boot_rem_ge_max) ||
      ((boot_rem_hi_dec == 18'd0) && (boot_rem_total_q[13:0] == 14'd0));
  assign sc_len_wide          = {2'd0, i_sc_wr_len[15:2]} + {15'd0, |i_sc_wr_len[1:0]};

  always_comb begin
    kv_wr_ready_int = 1'b0;
    sc_wr_ready_int = 1'b0;
    if ((!boot_active_q) && (!pack_pad_q) && pack_can_accept) begin
      case (wr_lock_q)
        WR_LOCK_KV: begin
          kv_wr_ready_int = 1'b1;
        end
        WR_LOCK_SC: begin
          sc_wr_ready_int = 1'b1;
        end
        WR_LOCK_NONE: begin
          kv_wr_ready_int = 1'b1;
          sc_wr_ready_int = !i_kv_wr_valid;
        end
        default: begin
          kv_wr_ready_int = 1'b0;
          sc_wr_ready_int = 1'b0;
        end
      endcase
    end
  end

  assign o_kv_wr_ready  = kv_wr_ready_int;
  assign o_sc_wr_ready  = sc_wr_ready_int;
  assign kv_wr_fire     = i_kv_wr_valid && kv_wr_ready_int;
  assign sc_wr_fire     = i_sc_wr_valid && sc_wr_ready_int;
  assign pack_pad_step  = pack_pad_q && pack_can_accept;
  assign pack_step_fire = act_boot_fire || kv_wr_fire || sc_wr_fire || pack_pad_step;
  assign pack_s0_emit   = pack_step_fire && (pack_sub_cnt_q == SUB_BEAT_LAST);

  // Explicit 2-bit packer source encode (guaranteed 1 LUT5/bit = 128 LUTs, 0 MUXF7).
  always_comb begin
    if (pack_pad_q) begin
      pack_src_sel = 2'd3;
    end else if (act_boot_fire) begin
      pack_src_sel = 2'd0;
    end else if (kv_wr_fire) begin
      pack_src_sel = 2'd1;
    end else begin
      pack_src_sel = 2'd2;
    end

    case (pack_src_sel)
      2'd0:    pack_in_word = s_axis_act_tdata;
      2'd1:    pack_in_word = i_kv_wr_data;
      2'd2:    pack_in_word = i_sc_wr_data;
      default: pack_in_word = 128'd0;
    endcase
  end

  assign pack_rem_is_one     = pack_rem_one_q;
  assign boot_chunk_next_req = boot_active_q && (!boot_cfg_init_q) && (!pack_pad_q) &&
      pack_can_accept && s_axis_act_tvalid && act_is_boot &&
      (pack_sub_cnt_q == SUB_BEAT_LAST) && pack_rem_is_one && (!boot_rem_zero_q);
  assign boot_load_chunk     = boot_cfg_init_q;
  assign pack_s0_is_kv      = (!boot_active_q) && (wr_lock_q == WR_LOCK_KV);
  assign pack_s0_boot_final = boot_active_q && pack_rem_is_one && boot_rem_zero_q;

  always_comb begin
    if (pack_pad_q) begin
      pack_s0_last = 1'b1;
    end else if (boot_active_q) begin
      pack_s0_last = pack_rem_is_one;
    end else if (wr_lock_q == WR_LOCK_KV) begin
      pack_s0_last = i_kv_wr_last;
    end else begin
      pack_s0_last = i_sc_wr_last || pack_rem_is_one;
    end
  end

  assign wr_in_fire = pack_s1_fire && pack_s1_emit_q;
  assign wr_out_pop = wr_out_valid_q && i_mem_wr_ready;

  // Per-slice isolated CE LUT4s (registered rd/wr_skid_s*_q drives D-mux -> rd_ret_consume <= 26).
  assign ret_in_qual = ctrl_ready_en &&
      ((i_mem_rd_ret_valid && tag_fifo_not_empty) ||
       (s_axis_act_tvalid && act_is_qkn && (!tag_fifo_not_empty)));

  assign slice_rd_out_we_rep[0] = rd_skid_s0_q ? rd_ret_consume :
      (ret_in_qual && ((!rd_vld_s0_q) || rd_ret_consume));
  assign slice_rd_out_we_rep[1] = rd_skid_s1_q ? rd_ret_consume :
      (ret_in_qual && ((!rd_vld_s1_q) || rd_ret_consume));
  assign slice_rd_out_we_rep[2] = rd_skid_s2_q ? rd_ret_consume :
      (ret_in_qual && ((!rd_vld_s2_q) || rd_ret_consume));
  assign slice_rd_out_we_rep[3] = rd_skid_s3_q ? rd_ret_consume :
      (ret_in_qual && ((!rd_vld_s3_q) || rd_ret_consume));

  assign slice_rd_load_skid_rep[0] = ret_in_qual && (!rd_skid_s0_q) && rd_vld_s0_q &&
      (!rd_ret_consume);
  assign slice_rd_load_skid_rep[1] = ret_in_qual && (!rd_skid_s1_q) && rd_vld_s1_q &&
      (!rd_ret_consume);
  assign slice_rd_load_skid_rep[2] = ret_in_qual && (!rd_skid_s2_q) && rd_vld_s2_q &&
      (!rd_ret_consume);
  assign slice_rd_load_skid_rep[3] = ret_in_qual && (!rd_skid_s3_q) && rd_vld_s3_q &&
      (!rd_ret_consume);

  assign slice_pack_we_rep[0]      = pack_s1_fire && (!pack_s1_emit_q) && (pack_s1_sub_q == 2'd0);
  assign slice_pack_we_rep[1]      = pack_s1_fire && (!pack_s1_emit_q) && (pack_s1_sub_q == 2'd1);
  assign slice_pack_we_rep[2]      = pack_s1_fire && (!pack_s1_emit_q) && (pack_s1_sub_q == 2'd2);
  assign slice_pack_we_rep[3]      = pack_s1_fire && (!pack_s1_emit_q) && (pack_s1_sub_q == 2'd3);

  assign wr_in_qual = pack_s1_valid_q && pack_s1_emit_q;

  assign slice_wr_out_we_rep[0] = wr_skid_s0_q ? wr_out_pop :
      (wr_in_qual && ((!wr_vld_s0_q) || wr_out_pop));
  assign slice_wr_out_we_rep[1] = wr_skid_s1_q ? wr_out_pop :
      (wr_in_qual && ((!wr_vld_s1_q) || wr_out_pop));
  assign slice_wr_out_we_rep[2] = wr_skid_s2_q ? wr_out_pop :
      (wr_in_qual && ((!wr_vld_s2_q) || wr_out_pop));
  assign slice_wr_out_we_rep[3] = wr_skid_s3_q ? wr_out_pop :
      (wr_in_qual && ((!wr_vld_s3_q) || wr_out_pop));

  assign slice_wr_load_skid_rep[0] = wr_in_qual && (!wr_skid_s0_q) && wr_vld_s0_q && (!wr_out_pop);
  assign slice_wr_load_skid_rep[1] = wr_in_qual && (!wr_skid_s1_q) && wr_vld_s1_q && (!wr_out_pop);
  assign slice_wr_load_skid_rep[2] = wr_in_qual && (!wr_skid_s2_q) && wr_vld_s2_q && (!wr_out_pop);
  assign slice_wr_load_skid_rep[3] = wr_in_qual && (!wr_skid_s3_q) && wr_vld_s3_q && (!wr_out_pop);

  // Write BVALID barrier and idle tracking (requires zero partial sub-beat packing in progress).
  assign wr_launch_first = wr_out_pop && wr_out_is_first_q;
  assign wr_bvalid_pulse = i_mem_wr_done_evt[0];

  always_comb begin
    wr_inflight_next = wr_inflight_cnt_q;
    if (wr_launch_first && (!wr_bvalid_pulse)) begin
      wr_inflight_next = wr_inflight_cnt_q + 5'd1;
    end else if ((!wr_launch_first) && wr_bvalid_pulse && (wr_inflight_cnt_q != 5'd0)) begin
      wr_inflight_next = wr_inflight_cnt_q - 5'd1;
    end
  end

  assign wr_idle_next = (wr_inflight_next == 5'd0) && (!wr_out_valid_q) && (!wr_skid_valid_q) &&
      (!pack_s1_valid_q) && (!pack_pad_q) && (pack_sub_cnt_q == 2'd0) &&
      (wr_lock_q == WR_LOCK_NONE) && (!boot_active_q) && (!i_boot_cfg_valid) &&
      (!act_boot_fire) && (!sc_wr_fire) && (!kv_wr_fire) && (!i_kv_wr_valid) && (!i_sc_wr_valid);

  // Control registers (Stage-2 local reset + synchronous software soft reset).
  always_ff @(posedge i_clk) begin
    if (!local_rst_n_q) begin
      rst_released_q      <= 1'b0;
      act_out_valid_q     <= 1'b0;
      act_skid_valid_q    <= 1'b0;
      rd_rr_ptr_q         <= TAG_WBUF;
      rd_req_out_valid_q  <= 1'b0;
      rd_req_skid_valid_q <= 1'b0;
      tag_wr_ptr_q        <= 4'd0;
      tag_rd_ptr_q        <= 4'd0;
      tag_fifo_cnt_q      <= 5'd0;
      rd_ret_valid_q      <= 1'b0;
      rd_ret_skid_valid_q <= 1'b0;
      rd_vld_s0_q         <= 1'b0;
      rd_vld_s1_q         <= 1'b0;
      rd_vld_s2_q         <= 1'b0;
      rd_vld_s3_q         <= 1'b0;
      rd_skid_s0_q        <= 1'b0;
      rd_skid_s1_q        <= 1'b0;
      rd_skid_s2_q        <= 1'b0;
      rd_skid_s3_q        <= 1'b0;
      sc_unpack_cnt_q     <= 2'd0;
      sc_unp_lo_b0_q      <= 1'b0;
      sc_unp_lo_b1_q      <= 1'b0;
      sc_unp_hi_b0_q      <= 1'b0;
      sc_unp_hi_b1_q      <= 1'b0;
      sc_ret_out_valid_q  <= 1'b0;
      sc_ret_skid_valid_q <= 1'b0;
      boot_active_q       <= 1'b0;
      boot_cfg_init_q     <= 1'b0;
      boot_rem_zero_q     <= 1'b0;
      boot_done_q         <= 1'b0;
      boot_err_q          <= 1'b0;
      boot_beats_done_q   <= 16'd0;
      wr_lock_q           <= WR_LOCK_NONE;
      pack_sub_cnt_q       <= 2'd0;
      pack_pad_q           <= 1'b0;
      pack_s1_valid_q      <= 1'b0;
      pack_s1_sub_q        <= 2'd0;
      pack_s1_emit_q       <= 1'b0;
      pack_s1_boot_final_q <= 1'b0;
      wr_out_valid_q       <= 1'b0;
      wr_skid_valid_q      <= 1'b0;
      wr_vld_s0_q          <= 1'b0;
      wr_vld_s1_q          <= 1'b0;
      wr_vld_s2_q          <= 1'b0;
      wr_vld_s3_q          <= 1'b0;
      wr_skid_s0_q         <= 1'b0;
      wr_skid_s1_q         <= 1'b0;
      wr_skid_s2_q         <= 1'b0;
      wr_skid_s3_q         <= 1'b0;
      wr_expect_first_q   <= 1'b1;
      wr_inflight_cnt_q   <= 5'd0;
      wr_err_q            <= 1'b0;
      mem_wr_idle_q       <= 1'b1;
    end else if (i_sw_soft_rst) begin
      rst_released_q      <= 1'b0;
      act_out_valid_q     <= 1'b0;
      act_skid_valid_q    <= 1'b0;
      rd_rr_ptr_q         <= TAG_WBUF;
      rd_req_out_valid_q  <= 1'b0;
      rd_req_skid_valid_q <= 1'b0;
      tag_wr_ptr_q        <= 4'd0;
      tag_rd_ptr_q        <= 4'd0;
      tag_fifo_cnt_q      <= 5'd0;
      rd_ret_valid_q      <= 1'b0;
      rd_ret_skid_valid_q <= 1'b0;
      rd_vld_s0_q         <= 1'b0;
      rd_vld_s1_q         <= 1'b0;
      rd_vld_s2_q         <= 1'b0;
      rd_vld_s3_q         <= 1'b0;
      rd_skid_s0_q        <= 1'b0;
      rd_skid_s1_q        <= 1'b0;
      rd_skid_s2_q        <= 1'b0;
      rd_skid_s3_q        <= 1'b0;
      sc_unpack_cnt_q     <= 2'd0;
      sc_unp_lo_b0_q      <= 1'b0;
      sc_unp_lo_b1_q      <= 1'b0;
      sc_unp_hi_b0_q      <= 1'b0;
      sc_unp_hi_b1_q      <= 1'b0;
      sc_ret_out_valid_q  <= 1'b0;
      sc_ret_skid_valid_q <= 1'b0;
      boot_active_q       <= 1'b0;
      boot_cfg_init_q     <= 1'b0;
      boot_rem_zero_q     <= 1'b0;
      boot_done_q         <= 1'b0;
      boot_err_q          <= 1'b0;
      boot_beats_done_q   <= 16'd0;
      wr_lock_q           <= WR_LOCK_NONE;
      pack_sub_cnt_q       <= 2'd0;
      pack_pad_q           <= 1'b0;
      pack_s1_valid_q      <= 1'b0;
      pack_s1_sub_q        <= 2'd0;
      pack_s1_emit_q       <= 1'b0;
      pack_s1_boot_final_q <= 1'b0;
      wr_out_valid_q       <= 1'b0;
      wr_skid_valid_q      <= 1'b0;
      wr_vld_s0_q          <= 1'b0;
      wr_vld_s1_q          <= 1'b0;
      wr_vld_s2_q          <= 1'b0;
      wr_vld_s3_q          <= 1'b0;
      wr_skid_s0_q         <= 1'b0;
      wr_skid_s1_q         <= 1'b0;
      wr_skid_s2_q         <= 1'b0;
      wr_skid_s3_q         <= 1'b0;
      wr_expect_first_q   <= 1'b1;
      wr_inflight_cnt_q   <= 5'd0;
      wr_err_q            <= 1'b0;
      mem_wr_idle_q       <= 1'b1;
    end else begin
      rst_released_q <= 1'b1;
      boot_done_q    <= 1'b0;

      // Activation skid control.
      if (act_norm_fire) begin
        if ((!act_out_valid_q) || act_out_pop) begin
          act_out_valid_q <= 1'b1;
        end else begin
          act_skid_valid_q <= 1'b1;
        end
      end else if (act_out_pop) begin
        if (act_skid_valid_q) begin
          act_out_valid_q  <= 1'b1;
          act_skid_valid_q <= 1'b0;
        end else begin
          act_out_valid_q <= 1'b0;
        end
      end

      // Read request arbiter + 96b skid + dest_tag FIFO pointers.
      rd_rr_ptr_q <= rd_rr_next;
      if (rd_req_in_fire) begin
        if ((!rd_req_out_valid_q) || rd_req_out_pop) begin
          rd_req_out_valid_q <= 1'b1;
        end else begin
          rd_req_skid_valid_q <= 1'b1;
        end
        tag_wr_ptr_q <= tag_wr_ptr_q + 4'd1;
      end else if (rd_req_out_pop) begin
        if (rd_req_skid_valid_q) begin
          rd_req_out_valid_q  <= 1'b1;
          rd_req_skid_valid_q <= 1'b0;
        end else begin
          rd_req_out_valid_q <= 1'b0;
        end
      end

      if (ddr_ret_last_fire) begin
        tag_rd_ptr_q <= tag_rd_ptr_q + 4'd1;
      end
      if (rd_req_in_fire && (!ddr_ret_last_fire)) begin
        tag_fifo_cnt_q <= tag_fifo_cnt_q + 5'd1;
      end else if ((!rd_req_in_fire) && ddr_ret_last_fire) begin
        tag_fifo_cnt_q <= tag_fifo_cnt_q - 5'd1;
      end

      // Read return skid + ShortConv 4:1x128b registered unpack stage.
      if (sc_unpack_shift) begin
        sc_unpack_cnt_q <= sc_unpack_cnt_q + 2'd1;
        sc_unp_lo_b0_q  <= ~sc_unpack_cnt_q[0];
        sc_unp_lo_b1_q  <= sc_unpack_cnt_q[1] ^ sc_unpack_cnt_q[0];
        sc_unp_hi_b0_q  <= ~sc_unpack_cnt_q[0];
        sc_unp_hi_b1_q  <= sc_unpack_cnt_q[1] ^ sc_unpack_cnt_q[0];
      end else if (rd_ret_consume) begin
        sc_unpack_cnt_q <= 2'd0;
        sc_unp_lo_b0_q  <= 1'b0;
        sc_unp_lo_b1_q  <= 1'b0;
        sc_unp_hi_b0_q  <= 1'b0;
        sc_unp_hi_b1_q  <= 1'b0;
      end

      if (sc_ret_fire) begin
        if ((!sc_ret_out_valid_q) || sc_ret_out_pop) begin
          sc_ret_out_valid_q <= 1'b1;
        end else begin
          sc_ret_skid_valid_q <= 1'b1;
        end
      end else if (sc_ret_out_pop) begin
        if (sc_ret_skid_valid_q) begin
          sc_ret_out_valid_q  <= 1'b1;
          sc_ret_skid_valid_q <= 1'b0;
        end else begin
          sc_ret_out_valid_q <= 1'b0;
        end
      end

      if (ret_in_valid) begin
        if ((!rd_ret_valid_q) || rd_ret_consume) begin
          rd_ret_valid_q <= 1'b1;
          rd_vld_s0_q    <= 1'b1;
          rd_vld_s1_q    <= 1'b1;
          rd_vld_s2_q    <= 1'b1;
          rd_vld_s3_q    <= 1'b1;
        end else begin
          rd_ret_skid_valid_q <= 1'b1;
          rd_skid_s0_q        <= 1'b1;
          rd_skid_s1_q        <= 1'b1;
          rd_skid_s2_q        <= 1'b1;
          rd_skid_s3_q        <= 1'b1;
        end
      end else if (rd_ret_consume) begin
        if (rd_ret_skid_valid_q) begin
          rd_ret_valid_q      <= 1'b1;
          rd_ret_skid_valid_q <= 1'b0;
          rd_vld_s0_q         <= 1'b1;
          rd_vld_s1_q         <= 1'b1;
          rd_vld_s2_q         <= 1'b1;
          rd_vld_s3_q         <= 1'b1;
          rd_skid_s0_q        <= 1'b0;
          rd_skid_s1_q        <= 1'b0;
          rd_skid_s2_q        <= 1'b0;
          rd_skid_s3_q        <= 1'b0;
        end else begin
          rd_ret_valid_q <= 1'b0;
          rd_vld_s0_q    <= 1'b0;
          rd_vld_s1_q    <= 1'b0;
          rd_vld_s2_q    <= 1'b0;
          rd_vld_s3_q    <= 1'b0;
        end
      end

      // Boot config load and 2-stage direct 4x128b write packer control.
      if (i_boot_cfg_valid) begin
        boot_err_q           <= 1'b0;
        boot_beats_done_q    <= 16'd0;
        pack_sub_cnt_q       <= 2'd0;
        pack_pad_q           <= 1'b0;
        pack_s1_valid_q      <= 1'b0;
        pack_s1_sub_q        <= 2'd0;
        pack_s1_emit_q       <= 1'b0;
        pack_s1_boot_final_q <= 1'b0;
        wr_lock_q            <= WR_LOCK_NONE;
        if (boot_cfg_total_beats == 32'd0) begin
          boot_active_q   <= 1'b0;
          boot_cfg_init_q <= 1'b0;
          boot_rem_zero_q <= 1'b1;
          boot_done_q     <= 1'b1;
        end else begin
          boot_active_q   <= 1'b1;
          boot_cfg_init_q <= 1'b1;
          boot_rem_zero_q <= 1'b0;
        end
      end else begin
        if (boot_load_chunk) begin
          boot_cfg_init_q <= 1'b0;
          boot_rem_zero_q <= boot_rem_next_zero;
        end else if (boot_chunk_next_req) begin
          boot_cfg_init_q <= 1'b1;
        end

        if (pack_step_fire) begin
          pack_s1_valid_q      <= 1'b1;
          pack_s1_sub_q        <= pack_sub_cnt_q;
          pack_s1_emit_q       <= pack_s0_emit;
          pack_s1_boot_final_q <= pack_s0_emit && pack_s0_boot_final;
        end else if (pack_s1_fire) begin
          pack_s1_valid_q      <= 1'b0;
          pack_s1_emit_q       <= 1'b0;
          pack_s1_boot_final_q <= 1'b0;
        end

        if (pack_s0_emit) begin
          pack_sub_cnt_q <= 2'd0;
          pack_pad_q     <= 1'b0;
          if (pack_s0_boot_final) begin
            boot_active_q <= 1'b0;
          end
          if (pack_s0_last) begin
            wr_lock_q <= WR_LOCK_NONE;
          end
        end else if (pack_step_fire) begin
          pack_sub_cnt_q <= pack_sub_cnt_q + 2'd1;
          if (act_boot_fire) begin
            wr_lock_q <= WR_LOCK_BOOT;
            if (s_axis_act_tlast && pack_rem_is_one && boot_rem_zero_q) begin
              pack_pad_q <= 1'b1;
            end
          end else if (kv_wr_fire) begin
            wr_lock_q <= WR_LOCK_KV;
          end else if (sc_wr_fire) begin
            wr_lock_q <= WR_LOCK_SC;
            if (i_sc_wr_last) begin
              pack_pad_q <= 1'b1;
            end
          end
        end
      end

      // Write output skid validity + replicated per-slice validity flags.
      if (wr_in_fire) begin
        wr_expect_first_q <= pack_s1_last_q;
        if (pack_s1_is_boot_q) begin
          boot_beats_done_q <= boot_beats_done_q + 16'd1;
        end
        if (pack_s1_boot_final_q) begin
          boot_done_q <= 1'b1;
        end
        if ((!wr_out_valid_q) || wr_out_pop) begin
          wr_out_valid_q <= 1'b1;
          wr_vld_s0_q    <= 1'b1;
          wr_vld_s1_q    <= 1'b1;
          wr_vld_s2_q    <= 1'b1;
          wr_vld_s3_q    <= 1'b1;
        end else begin
          wr_skid_valid_q <= 1'b1;
          wr_skid_s0_q    <= 1'b1;
          wr_skid_s1_q    <= 1'b1;
          wr_skid_s2_q    <= 1'b1;
          wr_skid_s3_q    <= 1'b1;
        end
      end else if (wr_out_pop) begin
        if (wr_skid_valid_q) begin
          wr_out_valid_q  <= 1'b1;
          wr_skid_valid_q <= 1'b0;
          wr_vld_s0_q     <= 1'b1;
          wr_vld_s1_q     <= 1'b1;
          wr_vld_s2_q     <= 1'b1;
          wr_vld_s3_q     <= 1'b1;
          wr_skid_s0_q    <= 1'b0;
          wr_skid_s1_q    <= 1'b0;
          wr_skid_s2_q    <= 1'b0;
          wr_skid_s3_q    <= 1'b0;
        end else begin
          wr_out_valid_q <= 1'b0;
          wr_vld_s0_q    <= 1'b0;
          wr_vld_s1_q    <= 1'b0;
          wr_vld_s2_q    <= 1'b0;
          wr_vld_s3_q    <= 1'b0;
        end
      end

      wr_inflight_cnt_q <= wr_inflight_next;
      if (i_mem_wr_done_evt[1]) begin
        wr_err_q   <= 1'b1;
        boot_err_q <= boot_err_q || boot_active_q || (pack_s1_valid_q && pack_s1_is_boot_q) ||
            wr_out_is_boot_q || wr_skid_is_boot_q;
      end
      mem_wr_idle_q <= wr_idle_next;
    end
  end

  // Isolated single-write 16x2b distributed LUTRAM for dest_tag FIFO (2 LUTRAMs, 0 MUXF8).
  // rtl-quality: allow sequential-block-without-reset -- 16x2b distributed LUTRAM dest_tag FIFO
  always_ff @(posedge i_clk) begin
    if (rd_req_in_fire) begin
      dest_tag_fifo_q[tag_wr_ptr_q] <= rd_grant_tag;
    end
  end

  // Reset-free datapath metadata, ShortConv 128b unpack, and write address/len regs.
  // rtl-quality: allow sequential-block-without-reset -- reset-free sideband & narrow datapath regs
  always_ff @(posedge i_clk) begin
    // Activation skid payloads.
    if (act_norm_fire) begin
      if ((!act_out_valid_q) || act_out_pop) begin
        act_out_data_q <= s_axis_act_tdata;
        act_out_user_q <= s_axis_act_tuser;
        act_out_last_q <= s_axis_act_tlast;
      end else begin
        act_skid_data_q <= s_axis_act_tdata;
        act_skid_user_q <= s_axis_act_tuser;
        act_skid_last_q <= s_axis_act_tlast;
      end
    end else if (act_out_pop && act_skid_valid_q) begin
      act_out_data_q <= act_skid_data_q;
      act_out_user_q <= act_skid_user_q;
      act_out_last_q <= act_skid_last_q;
    end

    // Read request skid payloads.
    if (rd_req_in_fire) begin
      if ((!rd_req_out_valid_q) || rd_req_out_pop) begin
        rd_req_out_pkt_q <= rd_grant_pkt;
      end else begin
        rd_req_skid_pkt_q <= rd_grant_pkt;
      end
    end else if (rd_req_out_pop && rd_req_skid_valid_q) begin
      rd_req_out_pkt_q <= rd_req_skid_pkt_q;
    end

    // Read return tag/last metadata skid.
    if (ret_in_valid) begin
      if ((!rd_ret_valid_q) || rd_ret_consume) begin
        rd_ret_last_q <= ret_in_last;
        rd_ret_tag_q  <= ret_in_tag;
      end else begin
        rd_ret_skid_last_q <= ret_in_last;
        rd_ret_skid_tag_q  <= ret_in_tag;
      end
    end else if (rd_ret_consume && rd_ret_skid_valid_q) begin
      rd_ret_last_q <= rd_ret_skid_last_q;
      rd_ret_tag_q  <= rd_ret_skid_tag_q;
    end

    // ShortConv 4:1 registered 128b unpack output + 2-entry skid (severs i_sc_rd_ret_ready).
    if (sc_ret_fire) begin
      if ((!sc_ret_out_valid_q) || sc_ret_out_pop) begin
        sc_ret_out_data_q <= sc_rd_ret_slice;
        sc_ret_out_last_q <= sc_ret_in_last;
      end else begin
        sc_ret_skid_data_q <= sc_rd_ret_slice;
        sc_ret_skid_last_q <= sc_ret_in_last;
      end
    end else if (sc_ret_out_pop && sc_ret_skid_valid_q) begin
      sc_ret_out_data_q <= sc_ret_skid_data_q;
      sc_ret_out_last_q <= sc_ret_skid_last_q;
    end

    // Boot, FA-2 KV, and ShortConv burst address/length tracking (unified single chunk math).
    if (i_boot_cfg_valid) begin
      boot_next_beat_q <= boot_cfg_base_beat;
      boot_rem_total_q <= boot_cfg_total_beats;
    end else begin
      if (boot_load_chunk) begin
        pack_cur_addr_q  <= {2'd0, boot_next_beat_q, 6'd0};
        pack_cur_len_q   <= boot_chunk_sel;
        pack_rem_beats_q <= boot_chunk_sel;
        pack_rem_one_q   <= (boot_chunk_sel == 16'd1);
        boot_next_beat_q <= boot_next_beat_q + {16'd0, boot_chunk_sel};
        boot_rem_total_q <= boot_rem_next;
      end else if (kv_wr_fire && (wr_lock_q == WR_LOCK_NONE)) begin
        pack_cur_addr_q  <= i_kv_wr_addr;
        pack_cur_len_q   <= i_kv_wr_len;
        pack_rem_beats_q <= i_kv_wr_len;
        pack_rem_one_q   <= (i_kv_wr_len == 16'd1);
      end else if (sc_wr_fire && (wr_lock_q == WR_LOCK_NONE)) begin
        pack_cur_addr_q  <= i_sc_wr_addr;
        pack_cur_len_q   <= sc_len_wide;
        pack_rem_beats_q <= sc_len_wide;
        pack_rem_one_q   <= (sc_len_wide == 16'd1);
      end else if (pack_s0_emit && (pack_rem_beats_q != 16'd0)) begin
        pack_rem_beats_q <= pack_rem_beats_q - 16'd1;
        pack_rem_one_q   <= (pack_rem_beats_q == 16'd2);
      end

      if (pack_step_fire) begin
        pack_s1_data_q <= pack_in_word;
      end

      if (pack_s0_emit) begin
        pack_s1_addr_q    <= pack_cur_addr_q;
        pack_s1_len_q     <= pack_cur_len_q;
        pack_s1_last_q    <= pack_s0_last;
        pack_s1_is_kv_q   <= pack_s0_is_kv;
        pack_s1_is_boot_q <= boot_active_q;
      end
    end

    // Write output metadata skid payloads.
    if (wr_in_fire) begin
      if ((!wr_out_valid_q) || wr_out_pop) begin
        wr_out_addr_q     <= pack_s1_addr_q;
        wr_out_len_q      <= pack_s1_len_q;
        wr_out_last_q     <= pack_s1_last_q;
        wr_out_is_kv_q    <= pack_s1_is_kv_q;
        wr_out_is_boot_q  <= pack_s1_is_boot_q;
        wr_out_is_first_q <= wr_expect_first_q;
      end else begin
        wr_skid_addr_q     <= pack_s1_addr_q;
        wr_skid_len_q      <= pack_s1_len_q;
        wr_skid_last_q     <= pack_s1_last_q;
        wr_skid_is_kv_q    <= pack_s1_is_kv_q;
        wr_skid_is_boot_q  <= pack_s1_is_boot_q;
        wr_skid_is_first_q <= wr_expect_first_q;
      end
    end else if (wr_out_pop && wr_skid_valid_q) begin
      wr_out_addr_q     <= wr_skid_addr_q;
      wr_out_len_q      <= wr_skid_len_q;
      wr_out_last_q     <= wr_skid_last_q;
      wr_out_is_kv_q    <= wr_skid_is_kv_q;
      wr_out_is_boot_q  <= wr_skid_is_boot_q;
      wr_out_is_first_q <= wr_skid_is_first_q;
    end
  end

  // Registered outputs to u_tile_cmd_fsm, u_act_ram, Tile clients, and native memory interface.
  assign o_boot_done        = boot_done_q;
  assign o_boot_err         = boot_err_q;
  assign o_boot_beats_done  = boot_beats_done_q;
  assign o_mem_wr_idle      = mem_wr_idle_q;
  assign o_mem_wr_err       = wr_err_q;

  assign m_axis_act_tvalid  = act_out_valid_q;
  assign m_axis_act_tdata   = act_out_data_q;
  assign m_axis_act_tuser   = act_out_user_q;
  assign m_axis_act_tlast   = act_out_last_q;

  // Static-mode 1:2 FA-2 attention output demux (zero extra latency onto u_post_fuse).
  assign m_axis_fa_pf_tvalid  = (!i_fa_quant_en) && s_axis_fa_out_tvalid;
  assign m_axis_fa_pf_tdata   = s_axis_fa_out_tdata;
  assign m_axis_fa_pf_tuser   = s_axis_fa_out_tuser;
  assign m_axis_fa_pf_tlast   = s_axis_fa_out_tlast;
  assign m_axis_fa_fu_tvalid  = i_fa_quant_en && s_axis_fa_out_tvalid;
  assign m_axis_fa_fu_tdata   = s_axis_fa_out_tdata;
  assign m_axis_fa_fu_tuser   = s_axis_fa_out_tuser;
  assign m_axis_fa_fu_tlast   = s_axis_fa_out_tlast;
  assign s_axis_fa_out_tready = i_fa_quant_en ? m_axis_fa_fu_tready : m_axis_fa_pf_tready;

  assign o_wbuf_rd_ret_valid = rd_ret_valid_q && (rd_ret_tag_q == TAG_WBUF);
  assign o_wbuf_rd_ret_last  = rd_ret_last_q;
  assign o_fa2_rd_ret_valid  = rd_ret_valid_q && (rd_ret_tag_q == TAG_KV);
  assign o_fa2_rd_ret_last   = rd_ret_last_q;
  assign o_sc_rd_ret_valid   = sc_ret_out_valid_q;
  assign o_sc_rd_ret_data    = sc_ret_out_data_q;
  assign o_sc_rd_ret_last    = sc_ret_out_last_q;

  assign o_mem_rd_req_valid  = rd_req_out_valid_q;
  assign o_mem_rd_req_pkt    = rd_req_out_pkt_q;
  assign o_mem_rd_ret_ready  = ddr_ret_ready;

  assign o_mem_wr_valid      = wr_out_valid_q;
  assign o_mem_wr_addr       = wr_out_addr_q;
  assign o_mem_wr_len        = wr_out_len_q;
  assign o_mem_wr_last       = wr_out_last_q;
  assign o_mem_wr_is_kv      = wr_out_is_kv_q;
  assign o_mem_wr_is_boot    = wr_out_is_boot_q;

  // Per-slice preserved datapath strobes and 128b write packer feed.
  assign o_slice_rd_out_we    = slice_rd_out_we_rep;
  assign o_slice_rd_skid_sel  = {rd_skid_s3_q, rd_skid_s2_q, rd_skid_s1_q, rd_skid_s0_q};
  assign o_slice_rd_load_skid = slice_rd_load_skid_rep;
  assign o_ret_is_qkn         = act_qkn_fire;
  assign o_slice_pack_we      = slice_pack_we_rep;
  assign o_slice_wr_out_we    = slice_wr_out_we_rep;
  assign o_slice_wr_skid_sel  = {wr_skid_s3_q, wr_skid_s2_q, wr_skid_s1_q, wr_skid_s0_q};
  assign o_slice_wr_load_skid = slice_wr_load_skid_rep;
  assign o_pack_in_data_q     = pack_s1_data_q;
endmodule
