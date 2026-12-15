# Netgen LVS: Magic-extracted layout SPICE versus the powered gate-level netlist.
# Environment: TOP LAYOUT_SPICE POWERED_V OUT_DIR PDK_ROOT
set top    $::env(TOP)
set pdk    $::env(PDK_ROOT)/sky130A
set stdsp  $pdk/libs.ref/sky130_fd_sc_hd/spice/sky130_fd_sc_hd.spice
readnet spice $::env(LAYOUT_SPICE) 1
readnet spice $stdsp 2
readnet verilog $::env(POWERED_V) 2
lvs "$::env(LAYOUT_SPICE) $top" "$::env(POWERED_V) $top" $pdk/libs.tech/netgen/sky130A_setup.tcl $::env(OUT_DIR)/lvs.log
