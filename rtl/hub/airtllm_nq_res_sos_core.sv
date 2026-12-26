// Stage-1 NormQuant behavioral core: 16U res_buf RMW, 8-way interleaved SoS, 3-stage tree.
// RTL_STRUCTURE: behavioral
// RTL_CHILD_INSTANCE_SITES: 0
module airtllm_nq_res_sos_core (
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic         i_clk,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic         i_rst_n,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         i_hub_cfg_valid,
  /* verilator lint_off UNUSEDSIGNAL */
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic [127:0] i_hub_cfg_word,
  /* verilator lint_on UNUSEDSIGNAL */
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         o_s1_busy_q,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         o_s1_err_q,
  // 3:1 entry streams: AllReduce, PS-Emb, MoE-drain
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         s_axis_ar_in_tvalid,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         s_axis_ar_in_tready,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic [127:0] s_axis_ar_in_tdata,
  /* verilator lint_off UNUSEDSIGNAL */
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic [3:0]   s_axis_ar_in_tuser,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         s_axis_ar_in_tlast,
  /* verilator lint_on UNUSEDSIGNAL */
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         s_axis_emb_in_tvalid,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         s_axis_emb_in_tready,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic [127:0] s_axis_emb_in_tdata,
  /* verilator lint_off UNUSEDSIGNAL */
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic [3:0]   s_axis_emb_in_tuser,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         s_axis_emb_in_tlast,
  /* verilator lint_on UNUSEDSIGNAL */
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         s_axis_moe_drain_tvalid,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         s_axis_moe_drain_tready,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic [127:0] s_axis_moe_drain_tdata,
  /* verilator lint_off UNUSEDSIGNAL */
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic [3:0]   s_axis_moe_drain_tuser,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         s_axis_moe_drain_tlast,
  /* verilator lint_on UNUSEDSIGNAL */
  // Stage-2 SoS handshake & bank release
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         o_sos_valid_q,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         i_sos_ready,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [31:0]  o_sos_fp32_q,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [5:0]   o_sos_row_idx_q,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         o_sos_bank_q,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         i_h_bank_done,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         i_h_rd_bank,
  // Registered 16U res_buf URAM interface
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         o_uram_wr_en_q,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [14:0]  o_uram_wr_addr_q,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [127:0] o_uram_wr_data_q,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         o_uram_rd_en_q,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [14:0]  o_uram_rd_addr_q,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         i_uram_rd_valid,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic [127:0] i_uram_rd_data,
  // Registered 4-BRAM ping-pong h_buf write interface
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         o_hbuf_wr_en_q,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [8:0]   o_hbuf_wr_addr_q,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [255:0] o_hbuf_wr_data_q,
  // Operator interface to u_s1_ops (registered operand boundaries)
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         o_res_valid_q,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [127:0] o_res_a_q,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [127:0] o_res_b_q,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         i_res_valid_q,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic [127:0] i_res_sum_q,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         o_sq_valid_q,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [127:0] o_sq_h_q,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         i_sq_valid_q,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         o_acc_valid,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [127:0] o_acc_prev,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         i_acc_valid_q,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic [127:0] i_acc_sum_q,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         o_tree_valid_q,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [31:0]  o_tree_a_q,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [31:0]  o_tree_b_q,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         i_tree_valid_q,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic [31:0]  i_tree_sum_q
);
  localparam bit [1:0] SRC_AR        = 2'd0;
  localparam bit [1:0] SRC_EMB       = 2'd1;
  localparam bit [1:0] SRC_MOE_DRAIN = 2'd2;
  localparam bit [1:0] SRC_RES_BUF   = 2'd3;
  localparam bit [4:0] PF_DEPTH_U5   = 5'd16;

  typedef enum logic [4:0] {
    S_IDLE       = 5'b00001,
    S_INGEST_II1 = 5'b00010,
    S_EMIT_ROW   = 5'b00100,
    S_WAIT_ACK   = 5'b01000,
    S_ERR        = 5'b10000
  } nq_s1_state_e;

  // Expand BF16 to DAZ-flushed IEEE-754 FP32.
  function automatic logic [31:0] bf16_to_fp32_daz(
    input logic [15:0] bf16_val
  );
    begin
      if (bf16_val[14:7] == 8'h00) begin
        bf16_to_fp32_daz = {bf16_val[15], 31'd0};
      end else begin
        bf16_to_fp32_daz = {bf16_val, 16'h0000};
      end
    end
  endfunction

  // Expand 4xBF16 (64b) to 4xFP32 (128b) with DAZ flush.
  function automatic logic [127:0] bf16x4_to_fp32x4(
    input logic [63:0] bf16_quad
  );
    begin
      bf16x4_to_fp32x4 = {
        bf16_to_fp32_daz(bf16_quad[63:48]),
        bf16_to_fp32_daz(bf16_quad[47:32]),
        bf16_to_fp32_daz(bf16_quad[31:16]),
        bf16_to_fp32_daz(bf16_quad[15:0])
      };
    end
  endfunction

  // Stage-2 local synchronous reset register.
  (* CLOCK_BUFFER_TYPE = "NONE", equivalent_register_removal = "no",
     shreg_extract = "no", keep = "true" *)
  logic local_rst_n_q;

  // Control FSM and active op configuration registers.
  logic         rst_released_q;
  (* fsm_encoding = "one_hot" *)
  nq_s1_state_e state_q;
  logic         s1_err_q;
  logic         s1_busy_q;
  (* direct_reset = "no", extract_reset = "no" *)
  logic         cfg_res_add_q;
  (* direct_reset = "no", extract_reset = "no" *)
  logic         cfg_emb_bf16_q;
  (* direct_reset = "no", extract_reset = "no" *)
  logic         cfg_store_only_q;
  (* direct_reset = "no", extract_reset = "no" *)
  logic [1:0]   cfg_src_sel_q;
  (* direct_reset = "no", extract_reset = "no" *)
  logic [5:0]   cfg_rows_m1_q;
  (* direct_reset = "no", extract_reset = "no" *)
  logic [8:0]   cfg_beats_m1_q;

  // Row/beat ingestion counters, BF16 unpack state, and h_buf ping-pong ownership.
  logic [5:0]   in_row_q;
  logic [8:0]   in_beat_q;
  logic         in_done_q;
  logic         in_bank_q;
  logic [1:0]   bank_busy_q;
  logic         emb_hi_pend_q;
  (* direct_reset = "no", extract_reset = "no" *)
  logic [63:0]  emb_hi_bf16_q;

  // 16-entry URAM prefetcher FIFO (distributed LUTRAM, direct async read into in_pipe FF).
  (* ram_style = "distributed" *)
  logic [127:0] res_pf_mem [0:15];
  logic [4:0]   pf_credit_q;
  logic [3:0]   pf_wr_ptr_q;
  logic [3:0]   pf_rd_ptr_q;
  logic [4:0]   pf_cnt_q;
  logic [5:0]   pf_row_q;
  logic [8:0]   pf_beat_q;
  logic         pf_done_q;
  logic         pf_active_q;
  logic         uram_rd_en_q;
  (* direct_reset = "no", extract_reset = "no" *)
  logic [14:0]  uram_rd_addr_q;

  // 1-stage input pipeline decoupling 3-source mux + BF16 unpack + pf read from res_add/h_stage.
  logic         in_pipe_valid_q;
  (* direct_reset = "no", extract_reset = "no" *)
  logic [127:0] in_pipe_data_q;
  (* direct_reset = "no", extract_reset = "no" *)
  logic [127:0] in_pipe_pf_q;
  (* direct_reset = "no", extract_reset = "no" *)
  logic         in_pipe_bank_q;
  (* direct_reset = "no", extract_reset = "no" *)
  logic [5:0]   in_pipe_row_q;
  (* direct_reset = "no", extract_reset = "no" *)
  logic [8:0]   in_pipe_beat_q;

  // Registered URAM write port and residual-add 9-cycle sideband pipe (1c reg + 8c add_p8).
  logic         uram_wr_en_q;
  (* direct_reset = "no", extract_reset = "no" *)
  logic [14:0]  uram_wr_addr_q;
  (* direct_reset = "no", extract_reset = "no" *)
  logic [127:0] uram_wr_data_q;
  logic         res_valid_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [127:0] res_a_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [127:0] res_b_q;
  (* direct_reset = "no", extract_reset = "no", srl_style = "srl_reg" *)
  logic [15:0]  res_sb_srl_q [0:7];
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [15:0]  res_sb_out_q;
  logic [3:0]   res_inflight_q;

  // Registered h_buf packer (4xFP32 -> 8xFP32) and sq_mul operand isolation FF.
  (* direct_reset = "no", extract_reset = "no" *)
  logic [127:0] hbuf_lo_q;
  logic         hbuf_wr_en_q;
  (* direct_reset = "no", extract_reset = "no" *)
  logic [8:0]   hbuf_wr_addr_q;
  (* direct_reset = "no", extract_reset = "no" *)
  logic [255:0] hbuf_wr_data_q;

  logic         sq_valid_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [127:0] sq_h_q;

  // 8-way interleaved SoS tracking across sq_mul (2c) -> acc_add (2c) -> 1-adder tree (12c).
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [15:0]  sq_sb_pipe_q [0:2];
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [15:0]  acc_sb_pipe_q [0:1];
  (* direct_reset = "no", extract_reset = "no" *)
  logic [127:0] acc_even_q;
  (* direct_reset = "no", extract_reset = "no" *)
  logic [127:0] acc_odd_q;
  (* direct_reset = "no", extract_reset = "no" *)
  logic [127:0] tree_even_q;
  (* direct_reset = "no", extract_reset = "no" *)
  logic [127:0] tree_odd_q;
  logic [3:0]   tree_step_q;
  (* direct_reset = "no", extract_reset = "no" *)
  logic [31:0]  tree_s01_q;
  (* direct_reset = "no", extract_reset = "no" *)
  logic [31:0]  tree_s45_q;
  (* direct_reset = "no", extract_reset = "no" *)
  logic [31:0]  tree_s03_q;
  (* direct_reset = "no", extract_reset = "no" *)
  logic [6:0]   tree_meta_q;
  logic [3:0]   sos_inflight_q;

  // Registered shared tree adder operand FFs (zero comb mux on u_tree_add).
  logic         tree_valid_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [31:0]  tree_a_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [31:0]  tree_b_q;

  // 2-entry SoS output skid (matches 2 ping-pong h_buf banks; zero SoS drop).
  logic         sos_valid_q;
  (* direct_reset = "no", extract_reset = "no" *)
  logic [31:0]  sos_fp32_q;
  (* direct_reset = "no", extract_reset = "no" *)
  logic [5:0]   sos_row_idx_q;
  (* direct_reset = "no", extract_reset = "no" *)
  logic         sos_bank_q;
  logic         sos_pend_valid_q;
  (* direct_reset = "no", extract_reset = "no" *)
  logic [31:0]  sos_pend_fp32_q;
  (* direct_reset = "no", extract_reset = "no" *)
  logic [5:0]   sos_pend_row_q;
  (* direct_reset = "no", extract_reset = "no" *)
  logic         sos_pend_bank_q;

  // Combinational decode wires.
  logic         cfg_soft_clr;
  logic [4:0]   cfg_in_opcode;
  logic         cfg_in_store_only;
  logic         cfg_starts_s1;
  logic [7:0]   cfg_in_batch_m;
  logic [5:0]   cfg_in_rows_m1;
  logic [9:0]   cfg_in_k_beats;
  logic [8:0]   cfg_in_beats_m1;
  logic         need_pf;
  logic         pf_issue;
  logic [127:0] pf_rd_word;
  logic         pf_has_data;
  logic         bank_ready_for_in;
  logic         ext_in_valid;
  logic [127:0] ext_in_data;
  logic         in_is_res_only;
  logic         in_can_accept;
  logic         in_beat_fire;
  logic         ext_hs_fire;
  logic [127:0] in_fp32_word;
  logic         pf_pop;
  logic         h_stage_valid;
  logic [127:0] h_stage_data;
  logic [5:0]   h_stage_row;
  logic [8:0]   h_stage_beat;
  logic         h_stage_bank;
  logic         h_stage_wr_uram;
  logic         sq_in_parity;
  logic         sq_in_first_pair;
  logic         acc_out_parity;
  logic [8:0]   acc_out_beat;
  logic         acc_out_last_even;
  logic         acc_out_last_odd;
  logic [127:0] acc_prev_mux;
  logic         tree_sos_valid;
  logic         sos_take_out;
  logic         s1_all_drained;

  // Stage-2 local synchronous reset register.
  // rtl-quality: allow sequential-block-without-reset -- Stage-2 synchronous reset register
  always_ff @(posedge i_clk) begin
    local_rst_n_q <= i_rst_n;
  end

  assign cfg_soft_clr      = i_hub_cfg_valid && i_hub_cfg_word[19];
  assign cfg_in_opcode     = i_hub_cfg_word[4:0];
  assign cfg_in_store_only = i_hub_cfg_word[14];
  assign cfg_starts_s1     = i_hub_cfg_valid && (!cfg_soft_clr) &&
      ((cfg_in_opcode == airtllm_pkg::OP_RMSNORM_QUANT) ||
       (cfg_in_opcode == airtllm_pkg::OP_EMB_LOOKUP) ||
       cfg_in_store_only);

  assign cfg_in_batch_m = (i_hub_cfg_word[37:30] == 8'd0) ? 8'd1 : i_hub_cfg_word[37:30];
  assign cfg_in_rows_m1 = (cfg_in_batch_m > 8'd64) ? 6'd63 : 6'(cfg_in_batch_m - 8'd1);
  assign cfg_in_k_beats  = i_hub_cfg_word[49:40];
  assign cfg_in_beats_m1 = (cfg_in_k_beats == 10'd0) ? 9'd15 : 9'(cfg_in_k_beats - 10'd1);

  // URAM prefetch decision (needed for SRC_RES_BUF or any res_add==1 op).
  assign need_pf     = (cfg_src_sel_q == SRC_RES_BUF) || cfg_res_add_q;
  assign pf_issue    = (state_q == S_INGEST_II1) && pf_active_q && (!pf_done_q) &&
      (pf_credit_q != 5'd0);
  assign pf_rd_word  = res_pf_mem[pf_rd_ptr_q];
  assign pf_has_data = (pf_cnt_q != 5'd0);

  // External input mux (SRC_AR, SRC_EMB, SRC_MOE_DRAIN).
  always_comb begin
    case (cfg_src_sel_q)
      SRC_AR: begin
        ext_in_valid = s_axis_ar_in_tvalid;
        ext_in_data  = s_axis_ar_in_tdata;
      end
      SRC_EMB: begin
        ext_in_valid = s_axis_emb_in_tvalid;
        ext_in_data  = s_axis_emb_in_tdata;
      end
      SRC_MOE_DRAIN: begin
        ext_in_valid = s_axis_moe_drain_tvalid;
        ext_in_data  = s_axis_moe_drain_tdata;
      end
      default: begin
        ext_in_valid = 1'b0;
        ext_in_data  = 128'd0;
      end
    endcase
  end

  assign in_is_res_only = (cfg_src_sel_q == SRC_RES_BUF);
  assign bank_ready_for_in = cfg_store_only_q || (in_beat_q != 9'd0) || (!bank_busy_q[in_bank_q]);
  assign in_can_accept = rst_released_q && (state_q == S_INGEST_II1) && (!in_done_q) &&
      bank_ready_for_in && ((!need_pf) || pf_has_data);

  assign in_beat_fire = in_can_accept &&
      (in_is_res_only ? 1'b1 : (emb_hi_pend_q ? 1'b1 : ext_in_valid));
  assign ext_hs_fire  = in_can_accept && (!in_is_res_only) && (!emb_hi_pend_q) && ext_in_valid;
  assign pf_pop       = in_beat_fire && need_pf;

  // Strictly deassert all external tready in SRC_RES_BUF mode or when unpacking BF16 hi half.
  assign s_axis_ar_in_tready = in_can_accept && (cfg_src_sel_q == SRC_AR) && (!emb_hi_pend_q);
  assign s_axis_emb_in_tready = in_can_accept && (cfg_src_sel_q == SRC_EMB) && (!emb_hi_pend_q);
  assign s_axis_moe_drain_tready = in_can_accept && (cfg_src_sel_q == SRC_MOE_DRAIN) &&
      (!emb_hi_pend_q);

  // Convert input beat to 4xFP32 (handles BF16 8->2x4 unpack when cfg_emb_bf16_q==1).
  always_comb begin
    if (in_is_res_only) begin
      in_fp32_word = pf_rd_word;
    end else if (cfg_emb_bf16_q && (cfg_src_sel_q == SRC_EMB)) begin
      in_fp32_word = emb_hi_pend_q ? bf16x4_to_fp32x4(emb_hi_bf16_q)
                                   : bf16x4_to_fp32x4(ext_in_data[63:0]);
    end else begin
      in_fp32_word = ext_in_data;
    end
  end

  // Unified post-residual h beat feeding u_res_uram write and sq_mul input FF.
  always_comb begin
    if (cfg_res_add_q && (!in_is_res_only)) begin
      h_stage_valid   = i_res_valid_q;
      h_stage_data    = i_res_sum_q;
      h_stage_bank    = res_sb_out_q[15];
      h_stage_row     = res_sb_out_q[14:9];
      h_stage_beat    = res_sb_out_q[8:0];
      h_stage_wr_uram = i_res_valid_q;
    end else begin
      h_stage_valid   = in_pipe_valid_q;
      h_stage_data    = in_pipe_data_q;
      h_stage_bank    = in_pipe_bank_q;
      h_stage_row     = in_pipe_row_q;
      h_stage_beat    = in_pipe_beat_q;
      h_stage_wr_uram = in_pipe_valid_q && (!in_is_res_only);
    end
  end

  // 8-way interleaved SoS accumulator 2-cycle bypass (strictly Golden Rule 1 acc[k mod 8]).
  assign sq_in_parity     = sq_sb_pipe_q[2][0];
  assign sq_in_first_pair = (sq_sb_pipe_q[2][8:1] == 8'd0);
  assign acc_out_beat     = acc_sb_pipe_q[1][8:0];
  assign acc_out_parity   = acc_out_beat[0];
  assign acc_out_last_even = i_acc_valid_q && (acc_out_beat == (cfg_beats_m1_q - 9'd1));
  assign acc_out_last_odd  = i_acc_valid_q && (acc_out_beat == cfg_beats_m1_q);

  always_comb begin
    if (sq_in_first_pair) begin
      acc_prev_mux = 128'd0;
    end else if (i_acc_valid_q && (acc_out_parity == sq_in_parity)) begin
      acc_prev_mux = i_acc_sum_q;
    end else begin
      acc_prev_mux = sq_in_parity ? acc_odd_q : acc_even_q;
    end
  end

  assign o_acc_valid = i_sq_valid_q;
  // rtl-quality: allow unregistered-op-input -- 2-cycle II=1 acc[k mod 8] bypass from u_acc_add FF
  assign o_acc_prev  = acc_prev_mux;

  assign tree_sos_valid = (tree_step_q == 4'd12) && i_tree_valid_q;
  assign sos_take_out   = (!sos_valid_q) || i_sos_ready;
  assign s1_all_drained = in_done_q && (!in_pipe_valid_q) && (res_inflight_q == 4'd0) &&
      (!uram_wr_en_q) && (!hbuf_wr_en_q) &&
      (cfg_store_only_q ||
       ((sos_inflight_q == 4'd0) && (!sos_valid_q) && (!sos_pend_valid_q) &&
        (bank_busy_q == 2'b00)));

  // Stage-1 control FSM, counters, bank ownership, and output handshakes (Stage-2 local reset).
  always_ff @(posedge i_clk) begin
    if (!local_rst_n_q) begin
      rst_released_q   <= 1'b0;
      state_q          <= S_IDLE;
      s1_err_q         <= 1'b0;
      s1_busy_q        <= 1'b0;
      in_row_q         <= 6'd0;
      in_beat_q        <= 9'd0;
      in_done_q        <= 1'b0;
      in_bank_q        <= 1'b0;
      bank_busy_q      <= 2'b00;
      emb_hi_pend_q    <= 1'b0;
      pf_credit_q      <= PF_DEPTH_U5;
      pf_wr_ptr_q      <= 4'd0;
      pf_rd_ptr_q      <= 4'd0;
      pf_cnt_q         <= 5'd0;
      pf_row_q         <= 6'd0;
      pf_beat_q        <= 9'd0;
      pf_done_q        <= 1'b0;
      pf_active_q      <= 1'b0;
      uram_rd_en_q     <= 1'b0;
      in_pipe_valid_q  <= 1'b0;
      uram_wr_en_q     <= 1'b0;
      res_valid_q      <= 1'b0;
      res_inflight_q   <= 4'd0;
      hbuf_wr_en_q     <= 1'b0;
      sq_valid_q       <= 1'b0;
      tree_step_q      <= 4'd0;
      tree_valid_q     <= 1'b0;
      sos_inflight_q   <= 4'd0;
      sos_valid_q      <= 1'b0;
      sos_pend_valid_q <= 1'b0;
    end else if (cfg_soft_clr) begin
      rst_released_q   <= 1'b0;
      state_q          <= S_IDLE;
      s1_err_q         <= 1'b0;
      s1_busy_q        <= 1'b0;
      in_row_q         <= 6'd0;
      in_beat_q        <= 9'd0;
      in_done_q        <= 1'b0;
      in_bank_q        <= 1'b0;
      bank_busy_q      <= 2'b00;
      emb_hi_pend_q    <= 1'b0;
      pf_credit_q      <= PF_DEPTH_U5;
      pf_wr_ptr_q      <= 4'd0;
      pf_rd_ptr_q      <= 4'd0;
      pf_cnt_q         <= 5'd0;
      pf_row_q         <= 6'd0;
      pf_beat_q        <= 9'd0;
      pf_done_q        <= 1'b0;
      pf_active_q      <= 1'b0;
      uram_rd_en_q     <= 1'b0;
      in_pipe_valid_q  <= 1'b0;
      uram_wr_en_q     <= 1'b0;
      res_valid_q      <= 1'b0;
      res_inflight_q   <= 4'd0;
      hbuf_wr_en_q     <= 1'b0;
      sq_valid_q       <= 1'b0;
      tree_step_q      <= 4'd0;
      tree_valid_q     <= 1'b0;
      sos_inflight_q   <= 4'd0;
      sos_valid_q      <= 1'b0;
      sos_pend_valid_q <= 1'b0;
    end else begin
      rst_released_q  <= 1'b1;
      uram_rd_en_q    <= pf_issue;
      in_pipe_valid_q <= in_beat_fire;
      uram_wr_en_q    <= h_stage_wr_uram;
      res_valid_q     <= in_pipe_valid_q && cfg_res_add_q && (!in_is_res_only);
      hbuf_wr_en_q    <= sq_valid_q && sq_sb_pipe_q[0][0];
      sq_valid_q      <= h_stage_valid && (!cfg_store_only_q);

      // Bank release from Stage 2.
      if (i_h_bank_done) begin
        bank_busy_q[i_h_rd_bank] <= 1'b0;
      end

      // Residual-add inflight counter.
      case ({(in_pipe_valid_q && cfg_res_add_q && (!in_is_res_only)), i_res_valid_q})
        2'b10:   res_inflight_q <= res_inflight_q + 4'd1;
        2'b01:   res_inflight_q <= res_inflight_q - 4'd1;
        default: res_inflight_q <= res_inflight_q;
      endcase

      // SoS row inflight counter (from row last beat into sq_mul until tree_sos_valid).
      case ({(h_stage_valid && (!cfg_store_only_q) && (h_stage_beat == cfg_beats_m1_q)),
             tree_sos_valid})
        2'b10:   sos_inflight_q <= sos_inflight_q + 4'd1;
        2'b01:   sos_inflight_q <= sos_inflight_q - 4'd1;
        default: sos_inflight_q <= sos_inflight_q;
      endcase

      // URAM prefetcher pointers, credits, and count (direct async distributed LUTRAM).
      case ({pf_issue, pf_pop})
        2'b10:   pf_credit_q <= pf_credit_q - 5'd1;
        2'b01:   pf_credit_q <= pf_credit_q + 5'd1;
        default: pf_credit_q <= pf_credit_q;
      endcase

      if (i_uram_rd_valid) begin
        pf_wr_ptr_q <= pf_wr_ptr_q + 4'd1;
      end
      if (pf_pop) begin
        pf_rd_ptr_q <= pf_rd_ptr_q + 4'd1;
      end
      case ({i_uram_rd_valid, pf_pop})
        2'b10:   pf_cnt_q <= pf_cnt_q + 5'd1;
        2'b01:   pf_cnt_q <= pf_cnt_q - 5'd1;
        default: pf_cnt_q <= pf_cnt_q;
      endcase

      if (pf_issue) begin
        if (pf_beat_q == cfg_beats_m1_q) begin
          pf_beat_q <= 9'd0;
          if (pf_row_q == cfg_rows_m1_q) begin
            pf_done_q <= 1'b1;
          end else begin
            pf_row_q <= pf_row_q + 6'd1;
          end
        end else begin
          pf_beat_q <= pf_beat_q + 9'd1;
        end
      end

      // 1-adder time-shared binary tree sequencer (exact ((a0+a1)+(a2+a3)) + ((a4+a5)+(a6+a7))).
      tree_valid_q <= 1'b0;
      if (acc_out_last_odd) begin
        tree_step_q  <= 4'd1;
        tree_valid_q <= 1'b1;
      end else if (tree_step_q != 4'd0) begin
        if (tree_step_q == 4'd12) begin
          tree_step_q <= 4'd0;
        end else begin
          tree_step_q <= tree_step_q + 4'd1;
        end
        if ((tree_step_q == 4'd1) || (tree_step_q == 4'd2) || (tree_step_q == 4'd3) ||
            (tree_step_q == 4'd4) || (tree_step_q == 4'd6) || (tree_step_q == 4'd9)) begin
          tree_valid_q <= 1'b1;
        end
      end

      // 2-entry SoS output skid handshake with Stage 2.
      if (tree_sos_valid) begin
        if (sos_take_out && (!sos_pend_valid_q)) begin
          sos_valid_q <= 1'b1;
        end else if (sos_take_out && sos_pend_valid_q) begin
          sos_valid_q      <= 1'b1;
          sos_pend_valid_q <= 1'b1;
        end else begin
          sos_pend_valid_q <= 1'b1;
        end
      end else if (sos_valid_q && i_sos_ready) begin
        if (sos_pend_valid_q) begin
          sos_valid_q      <= 1'b1;
          sos_pend_valid_q <= 1'b0;
        end else begin
          sos_valid_q <= 1'b0;
        end
      end

      // Main 5-state one-hot FSM.
      if (cfg_starts_s1) begin
        in_row_q         <= 6'd0;
        in_beat_q        <= 9'd0;
        in_done_q        <= 1'b0;
        in_bank_q        <= 1'b0;
        emb_hi_pend_q    <= 1'b0;
        pf_credit_q      <= PF_DEPTH_U5;
        pf_wr_ptr_q      <= 4'd0;
        pf_rd_ptr_q      <= 4'd0;
        pf_cnt_q         <= 5'd0;
        pf_row_q         <= 6'd0;
        pf_beat_q        <= 9'd0;
        pf_done_q        <= 1'b0;
        pf_active_q      <= (i_hub_cfg_word[21:20] == SRC_RES_BUF) || i_hub_cfg_word[12];
        s1_busy_q        <= 1'b1;
        s1_err_q         <= 1'b0;
        state_q          <= S_INGEST_II1;
      end else begin
        case (state_q)
          S_IDLE: begin
            s1_busy_q <= (bank_busy_q != 2'b00) || sos_valid_q || sos_pend_valid_q ||
                (sos_inflight_q != 4'd0) || (res_inflight_q != 4'd0) || in_pipe_valid_q ||
                uram_wr_en_q || hbuf_wr_en_q;
          end

          S_INGEST_II1: begin
            s1_busy_q <= 1'b1;
            if (in_beat_fire) begin
              if ((!cfg_store_only_q) && (in_beat_q == 9'd0)) begin
                bank_busy_q[in_bank_q] <= 1'b1;
              end
              if (cfg_emb_bf16_q && (cfg_src_sel_q == SRC_EMB)) begin
                emb_hi_pend_q <= !emb_hi_pend_q;
              end
              if (in_beat_q == cfg_beats_m1_q) begin
                in_beat_q <= 9'd0;
                if (!cfg_store_only_q) begin
                  in_bank_q <= !in_bank_q;
                end
                if (in_row_q == cfg_rows_m1_q) begin
                  in_done_q <= 1'b1;
                  state_q   <= cfg_store_only_q ? S_WAIT_ACK : S_EMIT_ROW;
                end else begin
                  in_row_q <= in_row_q + 6'd1;
                end
              end else begin
                in_beat_q <= in_beat_q + 9'd1;
              end
            end
          end

          S_EMIT_ROW: begin
            s1_busy_q <= 1'b1;
            if ((!in_pipe_valid_q) && (res_inflight_q == 4'd0) && (sos_inflight_q == 4'd0) &&
                (!sos_valid_q) && (!sos_pend_valid_q)) begin
              state_q <= S_WAIT_ACK;
            end
          end

          S_WAIT_ACK: begin
            if (s1_all_drained) begin
              pf_active_q <= 1'b0;
              s1_busy_q   <= 1'b0;
              state_q     <= S_IDLE;
            end else begin
              s1_busy_q <= 1'b1;
            end
          end

          S_ERR: begin
            s1_err_q  <= 1'b1;
            s1_busy_q <= 1'b0;
          end

          default: begin
            state_q <= S_IDLE;
          end
        endcase
      end
    end
  end

  // Isolated single-write-port 16x128b distributed LUTRAM prefetcher FIFO.
  // rtl-quality: allow sequential-block-without-reset -- distributed LUTRAM URAM prefetch FIFO
  always_ff @(posedge i_clk) begin
    if (i_uram_rd_valid) begin
      res_pf_mem[pf_wr_ptr_q] <= i_uram_rd_data;
    end
  end

  // Reset-free datapath: operand isolation FFs, sideband pipes, and tree payload registers.
  // rtl-quality: allow sequential-block-without-reset -- reset-free Stage-1 datapath pipelines
  always_ff @(posedge i_clk) begin
    if (cfg_starts_s1) begin
      cfg_res_add_q    <= i_hub_cfg_word[12];
      cfg_emb_bf16_q   <= i_hub_cfg_word[13];
      cfg_store_only_q <= cfg_in_store_only;
      cfg_src_sel_q    <= i_hub_cfg_word[21:20];
      cfg_rows_m1_q    <= cfg_in_rows_m1;
      cfg_beats_m1_q   <= cfg_in_beats_m1;
    end

    if (pf_issue) begin
      uram_rd_addr_q <= {pf_row_q, pf_beat_q};
    end

    if (ext_hs_fire && cfg_emb_bf16_q && (cfg_src_sel_q == SRC_EMB)) begin
      emb_hi_bf16_q <= ext_in_data[127:64];
    end

    // 1-stage input register decoupling 3:1/BF16/pf mux from downstream operators.
    if (in_beat_fire) begin
      in_pipe_data_q <= in_fp32_word;
      in_pipe_pf_q   <= pf_rd_word;
      in_pipe_bank_q <= in_bank_q;
      in_pipe_row_q  <= in_row_q;
      in_pipe_beat_q <= in_beat_q;
    end

    // Registered residual-add operands (pure FF->FF, zero mux on u_res_add_a..d inputs).
    if (in_pipe_valid_q && cfg_res_add_q && (!in_is_res_only)) begin
      res_a_q <= in_pipe_pf_q;
      res_b_q <= in_pipe_data_q;
    end

    res_sb_srl_q[0] <= {in_pipe_bank_q, in_pipe_row_q, in_pipe_beat_q};
    for (int stg = 1; stg < 8; stg = stg + 1) begin
      res_sb_srl_q[stg] <= res_sb_srl_q[stg - 1];
    end
    res_sb_out_q <= res_sb_srl_q[7];

    // Registered URAM write address & data.
    if (h_stage_wr_uram) begin
      uram_wr_addr_q <= {h_stage_row, h_stage_beat};
      uram_wr_data_q <= h_stage_data;
    end

    // Registered sq_mul operand FF; h_buf packer taps sq_h_q 1 cycle later (pure FF->FF).
    if (h_stage_valid && (!cfg_store_only_q)) begin
      sq_h_q <= h_stage_data;
    end
    if (sq_valid_q) begin
      if (!sq_sb_pipe_q[0][0]) begin
        hbuf_lo_q <= sq_h_q;
      end else begin
        hbuf_wr_addr_q <= {sq_sb_pipe_q[0][15], sq_sb_pipe_q[0][8:1]};
        hbuf_wr_data_q <= {sq_h_q, hbuf_lo_q};
      end
    end

    // Sideband delay pipes aligned with sq_h_q (1c) + u_sq_mul (2c) -> u_acc_add (2c).
    sq_sb_pipe_q[0] <= {h_stage_bank, h_stage_row, h_stage_beat};
    sq_sb_pipe_q[1] <= sq_sb_pipe_q[0];
    sq_sb_pipe_q[2] <= sq_sb_pipe_q[1];

    acc_sb_pipe_q[0] <= sq_sb_pipe_q[2];
    acc_sb_pipe_q[1] <= acc_sb_pipe_q[0];

    // Hold registers for 8-way interleaved SoS accumulators.
    if (i_acc_valid_q) begin
      if (!acc_out_parity) begin
        acc_even_q <= i_acc_sum_q;
      end else begin
        acc_odd_q <= i_acc_sum_q;
      end
    end

    if (acc_out_last_even) begin
      tree_even_q <= i_acc_sum_q;
    end
    if (acc_out_last_odd) begin
      tree_odd_q  <= i_acc_sum_q;
      tree_meta_q <= acc_sb_pipe_q[1][15:9];
      tree_a_q    <= tree_even_q[31:0];
      tree_b_q    <= tree_even_q[63:32];
    end else begin
      case (tree_step_q)
        4'd1: begin
          tree_a_q <= tree_even_q[95:64];
          tree_b_q <= tree_even_q[127:96];
        end
        4'd2: begin
          tree_a_q <= tree_odd_q[31:0];
          tree_b_q <= tree_odd_q[63:32];
        end
        4'd3: begin
          tree_s01_q <= i_tree_sum_q;
          tree_a_q   <= tree_odd_q[95:64];
          tree_b_q   <= tree_odd_q[127:96];
        end
        4'd4: begin
          tree_a_q <= tree_s01_q;
          tree_b_q <= i_tree_sum_q;
        end
        4'd5: begin
          tree_s45_q <= i_tree_sum_q;
        end
        4'd6: begin
          tree_a_q <= tree_s45_q;
          tree_b_q <= i_tree_sum_q;
        end
        4'd7: begin
          tree_s03_q <= i_tree_sum_q;
        end
        4'd9: begin
          tree_a_q <= tree_s03_q;
          tree_b_q <= i_tree_sum_q;
        end
        default: begin
          tree_a_q <= tree_a_q;
          tree_b_q <= tree_b_q;
        end
      endcase
    end

    // 2-entry SoS output payload skid.
    if (tree_sos_valid) begin
      if (sos_take_out && (!sos_pend_valid_q)) begin
        sos_fp32_q    <= i_tree_sum_q;
        sos_row_idx_q <= tree_meta_q[5:0];
        sos_bank_q    <= tree_meta_q[6];
      end else if (sos_take_out && sos_pend_valid_q) begin
        sos_fp32_q      <= sos_pend_fp32_q;
        sos_row_idx_q   <= sos_pend_row_q;
        sos_bank_q      <= sos_pend_bank_q;
        sos_pend_fp32_q <= i_tree_sum_q;
        sos_pend_row_q  <= tree_meta_q[5:0];
        sos_pend_bank_q <= tree_meta_q[6];
      end else begin
        sos_pend_fp32_q <= i_tree_sum_q;
        sos_pend_row_q  <= tree_meta_q[5:0];
        sos_pend_bank_q <= tree_meta_q[6];
      end
    end else if (sos_valid_q && i_sos_ready && sos_pend_valid_q) begin
      sos_fp32_q    <= sos_pend_fp32_q;
      sos_row_idx_q <= sos_pend_row_q;
      sos_bank_q    <= sos_pend_bank_q;
    end
  end

  // Pure registered outputs.
  assign o_s1_busy_q      = s1_busy_q;
  assign o_s1_err_q       = s1_err_q;
  assign o_sos_valid_q    = sos_valid_q;
  assign o_sos_fp32_q     = sos_fp32_q;
  assign o_sos_row_idx_q  = sos_row_idx_q;
  assign o_sos_bank_q     = sos_bank_q;
  assign o_uram_wr_en_q   = uram_wr_en_q;
  assign o_uram_wr_addr_q = uram_wr_addr_q;
  assign o_uram_wr_data_q = uram_wr_data_q;
  assign o_uram_rd_en_q   = uram_rd_en_q;
  assign o_uram_rd_addr_q = uram_rd_addr_q;
  assign o_hbuf_wr_en_q   = hbuf_wr_en_q;
  assign o_hbuf_wr_addr_q = hbuf_wr_addr_q;
  assign o_hbuf_wr_data_q = hbuf_wr_data_q;
  assign o_res_valid_q    = res_valid_q;
  assign o_res_a_q        = res_a_q;
  assign o_res_b_q        = res_b_q;
  assign o_sq_valid_q     = sq_valid_q;
  assign o_sq_h_q         = sq_h_q;
  assign o_tree_valid_q   = tree_valid_q;
  assign o_tree_a_q       = tree_a_q;
  assign o_tree_b_q       = tree_b_q;
endmodule
