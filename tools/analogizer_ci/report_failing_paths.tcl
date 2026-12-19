# Generic timing path dump for any core, used by the Analogizer build workflow when a compile misses timing.
# Run with quartus_sta -t from the Quartus project folder (where the revision's db/ folder is):
#   quartus_sta -t report_failing_paths.tcl <revision>
# It does not depend on clock names: it reports the worst paths of the whole design, so the
# violated ones come first. Output goes to ./timing_dump/ (src/fpga/timing_dump in this repository).
set rev pocket_spacefish
if {[info exists quartus(args)] && [llength $quartus(args)] > 0} {
    set rev [lindex $quartus(args) 0]
}
project_open $rev -revision $rev
file mkdir timing_dump

foreach {tag model} {slow85 slow fast0 fast} {
    create_timing_netlist -model $model
    read_sdc
    update_timing_netlist
    report_timing -setup -npaths 40 -detail summary   -file timing_dump/${tag}_setup_summary.txt
    report_timing -setup -npaths 4  -detail full_path -file timing_dump/${tag}_setup_full.txt
    report_timing -hold  -npaths 20 -detail summary   -file timing_dump/${tag}_hold_summary.txt
    report_timing -hold  -npaths 3  -detail full_path -file timing_dump/${tag}_hold_full.txt
    report_timing -recovery -npaths 3 -detail full_path -file timing_dump/${tag}_recovery_full.txt
    delete_timing_netlist
}
project_close
puts "Done: [file normalize timing_dump]"
