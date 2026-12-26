// Synchronizes level-held clk_hp interrupt into 100 MHz control domain via 2FF ASYNC_REG chain.
// RTL_STRUCTURE: behavioral
// RTL_CHILD_INSTANCE_SITES: 0
module airtllm_irq_sync_100m (
  (* airtl_clk = "i_clk_100m", airtl_rst = "none" *)
  input  wire i_clk_100m,
  (* airtl_clk = "i_clk_100m", airtl_rst = "none" *)
  input  wire i_rst_100m_n,
  (* airtl_clk = "async", airtl_rst = "none" *)
  input  wire i_irq_hp,
  (* airtl_clk = "i_clk_100m", airtl_rstn = "i_rst_100m_n" *)
  output wire o_irq_q
);
  (* ASYNC_REG = "TRUE" *) reg irq_sync_q;
  (* ASYNC_REG = "TRUE" *) reg irq_sync_q2;

  always @(posedge i_clk_100m) begin
    if (!i_rst_100m_n) begin
      irq_sync_q  <= 1'b0;
      irq_sync_q2 <= 1'b0;
    end else begin
      irq_sync_q  <= i_irq_hp;
      irq_sync_q2 <= irq_sync_q;
    end
  end

  assign o_irq_q = irq_sync_q2;
endmodule
