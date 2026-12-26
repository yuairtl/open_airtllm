// Single-write-port output FIFO (SDP BRAM or distributed LUTRAM) with 2-stage read & 4-slot FWFT.
// RTL_STRUCTURE: behavioral
// RTL_CHILD_INSTANCE_SITES: 0
module airtllm_fp32_out_fifo #(
  parameter int unsigned DATA_W   = 64,
  parameter int unsigned DEPTH    = 64,
  parameter bit          USE_BRAM = 1'b1
) (
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic              i_clk,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic              i_rst_n,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic              i_clear,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic              i_wr_en,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic [DATA_W-1:0] i_wr_data,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic              i_wr_last,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic              o_pop_q,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic              o_empty_q,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic              m_axis_tvalid,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic              m_axis_tready,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [DATA_W-1:0] m_axis_tdata,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic              m_axis_tlast
);
  localparam int unsigned ADDR_W = $clog2(DEPTH);
  localparam int unsigned WORD_W = DATA_W + 1;

  // Stage-2 local synchronous reset leaf (tiny leaf: allow merge to avoid SR CS bloat).
  (* CLOCK_BUFFER_TYPE = "NONE", shreg_extract = "no" *)
  logic local_rst_n_q;

  // Control pointers and 4-slot output skid occupancy (Stage-2 local reset).
  logic [ADDR_W:0] wr_ptr_q;
  logic [ADDR_W:0] rd_ptr_q;
  logic            bram_vld_s1_q;
  logic            bram_vld_s2_q;
  logic [2:0]      out_cnt_q;
  logic            pop_pulse_q;
  logic            empty_flag_q;

  // 2-stage storage read output registers (NO keep so BRAM packs s2 into hard DOA_REG=1).
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [WORD_W-1:0] bram_s1_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [WORD_W-1:0] bram_s2_q;

  // 4-slot scalar FWFT output queue (reset-free, max 2:1 mux per slot).
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [WORD_W-1:0] out_slot_a_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [WORD_W-1:0] out_slot_b_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [WORD_W-1:0] out_slot_c_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [WORD_W-1:0] out_slot_d_q;

  logic [2:0] inflight_rd_sum;
  logic [3:0] total_out_occ;
  logic       mem_has_data;
  logic       bram_rd_issue;
  logic       out_push;
  logic       out_pop;
  logic [2:0] out_cnt_next;
  logic       next_mem_empty;

  // Stage-2 local synchronous reset register.
  // rtl-quality: allow sequential-block-without-reset -- Stage-2 synchronous reset register
  always_ff @(posedge i_clk) begin
    local_rst_n_q <= i_rst_n;
  end

  assign mem_has_data    = (wr_ptr_q != rd_ptr_q);
  assign inflight_rd_sum = {2'b00, bram_vld_s1_q} + {2'b00, bram_vld_s2_q};
  assign total_out_occ   = {1'b0, out_cnt_q} + {1'b0, inflight_rd_sum};
  assign bram_rd_issue   = mem_has_data && (total_out_occ < 4'd4);

  assign out_push        = bram_vld_s2_q;
  assign out_pop         = (out_cnt_q != 3'd0) && m_axis_tready;

  always_comb begin
    if (out_push && (!out_pop)) begin
      out_cnt_next = out_cnt_q + 3'd1;
    end else if ((!out_push) && out_pop) begin
      out_cnt_next = out_cnt_q - 3'd1;
    end else begin
      out_cnt_next = out_cnt_q;
    end
  end

  assign next_mem_empty = ((wr_ptr_q + {{ADDR_W{1'b0}}, i_wr_en}) ==
      (rd_ptr_q + {{ADDR_W{1'b0}}, bram_rd_issue}));

  // Control pointers and occupancy registers (Stage-2 local reset + synchronous clear).
  always_ff @(posedge i_clk) begin
    if (!local_rst_n_q) begin
      wr_ptr_q      <= '0;
      rd_ptr_q      <= '0;
      bram_vld_s1_q <= 1'b0;
      bram_vld_s2_q <= 1'b0;
      out_cnt_q     <= 3'd0;
      pop_pulse_q   <= 1'b0;
      empty_flag_q  <= 1'b1;
    end else if (i_clear) begin
      wr_ptr_q      <= '0;
      rd_ptr_q      <= '0;
      bram_vld_s1_q <= 1'b0;
      bram_vld_s2_q <= 1'b0;
      out_cnt_q     <= 3'd0;
      pop_pulse_q   <= 1'b0;
      empty_flag_q  <= 1'b1;
    end else begin
      if (i_wr_en) begin
        wr_ptr_q <= wr_ptr_q + {{ADDR_W{1'b0}}, 1'b1};
      end
      if (bram_rd_issue) begin
        rd_ptr_q <= rd_ptr_q + {{ADDR_W{1'b0}}, 1'b1};
      end
      bram_vld_s1_q <= bram_rd_issue;
      bram_vld_s2_q <= bram_vld_s1_q;
      out_cnt_q     <= out_cnt_next;
      pop_pulse_q   <= out_pop;
      empty_flag_q  <= next_mem_empty && (!bram_rd_issue) && (!bram_vld_s1_q) &&
          (out_cnt_next == 3'd0);
    end
  end

  // Isolated single-write-port SDP storage (BRAM36/18 or distributed LUTRAM) with 2-stage read.
  generate
    if (USE_BRAM) begin : gen_bram_mem
      (* ram_style = "block", rw_addr_collision = "no" *)
      logic [WORD_W-1:0] bram_fifo_mem [0:DEPTH-1];

      // rtl-quality: allow sequential-block-without-reset -- reset-free SDP BRAM storage
      always_ff @(posedge i_clk) begin
        if (i_wr_en) begin
          bram_fifo_mem[wr_ptr_q[ADDR_W-1:0]] <= {i_wr_last, i_wr_data};
        end
        if (bram_rd_issue) begin
          bram_s1_q <= bram_fifo_mem[rd_ptr_q[ADDR_W-1:0]];
        end
        bram_s2_q <= bram_s1_q;
      end
    end else begin : gen_dist_mem
      (* ram_style = "distributed" *)
      logic [WORD_W-1:0] dist_fifo_mem [0:DEPTH-1];

      // rtl-quality: allow sequential-block-without-reset -- reset-free distributed FIFO storage
      always_ff @(posedge i_clk) begin
        if (i_wr_en) begin
          dist_fifo_mem[wr_ptr_q[ADDR_W-1:0]] <= {i_wr_last, i_wr_data};
        end
        if (bram_rd_issue) begin
          bram_s1_q <= dist_fifo_mem[rd_ptr_q[ADDR_W-1:0]];
        end
        bram_s2_q <= bram_s1_q;
      end
    end
  endgenerate

  // 4-slot scalar FWFT output queue registers (reset-free).
  // rtl-quality: allow sequential-block-without-reset -- reset-free FWFT output skid buffer
  always_ff @(posedge i_clk) begin
    if (out_pop) begin
      out_slot_a_q <= (out_cnt_q == 3'd1) ? bram_s2_q : out_slot_b_q;
      out_slot_b_q <= (out_cnt_q == 3'd2) ? bram_s2_q : out_slot_c_q;
      out_slot_c_q <= (out_cnt_q == 3'd3) ? bram_s2_q : out_slot_d_q;
      out_slot_d_q <= bram_s2_q;
    end else if (out_push) begin
      if (out_cnt_q == 3'd0) begin
        out_slot_a_q <= bram_s2_q;
      end else if (out_cnt_q == 3'd1) begin
        out_slot_b_q <= bram_s2_q;
      end else if (out_cnt_q == 3'd2) begin
        out_slot_c_q <= bram_s2_q;
      end else begin
        out_slot_d_q <= bram_s2_q;
      end
    end
  end

  assign o_pop_q       = pop_pulse_q;
  assign o_empty_q     = empty_flag_q;
  assign m_axis_tvalid = (out_cnt_q != 3'd0);
  assign m_axis_tdata  = out_slot_a_q[DATA_W-1:0];
  assign m_axis_tlast  = out_slot_a_q[DATA_W];
endmodule
