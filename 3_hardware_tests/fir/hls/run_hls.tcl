# vitis_hls -f run_hls.tcl   (run from this folder)
open_project -reset fir_hls_prj
set_top fir
add_files fir.cpp
add_files -tb fir_tb.cpp
add_files -tb ../vectors/input.txt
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
