// Registers 125 MHz GMII transmit nibbles and control bits before RGMII DDR output IOBs.
// RTL_STRUCTURE: behavioral
// RTL_CHILD_INSTANCE_SITES: 0
module rgmii_lvds_tx (
  (* airtl_clk = "i_clk_tx", airtl_rst = "none" *)
  input  logic       i_clk_tx,
  (* airtl_clk = "i_clk_tx", airtl_rst = "none" *)
  input  logic       i_rst_tx_n,
  (* airtl_clk = "i_clk_tx", airtl_rstn = "i_rst_tx_n" *)
  input  logic [7:0] i_gmii_txd,
  (* airtl_clk = "i_clk_tx", airtl_rstn = "i_rst_tx_n" *)
  input  logic       i_gmii_tx_en,
  (* airtl_clk = "i_clk_tx", airtl_rstn = "i_rst_tx_n" *)
  input  logic       i_gmii_tx_er,
  (* airtl_clk = "i_clk_tx", airtl_rstn = "i_rst_tx_n" *)
  output logic [3:0] o_tx_data_rise_q,
  (* airtl_clk = "i_clk_tx", airtl_rstn = "i_rst_tx_n" *)
  output logic [3:0] o_tx_data_fall_q,
  (* airtl_clk = "i_clk_tx", airtl_rstn = "i_rst_tx_n" *)
  output logic       o_tx_ctl_rise_q,
  (* airtl_clk = "i_clk_tx", airtl_rstn = "i_rst_tx_n" *)
  output logic       o_tx_ctl_fall_q
);
  logic [3:0] tx_data_rise_q;
  logic [3:0] tx_data_fall_q;
  logic       tx_ctl_rise_q;
  logic       tx_ctl_fall_q;

  // Register GMII transmit signals in the 0-degree 125 MHz domain before IOB ODDRE1.
  always_ff @(posedge i_clk_tx) begin
    if (!i_rst_tx_n) begin
      tx_data_rise_q <= '0;
      tx_data_fall_q <= '0;
      tx_ctl_rise_q  <= 1'b0;
      tx_ctl_fall_q  <= 1'b0;
    end else begin
      tx_data_rise_q <= i_gmii_txd[3:0];
      tx_data_fall_q <= i_gmii_txd[7:4];
      tx_ctl_rise_q  <= i_gmii_tx_en;
      tx_ctl_fall_q  <= i_gmii_tx_en ^ i_gmii_tx_er;
    end
  end

  assign o_tx_data_rise_q = tx_data_rise_q;
  assign o_tx_data_fall_q = tx_data_fall_q;
  assign o_tx_ctl_rise_q  = tx_ctl_rise_q;
  assign o_tx_ctl_fall_q  = tx_ctl_fall_q;
endmodule
