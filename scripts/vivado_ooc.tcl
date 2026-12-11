# vivado_ooc.tcl: build one design on its own and record its size, timing and power.
# Drafted with Claude; checked and owned by Hirudith. See docs/SPEC.md, section 7.
#
# How to run (from the Vivado Tcl Shell on Windows, in the repository folder):
#     cd C:/Users/hirud/OneDrive/Desktop/Astronova/github_my_parts/Astronova_My_Parts
#     set argv [list fir8]
#     source scripts/vivado_ooc.tcl
# Optional extra arguments: clock period in ns (default 10.0, 100 MHz: decisions F8, M7)
# and part (default xc7z010clg400-1, the ZYBO's chip), e.g. [list fir8 10.0 xc7a100tcsg324-1].
#
# "Out of context" means the design is built as a block, without board pins.
# Zero input and output delays treat every input as coming from a flip-flop just
# outside the block, and every output as going to one, so every path is timed.
#
# Writes:
#   vivado/<design>_<part>_<period>ns/   full reports (not saved in git)
#   results/vivado/<design>/             the four reports kept as evidence
#   results/vivado/hw_summary.csv        one row per design: the comparison table

if {![info exists argv]} { set argv {} }
set top    [expr {[llength $argv] > 0 ? [lindex $argv 0] : "fir8"}]
set period [expr {[llength $argv] > 1 ? [lindex $argv 1] : "10.0"}]
set part   [expr {[llength $argv] > 2 ? [lindex $argv 2] : "xc7z010clg400-1"}]

# Facts from the spec, checked in simulation (T1, T3): clock cycles from a sample
# being taken to its result, and results per clock cycle.
array set latency_cycles    {fir8 2 fir8_tmr 2}
array set outputs_per_cycle {fir8 1 fir8_tmr 1}

set root    [file normalize [file join [file dirname [info script]] ..]]
set run_dir [file join $root vivado "${top}_${part}_${period}ns"]
set res_dir [file join $root results vivado]
set keep    [file join $res_dir $top]
file mkdir $run_dir $keep

# ---- 1. Sources: every .sv (and any .v) file in rtl/; testbenches live in sim/, so they stay out
foreach f [lsort [glob -nocomplain -directory [file join $root rtl] *.sv *.v]] {
    if {[file extension $f] eq ".sv"} { read_verilog -sv $f } else { read_verilog $f }
}

# ---- 2. Timing constraints, written to a file so the exact rules are kept
set xdc [file join $run_dir timing.xdc]
set fh [open $xdc w]
puts $fh "create_clock -name clk -period $period \[get_ports clk\]"
puts $fh "set_input_delay  -clock clk 0.000 \[get_ports -filter {DIRECTION == IN && NAME != clk}\]"
puts $fh "set_output_delay -clock clk 0.000 \[get_ports -filter {DIRECTION == OUT}\]"
close $fh
read_xdc $xdc

# ---- 3. Build: synthesis, then placement and routing
synth_design -top $top -part $part -mode out_of_context
report_utilization -file [file join $run_dir synth_utilization.rpt]
opt_design
place_design
route_design

# ---- 4. Reports
report_utilization    -file [file join $run_dir utilization.rpt]
report_timing_summary -file [file join $run_dir timing_summary.rpt]
report_timing -max_paths 5 -file [file join $run_dir critical_paths.rpt]
report_power          -file [file join $run_dir power.rpt]
foreach r {utilization.rpt timing_summary.rpt critical_paths.rpt power.rpt} {
    file copy -force [file join $run_dir $r] [file join $keep $r]
}

# ---- 5. Pull the numbers out of the reports
proc slurp_text {path} {
    set fh [open $path r]
    set text [read $fh]
    close $fh
    return $text
}
proc find_value {text pattern} {
    if {[regexp -line $pattern $text -> value]} { return $value }
    return "NA"
}

set util  [slurp_text [file join $run_dir utilization.rpt]]
set luts  [find_value $util {^\|\s*Slice LUTs\*?\s*\|\s*([0-9.]+)}]
set ffs   [find_value $util {^\|\s*Slice Registers\s*\|\s*([0-9.]+)}]
set dsps  [find_value $util {^\|\s*DSPs\s*\|\s*([0-9.]+)}]
set bram  [find_value $util {^\|\s*Block RAM Tile\s*\|\s*([0-9.]+)}]

set setup_path [get_timing_paths -delay_type max -max_paths 1 -nworst 1]
# Hold (the "too fast" check) only between flip-flops inside the block: a path from an
# input pin depends on whatever drives that pin, which this build does not contain.
set hold_path  [get_timing_paths -delay_type min -max_paths 1 -nworst 1 -from [all_registers]]
set wns [expr {[llength $setup_path] ? [get_property SLACK $setup_path] : "NA"}]
set whs [expr {[llength $hold_path]  ? [get_property SLACK $hold_path]  : "NA"}]
if {[string is double -strict $wns]} {
    # Fastest clock this build would allow: the period minus the spare time (slack)
    set fmax [format "%.1f" [expr {1000.0 / ($period - $wns)}]]
} else {
    set fmax "NA"
}
set met [expr {[string is double -strict $wns] && [string is double -strict $whs]
               && $wns >= 0 && $whs >= 0 ? "yes" : "no"}]

set pwr   [slurp_text [file join $run_dir power.rpt]]
set p_tot [find_value $pwr {Total On-Chip Power \(W\)\s*\|\s*([0-9.]+)}]
set p_dyn [find_value $pwr {^\|\s*Dynamic \(W\)\s*\|\s*([0-9.]+)}]
set p_cnf [find_value $pwr {Confidence Level\s*\|\s*([A-Za-z]+)}]

set lat [expr {[info exists latency_cycles($top)]    ? $latency_cycles($top)    : "NA"}]
set opc [expr {[info exists outputs_per_cycle($top)] ? $outputs_per_cycle($top) : "NA"}]

# ---- 6. Write this design's row into the comparison table (replacing an older row)
set header "design,part,clock_period_ns,luts,ffs,dsps,bram_tiles,wns_ns,whs_ns,fmax_mhz,timing_met,power_total_w,power_dynamic_w,power_confidence,latency_cycles,outputs_per_cycle,vivado_version,date,notes"
set row [join [list $top $part $period $luts $ffs $dsps $bram $wns $whs $fmax $met \
                    $p_tot $p_dyn $p_cnf $lat $opc [version -short] \
                    [clock format [clock seconds] -format %Y-%m-%d] \
                    "out-of-context; zero I/O delay; hold checked between internal flip-flops only; power is a vectorless Vivado estimate"] ","]

set csv [file join $res_dir hw_summary.csv]
set rows {}
if {[file exists $csv]} {
    foreach line [lrange [split [string trim [slurp_text $csv]] "\n"] 1 end] {
        if {![string match "$top,$part,$period,*" $line]} { lappend rows $line }
    }
}
lappend rows $row
set fh [open $csv w]
puts $fh $header
foreach line $rows { puts $fh $line }
close $fh

puts ""
puts "==== $top on $part at $period ns"
puts "LUTs $luts | flip-flops $ffs | DSPs $dsps | block RAM $bram"
puts "setup slack $wns ns | hold slack $whs ns | timing met: $met | fastest clock about $fmax MHz"
puts "power (estimate, confidence $p_cnf): total $p_tot W, dynamic $p_dyn W"
puts "Row written to results/vivado/hw_summary.csv"
