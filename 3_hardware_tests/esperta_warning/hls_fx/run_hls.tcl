# vitis-run --mode hls --tcl run_hls.tcl   (or: vitis_hls -f run_hls.tcl), from this folder
open_project -reset esperta_fx_prj
set_top esperta
add_files esperta_fx.cpp
add_files -tb ../hls/esperta_tb.cpp
add_files -tb ../vectors/flares.txt
add_files -tb ../vectors/golden.txt
open_solution -reset sol1 -flow_target vivado
set_part xc7a35tcpg236-1
create_clock -period 10 -name default
config_rtl -reset all
csim_design
csynth_design
cosim_design -rtl verilog
export_design -flow impl -rtl verilog
exit
