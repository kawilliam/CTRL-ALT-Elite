# Place, buffer and time rv_core without routing.
#
#   LIB=<sky130 hd lib> NETLIST=synth.v PERIOD=<ns> TOP=rv_core \
#     openroad -exit synthesis/openroad/place_sta.tcl
#
# scripts/fmax_pnr.sh wraps this. What it adds over bare OpenSTA: buffers
# (repair_design) and real net capacitance from placement. Without those, every
# net looks like an infinite load and a flip-flop reports tens of nanoseconds of
# clock-to-Q -- see the 94 ns arc in the synthesis-only flow.
#
# These are placement estimates, not signoff: no clock tree, no routing,
# no extracted parasitics. Good enough to compare configurations against each
# other, not good enough to quote as silicon.

set lib     $::env(LIB)
set netlist $::env(NETLIST)
set period  $::env(PERIOD)
set top     $::env(TOP)

# Placement needs cell geometry, so the LEF files are not optional: a liberty
# gives timing, a LEF gives the pins and the site, and initialize_floorplan
# refuses to run without both.
foreach lef [split $::env(LEFS) " "] {
    if {[file exists $lef]} { read_lef $lef }
}

read_liberty $lib
read_verilog $netlist
link_design $top

create_clock -name clk -period $period [get_ports clk]

initialize_floorplan -utilization 40 -aspect_ratio 1 \
    -core_space 2 -site unithd
place_pins -hor_layers met3 -ver_layers met2
global_placement -density 0.55

# the step the synthesis-only flow never took
estimate_parasitics -placement
repair_design

report_checks -path_delay max -format full_clock_expanded -digits 3

set slack   [worst_slack -max]
set minper  [expr {$period - $slack}]
puts [format "RESULT period_constraint_ns = %.3f" $period]
puts [format "RESULT worst_slack_ns       = %.3f" $slack]
puts [format "RESULT period_min_ns        = %.3f" $minper]
puts [format "RESULT fmax_mhz             = %.2f" [expr {1000.0 / $minper}]]
