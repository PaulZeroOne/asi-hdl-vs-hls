# vivado -mode batch -source run_vivado.tcl   (from this folder)
read_verilog cloudtail.v
read_xdc -mode out_of_context cloudtail.xdc
synth_design -top cloudtail -part xc7a35tcpg236-1 -mode out_of_context -include_dirs .
opt_design
place_design
route_design
file mkdir reports
report_utilization    -file reports/utilization.rpt
report_timing_summary -file reports/timing.rpt
