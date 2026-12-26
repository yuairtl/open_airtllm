# ==============================================================================
# AirtLLM v3 Memory Subsystem Block Design Configuration (`XCZU11EG-FFVC1760-2-i`)
# 1. Configures dual PL DDR4-2400 MIGs (`ddr4_0`, `ddr4_1`) for physical
#    MLK-CM07 16Gb Micron MT40A1G16RC-062E components (ROW_WIDTH=17 -> 8 GiB/ch
#    = 16 GiB PL DDR4, 833 ps / 9996 ps input -> 300.12 MHz 4:1 UI clock,
#    ROW_COLUMN_BANK_INTLV, 512-bit AXI4, ID_WIDTH=4, CL=17, CWL=12).
#    NOTE: Board MIG pinout is locked verbatim in xdc/ddr4_mig.pins.xdc.
# 2. Configures ZynqMP PS8 to use ONLY the 4 FPD HP slave ports
#    {S_AXI_HP0_FPD .. S_AXI_HP3_FPD} (SAXIGP2..5, 128-bit @ clk_hp).
#    Explicitly disables S_AXI_HPC0_FPD / HPC1 / LPD (NO HPC0!).
# 3. Wires direct 1:1 512-bit AXI4 MIG0/MIG1 and 4x 128-bit AXI4 PS HP0..3
#    interfaces to airtllm_3ch_bd_v, and assigns full PL MIG (2x 8 GiB) +
#    PS DDR_LOW (2 GiB) + PS DDR_HIGH + HP0 LPS_OCM (256 KiB aperture; RTL
#    hardware-clamps writes to safe 168 KiB window [0xFFFC_0000, 0xFFFE_A000)).
# ==============================================================================

proc airtllm_configure_v3_memory_bd {ps ddr0 ddr1 airtllm_cell clk_hp_pin} {
  # 1. Configure dual PL DDR4-2400 MIGs (300.12 MHz UI clock, 512b AXI4)
  foreach mig [list $ddr0 $ddr1] {
    set_property -dict [list \
      CONFIG.C0.DDR4_TimePeriod {833} \
      CONFIG.C0.DDR4_InputClockPeriod {9996} \
      CONFIG.C0.DDR4_MemoryType {Components} \
      CONFIG.C0.DDR4_MemoryPart {MT40A1G16RC-062E} \
      CONFIG.C0.DDR4_DataWidth {64} \
      CONFIG.C0.DDR4_DataMask {DM_NO_DBI} \
      CONFIG.C0.DDR4_Ecc {false} \
      CONFIG.C0.DDR4_CasLatency {17} \
      CONFIG.C0.DDR4_CasWriteLatency {12} \
      CONFIG.C0.DDR4_AxiSelection {true} \
      CONFIG.C0.DDR4_AxiDataWidth {512} \
      CONFIG.C0.DDR4_AxiAddressWidth {33} \
      CONFIG.C0.DDR4_AxiIDWidth {4} \
      CONFIG.C0.DDR4_AxiArbitrationScheme {RD_PRI_REG} \
      CONFIG.C0.DDR4_AxiNarrowBurst {false} \
      CONFIG.C0.DDR4_Mem_Add_Map {ROW_COLUMN_BANK_INTLV} \
    ] $mig
  }

  # 2. Enable ONLY ZynqMP S_AXI_HP0_FPD .. S_AXI_HP3_FPD (SAXIGP2..5, 4x 128b)
  #    Explicitly disable S_AXI_HPC0_FPD (GP0), HPC1 (GP1), and LPD (GP6).
  set_property -dict [list \
    CONFIG.PSU__USE__S_AXI_GP0 {0} \
    CONFIG.PSU__USE__S_AXI_GP1 {0} \
    CONFIG.PSU__USE__S_AXI_GP2 {1} \
    CONFIG.PSU__SAXIGP2__DATA_WIDTH {128} \
    CONFIG.PSU__USE__S_AXI_GP3 {1} \
    CONFIG.PSU__SAXIGP3__DATA_WIDTH {128} \
    CONFIG.PSU__USE__S_AXI_GP4 {1} \
    CONFIG.PSU__SAXIGP4__DATA_WIDTH {128} \
    CONFIG.PSU__USE__S_AXI_GP5 {1} \
    CONFIG.PSU__SAXIGP5__DATA_WIDTH {128} \
    CONFIG.PSU__USE__S_AXI_GP6 {0} \
    CONFIG.PSU__DDR_HIGH_ADDRESS_GUI_ENABLE {1} \
  ] $ps

  set existing_hp_net [get_bd_nets -quiet -of_objects $clk_hp_pin]
  if {$existing_hp_net ne ""} {
    connect_bd_net -net $existing_hp_net \
      [get_bd_pins $ps/saxihp0_fpd_aclk] \
      [get_bd_pins $ps/saxihp1_fpd_aclk] \
      [get_bd_pins $ps/saxihp2_fpd_aclk] \
      [get_bd_pins $ps/saxihp3_fpd_aclk]
  } else {
    connect_bd_net $clk_hp_pin \
      [get_bd_pins $ps/saxihp0_fpd_aclk] \
      [get_bd_pins $ps/saxihp1_fpd_aclk] \
      [get_bd_pins $ps/saxihp2_fpd_aclk] \
      [get_bd_pins $ps/saxihp3_fpd_aclk]
  }

  # 3. Direct 1:1 512-bit AXI4 connections to PL DDR4 MIG0 & MIG1
  connect_bd_intf_net [get_bd_intf_pins $airtllm_cell/m_axi_mig0] [get_bd_intf_pins $ddr0/C0_DDR4_S_AXI]
  connect_bd_intf_net [get_bd_intf_pins $airtllm_cell/m_axi_mig1] [get_bd_intf_pins $ddr1/C0_DDR4_S_AXI]

  # 4. Direct 1:1 4x 128-bit AXI4 connections to PS S_AXI_HP0..3_FPD
  connect_bd_intf_net [get_bd_intf_pins $airtllm_cell/m_axi_hp0] [get_bd_intf_pins $ps/S_AXI_HP0_FPD]
  connect_bd_intf_net [get_bd_intf_pins $airtllm_cell/m_axi_hp1] [get_bd_intf_pins $ps/S_AXI_HP1_FPD]
  connect_bd_intf_net [get_bd_intf_pins $airtllm_cell/m_axi_hp2] [get_bd_intf_pins $ps/S_AXI_HP2_FPD]
  connect_bd_intf_net [get_bd_intf_pins $airtllm_cell/m_axi_hp3] [get_bd_intf_pins $ps/S_AXI_HP3_FPD]

  puts "INFO \[airtllm-mem\]: Dual 16Gb PL-MIG + 4x 128b PS-HP0..3 (NO HPC0) BD wiring complete."
}

proc airtllm_assign_v3_memory_addresses {ps ddr0 ddr1 airtllm_cell} {
  # 1. PL DDR4 MIG0 & MIG1: 8 GiB aperture each (33-bit address)
  assign_bd_address -offset 0x0000000000 -range 0x000200000000 \
    -target_address_space [get_bd_addr_spaces -of_objects [get_bd_intf_pins $airtllm_cell/m_axi_mig0]] \
    [get_bd_addr_segs $ddr0/C0_DDR4_MEMORY_MAP/C0_DDR4_ADDRESS_BLOCK] -force

  assign_bd_address -offset 0x0000000000 -range 0x000200000000 \
    -target_address_space [get_bd_addr_spaces -of_objects [get_bd_intf_pins $airtllm_cell/m_axi_mig1]] \
    [get_bd_addr_segs $ddr1/C0_DDR4_MEMORY_MAP/C0_DDR4_ADDRESS_BLOCK] -force

  # 2. PS S_AXI_HP0..3_FPD: DDR_LOW (2 GiB) + DDR_HIGH (full segment range)
  set hp_gp_segs [list SAXIGP2 SAXIGP3 SAXIGP4 SAXIGP5]
  for {set idx 0} {$idx < 4} {incr idx} {
    set gp_seg   [lindex $hp_gp_segs $idx]
    set hp_as    [get_bd_addr_spaces -of_objects [get_bd_intf_pins $airtllm_cell/m_axi_hp${idx}]]
    set seg_low  [get_bd_addr_segs -quiet $ps/$gp_seg/HP${idx}_DDR_LOW]
    set seg_high [get_bd_addr_segs -quiet $ps/$gp_seg/HP${idx}_DDR_HIGH]

    if {$seg_low ne ""} {
      assign_bd_address -offset 0x0000000000 -range 0x000080000000 \
        -target_address_space $hp_as $seg_low -force
    }
    if {$seg_high ne ""} {
      set high_rng [get_property -quiet RANGE $seg_high]
      if {$high_rng eq ""} { set high_rng 0x000800000000 }
      assign_bd_address -offset 0x000800000000 -range $high_rng \
        -target_address_space $hp_as $seg_high -force
    }
  }

  # 3. PS S_AXI_HP0_FPD -> LPS_OCM (0xFFFC_0000, 256 KiB aperture; hardware-clamped
  #    inside u_ps_wr_eng to safe 168 KiB window [0x00_FFFC_0000, 0x00_FFFE_A000))
  set hp0_as      [get_bd_addr_spaces -of_objects [get_bd_intf_pins $airtllm_cell/m_axi_hp0]]
  set seg_hp0_ocm [get_bd_addr_segs -quiet $ps/SAXIGP2/HP0_LPS_OCM]
  if {$seg_hp0_ocm ne ""} {
    assign_bd_address -offset 0x0000FFFC0000 -range 0x000000040000 \
      -target_address_space $hp0_as $seg_hp0_ocm -force
  } else {
    error "Missing SAXIGP2/HP0_LPS_OCM address segment on PS8!"
  }

  puts "INFO \[airtllm-mem\]: Assigned 2x 8 GiB PL-MIG + 4x HP DDR_LOW/HIGH + HP0 LPS_OCM address maps."
}
