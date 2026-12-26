// 2.0-BRAM36 PS HP0 write engine for CH2 Mode-A 4-subpage KV writes and BL31-guarded OCM writes.
// RTL_STRUCTURE: behavioral
// RTL_CHILD_INSTANCE_SITES: 0
module airtllm_ps_wr_eng (
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic         i_clk,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic         i_rst_n,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         i_sw_soft_rst,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic [39:0]  i_ch2_base,
  // CH2 512b write stream and write-completion barrier
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         i_ch2_wr_valid,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         o_ch2_wr_ready,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic [39:0]  i_ch2_wr_addr,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic [15:0]  i_ch2_wr_len,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic [511:0] i_ch2_wr_data,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         i_ch2_wr_last,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         i_ch2_wr_is_kv,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [1:0]   o_ch2_wr_done_evt,
  // VecHub 128b OCM write stream (beat 0 header + payload) and write-completion barrier
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         s_axis_hub_wr_tvalid,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         s_axis_hub_wr_tready,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic [127:0] s_axis_hub_wr_tdata,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         s_axis_hub_wr_tlast,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [1:0]   o_hub_wr_done_evt,
  // Head-of-line write fence status to airtllm_ps_rd_lanes
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         o_wr_fence_active,
  // HP0 write-only AXI4 master channels (merged via airtllm_hp0_rw_join)
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [5:0]   m_axi_hp0_wr_awid,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [39:0]  m_axi_hp0_wr_awaddr,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [7:0]   m_axi_hp0_wr_awlen,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [2:0]   m_axi_hp0_wr_awsize,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [1:0]   m_axi_hp0_wr_awburst,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         m_axi_hp0_wr_awlock,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [3:0]   m_axi_hp0_wr_awcache,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [2:0]   m_axi_hp0_wr_awprot,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [3:0]   m_axi_hp0_wr_awqos,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         m_axi_hp0_wr_awvalid,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         m_axi_hp0_wr_awready,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [127:0] m_axi_hp0_wr_wdata,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [15:0]  m_axi_hp0_wr_wstrb,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         m_axi_hp0_wr_wlast,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         m_axi_hp0_wr_wvalid,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         m_axi_hp0_wr_wready,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic [5:0]   m_axi_hp0_wr_bid,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic [1:0]   m_axi_hp0_wr_bresp,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         m_axi_hp0_wr_bvalid,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         m_axi_hp0_wr_bready
);
  localparam int unsigned WR_BRAM_DEPTH   = 512;
  localparam int unsigned HP_ADDR_W       = airtllm_pkg::AXI_HP_ADDR_W;
  localparam int unsigned HP_DATA_W       = airtllm_pkg::AXI_HP_DATA_W;
  localparam int unsigned HP_STRB_W       = airtllm_pkg::AXI_HP_STRB_W;
  localparam bit [8:0]    SUBPAGE_BEATS   = 9'd256;
  localparam bit [8:0]    CHUNK_MAX_9B    = 9'd128;
  localparam bit [7:0]    CHUNK_MAX_8B    = 8'd128;
  localparam bit [4:0]    WR_MAX_OS       = 5'd16;
  localparam bit [2:0]    AXI_SIZE_16B    = 3'b100;
  localparam bit [1:0]    AXI_BURST_INCR  = 2'b01;
  localparam bit [3:0]    AXI_CACHE_OCM   = 4'b0000;
  localparam bit [1:0]    AXI_RESP_OKAY   = 2'b00;
  localparam bit [15:0]   STRB_FULL_16B   = 16'hFFFF;
  localparam bit [15:0]   STRB_DBELL_4B   = 16'h000F;

  typedef enum logic [5:0] {
    S_IDLE       = 6'b000001,
    S_WAIT_FILL  = 6'b000010,
    S_STREAM_W   = 6'b000100,
    S_WAIT_BRESP = 6'b001000,
    S_DOORBELL   = 6'b010000,
    S_ERR        = 6'b100000
  } ps_wr_fsm_e;

  // 6-state one-hot write engine FSM.
  (* fsm_encoding = "one_hot" *)
  ps_wr_fsm_e ps_wr_hp0_fsm_q;

  // Control registers (domain reset + synchronous software soft reset).
  logic       rst_released_q;
  logic       wr_arb_last_hub_q;
  logic       wr_fence_active_q;
  logic       ch2_done_pulse_q;
  logic       ch2_err_flag_q;
  logic       hub_done_pulse_q;
  logic       hub_err_flag_q;
  logic       wr_bresp_err_q;
  logic [4:0] wr_os_cnt_q;
  logic [1:0] fill_sub_idx_q;
  logic [6:0] fill_beat_idx_q;
  logic       stream_aw_sent_q;
  logic [1:0] stream_sub_k_q;
  logic [6:0] stream_beat_b_q;
  logic [7:0] stream_rd_rem_q;
  logic       bram_s1_valid_q;
  logic       aw_out_valid_q;
  logic       w_out_valid_q;
  logic       w_skid_valid_q;
  logic       dbell_sent_q;

  // Reset-free 2.0-BRAM36 (512x128b SDP indexed {k[1:0], b[6:0]}) and datapath metadata.
  (* ram_style = "block" *) logic [HP_DATA_W-1:0] wr_bram_mem [0:WR_BRAM_DEPTH-1];
  logic [HP_DATA_W-1:0] bram_rd_data_q;
  logic                 bram_s1_last_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [127:0]         ch2_shift_a_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [127:0]         ch2_shift_b_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [127:0]         ch2_shift_c_q;

  logic                 wr_is_hub_q;
  logic [HP_ADDR_W-1:0] wr_sb_base_q;
  logic [31:0]          wr_cur_beat_q;
  logic [HP_ADDR_W-1:0] hub_cur_addr_q;
  logic [15:0]          wr_total_rem_q;
  logic [7:0]           chunk_beats_q;
  logic                 hub_dbell_en_q;
  logic [HP_ADDR_W-1:0] hub_dbell_addr_q;
  logic [31:0]          hub_dbell_magic_q;

  logic [HP_ADDR_W-1:0] aw_out_addr_q;
  logic [7:0]           aw_out_len_q;
  logic [3:0]           aw_out_cache_q;

  logic [HP_DATA_W-1:0] w_out_data_q;
  logic [HP_STRB_W-1:0] w_out_strb_q;
  logic                 w_out_last_q;
  logic [HP_DATA_W-1:0] w_skid_data_q;
  logic [HP_STRB_W-1:0] w_skid_strb_q;
  logic                 w_skid_last_q;

  // Hub beat-0 header unpack and BL31 OCM guard intermediates.
  logic [15:0]          hdr_wr_flags;
  logic [15:0]          hdr_num_beats;
  logic [HP_ADDR_W-1:0] hdr_target_addr;
  logic [31:0]          hdr_dbell_magic;
  logic                 hdr_base_safe;
  logic [HP_ADDR_W-1:0] hdr_pay_bytes_m1;
  logic [HP_ADDR_W:0]   hdr_pay_end_ext;
  logic                 hdr_pay_safe;
  logic [HP_ADDR_W:0]   hdr_dbell_addr_ext;
  logic [HP_ADDR_W:0]   hdr_dbell_end_ext;
  logic                 hdr_dbell_safe;
  logic                 ocm_guard_ok;

  // Chunk size and transfer control intermediates.
  logic                 hub_idle_ready;
  logic                 hub_hdr_fire;
  logic                 ch2_start_fire;
  logic                 ch2_in_fire;
  logic                 ch2_fill_state;
  logic                 ch2_shift_ce;
  logic                 hub_pay_fire;
  logic                 fill_last_beat;
  logic                 fill_chunk_done;

  logic                 bram_wr_en;
  logic [8:0]           bram_wr_addr;
  logic [HP_DATA_W-1:0] bram_wr_data;
  logic                 bram_rd_en;
  logic [8:0]           bram_rd_addr;
  logic                 bram_s1_consume;

  logic                 aw_launch_stream;
  logic                 aw_launch_dbell;
  logic                 aw_launch_any;
  logic                 aw_axi_fire;
  logic                 w_axi_fire;
  logic                 b_axi_fire;
  logic                 b_resp_err;
  logic [4:0]           wr_os_cnt_next;

  logic                 subpage_done;
  logic                 chunk_stream_done;
  logic [15:0]          wr_total_rem_next;
  logic [31:0]          wr_next_beat;
  logic [HP_ADDR_W-1:0] hub_next_addr;

  logic [8:0]           ch2_init_dist;
  logic [7:0]           ch2_init_lim;
  logic [7:0]           ch2_init_chunk;
  logic [8:0]           hub_init_dist;
  logic [7:0]           hub_init_lim;
  logic [7:0]           hub_init_chunk;
  logic [8:0]           next_dist;
  logic [7:0]           next_lim;
  logic [7:0]           next_chunk_beats;

  logic                 dbell_done;
  logic [HP_ADDR_W-1:0] ch2_wr_reloc_sb_base;
  logic                 unused_signals;

  // Beat-0 Hub OCM header unpack: {wr_flags[15:0], num_beats[15:0], addr[39:0], magic[31:0], 24'd0}
  assign hdr_wr_flags       = s_axis_hub_wr_tdata[127:112];
  assign hdr_num_beats      = s_axis_hub_wr_tdata[111:96];
  assign hdr_target_addr    = s_axis_hub_wr_tdata[95:56];
  assign hdr_dbell_magic    = s_axis_hub_wr_tdata[55:24];

  // OCM BL31 hardware guard over [0x00_FFFC_0000, 0x00_FFFE_A000) with overflow check.
  assign hdr_base_safe      = airtllm_pkg::ocm_addr_is_safe(hdr_target_addr);
  assign hdr_pay_bytes_m1   = {20'd0, hdr_num_beats, 4'd0} - 40'd1;
  assign hdr_pay_end_ext    = {1'b0, hdr_target_addr} + {1'b0, hdr_pay_bytes_m1};
  assign hdr_pay_safe       = (hdr_num_beats == 16'd0) ? hdr_base_safe :
      (hdr_base_safe && (!hdr_pay_end_ext[HP_ADDR_W]) &&
       airtllm_pkg::ocm_addr_is_safe(hdr_pay_end_ext[HP_ADDR_W-1:0]));

  assign hdr_dbell_addr_ext = {1'b0, hdr_target_addr} +
      {21'd0, airtllm_pkg::OCM_DBELL_OFFSET};
  assign hdr_dbell_end_ext  = hdr_dbell_addr_ext + 41'd15;
  assign hdr_dbell_safe     = (!hdr_wr_flags[2]) ||
      ((!hdr_dbell_addr_ext[HP_ADDR_W]) && (!hdr_dbell_end_ext[HP_ADDR_W]) &&
       airtllm_pkg::ocm_addr_is_safe(hdr_dbell_addr_ext[HP_ADDR_W-1:0]) &&
       airtllm_pkg::ocm_addr_is_safe(hdr_dbell_end_ext[HP_ADDR_W-1:0]));
  assign ocm_guard_ok       = hdr_pay_safe && hdr_dbell_safe;

  // Idle arbitration (gated off until reset and soft-reset release).
  assign hub_idle_ready       = rst_released_q && (!i_sw_soft_rst) &&
      ((!i_ch2_wr_valid) || (!wr_arb_last_hub_q));
  assign s_axis_hub_wr_tready = rst_released_q && (!i_sw_soft_rst) &&
      (((ps_wr_hp0_fsm_q == S_IDLE) && hub_idle_ready) ||
       ((ps_wr_hp0_fsm_q == S_WAIT_FILL) && wr_is_hub_q));
  assign o_ch2_wr_ready       = rst_released_q && (!i_sw_soft_rst) &&
      (ps_wr_hp0_fsm_q == S_WAIT_FILL) && (!wr_is_hub_q) && (fill_sub_idx_q == 2'd0);

  assign hub_hdr_fire         = (ps_wr_hp0_fsm_q == S_IDLE) &&
      s_axis_hub_wr_tvalid && hub_idle_ready;
  assign ch2_start_fire       = rst_released_q && (!i_sw_soft_rst) &&
      (ps_wr_hp0_fsm_q == S_IDLE) && i_ch2_wr_valid &&
      ((!s_axis_hub_wr_tvalid) || wr_arb_last_hub_q) && (i_ch2_wr_len != 16'd0);
  assign ch2_in_fire          = i_ch2_wr_valid && o_ch2_wr_ready;
  assign ch2_fill_state       = (ps_wr_hp0_fsm_q == S_WAIT_FILL) && (!wr_is_hub_q);
  assign ch2_shift_ce         = ch2_in_fire || (ch2_fill_state && (fill_sub_idx_q != 2'd0));
  assign hub_pay_fire         = (ps_wr_hp0_fsm_q == S_WAIT_FILL) && wr_is_hub_q &&
      s_axis_hub_wr_tvalid;

  // Decomposed initial and next chunk beat counts (<= 128 beats and <= 16 KiB / 4 KiB boundary).
  assign ch2_wr_reloc_sb_base = {i_ch2_wr_addr[HP_ADDR_W-1:14] + i_ch2_base[HP_ADDR_W-1:14],
                                 14'd0};
  assign ch2_init_dist  = SUBPAGE_BEATS - {1'b0, i_ch2_wr_addr[13:6]};
  assign ch2_init_lim   = (ch2_init_dist < CHUNK_MAX_9B) ? ch2_init_dist[7:0] : CHUNK_MAX_8B;
  assign ch2_init_chunk = (i_ch2_wr_len < {8'd0, ch2_init_lim}) ?
      i_ch2_wr_len[7:0] : ch2_init_lim;

  assign hub_init_dist  = SUBPAGE_BEATS - {1'b0, hdr_target_addr[11:4]};
  assign hub_init_lim   = (hub_init_dist < CHUNK_MAX_9B) ? hub_init_dist[7:0] : CHUNK_MAX_8B;
  assign hub_init_chunk = (hdr_num_beats < {8'd0, hub_init_lim}) ?
      hdr_num_beats[7:0] : hub_init_lim;

  assign wr_total_rem_next = wr_total_rem_q - {8'd0, chunk_beats_q};
  assign wr_next_beat      = wr_cur_beat_q + {24'd0, chunk_beats_q};
  assign hub_next_addr     = hub_cur_addr_q + {28'd0, chunk_beats_q, 4'd0};
  assign next_dist         = wr_is_hub_q ?
      (SUBPAGE_BEATS - {1'b0, hub_next_addr[11:4]}) :
      (SUBPAGE_BEATS - {1'b0, wr_next_beat[7:0]});
  assign next_lim          = (next_dist < CHUNK_MAX_9B) ? next_dist[7:0] : CHUNK_MAX_8B;
  assign next_chunk_beats  = (wr_total_rem_next < {8'd0, next_lim}) ?
      wr_total_rem_next[7:0] : next_lim;

  // BRAM fill addressing ({k[1:0], b[6:0]}) via pure shift-register unpack for CH2 512b beats.
  assign fill_last_beat  = ({1'b0, fill_beat_idx_q} == (chunk_beats_q - 8'd1));
  assign fill_chunk_done = wr_is_hub_q ?
      (hub_pay_fire && fill_last_beat) :
      ((ps_wr_hp0_fsm_q == S_WAIT_FILL) && (fill_sub_idx_q == 2'd3) && fill_last_beat);

  always_comb begin
    bram_wr_en   = 1'b0;
    bram_wr_addr = {2'd0, fill_beat_idx_q};
    bram_wr_data = s_axis_hub_wr_tdata;
    if (ps_wr_hp0_fsm_q == S_WAIT_FILL) begin
      if (wr_is_hub_q) begin
        bram_wr_en   = hub_pay_fire;
        bram_wr_addr = {2'd0, fill_beat_idx_q};
        bram_wr_data = s_axis_hub_wr_tdata;
      end else if (fill_sub_idx_q == 2'd0) begin
        bram_wr_en   = ch2_in_fire;
        bram_wr_addr = {2'd0, fill_beat_idx_q};
        bram_wr_data = i_ch2_wr_data[127:0];
      end else begin
        bram_wr_en   = 1'b1;
        bram_wr_addr = {fill_sub_idx_q, fill_beat_idx_q};
        bram_wr_data = ch2_shift_a_q;
      end
    end
  end

  // Stream-out BRAM read, AW launch, and 2-entry W skid control.
  assign aw_axi_fire      = aw_out_valid_q && m_axi_hp0_wr_awready;
  assign w_axi_fire       = w_out_valid_q && m_axi_hp0_wr_wready;
  assign b_axi_fire       = m_axi_hp0_wr_bvalid;
  assign b_resp_err       = b_axi_fire && (m_axi_hp0_wr_bresp != AXI_RESP_OKAY);

  assign aw_launch_stream = (ps_wr_hp0_fsm_q == S_STREAM_W) && (!stream_aw_sent_q) &&
      (!aw_out_valid_q) && (wr_os_cnt_q < WR_MAX_OS);
  assign aw_launch_dbell  = (ps_wr_hp0_fsm_q == S_DOORBELL) && (!dbell_sent_q) &&
      (!aw_out_valid_q) && (!w_out_valid_q) && (!w_skid_valid_q) && (wr_os_cnt_q < WR_MAX_OS);
  assign aw_launch_any    = aw_launch_stream || aw_launch_dbell;

  assign bram_s1_consume  = bram_s1_valid_q && (!w_skid_valid_q);
  assign bram_rd_en       = (ps_wr_hp0_fsm_q == S_STREAM_W) && stream_aw_sent_q &&
      (stream_rd_rem_q != 8'd0) && ((!bram_s1_valid_q) || bram_s1_consume);
  assign bram_rd_addr     = {wr_is_hub_q ? 2'd0 : stream_sub_k_q, stream_beat_b_q};

  assign subpage_done      = (ps_wr_hp0_fsm_q == S_STREAM_W) && stream_aw_sent_q &&
      (stream_rd_rem_q == 8'd0) && (!bram_s1_valid_q) && (!aw_out_valid_q) &&
      (!w_out_valid_q) && (!w_skid_valid_q);
  assign chunk_stream_done = subpage_done && (wr_is_hub_q || (stream_sub_k_q == 2'd3));
  assign dbell_done        = (ps_wr_hp0_fsm_q == S_DOORBELL) && dbell_sent_q &&
      (!aw_out_valid_q) && (!w_out_valid_q) && (!w_skid_valid_q);

  always_comb begin
    wr_os_cnt_next = wr_os_cnt_q;
    if (aw_launch_any && (!b_axi_fire)) begin
      wr_os_cnt_next = wr_os_cnt_q + 5'd1;
    end else if ((!aw_launch_any) && b_axi_fire) begin
      wr_os_cnt_next = wr_os_cnt_q - 5'd1;
    end
  end

  // Stage-2 local reset leaf (breaks reset-tree fanout into this leaf module).
  (* CLOCK_BUFFER_TYPE = "NONE", equivalent_register_removal = "no",
     shreg_extract = "no", keep = "true" *)
  logic local_rst_n_q;

  always_ff @(posedge i_clk) begin
    if (!i_rst_n) begin
      local_rst_n_q <= 1'b0;
    end else begin
      local_rst_n_q <= 1'b1;
    end
  end

  // Control state sequential block (Stage-2 local reset + synchronous software soft reset).
  always_ff @(posedge i_clk) begin
    if (!local_rst_n_q) begin
      rst_released_q    <= 1'b0;
      ps_wr_hp0_fsm_q   <= S_IDLE;
      wr_arb_last_hub_q <= 1'b0;
      wr_fence_active_q <= 1'b0;
      ch2_done_pulse_q  <= 1'b0;
      ch2_err_flag_q    <= 1'b0;
      hub_done_pulse_q  <= 1'b0;
      hub_err_flag_q    <= 1'b0;
      wr_bresp_err_q    <= 1'b0;
      wr_os_cnt_q       <= '0;
      fill_sub_idx_q    <= '0;
      fill_beat_idx_q   <= '0;
      stream_aw_sent_q  <= 1'b0;
      stream_sub_k_q    <= '0;
      stream_beat_b_q   <= '0;
      stream_rd_rem_q   <= '0;
      bram_s1_valid_q   <= 1'b0;
      aw_out_valid_q    <= 1'b0;
      w_out_valid_q     <= 1'b0;
      w_skid_valid_q    <= 1'b0;
      dbell_sent_q      <= 1'b0;
    end else if (i_sw_soft_rst) begin
      rst_released_q    <= 1'b0;
      ps_wr_hp0_fsm_q   <= S_IDLE;
      wr_arb_last_hub_q <= 1'b0;
      wr_fence_active_q <= 1'b0;
      ch2_done_pulse_q  <= 1'b0;
      ch2_err_flag_q    <= 1'b0;
      hub_done_pulse_q  <= 1'b0;
      hub_err_flag_q    <= 1'b0;
      wr_bresp_err_q    <= 1'b0;
      wr_os_cnt_q       <= '0;
      fill_sub_idx_q    <= '0;
      fill_beat_idx_q   <= '0;
      stream_aw_sent_q  <= 1'b0;
      stream_sub_k_q    <= '0;
      stream_beat_b_q   <= '0;
      stream_rd_rem_q   <= '0;
      bram_s1_valid_q   <= 1'b0;
      aw_out_valid_q    <= 1'b0;
      w_out_valid_q     <= 1'b0;
      w_skid_valid_q    <= 1'b0;
      dbell_sent_q      <= 1'b0;
    end else begin
      rst_released_q   <= 1'b1;
      ch2_done_pulse_q <= 1'b0;
      hub_done_pulse_q <= 1'b0;
      wr_os_cnt_q      <= wr_os_cnt_next;

      if (b_resp_err) begin
        wr_bresp_err_q <= 1'b1;
      end

      // AW valid handshake.
      if (aw_launch_any) begin
        aw_out_valid_q <= 1'b1;
      end else if (aw_axi_fire) begin
        aw_out_valid_q <= 1'b0;
      end

      // BRAM read stage-1 valid tracker.
      if (bram_rd_en) begin
        bram_s1_valid_q <= 1'b1;
        stream_beat_b_q <= stream_beat_b_q + 7'd1;
        stream_rd_rem_q <= stream_rd_rem_q - 8'd1;
      end else if (bram_s1_consume) begin
        bram_s1_valid_q <= 1'b0;
      end

      // W-channel 2-entry skid valid control.
      if (aw_launch_dbell) begin
        w_out_valid_q <= 1'b1;
      end else if (bram_s1_consume) begin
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

      // 6-state PS HP0 write engine FSM.
      case (ps_wr_hp0_fsm_q)
        S_IDLE: begin
          fill_sub_idx_q   <= 2'd0;
          fill_beat_idx_q  <= 7'd0;
          stream_aw_sent_q <= 1'b0;
          stream_sub_k_q   <= 2'd0;
          dbell_sent_q     <= 1'b0;
          wr_bresp_err_q   <= 1'b0;
          if (hub_hdr_fire) begin
            wr_arb_last_hub_q <= 1'b1;
            if (!ocm_guard_ok) begin
              // BL31 OCM guard trap: suppress AWVALID, assert hub err immediately.
              hub_err_flag_q  <= 1'b1;
              ps_wr_hp0_fsm_q <= S_ERR;
            end else if (hdr_num_beats != 16'd0) begin
              ps_wr_hp0_fsm_q <= S_WAIT_FILL;
            end else if (hdr_wr_flags[2]) begin
              ps_wr_hp0_fsm_q <= S_DOORBELL;
            end else begin
              hub_done_pulse_q <= 1'b1;
            end
          end else if (ch2_start_fire) begin
            wr_arb_last_hub_q <= 1'b0;
            wr_fence_active_q <= 1'b1;
            ps_wr_hp0_fsm_q   <= S_WAIT_FILL;
          end
        end
        S_WAIT_FILL: begin
          if (wr_is_hub_q) begin
            if (hub_pay_fire) begin
              if (fill_last_beat) begin
                fill_beat_idx_q  <= 7'd0;
                stream_aw_sent_q <= 1'b0;
                stream_sub_k_q   <= 2'd0;
                stream_beat_b_q  <= 7'd0;
                stream_rd_rem_q  <= chunk_beats_q;
                ps_wr_hp0_fsm_q  <= S_STREAM_W;
              end else begin
                fill_beat_idx_q <= fill_beat_idx_q + 7'd1;
              end
            end
          end else begin
            if (fill_sub_idx_q == 2'd0) begin
              if (ch2_in_fire) begin
                fill_sub_idx_q <= 2'd1;
              end
            end else if (fill_sub_idx_q == 2'd3) begin
              fill_sub_idx_q <= 2'd0;
              if (fill_last_beat) begin
                fill_beat_idx_q  <= 7'd0;
                stream_aw_sent_q <= 1'b0;
                stream_sub_k_q   <= 2'd0;
                stream_beat_b_q  <= 7'd0;
                stream_rd_rem_q  <= chunk_beats_q;
                ps_wr_hp0_fsm_q  <= S_STREAM_W;
              end else begin
                fill_beat_idx_q <= fill_beat_idx_q + 7'd1;
              end
            end else begin
              fill_sub_idx_q <= fill_sub_idx_q + 2'd1;
            end
          end
        end
        S_STREAM_W: begin
          if (aw_launch_stream) begin
            stream_aw_sent_q <= 1'b1;
          end
          if (chunk_stream_done) begin
            stream_aw_sent_q <= 1'b0;
            stream_sub_k_q   <= 2'd0;
            if (wr_total_rem_next != 16'd0) begin
              fill_sub_idx_q  <= 2'd0;
              fill_beat_idx_q <= 7'd0;
              ps_wr_hp0_fsm_q <= S_WAIT_FILL;
            end else begin
              ps_wr_hp0_fsm_q <= S_WAIT_BRESP;
            end
          end else if (subpage_done) begin
            stream_aw_sent_q <= 1'b0;
            stream_sub_k_q   <= stream_sub_k_q + 2'd1;
            stream_beat_b_q  <= 7'd0;
            stream_rd_rem_q  <= chunk_beats_q;
          end
        end
        S_WAIT_BRESP: begin
          if (wr_os_cnt_next == 5'd0) begin
            if (wr_is_hub_q) begin
              if (wr_bresp_err_q || b_resp_err) begin
                hub_err_flag_q  <= 1'b1;
                ps_wr_hp0_fsm_q <= S_ERR;
              end else if (hub_dbell_en_q) begin
                dbell_sent_q    <= 1'b0;
                ps_wr_hp0_fsm_q <= S_DOORBELL;
              end else begin
                hub_done_pulse_q <= 1'b1;
                ps_wr_hp0_fsm_q  <= S_IDLE;
              end
            end else begin
              wr_fence_active_q <= 1'b0;
              ch2_done_pulse_q  <= 1'b1;
              if (wr_bresp_err_q || b_resp_err) begin
                ch2_err_flag_q  <= 1'b1;
                ps_wr_hp0_fsm_q <= S_ERR;
              end else begin
                ps_wr_hp0_fsm_q <= S_IDLE;
              end
            end
          end
        end
        S_DOORBELL: begin
          if (aw_launch_dbell) begin
            dbell_sent_q <= 1'b1;
          end
          if (dbell_done) begin
            ps_wr_hp0_fsm_q <= S_WAIT_BRESP;
          end
        end
        S_ERR: begin
          wr_fence_active_q <= 1'b0;
          ps_wr_hp0_fsm_q   <= S_ERR;
        end
        default: begin
          ps_wr_hp0_fsm_q <= S_IDLE;
        end
      endcase
    end
  end

  // Reset-free 2.0-BRAM36 SDP array (RSTRAM/RSTREG = 0).
  // rtl-quality: allow sequential-block-without-reset -- reset-free 2.0-BRAM36 write buffer
  always_ff @(posedge i_clk) begin
    if (bram_wr_en) begin
      wr_bram_mem[bram_wr_addr] <= bram_wr_data;
    end
    if (bram_rd_en) begin
      bram_rd_data_q <= wr_bram_mem[bram_rd_addr];
    end
  end

  // Reset-free datapath and valid-gated sideband metadata registers.
  // rtl-quality: allow sequential-block-without-reset -- datapath and valid-gated metadata FFs
  always_ff @(posedge i_clk) begin
    // 3x128b shift-register unpack for CH2 512b beats (shared shift CE + load CE).
    if (ch2_shift_ce) begin
      ch2_shift_a_q <= ch2_in_fire ? i_ch2_wr_data[255:128] : ch2_shift_b_q;
      ch2_shift_b_q <= ch2_in_fire ? i_ch2_wr_data[383:256] : ch2_shift_c_q;
    end
    if (ch2_in_fire) begin
      ch2_shift_c_q <= i_ch2_wr_data[511:384];
    end

    if (hub_hdr_fire && ocm_guard_ok) begin
      wr_is_hub_q       <= 1'b1;
      hub_cur_addr_q    <= hdr_target_addr;
      wr_total_rem_q    <= hdr_num_beats;
      chunk_beats_q     <= hub_init_chunk;
      hub_dbell_en_q    <= hdr_wr_flags[2];
      hub_dbell_addr_q  <= hdr_dbell_addr_ext[HP_ADDR_W-1:0];
      hub_dbell_magic_q <= hdr_dbell_magic;
    end else if (ch2_start_fire) begin
      wr_is_hub_q    <= 1'b0;
      wr_sb_base_q   <= ch2_wr_reloc_sb_base;
      wr_cur_beat_q  <= {24'd0, i_ch2_wr_addr[13:6]};
      wr_total_rem_q <= i_ch2_wr_len;
      chunk_beats_q  <= ch2_init_chunk;
      hub_dbell_en_q <= 1'b0;
    end else if (chunk_stream_done) begin
      wr_total_rem_q <= wr_total_rem_next;
      wr_cur_beat_q  <= wr_next_beat;
      hub_cur_addr_q <= hub_next_addr;
      chunk_beats_q  <= next_chunk_beats;
    end else if (aw_launch_dbell) begin
      hub_dbell_en_q <= 1'b0;
    end

    if (bram_rd_en) begin
      bram_s1_last_q <= (stream_rd_rem_q == 8'd1);
    end

    // Registered AW output metadata (AWCACHE = 4'b0010 on all 4 CH2 sub-pages).
    if (aw_launch_stream) begin
      aw_out_addr_q  <= wr_is_hub_q ?
          hub_cur_addr_q :
          airtllm_pkg::modea_hp_addr(wr_sb_base_q, wr_cur_beat_q, stream_sub_k_q);
      aw_out_len_q   <= chunk_beats_q - 8'd1;
      aw_out_cache_q <= wr_is_hub_q ? AXI_CACHE_OCM : airtllm_pkg::PS_KV_AWCACHE;
    end else if (aw_launch_dbell) begin
      aw_out_addr_q  <= hub_dbell_addr_q;
      aw_out_len_q   <= 8'd0;
      aw_out_cache_q <= AXI_CACHE_OCM;
    end

    // Registered W-channel 2-entry skid payload.
    if (aw_launch_dbell) begin
      w_out_data_q <= {96'd0, hub_dbell_magic_q};
      w_out_strb_q <= STRB_DBELL_4B;
      w_out_last_q <= 1'b1;
    end else if (bram_s1_consume) begin
      if ((!w_out_valid_q) || w_axi_fire) begin
        w_out_data_q <= bram_rd_data_q;
        w_out_strb_q <= STRB_FULL_16B;
        w_out_last_q <= bram_s1_last_q;
      end else begin
        w_skid_data_q <= bram_rd_data_q;
        w_skid_strb_q <= STRB_FULL_16B;
        w_skid_last_q <= bram_s1_last_q;
      end
    end else if (w_axi_fire && w_skid_valid_q) begin
      w_out_data_q <= w_skid_data_q;
      w_out_strb_q <= w_skid_strb_q;
      w_out_last_q <= w_skid_last_q;
    end
  end

  // Registered outputs to HP0 write channels and status barriers.
  assign o_ch2_wr_done_evt    = {ch2_err_flag_q, ch2_done_pulse_q};
  assign o_hub_wr_done_evt    = {hub_err_flag_q, hub_done_pulse_q};
  assign o_wr_fence_active    = wr_fence_active_q;

  assign m_axi_hp0_wr_awid    = 6'd0;
  assign m_axi_hp0_wr_awaddr  = aw_out_addr_q;
  assign m_axi_hp0_wr_awlen   = aw_out_len_q;
  assign m_axi_hp0_wr_awsize  = AXI_SIZE_16B;
  assign m_axi_hp0_wr_awburst = AXI_BURST_INCR;
  assign m_axi_hp0_wr_awlock  = 1'b0;
  assign m_axi_hp0_wr_awcache = aw_out_cache_q;
  assign m_axi_hp0_wr_awprot  = 3'b000;
  assign m_axi_hp0_wr_awqos   = 4'b0000;
  assign m_axi_hp0_wr_awvalid = aw_out_valid_q;

  assign m_axi_hp0_wr_wdata   = w_out_data_q;
  assign m_axi_hp0_wr_wstrb   = w_out_strb_q;
  assign m_axi_hp0_wr_wlast   = w_out_last_q;
  assign m_axi_hp0_wr_wvalid  = w_out_valid_q;
  assign m_axi_hp0_wr_bready  = 1'b1;

  // Tie unused sideband and reserved bits cleanly.
  /* verilator lint_off UNUSEDSIGNAL */
  assign unused_signals = &{
    1'b0,
    i_ch2_base[13:0],
    i_ch2_wr_addr[5:0],
    i_ch2_wr_last,
    i_ch2_wr_is_kv,
    s_axis_hub_wr_tlast,
    s_axis_hub_wr_tdata[23:0],
    hdr_wr_flags[15:3],
    hdr_wr_flags[1:0],
    fill_chunk_done,
    m_axi_hp0_wr_bid
  };
  /* verilator lint_on UNUSEDSIGNAL */
endmodule
