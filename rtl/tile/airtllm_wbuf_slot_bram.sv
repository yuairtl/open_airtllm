// Sixteen-column DirectPackMode=1 weight BRAM36 ring and BRAM18 scale cache (DOA_REG=1).
// RTL_STRUCTURE: behavioral
// RTL_CHILD_INSTANCE_SITES: 0
module airtllm_wbuf_slot_bram (
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic          i_clk,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic [511:0]  i_dma_slice_data,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic [3:0]    i_wr_wgt_we_fg,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic [35:0]   i_wr_wgt_addr_fg,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic [3:0]    i_wr_wsc_we_fg,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic [3:0]    i_wr_wsc_w8_fg,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic [19:0]   i_wr_wsc_slot_fg,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic [3:0]    i_wr_wsc_ghalf_fg,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic [3:0]    i_rd_en_fg,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic [35:0]   i_rd_addr_fg,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic          i_rd_valid_d1,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic          i_rd_w8_d1,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic          i_rd_pass_d1,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic          i_rd_kb_is_zero_d1,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic [3:0]    i_rd_k_beat_d1,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  output logic [1023:0] o_wgt_dout_bus,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  output logic [511:0]  o_wsc_rdata_bus,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  output logic          o_wsc_pass_d12,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  output logic          o_wsc_k_beat1_d12,
  // 4x replicated per-4-col-group scale controls (crushes meta_d12_q fanout 512 -> 128)
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  output logic [3:0]    o_wsc_w8_latch_fg_d12,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  output logic [3:0]    o_wsc_w8_fg_d12,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  output logic [3:0]    o_wsc_kbz_fg_d12
);
  localparam int unsigned COL_CNT        = airtllm_pkg::N_COLS;
  localparam int unsigned FG_CNT         = 4;
  localparam int unsigned WGT_BRAM_DEPTH = 512;
  localparam int unsigned WSC_BRAM_DEPTH = 128;
  localparam int unsigned WSC_RD_TAPS    = 8;
  localparam int unsigned META_SRL_TAPS  = 10;
  localparam int unsigned META_W         = 5;

  // 11-cycle pure-FF metadata delay aligning d1 to d12 (5b x 10 taps = 50 FF, 0 [Synth 8-5591]).
  logic [META_W-1:0] meta_in_d1;
  (* shreg_extract = "no", direct_reset = "no", extract_reset = "no" *)
  logic [META_W-1:0] meta_srl_q [0:META_SRL_TAPS-1];
  (* shreg_extract = "no", direct_reset = "no", extract_reset = "no" *)
  logic [1:0]        meta_d12_q;
  (* equivalent_register_removal = "no", shreg_extract = "no",
     direct_reset = "no", extract_reset = "no" *)
  logic [FG_CNT-1:0] wsc_w8_latch_fg_q;
  (* equivalent_register_removal = "no", shreg_extract = "no",
     direct_reset = "no", extract_reset = "no" *)
  logic [FG_CNT-1:0] wsc_w8_fg_q;
  (* equivalent_register_removal = "no", shreg_extract = "no",
     direct_reset = "no", extract_reset = "no" *)
  logic [FG_CNT-1:0] wsc_kbz_fg_q;

  // Shared 1-stage free-running 512-bit DMA write data isolator (0 CE net; BRAM WE gates writes).
  (* shreg_extract = "no", direct_reset = "no", extract_reset = "no" *)
  logic [511:0] dma_wgt_din_q;

  // rtl-quality: allow sequential-block-without-reset -- reset-free weight BRAM write stage FF
  always_ff @(posedge i_clk) begin
    dma_wgt_din_q <= i_dma_slice_data;
  end

  assign meta_in_d1 = {
    i_rd_valid_d1,
    i_rd_w8_d1,
    i_rd_kb_is_zero_d1,
    i_rd_pass_d1,
    i_rd_k_beat_d1[1]
  };

  // rtl-quality: allow sequential-block-without-reset -- reset-free pure-FF d1->d12 metadata pipe
  always_ff @(posedge i_clk) begin
    meta_srl_q[0] <= meta_in_d1;
    for (int tap_idx = 1; tap_idx < META_SRL_TAPS; tap_idx++) begin
      meta_srl_q[tap_idx] <= meta_srl_q[tap_idx - 1];
    end
    meta_d12_q        <= meta_srl_q[META_SRL_TAPS - 1][1:0];
    wsc_w8_latch_fg_q <= {FG_CNT{
      meta_srl_q[META_SRL_TAPS - 1][4] &&
      meta_srl_q[META_SRL_TAPS - 1][3] &&
      meta_srl_q[META_SRL_TAPS - 1][2]
    }};
    wsc_w8_fg_q       <= {FG_CNT{meta_srl_q[META_SRL_TAPS - 1][3]}};
    wsc_kbz_fg_q      <= {FG_CNT{meta_srl_q[META_SRL_TAPS - 1][2]}};
  end

  assign o_wsc_k_beat1_d12     = meta_d12_q[0];
  assign o_wsc_pass_d12        = meta_d12_q[1];
  assign o_wsc_w8_latch_fg_d12 = wsc_w8_latch_fg_q;
  assign o_wsc_w8_fg_d12       = wsc_w8_fg_q;
  assign o_wsc_kbz_fg_d12      = wsc_kbz_fg_q;

  // Per-fanout-group scale read delay (9c: d1->d10) + 1-stage weight/scale write pipelines.
  logic       fg_wgt_wr_en_d1    [0:FG_CNT-1];
  logic [8:0] fg_wgt_wr_addr_d1  [0:FG_CNT-1];
  logic       fg_wsc_rd_en_d10   [0:FG_CNT-1];
  logic [6:0] fg_wsc_rd_addr_d10 [0:FG_CNT-1];
  logic       fg_wsc_od_pend     [0:FG_CNT-1];
  logic       fg_wsc_wr_en_d1    [0:FG_CNT-1];
  logic [6:0] fg_wsc_wr_addr_d1  [0:FG_CNT-1];

  genvar fg_idx;
  generate
    for (fg_idx = 0; fg_idx < FG_CNT; fg_idx++) begin : gen_fg_ctrl
      logic [6:0] fg_rd_hi_d1;
      logic       fg_rd_en_d1;
      logic [6:0] fg_wsc_addr_d1;
      logic [7:0] fg_rd_pkt_d1;
      (* srl_style = "srl_reg", direct_reset = "no", extract_reset = "no" *)
      logic [7:0] fg_rd_srl_q [0:WSC_RD_TAPS-1];
      (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
      logic [7:0] fg_rd_d10_q;

      logic       fg_wsc_we_d0;
      logic       fg_wsc_w8_d0;
      logic [4:0] fg_wsc_slot_d0;
      logic       fg_wsc_ghalf_d0;
      logic       fg_wsc_we_eff_d0;
      logic [6:0] fg_wsc_waddr_d0;

      (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
      logic       wgt_wr_en_q;
      (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
      logic [8:0] wgt_wr_addr_q;
      (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
      logic       od_pend_q;
      (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
      logic [6:0] od_addr_q;
      (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
      logic       wsc_wr_en_q;
      (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
      logic [6:0] wsc_wr_addr_q;

      assign fg_rd_hi_d1 = i_rd_addr_fg[fg_idx * 9 + 2 +: 7];
      // W_INT8 reads scale once on kb==0, k_beat==0; BRAM output holds across k_beat 1..15.
      assign fg_rd_en_d1 = i_rd_en_fg[fg_idx] &&
          ((!i_rd_w8_d1) || (i_rd_kb_is_zero_d1 && (i_rd_k_beat_d1 == 4'd0)));
      assign fg_wsc_addr_d1 = {fg_rd_hi_d1[6:2], i_rd_w8_d1 ? 2'b00 : fg_rd_hi_d1[1:0]};
      assign fg_rd_pkt_d1   = {fg_rd_en_d1, fg_wsc_addr_d1};

      assign fg_wsc_we_d0     = i_wr_wsc_we_fg[fg_idx];
      assign fg_wsc_w8_d0     = i_wr_wsc_w8_fg[fg_idx];
      assign fg_wsc_slot_d0   = i_wr_wsc_slot_fg[fg_idx * 5 +: 5];
      assign fg_wsc_ghalf_d0  = i_wr_wsc_ghalf_fg[fg_idx];
      assign fg_wsc_we_eff_d0 = fg_wsc_we_d0 || od_pend_q;
      assign fg_wsc_waddr_d0  = od_pend_q ? od_addr_q :
          {fg_wsc_slot_d0, (fg_wsc_w8_d0 ? 1'b0 : fg_wsc_ghalf_d0), 1'b0};

      // Pure 9c FF address delay (d1->d10); +2c BRAM DOA_REG=1 -> exact d12!
      // rtl-quality: allow sequential-block-without-reset -- reset-free FF addr & wr pipe
      always_ff @(posedge i_clk) begin
        fg_rd_srl_q[0] <= fg_rd_pkt_d1;
        for (int tap_idx = 1; tap_idx < WSC_RD_TAPS; tap_idx++) begin
          fg_rd_srl_q[tap_idx] <= fg_rd_srl_q[tap_idx - 1];
        end
        fg_rd_d10_q <= fg_rd_srl_q[WSC_RD_TAPS - 1];

        wgt_wr_en_q   <= i_wr_wgt_we_fg[fg_idx];
        wgt_wr_addr_q <= i_wr_wgt_addr_fg[fg_idx * 9 +: 9];

        // NVFP4 scale beats alternate lo/hi halves, so odd 32b word always writes next cycle.
        od_pend_q     <= fg_wsc_we_d0 && (!fg_wsc_w8_d0);
        od_addr_q     <= {fg_wsc_slot_d0, fg_wsc_ghalf_d0, 1'b1};
        wsc_wr_en_q   <= fg_wsc_we_eff_d0;
        wsc_wr_addr_q <= fg_wsc_waddr_d0;
      end

      assign fg_wgt_wr_en_d1[fg_idx]    = wgt_wr_en_q;
      assign fg_wgt_wr_addr_d1[fg_idx]  = wgt_wr_addr_q;
      assign fg_wsc_rd_en_d10[fg_idx]   = fg_rd_d10_q[7];
      assign fg_wsc_rd_addr_d10[fg_idx] = fg_rd_d10_q[6:0];
      assign fg_wsc_od_pend[fg_idx]     = od_pend_q;
      assign fg_wsc_wr_en_d1[fg_idx]    = wsc_wr_en_q;
      assign fg_wsc_wr_addr_d1[fg_idx]  = wsc_wr_addr_q;
    end
  endgenerate

  // Per-column isolated single-write-port BRAM36 weight ring + BRAM18 scale cache (DOA_REG=1).
  genvar col_idx;
  generate
    for (col_idx = 0; col_idx < COL_CNT; col_idx++) begin : gen_slot_col
      localparam int unsigned FG_IDX = col_idx >> 2;

      // Weight 512x64b SDP BRAM36 (1-cycle sync read: d1 -> d2 for t0+3 DSP arrival).
      (* ram_style = "block", rw_addr_collision = "no" *)
      logic [63:0] wgt_col_mem [0:WGT_BRAM_DEPTH-1];
      (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
      logic [63:0] wgt_dout_q;

      logic        col_wgt_we;
      logic [8:0]  col_wgt_wr_addr;
      logic [63:0] col_wgt_din;
      logic        col_rd_en;
      logic [8:0]  col_rd_addr;

      assign col_wgt_we      = fg_wgt_wr_en_d1[FG_IDX];
      assign col_wgt_wr_addr = fg_wgt_wr_addr_d1[FG_IDX];
      assign col_wgt_din     = dma_wgt_din_q[(col_idx % 8) * 64 +: 64];
      assign col_rd_en       = i_rd_en_fg[FG_IDX];
      assign col_rd_addr     = i_rd_addr_fg[FG_IDX * 9 +: 9];

      // rtl-quality: allow sequential-block-without-reset -- reset-free BRAM36 weight ring
      always_ff @(posedge i_clk) begin
        if (col_wgt_we) begin
          wgt_col_mem[col_wgt_wr_addr] <= col_wgt_din;
        end
        if (col_rd_en) begin
          wgt_dout_q <= wgt_col_mem[col_rd_addr];
        end
      end

      assign o_wgt_dout_bus[col_idx * 64 +: 64] = wgt_dout_q;

      // Scale 128x32b SDP RAMB18E2 (0.5 BRAM36/col, DOA_REG=1, registered wr stage, d10->d12).
      (* ram_style = "block", rw_addr_collision = "no" *)
      logic [31:0] wsc_col_mem [0:WSC_BRAM_DEPTH-1];
      (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
      logic [31:0] wsc_bram_d11_q;
      (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
      logic [31:0] wsc_bram_d12_q;
      (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
      logic [31:0] wsc_od_hold_q;
      (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
      logic [31:0] wsc_wr_din_q;

      logic        col_wsc_we;
      logic        col_wsc_w8;
      logic        col_wsc_od_pend;
      logic [31:0] w8_scale_word;
      logic [31:0] nv4_ev_word;
      logic [31:0] nv4_od_word;
      logic [31:0] col_wsc_din_d0;
      logic        col_wsc_wr_en_d1;
      logic [6:0]  col_wsc_waddr_d1;
      logic        col_wsc_rd_en;
      logic [6:0]  col_wsc_rd_addr;

      assign col_wsc_we       = i_wr_wsc_we_fg[FG_IDX];
      assign col_wsc_w8       = i_wr_wsc_w8_fg[FG_IDX];
      assign col_wsc_od_pend  = fg_wsc_od_pend[FG_IDX];
      assign w8_scale_word    = i_dma_slice_data[col_idx * 32 +: 32];
      assign nv4_ev_word      = i_dma_slice_data[(col_idx % 8) * 64 +: 32];
      assign nv4_od_word      = i_dma_slice_data[(col_idx % 8) * 64 + 32 +: 32];
      assign col_wsc_din_d0   = col_wsc_od_pend ? wsc_od_hold_q :
          (col_wsc_w8 ? w8_scale_word : nv4_ev_word);
      assign col_wsc_wr_en_d1 = fg_wsc_wr_en_d1[FG_IDX];
      assign col_wsc_waddr_d1 = fg_wsc_wr_addr_d1[FG_IDX];
      assign col_wsc_rd_en    = fg_wsc_rd_en_d10[FG_IDX];
      assign col_wsc_rd_addr  = fg_wsc_rd_addr_d10[FG_IDX];

      // Dedicated NVFP4 odd-word hold FF + free-running BRAM18 write data isolator.
      // rtl-quality: allow sequential-block-without-reset -- reset-free scale write stage FFs
      always_ff @(posedge i_clk) begin
        if (col_wsc_we && (!col_wsc_w8)) begin
          wsc_od_hold_q <= nv4_od_word;
        end
        wsc_wr_din_q <= col_wsc_din_d0;
      end

      // Dedicated single-write-port RAMB18E2 SDP + DOA_REG=1 (RSTRAM/RSTREG=0, no keep).
      // rtl-quality: allow sequential-block-without-reset -- reset-free BRAM18 scale cache
      always_ff @(posedge i_clk) begin
        if (col_wsc_wr_en_d1) begin
          wsc_col_mem[col_wsc_waddr_d1] <= wsc_wr_din_q;
        end
        if (col_wsc_rd_en) begin
          wsc_bram_d11_q <= wsc_col_mem[col_wsc_rd_addr];
        end
        wsc_bram_d12_q <= wsc_bram_d11_q;
      end

      assign o_wsc_rdata_bus[col_idx * 32 +: 32] = wsc_bram_d12_q;
    end
  endgenerate
endmodule
