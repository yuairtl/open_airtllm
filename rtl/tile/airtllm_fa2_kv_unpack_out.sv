// Compact LUTRAM 2-bank header unpacker, shared 4:1 payload mux, and 160b (2g/cyc) output stage.
// RTL_STRUCTURE: behavioral
// RTL_CHILD_INSTANCE_SITES: 0
module airtllm_fa2_kv_unpack_out (
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic         i_clk,
  // K-channel header LUTRAM & payload 4:1 controls and slice inputs
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic         i_k_hdr_wr_en,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic         i_k_hdr_wr_bank,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic [1:0]   i_k_hdr_wr_sub,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic         i_k_hdr_rd_bank,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic [1:0]   i_k_hdr_rd_hi,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic [1:0]   i_k_hdr_rd_lo,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic [1:0]   i_k_pay_sub_sel,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic         i_k_page_emit_fire,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic         i_k_tail_qk_fire,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic         i_k_tail_fwd_fire,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic [15:0]  i_k_page_user,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic [127:0] i_k_d2_s0,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic [127:0] i_k_d2_s1,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic [127:0] i_k_d2_s2,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic [127:0] i_k_d2_s3,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic [127:0] i_k_pay_s0,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic [127:0] i_k_pay_s1,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic [127:0] i_k_pay_s2,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic [127:0] i_k_pay_s3,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic [159:0] i_tail_qk_data,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic [15:0]  i_tail_qk_user,
  // V-channel header LUTRAM & payload 4:1 controls and slice inputs
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic         i_v_hdr_wr_en,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic         i_v_hdr_wr_bank,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic [1:0]   i_v_hdr_wr_sub,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic         i_v_hdr_rd_bank,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic [1:0]   i_v_hdr_rd_hi,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic [1:0]   i_v_hdr_rd_lo,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic [1:0]   i_v_pay_sub_sel,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic         i_v_page_emit_fire,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic         i_v_tail_vt_fire,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic         i_v_tail_fwd_fire,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic [15:0]  i_v_page_user,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic [127:0] i_v_d2_s0,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic [127:0] i_v_d2_s1,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic [127:0] i_v_d2_s2,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic [127:0] i_v_d2_s3,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic [127:0] i_v_pay_s0,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic [127:0] i_v_pay_s1,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic [127:0] i_v_pay_s2,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic [127:0] i_v_pay_s3,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic [159:0] i_tail_vt_data,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic [15:0]  i_tail_vt_user,
  // Registered 128b tail K/V feeds to u_kv_tail_flush and 160b (2g/cyc) BFP9 outputs
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  output logic [127:0] o_tail_k_data_q,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  output logic [127:0] o_tail_v_data_q,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  output logic [159:0] m_axis_qk_bfp_tdata,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  output logic [15:0]  m_axis_qk_bfp_tuser,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  output logic [159:0] m_axis_vt_bfp9_tdata,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  output logic [15:0]  m_axis_vt_bfp9_tuser
);
  // Single-LUT6 4:1 128b slice selector (zero MUXF7/MUXF8).
  function automatic logic [127:0] sel_slice4_128(
    input logic [127:0] s0,
    input logic [127:0] s1,
    input logic [127:0] s2,
    input logic [127:0] s3,
    input logic [1:0]   sel
  );
    begin
      case (sel)
        2'd0:    sel_slice4_128 = s0;
        2'd1:    sel_slice4_128 = s1;
        2'd2:    sel_slice4_128 = s2;
        default: sel_slice4_128 = s3;
      endcase
    end
  endfunction

  // Single-LUT6 4:1 32b header-pair selector (zero MUXF7/MUXF8).
  function automatic logic [31:0] sel_hdr4_32(
    input logic [127:0] word128,
    input logic [1:0]   sel
  );
    begin
      case (sel)
        2'd0:    sel_hdr4_32 = word128[31:0];
        2'd1:    sel_hdr4_32 = word128[63:32];
        2'd2:    sel_hdr4_32 = word128[95:64];
        default: sel_hdr4_32 = word128[127:96];
      endcase
    end
  endfunction

  // Wire-only bit interleave: 2x16b header + 2x64b payload -> 2x80b BFP9 groups (160b).
  function automatic logic [159:0] assemble_2_bfp9_groups(
    input logic [31:0]  hdr_pair,
    input logic [127:0] pay_slice
  );
    logic [159:0] out_bus;
    logic [15:0]  hdr_g;
    logic [63:0]  pay_g;
    logic [79:0]  grp_w;
    begin
      out_bus = 160'd0;
      for (int g = 0; g < 2; g = g + 1) begin
        hdr_g      = hdr_pair[g * 16 +: 16];
        pay_g      = pay_slice[g * 64 +: 64];
        grp_w[7:0] = hdr_g[7:0];
        for (int i = 0; i < 8; i = i + 1) begin
          grp_w[8 + (i * 9) +: 9] = {hdr_g[8 + i], pay_g[i * 8 +: 8]};
        end
        out_bus[g * 80 +: 80] = grp_w;
      end
      assemble_2_bfp9_groups = out_bus;
    end
  endfunction

  // Isolated single-write-port 8x128b distributed LUTRAM 2-bank header buffers (0 FFs).
  (* ram_style = "distributed" *)
  logic [127:0] k_hdr_ram [0:7];
  (* ram_style = "distributed" *)
  logic [127:0] v_hdr_ram [0:7];

  // Reset-free registered datapath outputs.
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [127:0] tail_k_data_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [127:0] tail_v_data_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [159:0] qk_out_data_q;
  (* direct_reset = "no", extract_reset = "no" *)
  logic [15:0]  qk_out_user_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [159:0] vt_out_data_q;
  (* direct_reset = "no", extract_reset = "no" *)
  logic [15:0]  vt_out_user_q;

  logic [127:0] k_hdr_wr_word;
  logic [127:0] k_hdr_rd_word;
  logic [31:0]  k_hdr_pair;
  logic [127:0] k_pay_sel;
  logic [159:0] k_page_w160;

  logic [127:0] v_hdr_wr_word;
  logic [127:0] v_hdr_rd_word;
  logic [31:0]  v_hdr_pair;
  logic [127:0] v_pay_sel;
  logic [159:0] v_page_w160;

  assign k_hdr_wr_word = sel_slice4_128(
      i_k_d2_s0, i_k_d2_s1, i_k_d2_s2, i_k_d2_s3, i_k_hdr_wr_sub);
  assign k_hdr_rd_word = k_hdr_ram[{i_k_hdr_rd_bank, i_k_hdr_rd_hi}];
  assign k_hdr_pair    = sel_hdr4_32(k_hdr_rd_word, i_k_hdr_rd_lo);
  assign k_pay_sel     = sel_slice4_128(
      i_k_pay_s0, i_k_pay_s1, i_k_pay_s2, i_k_pay_s3, i_k_pay_sub_sel);
  assign k_page_w160   = assemble_2_bfp9_groups(k_hdr_pair, k_pay_sel);

  assign v_hdr_wr_word = sel_slice4_128(
      i_v_d2_s0, i_v_d2_s1, i_v_d2_s2, i_v_d2_s3, i_v_hdr_wr_sub);
  assign v_hdr_rd_word = v_hdr_ram[{i_v_hdr_rd_bank, i_v_hdr_rd_hi}];
  assign v_hdr_pair    = sel_hdr4_32(v_hdr_rd_word, i_v_hdr_rd_lo);
  assign v_pay_sel     = sel_slice4_128(
      i_v_pay_s0, i_v_pay_s1, i_v_pay_s2, i_v_pay_s3, i_v_pay_sub_sel);
  assign v_page_w160   = assemble_2_bfp9_groups(v_hdr_pair, v_pay_sel);

  // Isolated single-write-port 8x128b K header LUTRAM (2 banks x 4 slices).
  // rtl-quality: allow sequential-block-without-reset -- canonical single-write distributed RAM
  always_ff @(posedge i_clk) begin
    if (i_k_hdr_wr_en) begin
      k_hdr_ram[{i_k_hdr_wr_bank, i_k_hdr_wr_sub}] <= k_hdr_wr_word;
    end
  end

  // Isolated single-write-port 8x128b V header LUTRAM (2 banks x 4 slices).
  // rtl-quality: allow sequential-block-without-reset -- canonical single-write distributed RAM
  always_ff @(posedge i_clk) begin
    if (i_v_hdr_wr_en) begin
      v_hdr_ram[{i_v_hdr_wr_bank, i_v_hdr_wr_sub}] <= v_hdr_wr_word;
    end
  end

  // Output staging registers (shared 4:1 payload mux feeds both Page-8 and Tail).
  // rtl-quality: allow sequential-block-without-reset -- reset-free 160b BFP9 & 128b tail regs
  always_ff @(posedge i_clk) begin
    if (i_k_tail_fwd_fire) begin
      tail_k_data_q <= k_pay_sel;
    end
    if (i_k_page_emit_fire) begin
      qk_out_data_q <= k_page_w160;
      qk_out_user_q <= i_k_page_user;
    end else if (i_k_tail_qk_fire) begin
      qk_out_data_q <= i_tail_qk_data;
      qk_out_user_q <= i_tail_qk_user;
    end

    if (i_v_tail_fwd_fire) begin
      tail_v_data_q <= v_pay_sel;
    end
    if (i_v_page_emit_fire) begin
      vt_out_data_q <= v_page_w160;
      vt_out_user_q <= i_v_page_user;
    end else if (i_v_tail_vt_fire) begin
      vt_out_data_q <= i_tail_vt_data;
      vt_out_user_q <= i_tail_vt_user;
    end
  end

  assign o_tail_k_data_q      = tail_k_data_q;
  assign o_tail_v_data_q      = tail_v_data_q;
  assign m_axis_qk_bfp_tdata  = qk_out_data_q;
  assign m_axis_qk_bfp_tuser  = qk_out_user_q;
  assign m_axis_vt_bfp9_tdata = vt_out_data_q;
  assign m_axis_vt_bfp9_tuser = vt_out_user_q;
endmodule
