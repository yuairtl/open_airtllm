// Lean 128b FA-2 KV slice: 4x128b LUTRAM ingress/payload rings + 2+2 SDP RAMB36E2 K/V FIFOs.
// RTL_STRUCTURE: behavioral
// RTL_CHILD_INSTANCE_SITES: 0
module airtllm_fa2_kv_slice128 #(
  parameter int unsigned SLICE_ID = 0
) (
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic         i_clk,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic         i_rst_n,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         i_sw_soft_rst,
  // 128b contiguous DDR4 read slice and 4-entry LUTRAM ingress FIFO controls
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         i_rx_wr_en,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic [1:0]   i_rx_wr_ptr,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic [1:0]   i_rx_rd_ptr,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         i_gamma_push,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic [127:0] i_kv_rd_slice,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [127:0] o_gamma_data,
  // K-channel SDP BRAM36 FIFO (DOA_REG=1) and 4x128b LUTRAM payload ring
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         i_k_wr_en,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         i_k_bram_rd,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         i_k_s1_move,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         i_k_pay_wr_en,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic [1:0]   i_k_pay_wr_ptr,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic [1:0]   i_k_pay_rd_ptr,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [127:0] o_k_d2_w128_q,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [127:0] o_k_pay_w128,
  // V-channel SDP BRAM36 FIFO (DOA_REG=1) and 4x128b LUTRAM payload ring
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         i_v_wr_en,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         i_v_bram_rd,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         i_v_s1_move,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic         i_v_pay_wr_en,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic [1:0]   i_v_pay_wr_ptr,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  input  logic [1:0]   i_v_pay_rd_ptr,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [127:0] o_v_d2_w128_q,
  (* airtl_clk = "i_clk", airtl_rstn = "i_rst_n" *)
  output logic [127:0] o_v_pay_w128
);
  localparam int unsigned K_FIFO_DEPTH = 128;
  localparam int unsigned V_FIFO_DEPTH = 256;

  // Stage-2 local sync reset leaf (no keep/equiv lock so threshold-16 packing merges cleanly).
  (* CLOCK_BUFFER_TYPE = "NONE", shreg_extract = "no" *)
  logic local_rst_n_q;

  // Local K/V BRAM FIFO pointers (4 regs, aligned hard + soft reset).
  logic [6:0] k_wr_ptr_q;
  logic [6:0] k_rd_ptr_q;
  logic [7:0] v_wr_ptr_q;
  logic [7:0] v_rd_ptr_q;

  // Three isolated single-write-port 4x128b distributed LUTRAMs (zero FFs, zero [Synth 8-4767]).
  (* ram_style = "distributed" *)
  logic [127:0] rx_fifo_mem [0:3];
  (* ram_style = "distributed" *)
  logic [127:0] k_pay_ram   [0:3];
  (* ram_style = "distributed" *)
  logic [127:0] v_pay_ram   [0:3];

  // Dedicated SDP BRAM36 K (128x128b = 2 RAMB36E2) and V (256x128b = 2 RAMB36E2) with DOA_REG=1.
  (* ram_style = "block", rw_addr_collision = "no" *)
  logic [127:0] k_fifo_mem [0:K_FIFO_DEPTH-1];
  (* direct_reset = "no", extract_reset = "no" *)
  logic [127:0] k_rd_d1_q;
  (* direct_reset = "no", extract_reset = "no" *)
  logic [127:0] k_rd_d2_q;

  (* ram_style = "block", rw_addr_collision = "no" *)
  logic [127:0] v_fifo_mem [0:V_FIFO_DEPTH-1];
  (* direct_reset = "no", extract_reset = "no" *)
  logic [127:0] v_rd_d1_q;
  (* direct_reset = "no", extract_reset = "no" *)
  logic [127:0] v_rd_d2_q;

  logic [127:0] rx_rd_data;

  assign rx_rd_data = rx_fifo_mem[i_rx_rd_ptr];

  // Stage-2 local synchronous reset leaf.
  // rtl-quality: allow sequential-block-without-reset -- Stage-2 synchronous reset register
  always_ff @(posedge i_clk) begin
    local_rst_n_q <= i_rst_n;
  end

  // Local K/V BRAM FIFO pointers (unified hard + soft reset).
  always_ff @(posedge i_clk) begin
    if (!local_rst_n_q) begin
      k_wr_ptr_q <= 7'd0;
      k_rd_ptr_q <= 7'd0;
      v_wr_ptr_q <= 8'd0;
      v_rd_ptr_q <= 8'd0;
    end else if (i_sw_soft_rst) begin
      k_wr_ptr_q <= 7'd0;
      k_rd_ptr_q <= 7'd0;
      v_wr_ptr_q <= 8'd0;
      v_rd_ptr_q <= 8'd0;
    end else begin
      if (i_k_wr_en) begin
        k_wr_ptr_q <= k_wr_ptr_q + 7'd1;
      end
      if (i_k_bram_rd) begin
        k_rd_ptr_q <= k_rd_ptr_q + 7'd1;
      end
      if (i_v_wr_en) begin
        v_wr_ptr_q <= v_wr_ptr_q + 8'd1;
      end
      if (i_v_bram_rd) begin
        v_rd_ptr_q <= v_rd_ptr_q + 8'd1;
      end
    end
  end

  // Isolated single-write-port 4x128b ingress LUTRAM FIFO.
  // rtl-quality: allow sequential-block-without-reset -- canonical single-write distributed RAM
  always_ff @(posedge i_clk) begin
    if (i_rx_wr_en) begin
      rx_fifo_mem[i_rx_wr_ptr] <= i_kv_rd_slice;
    end
  end

  // Isolated single-write-port 4x128b K payload LUTRAM ring.
  // rtl-quality: allow sequential-block-without-reset -- canonical single-write distributed RAM
  always_ff @(posedge i_clk) begin
    if (i_k_pay_wr_en) begin
      k_pay_ram[i_k_pay_wr_ptr] <= k_rd_d2_q;
    end
  end

  // Isolated single-write-port 4x128b V payload LUTRAM ring.
  // rtl-quality: allow sequential-block-without-reset -- canonical single-write distributed RAM
  always_ff @(posedge i_clk) begin
    if (i_v_pay_wr_en) begin
      v_pay_ram[i_v_pay_wr_ptr] <= v_rd_d2_q;
    end
  end

  // Boot QKN-gamma 128b register instantiated only in Slice 0 ([127:0]).
  generate
    if (SLICE_ID == 0) begin : gen_gamma_reg
      (* direct_reset = "no", extract_reset = "no" *)
      logic [127:0] gamma_data_q;

      // rtl-quality: allow sequential-block-without-reset -- reset-free boot gamma slice reg
      always_ff @(posedge i_clk) begin
        if (i_gamma_push) begin
          gamma_data_q <= rx_rd_data;
        end
      end

      assign o_gamma_data = gamma_data_q;
    end else begin : gen_gamma_tieoff
      /* verilator lint_off UNUSEDSIGNAL */
      logic gamma_push_unused;
      /* verilator lint_on UNUSEDSIGNAL */

      assign gamma_push_unused = i_gamma_push;
      assign o_gamma_data      = 128'd0;
    end
  endgenerate

  // Dedicated single-write-port SDP RAMB36E2 K FIFO (128x128b, DOA_REG=1 FWFT).
  // rtl-quality: allow sequential-block-without-reset -- canonical SDP RAMB36E2 with DOA_REG=1
  always_ff @(posedge i_clk) begin
    if (i_k_wr_en) begin
      k_fifo_mem[k_wr_ptr_q] <= rx_rd_data;
    end
    if (i_k_bram_rd) begin
      k_rd_d1_q <= k_fifo_mem[k_rd_ptr_q];
    end
    if (i_k_s1_move) begin
      k_rd_d2_q <= k_rd_d1_q;
    end
  end

  // Dedicated single-write-port SDP RAMB36E2 V FIFO (256x128b, DOA_REG=1 FWFT).
  // rtl-quality: allow sequential-block-without-reset -- canonical SDP RAMB36E2 with DOA_REG=1
  always_ff @(posedge i_clk) begin
    if (i_v_wr_en) begin
      v_fifo_mem[v_wr_ptr_q] <= rx_rd_data;
    end
    if (i_v_bram_rd) begin
      v_rd_d1_q <= v_fifo_mem[v_rd_ptr_q];
    end
    if (i_v_s1_move) begin
      v_rd_d2_q <= v_rd_d1_q;
    end
  end

  assign o_k_d2_w128_q = k_rd_d2_q;
  assign o_k_pay_w128  = k_pay_ram[i_k_pay_rd_ptr];
  assign o_v_d2_w128_q = v_rd_d2_q;
  assign o_v_pay_w128  = v_pay_ram[i_v_pay_rd_ptr];
endmodule
