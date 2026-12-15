# OpenROAD place-and-route for sky130_fd_sc_hd.  Configured through environment variables:
#   DESIGN_TOP NETLIST SDC OUT_DIR  CLK_PERIOD_NS  CORE_UTIL(%)  PLACE_DENSITY
#   TECH_LEF CELL_LEF LIB_TT
set_thread_count 4
set top  $::env(DESIGN_TOP)
set out  $::env(OUT_DIR)
set util $::env(CORE_UTIL)
set dens $::env(PLACE_DENSITY)

read_lef     $::env(TECH_LEF)
read_lef     $::env(CELL_LEF)
read_liberty $::env(LIB_TT)
read_verilog $::env(NETLIST)
link_design  $top
read_sdc     $::env(SDC)
set_wire_rc -signal -layer met2
set_wire_rc -clock  -layer met5

# ---- floorplan
initialize_floorplan -utilization $util -aspect_ratio 1 -core_space 4 -site unithd
make_tracks li1  -x_offset 0.23 -x_pitch 0.46 -y_offset 0.17 -y_pitch 0.34
make_tracks met1 -x_offset 0.17 -x_pitch 0.34 -y_offset 0.17 -y_pitch 0.34
make_tracks met2 -x_offset 0.23 -x_pitch 0.46 -y_offset 0.23 -y_pitch 0.46
make_tracks met3 -x_offset 0.34 -x_pitch 0.68 -y_offset 0.34 -y_pitch 0.68
make_tracks met4 -x_offset 0.46 -x_pitch 0.92 -y_offset 0.46 -y_pitch 0.92
make_tracks met5 -x_offset 1.70 -x_pitch 3.40 -y_offset 1.70 -y_pitch 3.40

# ---- tap cells and power grid
tapcell -distance 14 -tapcell_master sky130_fd_sc_hd__tapvpwrvgnd_1
add_global_connection -net VPWR -pin_pattern VPWR -power
add_global_connection -net VPWR -pin_pattern VPB  -power
add_global_connection -net VGND -pin_pattern VGND -ground
add_global_connection -net VGND -pin_pattern VNB  -ground
set_voltage_domain -name CORE -power VPWR -ground VGND
define_pdn_grid -name grid -voltage_domains CORE
add_pdn_stripe -grid grid -layer met1 -width 0.48 -followpins
add_pdn_stripe -grid grid -layer met4 -width 1.6 -pitch 27.14 -offset 13.57
add_pdn_stripe -grid grid -layer met5 -width 1.6 -pitch 27.2  -offset 13.6
add_pdn_connect -grid grid -layers {met1 met4}
add_pdn_connect -grid grid -layers {met4 met5}
pdngen

# ---- placement
place_pins -hor_layers met3 -ver_layers met2
global_placement -density $dens
repair_design
detailed_placement
estimate_parasitics -placement
puts "##REPORT timing_place.rpt"
report_checks -path_delay max -group_count 1
puts "##END"

# ---- clock tree
clock_tree_synthesis -root_buf sky130_fd_sc_hd__clkbuf_16 -buf_list {sky130_fd_sc_hd__clkbuf_4 sky130_fd_sc_hd__clkbuf_8}
set_propagated_clock [all_clocks]
detailed_placement
estimate_parasitics -placement
repair_timing -setup -hold -slack_margin 0.1
detailed_placement

# ---- routing (signals stay on met1..met5: li1 routing next to standard cells breaks li.3 spacing)
set_routing_layers -signal met1-met5 -clock met1-met5
global_route -guide_file $out/route.guide -congestion_iterations 30
if {![info exists ::env(DETAILED_ROUTE)] || $::env(DETAILED_ROUTE) != 0} {
    detailed_route -output_drc $out/drc.rpt -guide $out/route.guide -bottom_routing_layer met1 -top_routing_layer met5 -verbose 0
}
estimate_parasitics -global_routing

# ---- reports
puts "##REPORT timing_setup.rpt"
report_checks -path_delay max -group_count 3 -format full_clock_expanded
puts "##END"
puts "##REPORT timing_hold.rpt"
report_checks -path_delay min -group_count 1
puts "##END"
puts "##REPORT wns.rpt"
report_wns
puts "##END"
puts "##REPORT wns.rpt"
report_tns
puts "##END"
puts "##REPORT wns.rpt"
report_worst_slack -max
puts "##END"
puts "##REPORT wns.rpt"
report_worst_slack -min
puts "##END"
puts "##REPORT power.rpt"
report_power
puts "##END"
puts "AREA_REPORT"
report_design_area
puts "##REPORT violators.rpt"
report_check_types -max_slew -max_capacitance -violators
puts "##END"

# filler cells make the n-wells and power rails continuous (needed for a clean DRC / LVS layout).
# Done after the reports so area/timing numbers stay comparable with global-route-only runs.
if {![info exists ::env(DETAILED_ROUTE)] || $::env(DETAILED_ROUTE) != 0} {
    filler_placement {sky130_fd_sc_hd__fill_8 sky130_fd_sc_hd__fill_4 sky130_fd_sc_hd__fill_2 sky130_fd_sc_hd__fill_1}
}
write_def     $out/${top}.def
write_verilog $out/${top}_pnr.v
write_sdc     $out/${top}.sdc
puts "PNR_DONE"
