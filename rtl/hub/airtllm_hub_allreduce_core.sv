// Behavioral AllReduce, Concat, and 3-way sorted-head Global TopK-16 merge core.
// RTL_STRUCTURE: behavioral
// RTL_CHILD_INSTANCE_SITES: 0
module airtllm_hub_allreduce_core (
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
  output logic         o_ar_tlast_idle,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         o_ch2_align_wait,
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
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         m_axis_red_out_tvalid,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         m_axis_red_out_tready,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [127:0] m_axis_red_out_tdata,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [3:0]   m_axis_red_out_tuser,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         m_axis_red_out_tlast,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         m_axis_topk_out_tvalid,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         m_axis_topk_out_tready,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [127:0] m_axis_topk_out_tdata,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         m_axis_topk_out_tlast,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         m_axis_moe_out_tvalid,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         m_axis_moe_out_tready,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [127:0] m_axis_moe_out_tdata,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [3:0]   m_axis_moe_out_tuser,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         m_axis_moe_out_tlast,
  // Registered operands and return bus to external 8x FP32 adder bank.
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         o_ar_s0_valid_q,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [127:0] o_ar_s0_ch0_q,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [127:0] o_ar_s0_ch1_q,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [127:0] o_ar_ch2_d3_q,
  /* verilator lint_off UNUSEDSIGNAL */
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic [3:0]   i_ar_bank_valid_q,
  /* verilator lint_on UNUSEDSIGNAL */
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic [127:0] i_ar_bank_sum_q
);
  localparam bit [2:0]  CH_MASK_ALL       = 3'b111;
  localparam bit [5:0]  AR_FIFO_DEPTH_U6  = 6'd32;
  localparam bit [2:0]  TOPK_LAST_BEAT    = 3'd7;
  localparam bit [3:0]  TOPK_LAST_RANK    = 4'd15;
  localparam bit [31:0] TOPK_INVALID_ID32 = 32'h0003_FFFF;
  localparam bit [31:0] FP32_SORT_ZERO    = 32'h8000_0000;
  localparam bit [31:0] FP32_SORT_NINF    = 32'h007F_FFFF;

  typedef enum logic [4:0] {
    TK_IDLE   = 5'b00001,
    TK_PRIME  = 5'b00010,
    TK_CMP01  = 5'b00100,
    TK_CMP2   = 5'b01000,
    TK_RELOAD = 5'b10000
  } tk_state_e;

  // Convert IEEE-754 FP32 (DAZ) to unsigned sortable uint32 key (-0.0 == +0.0).
  function automatic logic [31:0] fp32_to_sortable(
    input logic [31:0] fp32_val
  );
    logic [7:0] exp_val;
    begin
      exp_val = fp32_val[30:23];
      if (exp_val == 8'h00) begin
        fp32_to_sortable = FP32_SORT_ZERO;
      end else if (fp32_val[31]) begin
        fp32_to_sortable = ~fp32_val;
      end else begin
        fp32_to_sortable = {1'b1, fp32_val[30:0]};
      end
    end
  endfunction

  // Compare two TopK candidates; tie breaks toward smaller global ID.
  function automatic logic tk_cand_beats(
    input logic        a_valid,
    input logic [31:0] a_key,
    input logic [31:0] a_id,
    input logic        b_valid,
    input logic [31:0] b_key,
    input logic [31:0] b_id
  );
    begin
      if (!a_valid) begin
        tk_cand_beats = 1'b0;
      end else if (!b_valid) begin
        tk_cand_beats = 1'b1;
      end else if (a_key > b_key) begin
        tk_cand_beats = 1'b1;
      end else if ((a_key == b_key) && (a_id < b_id)) begin
        tk_cand_beats = 1'b1;
      end else begin
        tk_cand_beats = 1'b0;
      end
    end
  endfunction

  // First active channel in 3-bit mask.
  function automatic logic [1:0] first_ch_in_mask(
    input logic [2:0] mask_val
  );
    begin
      if (mask_val[0]) begin
        first_ch_in_mask = 2'd0;
      end else if (mask_val[1]) begin
        first_ch_in_mask = 2'd1;
      end else if (mask_val[2]) begin
        first_ch_in_mask = 2'd2;
      end else begin
        first_ch_in_mask = 2'd0;
      end
    end
  endfunction

  // Next active channel after cur_ch in 3-bit mask, wrapping to first active channel.
  function automatic logic [1:0] next_ch_in_mask(
    input logic [1:0] cur_ch,
    input logic [2:0] mask_val
  );
    begin
      if ((cur_ch == 2'd0) && mask_val[1]) begin
        next_ch_in_mask = 2'd1;
      end else if ((cur_ch != 2'd2) && mask_val[2]) begin
        next_ch_in_mask = 2'd2;
      end else begin
        next_ch_in_mask = first_ch_in_mask(mask_val);
      end
    end
  endfunction

  // Return 1'b1 if cur_ch is the highest enabled channel in mask_val.
  function automatic logic is_last_ch_in_mask(
    input logic [1:0] cur_ch,
    input logic [2:0] mask_val
  );
    begin
      if (cur_ch == 2'd2) begin
        is_last_ch_in_mask = mask_val[2] || (!mask_val[0]);
      end else if (cur_ch == 2'd1) begin
        is_last_ch_in_mask = !mask_val[2];
      end else begin
        is_last_ch_in_mask = mask_val[0] && (!mask_val[1]) && (!mask_val[2]);
      end
    end
  endfunction

  // Stage-2 local synchronous reset register (control FFs only).
  (* CLOCK_BUFFER_TYPE = "NONE", equivalent_register_removal = "no",
     shreg_extract = "no", keep = "true" *)
  logic local_rst_n_q;

  // Control state and local 1-stage hub_cfg shadows (all resettable control FFs use FDRE R/S pin).
  logic       rst_released_q;
  logic [1:0] cfg_reduce_mode_q;
  logic [2:0] cfg_ch_mask_q;
  logic       cfg_route_moe_q;
  logic       cfg_soft_clr_q;
  logic       tlast_seen_q;
  logic       ch2_align_wait_q;

  // AllReduce 16-cycle bank sideband, credit, and 32-entry decoupling FIFO pointers.
  logic       ar_s0_valid_q;
  logic [5:0] ar_credit_q;
  logic [4:0] ar_inflight_q;
  logic [4:0] ar_fifo_wr_ptr_q;
  logic [4:0] ar_fifo_rd_ptr_q;
  logic [5:0] ar_fifo_cnt_q;
  logic [1:0] concat_ch_q;
  // 1-stage concat pipeline decoupling 3:1 128b mux from red_out / moe_out slices.
  logic         concat_pipe_vld_q;
  (* direct_reset = "no", extract_reset = "no" *)
  logic         concat_pipe_dst_moe_q;
  (* direct_reset = "no", extract_reset = "no" *)
  logic         concat_pipe_last_q;
  (* direct_reset = "no", extract_reset = "no" *)
  logic [3:0]   concat_pipe_user_q;
  (* direct_reset = "no", extract_reset = "no" *)
  logic [127:0] concat_pipe_data_q;

  // Registered operand FFs before u_ar_fp32_bank (0 keep LUT1s; 7c SRL + FDRE CH2 delay).
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [127:0] ar_s0_ch0_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [127:0] ar_s0_ch1_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [127:0] ar_ch2_s0_q;
  (* direct_reset = "no", extract_reset = "no", srl_style = "srl_reg" *)
  logic [127:0] ar_ch2_srl_q [0:6];
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [127:0] ar_ch2_d3_q;

  // 17-stage sideband pipeline (16c SRL + 1c FDRE) aligned with ar_s0_valid_q (1c) + bank (16c).
  (* direct_reset = "no", extract_reset = "no", srl_style = "srl_reg" *)
  logic [5:0]   ar_sb_srl_q [0:15];
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [5:0]   ar_sb_out_q;

  // Single-write-port 32x134b distributed LUTRAM AllReduce decoupling FIFO (1-stage FWFT read).
  (* ram_style = "distributed" *)
  logic [133:0] ar_fifo_mem [0:31];
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [133:0] ar_rd_s1_q;
  logic         ar_rd_s1_vld_q;

  // TopK-16 capture buffers (3 isolated 8x128b distributed LUTRAM banks, 1-stage read FF).
  (* ram_style = "distributed" *)
  logic [127:0] tk_ch0_mem [0:7];
  (* ram_style = "distributed" *)
  logic [127:0] tk_ch1_mem [0:7];
  (* ram_style = "distributed" *)
  logic [127:0] tk_ch2_mem [0:7];
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [127:0] tk_rd_s1_ch0_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [127:0] tk_rd_s1_ch1_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [127:0] tk_rd_s1_ch2_q;

  // TopK-16 capture & 3-way sorted-head merge control registers (use FDRE R/S pin).
  (* fsm_encoding = "one_hot" *)
  tk_state_e  tk_state_q;
  logic [1:0] tk_prime_step_q;
  logic [2:0] tk_rx_done_q;
  logic [2:0] tk_wr_beat_ch0_q;
  logic [2:0] tk_wr_beat_ch1_q;
  logic [2:0] tk_wr_beat_ch2_q;
  logic [2:0] tk_head_valid_q;
  logic [4:0] tk_ptr_ch0_q;
  logic [4:0] tk_ptr_ch1_q;
  logic [4:0] tk_ptr_ch2_q;
  logic [3:0] tk_out_rank_q;
  logic [1:0] tk_win_ch_q;
  logic       tk_win_valid_q;

  // Reset-free TopK-16 registered head entries and even-rank pairing register.
  (* direct_reset = "no", extract_reset = "no" *)
  logic [31:0] tk_head_key_ch0_q;
  (* direct_reset = "no", extract_reset = "no" *)
  logic [31:0] tk_head_key_ch1_q;
  (* direct_reset = "no", extract_reset = "no" *)
  logic [31:0] tk_head_key_ch2_q;
  (* direct_reset = "no", extract_reset = "no" *)
  logic [31:0] tk_head_score_ch0_q;
  (* direct_reset = "no", extract_reset = "no" *)
  logic [31:0] tk_head_score_ch1_q;
  (* direct_reset = "no", extract_reset = "no" *)
  logic [31:0] tk_head_score_ch2_q;
  (* direct_reset = "no", extract_reset = "no" *)
  logic [31:0] tk_head_id_ch0_q;
  (* direct_reset = "no", extract_reset = "no" *)
  logic [31:0] tk_head_id_ch1_q;
  (* direct_reset = "no", extract_reset = "no" *)
  logic [31:0] tk_head_id_ch2_q;
  (* direct_reset = "no", extract_reset = "no" *)
  logic [63:0] tk_pair_lo_q;
  // Stage-1 CH0-vs-CH1 TopK compare registers (decouples 2-stage 3-way compare).
  (* direct_reset = "no", extract_reset = "no" *)
  logic        tk_m01_valid_q;
  (* direct_reset = "no", extract_reset = "no" *)
  logic [31:0] tk_m01_key_q;
  (* direct_reset = "no", extract_reset = "no" *)
  logic [31:0] tk_m01_score_q;
  (* direct_reset = "no", extract_reset = "no" *)
  logic [31:0] tk_m01_id_q;
  (* direct_reset = "no", extract_reset = "no" *)
  logic [1:0]  tk_m01_ch_q;

  // Registered AXIS output slices (control valid reset via FDRE R pin, payload reset-free).
  logic         red_out_valid_q;
  (* direct_reset = "no", extract_reset = "no" *)
  logic [127:0] red_out_data_q;
  (* direct_reset = "no", extract_reset = "no" *)
  logic [3:0]   red_out_user_q;
  (* direct_reset = "no", extract_reset = "no" *)
  logic         red_out_last_q;

  logic         moe_out_valid_q;
  (* direct_reset = "no", extract_reset = "no" *)
  logic [127:0] moe_out_data_q;
  (* direct_reset = "no", extract_reset = "no" *)
  logic [3:0]   moe_out_user_q;
  (* direct_reset = "no", extract_reset = "no" *)
  logic         moe_out_last_q;

  logic         topk_out_valid_q;
  (* direct_reset = "no", extract_reset = "no" *)
  logic [127:0] topk_out_data_q;
  (* direct_reset = "no", extract_reset = "no" *)
  logic         topk_out_last_q;

  // Combinational decode and handshake wires.
  logic         cfg_soft_clr;
  logic         run_enabled;
  logic         mode_is_ar;
  logic         mode_is_concat;
  logic         mode_is_topk;
  logic         ar_all_valid;
  logic         ar_can_issue;
  logic         ar_fire;
  logic         red_from_ar;
  logic         red_from_concat;
  logic         moe_from_ar;
  logic         moe_from_concat;
  logic [3:0]   ar_in_user;
  logic         ar_in_last;
  logic         ar_in_dst_moe;
  logic         ar_bank_push;
  logic [133:0] ar_fifo_rd_word;
  logic         ar_fifo_dst_moe;
  logic         ar_fifo_last;
  logic [3:0]   ar_fifo_user;
  logic [127:0] ar_fifo_data;
  logic         red_can_accept;
  logic         moe_can_accept;
  logic         topk_can_accept;
  logic         ar_rd_s1_en;
  logic         ar_rd_issue;
  logic         ar_fifo_pop;
  logic         concat_sel_valid;
  logic [127:0] concat_sel_data;
  logic [3:0]   concat_sel_user;
  logic         concat_sel_last;
  logic         concat_dst_moe;
  logic         concat_pipe_pop;
  logic         concat_can_accept;
  logic         concat_fire;
  logic         tk_ch0_fire;
  logic         tk_ch1_fire;
  logic         tk_ch2_fire;
  logic         tk_cmp_is_s2;
  logic         tk_cmp_a_vld;
  logic [31:0]  tk_cmp_a_key;
  logic [31:0]  tk_cmp_a_id;
  logic         tk_cmp_b_vld;
  logic [31:0]  tk_cmp_b_key;
  logic [31:0]  tk_cmp_b_id;
  logic         tk_a_beats_b;
  logic         tk_win_valid;
  logic [31:0]  tk_win_score;
  logic [31:0]  tk_win_id;
  logic [1:0]   tk_win_ch;
  logic         tk_cmp_can_step;
  logic         tk_cmp_fire;
  logic [1:0]   tk_load_ch;
  logic [63:0]  tk_sel_entry;
  logic [31:0]  tk_sel_key;
  logic         any_in_valid;
  logic         out_tlast_fire;
  logic         in_nonlast_fire;
  logic         ar_idle_d;
  logic         ar_idle_q;

  // Stage-2 local synchronous reset register.
  // rtl-quality: allow sequential-block-without-reset -- Stage-2 synchronous reset register
  always_ff @(posedge i_clk) begin
    local_rst_n_q <= i_rst_n;
  end

  assign cfg_soft_clr   = i_hub_cfg_valid && i_hub_cfg_word[19];
  assign run_enabled    = rst_released_q && (!cfg_soft_clr_q) && (!cfg_soft_clr);
  assign mode_is_ar     = (cfg_reduce_mode_q == airtllm_pkg::REDUCE_MODE_ALLREDUCE);
  assign mode_is_concat = (cfg_reduce_mode_q == airtllm_pkg::REDUCE_MODE_CONCAT);
  assign mode_is_topk   = (cfg_reduce_mode_q == airtllm_pkg::REDUCE_MODE_TOPK16_MRG);

  // AllReduce 3-channel lockstep readiness and credit check.
  assign ar_all_valid =
      ((!cfg_ch_mask_q[0]) || s_axis_res_ch0_tvalid) &&
      ((!cfg_ch_mask_q[1]) || s_axis_res_ch1_tvalid) &&
      ((!cfg_ch_mask_q[2]) || s_axis_res_ch2_tvalid) &&
      (cfg_ch_mask_q != 3'b000);
  assign ar_can_issue = run_enabled && mode_is_ar && (ar_credit_q != 6'd0);
  assign ar_fire      = ar_can_issue && ar_all_valid;

  always_comb begin
    if (cfg_ch_mask_q[0]) begin
      ar_in_user = s_axis_res_ch0_tuser;
      ar_in_last = s_axis_res_ch0_tlast;
    end else if (cfg_ch_mask_q[1]) begin
      ar_in_user = s_axis_res_ch1_tuser;
      ar_in_last = s_axis_res_ch1_tlast;
    end else begin
      ar_in_user = s_axis_res_ch2_tuser;
      ar_in_last = s_axis_res_ch2_tlast;
    end
  end
  assign ar_in_dst_moe = cfg_route_moe_q || (ar_in_user == airtllm_pkg::TUSER_MOE_GATE);

  // AllReduce distributed LUTRAM FIFO 1-stage FWFT readback and downstream slice acceptance.
  assign ar_bank_push    = i_ar_bank_valid_q[0];
  assign ar_fifo_rd_word = ar_rd_s1_q;
  assign ar_fifo_dst_moe = ar_fifo_rd_word[133];
  assign ar_fifo_last    = ar_fifo_rd_word[132];
  assign ar_fifo_user    = ar_fifo_rd_word[131:128];
  assign ar_fifo_data    = ar_fifo_rd_word[127:0];

  assign red_can_accept  = (!red_out_valid_q) || m_axis_red_out_tready;
  assign moe_can_accept  = (!moe_out_valid_q) || m_axis_moe_out_tready;
  assign topk_can_accept = (!topk_out_valid_q) || m_axis_topk_out_tready;

  assign ar_fifo_pop     = run_enabled && ar_rd_s1_vld_q &&
      (ar_fifo_dst_moe ? moe_can_accept : red_can_accept);
  assign red_from_ar     = run_enabled && ar_rd_s1_vld_q && (!ar_fifo_dst_moe) && red_can_accept;
  assign moe_from_ar     = run_enabled && ar_rd_s1_vld_q && ar_fifo_dst_moe && moe_can_accept;
  assign ar_rd_s1_en     = (!ar_rd_s1_vld_q) || ar_fifo_pop;
  assign ar_rd_issue     = (ar_fifo_cnt_q != 6'd0) && ar_rd_s1_en;

  // Concat channel selection.
  always_comb begin
    case (concat_ch_q)
      2'd0: begin
        concat_sel_valid = s_axis_res_ch0_tvalid;
        concat_sel_data  = s_axis_res_ch0_tdata;
        concat_sel_user  = s_axis_res_ch0_tuser;
        concat_sel_last  = s_axis_res_ch0_tlast;
      end
      2'd1: begin
        concat_sel_valid = s_axis_res_ch1_tvalid;
        concat_sel_data  = s_axis_res_ch1_tdata;
        concat_sel_user  = s_axis_res_ch1_tuser;
        concat_sel_last  = s_axis_res_ch1_tlast;
      end
      default: begin
        concat_sel_valid = s_axis_res_ch2_tvalid;
        concat_sel_data  = s_axis_res_ch2_tdata;
        concat_sel_user  = s_axis_res_ch2_tuser;
        concat_sel_last  = s_axis_res_ch2_tlast;
      end
    endcase
  end

  assign concat_dst_moe    = cfg_route_moe_q || (concat_sel_user == airtllm_pkg::TUSER_MOE_GATE);
  assign concat_pipe_pop   = run_enabled && concat_pipe_vld_q && (ar_fifo_cnt_q == 6'd0) &&
      (!ar_rd_s1_vld_q) && (concat_pipe_dst_moe_q ? moe_can_accept : red_can_accept);
  assign red_from_concat   = concat_pipe_pop && (!concat_pipe_dst_moe_q);
  assign moe_from_concat   = concat_pipe_pop && concat_pipe_dst_moe_q;
  assign concat_can_accept = run_enabled && mode_is_concat && (cfg_ch_mask_q != 3'b000) &&
      ((!concat_pipe_vld_q) || concat_pipe_pop);
  assign concat_fire       = concat_can_accept && concat_sel_valid;

  // Input tready generation across AllReduce, Concat, and TopK-16 modes.
  always_comb begin
    s_axis_res_ch0_tready = 1'b0;
    s_axis_res_ch1_tready = 1'b0;
    s_axis_res_ch2_tready = 1'b0;

    if (run_enabled) begin
      if (mode_is_ar) begin
        s_axis_res_ch0_tready = cfg_ch_mask_q[0] && ar_fire;
        s_axis_res_ch1_tready = cfg_ch_mask_q[1] && ar_fire;
        s_axis_res_ch2_tready = cfg_ch_mask_q[2] && ar_fire;
      end else if (mode_is_concat) begin
        s_axis_res_ch0_tready = (concat_ch_q == 2'd0) && concat_can_accept;
        s_axis_res_ch1_tready = (concat_ch_q == 2'd1) && concat_can_accept;
        s_axis_res_ch2_tready = (concat_ch_q == 2'd2) && concat_can_accept;
      end else if (mode_is_topk && (tk_state_q == TK_IDLE)) begin
        s_axis_res_ch0_tready = cfg_ch_mask_q[0] && (!tk_rx_done_q[0]);
        s_axis_res_ch1_tready = cfg_ch_mask_q[1] && (!tk_rx_done_q[1]);
        s_axis_res_ch2_tready = cfg_ch_mask_q[2] && (!tk_rx_done_q[2]);
      end
    end
  end

  assign tk_ch0_fire = s_axis_res_ch0_tvalid && s_axis_res_ch0_tready && mode_is_topk;
  assign tk_ch1_fire = s_axis_res_ch1_tvalid && s_axis_res_ch1_tready && mode_is_topk;
  assign tk_ch2_fire = s_axis_res_ch2_tvalid && s_axis_res_ch2_tready && mode_is_topk;

  // TopK-16 single shared 64b comparator across sequential TK_CMP01 (CH0 vs CH1) & TK_CMP2.
  assign tk_cmp_is_s2 = (tk_state_q == TK_CMP2);
  assign tk_cmp_a_vld = tk_cmp_is_s2 ? tk_head_valid_q[2] : tk_head_valid_q[0];
  assign tk_cmp_a_key = tk_cmp_is_s2 ? tk_head_key_ch2_q  : tk_head_key_ch0_q;
  assign tk_cmp_a_id  = tk_cmp_is_s2 ? tk_head_id_ch2_q   : tk_head_id_ch0_q;
  assign tk_cmp_b_vld = tk_cmp_is_s2 ? tk_m01_valid_q     : tk_head_valid_q[1];
  assign tk_cmp_b_key = tk_cmp_is_s2 ? tk_m01_key_q       : tk_head_key_ch1_q;
  assign tk_cmp_b_id  = tk_cmp_is_s2 ? tk_m01_id_q        : tk_head_id_ch1_q;
  assign tk_a_beats_b = tk_cand_beats(
      tk_cmp_a_vld, tk_cmp_a_key, tk_cmp_a_id,
      tk_cmp_b_vld, tk_cmp_b_key, tk_cmp_b_id
  );

  always_comb begin
    if (tk_a_beats_b) begin
      tk_win_valid = tk_head_valid_q[2];
      tk_win_score = tk_head_score_ch2_q;
      tk_win_id    = tk_head_id_ch2_q;
      tk_win_ch    = 2'd2;
    end else if (tk_m01_valid_q) begin
      tk_win_valid = 1'b1;
      tk_win_score = tk_m01_score_q;
      tk_win_id    = tk_m01_id_q;
      tk_win_ch    = tk_m01_ch_q;
    end else begin
      tk_win_valid = 1'b0;
      tk_win_score = airtllm_pkg::FP32_NEG_INF;
      tk_win_id    = TOPK_INVALID_ID32;
      tk_win_ch    = 2'd0;
    end
  end

  assign tk_cmp_can_step = (!tk_out_rank_q[0]) || topk_can_accept;
  assign tk_cmp_fire     = (tk_state_q == TK_CMP2) && tk_cmp_can_step;

  // Single shared LUTRAM-head entry selector + single fp32_to_sortable across TK_PRIME & TK_RELOAD.
  always_comb begin
    if (tk_state_q == TK_PRIME) begin
      case (tk_prime_step_q)
        2'd1:    tk_load_ch = 2'd0;
        2'd2:    tk_load_ch = 2'd1;
        default: tk_load_ch = 2'd2;
      endcase
    end else begin
      tk_load_ch = tk_win_ch_q;
    end

    case (tk_load_ch)
      2'd0:    tk_sel_entry = tk_ptr_ch0_q[0] ? tk_rd_s1_ch0_q[127:64] : tk_rd_s1_ch0_q[63:0];
      2'd1:    tk_sel_entry = tk_ptr_ch1_q[0] ? tk_rd_s1_ch1_q[127:64] : tk_rd_s1_ch1_q[63:0];
      default: tk_sel_entry = tk_ptr_ch2_q[0] ? tk_rd_s1_ch2_q[127:64] : tk_rd_s1_ch2_q[63:0];
    endcase

    tk_sel_key = fp32_to_sortable(tk_sel_entry[63:32]);
  end

  // Idle / barrier tracker helpers.
  assign any_in_valid =
      (cfg_ch_mask_q[0] && s_axis_res_ch0_tvalid) ||
      (cfg_ch_mask_q[1] && s_axis_res_ch1_tvalid) ||
      (cfg_ch_mask_q[2] && s_axis_res_ch2_tvalid);

  assign out_tlast_fire =
      (red_out_valid_q && m_axis_red_out_tready && red_out_last_q) ||
      (moe_out_valid_q && m_axis_moe_out_tready && moe_out_last_q) ||
      (topk_out_valid_q && m_axis_topk_out_tready && topk_out_last_q);

  assign in_nonlast_fire =
      (ar_fire && (!ar_in_last)) ||
      (concat_fire && (!(concat_sel_last && is_last_ch_in_mask(concat_ch_q, cfg_ch_mask_q)))) ||
      (tk_ch0_fire || tk_ch1_fire || tk_ch2_fire);

  assign ar_idle_d = tlast_seen_q && (!ar_s0_valid_q) && (ar_inflight_q == 5'd0) &&
      (ar_fifo_cnt_q == 6'd0) && (!ar_rd_s1_vld_q) &&
      (!concat_pipe_vld_q) && (!red_out_valid_q) &&
      (!moe_out_valid_q) && (!topk_out_valid_q) && (tk_state_q == TK_IDLE) &&
      ((cfg_reduce_mode_q == airtllm_pkg::REDUCE_MODE_NONE) || (!any_in_valid));

  // Main control state, pointers, credits, and output valid registers (Stage-2 local reset).
  always_ff @(posedge i_clk) begin
    if (!local_rst_n_q) begin
      rst_released_q     <= 1'b0;
      cfg_reduce_mode_q  <= airtllm_pkg::REDUCE_MODE_NONE;
      cfg_ch_mask_q      <= CH_MASK_ALL;
      cfg_route_moe_q    <= 1'b0;
      cfg_soft_clr_q     <= 1'b0;
      tlast_seen_q       <= 1'b1;
      ch2_align_wait_q   <= 1'b0;
      ar_idle_q          <= 1'b1;
      ar_s0_valid_q      <= 1'b0;
      ar_credit_q        <= AR_FIFO_DEPTH_U6;
      ar_inflight_q      <= 5'd0;
      ar_fifo_wr_ptr_q   <= 5'd0;
      ar_fifo_rd_ptr_q   <= 5'd0;
      ar_fifo_cnt_q      <= 6'd0;
      ar_rd_s1_vld_q     <= 1'b0;
      concat_ch_q        <= 2'd0;
      concat_pipe_vld_q  <= 1'b0;
      tk_state_q         <= TK_IDLE;
      tk_prime_step_q    <= 2'd0;
      tk_rx_done_q       <= 3'b111;
      tk_wr_beat_ch0_q   <= 3'd0;
      tk_wr_beat_ch1_q   <= 3'd0;
      tk_wr_beat_ch2_q   <= 3'd0;
      tk_head_valid_q    <= 3'b000;
      tk_ptr_ch0_q       <= 5'd0;
      tk_ptr_ch1_q       <= 5'd0;
      tk_ptr_ch2_q       <= 5'd0;
      tk_out_rank_q      <= 4'd0;
      tk_win_ch_q        <= 2'd0;
      tk_win_valid_q     <= 1'b0;
      red_out_valid_q    <= 1'b0;
      moe_out_valid_q    <= 1'b0;
      topk_out_valid_q   <= 1'b0;
    end else if (cfg_soft_clr) begin
      rst_released_q     <= 1'b0;
      cfg_reduce_mode_q  <= airtllm_pkg::REDUCE_MODE_NONE;
      cfg_ch_mask_q      <= CH_MASK_ALL;
      cfg_route_moe_q    <= 1'b0;
      cfg_soft_clr_q     <= 1'b1;
      tlast_seen_q       <= 1'b1;
      ch2_align_wait_q   <= 1'b0;
      ar_idle_q          <= 1'b1;
      ar_s0_valid_q      <= 1'b0;
      ar_credit_q        <= AR_FIFO_DEPTH_U6;
      ar_inflight_q      <= 5'd0;
      ar_fifo_wr_ptr_q   <= 5'd0;
      ar_fifo_rd_ptr_q   <= 5'd0;
      ar_fifo_cnt_q      <= 6'd0;
      ar_rd_s1_vld_q     <= 1'b0;
      concat_ch_q        <= 2'd0;
      concat_pipe_vld_q  <= 1'b0;
      tk_state_q         <= TK_IDLE;
      tk_prime_step_q    <= 2'd0;
      tk_rx_done_q       <= 3'b111;
      tk_wr_beat_ch0_q   <= 3'd0;
      tk_wr_beat_ch1_q   <= 3'd0;
      tk_wr_beat_ch2_q   <= 3'd0;
      tk_head_valid_q    <= 3'b000;
      tk_ptr_ch0_q       <= 5'd0;
      tk_ptr_ch1_q       <= 5'd0;
      tk_ptr_ch2_q       <= 5'd0;
      tk_out_rank_q      <= 4'd0;
      tk_win_ch_q        <= 2'd0;
      tk_win_valid_q     <= 1'b0;
      red_out_valid_q    <= 1'b0;
      moe_out_valid_q    <= 1'b0;
      topk_out_valid_q   <= 1'b0;
    end else begin
      rst_released_q <= 1'b1;
      cfg_soft_clr_q <= 1'b0;
      ar_s0_valid_q  <= ar_fire;
      ar_idle_q      <= ar_idle_d;

      // Registered CH2 alignment wait probe (PL channels ready, CH2 missing).
      ch2_align_wait_q <= mode_is_ar && cfg_ch_mask_q[2] &&
          ((!cfg_ch_mask_q[0]) || s_axis_res_ch0_tvalid) &&
          ((!cfg_ch_mask_q[1]) || s_axis_res_ch1_tvalid) &&
          (!s_axis_res_ch2_tvalid);

      // Config shadow update.
      if (i_hub_cfg_valid) begin
        cfg_reduce_mode_q <= i_hub_cfg_word[8:7];
        cfg_ch_mask_q     <= i_hub_cfg_word[11:9];
        cfg_route_moe_q   <= i_hub_cfg_word[16];
        concat_ch_q       <= first_ch_in_mask(i_hub_cfg_word[11:9]);
        if ((i_hub_cfg_word[8:7] == airtllm_pkg::REDUCE_MODE_NONE) ||
            (i_hub_cfg_word[11:9] == 3'b000)) begin
          tlast_seen_q <= 1'b1;
          ar_idle_q    <= 1'b1;
        end else begin
          tlast_seen_q <= 1'b0;
          ar_idle_q    <= 1'b0;
        end
        if (i_hub_cfg_word[8:7] == airtllm_pkg::REDUCE_MODE_TOPK16_MRG) begin
          tk_state_q       <= TK_IDLE;
          tk_rx_done_q     <= ~i_hub_cfg_word[11:9];
          tk_wr_beat_ch0_q <= 3'd0;
          tk_wr_beat_ch1_q <= 3'd0;
          tk_wr_beat_ch2_q <= 3'd0;
          tk_ptr_ch0_q     <= 5'd0;
          tk_ptr_ch1_q     <= 5'd0;
          tk_ptr_ch2_q     <= 5'd0;
          tk_out_rank_q    <= 4'd0;
        end
      end else begin
        if (out_tlast_fire) begin
          tlast_seen_q <= 1'b1;
        end else if (in_nonlast_fire) begin
          tlast_seen_q <= 1'b0;
        end
      end

      // AllReduce credit, inflight, and 32-entry DOA_REG=1 BRAM FIFO pointers & valids.
      case ({ar_fire, ar_rd_issue})
        2'b10:   ar_credit_q <= ar_credit_q - 6'd1;
        2'b01:   ar_credit_q <= ar_credit_q + 6'd1;
        default: ar_credit_q <= ar_credit_q;
      endcase

      case ({ar_fire, ar_bank_push})
        2'b10:   ar_inflight_q <= ar_inflight_q + 5'd1;
        2'b01:   ar_inflight_q <= ar_inflight_q - 5'd1;
        default: ar_inflight_q <= ar_inflight_q;
      endcase

      if (ar_bank_push) begin
        ar_fifo_wr_ptr_q <= ar_fifo_wr_ptr_q + 5'd1;
      end
      if (ar_rd_issue) begin
        ar_fifo_rd_ptr_q <= ar_fifo_rd_ptr_q + 5'd1;
      end
      case ({ar_bank_push, ar_rd_issue})
        2'b10:   ar_fifo_cnt_q <= ar_fifo_cnt_q + 6'd1;
        2'b01:   ar_fifo_cnt_q <= ar_fifo_cnt_q - 6'd1;
        default: ar_fifo_cnt_q <= ar_fifo_cnt_q;
      endcase
      if (ar_rd_s1_en) begin
        ar_rd_s1_vld_q <= (ar_fifo_cnt_q != 6'd0);
      end

      // Concat channel advance on tlast & 1-stage concat pipe valid handshake.
      if (concat_fire && concat_sel_last) begin
        concat_ch_q <= next_ch_in_mask(concat_ch_q, cfg_ch_mask_q);
      end
      if (concat_fire) begin
        concat_pipe_vld_q <= 1'b1;
      end else if (concat_pipe_pop) begin
        concat_pipe_vld_q <= 1'b0;
      end

      // Output slice valids for red_out and moe_out (2-source: ar_fifo vs concat_pipe).
      if (red_from_ar || red_from_concat) begin
        red_out_valid_q <= 1'b1;
      end else if (m_axis_red_out_tready) begin
        red_out_valid_q <= 1'b0;
      end

      if (moe_from_ar || moe_from_concat) begin
        moe_out_valid_q <= 1'b1;
      end else if (m_axis_moe_out_tready) begin
        moe_out_valid_q <= 1'b0;
      end

      // Output slice valid for topk_out.
      if (tk_cmp_fire && tk_out_rank_q[0]) begin
        topk_out_valid_q <= 1'b1;
      end else if (m_axis_topk_out_tready) begin
        topk_out_valid_q <= 1'b0;
      end

      // TopK-16 asynchronous capture and 3-way sorted-head merge FSM.
      if (!i_hub_cfg_valid) begin
        case (tk_state_q)
          TK_IDLE: begin
            if (mode_is_topk) begin
              if (tk_ch0_fire) begin
                if (s_axis_res_ch0_tlast || (tk_wr_beat_ch0_q == TOPK_LAST_BEAT)) begin
                  tk_wr_beat_ch0_q <= 3'd0;
                  tk_rx_done_q[0]  <= 1'b1;
                end else begin
                  tk_wr_beat_ch0_q <= tk_wr_beat_ch0_q + 3'd1;
                end
              end
              if (tk_ch1_fire) begin
                if (s_axis_res_ch1_tlast || (tk_wr_beat_ch1_q == TOPK_LAST_BEAT)) begin
                  tk_wr_beat_ch1_q <= 3'd0;
                  tk_rx_done_q[1]  <= 1'b1;
                end else begin
                  tk_wr_beat_ch1_q <= tk_wr_beat_ch1_q + 3'd1;
                end
              end
              if (tk_ch2_fire) begin
                if (s_axis_res_ch2_tlast || (tk_wr_beat_ch2_q == TOPK_LAST_BEAT)) begin
                  tk_wr_beat_ch2_q <= 3'd0;
                  tk_rx_done_q[2]  <= 1'b1;
                end else begin
                  tk_wr_beat_ch2_q <= tk_wr_beat_ch2_q + 3'd1;
                end
              end
              if ((tk_rx_done_q == 3'b111) && (!tlast_seen_q)) begin
                tk_ptr_ch0_q    <= 5'd0;
                tk_ptr_ch1_q    <= 5'd0;
                tk_ptr_ch2_q    <= 5'd0;
                tk_out_rank_q   <= 4'd0;
                tk_prime_step_q <= 2'd0;
                tk_state_q      <= TK_PRIME;
              end
            end
          end

          TK_PRIME: begin
            case (tk_prime_step_q)
              2'd0: tk_prime_step_q <= 2'd1;
              2'd1: begin
                tk_ptr_ch0_q    <= 5'd1;
                tk_prime_step_q <= 2'd2;
              end
              2'd2: begin
                tk_ptr_ch1_q    <= 5'd1;
                tk_prime_step_q <= 2'd3;
              end
              default: begin
                tk_ptr_ch2_q    <= 5'd1;
                tk_head_valid_q <= cfg_ch_mask_q;
                tk_prime_step_q <= 2'd0;
                tk_state_q      <= TK_CMP01;
              end
            endcase
          end

          TK_CMP01: begin
            tk_state_q <= TK_CMP2;
          end

          TK_CMP2: begin
            if (tk_cmp_can_step) begin
              tk_win_ch_q    <= tk_win_ch;
              tk_win_valid_q <= tk_win_valid;
              if (tk_out_rank_q == TOPK_LAST_RANK) begin
                tk_out_rank_q <= 4'd0;
                tk_rx_done_q  <= ~cfg_ch_mask_q;
                tk_state_q    <= TK_IDLE;
              end else begin
                tk_out_rank_q <= tk_out_rank_q + 4'd1;
                tk_state_q    <= TK_RELOAD;
              end
            end
          end

          TK_RELOAD: begin
            if (tk_win_valid_q) begin
              case (tk_win_ch_q)
                2'd0: begin
                  if (tk_ptr_ch0_q >= 5'd16) begin
                    tk_head_valid_q[0] <= 1'b0;
                  end else begin
                    tk_ptr_ch0_q <= tk_ptr_ch0_q + 5'd1;
                  end
                end
                2'd1: begin
                  if (tk_ptr_ch1_q >= 5'd16) begin
                    tk_head_valid_q[1] <= 1'b0;
                  end else begin
                    tk_ptr_ch1_q <= tk_ptr_ch1_q + 5'd1;
                  end
                end
                default: begin
                  if (tk_ptr_ch2_q >= 5'd16) begin
                    tk_head_valid_q[2] <= 1'b0;
                  end else begin
                    tk_ptr_ch2_q <= tk_ptr_ch2_q + 5'd1;
                  end
                end
              endcase
            end
            tk_state_q <= TK_CMP01;
          end

          default: begin
            tk_state_q <= TK_IDLE;
          end
        endcase
      end
    end
  end

  // Isolated single-write-port 32x134b distributed LUTRAM AllReduce decoupling FIFO (1-stage FWFT).
  // rtl-quality: allow sequential-block-without-reset -- distributed LUTRAM AllReduce FIFO
  always_ff @(posedge i_clk) begin
    if (ar_bank_push) begin
      ar_fifo_mem[ar_fifo_wr_ptr_q] <= {ar_sb_out_q, i_ar_bank_sum_q};
    end
    if (ar_rd_issue) begin
      ar_rd_s1_q <= ar_fifo_mem[ar_fifo_rd_ptr_q];
    end
  end

  // Isolated single-write-port 8x128b distributed LUTRAM TopK capture memories (1-stage read FF).
  // rtl-quality: allow sequential-block-without-reset -- distributed LUTRAM CH0 TopK RAM
  always_ff @(posedge i_clk) begin
    if (tk_ch0_fire) begin
      tk_ch0_mem[tk_wr_beat_ch0_q] <= s_axis_res_ch0_tdata;
    end
    tk_rd_s1_ch0_q <= tk_ch0_mem[tk_ptr_ch0_q[3:1]];
  end

  // rtl-quality: allow sequential-block-without-reset -- distributed LUTRAM CH1 TopK RAM
  always_ff @(posedge i_clk) begin
    if (tk_ch1_fire) begin
      tk_ch1_mem[tk_wr_beat_ch1_q] <= s_axis_res_ch1_tdata;
    end
    tk_rd_s1_ch1_q <= tk_ch1_mem[tk_ptr_ch1_q[3:1]];
  end

  // rtl-quality: allow sequential-block-without-reset -- distributed LUTRAM CH2 TopK RAM
  always_ff @(posedge i_clk) begin
    if (tk_ch2_fire) begin
      tk_ch2_mem[tk_wr_beat_ch2_q] <= s_axis_res_ch2_tdata;
    end
    tk_rd_s1_ch2_q <= tk_ch2_mem[tk_ptr_ch2_q[3:1]];
  end

  // Reset-free datapath: FP32 bank operand FFs, SRL delay chains, and output payloads.
  // rtl-quality: allow sequential-block-without-reset -- reset-free AllReduce & TopK datapath
  always_ff @(posedge i_clk) begin
    if (ar_fire) begin
      ar_s0_ch0_q <= cfg_ch_mask_q[0] ? s_axis_res_ch0_tdata : 128'd0;
      ar_s0_ch1_q <= cfg_ch_mask_q[1] ? s_axis_res_ch1_tdata : 128'd0;
      ar_ch2_s0_q <= cfg_ch_mask_q[2] ? s_axis_res_ch2_tdata : 128'd0;
    end
    ar_ch2_srl_q[0] <= ar_ch2_s0_q;
    for (int stg = 1; stg < 7; stg = stg + 1) begin
      ar_ch2_srl_q[stg] <= ar_ch2_srl_q[stg - 1];
    end
    ar_ch2_d3_q <= ar_ch2_srl_q[6];

    ar_sb_srl_q[0] <= {ar_in_dst_moe, ar_in_last, ar_in_user};
    for (int stg = 1; stg < 16; stg = stg + 1) begin
      ar_sb_srl_q[stg] <= ar_sb_srl_q[stg - 1];
    end
    ar_sb_out_q <= ar_sb_srl_q[15];

    // 1-stage concat payload register (single copy of 3:1 128b channel mux).
    if (concat_fire) begin
      concat_pipe_data_q    <= concat_sel_data;
      concat_pipe_user_q    <= concat_sel_user;
      concat_pipe_last_q    <= concat_sel_last && is_last_ch_in_mask(concat_ch_q, cfg_ch_mask_q);
      concat_pipe_dst_moe_q <= concat_dst_moe;
    end

    // Registered red_out and moe_out payload slices (fanout-isolated per-output 2:1 FF muxes).
    if (red_from_ar) begin
      red_out_data_q <= ar_fifo_data;
      red_out_user_q <= ar_fifo_user;
      red_out_last_q <= ar_fifo_last;
    end else if (red_from_concat) begin
      red_out_data_q <= concat_pipe_data_q;
      red_out_user_q <= concat_pipe_user_q;
      red_out_last_q <= concat_pipe_last_q;
    end

    if (moe_from_ar) begin
      moe_out_data_q <= ar_fifo_data;
      moe_out_user_q <= ar_fifo_user;
      moe_out_last_q <= ar_fifo_last;
    end else if (moe_from_concat) begin
      moe_out_data_q <= concat_pipe_data_q;
      moe_out_user_q <= concat_pipe_user_q;
      moe_out_last_q <= concat_pipe_last_q;
    end

    // TopK-16 Stage-1 CH0-vs-CH1 compare register (shared comparator).
    if (tk_state_q == TK_CMP01) begin
      if (tk_a_beats_b) begin
        tk_m01_valid_q <= tk_head_valid_q[0];
        tk_m01_key_q   <= tk_head_key_ch0_q;
        tk_m01_score_q <= tk_head_score_ch0_q;
        tk_m01_id_q    <= tk_head_id_ch0_q;
        tk_m01_ch_q    <= 2'd0;
      end else begin
        tk_m01_valid_q <= tk_head_valid_q[1];
        tk_m01_key_q   <= tk_head_key_ch1_q;
        tk_m01_score_q <= tk_head_score_ch1_q;
        tk_m01_id_q    <= tk_head_id_ch1_q;
        tk_m01_ch_q    <= 2'd1;
      end
    end

    // TopK-16 registered heads (sequential 3-cycle prime & reload via single fp32_to_sortable).
    if ((tk_state_q == TK_PRIME) && (tk_prime_step_q != 2'd0)) begin
      case (tk_load_ch)
        2'd0: begin
          tk_head_id_ch0_q    <= tk_sel_entry[31:0];
          tk_head_score_ch0_q <= tk_sel_entry[63:32];
          tk_head_key_ch0_q   <= tk_sel_key;
        end
        2'd1: begin
          tk_head_id_ch1_q    <= tk_sel_entry[31:0];
          tk_head_score_ch1_q <= tk_sel_entry[63:32];
          tk_head_key_ch1_q   <= tk_sel_key;
        end
        default: begin
          tk_head_id_ch2_q    <= tk_sel_entry[31:0];
          tk_head_score_ch2_q <= tk_sel_entry[63:32];
          tk_head_key_ch2_q   <= tk_sel_key;
        end
      endcase
    end else if ((tk_state_q == TK_RELOAD) && tk_win_valid_q) begin
      case (tk_win_ch_q)
        2'd0: begin
          if (tk_ptr_ch0_q < 5'd16) begin
            tk_head_id_ch0_q    <= tk_sel_entry[31:0];
            tk_head_score_ch0_q <= tk_sel_entry[63:32];
            tk_head_key_ch0_q   <= tk_sel_key;
          end else begin
            tk_head_key_ch0_q <= FP32_SORT_NINF;
          end
        end
        2'd1: begin
          if (tk_ptr_ch1_q < 5'd16) begin
            tk_head_id_ch1_q    <= tk_sel_entry[31:0];
            tk_head_score_ch1_q <= tk_sel_entry[63:32];
            tk_head_key_ch1_q   <= tk_sel_key;
          end else begin
            tk_head_key_ch1_q <= FP32_SORT_NINF;
          end
        end
        default: begin
          if (tk_ptr_ch2_q < 5'd16) begin
            tk_head_id_ch2_q    <= tk_sel_entry[31:0];
            tk_head_score_ch2_q <= tk_sel_entry[63:32];
            tk_head_key_ch2_q   <= tk_sel_key;
          end else begin
            tk_head_key_ch2_q <= FP32_SORT_NINF;
          end
        end
      endcase
    end

    if (tk_cmp_fire) begin
      if (!tk_out_rank_q[0]) begin
        tk_pair_lo_q <= {tk_win_score, tk_win_id};
      end else begin
        topk_out_data_q <= {tk_win_score, tk_win_id, tk_pair_lo_q};
        topk_out_last_q <= (tk_out_rank_q == TOPK_LAST_RANK);
      end
    end
  end

  // Pure registered outputs.
  assign o_ar_tlast_idle        = ar_idle_q;
  assign o_ch2_align_wait       = ch2_align_wait_q;

  assign m_axis_red_out_tvalid  = red_out_valid_q;
  assign m_axis_red_out_tdata   = red_out_data_q;
  assign m_axis_red_out_tuser   = red_out_user_q;
  assign m_axis_red_out_tlast   = red_out_last_q;

  assign m_axis_moe_out_tvalid  = moe_out_valid_q;
  assign m_axis_moe_out_tdata   = moe_out_data_q;
  assign m_axis_moe_out_tuser   = moe_out_user_q;
  assign m_axis_moe_out_tlast   = moe_out_last_q;

  assign m_axis_topk_out_tvalid = topk_out_valid_q;
  assign m_axis_topk_out_tdata  = topk_out_data_q;
  assign m_axis_topk_out_tlast  = topk_out_last_q;

  assign o_ar_s0_valid_q        = ar_s0_valid_q;
  assign o_ar_s0_ch0_q          = ar_s0_ch0_q;
  assign o_ar_s0_ch1_q          = ar_s0_ch1_q;
  assign o_ar_ch2_d3_q          = ar_ch2_d3_q;
endmodule
