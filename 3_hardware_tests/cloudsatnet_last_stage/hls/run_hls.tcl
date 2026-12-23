# vitis-run --mode hls --tcl run_hls.tcl   (or: vitis_hls -f run_hls.tcl), from this folder
open_project -reset cloudtail_hls_prj
set_top cloudtail
add_files cloudtail.cpp
add_files -tb cloudtail_tb.cpp
add_files -tb ../vectors/features.txt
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
