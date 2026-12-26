// Dual-FSM 8-OS PS-DDR4 Mode A and isolated Mode C read controller.
// RTL_STRUCTURE: behavioral
// RTL_CHILD_INSTANCE_SITES: 0
module airtllm_ps_rd_ctrl (
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic         i_clk,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic         i_rst_n,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         i_sw_soft_rst,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic [39:0]  i_ch2_base,
  // CH2 Tile read request (96b) and 512b return
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         i_ch2_rd_req_valid,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         o_ch2_rd_req_ready,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic [95:0]  i_ch2_rd_req_pkt,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         o_ch2_rd_ret_valid,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         i_ch2_rd_ret_ready,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [511:0] o_ch2_rd_ret_data,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         o_ch2_rd_ret_last,
  // VecHub read request (96b) and 256b return
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         i_hub_rd_req_valid,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         o_hub_rd_req_ready,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic [95:0]  i_hub_rd_req_pkt,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         o_hub_rd_ret_valid,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         i_hub_rd_ret_ready,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [255:0] o_hub_rd_ret_data,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         o_hub_rd_ret_last,
  // Dispatched sub-command stream to airtllm_ps_rd_lanes
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         o_lane_cmd_valid,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         i_lane_cmd_ready,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [95:0]  o_lane_cmd_pkt,
  // Per-lane BRAM write pulses and error flag from airtllm_ps_rd_lanes
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic [3:0]   i_lane_wr_pulse,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         i_lane_rd_err,
  // Mode C isolated 128b AXIS return stream from airtllm_ps_rd_lanes
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         s_axis_modec_tvalid,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         s_axis_modec_tready,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic [127:0] s_axis_modec_tdata,
  // Read port to reset-free 8.0-BRAM36 deskew bank
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         o_bram_rd_en,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [8:0]   o_bram_rd_addr,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic [511:0] i_bram_rd_data_q
);
  localparam int unsigned ISSUE_FIFO_DEPTH   = 8;
  localparam bit [10:0]   MODEA_CREDIT_LIM   = {1'b0, airtllm_pkg::MODEA_BRAM_CREDIT_MAX};
  localparam bit [7:0]    MODEC_CREDIT_LIM   = 8'd64;
  localparam bit [6:0]    MODEA_CHUNK_MAX    = 7'd64;
  localparam bit [6:0]    MODEC_CHUNK_MAX    = 7'd32;
  localparam bit [3:0]    ISSUE_FIFO_MAX     = 4'd8;

  typedef enum logic [3:0] {
    S_ISS_IDLE        = 4'b0001,
    S_ISS_DISPATCH    = 4'b0010,
    S_ISS_CREDIT_WAIT = 4'b0100,
    S_ISS_ERR         = 4'b1000
  } iss_fsm_e;

  typedef enum logic [3:0] {
    S_DRN_IDLE       = 4'b0001,
    S_DRN_WAIT_DATA  = 4'b0010,
    S_DRN_POP_STREAM = 4'b0100,
    S_DRN_ERR        = 4'b1000
  } drn_fsm_e;

  typedef struct packed {
    logic       is_modec;
    logic       is_hub;
    logic       is_req_last;
    logic [6:0] chunk_beats;
  } issue_entry_t;

  // Dual micro-FSMs (4 states each, one_hot).
  (* fsm_encoding = "one_hot" *)
  iss_fsm_e fsm_ps_rd_issue_q;
  (* fsm_encoding = "one_hot" *)
  drn_fsm_e fsm_ps_rd_drain_q;

  // Control registers (domain reset + synchronous software soft reset).
  logic       rst_released_q;
  logic       arb_last_hub_q;
  logic       lane_cmd_valid_q;
  logic [2:0] issue_wr_ptr_q;
  logic [2:0] issue_rd_ptr_q;
  logic [3:0] issue_cnt_q;
  logic [9:0] modea_credit_q;
  logic [6:0] modec_credit_q;
  logic [9:0] lane0_avail_q;
  logic [9:0] lane1_avail_q;
  logic [9:0] lane2_avail_q;
  logic [9:0] lane3_avail_q;
  logic [8:0] bram_rd_ptr_q;
  logic       bram_s1_valid_q;
  logic       hub_half_q;
  logic       ch2_out_valid_q;
  logic       ch2_skid_valid_q;
  logic       hub_out_valid_q;
  logic       hub_skid_valid_q;

  // Reset-free datapath and valid-gated sideband metadata registers.
  issue_entry_t                   issue_fifo_q [0:ISSUE_FIFO_DEPTH-1];
  logic [95:0]                    lane_cmd_pkt_q;
  logic [39:0]                    iss_addr_q;
  logic [15:0]                    iss_rem_beats_q;
  airtllm_pkg::airtllm_ps_mode_e  iss_ps_mode_q;
  airtllm_pkg::airtllm_mem_tag_e  iss_dest_tag_q;
  airtllm_pkg::airtllm_hub_aux_e  iss_hub_aux_q;
  logic [15:0]                    iss_req_id_q;
  logic                           iss_need_fence_q;
  logic                           iss_boot_q;
  logic                           iss_is_hub_q;

  logic                           drn_is_modec_q;
  logic                           drn_is_hub_q;
  logic                           drn_is_req_last_q;
  logic [6:0]                     drn_rem_beats_q;
  logic                           bram_s1_last_q;

  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [511:0]                   ch2_out_data_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [511:0]                   ch2_skid_data_q;
  logic                           ch2_out_last_q;
  logic                           ch2_skid_last_q;

  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [255:0]                   hub_out_data_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [255:0]                   hub_skid_data_q;
  logic                           hub_out_last_q;
  logic                           hub_skid_last_q;

  // Unpacked request packets.
  airtllm_pkg::airtllm_mem_req_t ch2_req_s;
  airtllm_pkg::airtllm_mem_req_t hub_req_s;
  airtllm_pkg::airtllm_mem_req_t lane_cmd_next_s;
  issue_entry_t                  issue_head_s;
  issue_entry_t                  issue_push_s;

  // Combinational intermediates.
  logic        ch2_req_fire;
  logic        hub_req_fire;
  logic        req_accept_fire;
  logic        iss_is_modec;
  logic [6:0]  iss_max_chunk;
  logic [6:0]  iss_chunk_beats;
  logic [10:0] modea_credit_sum;
  logic [7:0]  modec_credit_sum;
  logic        iss_has_credit;
  logic        iss_can_push;
  logic        iss_push_fire;
  logic        iss_push_modea;
  logic        iss_push_modec;
  logic        iss_chunk_is_last;
  logic [39:0] ch2_reloc_addr;
  logic [39:0] iss_addr_step;
  logic [39:0] iss_next_addr;
  logic [15:0] iss_next_rem;

  logic        all_lanes_avail;
  logic        bram_s1_consume;
  logic        bram_rd_fire;
  logic        ch2_in_fire;
  logic        ch2_out_fire;
  logic        ch2_out_ce;
  logic        ch2_skid_ce;
  logic        hub_modea_in_fire;
  logic        modec_pop_fire;
  logic        hub_in_fire;
  logic        hub_out_fire;
  logic        hub_out_ce;
  logic        hub_skid_ce;
  logic [255:0] hub_in_data;
  logic        hub_in_last;
  logic        drn_modea_done;
  logic        drn_modec_done;
  logic        drn_fifo_pop;

  logic [9:0]  modea_credit_next;
  logic [6:0]  modec_credit_next;
  logic [9:0]  lane0_avail_next;
  logic [9:0]  lane1_avail_next;
  logic [9:0]  lane2_avail_next;
  logic [9:0]  lane3_avail_next;
  logic [3:0]  issue_cnt_next;
  logic        unused_signals;

  assign ch2_req_s    = airtllm_pkg::airtllm_mem_req_t'(i_ch2_rd_req_pkt);
  assign hub_req_s    = airtllm_pkg::airtllm_mem_req_t'(i_hub_rd_req_pkt);
  assign issue_head_s = issue_fifo_q[issue_rd_ptr_q];

  // Round-robin request arbitration (gated off until reset and soft-reset release).
  assign o_ch2_rd_req_ready = rst_released_q && (!i_sw_soft_rst) &&
      (fsm_ps_rd_issue_q == S_ISS_IDLE) && ((!i_hub_rd_req_valid) || arb_last_hub_q);
  assign o_hub_rd_req_ready = rst_released_q && (!i_sw_soft_rst) &&
      (fsm_ps_rd_issue_q == S_ISS_IDLE) && ((!i_ch2_rd_req_valid) || (!arb_last_hub_q));

  assign ch2_req_fire       = i_ch2_rd_req_valid && o_ch2_rd_req_ready;
  assign hub_req_fire       = i_hub_rd_req_valid && o_hub_rd_req_ready;
  assign req_accept_fire    = ch2_req_fire || hub_req_fire;
  assign ch2_reloc_addr     = {ch2_req_s.base_addr[39:14] + i_ch2_base[39:14],
                               ch2_req_s.base_addr[13:0]};

  // Registered outputs to lanes, BRAM, and downstream tiles/hub.
  assign o_lane_cmd_valid   = lane_cmd_valid_q;
  assign o_lane_cmd_pkt     = lane_cmd_pkt_q;
  assign o_bram_rd_en       = bram_rd_fire;
  assign o_bram_rd_addr     = bram_rd_ptr_q;
  assign o_ch2_rd_ret_valid = ch2_out_valid_q;
  assign o_ch2_rd_ret_data  = ch2_out_data_q;
  assign o_ch2_rd_ret_last  = ch2_out_last_q;
  assign o_hub_rd_ret_valid = hub_out_valid_q;
  assign o_hub_rd_ret_data  = hub_out_data_q;
  assign o_hub_rd_ret_last  = hub_out_last_q;

  // Issue chunk sizing and credit checks (512b Mode A BRAM credit, 64b Mode C FIFO credit).
  assign iss_is_modec       = (iss_ps_mode_q == airtllm_pkg::PS_MODE_C_HP0);
  assign iss_max_chunk      = iss_is_modec ? MODEC_CHUNK_MAX : MODEA_CHUNK_MAX;
  assign iss_chunk_beats    = (iss_rem_beats_q > {9'd0, iss_max_chunk}) ?
      iss_max_chunk : iss_rem_beats_q[6:0];
  assign modea_credit_sum   = {1'b0, modea_credit_q} + {4'd0, iss_chunk_beats};
  assign modec_credit_sum   = {1'b0, modec_credit_q} + {1'b0, iss_chunk_beats};
  assign iss_has_credit     = iss_is_modec ?
      (modec_credit_sum <= MODEC_CREDIT_LIM) : (modea_credit_sum <= MODEA_CREDIT_LIM);
  assign iss_can_push       = iss_has_credit && (issue_cnt_q < ISSUE_FIFO_MAX) &&
      ((!lane_cmd_valid_q) || i_lane_cmd_ready);
  assign iss_push_fire      = (fsm_ps_rd_issue_q == S_ISS_DISPATCH) && iss_can_push;
  assign iss_push_modea     = iss_push_fire && (!iss_is_modec);
  assign iss_push_modec     = iss_push_fire && iss_is_modec;
  assign iss_chunk_is_last  = (iss_rem_beats_q == {9'd0, iss_chunk_beats});
  assign iss_addr_step      = iss_is_modec ?
      {29'd0, iss_chunk_beats, 4'd0} : {27'd0, iss_chunk_beats, 6'd0};
  assign iss_next_addr      = iss_addr_q + iss_addr_step;
  assign iss_next_rem       = iss_rem_beats_q - {9'd0, iss_chunk_beats};

  always_comb begin
    lane_cmd_next_s                  = '0;
    lane_cmd_next_s.base_addr        = iss_addr_q;
    lane_cmd_next_s.num_beats        = {9'd0, iss_chunk_beats};
    lane_cmd_next_s.dest_tag         = iss_dest_tag_q;
    lane_cmd_next_s.ps_mode          = iss_ps_mode_q;
    lane_cmd_next_s.hub_aux_dest     = iss_hub_aux_q;
    lane_cmd_next_s.need_fence       = iss_need_fence_q;
    lane_cmd_next_s.is_scheme_a_boot = iss_boot_q;
    lane_cmd_next_s.req_id           = iss_req_id_q;
    lane_cmd_next_s.reserved_req     = 16'd0;

    issue_push_s.is_modec            = iss_is_modec;
    issue_push_s.is_hub              = iss_is_hub_q;
    issue_push_s.is_req_last         = iss_chunk_is_last;
    issue_push_s.chunk_beats         = iss_chunk_beats;
  end

  // Drain deskew availability and skid handshakes.
  assign all_lanes_avail    = (lane0_avail_q != 10'd0) && (lane1_avail_q != 10'd0) &&
      (lane2_avail_q != 10'd0) && (lane3_avail_q != 10'd0);
  assign bram_s1_consume    = bram_s1_valid_q &&
      (drn_is_hub_q ? (hub_half_q && (!hub_skid_valid_q)) : (!ch2_skid_valid_q));
  assign bram_rd_fire       = (fsm_ps_rd_drain_q == S_DRN_POP_STREAM) && (!drn_is_modec_q) &&
      (drn_rem_beats_q != 7'd0) && all_lanes_avail && ((!bram_s1_valid_q) || bram_s1_consume);

  assign ch2_in_fire        = bram_s1_valid_q && (!drn_is_hub_q) && (!ch2_skid_valid_q);
  assign ch2_out_fire       = ch2_out_valid_q && i_ch2_rd_ret_ready;
  assign ch2_out_ce         = (ch2_in_fire && ((!ch2_out_valid_q) || ch2_out_fire)) ||
      ((!ch2_in_fire) && ch2_out_fire && ch2_skid_valid_q);
  assign ch2_skid_ce        = ch2_in_fire && ch2_out_valid_q && (!ch2_out_fire);

  assign hub_modea_in_fire  = bram_s1_valid_q && drn_is_hub_q && (!hub_skid_valid_q);
  assign s_axis_modec_tready = rst_released_q && (!i_sw_soft_rst) &&
      (fsm_ps_rd_drain_q == S_DRN_POP_STREAM) && drn_is_modec_q &&
      (drn_rem_beats_q != 7'd0) && (!hub_skid_valid_q);
  assign modec_pop_fire     = s_axis_modec_tvalid && s_axis_modec_tready;
  assign hub_in_fire        = hub_modea_in_fire || modec_pop_fire;
  assign hub_out_fire       = hub_out_valid_q && i_hub_rd_ret_ready;
  assign hub_out_ce         = (hub_in_fire && ((!hub_out_valid_q) || hub_out_fire)) ||
      ((!hub_in_fire) && hub_out_fire && hub_skid_valid_q);
  assign hub_skid_ce        = hub_in_fire && hub_out_valid_q && (!hub_out_fire);
  assign hub_in_data        = modec_pop_fire ? {128'd0, s_axis_modec_tdata} :
      (hub_half_q ? i_bram_rd_data_q[511:256] : i_bram_rd_data_q[255:0]);

  always_comb begin
    if (modec_pop_fire) begin
      hub_in_last = drn_is_req_last_q && (drn_rem_beats_q == 7'd1);
    end else if (hub_half_q) begin
      hub_in_last = bram_s1_last_q;
    end else begin
      hub_in_last = 1'b0;
    end
  end

  assign drn_modea_done     = (fsm_ps_rd_drain_q == S_DRN_POP_STREAM) && (!drn_is_modec_q) &&
      (drn_rem_beats_q == 7'd0) && bram_s1_consume;
  assign drn_modec_done     = modec_pop_fire && (drn_rem_beats_q == 7'd1);
  assign drn_fifo_pop       = drn_modea_done || drn_modec_done;

  // Next-cycle credit and occupancy counters.
  always_comb begin
    modea_credit_next = modea_credit_q +
        (iss_push_modea ? {3'd0, iss_chunk_beats} : 10'd0) -
        (bram_rd_fire ? 10'd1 : 10'd0);
    modec_credit_next = modec_credit_q +
        (iss_push_modec ? iss_chunk_beats : 7'd0) -
        (modec_pop_fire ? 7'd1 : 7'd0);
    lane0_avail_next  = lane0_avail_q +
        (i_lane_wr_pulse[0] ? 10'd1 : 10'd0) - (bram_rd_fire ? 10'd1 : 10'd0);
    lane1_avail_next  = lane1_avail_q +
        (i_lane_wr_pulse[1] ? 10'd1 : 10'd0) - (bram_rd_fire ? 10'd1 : 10'd0);
    lane2_avail_next  = lane2_avail_q +
        (i_lane_wr_pulse[2] ? 10'd1 : 10'd0) - (bram_rd_fire ? 10'd1 : 10'd0);
    lane3_avail_next  = lane3_avail_q +
        (i_lane_wr_pulse[3] ? 10'd1 : 10'd0) - (bram_rd_fire ? 10'd1 : 10'd0);
    issue_cnt_next    = issue_cnt_q +
        (iss_push_fire ? 4'd1 : 4'd0) - (drn_fifo_pop ? 4'd1 : 4'd0);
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
      fsm_ps_rd_issue_q <= S_ISS_IDLE;
      fsm_ps_rd_drain_q <= S_DRN_IDLE;
      arb_last_hub_q    <= 1'b0;
      lane_cmd_valid_q  <= 1'b0;
      issue_wr_ptr_q    <= '0;
      issue_rd_ptr_q    <= '0;
      issue_cnt_q       <= '0;
      modea_credit_q    <= '0;
      modec_credit_q    <= '0;
      lane0_avail_q     <= '0;
      lane1_avail_q     <= '0;
      lane2_avail_q     <= '0;
      lane3_avail_q     <= '0;
      bram_rd_ptr_q     <= '0;
      bram_s1_valid_q   <= 1'b0;
      hub_half_q           <= 1'b0;
      ch2_out_valid_q      <= 1'b0;
      ch2_skid_valid_q     <= 1'b0;
      hub_out_valid_q      <= 1'b0;
      hub_skid_valid_q     <= 1'b0;
    end else if (i_sw_soft_rst) begin
      rst_released_q    <= 1'b0;
      fsm_ps_rd_issue_q <= S_ISS_IDLE;
      fsm_ps_rd_drain_q <= S_DRN_IDLE;
      arb_last_hub_q    <= 1'b0;
      lane_cmd_valid_q  <= 1'b0;
      issue_wr_ptr_q    <= '0;
      issue_rd_ptr_q    <= '0;
      issue_cnt_q       <= '0;
      modea_credit_q    <= '0;
      modec_credit_q    <= '0;
      lane0_avail_q     <= '0;
      lane1_avail_q     <= '0;
      lane2_avail_q     <= '0;
      lane3_avail_q     <= '0;
      bram_rd_ptr_q     <= '0;
      bram_s1_valid_q   <= 1'b0;
      hub_half_q           <= 1'b0;
      ch2_out_valid_q      <= 1'b0;
      ch2_skid_valid_q     <= 1'b0;
      hub_out_valid_q      <= 1'b0;
      hub_skid_valid_q     <= 1'b0;
    end else begin
      rst_released_q <= 1'b1;
      modea_credit_q <= modea_credit_next;
      modec_credit_q <= modec_credit_next;
      lane0_avail_q  <= lane0_avail_next;
      lane1_avail_q  <= lane1_avail_next;
      lane2_avail_q  <= lane2_avail_next;
      lane3_avail_q  <= lane3_avail_next;
      issue_cnt_q    <= issue_cnt_next;

      if (ch2_req_fire) begin
        arb_last_hub_q <= 1'b0;
      end else if (hub_req_fire) begin
        arb_last_hub_q <= 1'b1;
      end

      if (iss_push_fire) begin
        lane_cmd_valid_q <= 1'b1;
        issue_wr_ptr_q   <= issue_wr_ptr_q + 3'd1;
      end else if (lane_cmd_valid_q && i_lane_cmd_ready) begin
        lane_cmd_valid_q <= 1'b0;
      end

      if (drn_fifo_pop) begin
        issue_rd_ptr_q <= issue_rd_ptr_q + 3'd1;
      end

      if (bram_rd_fire) begin
        bram_rd_ptr_q   <= bram_rd_ptr_q + 9'd1;
        bram_s1_valid_q <= 1'b1;
      end else if (bram_s1_consume) begin
        bram_s1_valid_q <= 1'b0;
      end

      if (hub_modea_in_fire) begin
        hub_half_q <= ~hub_half_q;
      end

      // Issue micro-FSM.
      if (i_lane_rd_err) begin
        fsm_ps_rd_issue_q <= S_ISS_ERR;
      end else begin
        case (fsm_ps_rd_issue_q)
          S_ISS_IDLE: begin
            if (ch2_req_fire && (ch2_req_s.num_beats != 16'd0)) begin
              fsm_ps_rd_issue_q <= S_ISS_DISPATCH;
            end else if (hub_req_fire && (hub_req_s.num_beats != 16'd0)) begin
              fsm_ps_rd_issue_q <= S_ISS_DISPATCH;
            end
          end
          S_ISS_DISPATCH: begin
            if (!iss_can_push) begin
              fsm_ps_rd_issue_q <= S_ISS_CREDIT_WAIT;
            end else if (iss_chunk_is_last) begin
              fsm_ps_rd_issue_q <= S_ISS_IDLE;
            end
          end
          S_ISS_CREDIT_WAIT: begin
            if (iss_can_push) begin
              fsm_ps_rd_issue_q <= S_ISS_DISPATCH;
            end
          end
          S_ISS_ERR: begin
            fsm_ps_rd_issue_q <= S_ISS_ERR;
          end
          default: begin
            fsm_ps_rd_issue_q <= S_ISS_IDLE;
          end
        endcase
      end

      // Drain micro-FSM.
      if (i_lane_rd_err) begin
        fsm_ps_rd_drain_q <= S_DRN_ERR;
      end else begin
        case (fsm_ps_rd_drain_q)
          S_DRN_IDLE: begin
            if (issue_cnt_q != 4'd0) begin
              fsm_ps_rd_drain_q <= S_DRN_WAIT_DATA;
            end
          end
          S_DRN_WAIT_DATA: begin
            if (drn_is_modec_q && s_axis_modec_tvalid) begin
              fsm_ps_rd_drain_q <= S_DRN_POP_STREAM;
            end else if ((!drn_is_modec_q) && all_lanes_avail) begin
              fsm_ps_rd_drain_q <= S_DRN_POP_STREAM;
            end
          end
          S_DRN_POP_STREAM: begin
            if (drn_fifo_pop) begin
              fsm_ps_rd_drain_q <= S_DRN_IDLE;
            end
          end
          S_DRN_ERR: begin
            fsm_ps_rd_drain_q <= S_DRN_ERR;
          end
          default: begin
            fsm_ps_rd_drain_q <= S_DRN_IDLE;
          end
        endcase
      end

      // CH2 512b output 2-entry skid control.
      if (ch2_in_fire) begin
        if ((!ch2_out_valid_q) || ch2_out_fire) begin
          ch2_out_valid_q <= 1'b1;
        end else begin
          ch2_skid_valid_q <= 1'b1;
        end
      end else if (ch2_out_fire) begin
        if (ch2_skid_valid_q) begin
          ch2_out_valid_q  <= 1'b1;
          ch2_skid_valid_q <= 1'b0;
        end else begin
          ch2_out_valid_q <= 1'b0;
        end
      end

      // VecHub 256b output 2-entry skid control.
      if (hub_in_fire) begin
        if ((!hub_out_valid_q) || hub_out_fire) begin
          hub_out_valid_q <= 1'b1;
        end else begin
          hub_skid_valid_q <= 1'b1;
        end
      end else if (hub_out_fire) begin
        if (hub_skid_valid_q) begin
          hub_out_valid_q  <= 1'b1;
          hub_skid_valid_q <= 1'b0;
        end else begin
          hub_out_valid_q <= 1'b0;
        end
      end
    end
  end

  // Reset-free datapath and valid-gated sideband metadata registers.
  // rtl-quality: allow sequential-block-without-reset -- datapath and valid-gated metadata FFs
  always_ff @(posedge i_clk) begin
    if (req_accept_fire) begin
      if (ch2_req_fire) begin
        iss_addr_q       <= ch2_reloc_addr;
        iss_rem_beats_q  <= ch2_req_s.num_beats;
        iss_ps_mode_q    <= airtllm_pkg::PS_MODE_A_CH2;
        iss_dest_tag_q   <= ch2_req_s.dest_tag;
        iss_hub_aux_q    <= ch2_req_s.hub_aux_dest;
        iss_need_fence_q <= ch2_req_s.need_fence;
        iss_boot_q       <= ch2_req_s.is_scheme_a_boot;
        iss_req_id_q     <= ch2_req_s.req_id;
        iss_is_hub_q     <= 1'b0;
      end else begin
        iss_addr_q       <= hub_req_s.base_addr;
        iss_rem_beats_q  <= hub_req_s.num_beats;
        iss_ps_mode_q    <= hub_req_s.ps_mode;
        iss_dest_tag_q   <= hub_req_s.dest_tag;
        iss_hub_aux_q    <= hub_req_s.hub_aux_dest;
        iss_need_fence_q <= hub_req_s.need_fence;
        iss_boot_q       <= hub_req_s.is_scheme_a_boot;
        iss_req_id_q     <= hub_req_s.req_id;
        iss_is_hub_q     <= 1'b1;
      end
    end else if (iss_push_fire) begin
      iss_addr_q      <= iss_next_addr;
      iss_rem_beats_q <= iss_next_rem;
    end

    if (iss_push_fire) begin
      issue_fifo_q[issue_wr_ptr_q] <= issue_push_s;
      lane_cmd_pkt_q               <= lane_cmd_next_s;
    end

    if ((fsm_ps_rd_drain_q == S_DRN_IDLE) && (issue_cnt_q != 4'd0)) begin
      drn_is_modec_q    <= issue_head_s.is_modec;
      drn_is_hub_q      <= issue_head_s.is_hub;
      drn_is_req_last_q <= issue_head_s.is_req_last;
      drn_rem_beats_q   <= issue_head_s.chunk_beats;
    end else if (bram_rd_fire || modec_pop_fire) begin
      drn_rem_beats_q <= drn_rem_beats_q - 7'd1;
    end

    if (bram_rd_fire) begin
      bram_s1_last_q <= drn_is_req_last_q && (drn_rem_beats_q == 7'd1);
    end

    // CH2 512b output scalar last registers.
    if (ch2_in_fire) begin
      if ((!ch2_out_valid_q) || ch2_out_fire) begin
        ch2_out_last_q <= bram_s1_last_q;
      end else begin
        ch2_skid_last_q <= bram_s1_last_q;
      end
    end else if (ch2_out_fire && ch2_skid_valid_q) begin
      ch2_out_last_q <= ch2_skid_last_q;
    end

    // VecHub 256b output scalar last registers.
    if (hub_in_fire) begin
      if ((!hub_out_valid_q) || hub_out_fire) begin
        hub_out_last_q <= hub_in_last;
      end else begin
        hub_skid_last_q <= hub_in_last;
      end
    end else if (hub_out_fire && hub_skid_valid_q) begin
      hub_out_last_q <= hub_skid_last_q;
    end

    // CH2 512b and VecHub 256b 2-entry skid datapaths (single shared CE per bank).
    if (ch2_out_ce) begin
      ch2_out_data_q <= ch2_skid_valid_q ? ch2_skid_data_q : i_bram_rd_data_q;
    end
    if (ch2_skid_ce) begin
      ch2_skid_data_q <= i_bram_rd_data_q;
    end

    if (hub_out_ce) begin
      hub_out_data_q <= hub_skid_valid_q ? hub_skid_data_q : hub_in_data;
    end
    if (hub_skid_ce) begin
      hub_skid_data_q <= hub_in_data;
    end
  end

  // Tie unused reserved request bits cleanly.
  /* verilator lint_off UNUSEDSIGNAL */
  assign unused_signals = &{
    1'b0,
    i_ch2_base[13:0],
    ch2_req_s.ps_mode,
    ch2_req_s.reserved_req,
    hub_req_s.reserved_req
  };
  /* verilator lint_on UNUSEDSIGNAL */
endmodule
