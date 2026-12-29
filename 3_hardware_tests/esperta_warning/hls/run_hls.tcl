# From this folder:  vitis-run --mode hls --tcl run_hls.tcl
source ../part.tcl
open_project -reset esperta_hls_prj
set_top esperta
add_files esperta.cpp
add_files -tb esperta_tb.cpp
foreach f {flares.txt golden.txt} { add_files -tb ../vectors/$f }
open_solution -reset sol1 -flow_target vivado
set_part $part
create_clock -period 10 -name default
config_rtl -reset all
csim_design
csynth_design
cosim_design -rtl verilog
export_design -flow impl -rtl verilog
exit
