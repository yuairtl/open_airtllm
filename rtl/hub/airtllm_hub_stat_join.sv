// Lightweight glue joining sequencer status, NQ/AR perf probes, TopK snoop, and bias done.
// RTL_STRUCTURE: behavioral
// RTL_CHILD_INSTANCE_SITES: 0
module airtllm_hub_stat_join (
  (* airtl_clk = "combinational", airtl_rst = "none" *)
  input  logic [63:0] i_seq_stat_word,
  (* airtl_clk = "combinational", airtl_rst = "none" *)
  input  logic        i_ar_ch2_align_wait,
  (* airtl_clk = "combinational", airtl_rst = "none" *)
  input  logic        i_nq_busy,
  (* airtl_clk = "combinational", airtl_rst = "none" *)
  input  logic        i_nq_err,
  (* airtl_clk = "combinational", airtl_rst = "none" *)
  input  logic        i_topk_valid,
  (* airtl_clk = "combinational", airtl_rst = "none" *)
  input  logic        i_topk_ready,
  (* airtl_clk = "combinational", airtl_rst = "none" *)
  input  logic [31:0] i_moe_route_evt,
  (* airtl_clk = "combinational", airtl_rst = "none" *)
  input  logic        i_bias_valid,
  (* airtl_clk = "combinational", airtl_rst = "none" *)
  input  logic        i_bias_ready,
  (* airtl_clk = "combinational", airtl_rst = "none" *)
  input  logic        i_bias_last,
  (* airtl_clk = "combinational", airtl_rst = "none" *)
  output logic [63:0] o_csr_stat_word,
  (* airtl_clk = "combinational", airtl_rst = "none" *)
  output logic        o_topk_snoop_we,
  (* airtl_clk = "combinational", airtl_rst = "none" *)
  output logic [31:0] o_seq_moe_evt
);
  always_comb begin
    o_csr_stat_word     = i_seq_stat_word;
    o_csr_stat_word[2]  = i_seq_stat_word[2] | i_nq_err;
    o_csr_stat_word[26] = i_seq_stat_word[26] | i_ar_ch2_align_wait;
    o_csr_stat_word[27] = i_seq_stat_word[27] | i_nq_busy;
    o_topk_snoop_we     = i_topk_valid && i_topk_ready;
    o_seq_moe_evt       = i_moe_route_evt;
    o_seq_moe_evt[30]   = i_bias_valid && i_bias_ready && i_bias_last;
  end
endmodule
