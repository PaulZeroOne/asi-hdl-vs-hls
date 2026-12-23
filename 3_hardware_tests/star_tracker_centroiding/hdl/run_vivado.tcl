# vivado -mode batch -source run_vivado.tcl   (from this folder)
read_verilog cg.v
read_xdc -mode out_of_context cg.xdc
synth_design -top cg -part xc7a35tcpg236-1 -mode out_of_context
opt_design
place_design
route_design
file mkdir reports
report_utilization    -file reports/utilization.rpt
report_timing_summary -file reports/timing.rpt
