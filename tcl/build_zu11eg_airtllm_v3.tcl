# ==============================================================================
# ZU11EG AirtLLM v3 + RGMII-over-LVDS Build Script (Vivado 2025.2)
# Target Locked : xczu11eg-ffvc1760-2-i
# Build Resource: OOC synth -jobs 12 (default), impl general.maxThreads 8
#
# Architecture Summary:
#  1. Native 3-clock accelerator domains + 100 MHz control domain:
#       - clk_mig0 = 300.12 MHz (DDR4 MIG0 UI -> CH0 tile + PL MIG0 engine)
#       - clk_mig1 = 300.12 MHz (DDR4 MIG1 UI -> CH1 tile + PL MIG1 engine)
#       - clk_hp   = 225.00 MHz silicon signoff default (250.00 MHz Tcl option)
#                    (clk_wiz_hp MMCM -> CH2 tile + VecHub + PS 4xHP engine)
#       - pl_clk0  = 100.00 MHz (PS8 IOPLL -> AXI-Lite IC, GPIO, UART, INTC, LVDS,
#                    and 2FF synchronizer on airtllm_3ch_bd_v o_irq_q)
#  2. Dual 16Gb DDR4-2400 MIGs (MT40A1G16RC-062E, ROW_COLUMN_BANK_INTLV) 1:1
#  3. Zynq PS uses ONLY {S_AXI_HP0_FPD .. S_AXI_HP3_FPD} (4x 128b @ clk_hp),
#     NO S_AXI_HPC0_FPD; OCM safe window routed via HP0 LPS_OCM (0xFFFC_0000).
#  4. CSR map:
#       0xA000_0000 AirtLLM unified CSR (clk_hp via async ctrl_ic bridge)
#       0xA002_0000 Status GPIO (MIG0/1 calib_complete, pl_clk0)
#       0xA003_0000 PL UARTLite (pl_clk0)
#       0xA004_0000 AXI INTC (pl_clk0)
#       0xA005_0000 RGMII-over-LVDS Bridge diagnostics (pl_clk0)
#  5. Implementation strategy: 0-Pblock clean baseline
#       - synth: -directive PerformanceOptimized -control_set_opt_threshold 16
#                -shreg_min_size 3 (top & airtllm_v3 OOC)
#       - impl : opt_design -directive ExploreWithRemap
#                place_design -directive AltSpreadLogic_high -no_bufg_opt
#                route_design -directive AlternateCLBRouting (0 pre-route phys_opt when WNS >= -0.050)
#                general.maxThreads 8
#
# Usage:
#   vivado -mode batch -source build_zu11eg_airtllm_v3.tcl \
#     -tclargs <repo_root> <build_root> [jobs=12] [synth_only=0] [clk_hp_mhz=225]
# ==============================================================================
set repo_root [file normalize [string trim [lindex $argv 0]]]
set build_root    [file normalize [string trim [lindex $argv 1]]]
set jobs          [string trim [lindex $argv 2]]
set synth_only    [string trim [lindex $argv 3]]
set clk_hp_mhz    [string trim [lindex $argv 4]]

if {$repo_root eq "" || $build_root eq ""} {
  error "Usage: build_zu11eg_airtllm_v3.tcl <repo_root> <build_root> [jobs] [synth_only] [clk_hp_mhz]"
}
if {$jobs eq ""}       { set jobs 12 }
if {$synth_only eq ""} { set synth_only 0 }
if {$clk_hp_mhz eq ""} { set clk_hp_mhz 225.000 }
set clk_hp_mhz_val [expr {double($clk_hp_mhz)}]
if {$clk_hp_mhz_val != 250.0 && $clk_hp_mhz_val != 225.0} {
  puts "WARN \[airtllm-build\]: Non-standard clk_hp_mhz=$clk_hp_mhz_val (nominal 250.000 MHz, fallback 225.000 MHz)"
}
set clk_hp_mhz_str [format "%.3f" $clk_hp_mhz_val]

set part       "xczu11eg-ffvc1760-2-i"
set prj_dir    [file join $build_root vivado zu11eg_airtllm_v3]
set out_dir    [file join $build_root output]
set report_dir [file join $out_dir reports]

file mkdir $prj_dir
file mkdir $out_dir
file mkdir $report_dir

puts "AIRTLLM_BUILD_CFG PART=$part CLK_HP_MHZ=$clk_hp_mhz_str JOBS=$jobs SYNTH_ONLY=$synth_only"

# ------------------------------------------------------------------------------
# 1. Create Vivado 2025.2 Project & Add AirtLLM v3 + LVDS RTL Sources
# ------------------------------------------------------------------------------
create_project -force zu11eg_airtllm_v3 [file join $prj_dir project] -part $part
set_property target_language Verilog [current_project]
set_property simulator_language Mixed [current_project]
set_property source_mgmt_mode All [current_project]
set_property XPM_LIBRARIES {XPM_CDC XPM_MEMORY XPM_FIFO} [current_project]

set all_rtl [list]
# Package strictly first, followed by remaining package/math helpers
set pkg_sv [file join $repo_root rtl/pkg/airtllm_pkg.sv]
if {![file exists $pkg_sv]} { error "Missing package file: $pkg_sv" }
lappend all_rtl $pkg_sv
foreach f [lsort [glob -nocomplain -directory [file join $repo_root rtl/pkg] *.sv]] {
  if {[file tail $f] ne "airtllm_pkg.sv"} {
    lappend all_rtl $f
  }
}

foreach req_top {rtl/top/airtllm_irq_sync_100m.v rtl/top/airtllm_3ch_bd_v.v} {
  set fp [file join $repo_root $req_top]
  if {![file exists $fp]} { error "Missing required top RTL file: $fp" }
}

foreach sub {rtl/mem rtl/cdc rtl/tile rtl/hub rtl/top} {
  set sdir [file join $repo_root $sub]
  if {[file isdirectory $sdir]} {
    foreach f [lsort [glob -nocomplain -directory $sdir *.sv *.v]] {
      set bname [file tail $f]
      if {[string match "*_tb.*" $bname] || [string match "tb_*" $bname]} { continue }
      lappend all_rtl $f
    }
  }
}

# Slot-B RGMII-over-LVDS RTL (9 verified verbatim files)
set lvds_rtl_rel [list \
  rtl/lvds_eth/rgmii_lvds_tx_iob.sv \
  rtl/lvds_eth/rgmii_lvds_tx.sv \
  rtl/lvds_eth/rgmii_lvds_rx_iob.sv \
  rtl/lvds_eth/rgmii_lvds_rx.sv \
  rtl/lvds_eth/rgmii_lvds_prbs_gen.sv \
  rtl/lvds_eth/rgmii_lvds_prbs_chk.sv \
  rtl/lvds_eth/rgmii_lvds_diag_axil.sv \
  rtl/lvds_eth/rgmii_lvds_bridge_core.sv \
  rtl/lvds_eth/rgmii_lvds_bridge_bd.v \
]
foreach rel $lvds_rtl_rel {
  set fp [file join $repo_root $rel]
  if {![file exists $fp]} { error "Missing LVDS RTL file: $fp" }
  lappend all_rtl $fp
}

puts "AIRTLLM_RTL_FILE_COUNT=[llength $all_rtl]"
add_files -norecurse $all_rtl
set_property include_dirs [list [file join $repo_root rtl/pkg]] [current_fileset]

# AMD floating_point:7.1 FP32 Add IP (Full_Usage, Latency=8, NonBlocking, 2x DSP48E2)
# Referenced by rtl/pkg/airtllm_fp32_add_p8.sv (`ifdef SYNTHESIS); synthesized once OOC
create_ip -name floating_point -vendor xilinx.com -library ip -version 7.1 -module_name airtllm_fp32_add_ip
set_property -dict [list \
  CONFIG.Operation_Type {Add_Subtract} \
  CONFIG.Add_Sub_Value {Add} \
  CONFIG.A_Precision_Type {Single} \
  CONFIG.C_A_Exponent_Width {8} \
  CONFIG.C_A_Fraction_Width {24} \
  CONFIG.Result_Precision_Type {Single} \
  CONFIG.C_Result_Exponent_Width {8} \
  CONFIG.C_Result_Fraction_Width {24} \
  CONFIG.Flow_Control {NonBlocking} \
  CONFIG.Has_RESULT_TREADY {false} \
  CONFIG.Has_ACLKEN {false} \
  CONFIG.Has_ARESETn {false} \
  CONFIG.C_Rate {1} \
  CONFIG.C_Mult_Usage {Full_Usage} \
  CONFIG.C_Optimization {Speed_Optimized} \
  CONFIG.Maximum_Latency {false} \
  CONFIG.C_Latency {8} \
] [get_ips airtllm_fp32_add_ip]
set_property generate_synth_checkpoint true [get_files airtllm_fp32_add_ip.xci]
generate_target {synthesis} [get_ips airtllm_fp32_add_ip]

update_compile_order -fileset sources_1

# ------------------------------------------------------------------------------
# 2. Create Block Design (system.bd)
# ------------------------------------------------------------------------------
create_bd_design system
current_bd_design system

# External DDR4 & UART interfaces
set ddr_clk0   [create_bd_intf_port -mode Slave  -vlnv xilinx.com:interface:diff_clock_rtl:1.0 ddr_clk0]
set_property -dict [list CONFIG.FREQ_HZ {100000000}] $ddr_clk0
set ddr_clk1   [create_bd_intf_port -mode Slave  -vlnv xilinx.com:interface:diff_clock_rtl:1.0 ddr_clk1]
set_property -dict [list CONFIG.FREQ_HZ {100000000}] $ddr_clk1
set ddr0_port  [create_bd_intf_port -mode Master -vlnv xilinx.com:interface:ddr4_rtl:1.0 ddr4_rtl_0]
set ddr1_port  [create_bd_intf_port -mode Master -vlnv xilinx.com:interface:ddr4_rtl:1.0 ddr4_rtl_1]
set uart0_port [create_bd_intf_port -mode Master -vlnv xilinx.com:interface:uart_rtl:1.0 UART_0]

proc make_lvds_port {name dir width} {
  if {$width > 1} {
    return [create_bd_port -dir $dir -from [expr {$width - 1}] -to 0 $name]
  }
  return [create_bd_port -dir $dir $name]
}
set p_txc_p   [make_lvds_port o_rgmii_txc_p    O 1]
set p_txc_n   [make_lvds_port o_rgmii_txc_n    O 1]
set p_txctl_p [make_lvds_port o_rgmii_tx_ctl_p O 1]
set p_txctl_n [make_lvds_port o_rgmii_tx_ctl_n O 1]
set p_txd_p   [make_lvds_port o_rgmii_txd_p    O 4]
set p_txd_n   [make_lvds_port o_rgmii_txd_n    O 4]
set p_rxc_p   [make_lvds_port i_rgmii_rxc_p    I 1]
set p_rxc_n   [make_lvds_port i_rgmii_rxc_n    I 1]
set p_rxctl_p [make_lvds_port i_rgmii_rx_ctl_p I 1]
set p_rxctl_n [make_lvds_port i_rgmii_rx_ctl_n I 1]
set p_rxd_p   [make_lvds_port i_rgmii_rxd_p    I 4]
set p_rxd_n   [make_lvds_port i_rgmii_rxd_n    I 4]

# Zynq UltraScale+ PS: HPM0 + 4x S_AXI_HP0..3 (NO HPC0!) + GEM0 EMIO + GEM3 + eMMC + QSPI + UART0 + 16Gb DDR4-2400T
set ps [create_bd_cell -type ip -vlnv xilinx.com:ip:zynq_ultra_ps_e:3.5 zynq_ultra_ps_e_0]
set_property -dict [list \
  CONFIG.PSU__USE__M_AXI_GP0 {1} \
  CONFIG.PSU__USE__M_AXI_GP1 {0} \
  CONFIG.PSU__USE__M_AXI_GP2 {0} \
  CONFIG.PSU__MAXIGP0__DATA_WIDTH {128} \
  CONFIG.PSU__USE__S_AXI_GP0 {0} \
  CONFIG.PSU__USE__S_AXI_GP1 {0} \
  CONFIG.PSU__USE__S_AXI_GP6 {0} \
  CONFIG.PSU__USE__IRQ0 {1} \
  CONFIG.PSU__USE__FABRIC__RST {1} \
  CONFIG.PSU__PSS_REF_CLK__FREQMHZ {33.333333} \
  CONFIG.PSU__FPGA_PL0_ENABLE {1} \
  CONFIG.PSU__CRL_APB__PL0_REF_CTRL__FREQMHZ {100} \
  CONFIG.PSU__CRL_APB__PL0_REF_CTRL__SRCSEL {IOPLL} \
  CONFIG.PSU__FPGA_PL1_ENABLE {0} \
  CONFIG.PSU__DDRC__ENABLE {1} \
  CONFIG.PSU__DDRC__MEMORY_TYPE {DDR 4} \
  CONFIG.PSU__DDRC__DEVICE_CAPACITY {16384 MBits} \
  CONFIG.PSU__DDRC__DRAM_WIDTH {16 Bits} \
  CONFIG.PSU__DDRC__SPEED_BIN {DDR4_2400T} \
  CONFIG.PSU__DDRC__ROW_ADDR_COUNT {17} \
  CONFIG.PSU__DDRC__COL_ADDR_COUNT {10} \
  CONFIG.PSU__DDRC__BANK_ADDR_COUNT {2} \
  CONFIG.PSU__DDRC__BG_ADDR_COUNT {1} \
  CONFIG.PSU__DDRC__BUS_WIDTH {64 Bit} \
  CONFIG.PSU__DDRC__RANK_ADDR_COUNT {0} \
  CONFIG.PSU__DDRC__ECC {Disabled} \
  CONFIG.PSU__DDRC__DM_DBI {DM_NO_DBI} \
  CONFIG.PSU__CRF_APB__DDR_CTRL__FREQMHZ {1200} \
  CONFIG.PSU__SD1__PERIPHERAL__ENABLE {1} \
  CONFIG.PSU__SD1__PERIPHERAL__IO {MIO 39 .. 51} \
  CONFIG.PSU__SD1__SLOT_TYPE {eMMC} \
  CONFIG.PSU__SD1__DATA_TRANSFER_MODE {8Bit} \
  CONFIG.PSU__UART0__BAUD_RATE {115200} \
  CONFIG.PSU__UART0__PERIPHERAL__ENABLE {1} \
  CONFIG.PSU__UART0__PERIPHERAL__IO {MIO 34 .. 35} \
  CONFIG.PSU__UART0__MODEM__ENABLE {0} \
  CONFIG.PSU__QSPI__PERIPHERAL__ENABLE {1} \
  CONFIG.PSU__QSPI__PERIPHERAL__MODE {Dual Parallel} \
  CONFIG.PSU__QSPI__PERIPHERAL__IO {MIO 0 .. 12} \
  CONFIG.PSU__QSPI__GRP_FBCLK__ENABLE {1} \
  CONFIG.PSU__QSPI__GRP_FBCLK__IO {MIO 6} \
  CONFIG.PSU__ENET0__PERIPHERAL__ENABLE {1} \
  CONFIG.PSU__ENET0__PERIPHERAL__IO {EMIO} \
  CONFIG.PSU__ENET0__GRP_MDIO__ENABLE {0} \
  CONFIG.PSU__ENET0__FIFO__ENABLE {0} \
  CONFIG.PSU__ENET0__PTP__ENABLE {0} \
  CONFIG.PSU__ENET0__TSU__ENABLE {0} \
  CONFIG.PSU__ENET3__PERIPHERAL__ENABLE {1} \
  CONFIG.PSU__ENET3__PERIPHERAL__IO {MIO 64 .. 75} \
  CONFIG.PSU__ENET3__GRP_MDIO__ENABLE {1} \
  CONFIG.PSU__ENET3__GRP_MDIO__IO {MIO 76 .. 77} \
  CONFIG.PSU__ENET3__FIFO__ENABLE {0} \
  CONFIG.PSU__ENET3__PTP__ENABLE {0} \
  CONFIG.PSU__ENET3__TSU__ENABLE {0} \
  CONFIG.PSU__GEM3_COHERENCY {0} \
  CONFIG.PSU__GEM3_ROUTE_THROUGH_FPD {0} \
  CONFIG.PSU__CRL_APB__GEM3_REF_CTRL__FREQMHZ {125} \
  CONFIG.PSU__CRL_APB__GEM3_REF_CTRL__SRCSEL {IOPLL} \
] $ps

# Dual PL DDR4 MIG cells (configured by cfg_zu11eg_mig_v3.tcl)
set ddr0 [create_bd_cell -type ip -vlnv xilinx.com:ip:ddr4:2.2 ddr4_0]
set ddr1 [create_bd_cell -type ip -vlnv xilinx.com:ip:ddr4:2.2 ddr4_1]

set mig_cfg_tcl [file join $repo_root tcl/cfg_zu11eg_mig_v3.tcl]
if {![file exists $mig_cfg_tcl]} { error "Missing MIG/HP config script: $mig_cfg_tcl" }
source $mig_cfg_tcl

# Single HP MMCM (pl_clk0 100 MHz -> clk_hp 250.000 MHz default / 225.000 MHz fallback)
set clk_hp_ip [create_bd_cell -type ip -vlnv xilinx.com:ip:clk_wiz:6.0 clk_wiz_hp]
set_property -dict [list \
  CONFIG.PRIMITIVE {MMCM} \
  CONFIG.PRIM_IN_FREQ {100.000} \
  CONFIG.PRIM_SOURCE {Global_buffer} \
  CONFIG.CLKIN1_JITTER_PS {100.0} \
  CONFIG.NUM_OUT_CLKS {1} \
  CONFIG.CLKOUT1_USED {true} \
  CONFIG.CLKOUT1_REQUESTED_OUT_FREQ $clk_hp_mhz_str \
  CONFIG.CLKOUT1_REQUESTED_PHASE {0.000} \
  CONFIG.CLK_OUT1_PORT {clk_hp} \
  CONFIG.USE_LOCKED {true} \
  CONFIG.USE_RESET {true} \
  CONFIG.RESET_PORT {resetn} \
  CONFIG.RESET_TYPE {ACTIVE_LOW} \
] $clk_hp_ip

# LVDS TX MMCM (pl_clk0 100 MHz -> 125 MHz 0deg & +22.5deg)
set clk_lvds [create_bd_cell -type ip -vlnv xilinx.com:ip:clk_wiz:6.0 clk_wiz_lvds]
set_property -dict [list \
  CONFIG.PRIMITIVE {MMCM} \
  CONFIG.PRIM_IN_FREQ {100.000} \
  CONFIG.PRIM_SOURCE {Global_buffer} \
  CONFIG.NUM_OUT_CLKS {2} \
  CONFIG.CLKOUT1_USED {true} \
  CONFIG.CLKOUT2_USED {true} \
  CONFIG.CLKOUT1_REQUESTED_OUT_FREQ {125.000} \
  CONFIG.CLKOUT1_REQUESTED_PHASE {0.000} \
  CONFIG.CLK_OUT1_PORT {clk_tx_125m} \
  CONFIG.CLKOUT2_REQUESTED_OUT_FREQ {125.000} \
  CONFIG.CLKOUT2_REQUESTED_PHASE {22.500} \
  CONFIG.CLK_OUT2_PORT {clk_tx_125m_quad} \
  CONFIG.USE_LOCKED {true} \
  CONFIG.USE_RESET {true} \
  CONFIG.RESET_PORT {resetn} \
  CONFIG.RESET_TYPE {ACTIVE_LOW} \
] $clk_lvds

# Resets & Constants
set rst_100  [create_bd_cell -type ip -vlnv xilinx.com:ip:proc_sys_reset:5.0 rst_100]
set rst_hp   [create_bd_cell -type ip -vlnv xilinx.com:ip:proc_sys_reset:5.0 rst_hp]
set rst_125  [create_bd_cell -type ip -vlnv xilinx.com:ip:proc_sys_reset:5.0 rst_125]
set rst_mig0 [create_bd_cell -type ip -vlnv xilinx.com:ip:proc_sys_reset:5.0 rst_mig0]
set rst_mig1 [create_bd_cell -type ip -vlnv xilinx.com:ip:proc_sys_reset:5.0 rst_mig1]

set ps_reset_inv [create_bd_cell -type ip -vlnv xilinx.com:ip:util_vector_logic:2.0 ps_reset_inv]
set_property -dict [list CONFIG.C_OPERATION {not} CONFIG.C_SIZE {1}] $ps_reset_inv
set const0 [create_bd_cell -type ip -vlnv xilinx.com:ip:xlconstant:1.1 const0]
set_property -dict [list CONFIG.CONST_WIDTH {1} CONFIG.CONST_VAL {0}] $const0
set const1 [create_bd_cell -type ip -vlnv xilinx.com:ip:xlconstant:1.1 const1]
set_property -dict [list CONFIG.CONST_WIDTH {1} CONFIG.CONST_VAL {1}] $const1
set const0_2b [create_bd_cell -type ip -vlnv xilinx.com:ip:xlconstant:1.1 const0_lvds_2b]
set_property -dict [list CONFIG.CONST_WIDTH {2} CONFIG.CONST_VAL {0}] $const0_2b

# Status GPIO @ 0xA002_0000: bit0=mig0_calib_complete, bit1=mig1_calib_complete
set status_concat [create_bd_cell -type ip -vlnv xilinx.com:ip:xlconcat:2.1 status_concat]
set_property -dict [list CONFIG.NUM_PORTS {2}] $status_concat
set gpio_stat [create_bd_cell -type ip -vlnv xilinx.com:ip:axi_gpio:2.0 axi_gpio_status]
set_property -dict [list \
  CONFIG.C_GPIO_WIDTH {2} \
  CONFIG.C_ALL_INPUTS {1} \
] $gpio_stat

set uart [create_bd_cell -type ip -vlnv xilinx.com:ip:axi_uartlite:2.0 axi_uartlite_0]
set_property -dict [list \
  CONFIG.C_BAUDRATE {115200} \
  CONFIG.C_DATA_BITS {8} \
  CONFIG.C_USE_PARITY {0} \
  CONFIG.C_S_AXI_ACLK_FREQ_HZ {99999992} \
] $uart

set intc [create_bd_cell -type ip -vlnv xilinx.com:ip:axi_intc:4.1 axi_intc_0]
set_property CONFIG.C_IRQ_CONNECTION {1} $intc

set br         [create_bd_cell -type module -reference rgmii_lvds_bridge_bd rgmii_lvds_bridge_0]
set airtllm_v3 [create_bd_cell -type module -reference airtllm_3ch_bd_v airtllm_v3]

# ------------------------------------------------------------------------------
# 3. Connect Clocks, Resets, MIG0/1, PS HP0..3 (NO HPC0), AXI-Lite & IRQs
# ------------------------------------------------------------------------------
connect_bd_intf_net [get_bd_intf_ports ddr_clk0]   [get_bd_intf_pins $ddr0/C0_SYS_CLK]
connect_bd_intf_net [get_bd_intf_ports ddr_clk1]   [get_bd_intf_pins $ddr1/C0_SYS_CLK]
connect_bd_intf_net [get_bd_intf_ports ddr4_rtl_0] [get_bd_intf_pins $ddr0/C0_DDR4]
connect_bd_intf_net [get_bd_intf_ports ddr4_rtl_1] [get_bd_intf_pins $ddr1/C0_DDR4]
connect_bd_net [get_bd_pins $const0/dout] [get_bd_pins $ddr0/sys_rst] [get_bd_pins $ddr1/sys_rst]

# PS Reset & MMCM locks
connect_bd_net [get_bd_pins $ps/pl_resetn0] \
  [get_bd_pins $ps_reset_inv/Op1] \
  [get_bd_pins $clk_hp_ip/resetn] \
  [get_bd_pins $clk_lvds/resetn]

connect_bd_net [get_bd_pins $ps_reset_inv/Res] \
  [get_bd_pins $rst_100/ext_reset_in] \
  [get_bd_pins $rst_hp/ext_reset_in] \
  [get_bd_pins $rst_125/ext_reset_in]

connect_bd_net [get_bd_pins $clk_hp_ip/locked] [get_bd_pins $rst_hp/dcm_locked]
connect_bd_net [get_bd_pins $clk_lvds/locked]  [get_bd_pins $rst_125/dcm_locked] [get_bd_pins $br/i_mmcm_locked]

# 100 MHz PL0 domain (includes airtllm_3ch_bd_v 100M IRQ synchronizer)
connect_bd_net [get_bd_pins $ps/pl_clk0] \
  [get_bd_pins $clk_hp_ip/clk_in1] \
  [get_bd_pins $clk_lvds/clk_in1] \
  [get_bd_pins $rst_100/slowest_sync_clk] \
  [get_bd_pins $ps/maxihpm0_fpd_aclk] \
  [get_bd_pins $gpio_stat/s_axi_aclk] \
  [get_bd_pins $uart/s_axi_aclk] \
  [get_bd_pins $intc/s_axi_aclk] \
  [get_bd_pins $br/s_axi_aclk] \
  [get_bd_pins $airtllm_v3/i_clk_100m]

connect_bd_net [get_bd_pins $rst_100/peripheral_aresetn] \
  [get_bd_pins $gpio_stat/s_axi_aresetn] \
  [get_bd_pins $uart/s_axi_aresetn] \
  [get_bd_pins $intc/s_axi_aresetn] \
  [get_bd_pins $br/s_axi_aresetn] \
  [get_bd_pins $airtllm_v3/i_rst_100m_n]

# clk_hp domain (250 MHz default / 225 MHz fallback) -> rst_hp + airtllm_v3 + PS HP0..3
connect_bd_net [get_bd_pins $clk_hp_ip/clk_hp] \
  [get_bd_pins $rst_hp/slowest_sync_clk] \
  [get_bd_pins $airtllm_v3/i_clk_hp]
connect_bd_net [get_bd_pins $rst_hp/peripheral_aresetn] [get_bd_pins $airtllm_v3/i_rst_hp_n]

# Configure dual PL-MIG + 4x 128b PS-HP0..3 (NO HPC0) & wire memory interfaces
airtllm_configure_v3_memory_bd $ps $ddr0 $ddr1 $airtllm_v3 [get_bd_pins $clk_hp_ip/clk_hp]

# 300.12 MHz MIG0 & MIG1 domains (1:1 synchronous with CH0 & CH1 tiles)
connect_bd_net [get_bd_pins $ddr0/c0_ddr4_ui_clk] [get_bd_pins $rst_mig0/slowest_sync_clk] [get_bd_pins $airtllm_v3/i_clk_mig0]
connect_bd_net [get_bd_pins $ddr1/c0_ddr4_ui_clk] [get_bd_pins $rst_mig1/slowest_sync_clk] [get_bd_pins $airtllm_v3/i_clk_mig1]
connect_bd_net [get_bd_pins $ddr0/c0_ddr4_ui_clk_sync_rst] [get_bd_pins $rst_mig0/ext_reset_in]
connect_bd_net [get_bd_pins $ddr1/c0_ddr4_ui_clk_sync_rst] [get_bd_pins $rst_mig1/ext_reset_in]
connect_bd_net [get_bd_pins $const1/dout] [get_bd_pins $rst_mig0/dcm_locked] [get_bd_pins $rst_mig1/dcm_locked]
connect_bd_net [get_bd_pins $rst_mig0/peripheral_aresetn] [get_bd_pins $ddr0/c0_ddr4_aresetn] [get_bd_pins $airtllm_v3/i_rst_mig0_n]
connect_bd_net [get_bd_pins $rst_mig1/peripheral_aresetn] [get_bd_pins $ddr1/c0_ddr4_aresetn] [get_bd_pins $airtllm_v3/i_rst_mig1_n]

# Status GPIO inputs (MIG calibration complete only)
connect_bd_net [get_bd_pins $ddr0/c0_init_calib_complete] [get_bd_pins $status_concat/In0]
connect_bd_net [get_bd_pins $ddr1/c0_init_calib_complete] [get_bd_pins $status_concat/In1]
connect_bd_net [get_bd_pins $status_concat/dout]          [get_bd_pins $gpio_stat/gpio_io_i]

# Connect LVDS Bridge & UART
connect_bd_intf_net [get_bd_intf_ports UART_0] [get_bd_intf_pins $uart/UART]
connect_bd_net [get_bd_pins $clk_lvds/clk_tx_125m] \
  [get_bd_pins $rst_125/slowest_sync_clk] \
  [get_bd_pins $br/i_clk_tx] \
  [get_bd_pins $ps/emio_enet0_gmii_tx_clk]
connect_bd_net [get_bd_pins $clk_lvds/clk_tx_125m_quad] [get_bd_pins $br/i_clk_tx_quad]
connect_bd_net [get_bd_pins $rst_125/peripheral_aresetn] [get_bd_pins $br/i_rst_tx_n]

connect_bd_net [get_bd_pins $ps/emio_enet0_gmii_txd]   [get_bd_pins $br/i_ps_gmii_txd]
connect_bd_net [get_bd_pins $ps/emio_enet0_gmii_tx_en] [get_bd_pins $br/i_ps_gmii_tx_en]
connect_bd_net [get_bd_pins $ps/emio_enet0_gmii_tx_er] [get_bd_pins $br/i_ps_gmii_tx_er]
connect_bd_net [get_bd_pins $br/o_clk_rx]              [get_bd_pins $ps/emio_enet0_gmii_rx_clk]
connect_bd_net [get_bd_pins $br/o_ps_gmii_rxd]         [get_bd_pins $ps/emio_enet0_gmii_rxd]
connect_bd_net [get_bd_pins $br/o_ps_gmii_rx_dv]       [get_bd_pins $ps/emio_enet0_gmii_rx_dv]
connect_bd_net [get_bd_pins $br/o_ps_gmii_rx_er]       [get_bd_pins $ps/emio_enet0_gmii_rx_er]
connect_bd_net [get_bd_pins $br/o_ps_gmii_col]         [get_bd_pins $ps/emio_enet0_gmii_col]
connect_bd_net [get_bd_pins $br/o_ps_gmii_crs]         [get_bd_pins $ps/emio_enet0_gmii_crs]
connect_bd_net [get_bd_pins $const0/dout]              [get_bd_pins $ps/emio_enet0_ext_int_in]
connect_bd_net [get_bd_pins $const0_2b/dout]           [get_bd_pins $ps/emio_enet0_tsu_inc_ctrl]

connect_bd_net [get_bd_pins $br/o_rgmii_txc_p]    $p_txc_p
connect_bd_net [get_bd_pins $br/o_rgmii_txc_n]    $p_txc_n
connect_bd_net [get_bd_pins $br/o_rgmii_tx_ctl_p] $p_txctl_p
connect_bd_net [get_bd_pins $br/o_rgmii_tx_ctl_n] $p_txctl_n
connect_bd_net [get_bd_pins $br/o_rgmii_txd_p]    $p_txd_p
connect_bd_net [get_bd_pins $br/o_rgmii_txd_n]    $p_txd_n
connect_bd_net $p_rxc_p   [get_bd_pins $br/i_rgmii_rxc_p]
connect_bd_net $p_rxc_n   [get_bd_pins $br/i_rgmii_rxc_n]
connect_bd_net $p_rxctl_p [get_bd_pins $br/i_rgmii_rx_ctl_p]
connect_bd_net $p_rxctl_n [get_bd_pins $br/i_rgmii_rx_ctl_n]
connect_bd_net $p_rxd_p   [get_bd_pins $br/i_rgmii_rxd_p]
connect_bd_net $p_rxd_n   [get_bd_pins $br/i_rgmii_rxd_n]

# AXI-Lite Control Interconnect (5 targets: unified AirtLLM CSR + 4 board peripherals)
set axil_targets [list \
  [list [get_bd_intf_pins $airtllm_v3/s_axi_ctrl] 0xA0000000 0x00010000 "hp"] \
  [list [get_bd_intf_pins $gpio_stat/S_AXI]       0xA0020000 0x00010000 "pl0"] \
  [list [get_bd_intf_pins $uart/S_AXI]            0xA0030000 0x00010000 "pl0"] \
  [list [get_bd_intf_pins $intc/S_AXI]            0xA0040000 0x00010000 "pl0"] \
  [list [get_bd_intf_pins $br/s_axi]              0xA0050000 0x00010000 "pl0"] \
]
set num_mi [llength $axil_targets]
set ctrl_ic [create_bd_cell -type ip -vlnv xilinx.com:ip:axi_interconnect:2.1 ctrl_ic]
set_property -dict [list CONFIG.NUM_SI {1} CONFIG.NUM_MI $num_mi] $ctrl_ic

connect_bd_net [get_bd_pins $ps/pl_clk0] [get_bd_pins $ctrl_ic/ACLK] [get_bd_pins $ctrl_ic/S00_ACLK]
connect_bd_net [get_bd_pins $rst_100/peripheral_aresetn] [get_bd_pins $ctrl_ic/ARESETN] [get_bd_pins $ctrl_ic/S00_ARESETN]
connect_bd_intf_net [get_bd_intf_pins $ps/M_AXI_HPM0_FPD] [get_bd_intf_pins $ctrl_ic/S00_AXI]

for {set m 0} {$m < $num_mi} {incr m} {
  lassign [lindex $axil_targets $m] sink_intf addr_off addr_rng dom
  set mi_str [format "M%02d" $m]
  if {$dom eq "hp"} {
    connect_bd_net [get_bd_pins $clk_hp_ip/clk_hp] [get_bd_pins $ctrl_ic/${mi_str}_ACLK]
    connect_bd_net [get_bd_pins $rst_hp/peripheral_aresetn] [get_bd_pins $ctrl_ic/${mi_str}_ARESETN]
  } else {
    connect_bd_net [get_bd_pins $ps/pl_clk0] [get_bd_pins $ctrl_ic/${mi_str}_ACLK]
    connect_bd_net [get_bd_pins $rst_100/peripheral_aresetn] [get_bd_pins $ctrl_ic/${mi_str}_ARESETN]
  }
  connect_bd_intf_net [get_bd_intf_pins $ctrl_ic/${mi_str}_AXI] $sink_intf
}

# Interrupts -> axi_intc_0 (100 MHz pl_clk0) -> pl_ps_irq0
set irq_concat [create_bd_cell -type ip -vlnv xilinx.com:ip:xlconcat:2.1 irq_concat]
set_property -dict [list CONFIG.NUM_PORTS {2}] $irq_concat
connect_bd_net [get_bd_pins $airtllm_v3/o_irq_q] [get_bd_pins $irq_concat/In0]
connect_bd_net [get_bd_pins $uart/interrupt]     [get_bd_pins $irq_concat/In1]
connect_bd_net [get_bd_pins $irq_concat/dout]    [get_bd_pins $intc/intr]
connect_bd_net [get_bd_pins $intc/irq]           [get_bd_pins $ps/pl_ps_irq0]

# ------------------------------------------------------------------------------
# 4. Address Map Assignments
# ------------------------------------------------------------------------------
save_bd_design

for {set m 0} {$m < $num_mi} {incr m} {
  lassign [lindex $axil_targets $m] sink_intf addr_off addr_rng dom
  set segs [get_bd_addr_segs -of_objects $sink_intf]
  if {[llength $segs] > 0} {
    assign_bd_address -offset $addr_off -range $addr_rng \
      -target_address_space [get_bd_addr_spaces $ps/Data] \
      [lindex $segs 0] -force
  }
}

airtllm_assign_v3_memory_addresses $ps $ddr0 $ddr1 $airtllm_v3

validate_bd_design
save_bd_design
set bd_file [get_files system.bd]
generate_target all $bd_file

set new_wrapper [make_wrapper -files $bd_file -top -import -force]
puts "AIRTLLM_WRAPPER=$new_wrapper"
set_property top system_wrapper [current_fileset]
update_compile_order -fileset sources_1

# ------------------------------------------------------------------------------
# 5. Add Clean 0-Pblock Board Pin & Timing Constraints
# ------------------------------------------------------------------------------
set ddr_pins_xdc [file join $repo_root xdc/ddr4_mig.pins.xdc]
set board_xdc    [file join $repo_root xdc/zu11eg_airtllm_v3.xdc]

foreach xdc [list $ddr_pins_xdc $board_xdc] {
  if {![file exists $xdc]} { error "Missing constraint file: $xdc" }
}
add_files -fileset constrs_1 -norecurse [list $ddr_pins_xdc $board_xdc]

set_property PROCESSING_ORDER EARLY [get_files $ddr_pins_xdc]
set_property USED_IN_SYNTHESIS false [get_files $ddr_pins_xdc]
set_property USED_IN_IMPLEMENTATION true [get_files $ddr_pins_xdc]

set_property PROCESSING_ORDER LATE [get_files $board_xdc]
set_property USED_IN_SYNTHESIS false [get_files $board_xdc]
set_property USED_IN_IMPLEMENTATION true [get_files $board_xdc]

# ------------------------------------------------------------------------------
# 6. Synthesize (-jobs 12) & Export OOC + Full-Chip 4 Diagnostic Reports
# ------------------------------------------------------------------------------
proc get_timing_metrics {} {
  set ts [report_timing_summary -no_detailed_paths -return_string]
  set wns -999.0; set tns -999.0; set whs -999.0; set ths -999.0; set wpws -999.0; set tpws -999.0
  if {[regexp {WNS\(ns\).*?\n\s*-------.*?\n\s*([-\d.]+)\s+([-\d.]+)\s+\d+\s+\d+\s+([-\d.]+)\s+([-\d.]+)\s+\d+\s+\d+\s+([-\d.]+)\s+([-\d.]+)} $ts -> wns tns whs ths wpws tpws]} {
    return [list $wns $tns $whs $ths $wpws $tpws]
  }
  set wns [get_property SLACK [get_timing_paths -max_paths 1 -setup]]
  set whs [get_property SLACK [get_timing_paths -max_paths 1 -hold]]
  return [list $wns 0.0 $whs 0.0 0.0 0.0]
}

proc export_four_diag_reports {prefix rdir} {
  report_design_analysis -logic_level_distribution \
    -file [file join $rdir "${prefix}logic_level_distribution.rpt"]
  report_high_fanout_nets -max_nets 50 -timing -load_types \
    -file [file join $rdir "${prefix}high_fanout_nets.rpt"]
  report_control_sets -verbose \
    -file [file join $rdir "${prefix}control_sets.rpt"]
  report_utilization -hierarchical -hierarchical_depth 4 -hierarchical_percentages \
    -file [file join $rdir "${prefix}hierarchy_utilization.rpt"]
}

set_property STEPS.SYNTH_DESIGN.ARGS.DIRECTIVE PerformanceOptimized [get_runs synth_1]
set_property STEPS.SYNTH_DESIGN.ARGS.CONTROL_SET_OPT_THRESHOLD 16 [get_runs synth_1]
set_property STEPS.SYNTH_DESIGN.ARGS.SHREG_MIN_SIZE 3 [get_runs synth_1]

# Materialize OOC IP runs BEFORE setting synthesis flags on airtllm_v3 OOC run
create_ip_run [get_ips airtllm_fp32_add_ip]
foreach r [get_runs -quiet airtllm_fp32_add_ip_synth_1] {
  puts "AIRTLLM_SET_OOC_SYNTH_ARGS=$r"
  set_property STEPS.SYNTH_DESIGN.ARGS.DIRECTIVE PerformanceOptimized $r
  set_property STEPS.SYNTH_DESIGN.ARGS.CONTROL_SET_OPT_THRESHOLD 16 $r
  set_property STEPS.SYNTH_DESIGN.ARGS.SHREG_MIN_SIZE 3 $r
  launch_runs $r -jobs $jobs
  wait_on_run $r
  set ip_st [get_property STATUS $r]
  puts "AIRTLLM_FP_ADD_IP_SYNTH_STATUS=$ip_st"
  if {[string first "Complete" $ip_st] < 0} {
    error "airtllm_fp32_add_ip_synth_1 failed: $ip_st"
  }
}

create_ip_run [get_files -of_objects [get_fileset sources_1] $bd_file]
foreach r [get_runs -quiet *airtllm_v3*_synth_1] {
  puts "AIRTLLM_SET_OOC_SYNTH_ARGS=$r"
  set_property STEPS.SYNTH_DESIGN.ARGS.DIRECTIVE PerformanceOptimized $r
  set_property STEPS.SYNTH_DESIGN.ARGS.CONTROL_SET_OPT_THRESHOLD 16 $r
  set_property STEPS.SYNTH_DESIGN.ARGS.SHREG_MIN_SIZE 3 $r
}

launch_runs synth_1 -jobs $jobs
wait_on_run synth_1
set synth_status [get_property STATUS [get_runs synth_1]]
puts "AIRTLLM_SYNTH_STATUS=$synth_status"
if {[string first "Complete" $synth_status] < 0} {
  error "synth_1 failed: $synth_status"
}

# Export 4 OOC diagnostic reports from airtllm_v3 OOC synthesized run
foreach r [get_runs -quiet *airtllm_v3*_synth_1] {
  set ooc_status [get_property STATUS $r]
  puts "AIRTLLM_OOC_RUN=$r STATUS=$ooc_status"
  if {[string first "Complete" $ooc_status] >= 0} {
    open_run $r -name ooc_airtllm_v3
    set_param general.maxThreads 8
    export_four_diag_reports "ooc_" $report_dir
    report_utilization -file [file join $report_dir ooc_utilization.rpt]
    close_design
  }
}

# Open full-chip synthesized design and export full-chip post-synth diagnostics
open_run synth_1
set_param general.maxThreads 8
export_four_diag_reports "post_synth_" $report_dir
report_utilization -file [file join $report_dir post_synth_utilization.rpt]
report_timing_summary -delay_type max -report_unconstrained -max_paths 20 \
  -file [file join $report_dir post_synth_timing_summary.rpt]
report_clock_interaction -file [file join $report_dir post_synth_clock_interaction.rpt]

set synth_xray_tcl [file join $repo_root tcl post_synth_timing_xray.tcl]
if {$synth_only == 1} {
  write_checkpoint -force [file join $out_dir airtllm_v3_post_synth.dcp]
  if {[file exists $synth_xray_tcl]} {
    set saved_argv $argv
    set argv [list "" 0.18 0.45 0]
    if {[catch {source $synth_xray_tcl} xerr]} {
      puts "WARN: post_synth_timing_xray.tcl: $xerr"
    }
    set argv $saved_argv
  }
  lassign [get_timing_metrics] wns tns whs ths wpws tpws
  puts "AIRTLLM_POST_SYNTH_TIMING WNS=$wns TNS=$tns WHS=$whs THS=$ths WPWS=$wpws TPWS=$tpws"
  puts "=== AIRTLLM_V3_SYNTH_ONLY_COMPLETE ==="
  close_project
  exit
}

# ------------------------------------------------------------------------------
# 7. Implementation (0-Pblock Clean Baseline, general.maxThreads 8)
# ------------------------------------------------------------------------------
opt_design -directive ExploreWithRemap
write_checkpoint -force [file join $out_dir airtllm_v3_opt.dcp]
export_four_diag_reports "post_opt_" $report_dir
report_utilization -file [file join $report_dir post_opt_utilization.rpt]
report_qor_suggestions -file [file join $report_dir post_opt_qor_suggestions.rpt]

if {[file exists $synth_xray_tcl]} {
  set saved_argv $argv
  set argv [list "" 0.18 0.45 0]
  if {[catch {source $synth_xray_tcl} xerr]} {
    puts "WARN: post_synth_timing_xray.tcl: $xerr"
  }
  set argv $saved_argv
}

# 0-Pblock clean baseline placement (congestion-aware spreading for >=65% LUT/BRAM density)
place_design -directive AltSpreadLogic_high -no_bufg_opt
write_checkpoint -force [file join $out_dir airtllm_v3_placed.dcp]
report_design_analysis -congestion -file [file join $report_dir placed_congestion.rpt]
lassign [get_timing_metrics] wns tns whs ths wpws tpws
puts "AIRTLLM_AFTER_PLACE WNS=$wns TNS=$tns WHS=$whs THS=$ths WPWS=$wpws TPWS=$tpws"

# Direct AlternateCLBRouting when post-place WNS >= -0.050 ns (avoids pre-route phys_opt bloat)
if {$wns < -0.050} {
  phys_opt_design -directive Explore
  phys_opt_design -clock_opt
  lassign [get_timing_metrics] wns tns whs ths wpws tpws
  puts "AIRTLLM_AFTER_PREROUTE_PHYSOPT WNS=$wns TNS=$tns WHS=$whs THS=$ths WPWS=$wpws TPWS=$tpws"
  write_checkpoint -force [file join $out_dir airtllm_v3_physopt.dcp]
} else {
  puts "AIRTLLM_SKIP_PREROUTE_PHYSOPT WNS=$wns (>= -0.050 ns -> direct AlternateCLBRouting)"
}

route_design -directive AlternateCLBRouting
write_checkpoint -force [file join $out_dir airtllm_v3_routed.dcp]
lassign [get_timing_metrics] wns tns whs ths wpws tpws
puts "AIRTLLM_INITIAL_ROUTE_TIMING WNS=$wns TNS=$tns WHS=$whs THS=$ths WPWS=$wpws TPWS=$tpws"

# WPWS Hard Shield: lock MIG pll_clk/riu_clk & xiphy_rxtx_bitslice/D[1..2] before post-route phys_opt
set mig_clk_nets [get_nets -quiet -hier -filter {NAME =~ *ddr4_*/*pll_clk* || NAME =~ *ddr4_*/*riu_clk*}]
set mig_d12_pins [get_pins -quiet -hier -filter {NAME =~ *xiphy_rxtx_bitslice/D[1] || NAME =~ *xiphy_rxtx_bitslice/D[2]}]
set mig_d12_nets [get_nets -quiet -of_objects $mig_d12_pins]
if {[llength $mig_clk_nets] > 0} { catch {set_property IS_ROUTE_FIXED 1 $mig_clk_nets} }
if {$wpws >= 0 && [llength $mig_d12_nets] > 0} { catch {set_property IS_ROUTE_FIXED 1 $mig_d12_nets} }

# Conditional post-route timing closure passes (skipped when initial route closes)
if {$wns < 0 || $whs < 0} {
  puts "=== PASS1: AggressiveFanoutOpt -> NoTimingRelaxation -> -tns_cleanup ==="
  phys_opt_design -directive AggressiveFanoutOpt
  route_design -directive NoTimingRelaxation
  route_design -tns_cleanup
  lassign [get_timing_metrics] wns tns whs ths wpws tpws
  puts "AIRTLLM_POSTROUTE_PASS1 WNS=$wns TNS=$tns WHS=$whs THS=$ths WPWS=$wpws TPWS=$tpws"
}
if {$wns < 0 || $whs < 0} {
  puts "=== PASS2: -routing_opt -> -clock_opt -> AggressiveExplore -> NoTimingRelaxation -> -tns_cleanup ==="
  phys_opt_design -routing_opt
  phys_opt_design -clock_opt
  phys_opt_design -directive AggressiveExplore
  route_design -directive NoTimingRelaxation
  route_design -tns_cleanup
  lassign [get_timing_metrics] wns tns whs ths wpws tpws
  puts "AIRTLLM_POSTROUTE_PASS2 WNS=$wns TNS=$tns WHS=$whs THS=$ths WPWS=$wpws TPWS=$tpws"
}
if {$wns < 0 || $whs < 0} {
  puts "=== PASS3: targeted phys_opt -> ExploreWithHoldFix -> AggressiveExplore -> -tns_cleanup ==="
  phys_opt_design -placement_opt
  phys_opt_design -critical_cell_opt
  phys_opt_design -lut_opt
  phys_opt_design -critical_pin_opt
  phys_opt_design -equ_drivers_opt
  phys_opt_design -clock_opt
  phys_opt_design -directive ExploreWithHoldFix
  route_design -directive AggressiveExplore
  route_design -tns_cleanup
  lassign [get_timing_metrics] wns tns whs ths wpws tpws
  puts "AIRTLLM_POSTROUTE_PASS3 WNS=$wns TNS=$tns WHS=$whs THS=$ths WPWS=$wpws TPWS=$tpws"
}

if {$whs < 0} {
  puts "=== WHS < 0 ($whs): running post-route hold_fix ==="
  phys_opt_design -hold_fix
  route_design -directive NoTimingRelaxation
  lassign [get_timing_metrics] wns tns whs ths wpws tpws
  puts "AIRTLLM_HOLDFIX_TIMING WNS=$wns TNS=$tns WHS=$whs THS=$ths WPWS=$wpws TPWS=$tpws"
}

set pw_iter 0
while {$wpws < 0 && $pw_iter < 6} {
  incr pw_iter
  puts "=== WPWS < 0 ($wpws) iter $pw_iter: MIG D[1]/D[2] unroute + route_design -preserve ==="
  set pw_str [report_pulse_width -all_violators -return_string]
  set fix_pins {}
  foreach ln [split $pw_str "\n"] {
    if {[regexp {(\S+xiphy_rxtx_bitslice/D)\[[12]\]} $ln -> base]} {
      foreach idx {1 2} {
        set pname "${base}\[${idx}\]"
        if {[lsearch -exact $fix_pins $pname] < 0} { lappend fix_pins $pname }
      }
    }
  }
  if {[llength $fix_pins] == 0} break
  set fix_nets [get_nets -quiet -of_objects [get_pins -quiet $fix_pins]]
  if {[llength $fix_nets] == 0} break
  if {[llength $mig_d12_nets] > 0} { catch {set_property IS_ROUTE_FIXED 1 $mig_d12_nets} }
  catch {set_property IS_ROUTE_FIXED 0 $fix_nets}
  route_design -unroute -nets $fix_nets
  route_design -preserve
  lassign [get_timing_metrics] wns tns whs ths wpws tpws
  puts "AIRTLLM_WPWSFIX_${pw_iter} WNS=$wns TNS=$tns WHS=$whs THS=$ths WPWS=$wpws TPWS=$tpws"
  if {$wpws >= 0 && [llength $mig_d12_nets] > 0} {
    catch {set_property IS_ROUTE_FIXED 1 $mig_d12_nets}
  }
  if {$wns < 0 && $wpws >= 0} {
    phys_opt_design -routing_opt
    route_design -preserve
    route_design -tns_cleanup
    lassign [get_timing_metrics] wns tns whs ths wpws tpws
    puts "AIRTLLM_WPWSFIX_POSTPHYS_${pw_iter} WNS=$wns TNS=$tns WHS=$whs THS=$ths WPWS=$wpws TPWS=$tpws"
  }
}

# ------------------------------------------------------------------------------
# 8. Full-Chip Sign-Off Reports + funcsim Netlist + .bit / .bin / .ltx / .xsa
# ------------------------------------------------------------------------------
export_four_diag_reports "" $report_dir
report_route_status -file [file join $report_dir route_status.rpt]
report_timing_summary -delay_type min_max -report_unconstrained -max_paths 25 -input_pins -routable_nets \
  -file [file join $report_dir timing_summary.rpt]
check_timing -verbose -file [file join $report_dir check_timing.rpt]
report_utilization -file [file join $report_dir utilization.rpt]
report_ram_utilization -file [file join $report_dir ram_utilization.rpt]
report_design_analysis -congestion -file [file join $report_dir congestion.rpt]
report_drc -file [file join $report_dir drc.rpt]
report_cdc -details -file [file join $report_dir cdc.rpt]
report_methodology -file [file join $report_dir methodology.rpt]
report_clock_interaction -file [file join $report_dir clock_interaction.rpt]
report_exceptions -file [file join $report_dir exceptions.rpt]
report_bus_skew -file [file join $report_dir bus_skew.rpt]

set final_dcp     [file join $out_dir zu11eg_airtllm_v3_routed.dcp]
set final_funcsim [file join $out_dir zu11eg_airtllm_v3_funcsim.v]
set final_bit     [file join $out_dir zu11eg_airtllm_v3.bit]
set final_ltx     [file join $out_dir zu11eg_airtllm_v3.ltx]
set final_xsa     [file join $out_dir zu11eg_airtllm_v3.xsa]

write_checkpoint -force $final_dcp
write_verilog -force -mode funcsim $final_funcsim
puts "FINAL_FUNCSIM=$final_funcsim"
puts "AIRTLLM_FINAL_TIMING WNS=$wns TNS=$tns WHS=$whs THS=$ths WPWS=$wpws TPWS=$tpws"

if {$wns < 0 || $whs < 0 || $wpws < 0} {
  set impl_xray_tcl [file join $repo_root tcl post_impl_timing_xray.tcl]
  if {[file exists $impl_xray_tcl]} {
    set saved_argv $argv
    set argv [list "" 25]
    if {[catch {source $impl_xray_tcl} ierr]} {
      puts "WARN: post_impl_timing_xray.tcl: $ierr"
    }
    set argv $saved_argv
  }
  puts "AIRTLLM_TIMING_FAIL_SAVED_FOR_XRAY: $final_dcp"
  error "airtllm_v3 timing sign-off failed: WNS=$wns WHS=$whs WPWS=$wpws"
}

write_bitstream -force $final_bit
if {[llength [get_debug_cores -quiet]] > 0} {
  write_debug_probes -force $final_ltx
  puts "FINAL_LTX=$final_ltx"
} else {
  if {[catch {write_debug_probes -quiet -force $final_ltx} ltx_err]} {
    puts "INFO: No debug cores present; .ltx not emitted ($ltx_err)"
  } elseif {[file exists $final_ltx]} {
    puts "FINAL_LTX=$final_ltx"
  }
}

set impl_dir [get_property DIRECTORY [get_runs impl_1]]
file mkdir $impl_dir
file copy -force $final_bit [file join $impl_dir system_wrapper.bit]
if {[catch {write_hw_platform -fixed -include_bit -force $final_xsa} xsa_err]} {
  puts "WARN: -include_bit fallback ($xsa_err); writing fixed XSA"
  write_hw_platform -fixed -force $final_xsa
}

set bif_path [file join $out_dir bit2bin.bif]
set bfp [open $bif_path w]
puts $bfp "all: { $final_bit }"
close $bfp
set bootgen_bin [auto_execok bootgen]
if {$bootgen_bin eq "" && [file executable /opt/Xilinx/2025.2/Vivado/bin/bootgen]} {
  set bootgen_bin "/opt/Xilinx/2025.2/Vivado/bin/bootgen"
}
if {$bootgen_bin eq ""} {
  error "bootgen binary not found; cannot generate system.bit.bin"
}
if {[catch {exec $bootgen_bin -arch zynqmp -image $bif_path -w -process_bitstream bin} bg_out]} {
  error "bootgen bin conversion failed: $bg_out"
} else {
  set gen_bin "${final_bit}.bin"
  set sys_bin [file join $out_dir system.bit.bin]
  if {[file exists $gen_bin]} {
    file copy -force $gen_bin $sys_bin
    puts "FINAL_BIN=$sys_bin"
  } else {
    error "bootgen did not emit expected $gen_bin"
  }
}

puts "=== AIRTLLM_V3 BUILD COMPLETE ==="
puts "FINAL_BIT=$final_bit"
puts "FINAL_XSA=$final_xsa"
close_project
exit
