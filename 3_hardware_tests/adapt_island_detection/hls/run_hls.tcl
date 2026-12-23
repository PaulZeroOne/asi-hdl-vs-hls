# vitis-run --mode hls --tcl run_hls.tcl   (or: vitis_hls -f run_hls.tcl), from this folder
open_project -reset isl_hls_prj
set_top isl
add_files isl.cpp
add_files -tb isl_tb.cpp
foreach f {integrals.txt golden_integrals.txt golden_centroid.txt} { add_files -tb ../vectors/$f }
open_solution -reset sol1 -flow_target vivado
set_part xc7a35tcpg236-1
create_clock -period 10 -name default
config_rtl -reset all
csim_design
csynth_design
cosim_design -rtl verilog
export_design -flow impl -rtl verilog
exit
