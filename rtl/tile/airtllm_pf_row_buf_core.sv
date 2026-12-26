// 12-BRAM36 (3 banks x 4 RAMB36E2) 256-bit row buffer core with single 128b deq stream & RMW.
// RTL_STRUCTURE: behavioral
// RTL_CHILD_INSTANCE_SITES: 0
module airtllm_pf_row_buf_core (
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic         i_clk,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic         i_rst_n,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         i_pf_ctrl_valid,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic [63:0]  i_pf_ctrl_word,
  // Single monotonic 128-bit write stream from folded u_pf_deq (half=0 -> half=1 per 256b word)
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         i_deq_valid,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic [127:0] i_deq_data,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic [2:0]   i_deq_row,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic [8:0]   i_deq_word,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         i_deq_half,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         i_deq_rmw,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         i_deq_op_last,
  // Strictly registered 256-bit RMW adder interface to airtllm_pf_rmw_add8
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         o_rmw_valid_q,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [255:0] o_rmw_a_vec_q,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [255:0] o_rmw_b_vec_q,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic [255:0] i_rmw_sum_vec,
  // Fused-MLP 64-bit read port (fixed 2-cycle latency: rd_en @ T -> rd_valid @ T+2)
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         i_fu_row_rd_en,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic [12:0]  i_fu_row_rd_addr,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [63:0]  o_fu_row_rd_data_q,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         o_fu_row_rd_valid_q,
  // FA-2 QK-Norm 64-bit read port (fixed 2-cycle latency: rd_en @ T -> rd_valid @ T+2)
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         i_fa2_row_rd_en,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic [12:0]  i_fa2_row_rd_addr,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [63:0]  o_fa2_row_rd_data_q,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         o_fa2_row_rd_valid_q,
  // Internal 128-bit read port to airtllm_pf_drain_topk (fixed 2-cycle latency)
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         i_drain_rd_en,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic [11:0]  i_drain_rd_addr,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [127:0] o_drain_rd_data_q,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         o_drain_rd_valid_q,
  // Completion pulse and status outputs
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         o_row_store_done_q,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         o_row_buf_busy_q,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         o_row_buf_err_q
);
  localparam bit [2:0]  CFG_BEAT_ZERO = 3'b001;
  localparam bit [2:0]  CFG_BEAT_ONE  = 3'b101;
  localparam bit [1:0]  RUN_BEAT_HDR  = 2'b10;
  localparam int unsigned BRAM_DEPTH  = 512;
  localparam int unsigned RMW_ADD_LAT = 8;

  // Stage-2 local reset leaf.
  (* CLOCK_BUFFER_TYPE = "NONE", equivalent_register_removal = "no", shreg_extract = "no",
     keep = "true" *)
  logic local_rst_n_q;

  // 1-stage local shadow register on i_pf_ctrl_valid and used clear/header bits [9,3:0].
  logic       pf_ctrl_valid_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [3:0] pf_ctrl_hdr_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic       pf_ctrl_run_clr_q;

  logic is_cfg_beat_a;
  logic is_cfg_beat_b;
  logic is_run_beat;
  logic soft_clear_pulse;

  // Low-half capture register (half=0 held 1 cycle until half=1 forms a 256-bit word).
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [127:0] lo_half_q;

  // RMW read alignment pipeline (2-cycle BRAM DOA_REG=1) and 4 separate scalar S2 CE leaves.
  logic         rmw_rd_s1_valid_q;
  logic         rmw_rd_s2_valid_q;
  (* equivalent_register_removal = "no", shreg_extract = "no" *)
  logic         rmw_rd_s2_v_a_q;
  (* equivalent_register_removal = "no", shreg_extract = "no" *)
  logic         rmw_rd_s2_v_b_q;
  (* equivalent_register_removal = "no", shreg_extract = "no" *)
  logic         rmw_rd_s2_v_c_q;
  (* equivalent_register_removal = "no", shreg_extract = "no" *)
  logic         rmw_rd_s2_v_d_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [1:0]   rmw_rd_s1_bank_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [1:0]   rmw_rd_s2_bank_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [8:0]   rmw_rd_s1_addr_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [8:0]   rmw_rd_s2_addr_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [255:0] rmw_rd_s1_new_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [255:0] rmw_rd_s2_new_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic         rmw_rd_s1_last_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic         rmw_rd_s2_last_q;

  // Registered operand outputs driving u_rmw_add8 (8-cycle airtllm_fp32_add_p8, SRL16E+FDRE meta).
  (* shreg_extract = "no" *)
  logic                   rmw_add_d0_valid_q;
  (* shreg_extract = "no" *)
  logic [RMW_ADD_LAT-1:0] rmw_add_vld_sr_q;
  (* shreg_extract = "no" *)
  logic                   rmw_add_vld_out_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [255:0] rmw_a_vec_out_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [255:0] rmw_b_vec_out_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [1:0]   rmw_add_bank_d0_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [8:0]   rmw_add_addr_d0_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic         rmw_add_last_d0_q;
  (* srl_style = "srl_reg", direct_reset = "no", extract_reset = "no" *)
  logic [1:0]   rmw_add_bank_srl_q [0:RMW_ADD_LAT-2];
  (* srl_style = "srl_reg", direct_reset = "no", extract_reset = "no" *)
  logic [8:0]   rmw_add_addr_srl_q [0:RMW_ADD_LAT-2];
  (* srl_style = "srl_reg", direct_reset = "no", extract_reset = "no" *)
  logic [RMW_ADD_LAT-2:0] rmw_add_last_srl_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [1:0]   rmw_add_bank_out_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [8:0]   rmw_add_addr_out_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic         rmw_add_last_out_q;

  // External 2-cycle read-valid and bank/lane select pipelines (aligned to DOA_REG=1).
  logic         fu_rd_s1_valid_q;
  logic         fu_rd_s2_valid_q;
  logic         fa2_rd_s1_valid_q;
  logic         fa2_rd_s2_valid_q;
  logic         drain_rd_s1_valid_q;
  logic         drain_rd_s2_valid_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [1:0]   rd_bank_s1_q;
  (* shreg_extract = "no", direct_reset = "no", extract_reset = "no" *)
  logic [1:0]   rd_bank_s2_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [1:0]   rd_lane_s1_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [1:0]   rd_lane_s2_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic         rd_half_s1_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic         rd_half_s2_q;

  // 1-stage registered BRAM36 write pipeline isolating all 12 RAMB36E2 write ports.
  logic         wr_en_q;
  (* shreg_extract = "no" *)
  logic [2:0]   wr_bank_en_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [8:0]   wr_addr_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [255:0] wr_data_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic         wr_op_last_q;

  // Status registers.
  logic         row_store_done_q;
  logic         row_buf_busy_q;
  logic         row_buf_err_q;

  // Address decode, 2:1 write-port mux, read-port mux, and 3:1 bank / 4:1 lane output mux nets.
  logic [2:0]   deq_eff_row;
  logic [1:0]   deq_bank;
  logic [8:0]   deq_addr;
  logic         deq_half0_en;
  logic         deq_half1_fire;
  logic         deq_direct_wr;
  logic         rmw_wb_fire;
  logic         wr_collision_err;
  logic         rmw_rd_req;
  logic [255:0] rmw_rd_new_data;

  logic         wr_en_mux;
  logic [1:0]   wr_bank_mux;
  logic [8:0]   wr_addr_mux;
  logic [255:0] wr_data_mux;
  logic         wr_op_last_mux;
  logic [2:0]   wr_bank_en;

  logic [8:0]   rd_addr_mux;
  logic [1:0]   rd_bank_d;
  logic [1:0]   rd_lane_d;
  logic         rd_half_d;

  logic [255:0] bank_rd_s2_vec [0:2];
  logic [255:0] sel_bank_s2_vec;
  logic [63:0]  sel_lane_s2_word;
  logic [127:0] sel_half_s2_word;
  logic         rmw_pipe_active;

  /* verilator lint_off UNUSEDSIGNAL */
  logic unused_sig_sink;
  assign unused_sig_sink = (^i_pf_ctrl_word[63:10]) ^ (^i_pf_ctrl_word[8:4]);
  /* verilator lint_on UNUSEDSIGNAL */

  assign o_rmw_valid_q        = rmw_add_d0_valid_q;
  assign o_rmw_a_vec_q        = rmw_a_vec_out_q;
  assign o_rmw_b_vec_q        = rmw_b_vec_out_q;
  assign o_fu_row_rd_valid_q  = fu_rd_s2_valid_q;
  assign o_fu_row_rd_data_q   = sel_lane_s2_word;
  assign o_fa2_row_rd_valid_q = fa2_rd_s2_valid_q;
  assign o_fa2_row_rd_data_q  = sel_lane_s2_word;
  assign o_drain_rd_valid_q   = drain_rd_s2_valid_q;
  assign o_drain_rd_data_q    = sel_half_s2_word;
  assign o_row_store_done_q   = row_store_done_q;
  assign o_row_buf_busy_q     = row_buf_busy_q;
  assign o_row_buf_err_q      = row_buf_err_q;

  // Stage-2 local reset FF.
  // rtl-quality: allow sequential-block-without-reset -- Stage-2 local reset pipeline FF
  always_ff @(posedge i_clk) begin
    local_rst_n_q <= i_rst_n;
  end

  // Local 1-stage shadow register on i_pf_ctrl_valid / i_pf_ctrl_word.
  always_ff @(posedge i_clk) begin
    if (!local_rst_n_q) begin
      pf_ctrl_valid_q <= 1'b0;
    end else begin
      pf_ctrl_valid_q <= i_pf_ctrl_valid;
    end
  end

  // rtl-quality: allow sequential-block-without-reset -- valid-gated shadow config bits
  always_ff @(posedge i_clk) begin
    if (i_pf_ctrl_valid) begin
      pf_ctrl_hdr_q     <= i_pf_ctrl_word[3:0];
      pf_ctrl_run_clr_q <= i_pf_ctrl_word[9];
    end
  end

  assign is_cfg_beat_a    = pf_ctrl_valid_q && (pf_ctrl_hdr_q[2:0] == CFG_BEAT_ZERO);
  assign is_cfg_beat_b    = pf_ctrl_valid_q && (pf_ctrl_hdr_q[2:0] == CFG_BEAT_ONE);
  assign is_run_beat      = pf_ctrl_valid_q && (pf_ctrl_hdr_q[1:0] == RUN_BEAT_HDR);
  assign soft_clear_pulse = (is_cfg_beat_a && pf_ctrl_hdr_q[3]) ||
      (is_cfg_beat_b && pf_ctrl_hdr_q[3]) || (is_run_beat && pf_ctrl_run_clr_q);

  // Decode single monotonic stream and >2048 column overflow mapping (row_slot + 3).
  assign deq_half0_en     = i_deq_valid && (!i_deq_half);
  assign deq_half1_fire   = i_deq_valid && i_deq_half;
  assign deq_direct_wr    = deq_half1_fire && (!i_deq_rmw);
  assign rmw_wb_fire      = rmw_add_vld_sr_q[RMW_ADD_LAT-1];
  assign wr_collision_err = rmw_wb_fire && deq_direct_wr;

  assign deq_eff_row      = i_deq_word[8] ? (i_deq_row + 3'd3) : i_deq_row;
  assign deq_bank         = deq_eff_row[2:1];
  assign deq_addr         = {deq_eff_row[0], i_deq_word[7:0]};

  // RMW BRAM read request on half=1 (single 256-bit word every >= 2 cycles).
  assign rmw_rd_req       = deq_half1_fire && i_deq_rmw;
  assign rmw_rd_new_data  = {i_deq_data, lo_half_q};

  // Collapsed 2:1 single-write-port mux (RMW writeback vs direct 256-bit store).
  always_comb begin
    wr_en_mux      = 1'b0;
    wr_bank_mux    = 2'd0;
    wr_addr_mux    = 9'd0;
    wr_op_last_mux = 1'b0;

    if (rmw_wb_fire) begin
      wr_en_mux      = 1'b1;
      wr_bank_mux    = rmw_add_bank_out_q;
      wr_addr_mux    = rmw_add_addr_out_q;
      wr_op_last_mux = rmw_add_last_out_q;
    end else if (deq_direct_wr) begin
      wr_en_mux      = 1'b1;
      wr_bank_mux    = deq_bank;
      wr_addr_mux    = deq_addr;
      wr_op_last_mux = i_deq_op_last;
    end

    // 256-bit 2:1 write-data mux (1 LUT3/bit).
    wr_data_mux = rmw_add_vld_out_q ? i_rmw_sum_vec : {i_deq_data, lo_half_q};

    for (int b = 0; b < 3; b++) begin
      wr_bank_en[b] = wr_en_mux && (wr_bank_mux == b[1:0]);
    end
  end

  // Unified SDP BRAM read port arbitration (RMW > drain > fu > fa2).
  always_comb begin
    rd_addr_mux = 9'd0;
    rd_bank_d   = 2'd0;
    rd_lane_d   = 2'd0;
    rd_half_d   = 1'b0;

    if (rmw_rd_req) begin
      rd_addr_mux = deq_addr;
      rd_bank_d   = deq_bank;
    end else if (i_drain_rd_en) begin
      rd_addr_mux = {i_drain_rd_addr[9], i_drain_rd_addr[8:1]};
      rd_bank_d   = i_drain_rd_addr[11:10];
      rd_half_d   = i_drain_rd_addr[0];
    end else if (i_fu_row_rd_en) begin
      rd_addr_mux = {i_fu_row_rd_addr[10], i_fu_row_rd_addr[9:2]};
      rd_bank_d   = i_fu_row_rd_addr[12:11];
      rd_lane_d   = i_fu_row_rd_addr[1:0];
    end else if (i_fa2_row_rd_en) begin
      rd_addr_mux = {i_fa2_row_rd_addr[10], i_fa2_row_rd_addr[9:2]};
      rd_bank_d   = i_fa2_row_rd_addr[12:11];
      rd_lane_d   = i_fa2_row_rd_addr[1:0];
    end
  end

  // 12 RAMB36E2 storage banks: 3 row-pair banks x 4 64-bit lanes (512 x 64b SDP, DOA_REG=1).
  genvar bank_idx;
  genvar lane_idx;
  generate
    for (bank_idx = 0; bank_idx < 3; bank_idx++) begin : gen_row_bank
      for (lane_idx = 0; lane_idx < 4; lane_idx++) begin : gen_row_lane
        (* ram_style = "block", rw_addr_collision = "no" *)
        logic [63:0] row_bram_mem [0:BRAM_DEPTH-1];

        (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
        logic [63:0] rd_s1_q;
        (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
        logic [63:0] rd_s2_q;

        // Dedicated single-write-port BRAM36 write (RSTRAM=0, registered write stage).
        // rtl-quality: allow sequential-block-without-reset -- BRAM36 SDP write port
        always_ff @(posedge i_clk) begin
          if (wr_bank_en_q[bank_idx]) begin
            row_bram_mem[wr_addr_q] <= wr_data_q[lane_idx * 64 +: 64];
          end
        end

        // Dedicated 2-cycle synchronous BRAM36 read (DOA_REG=1, RSTREG=0).
        // rtl-quality: allow sequential-block-without-reset -- BRAM36 SDP DOA_REG=1 read
        always_ff @(posedge i_clk) begin
          rd_s1_q <= row_bram_mem[rd_addr_mux];
          rd_s2_q <= rd_s1_q;
        end

        assign bank_rd_s2_vec[bank_idx][lane_idx * 64 +: 64] = rd_s2_q;
      end
    end
  endgenerate

  // 256-bit 3:1 bank mux and 4:1 / 2:1 lane mux after BRAM36 DOA_REG=1.
  always_comb begin
    case (rd_bank_s2_q)
      2'd0:    sel_bank_s2_vec = bank_rd_s2_vec[0];
      2'd1:    sel_bank_s2_vec = bank_rd_s2_vec[1];
      default: sel_bank_s2_vec = bank_rd_s2_vec[2];
    endcase

    case (rd_lane_s2_q)
      2'd0:    sel_lane_s2_word = sel_bank_s2_vec[63:0];
      2'd1:    sel_lane_s2_word = sel_bank_s2_vec[127:64];
      2'd2:    sel_lane_s2_word = sel_bank_s2_vec[191:128];
      default: sel_lane_s2_word = sel_bank_s2_vec[255:192];
    endcase

    sel_half_s2_word = rd_half_s2_q ? sel_bank_s2_vec[255:128] : sel_bank_s2_vec[127:0];
  end

  // RMW pipeline activity flag for row_buf_busy_q status.
  assign rmw_pipe_active = rmw_rd_req || rmw_rd_s1_valid_q || rmw_rd_s2_valid_q ||
      rmw_add_d0_valid_q || (|rmw_add_vld_sr_q);

  // Control-only sequential block with Stage-2 local reset and soft_clear_pulse.
  always_ff @(posedge i_clk) begin
    if (!local_rst_n_q) begin
      rmw_rd_s1_valid_q   <= 1'b0;
      rmw_rd_s2_valid_q   <= 1'b0;
      rmw_rd_s2_v_a_q     <= 1'b0;
      rmw_rd_s2_v_b_q     <= 1'b0;
      rmw_rd_s2_v_c_q     <= 1'b0;
      rmw_rd_s2_v_d_q     <= 1'b0;
      rmw_add_d0_valid_q  <= 1'b0;
      rmw_add_vld_sr_q    <= '0;
      rmw_add_vld_out_q   <= 1'b0;
      fu_rd_s1_valid_q    <= 1'b0;
      fu_rd_s2_valid_q    <= 1'b0;
      fa2_rd_s1_valid_q   <= 1'b0;
      fa2_rd_s2_valid_q   <= 1'b0;
      drain_rd_s1_valid_q <= 1'b0;
      drain_rd_s2_valid_q <= 1'b0;
      wr_en_q             <= 1'b0;
      wr_bank_en_q        <= 3'b000;
      row_store_done_q    <= 1'b0;
      row_buf_busy_q      <= 1'b0;
      row_buf_err_q       <= 1'b0;
    end else if (soft_clear_pulse) begin
      rmw_rd_s1_valid_q   <= 1'b0;
      rmw_rd_s2_valid_q   <= 1'b0;
      rmw_rd_s2_v_a_q     <= 1'b0;
      rmw_rd_s2_v_b_q     <= 1'b0;
      rmw_rd_s2_v_c_q     <= 1'b0;
      rmw_rd_s2_v_d_q     <= 1'b0;
      rmw_add_d0_valid_q  <= 1'b0;
      rmw_add_vld_sr_q    <= '0;
      rmw_add_vld_out_q   <= 1'b0;
      fu_rd_s1_valid_q    <= 1'b0;
      fu_rd_s2_valid_q    <= 1'b0;
      fa2_rd_s1_valid_q   <= 1'b0;
      fa2_rd_s2_valid_q   <= 1'b0;
      drain_rd_s1_valid_q <= 1'b0;
      drain_rd_s2_valid_q <= 1'b0;
      wr_en_q             <= 1'b0;
      wr_bank_en_q        <= 3'b000;
      row_store_done_q    <= 1'b0;
      row_buf_busy_q      <= 1'b0;
      row_buf_err_q       <= 1'b0;
    end else begin
      rmw_rd_s1_valid_q   <= rmw_rd_req;
      rmw_rd_s2_valid_q   <= rmw_rd_s1_valid_q;
      rmw_rd_s2_v_a_q     <= rmw_rd_s1_valid_q;
      rmw_rd_s2_v_b_q     <= rmw_rd_s1_valid_q;
      rmw_rd_s2_v_c_q     <= rmw_rd_s1_valid_q;
      rmw_rd_s2_v_d_q     <= rmw_rd_s1_valid_q;

      rmw_add_d0_valid_q  <= rmw_rd_s2_valid_q;
      rmw_add_vld_sr_q    <= {rmw_add_vld_sr_q[RMW_ADD_LAT-2:0], rmw_add_d0_valid_q};
      rmw_add_vld_out_q   <= rmw_add_vld_sr_q[RMW_ADD_LAT-2];

      drain_rd_s1_valid_q <= (!rmw_rd_req) && i_drain_rd_en;
      drain_rd_s2_valid_q <= drain_rd_s1_valid_q;
      fu_rd_s1_valid_q    <= (!rmw_rd_req) && (!i_drain_rd_en) && i_fu_row_rd_en;
      fu_rd_s2_valid_q    <= fu_rd_s1_valid_q;
      fa2_rd_s1_valid_q   <= (!rmw_rd_req) && (!i_drain_rd_en) && (!i_fu_row_rd_en) &&
          i_fa2_row_rd_en;
      fa2_rd_s2_valid_q   <= fa2_rd_s1_valid_q;

      wr_en_q             <= wr_en_mux;
      wr_bank_en_q        <= wr_bank_en;

      row_store_done_q    <= wr_en_q && wr_op_last_q;
      row_buf_busy_q      <= i_deq_valid || rmw_pipe_active || wr_en_q || row_store_done_q;
      if (wr_collision_err) begin
        row_buf_err_q <= 1'b1;
      end
    end
  end

  // Reset-free datapath, RMW operand, and read/write address pipeline registers (<= 128 fanout).
  // rtl-quality: allow sequential-block-without-reset -- reset-free row_buf datapath
  always_ff @(posedge i_clk) begin
    // Free-running BRAM write stage (wr_bank_en_q gates actual RAMB36E2 writes).
    wr_addr_q    <= wr_addr_mux;
    wr_data_q    <= wr_data_mux;
    wr_op_last_q <= wr_op_last_mux;

    if (deq_half0_en) begin
      lo_half_q <= i_deq_data;
    end

    // Free-running RMW S1->S2 pipeline (valid flags qualify use).
    rmw_rd_s1_bank_q <= deq_bank;
    rmw_rd_s1_addr_q <= deq_addr;
    rmw_rd_s1_new_q  <= rmw_rd_new_data;
    rmw_rd_s1_last_q <= i_deq_op_last;
    rmw_rd_s2_bank_q <= rmw_rd_s1_bank_q;
    rmw_rd_s2_addr_q <= rmw_rd_s1_addr_q;
    rmw_rd_s2_new_q  <= rmw_rd_s1_new_q;
    rmw_rd_s2_last_q <= rmw_rd_s1_last_q;

    // 4x128b separate-scalar CE-partitioned operand regs driving u_rmw_add8 (512 -> 128 FO).
    if (rmw_rd_s2_v_a_q) begin
      rmw_a_vec_out_q[127:0] <= sel_bank_s2_vec[127:0];
    end
    if (rmw_rd_s2_v_b_q) begin
      rmw_a_vec_out_q[255:128] <= sel_bank_s2_vec[255:128];
    end
    if (rmw_rd_s2_v_c_q) begin
      rmw_b_vec_out_q[127:0] <= rmw_rd_s2_new_q[127:0];
    end
    if (rmw_rd_s2_v_d_q) begin
      rmw_b_vec_out_q[255:128] <= rmw_rd_s2_new_q[255:128];
    end
    if (rmw_rd_s2_valid_q) begin
      rmw_add_bank_d0_q <= rmw_rd_s2_bank_q;
      rmw_add_addr_d0_q <= rmw_rd_s2_addr_q;
      rmw_add_last_d0_q <= rmw_rd_s2_last_q;
    end
    rmw_add_bank_srl_q[0] <= rmw_add_bank_d0_q;
    rmw_add_addr_srl_q[0] <= rmw_add_addr_d0_q;
    rmw_add_last_srl_q[0] <= rmw_add_last_d0_q;
    for (int st = 1; st <= (RMW_ADD_LAT - 2); st++) begin
      rmw_add_bank_srl_q[st] <= rmw_add_bank_srl_q[st - 1];
      rmw_add_addr_srl_q[st] <= rmw_add_addr_srl_q[st - 1];
      rmw_add_last_srl_q[st] <= rmw_add_last_srl_q[st - 1];
    end
    rmw_add_bank_out_q <= rmw_add_bank_srl_q[RMW_ADD_LAT - 2];
    rmw_add_addr_out_q <= rmw_add_addr_srl_q[RMW_ADD_LAT - 2];
    rmw_add_last_out_q <= rmw_add_last_srl_q[RMW_ADD_LAT - 2];

    rd_bank_s1_q <= rd_bank_d;
    rd_bank_s2_q <= rd_bank_s1_q;
    rd_lane_s1_q    <= rd_lane_d;
    rd_lane_s2_q    <= rd_lane_s1_q;
    rd_half_s1_q    <= rd_half_d;
    rd_half_s2_q    <= rd_half_s1_q;
  end
endmodule
