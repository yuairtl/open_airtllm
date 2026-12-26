// Zero-BRAM 16-OS PL DDR4 MIG AXI4 master frontend with 4 KiB split and bank-interleave swap.
// RTL_STRUCTURE: behavioral
// RTL_CHILD_INSTANCE_SITES: 0
module airtllm_pl_mig_ch (
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic         i_clk,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic         i_rst_n,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         i_sw_soft_rst,
  // Tile native read request (96b) and 512b read return
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         i_rd_req_valid,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         o_rd_req_ready,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic [95:0]  i_rd_req_pkt,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         o_rd_ret_valid,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         i_rd_ret_ready,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [511:0] o_rd_ret_data,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         o_rd_ret_last,
  // Tile native write stream (512b) and BVALID barrier event
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         i_wr_valid,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         o_wr_ready,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic [39:0]  i_wr_addr,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic [15:0]  i_wr_len,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic [511:0] i_wr_data,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         i_wr_last,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         i_wr_is_boot,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [1:0]   o_wr_done_evt,
  // Full 512b AXI4 master to PL DDR4 MIG
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [3:0]   m_axi_mig_awid,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [33:0]  m_axi_mig_awaddr,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [7:0]   m_axi_mig_awlen,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [2:0]   m_axi_mig_awsize,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [1:0]   m_axi_mig_awburst,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         m_axi_mig_awlock,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [3:0]   m_axi_mig_awcache,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [2:0]   m_axi_mig_awprot,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [3:0]   m_axi_mig_awqos,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         m_axi_mig_awvalid,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         m_axi_mig_awready,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [511:0] m_axi_mig_wdata,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [63:0]  m_axi_mig_wstrb,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         m_axi_mig_wlast,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         m_axi_mig_wvalid,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         m_axi_mig_wready,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic [3:0]   m_axi_mig_bid,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic [1:0]   m_axi_mig_bresp,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         m_axi_mig_bvalid,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         m_axi_mig_bready,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [3:0]   m_axi_mig_arid,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [33:0]  m_axi_mig_araddr,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [7:0]   m_axi_mig_arlen,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [2:0]   m_axi_mig_arsize,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [1:0]   m_axi_mig_arburst,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         m_axi_mig_arlock,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [3:0]   m_axi_mig_arcache,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [2:0]   m_axi_mig_arprot,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [3:0]   m_axi_mig_arqos,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         m_axi_mig_arvalid,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         m_axi_mig_arready,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic [3:0]   m_axi_mig_rid,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic [511:0] m_axi_mig_rdata,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic [1:0]   m_axi_mig_rresp,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         m_axi_mig_rlast,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         m_axi_mig_rvalid,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         m_axi_mig_rready
);
  localparam int unsigned MIG_ADDR_W         = airtllm_pkg::AXI_MIG_ADDR_W;
  localparam int unsigned MIG_DATA_W         = airtllm_pkg::AXI_MIG_DATA_W;
  localparam int unsigned MIG_STRB_W         = airtllm_pkg::AXI_MIG_STRB_W;
  localparam int unsigned PAGE_TAG_W         = MIG_ADDR_W - 12;
  localparam int unsigned WR_CAM_ENTRIES     = 4;
  localparam int unsigned RD_OS_DEPTH        = 16;
  localparam bit [6:0]    BEATS_PER_4K       = 7'd64;
  localparam bit [6:0]    MAX_BURST_INF      = 7'd64;
  localparam bit [6:0]    MAX_BURST_BOOT     = 7'd16;
  localparam bit [4:0]    MAX_RD_OS          = 5'd16;
  localparam bit [2:0]    AXI_SIZE_64B       = 3'b110;
  localparam bit [1:0]    AXI_BURST_INCR     = 2'b01;
  localparam bit [3:0]    AXI_CACHE_MOD      = 4'b0011;
  localparam bit [1:0]    AXI_RESP_OKAY      = 2'b00;

  typedef enum logic [2:0] {
    S_AR_IDLE     = 3'b001,
    S_AR_WAIT_HAZ = 3'b010,
    S_AR_ISSUE    = 3'b100
  } ar_fsm_e;

  typedef enum logic [2:0] {
    S_WR_IDLE     = 3'b001,
    S_WR_WAIT_HAZ = 3'b010,
    S_WR_STREAM   = 3'b100
  } wr_fsm_e;

  typedef enum logic [1:0] {
    S_ERR_OK = 2'b01,
    S_ERR    = 2'b10
  } err_fsm_e;

  // Control FSM states (use dedicated FDRE R/S pins on reset / soft-reset).
  (* fsm_encoding = "one_hot" *)
  ar_fsm_e  ar_state_q;
  (* fsm_encoding = "one_hot" *)
  wr_fsm_e  wr_state_q;
  (* fsm_encoding = "one_hot" *)
  err_fsm_e err_state_q;

  // Unpacked native read request fields.
  airtllm_pkg::airtllm_mem_req_t rd_req_s;
  assign rd_req_s = airtllm_pkg::airtllm_mem_req_t'(i_rd_req_pkt);

  // Control registers (reset on i_rst_n, synchronous business clear on i_sw_soft_rst).
  logic                 rst_released_q;
  logic                 ar_out_valid_q;
  logic                 aw_out_valid_q;
  logic                 w_out_valid_q;
  logic                 w_skid_valid_q;
  logic                 rd_out_valid_q;
  logic                 rd_skid_valid_q;
  logic [WR_CAM_ENTRIES-1:0] wr_cam_valid_q;
  logic [2:0]           wr_os_cnt_q;
  logic                 wr_wait_bdrain_q;
  logic                 wr_done_pulse_q;
  logic                 wr_err_flag_q;
  logic [RD_OS_DEPTH-1:0] rd_os_valid_q;
  logic [3:0]           rd_os_wr_ptr_q;
  logic [3:0]           rd_os_rd_ptr_q;
  logic [4:0]           rd_os_cnt_q;

  // Reset-free datapath and valid-gated sideband metadata registers.
  logic [MIG_ADDR_W-1:0] ar_cur_addr_q;
  logic [15:0]           ar_rem_beats_q;
  logic [6:0]            ar_dist_to_4k_q;
  logic                  ar_need_fence_q;
  logic [MIG_ADDR_W-1:0] ar_out_addr_q;
  logic [7:0]            ar_out_len_q;

  logic [MIG_ADDR_W-1:0] wr_cur_addr_q;
  logic [15:0]           wr_rem_beats_q;
  logic [6:0]            wr_dist_to_4k_q;
  logic [6:0]            wr_burst_rem_q;
  logic                  wr_is_boot_q;
  logic [3:0]            aw_out_id_q;
  logic [MIG_ADDR_W-1:0] aw_out_addr_q;
  logic [7:0]            aw_out_len_q;

  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [MIG_DATA_W-1:0] w_out_data_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [MIG_DATA_W-1:0] w_skid_data_q;
  logic                  w_out_last_q;
  logic                  w_skid_last_q;

  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [MIG_DATA_W-1:0] rd_out_data_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [MIG_DATA_W-1:0] rd_skid_data_q;
  logic                  rd_out_last_q;
  logic                  rd_skid_last_q;

  logic [PAGE_TAG_W-1:0] wr_cam_tag_q [0:WR_CAM_ENTRIES-1];
  logic [PAGE_TAG_W-1:0] rd_os_tag_q  [0:RD_OS_DEPTH-1];
  logic [RD_OS_DEPTH-1:0] rd_os_last_q;

  // Combinational intermediates for 4 KiB burst split and hazard detection.
  logic                  ar_req_fire;
  logic                  ar_axi_fire;
  logic                  aw_axi_fire;
  logic                  w_in_fire;
  logic                  w_axi_fire;
  logic                  w_out_ce;
  logic                  w_skid_ce;
  logic                  b_axi_fire;
  logic                  r_axi_fire;
  logic                  r_last_fire;
  logic                  rd_out_fire;
  logic                  rd_out_ce;
  logic                  rd_skid_ce;
  logic                  rd_ring_has_room;

  logic [PAGE_TAG_W-1:0] ar_page_tag;
  logic [PAGE_TAG_W-1:0] wr_page_tag;
  logic                  ar_raw_hit;
  logic                  wr_waw_hit;
  logic                  wr_war_hit;
  logic                  wr_cam_has_free;
  logic [1:0]            wr_cam_alloc_idx;
  logic                  same_page_conflict;

  logic                  ar_rem_gt_dist;
  logic [6:0]            ar_burst_beats;
  logic [7:0]            ar_len_val;
  logic [MIG_ADDR_W-1:0] ar_next_addr;
  logic [15:0]           ar_next_rem;
  logic [6:0]            ar_next_dist;
  logic                  ar_fence_blocked;
  logic                  ar_launch_cand;
  logic                  ar_launch;

  logic [6:0]            wr_max_burst;
  logic                  wr_dist_lt_max;
  logic [6:0]            wr_limit_a;
  logic                  wr_rem_lt_lim;
  logic [6:0]            wr_burst_beats;
  logic [7:0]            wr_len_val;
  logic [MIG_ADDR_W-1:0] wr_next_addr;
  logic [15:0]           wr_next_rem;
  logic [6:0]            wr_next_dist;
  logic                  wr_launch_cand;
  logic                  wr_launch;
  logic                  wr_stream_done;
  logic                  wr_xfer_start;
  logic                  w_beat_is_last;

  logic [2:0]            wr_os_cnt_next;
  logic                  b_resp_err;
  logic                  r_resp_err;
  logic                  r_req_beat_last;
  logic                  unused_signals;

  // Static AXI4 channel attributes.
  assign m_axi_mig_awid     = aw_out_id_q;
  assign m_axi_mig_awaddr   = aw_out_addr_q;
  assign m_axi_mig_awlen    = aw_out_len_q;
  assign m_axi_mig_awsize   = AXI_SIZE_64B;
  assign m_axi_mig_awburst  = AXI_BURST_INCR;
  assign m_axi_mig_awlock   = 1'b0;
  assign m_axi_mig_awcache  = AXI_CACHE_MOD;
  assign m_axi_mig_awprot   = 3'b000;
  assign m_axi_mig_awqos    = 4'b0000;
  assign m_axi_mig_awvalid  = aw_out_valid_q;

  assign m_axi_mig_wdata    = w_out_data_q;
  assign m_axi_mig_wstrb    = {MIG_STRB_W{1'b1}};
  assign m_axi_mig_wlast    = w_out_last_q;
  assign m_axi_mig_wvalid   = w_out_valid_q;
  assign m_axi_mig_bready   = 1'b1;

  assign m_axi_mig_arid     = 4'd0;
  assign m_axi_mig_araddr   = ar_out_addr_q;
  assign m_axi_mig_arlen    = ar_out_len_q;
  assign m_axi_mig_arsize   = AXI_SIZE_64B;
  assign m_axi_mig_arburst  = AXI_BURST_INCR;
  assign m_axi_mig_arlock   = 1'b0;
  assign m_axi_mig_arcache  = AXI_CACHE_MOD;
  assign m_axi_mig_arprot   = 3'b000;
  assign m_axi_mig_arqos    = 4'b0000;
  assign m_axi_mig_arvalid  = ar_out_valid_q;

  // 2-entry FWFT register ring drives rready purely from skid occupancy.
  assign rd_ring_has_room   = (~rd_skid_valid_q) && rst_released_q && (!i_sw_soft_rst);
  assign m_axi_mig_rready   = rd_ring_has_room;

  // Tile-facing registered outputs (ready gated off until reset and soft-reset release).
  assign o_rd_req_ready     = rst_released_q && (!i_sw_soft_rst) &&
      (ar_state_q == S_AR_IDLE) && (err_state_q == S_ERR_OK);
  assign o_rd_ret_valid     = rd_out_valid_q;
  assign o_rd_ret_data      = rd_out_data_q;
  assign o_rd_ret_last      = rd_out_last_q;
  assign o_wr_ready         = rst_released_q && (!i_sw_soft_rst) &&
      (wr_state_q == S_WR_STREAM) && (wr_burst_rem_q != 7'd0) && (~w_skid_valid_q);
  assign o_wr_done_evt      = {wr_err_flag_q, wr_done_pulse_q};

  // Handshake event qualifiers.
  assign ar_req_fire        = i_rd_req_valid && o_rd_req_ready;
  assign ar_axi_fire        = ar_out_valid_q && m_axi_mig_arready;
  assign aw_axi_fire        = aw_out_valid_q && m_axi_mig_awready;
  assign w_in_fire          = i_wr_valid && o_wr_ready;
  assign w_axi_fire         = w_out_valid_q && m_axi_mig_wready;
  assign w_out_ce           = (w_in_fire && ((!w_out_valid_q) || m_axi_mig_wready)) ||
      ((!w_in_fire) && w_out_valid_q && m_axi_mig_wready && w_skid_valid_q);
  assign w_skid_ce          = w_in_fire && w_out_valid_q && (!m_axi_mig_wready);
  assign b_axi_fire         = m_axi_mig_bvalid;
  assign r_axi_fire         = m_axi_mig_rvalid && rd_ring_has_room;
  assign r_last_fire        = r_axi_fire && m_axi_mig_rlast;
  assign rd_out_fire        = rd_out_valid_q && i_rd_ret_ready;
  assign rd_out_ce          = (r_axi_fire && ((!rd_out_valid_q) || i_rd_ret_ready)) ||
      ((!r_axi_fire) && rd_out_valid_q && i_rd_ret_ready && rd_skid_valid_q);
  assign rd_skid_ce         = r_axi_fire && rd_out_valid_q && (!i_rd_ret_ready);
  assign b_resp_err         = b_axi_fire && (m_axi_mig_bresp != AXI_RESP_OKAY);
  assign r_resp_err         = r_axi_fire && (m_axi_mig_rresp != AXI_RESP_OKAY);
  assign w_beat_is_last     = (wr_burst_rem_q == 7'd1);
  assign r_req_beat_last    = m_axi_mig_rlast && rd_os_last_q[rd_os_rd_ptr_q];

  // Page tags and 4-entry RAW/WAW + 16-entry WAR CAM comparisons.
  assign ar_page_tag        = ar_cur_addr_q[MIG_ADDR_W-1:12];
  assign wr_page_tag        = wr_cur_addr_q[MIG_ADDR_W-1:12];
  assign same_page_conflict = (ar_page_tag == wr_page_tag);
  assign wr_cam_has_free    = ~(&wr_cam_valid_q);

  always_comb begin
    ar_raw_hit       = 1'b0;
    wr_waw_hit       = 1'b0;
    wr_cam_alloc_idx = 2'd0;
    for (int i = 0; i < WR_CAM_ENTRIES; i++) begin
      if (wr_cam_valid_q[i] && (wr_cam_tag_q[i] == ar_page_tag)) begin
        ar_raw_hit = 1'b1;
      end
      if (wr_cam_valid_q[i] && (wr_cam_tag_q[i] == wr_page_tag)) begin
        wr_waw_hit = 1'b1;
      end
    end
    if (!wr_cam_valid_q[0]) begin
      wr_cam_alloc_idx = 2'd0;
    end else if (!wr_cam_valid_q[1]) begin
      wr_cam_alloc_idx = 2'd1;
    end else if (!wr_cam_valid_q[2]) begin
      wr_cam_alloc_idx = 2'd2;
    end else begin
      wr_cam_alloc_idx = 2'd3;
    end
  end

  always_comb begin
    wr_war_hit = 1'b0;
    for (int i = 0; i < RD_OS_DEPTH; i++) begin
      if (rd_os_valid_q[i] && (rd_os_tag_q[i] == wr_page_tag)) begin
        wr_war_hit = 1'b1;
      end
    end
  end

  // Decomposed 4 KiB read burst calculation (applied before bank swap).
  assign ar_rem_gt_dist     = (ar_rem_beats_q > {9'd0, ar_dist_to_4k_q});
  assign ar_burst_beats     = ar_rem_gt_dist ? ar_dist_to_4k_q : ar_rem_beats_q[6:0];
  assign ar_len_val         = {1'b0, ar_burst_beats} - 8'd1;
  assign ar_next_addr       = ar_cur_addr_q + {21'd0, ar_burst_beats, 6'd0};
  assign ar_next_rem        = ar_rem_beats_q - {9'd0, ar_burst_beats};
  assign ar_next_dist       = BEATS_PER_4K - {1'b0, ar_next_addr[11:6]};
  assign ar_fence_blocked   = ar_need_fence_q &&
      ((wr_os_cnt_q != 3'd0) || (wr_state_q != S_WR_IDLE));

  // Decomposed 4 KiB write burst calculation (Scheme-A boot caps AWLEN <= 15).
  assign wr_max_burst       = wr_is_boot_q ? MAX_BURST_BOOT : MAX_BURST_INF;
  assign wr_dist_lt_max     = (wr_dist_to_4k_q < wr_max_burst);
  assign wr_limit_a         = wr_dist_lt_max ? wr_dist_to_4k_q : wr_max_burst;
  assign wr_rem_lt_lim      = (wr_rem_beats_q < {9'd0, wr_limit_a});
  assign wr_burst_beats     = wr_rem_lt_lim ? wr_rem_beats_q[6:0] : wr_limit_a;
  assign wr_len_val         = {1'b0, wr_burst_beats} - 8'd1;
  assign wr_next_addr       = wr_cur_addr_q + {21'd0, wr_burst_beats, 6'd0};
  assign wr_next_rem        = wr_rem_beats_q - {9'd0, wr_burst_beats};
  assign wr_next_dist       = BEATS_PER_4K - {1'b0, wr_next_addr[11:6]};

  // Simultaneous same-page arbitration prioritizes pending write without pulling wr_war_hit CAM
  // into ar_launch (cuts 16-entry CAM-to-CAM loop: 9 LL -> 4 LL, zero deadlock, 0% BW loss).
  assign wr_launch_cand     = (wr_state_q == S_WR_WAIT_HAZ) && (err_state_q == S_ERR_OK) &&
      wr_cam_has_free && (!wr_waw_hit) && (!wr_war_hit) &&
      (!aw_out_valid_q) && (!w_out_valid_q) && (!w_skid_valid_q);
  assign ar_launch_cand     = (ar_state_q == S_AR_WAIT_HAZ) && (err_state_q == S_ERR_OK) &&
      (!ar_raw_hit) && (!ar_fence_blocked) && (rd_os_cnt_q < MAX_RD_OS) && (!ar_out_valid_q);
  assign wr_launch          = wr_launch_cand;
  assign ar_launch          = ar_launch_cand &&
      (!((wr_state_q == S_WR_WAIT_HAZ) && same_page_conflict));
  assign wr_stream_done     = (wr_state_q == S_WR_STREAM) && (wr_burst_rem_q == 7'd0) &&
      (!aw_out_valid_q) && (!w_out_valid_q) && (!w_skid_valid_q);
  assign wr_xfer_start      = rst_released_q && (!i_sw_soft_rst) &&
      (wr_state_q == S_WR_IDLE) && (err_state_q == S_ERR_OK) &&
      (!wr_wait_bdrain_q) && i_wr_valid && (i_wr_len != 16'd0);

  // Next outstanding write counter accounting for concurrent launch and BVALID retirement.
  always_comb begin
    wr_os_cnt_next = wr_os_cnt_q;
    if (wr_launch && (!b_axi_fire)) begin
      wr_os_cnt_next = wr_os_cnt_q + 3'd1;
    end else if ((!wr_launch) && b_axi_fire) begin
      wr_os_cnt_next = wr_os_cnt_q - 3'd1;
    end
  end

  // Control state sequential block (domain reset + synchronous software soft reset).
  always_ff @(posedge i_clk) begin
    if (!i_rst_n) begin
      rst_released_q   <= 1'b0;
      ar_state_q       <= S_AR_IDLE;
      wr_state_q       <= S_WR_IDLE;
      err_state_q      <= S_ERR_OK;
      ar_out_valid_q   <= 1'b0;
      aw_out_valid_q   <= 1'b0;
      w_out_valid_q   <= 1'b0;
      w_skid_valid_q  <= 1'b0;
      rd_out_valid_q  <= 1'b0;
      rd_skid_valid_q <= 1'b0;
      wr_cam_valid_q   <= '0;
      wr_os_cnt_q      <= '0;
      wr_wait_bdrain_q <= 1'b0;
      wr_done_pulse_q  <= 1'b0;
      wr_err_flag_q    <= 1'b0;
      rd_os_valid_q    <= '0;
      rd_os_wr_ptr_q   <= '0;
      rd_os_rd_ptr_q   <= '0;
      rd_os_cnt_q      <= '0;
    end else if (i_sw_soft_rst) begin
      rst_released_q   <= 1'b0;
      ar_state_q       <= S_AR_IDLE;
      wr_state_q       <= S_WR_IDLE;
      err_state_q      <= S_ERR_OK;
      ar_out_valid_q   <= 1'b0;
      aw_out_valid_q   <= 1'b0;
      w_out_valid_q   <= 1'b0;
      w_skid_valid_q  <= 1'b0;
      rd_out_valid_q  <= 1'b0;
      rd_skid_valid_q <= 1'b0;
      wr_cam_valid_q   <= '0;
      wr_os_cnt_q      <= '0;
      wr_wait_bdrain_q <= 1'b0;
      wr_done_pulse_q  <= 1'b0;
      wr_err_flag_q    <= 1'b0;
      rd_os_valid_q    <= '0;
      rd_os_wr_ptr_q   <= '0;
      rd_os_rd_ptr_q   <= '0;
      rd_os_cnt_q      <= '0;
    end else begin
      rst_released_q  <= 1'b1;
      wr_done_pulse_q <= 1'b0;
      wr_os_cnt_q     <= wr_os_cnt_next;

      // Sticky AXI response error latch.
      if (b_resp_err || r_resp_err) begin
        err_state_q <= S_ERR;
      end
      if (b_resp_err) begin
        wr_err_flag_q <= 1'b1;
      end

      // AR micro-FSM.
      case (ar_state_q)
        S_AR_IDLE: begin
          if (ar_req_fire && (rd_req_s.num_beats != 16'd0)) begin
            ar_state_q <= S_AR_WAIT_HAZ;
          end
        end
        S_AR_WAIT_HAZ: begin
          if (ar_launch) begin
            ar_out_valid_q <= 1'b1;
            ar_state_q     <= S_AR_ISSUE;
          end
        end
        S_AR_ISSUE: begin
          if (ar_axi_fire) begin
            ar_out_valid_q <= 1'b0;
            if (ar_rem_beats_q == 16'd0) begin
              ar_state_q <= S_AR_IDLE;
            end else begin
              ar_state_q <= S_AR_WAIT_HAZ;
            end
          end
        end
        default: begin
          ar_state_q <= S_AR_IDLE;
        end
      endcase

      // 16-OS read tracking table update.
      if (ar_launch) begin
        rd_os_valid_q[rd_os_wr_ptr_q] <= 1'b1;
        rd_os_wr_ptr_q                <= rd_os_wr_ptr_q + 4'd1;
      end
      if (r_last_fire) begin
        rd_os_valid_q[rd_os_rd_ptr_q] <= 1'b0;
        rd_os_rd_ptr_q                <= rd_os_rd_ptr_q + 4'd1;
      end
      if (ar_launch && (!r_last_fire)) begin
        rd_os_cnt_q <= rd_os_cnt_q + 5'd1;
      end else if ((!ar_launch) && r_last_fire) begin
        rd_os_cnt_q <= rd_os_cnt_q - 5'd1;
      end

      // AW/W micro-FSM.
      if (aw_axi_fire) begin
        aw_out_valid_q <= 1'b0;
      end
      case (wr_state_q)
        S_WR_IDLE: begin
          if (wr_xfer_start) begin
            wr_state_q <= S_WR_WAIT_HAZ;
          end
        end
        S_WR_WAIT_HAZ: begin
          if (wr_launch) begin
            aw_out_valid_q <= 1'b1;
            wr_state_q     <= S_WR_STREAM;
          end
        end
        S_WR_STREAM: begin
          if (wr_stream_done) begin
            if (wr_rem_beats_q == 16'd0) begin
              wr_state_q <= S_WR_IDLE;
              if (wr_os_cnt_next == 3'd0) begin
                wr_done_pulse_q  <= 1'b1;
                wr_wait_bdrain_q <= 1'b0;
              end else begin
                wr_wait_bdrain_q <= 1'b1;
              end
            end else begin
              wr_state_q <= S_WR_WAIT_HAZ;
            end
          end
        end
        default: begin
          wr_state_q <= S_WR_IDLE;
        end
      endcase

      // Write CAM allocation and BVALID retirement.
      if (wr_launch) begin
        wr_cam_valid_q[wr_cam_alloc_idx] <= 1'b1;
      end
      if (b_axi_fire) begin
        wr_cam_valid_q[m_axi_mig_bid[1:0]] <= 1'b0;
      end
      if (wr_wait_bdrain_q && (wr_os_cnt_next == 3'd0)) begin
        wr_wait_bdrain_q <= 1'b0;
        wr_done_pulse_q  <= 1'b1;
      end

      // W-channel 2-entry registered skid control.
      if (w_in_fire) begin
        if ((!w_out_valid_q) || w_axi_fire) begin
          w_out_valid_q <= 1'b1;
        end else begin
          w_skid_valid_q <= 1'b1;
        end
      end else if (w_axi_fire) begin
        if (w_skid_valid_q) begin
          w_out_valid_q  <= 1'b1;
          w_skid_valid_q <= 1'b0;
        end else begin
          w_out_valid_q <= 1'b0;
        end
      end

      // R-channel 2-entry FWFT register ring control.
      if (r_axi_fire) begin
        if ((!rd_out_valid_q) || rd_out_fire) begin
          rd_out_valid_q <= 1'b1;
        end else begin
          rd_skid_valid_q <= 1'b1;
        end
      end else if (rd_out_fire) begin
        if (rd_skid_valid_q) begin
          rd_out_valid_q  <= 1'b1;
          rd_skid_valid_q <= 1'b0;
        end else begin
          rd_out_valid_q <= 1'b0;
        end
      end
    end
  end

  // Reset-free datapath and valid-gated sideband metadata registers.
  // rtl-quality: allow sequential-block-without-reset -- datapath and valid-gated metadata FFs
  always_ff @(posedge i_clk) begin
    // AR metadata and pre-registered 4 KiB distance.
    if (ar_req_fire) begin
      ar_cur_addr_q   <= rd_req_s.base_addr[MIG_ADDR_W-1:0];
      ar_rem_beats_q  <= rd_req_s.num_beats;
      ar_dist_to_4k_q <= BEATS_PER_4K - {1'b0, rd_req_s.base_addr[11:6]};
      ar_need_fence_q <= rd_req_s.need_fence;
    end else if (ar_launch) begin
      ar_out_addr_q                 <= airtllm_pkg::pl_mig_bank_swap(ar_cur_addr_q);
      ar_out_len_q                  <= ar_len_val;
      ar_cur_addr_q                 <= ar_next_addr;
      ar_rem_beats_q                <= ar_next_rem;
      ar_dist_to_4k_q               <= ar_next_dist;
      rd_os_tag_q[rd_os_wr_ptr_q]   <= ar_page_tag;
      rd_os_last_q[rd_os_wr_ptr_q]  <= (ar_next_rem == 16'd0);
    end

    // AW metadata, pre-registered 4 KiB distance, and CAM tag storage.
    if (wr_xfer_start) begin
      wr_cur_addr_q   <= i_wr_addr[MIG_ADDR_W-1:0];
      wr_rem_beats_q  <= i_wr_len;
      wr_dist_to_4k_q <= BEATS_PER_4K - {1'b0, i_wr_addr[11:6]};
      wr_is_boot_q    <= i_wr_is_boot;
    end else if (wr_launch) begin
      aw_out_id_q                      <= {2'b00, wr_cam_alloc_idx};
      aw_out_addr_q                    <= airtllm_pkg::pl_mig_bank_swap(wr_cur_addr_q);
      aw_out_len_q                     <= wr_len_val;
      wr_cam_tag_q[wr_cam_alloc_idx]   <= wr_page_tag;
      wr_burst_rem_q                   <= wr_burst_beats;
      wr_cur_addr_q                    <= wr_next_addr;
      wr_rem_beats_q                   <= wr_next_rem;
      wr_dist_to_4k_q                  <= wr_next_dist;
    end else if (w_in_fire) begin
      wr_burst_rem_q <= wr_burst_rem_q - 7'd1;
    end

    // W-channel 2-entry scalar last registers.
    if (w_in_fire) begin
      if ((!w_out_valid_q) || w_axi_fire) begin
        w_out_last_q <= w_beat_is_last;
      end else begin
        w_skid_last_q <= w_beat_is_last;
      end
    end else if (w_axi_fire && w_skid_valid_q) begin
      w_out_last_q <= w_skid_last_q;
    end

    // R-channel 2-entry scalar last registers.
    if (r_axi_fire) begin
      if ((!rd_out_valid_q) || rd_out_fire) begin
        rd_out_last_q <= r_req_beat_last;
      end else begin
        rd_skid_last_q <= r_req_beat_last;
      end
    end else if (rd_out_fire && rd_skid_valid_q) begin
      rd_out_last_q <= rd_skid_last_q;
    end

    // W/R 512b 2-entry skid datapaths (single shared CE per bank, pure LUT3 D-mux).
    if (w_out_ce) begin
      w_out_data_q <= w_skid_valid_q ? w_skid_data_q : i_wr_data;
    end
    if (w_skid_ce) begin
      w_skid_data_q <= i_wr_data;
    end

    if (rd_out_ce) begin
      rd_out_data_q <= rd_skid_valid_q ? rd_skid_data_q : m_axi_mig_rdata;
    end
    if (rd_skid_ce) begin
      rd_skid_data_q <= m_axi_mig_rdata;
    end
  end

  // Tie unused upper address and sideband protocol bits cleanly.
  /* verilator lint_off UNUSEDSIGNAL */
  assign unused_signals = &{
    1'b0,
    i_wr_addr[39:MIG_ADDR_W],
    i_wr_last,
    m_axi_mig_bid[3:2],
    m_axi_mig_rid,
    rd_req_s.base_addr[39:MIG_ADDR_W],
    rd_req_s.dest_tag,
    rd_req_s.ps_mode,
    rd_req_s.hub_aux_dest,
    rd_req_s.is_scheme_a_boot,
    rd_req_s.req_id,
    rd_req_s.reserved_req
  };
  /* verilator lint_on UNUSEDSIGNAL */
endmodule
