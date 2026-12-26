// DirectPackMode=1 32-slot weight ring controller with 512b entry FF slice and FG=4 fanout tree.
// RTL_STRUCTURE: behavioral
// RTL_CHILD_INSTANCE_SITES: 0
module airtllm_wbuf_prefetch_ctrl (
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic         i_clk,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic         i_rst_n,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         i_wbuf_ctrl_valid,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic [63:0]  i_wbuf_ctrl_word,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         o_wbuf_slot_ready,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         o_wbuf_err,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         i_dma_wgt_valid,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         o_dma_wgt_ready,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic [511:0] i_dma_wgt_data,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         i_dma_wgt_last,
  // Registered 512b DMA data slice and FG=4 write address/WE fanout tree to u_wb_slot0
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [511:0] o_dma_slice_data,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [3:0]   o_wr_wgt_we_fg,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [35:0]  o_wr_wgt_addr_fg,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [3:0]   o_wr_wsc_we_fg,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [3:0]   o_wr_wsc_w8_fg,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [19:0]  o_wr_wsc_slot_fg,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [3:0]   o_wr_wsc_ghalf_fg,
  // Registered FG=4 read address fanout tree and d1 read metadata to u_wb_slot0 / u_wb_dec
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [3:0]   o_rd_en_fg,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [35:0]  o_rd_addr_fg,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         o_rd_valid_d1,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         o_rd_w8_d1,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         o_rd_pass_d1,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         o_rd_kb_is_zero_d1,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [2:0]   o_rd_band_en_d1,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [3:0]   o_rd_k_beat_d1
);
  localparam int unsigned FG_CNT        = airtllm_pkg::FANOUT_GROUPS;
  localparam int unsigned RING_FULL_CNT = 32;
  localparam int unsigned WGT_LAST_BEAT = 31;
  localparam int unsigned WSC_LAST_BEAT = 3;

  typedef enum logic [3:0] {
    S_WR_IDLE = 4'b0001,
    S_WR_WGT  = 4'b0010,
    S_WR_WSC  = 4'b0100,
    S_WR_ERR  = 4'b1000
  } wb_wr_state_e;

  // Stage-2 local synchronous reset leaf for control registers only.
  (* CLOCK_BUFFER_TYPE = "NONE", equivalent_register_removal = "no", shreg_extract = "no",
     keep = "true" *)
  logic local_rst_n_q;

  (* fsm_encoding = "one_hot" *)
  wb_wr_state_e wr_state_q;
  wb_wr_state_e wr_state_d;

  // Decoded control-word fields.
  logic        ctrl_op_start;
  logic        ctrl_beat_fire;
  logic        ctrl_w8_mode;
  logic        ctrl_subcol_pass;
  logic        ctrl_kb_is_zero;
  logic        ctrl_prefetch_hint;
  logic        ctrl_sw_clear;
  logic [2:0]  ctrl_band_en;
  logic [3:0]  ctrl_k_beat;
  logic [4:0]  ctrl_rd_slot;
  logic [15:0] ctrl_total_k_blks;
  logic [15:0] ctrl_total_n_blks;
  logic [9:0]  ctrl_prefetch_quota;

  // Latched op configuration (reset-free valid-gated metadata).
  logic        cfg_w8_mode_q;
  logic        cfg_prefetch_hint_q;
  logic [15:0] cfg_total_k_blks_q;
  logic [15:0] cfg_total_n_blks_q;
  logic [9:0]  cfg_prefetch_quota_q;

  // Ring pointers and beat/block counters (control-reset; no reset-pin extraction on sw clear).
  logic [5:0]  wr_alloc_ptr_q;
  logic [5:0]  wr_alloc_ptr_d;
  logic [5:0]  wr_ptr_q;
  logic [5:0]  wr_ptr_d;
  logic [5:0]  rd_ptr_q;
  logic [5:0]  rd_ptr_d;
  logic        wr_slot_commit_q;
  logic        wr_slot_commit_d;
  logic        slot_ready_q;
  logic        dma_ready_q;
  (* equivalent_register_removal = "no", shreg_extract = "no" *)
  logic [3:0]  dma_ready_rep_q;
  logic        wbuf_err_q;
  logic        wbuf_err_d;

  logic [5:0]  wr_beat_cnt_q;
  logic [5:0]  wr_beat_cnt_d;
  logic [15:0] wr_kb_cnt_q;
  logic [15:0] wr_kb_cnt_d;
  logic [15:0] wr_nb_cnt_q;
  logic [15:0] wr_nb_cnt_d;
  logic        wr_in_prefetch_q;
  logic        wr_in_prefetch_d;
  logic [9:0]  wr_pf_cnt_q;
  logic [9:0]  wr_pf_cnt_d;

  // Combinational intermediates for shallow single-step logic.
  logic        dma_fire;
  logic        slot_pop_req;
  logic        ring_not_empty;
  logic        slot_pop_valid;
  logic [5:0]  alloc_used_next;
  logic        ring_has_space_next;
  logic        wr_accept_state_next;
  logic        wr_kb_is_last;
  logic        wr_nb_is_last;
  logic        wr_pf_is_last;
  logic [15:0] eff_total_k_blks;
  logic [15:0] eff_total_n_blks;
  logic        eff_pf_hint;
  logic [9:0]  eff_pf_quota;
  logic        wr_wgt_we_lo_d;
  logic        wr_wgt_we_hi_d;
  logic [8:0]  wr_wgt_addr_d;
  logic        wr_wsc_we_lo_d;
  logic        wr_wsc_we_hi_d;
  logic        wr_wsc_w8_d;
  logic [4:0]  wr_wsc_slot_d;
  logic        wr_wsc_ghalf_d;
  logic [8:0]  rd_addr_d;

  /* verilator lint_off UNUSEDSIGNAL */
  logic        dma_wgt_last_unused;
  logic [2:0]  ctrl_flags_unused;
  /* verilator lint_on UNUSEDSIGNAL */
  assign dma_wgt_last_unused = i_dma_wgt_last;
  assign ctrl_flags_unused   = i_wbuf_ctrl_word[6:4];

  // 1-stage reset-free 512b entry FF slice (kills long MIG/PS-to-wbuf net).
  logic [511:0] dma_slice_data_q;

  // Registered d1 read metadata (control valid reset; sideband reset-free).
  logic        rd_valid_d1_q;
  logic        rd_w8_d1_q;
  logic        rd_pass_d1_q;
  logic        rd_kb_is_zero_d1_q;
  logic [2:0]  rd_band_en_d1_q;
  logic [3:0]  rd_k_beat_d1_q;

  // Unpack 64-bit control word.
  assign ctrl_op_start       = i_wbuf_ctrl_valid && i_wbuf_ctrl_word[0];
  assign ctrl_beat_fire      = i_wbuf_ctrl_valid && i_wbuf_ctrl_word[1];
  assign ctrl_w8_mode        = i_wbuf_ctrl_word[2];
  assign ctrl_subcol_pass    = i_wbuf_ctrl_word[3];
  assign ctrl_kb_is_zero     = i_wbuf_ctrl_word[7];
  assign ctrl_prefetch_hint  = i_wbuf_ctrl_word[8];
  assign ctrl_sw_clear       = i_wbuf_ctrl_valid && i_wbuf_ctrl_word[9];
  assign ctrl_band_en        = i_wbuf_ctrl_word[12:10];
  assign ctrl_k_beat         = i_wbuf_ctrl_word[16:13];
  assign ctrl_rd_slot        = i_wbuf_ctrl_word[21:17];
  assign ctrl_total_k_blks   = i_wbuf_ctrl_word[37:22];
  assign ctrl_total_n_blks   = i_wbuf_ctrl_word[53:38];
  assign ctrl_prefetch_quota = i_wbuf_ctrl_word[63:54];

  assign dma_fire       = i_dma_wgt_valid && dma_ready_q;
  assign ring_not_empty = (wr_ptr_q != rd_ptr_q);
  assign slot_pop_req   = ctrl_beat_fire && (ctrl_k_beat == 4'd15) &&
                          (ctrl_w8_mode || ctrl_subcol_pass);
  assign slot_pop_valid = slot_pop_req && ring_not_empty;

  assign eff_total_k_blks = ctrl_op_start ? ctrl_total_k_blks   : cfg_total_k_blks_q;
  assign eff_total_n_blks = ctrl_op_start ? ctrl_total_n_blks   : cfg_total_n_blks_q;
  assign eff_pf_hint      = ctrl_op_start ? ctrl_prefetch_hint  : cfg_prefetch_hint_q;
  assign eff_pf_quota     = ctrl_op_start ? ctrl_prefetch_quota : cfg_prefetch_quota_q;

  assign wr_kb_is_last = ((wr_kb_cnt_q + 16'd1) >= eff_total_k_blks);
  assign wr_nb_is_last = ((wr_nb_cnt_q + 16'd1) >= eff_total_n_blks);
  assign wr_pf_is_last = ((wr_pf_cnt_q + 10'd1) >= cfg_prefetch_quota_q);
  assign rd_addr_d     = {ctrl_rd_slot, ctrl_k_beat};

  // Stage-2 local reset leaf.
  always_ff @(posedge i_clk) begin
    if (!i_rst_n) begin
      local_rst_n_q <= 1'b0;
    end else begin
      local_rst_n_q <= 1'b1;
    end
  end

  // Next-state logic for 4-state wb_wr_fsm and DirectPackMode=1 write commands.
  always_comb begin
    wr_state_d       = wr_state_q;
    wr_alloc_ptr_d   = wr_alloc_ptr_q;
    wr_slot_commit_d = 1'b0;
    wr_beat_cnt_d    = wr_beat_cnt_q;
    wr_kb_cnt_d      = wr_kb_cnt_q;
    wr_nb_cnt_d      = wr_nb_cnt_q;
    wr_in_prefetch_d = wr_in_prefetch_q;
    wr_pf_cnt_d      = wr_pf_cnt_q;
    wbuf_err_d       = wbuf_err_q;

    wr_wgt_we_lo_d   = 1'b0;
    wr_wgt_we_hi_d   = 1'b0;
    wr_wgt_addr_d    = {wr_alloc_ptr_q[4:0], wr_beat_cnt_q[4:1]};
    wr_wsc_we_lo_d   = 1'b0;
    wr_wsc_we_hi_d   = 1'b0;
    wr_wsc_w8_d      = cfg_w8_mode_q;
    wr_wsc_slot_d    = wr_alloc_ptr_q[4:0];
    wr_wsc_ghalf_d   = wr_beat_cnt_q[1];

    if (ctrl_sw_clear) begin
      wr_state_d       = S_WR_IDLE;
      wr_alloc_ptr_d   = 6'd0;
      wr_beat_cnt_d    = 6'd0;
      wr_kb_cnt_d      = 16'd0;
      wr_nb_cnt_d      = 16'd0;
      wr_in_prefetch_d = 1'b0;
      wr_pf_cnt_d      = 10'd0;
      wbuf_err_d       = 1'b0;
    end else begin
      case (wr_state_q)
        S_WR_IDLE: begin
          if (ctrl_op_start) begin
            if ((ctrl_total_k_blks == 16'd0) || (ctrl_total_n_blks == 16'd0)) begin
              wr_state_d = S_WR_ERR;
              wbuf_err_d = 1'b1;
            end else begin
              wr_beat_cnt_d    = 6'd0;
              wr_in_prefetch_d = 1'b0;
              if (wr_pf_cnt_q == 10'd0) begin
                wr_kb_cnt_d = 16'd0;
                wr_nb_cnt_d = 16'd0;
                wr_state_d  = ctrl_w8_mode ? S_WR_WSC : S_WR_WGT;
              end else begin
                wr_pf_cnt_d = 10'd0;
                if (wr_kb_cnt_q >= ctrl_total_k_blks) begin
                  wr_kb_cnt_d = 16'd0;
                  wr_nb_cnt_d = wr_nb_cnt_q + 16'd1;
                  if ((wr_nb_cnt_q + 16'd1) >= ctrl_total_n_blks) begin
                    wr_nb_cnt_d = 16'd0;
                    if (ctrl_prefetch_hint && (ctrl_prefetch_quota != 10'd0)) begin
                      wr_in_prefetch_d = 1'b1;
                      wr_pf_cnt_d      = 10'd0;
                      wr_state_d       = ctrl_w8_mode ? S_WR_WSC : S_WR_WGT;
                    end else begin
                      wr_state_d = S_WR_IDLE;
                    end
                  end else begin
                    wr_state_d = ctrl_w8_mode ? S_WR_WSC : S_WR_WGT;
                  end
                end else begin
                  wr_state_d = (ctrl_w8_mode && (wr_kb_cnt_q == 16'd0)) ? S_WR_WSC : S_WR_WGT;
                end
              end
            end
          end
        end

        S_WR_WGT: begin
          if (ctrl_op_start && wr_in_prefetch_q) begin
            wr_in_prefetch_d = 1'b0;
            wr_pf_cnt_d      = 10'd0;
          end

          if (dma_fire) begin
            wr_wgt_we_lo_d = !wr_beat_cnt_q[0];
            wr_wgt_we_hi_d = wr_beat_cnt_q[0];
            wr_wgt_addr_d  = {wr_alloc_ptr_q[4:0], wr_beat_cnt_q[4:1]};

            if (wr_beat_cnt_q == 6'(WGT_LAST_BEAT)) begin
              wr_beat_cnt_d = 6'd0;
              if (!cfg_w8_mode_q) begin
                wr_state_d = S_WR_WSC;
              end else begin
                // W_INT8 slot completes after beat 31.
                wr_slot_commit_d = 1'b1;
                wr_alloc_ptr_d   = wr_alloc_ptr_q + 6'd1;
                if (wr_in_prefetch_d) begin
                  wr_kb_cnt_d = wr_kb_cnt_q + 16'd1;
                  wr_pf_cnt_d = wr_pf_cnt_q + 10'd1;
                  if (wr_pf_is_last) begin
                    wr_in_prefetch_d = 1'b0;
                    wr_state_d       = S_WR_IDLE;
                  end else begin
                    wr_state_d = S_WR_WGT;
                  end
                end else if (!wr_kb_is_last) begin
                  wr_kb_cnt_d = wr_kb_cnt_q + 16'd1;
                  wr_state_d  = S_WR_WGT;
                end else if (!wr_nb_is_last) begin
                  wr_kb_cnt_d = 16'd0;
                  wr_nb_cnt_d = wr_nb_cnt_q + 16'd1;
                  wr_state_d  = S_WR_WSC;
                end else if (eff_pf_hint && (eff_pf_quota != 10'd0)) begin
                  wr_kb_cnt_d      = 16'd0;
                  wr_nb_cnt_d      = 16'd0;
                  wr_in_prefetch_d = 1'b1;
                  wr_pf_cnt_d      = 10'd0;
                  wr_state_d       = S_WR_WSC;
                end else begin
                  wr_kb_cnt_d = 16'd0;
                  wr_nb_cnt_d = 16'd0;
                  wr_state_d  = S_WR_IDLE;
                end
              end
            end else begin
              wr_beat_cnt_d = wr_beat_cnt_q + 6'd1;
            end
          end
        end

        S_WR_WSC: begin
          if (ctrl_op_start && wr_in_prefetch_q) begin
            wr_in_prefetch_d = 1'b0;
            wr_pf_cnt_d      = 10'd0;
          end

          if (dma_fire) begin
            if (cfg_w8_mode_q) begin
              // W_INT8 kb==0: 1 beat carrying 16 x 32b FP32 scales BEFORE 32 weight beats.
              wr_wsc_we_lo_d = 1'b1;
              wr_wsc_we_hi_d = 1'b1;
              wr_wsc_w8_d    = 1'b1;
              wr_wsc_slot_d  = wr_alloc_ptr_q[4:0];
              wr_wsc_ghalf_d = 1'b0;
              wr_beat_cnt_d  = 6'd0;
              wr_state_d     = S_WR_WGT;
            end else begin
              // NVFP4: 4 scale beats (beats 0..3) AFTER 32 weight beats.
              wr_wsc_we_lo_d = !wr_beat_cnt_q[0];
              wr_wsc_we_hi_d = wr_beat_cnt_q[0];
              wr_wsc_w8_d    = 1'b0;
              wr_wsc_slot_d  = wr_alloc_ptr_q[4:0];
              wr_wsc_ghalf_d = wr_beat_cnt_q[1];

              if (wr_beat_cnt_q == 6'(WSC_LAST_BEAT)) begin
                wr_beat_cnt_d    = 6'd0;
                wr_slot_commit_d = 1'b1;
                wr_alloc_ptr_d   = wr_alloc_ptr_q + 6'd1;
                if (wr_in_prefetch_d) begin
                  wr_kb_cnt_d = wr_kb_cnt_q + 16'd1;
                  wr_pf_cnt_d = wr_pf_cnt_q + 10'd1;
                  if (wr_pf_is_last) begin
                    wr_in_prefetch_d = 1'b0;
                    wr_state_d       = S_WR_IDLE;
                  end else begin
                    wr_state_d = S_WR_WGT;
                  end
                end else if (!wr_kb_is_last) begin
                  wr_kb_cnt_d = wr_kb_cnt_q + 16'd1;
                  wr_state_d  = S_WR_WGT;
                end else if (!wr_nb_is_last) begin
                  wr_kb_cnt_d = 16'd0;
                  wr_nb_cnt_d = wr_nb_cnt_q + 16'd1;
                  wr_state_d  = S_WR_WGT;
                end else if (eff_pf_hint && (eff_pf_quota != 10'd0)) begin
                  wr_kb_cnt_d      = 16'd0;
                  wr_nb_cnt_d      = 16'd0;
                  wr_in_prefetch_d = 1'b1;
                  wr_pf_cnt_d      = 10'd0;
                  wr_state_d       = S_WR_WGT;
                end else begin
                  wr_kb_cnt_d = 16'd0;
                  wr_nb_cnt_d = 16'd0;
                  wr_state_d  = S_WR_IDLE;
                end
              end else begin
                wr_beat_cnt_d = wr_beat_cnt_q + 6'd1;
              end
            end
          end
        end

        S_WR_ERR: begin
          wr_state_d = S_WR_ERR;
          wbuf_err_d = 1'b1;
        end

        default: begin
          wr_state_d = S_WR_ERR;
          wbuf_err_d = 1'b1;
        end
      endcase
    end
  end

  // Ring pointer updates (wr_ptr_q advances on slot commit, rd_ptr_q pops on slot_pop_valid).
  always_comb begin
    wr_ptr_d = wr_ptr_q;
    rd_ptr_d = rd_ptr_q;

    if (ctrl_sw_clear) begin
      wr_ptr_d = 6'd0;
      rd_ptr_d = 6'd0;
    end else begin
      if (wr_slot_commit_q) begin
        wr_ptr_d = wr_ptr_q + 6'd1;
      end
      if (slot_pop_valid) begin
        rd_ptr_d = rd_ptr_q + 6'd1;
      end
    end
  end

  assign alloc_used_next      = wr_alloc_ptr_d - rd_ptr_d;
  assign ring_has_space_next  = (alloc_used_next < 6'(RING_FULL_CNT));
  assign wr_accept_state_next = (wr_state_d == S_WR_WGT) || (wr_state_d == S_WR_WSC);

  // Control registers with Stage-2 local synchronous reset.
  always_ff @(posedge i_clk) begin
    if (!local_rst_n_q) begin
      wr_state_q       <= S_WR_IDLE;
      wr_alloc_ptr_q   <= 6'd0;
      wr_ptr_q         <= 6'd0;
      rd_ptr_q         <= 6'd0;
      wr_slot_commit_q <= 1'b0;
      slot_ready_q     <= 1'b0;
      dma_ready_q      <= 1'b0;
      dma_ready_rep_q  <= 4'd0;
      wbuf_err_q       <= 1'b0;
      wr_beat_cnt_q    <= 6'd0;
      wr_kb_cnt_q      <= 16'd0;
      wr_nb_cnt_q      <= 16'd0;
      wr_in_prefetch_q <= 1'b0;
      wr_pf_cnt_q      <= 10'd0;
      rd_valid_d1_q    <= 1'b0;
    end else begin
      wr_state_q       <= wr_state_d;
      wr_alloc_ptr_q   <= wr_alloc_ptr_d;
      wr_ptr_q         <= wr_ptr_d;
      rd_ptr_q         <= rd_ptr_d;
      wr_slot_commit_q <= wr_slot_commit_d;
      slot_ready_q     <= (wr_ptr_d != rd_ptr_d);
      dma_ready_q      <= wr_accept_state_next && ring_has_space_next && !ctrl_sw_clear;
      dma_ready_rep_q  <= {4{wr_accept_state_next && ring_has_space_next && !ctrl_sw_clear}};
      wbuf_err_q       <= wbuf_err_d;
      wr_beat_cnt_q    <= wr_beat_cnt_d;
      wr_kb_cnt_q      <= wr_kb_cnt_d;
      wr_nb_cnt_q      <= wr_nb_cnt_d;
      wr_in_prefetch_q <= wr_in_prefetch_d;
      wr_pf_cnt_q      <= wr_pf_cnt_d;
      rd_valid_d1_q    <= ctrl_beat_fire && !ctrl_sw_clear;
    end
  end

  // Reset-free valid-gated sideband metadata registers (512b DMA data sliced 4x128b below).
  // rtl-quality: allow sequential-block-without-reset -- reset-free op & read metadata FFs
  always_ff @(posedge i_clk) begin
    if (ctrl_op_start) begin
      cfg_w8_mode_q        <= ctrl_w8_mode;
      cfg_prefetch_hint_q  <= ctrl_prefetch_hint;
      cfg_total_k_blks_q   <= ctrl_total_k_blks;
      cfg_total_n_blks_q   <= ctrl_total_n_blks;
      cfg_prefetch_quota_q <= ctrl_prefetch_quota;
    end
    rd_w8_d1_q         <= ctrl_w8_mode;
    rd_pass_d1_q       <= ctrl_subcol_pass;
    rd_kb_is_zero_d1_q <= ctrl_kb_is_zero;
    rd_band_en_d1_q    <= ctrl_band_en;
    rd_k_beat_d1_q     <= ctrl_k_beat;
  end

  // 4x128b spatially sliced 512b DMA entry FF slice (crushes dma_ready_q CE 512 -> 128).
  genvar dma_sl_idx;
  generate
    for (dma_sl_idx = 0; dma_sl_idx < 4; dma_sl_idx++) begin : gen_dma_slice
      localparam int unsigned SL_LO = dma_sl_idx * 128;

      logic slice_dma_fire;
      (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
      logic [127:0] dma_slice_part_q;

      assign slice_dma_fire = i_dma_wgt_valid && dma_ready_rep_q[dma_sl_idx];

      // rtl-quality: allow sequential-block-without-reset -- reset-free 128b DMA entry slice
      always_ff @(posedge i_clk) begin
        if (slice_dma_fire) begin
          dma_slice_part_q <= i_dma_wgt_data[SL_LO + 127 : SL_LO];
        end
      end

      assign dma_slice_data_q[SL_LO + 127 : SL_LO] = dma_slice_part_q;
    end
  endgenerate

  // Shared 1x scale write metadata FFs (4-8 BRAM18 loads total, 0 eq_no needed).
  (* shreg_extract = "no", direct_reset = "no", extract_reset = "no" *)
  logic       wr_wsc_w8_q;
  (* shreg_extract = "no", direct_reset = "no", extract_reset = "no" *)
  logic [4:0] wr_wsc_slot_q;
  (* shreg_extract = "no", direct_reset = "no", extract_reset = "no" *)
  logic       wr_wsc_ghalf_q;

  // rtl-quality: allow sequential-block-without-reset -- reset-free shared scale write metadata
  always_ff @(posedge i_clk) begin
    wr_wsc_w8_q    <= wr_wsc_w8_d;
    wr_wsc_slot_q  <= wr_wsc_slot_d;
    wr_wsc_ghalf_q <= wr_wsc_ghalf_d;
  end

  assign o_wr_wsc_w8_fg    = {FG_CNT{wr_wsc_w8_q}};
  assign o_wr_wsc_slot_fg  = {FG_CNT{wr_wsc_slot_q}};
  assign o_wr_wsc_ghalf_fg = {FG_CNT{wr_wsc_ghalf_q}};

  // Half-bank (lo/hi = 2x, 8 BRAM36/half) registered BRAM address & enable fanout tree.
  genvar half_idx;
  generate
    for (half_idx = 0; half_idx < 2; half_idx++) begin : gen_half_tree
      (* shreg_extract = "no" *)
      logic       wr_wgt_we_q;
      (* shreg_extract = "no" *)
      logic       wr_wsc_we_q;
      (* dont_touch = "true", equivalent_register_removal = "no", shreg_extract = "no" *)
      logic       rd_en_q;

      (* dont_touch = "true", equivalent_register_removal = "no", shreg_extract = "no",
         direct_reset = "no", extract_reset = "no" *)
      logic [8:0] wr_wgt_addr_q;
      (* dont_touch = "true", equivalent_register_removal = "no", shreg_extract = "no",
         direct_reset = "no", extract_reset = "no" *)
      logic [8:0] rd_addr_q;

      logic half_wgt_we_d;
      logic half_wsc_we_d;

      assign half_wgt_we_d = (half_idx == 0) ? wr_wgt_we_lo_d : wr_wgt_we_hi_d;
      assign half_wsc_we_d = (half_idx == 0) ? wr_wsc_we_lo_d : wr_wsc_we_hi_d;

      always_ff @(posedge i_clk) begin
        if (!local_rst_n_q) begin
          wr_wgt_we_q <= 1'b0;
          wr_wsc_we_q <= 1'b0;
          rd_en_q     <= 1'b0;
        end else begin
          wr_wgt_we_q <= half_wgt_we_d;
          wr_wsc_we_q <= half_wsc_we_d;
          rd_en_q     <= ctrl_beat_fire && !ctrl_sw_clear;
        end
      end

      // rtl-quality: allow sequential-block-without-reset -- reset-free 2x BRAM address tree
      always_ff @(posedge i_clk) begin
        wr_wgt_addr_q <= wr_wgt_addr_d;
        rd_addr_q     <= rd_addr_d;
      end

      assign o_wr_wgt_we_fg[half_idx * 2 +: 2]     = {2{wr_wgt_we_q}};
      assign o_wr_wgt_addr_fg[half_idx * 18 +: 18] = {2{wr_wgt_addr_q}};
      assign o_wr_wsc_we_fg[half_idx * 2 +: 2]     = {2{wr_wsc_we_q}};
      assign o_rd_en_fg[half_idx * 2 +: 2]         = {2{rd_en_q}};
      assign o_rd_addr_fg[half_idx * 18 +: 18]     = {2{rd_addr_q}};
    end
  endgenerate

  assign o_wbuf_slot_ready  = slot_ready_q;
  assign o_wbuf_err         = wbuf_err_q;
  assign o_dma_wgt_ready    = dma_ready_q;
  assign o_dma_slice_data   = dma_slice_data_q;
  assign o_rd_valid_d1      = rd_valid_d1_q;
  assign o_rd_w8_d1         = rd_w8_d1_q;
  assign o_rd_pass_d1       = rd_pass_d1_q;
  assign o_rd_kb_is_zero_d1 = rd_kb_is_zero_d1_q;
  assign o_rd_band_en_d1    = rd_band_en_d1_q;
  assign o_rd_k_beat_d1     = rd_k_beat_d1_q;
endmodule
