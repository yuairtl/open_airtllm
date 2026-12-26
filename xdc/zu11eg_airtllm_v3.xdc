# ==============================================================================
# ZU11EG (XCZU11EG-FFVC1760-2-i) AirtLLM v3 + RGMII-over-LVDS Board Constraints
# - Clean unconstrained placement baseline (board IO, clocks, and scoped CDC only)
# - Native 3-clock accelerator domains:
#     clk_mig0 = 300.12 MHz (DDR4 MIG0 UI), clk_mig1 = 300.12 MHz (DDR4 MIG1 UI),
#     clk_hp   = 250.00 MHz default (225.00 MHz fallback, clk_wiz_hp MMCM),
#     pl_clk0  = 100.00 MHz (PS8 IOPLL control/peripherals)
# - Bank 68 (HP, VCCO = +1.8V): 12 STRAIGHT HP<->HP LVDS differential pairs
#   plus PL UART (M16/M17) with F002 PCB RX/TX crossover compensation
# ==============================================================================

# ------------------------------------------------------------------------------
# 1. PL UART (Bank 68, LVCMOS18) & PL DDR4 Async Reset Outputs
#    F002 PCB wiring: CH342K TXD1 routes to M16 and CH342K RXD1 routes to M17.
# ------------------------------------------------------------------------------
set_property PACKAGE_PIN M16 [get_ports UART_0_rxd]
set_property PACKAGE_PIN M17 [get_ports UART_0_txd]
set_property IOSTANDARD LVCMOS18 [get_ports UART_0_rxd]
set_property IOSTANDARD LVCMOS18 [get_ports UART_0_txd]

# Asynchronous external UART pins (axi_uartlite provides internal RX sync).
set_false_path -from [get_ports UART_0_rxd]
set_false_path -to [get_ports UART_0_txd]

# Asynchronous slow DDR4 reset_n control outputs (DDR4 IO constrained by MIG).
set_false_path -to [get_ports ddr4_rtl_0_reset_n]
set_false_path -to [get_ports ddr4_rtl_1_reset_n]

# ------------------------------------------------------------------------------
# 2. RGMII-over-LVDS RX (ZU2CG -> ZU11EG, Bank 68, 6 pairs, 125 MHz DDR)
#    RXC lands on Bank 68 Global Clock (GC) differential pair E15/D14.
# ------------------------------------------------------------------------------
set_property PACKAGE_PIN E15 [get_ports i_rgmii_rxc_p]
set_property PACKAGE_PIN D14 [get_ports i_rgmii_rxc_n]
set_property PACKAGE_PIN G18 [get_ports i_rgmii_rx_ctl_p]
set_property PACKAGE_PIN F18 [get_ports i_rgmii_rx_ctl_n]
set_property PACKAGE_PIN G17 [get_ports {i_rgmii_rxd_p[0]}]
set_property PACKAGE_PIN F17 [get_ports {i_rgmii_rxd_n[0]}]
set_property PACKAGE_PIN D13 [get_ports {i_rgmii_rxd_p[1]}]
set_property PACKAGE_PIN C13 [get_ports {i_rgmii_rxd_n[1]}]
set_property PACKAGE_PIN D18 [get_ports {i_rgmii_rxd_p[2]}]
set_property PACKAGE_PIN C18 [get_ports {i_rgmii_rxd_n[2]}]
set_property PACKAGE_PIN L17 [get_ports {i_rgmii_rxd_p[3]}]
set_property PACKAGE_PIN K17 [get_ports {i_rgmii_rxd_n[3]}]

set_property IOSTANDARD LVDS [get_ports {i_rgmii_rxc_p i_rgmii_rxc_n i_rgmii_rx_ctl_p i_rgmii_rx_ctl_n i_rgmii_rxd_p[*] i_rgmii_rxd_n[*]}]
set_property DIFF_TERM_ADV TERM_100 [get_ports {i_rgmii_rxc_p i_rgmii_rxc_n i_rgmii_rx_ctl_p i_rgmii_rx_ctl_n i_rgmii_rxd_p[*] i_rgmii_rxd_n[*]}]

# ------------------------------------------------------------------------------
# 3. RGMII-over-LVDS TX (ZU11EG -> ZU2CG, Bank 68, 6 pairs, 125 MHz DDR)
# ------------------------------------------------------------------------------
set_property PACKAGE_PIN C15 [get_ports o_rgmii_txc_p]
set_property PACKAGE_PIN B15 [get_ports o_rgmii_txc_n]
set_property PACKAGE_PIN J16 [get_ports o_rgmii_tx_ctl_p]
set_property PACKAGE_PIN H16 [get_ports o_rgmii_tx_ctl_n]
set_property PACKAGE_PIN G16 [get_ports {o_rgmii_txd_p[0]}]
set_property PACKAGE_PIN F15 [get_ports {o_rgmii_txd_n[0]}]
set_property PACKAGE_PIN A14 [get_ports {o_rgmii_txd_p[1]}]
set_property PACKAGE_PIN A13 [get_ports {o_rgmii_txd_n[1]}]
set_property PACKAGE_PIN C16 [get_ports {o_rgmii_txd_p[2]}]
set_property PACKAGE_PIN B16 [get_ports {o_rgmii_txd_n[2]}]
set_property PACKAGE_PIN B17 [get_ports {o_rgmii_txd_p[3]}]
set_property PACKAGE_PIN A17 [get_ports {o_rgmii_txd_n[3]}]

set_property IOSTANDARD LVDS [get_ports {o_rgmii_txc_p o_rgmii_txc_n o_rgmii_tx_ctl_p o_rgmii_tx_ctl_n o_rgmii_txd_p[*] o_rgmii_txd_n[*]}]

# ------------------------------------------------------------------------------
# 4. RGMII-over-LVDS 125 MHz DDR Source-Synchronous Timing
#    Peer TX forwards clock +22.5 deg (+0.500 ns) after data; combined with
#    UltraScale+ IBUFDS->BUFG->IDDRE1 clock insertion (~1.5 ns), sampling lands
#    centered (~2.0 ns) in the 4.0 ns DDR UI with +/-0.500 ns skew budget.
# ------------------------------------------------------------------------------
create_clock -period 8.000 -name rgmii_rx_clk [get_ports i_rgmii_rxc_p]

set_input_delay -clock [get_clocks rgmii_rx_clk] -max 4.000 [get_ports {i_rgmii_rx_ctl_p i_rgmii_rxd_p[*]}]
set_input_delay -clock [get_clocks rgmii_rx_clk] -min 3.000 [get_ports {i_rgmii_rx_ctl_p i_rgmii_rxd_p[*]}]
set_input_delay -clock [get_clocks rgmii_rx_clk] -clock_fall -max 4.000 -add_delay [get_ports {i_rgmii_rx_ctl_p i_rgmii_rxd_p[*]}]
set_input_delay -clock [get_clocks rgmii_rx_clk] -clock_fall -min 3.000 -add_delay [get_ports {i_rgmii_rx_ctl_p i_rgmii_rxd_p[*]}]

create_generated_clock -name rgmii_tx_clk_out \
  -source [get_pins -filter {REF_PIN_NAME == clk_tx_125m_quad} -of_objects [get_cells -hier -filter {NAME =~ *clk_wiz_lvds}]] \
  -divide_by 1 [get_ports o_rgmii_txc_p]

set_output_delay -clock [get_clocks rgmii_tx_clk_out] -max 3.500 [get_ports {o_rgmii_tx_ctl_p o_rgmii_txd_p[*]}]
set_output_delay -clock [get_clocks rgmii_tx_clk_out] -min 1.500 [get_ports {o_rgmii_tx_ctl_p o_rgmii_txd_p[*]}]
set_output_delay -clock [get_clocks rgmii_tx_clk_out] -clock_fall -max 3.500 -add_delay [get_ports {o_rgmii_tx_ctl_p o_rgmii_txd_p[*]}]
set_output_delay -clock [get_clocks rgmii_tx_clk_out] -clock_fall -min 1.500 -add_delay [get_ports {o_rgmii_tx_ctl_p o_rgmii_txd_p[*]}]

# ------------------------------------------------------------------------------
# 5. Scoped CDC Timing Ownership (Zero Blanket Clock-Domain Exceptions)
#    - clk_hp <-> clk_mig0 / clk_mig1 : encapsulated in XPM_FIFO_ASYNC & XPM_CDC
#      inside u_cdc_ch0 / u_cdc_ch1 (built-in pin-scoped XPM constraints).
#    - rgmii_rx_clk <-> pl_clk0 <-> clk_tx_125m : encapsulated in XPM_CDC inside
#      rgmii_lvds_bridge_core (built-in pin-scoped XPM constraints).
#    - pl_clk0 <-> clk_hp (AXI-Lite CSR) : handled by axi_interconnect clock
#      converter scoped constraints.
#    - Level-held o_irq (clk_hp -> pl_clk0) : proven 2FF ASYNC_REG synchronizer
#      inside airtllm_irq_sync_100m (u_irq_sync_100m/irq_sync_q_reg); constrain
#      ONLY clk_hp -> irq_sync_q_reg datapath to 4.000 ns (1 clk_hp period @
#      250 MHz) so Vivado does not force a fractional MMCM-to-PL0 synchronous
#      edge check (e.g. 0.444 ns @ 225 MHz) while keeping pl_clk0 reset untouched.
# ------------------------------------------------------------------------------
set_max_delay -datapath_only \
  -from [get_clocks -of_objects [get_pins -hier -filter {NAME =~ *clk_wiz_hp*/clk_hp}]] \
  -to [get_cells -hier -filter {NAME =~ *airtllm_v3*irq_sync_q_reg*}] \
  4.000
