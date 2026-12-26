// Uniform 16-column x 24-DSP48E2 reset-free compute bank (384 DSPs per tile).
// RTL_STRUCTURE: wiring
// RTL_CHILD_INSTANCE_SITES: 1
module airtllm_dsp_bank (
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic          i_clk,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic [1535:0] i_dsp_act_bus,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  input  logic [1791:0] i_dsp_wgt_bus,
  (* airtl_clk = "i_clk", airtl_rst = "none" *)
  output logic [3071:0] o_dsp_acc_bus
);
  localparam int unsigned COL_CNT   = airtllm_pkg::N_COLS;
  localparam int unsigned ACT_GRP_W = airtllm_pkg::DSP_ACT_GRP_W;
  localparam int unsigned WGT_COL_W = airtllm_pkg::DSP_WGT_COL_W;
  localparam int unsigned ACC_COL_W = airtllm_pkg::DSP_ACC_COL_W;

  genvar col_idx;
  generate
    for (col_idx = 0; col_idx < COL_CNT; col_idx++) begin : gen_col
      localparam int unsigned ACT_GRP_IDX = col_idx >> 2;

      airtllm_dsp_col u_dsp_col (
        .i_clk         (i_clk),
        .i_col_act_bus (i_dsp_act_bus[ACT_GRP_IDX * ACT_GRP_W +: ACT_GRP_W]),
        .i_col_wgt_pkt (i_dsp_wgt_bus[col_idx * WGT_COL_W +: WGT_COL_W]),
        .o_col_acc_pkt (o_dsp_acc_bus[col_idx * ACC_COL_W +: ACC_COL_W])
      );
    end
  endgenerate
endmodule
