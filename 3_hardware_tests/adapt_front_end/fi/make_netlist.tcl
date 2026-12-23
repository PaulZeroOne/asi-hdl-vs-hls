# vivado -mode batch -source make_netlist.tcl -tclargs hdl|hls
set d    [lindex $argv 0]
set here [file normalize [file dirname [info script]]]
set root [file dirname $here]
if {$d eq "hdl"} {
    read_verilog $root/hdl/afe.v
} else {
    set src [glob -nocomplain $root/hls/afe_hls_prj/sol1/syn/verilog/*.v]
    if {[llength $src] == 0} { puts "ERROR: no HLS RTL in hls/afe_hls_prj/sol1/syn/verilog"; exit 1 }
    read_verilog $src
}
synth_design -top afe -part xc7a35tcpg236-1 -mode out_of_context
opt_design
file mkdir $here/$d
write_verilog -force -mode funcsim $here/$d/netlist.v
report_utilization -file $here/$d/utilization.rpt
