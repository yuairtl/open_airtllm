// Score drain buffer, isolated 32x142b distributed FIFO, and registered AXIS output for QK dot.
// RTL_STRUCTURE: behavioral
// RTL_CHILD_INSTANCE_SITES: 0
module airtllm_fa2_qk_sc_fifo (
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic         i_clk,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic         i_rst_n,
  // Synchronous soft clear and static config from u_core
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         i_soft_clr,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         i_cfg_gqa_hi,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic [2:0]   i_cfg_active_heads,
  // Serialized score multiplier return (1 lane/cyc over 4 cycles) from u_core & u_qk_ops
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         i_mul_valid,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         i_ops_mul_valid,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic [1:0]   i_mul_lane,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic [12:0]  i_mul_meta,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic [31:0]  i_mul_prod,
  // Registered FIFO pop pulse back to u_core for sc_reserved launch-credit accounting
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         o_sc_pop_q,
  // 128b (4-head FP32) score stream to u_fa2_softmax
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         m_axis_qk_score_tvalid,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         m_axis_qk_score_tready,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [127:0] m_axis_qk_score_tdata,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [15:0]  m_axis_qk_score_tuser,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic         m_axis_qk_score_tlast
);
  localparam int unsigned SC_FIFO_DEPTH = 32;
  localparam bit [31:0]   FP32_ZERO     = 32'h0000_0000;
  localparam bit [31:0]   FP32_NEG_INF  = 32'hFF80_0000;

  // Stage-2 local synchronous reset leaf (no keep/equiv lock for threshold-16 CLB packing).
  (* CLOCK_BUFFER_TYPE = "NONE", shreg_extract = "no" *)
  logic local_rst_n_q;

  // Control registers (resettable + soft-cleared).
  logic       rst_released_q;
  logic       dr_valid_q;
  logic       dr_step_q;
  logic       dr_push_valid_q;
  logic [4:0] sc_wr_ptr_q;
  logic [4:0] sc_rd_ptr_q;
  logic [5:0] sc_cnt_q;
  logic       sc_pop_reg_q;
  logic       sc_out_valid_q;

  // Reset-free score drain buffer and isolated 32x142b distributed FIFO (4.4 Kb, 0 BRAM36).
  (* direct_reset = "no", extract_reset = "no" *)
  logic [12:0]  dr_meta_q;
  (* direct_reset = "no", extract_reset = "no" *)
  logic [31:0]  dr_sc_q [0:3];
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [141:0] dr_push_entry_q;

  (* ram_style = "distributed" *)
  logic [141:0] sc_fifo_mem [0:SC_FIFO_DEPTH-1];
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [141:0] sc_out_word_q;

  logic         mul_in_fire;
  logic         dr_last_step;
  logic [2:0]   dr_tok_idx;
  logic [7:0]   dr_cmask;
  logic         dr_tok_masked;
  logic [127:0] dr_score_word;
  logic         dr_last_bit;
  logic [141:0] dr_fifo_entry;
  logic         sc_push;
  logic         sc_out_ready_int;
  logic         sc_pop;
  logic [141:0] sc_rd_word;

  assign mul_in_fire = i_mul_valid && i_ops_mul_valid;

  // Score FIFO beat assembly: GQA<=2 emits 2 beats (2 tokens x 2 heads); GQA>2 emits 1 beat (4h).
  assign dr_last_step  = !i_cfg_gqa_hi;
  assign dr_tok_idx    = dr_meta_q[4:2] + {2'd0, dr_step_q};
  assign dr_cmask      = dr_meta_q[12:5];
  assign dr_tok_masked = dr_cmask[dr_tok_idx];

  always_comb begin
    logic [31:0] s_h0;
    logic [31:0] s_h1;
    logic [31:0] s_h2;
    logic [31:0] s_h3;

    s_h0 = dr_step_q ? dr_sc_q[2] : dr_sc_q[0];
    s_h1 = dr_step_q ? dr_sc_q[3] : dr_sc_q[1];
    s_h2 = dr_sc_q[2];
    s_h3 = dr_sc_q[3];

    if (dr_tok_masked) begin
      dr_score_word = {FP32_NEG_INF, FP32_NEG_INF, FP32_NEG_INF, FP32_NEG_INF};
    end else begin
      dr_score_word = {
        (i_cfg_active_heads >= 3'd4) ? s_h3 : FP32_ZERO,
        (i_cfg_active_heads >= 3'd3) ? s_h2 : FP32_ZERO,
        (i_cfg_active_heads >= 3'd2) ? s_h1 : FP32_ZERO,
        s_h0
      };
    end
  end

  assign dr_last_bit      = (dr_tok_idx == 3'd7);
  assign dr_fifo_entry    = {
    dr_last_bit, dr_meta_q[12:5], dr_tok_idx, dr_meta_q[1:0], dr_score_word
  };

  assign sc_out_ready_int = (!sc_out_valid_q) || m_axis_qk_score_tready;
  assign sc_push          = dr_push_valid_q && (!i_soft_clr);
  assign sc_pop           = rst_released_q && (!i_soft_clr) &&
                            (sc_cnt_q != 6'd0) && sc_out_ready_int;
  assign sc_rd_word       = sc_fifo_mem[sc_rd_ptr_q];

  // Stage-2 local synchronous reset pipeline.
  // rtl-quality: allow sequential-block-without-reset -- Stage-2 synchronous reset register
  always_ff @(posedge i_clk) begin
    local_rst_n_q <= i_rst_n;
  end

  // Score drain FSM, FIFO pointers/count, pop credit pulse, and AXIS valid control.
  always_ff @(posedge i_clk) begin
    if (!local_rst_n_q) begin
      rst_released_q  <= 1'b0;
      dr_valid_q      <= 1'b0;
      dr_step_q       <= 1'b0;
      dr_push_valid_q <= 1'b0;
      sc_wr_ptr_q     <= 5'd0;
      sc_rd_ptr_q     <= 5'd0;
      sc_cnt_q        <= 6'd0;
      sc_pop_reg_q    <= 1'b0;
      sc_out_valid_q  <= 1'b0;
    end else begin
      rst_released_q <= 1'b1;
      if (i_soft_clr) begin
        dr_valid_q      <= 1'b0;
        dr_step_q       <= 1'b0;
        dr_push_valid_q <= 1'b0;
        sc_wr_ptr_q     <= 5'd0;
        sc_rd_ptr_q     <= 5'd0;
        sc_cnt_q        <= 6'd0;
        sc_pop_reg_q    <= 1'b0;
        sc_out_valid_q  <= 1'b0;
      end else begin
        if (mul_in_fire && (i_mul_lane == 2'd3)) begin
          dr_valid_q <= 1'b1;
          dr_step_q  <= 1'b0;
        end else if (dr_valid_q) begin
          if (dr_step_q == dr_last_step) begin
            dr_valid_q <= 1'b0;
            dr_step_q  <= 1'b0;
          end else begin
            dr_step_q <= 1'b1;
          end
        end

        dr_push_valid_q <= dr_valid_q;

        if (sc_push) begin
          sc_wr_ptr_q <= sc_wr_ptr_q + 5'd1;
        end
        if (sc_pop) begin
          sc_rd_ptr_q <= sc_rd_ptr_q + 5'd1;
        end
        sc_cnt_q     <= sc_cnt_q + {5'd0, sc_push} - {5'd0, sc_pop};
        sc_pop_reg_q <= sc_pop;

        if (sc_pop) begin
          sc_out_valid_q <= 1'b1;
        end else if (m_axis_qk_score_tready) begin
          sc_out_valid_q <= 1'b0;
        end
      end
    end
  end

  // Isolated single-write-port 32x142b distributed score FIFO memory (zero [Synth 8-4767]).
  // rtl-quality: allow sequential-block-without-reset -- isolated single-write-port score FIFO RAM
  always_ff @(posedge i_clk) begin
    if (sc_push) begin
      sc_fifo_mem[sc_wr_ptr_q] <= dr_push_entry_q;
    end
  end

  // Reset-free score drain capture, registered FIFO write stage, and AXIS output register.
  // rtl-quality: allow sequential-block-without-reset -- reset-free score drain and output regs
  always_ff @(posedge i_clk) begin
    if (mul_in_fire) begin
      dr_sc_q[i_mul_lane] <= i_mul_prod;
      if (i_mul_lane == 2'd3) begin
        dr_meta_q <= i_mul_meta;
      end
    end
    if (dr_valid_q) begin
      dr_push_entry_q <= dr_fifo_entry;
    end
    if (sc_pop) begin
      sc_out_word_q <= sc_rd_word;
    end
  end

  assign o_sc_pop_q             = sc_pop_reg_q;
  assign m_axis_qk_score_tvalid = sc_out_valid_q;
  assign m_axis_qk_score_tdata  = sc_out_word_q[127:0];
  assign m_axis_qk_score_tuser  = {sc_out_word_q[140:130], 3'd0, sc_out_word_q[129:128]};
  assign m_axis_qk_score_tlast  = sc_out_word_q[141];
endmodule
