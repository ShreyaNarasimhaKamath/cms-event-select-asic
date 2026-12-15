# Magic: routed DEF -> GDSII, then parasitic-free extraction to SPICE for LVS.
# Environment: TOP DEF OUT_DIR PDK_ROOT
set top $::env(TOP)
set out $::env(OUT_DIR)
set sc  $::env(PDK_ROOT)/sky130A/libs.ref/sky130_fd_sc_hd
drc off
gds read $sc/gds/sky130_fd_sc_hd.gds
lef read $sc/techlef/sky130_fd_sc_hd__nom.tlef
lef read $sc/lef/sky130_fd_sc_hd.lef
def read $::env(DEF)
load $top
select top cell
expand
source $::env(OUT_DIR)/power_labels.tcl
gds write $out/$top.gds
puts "GDS_WRITTEN"
extract do local
extract all
ext2spice lvs
ext2spice -o $out/${top}_layout.spice
puts "EXTRACT_DONE"
quit -noprompt
