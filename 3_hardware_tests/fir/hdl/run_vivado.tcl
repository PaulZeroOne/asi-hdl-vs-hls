# vivado -mode batch -source run_vivado.tcl   (run from this folder)
# Out-of-context implementation, same part and clock as the HLS export.
read_verilog fir.v
read_xdc -mode out_of_context fir.xdc
synth_design -top fir -part xc7a35tcpg236-1 -mode out_of_context
opt_design
place_design
route_design
file mkdir reports
report_utilization    -file reports/utilization.rpt
report_timing_summary -file reports/timing.rpt
write_verilog -force -mode funcsim reports/fir_netlist.v
