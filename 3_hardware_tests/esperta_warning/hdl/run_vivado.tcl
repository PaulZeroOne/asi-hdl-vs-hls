# From this folder:  vivado -mode batch -source run_vivado.tcl
source ../part.tcl
read_verilog esperta.v
read_xdc -mode out_of_context esperta.xdc
synth_design -top esperta -part $part -mode out_of_context
opt_design
place_design
route_design
file mkdir reports
report_utilization    -file reports/utilization.rpt
report_timing_summary -file reports/timing.rpt
set wns [get_property SLACK [get_timing_paths -max_paths 1 -setup]]
puts "RESULT: worst slack $wns ns at 100 MHz -> [expr {$wns >= 0 ? {timing met} : {TIMING FAILED}}]"
