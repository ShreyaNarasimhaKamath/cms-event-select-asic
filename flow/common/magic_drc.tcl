# Magic: full SKY130 DRC on the GDSII.  Environment: TOP OUT_DIR PDK_ROOT [INJECT=1]
# With INJECT=1 a 0.05 um metal-1 sliver (minimum width is 0.14 um) is painted into the layout in
# memory before checking; signoff.sh uses that run to prove the checker really reports errors.
set top $::env(TOP)
set out $::env(OUT_DIR)
drc off
gds read $out/$top.gds
load $top
select top cell
if {[info exists ::env(INJECT)]} {
    box 100 100 105 600
    paint met1
    set report $out/magic_drc_selftest.rpt
} else {
    set report $out/magic_drc.rpt
}
drc style drc(full)
drc on
drc catchup
set n 0
foreach {why boxes} [drc listall why] { incr n [llength $boxes] }
set total [drc list count total]
set fh [open $report w]
puts $fh "DRC_ERRORS $total"
puts $fh "(error boxes listed below: $n; the total above is the figure of record)"
foreach {why boxes} [drc listall why] {
    puts $fh "[llength $boxes] x $why"
    foreach b $boxes {
        # Magic internal units are 0.005 um
        puts $fh "   at um: [expr {[lindex $b 0]*0.005}] [expr {[lindex $b 1]*0.005}] [expr {[lindex $b 2]*0.005}] [expr {[lindex $b 3]*0.005}]"
    }
}
close $fh
puts "DRC_ERRORS $total"
quit -noprompt
