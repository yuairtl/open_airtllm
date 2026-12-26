// Single-write-port MoE Gate memories (BRAM36 for large tables, distributed/FF for small).
// RTL_STRUCTURE: behavioral
// RTL_CHILD_INSTANCE_SITES: 0
module airtllm_moe_gate_mem (
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic         i_clk,
  // bias_mem: 8 x 128b single-write distributed LUTRAM + registered 4:1 lane select (3c)
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic         i_bias_wr_en,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic [2:0]   i_bias_wr_addr,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic [127:0] i_bias_wr_data,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic [4:0]   i_bias_rd_exp,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  output logic [31:0]  o_bias_rd_q,
  // bkt_cnt_q: 32 x 7b pure FF register array (224b, 0 BRAM, 0 LUTRAM, 2-cycle read)
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic         i_cnt_wr_en,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic [4:0]   i_cnt_wr_addr,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic [6:0]   i_cnt_wr_data,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic [4:0]   i_cnt_rd_addr,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  output logic [6:0]   o_cnt_rd_q,
  // bkt_entry_mem: 2048 x 8b SDP BRAM36 (DOA_REG=1, 2-cycle read, reset-free)
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic         i_bkt_wr_en,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic [10:0]  i_bkt_wr_addr,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic [7:0]   i_bkt_wr_data,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic [10:0]  i_bkt_rd_addr,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  output logic [7:0]   o_bkt_rd_q,
  // top4_w_mem: 256 x 32b SDP BRAM36 (DOA_REG=1, 2-cycle read, reset-free)
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic         i_wgt_wr_en,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic [7:0]   i_wgt_wr_addr,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic [31:0]  i_wgt_wr_data,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic [7:0]   i_wgt_rd_addr,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  output logic [31:0]  o_wgt_rd_q
);
  // 8 x 128b single-write distributed LUTRAM (returns 2.0 BRAM36, keeps 2c + 1c lane pipe).
  (* ram_style = "distributed" *)
  logic [127:0] bias_mem [0:7];
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [127:0] bias_s1_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [127:0] bias_s2_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [1:0]   bias_lane_s1_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [1:0]   bias_lane_s2_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [31:0]  bias_rd_q;

  // 32 x 7b pure FF register array (224b, returns 0.5 BRAM36, 0 LUTRAM, 2c read pipe).
  (* ram_style = "registers", direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [6:0]   bkt_cnt_q [0:31];
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [6:0]   cnt_s1_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [6:0]   cnt_s2_q;

  // 2048 x 8b SDP BRAM36 (16 Kb, DOA_REG=1, RSTRAM/RSTREG=0).
  (* ram_style = "block", rw_addr_collision = "no" *)
  logic [7:0]   bkt_entry_mem [0:2047];
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [7:0]   bkt_s1_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [7:0]   bkt_s2_q;

  // 256 x 32b SDP BRAM36 (8 Kb, DOA_REG=1, RSTRAM/RSTREG=0).
  (* ram_style = "block", rw_addr_collision = "no" *)
  logic [31:0]  top4_w_mem [0:255];
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [31:0]  wgt_s1_q;
  (* direct_reset = "no", extract_reset = "no", shreg_extract = "no" *)
  logic [31:0]  wgt_s2_q;

  // Isolated single-write-port 8 x 128b distributed LUTRAM bias_mem (2c sync read).
  // rtl-quality: allow sequential-block-without-reset -- reset-free distributed LUTRAM bias_mem
  always_ff @(posedge i_clk) begin
    if (i_bias_wr_en) begin
      bias_mem[i_bias_wr_addr] <= i_bias_wr_data;
    end
    bias_s1_q <= bias_mem[i_bias_rd_exp[4:2]];
    bias_s2_q <= bias_s1_q;
  end

  // Registered 4:1 FP32 lane select after bias_mem 2-cycle read (3 cycles total).
  // rtl-quality: allow sequential-block-without-reset -- reset-free bias lane select pipe
  always_ff @(posedge i_clk) begin
    bias_lane_s1_q <= i_bias_rd_exp[1:0];
    bias_lane_s2_q <= bias_lane_s1_q;
    case (bias_lane_s2_q)
      2'd0:    bias_rd_q <= bias_s2_q[31:0];
      2'd1:    bias_rd_q <= bias_s2_q[63:32];
      2'd2:    bias_rd_q <= bias_s2_q[95:64];
      default: bias_rd_q <= bias_s2_q[127:96];
    endcase
  end

  // Pure FF 32 x 7b bucket count register array (0 BRAM, 0 LUTRAM, 2c read pipe).
  // rtl-quality: allow sequential-block-without-reset -- reset-free pure FF bkt_cnt_q array
  always_ff @(posedge i_clk) begin
    if (i_cnt_wr_en) begin
      bkt_cnt_q[i_cnt_wr_addr] <= i_cnt_wr_data;
    end
    cnt_s1_q <= bkt_cnt_q[i_cnt_rd_addr];
    cnt_s2_q <= cnt_s1_q;
  end

  // Isolated single-write-port 2048 x 8b SDP BRAM36 bkt_entry_mem (DOA_REG=1).
  // rtl-quality: allow sequential-block-without-reset -- reset-free BRAM36 bkt_entry_mem DOA_REG=1
  always_ff @(posedge i_clk) begin
    if (i_bkt_wr_en) begin
      bkt_entry_mem[i_bkt_wr_addr] <= i_bkt_wr_data;
    end
    bkt_s1_q <= bkt_entry_mem[i_bkt_rd_addr];
    bkt_s2_q <= bkt_s1_q;
  end

  // Isolated single-write-port 256 x 32b SDP BRAM36 top4_w_mem (DOA_REG=1).
  // rtl-quality: allow sequential-block-without-reset -- reset-free BRAM36 top4_w_mem DOA_REG=1
  always_ff @(posedge i_clk) begin
    if (i_wgt_wr_en) begin
      top4_w_mem[i_wgt_wr_addr] <= i_wgt_wr_data;
    end
    wgt_s1_q <= top4_w_mem[i_wgt_rd_addr];
    wgt_s2_q <= wgt_s1_q;
  end

  assign o_bias_rd_q = bias_rd_q;
  assign o_cnt_rd_q  = cnt_s2_q;
  assign o_bkt_rd_q  = bkt_s2_q;
  assign o_wgt_rd_q  = wgt_s2_q;
endmodule
