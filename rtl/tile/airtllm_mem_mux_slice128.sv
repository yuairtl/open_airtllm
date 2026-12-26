// Reset-free 128-bit contiguous spatial datapath slice for airtllm_tile_mem_mux.
// RTL_STRUCTURE: behavioral
// RTL_CHILD_INSTANCE_SITES: 0
module airtllm_mem_mux_slice128 #(
  parameter int unsigned SLICE_ID = 0
) (
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic         i_clk,
  // 128b DDR read return stripe and optional QKN-gamma bypass (active on SLICE_ID == 0 only)
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic [127:0] i_mem_rd_ret_slice,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic [127:0] i_act_qkn_data,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic         i_ret_is_qkn,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic         i_rd_out_we,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic         i_rd_skid_sel,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic         i_rd_load_skid,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  output logic [127:0] o_rd_ret_slice_q,
  // 128b direct-write packer hold register and write-output skid stripe
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic [127:0] i_pack_in_data,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic         i_pack_hold_we,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic         i_wr_out_we,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic         i_wr_skid_sel,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic         i_wr_load_skid,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  output logic [127:0] o_mem_wr_slice_q
);
  // Local 128b read-return output and skid registers (reset-free datapath).
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [127:0] rd_ret_data_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [127:0] rd_ret_skid_data_q;

  // Local 128b write-output and skid registers (reset-free datapath).
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [127:0] wr_out_data_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [127:0] wr_skid_data_q;

  logic [127:0] rd_in_word;
  logic [127:0] wr_src_word;

  // Only SLICE_ID == 0 carries 128b QKN-gamma injection; SLICE_ID > 0 has zero QKN mux.
  generate
    if (SLICE_ID == 0) begin : gen_qkn_mux
      assign rd_in_word = i_ret_is_qkn ? i_act_qkn_data : i_mem_rd_ret_slice;
    end else begin : gen_no_qkn_mux
      /* verilator lint_off UNUSEDSIGNAL */
      logic qkn_unused_sink;
      assign qkn_unused_sink = i_ret_is_qkn ^ (^i_act_qkn_data);
      /* verilator lint_on UNUSEDSIGNAL */
      assign rd_in_word = i_mem_rd_ret_slice;
    end
  endgenerate

  // Direct spatial lane packing: slices 0..2 hold pack_hold_q; slice 3 commits directly.
  generate
    if (SLICE_ID < 3) begin : gen_pack_hold
      (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
      logic [127:0] pack_hold_q;

      // rtl-quality: allow sequential-block-without-reset -- reset-free 128b pack hold reg
      always_ff @(posedge i_clk) begin
        if (i_pack_hold_we) begin
          pack_hold_q <= i_pack_in_data;
        end
      end

      assign wr_src_word = pack_hold_q;
    end else begin : gen_pack_direct
      /* verilator lint_off UNUSEDSIGNAL */
      logic pack_we_unused_sink;
      assign pack_we_unused_sink = i_pack_hold_we;
      /* verilator lint_on UNUSEDSIGNAL */
      assign wr_src_word = i_pack_in_data;
    end
  endgenerate

  // Local 128b read-return and write-output registered skid stages (FF skid_sel -> 1 LUT3/bit).
  // rtl-quality: allow sequential-block-without-reset -- reset-free 128b slice skid datapath
  always_ff @(posedge i_clk) begin
    if (i_rd_out_we) begin
      rd_ret_data_q <= i_rd_skid_sel ? rd_ret_skid_data_q : rd_in_word;
    end

    if (i_rd_load_skid) begin
      rd_ret_skid_data_q <= rd_in_word;
    end

    if (i_wr_out_we) begin
      wr_out_data_q <= i_wr_skid_sel ? wr_skid_data_q : wr_src_word;
    end

    if (i_wr_load_skid) begin
      wr_skid_data_q <= wr_src_word;
    end
  end

  assign o_rd_ret_slice_q = rd_ret_data_q;
  assign o_mem_wr_slice_q = wr_out_data_q;
endmodule
