// Reconstructs registered 8-bit GMII receive signals from DDR RGMII IOB samples.
// RTL_STRUCTURE: behavioral
// RTL_CHILD_INSTANCE_SITES: 0
module rgmii_lvds_rx (
  (* airtl_clk = "i_clk_rx", airtl_rst = "none" *)
  input  logic       i_clk_rx,
  (* airtl_clk = "i_clk_rx", airtl_rst = "none" *)
  input  logic       i_rst_rx_n,
  (* airtl_clk = "i_clk_rx", airtl_rstn = "i_rst_rx_n" *)
  input  logic [3:0] i_rx_data_rise,
  (* airtl_clk = "i_clk_rx", airtl_rstn = "i_rst_rx_n" *)
  input  logic [3:0] i_rx_data_fall,
  (* airtl_clk = "i_clk_rx", airtl_rstn = "i_rst_rx_n" *)
  input  logic       i_rx_ctl_rise,
  (* airtl_clk = "i_clk_rx", airtl_rstn = "i_rst_rx_n" *)
  input  logic       i_rx_ctl_fall,
  (* airtl_clk = "i_clk_rx", airtl_rstn = "i_rst_rx_n" *)
  output logic [7:0] o_gmii_rxd_q,
  (* airtl_clk = "i_clk_rx", airtl_rstn = "i_rst_rx_n" *)
  output logic       o_gmii_rx_dv_q,
  (* airtl_clk = "i_clk_rx", airtl_rstn = "i_rst_rx_n" *)
  output logic       o_gmii_rx_er_q
);
  logic [7:0] gmii_rxd_q;
  logic       gmii_rx_dv_q;
  logic       gmii_rx_er_q;

  always_ff @(posedge i_clk_rx) begin
    if (!i_rst_rx_n) begin
      gmii_rxd_q   <= '0;
      gmii_rx_dv_q <= 1'b0;
      gmii_rx_er_q <= 1'b0;
    end else begin
      gmii_rxd_q   <= {i_rx_data_fall, i_rx_data_rise};
      gmii_rx_dv_q <= i_rx_ctl_rise;
      gmii_rx_er_q <= i_rx_ctl_rise ^ i_rx_ctl_fall;
    end
  end

  assign o_gmii_rxd_q   = gmii_rxd_q;
  assign o_gmii_rx_dv_q = gmii_rx_dv_q;
  assign o_gmii_rx_er_q = gmii_rx_er_q;
endmodule
