# sim_xsim.tcl: run a test in Vivado's own simulator (xsim), which accepts all
# of SystemVerilog. Use it when Icarus refuses something Vivado accepts.
# Drafted with Claude; checked and owned by Hirudith. Not yet tried on a real
# Vivado: if the first run stops with an error, the error text says what to fix.
#
# How to run:
#   1. In WSL, make the test vectors (once, or after changing the model):
#          python3 model/fir_model.py
#   2. In the Vivado Tcl Shell, from the repository folder:
#          cd C:/Users/hirud/OneDrive/Desktop/Astronova/github_my_parts/Astronova_My_Parts
#          set argv [list fir8]
#          source scripts/sim_xsim.tcl
# It runs sim/tb_<name>.sv with every .sv file in rtl/, and prints the PASS or
# FAIL line at the end. The simulator's files go in vivado/sim_<name>/ (not in git).

if {![info exists argv]} { set argv {} }
set test [expr {[llength $argv] > 0 ? [lindex $argv 0] : "fir8"}]

set root    [file normalize [file join [file dirname [info script]] ..]]
set vectors [file join $root sim vectors fir_vectors.txt]
set tb      [file join $root sim "tb_${test}.sv"]
if {![file exists $tb]} {
    error "No testbench sim/tb_${test}.sv"
}
if {[string match "fir8*" $test] && ![file exists $vectors]} {
    error "No test vectors yet. In WSL run: python3 model/fir_model.py"
}

set proj_dir [file join $root vivado "sim_${test}"]
create_project -force "sim_${test}" $proj_dir -part xc7z010clg400-1
add_files -norecurse [lsort [glob -directory [file join $root rtl] *.sv]]
add_files -fileset sim_1 -norecurse $tb
set_property top "tb_${test}" [get_filesets sim_1]
set_property -name {xsim.simulate.runtime} -value {all} -objects [get_filesets sim_1]
set trial [file join $root sim vectors fir_trial.txt]
set plusargs {}
if {[file exists $vectors]} { lappend plusargs "-testplusarg VECTORS=$vectors" }
if {[file exists $trial]}   { lappend plusargs "-testplusarg TRIAL=$trial" }
if {[llength $plusargs]} {
    set_property -name {xsim.simulate.xsim.more_options} \
                 -value [join $plusargs " "] -objects [get_filesets sim_1]
}

launch_simulation

# Show the result lines from the simulator's log
set log [file join $proj_dir "sim_${test}.sim" sim_1 behav xsim simulate.log]
if {[file exists $log]} {
    set fh [open $log r]
    foreach line [split [read $fh] "\n"] {
        if {[regexp {T[0-9]+ (PASS|FAIL)|ERROR at} $line]} { puts $line }
    }
    close $fh
}
close_sim -force
close_project
