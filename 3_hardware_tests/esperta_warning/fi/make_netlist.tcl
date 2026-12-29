# Called by run_fi.bat:  vivado -mode batch -source make_netlist.tcl -tclargs hdl|hls
set d    [lindex $argv 0]
set here [file normalize [file dirname [info script]]]
set root [file dirname $here]
source $root/part.tcl
if {$d eq "hdl"} {
    read_verilog $root/hdl/esperta.v
} else {
    set src [glob -nocomplain $root/hls/esperta_hls_prj/sol1/syn/verilog/*.v]
    if {[llength $src] == 0} { puts "ERROR: run the HLS step first (hls/esperta_hls_prj/sol1/syn/verilog is empty)"; exit 1 }
    read_verilog $src
}
read_xdc -mode out_of_context $root/hdl/esperta.xdc
synth_design -top esperta -part $part -mode out_of_context
opt_design
file mkdir $here/$d
write_verilog -force -mode funcsim $here/$d/netlist.v
report_utilization -file $here/$d/utilization.rpt
