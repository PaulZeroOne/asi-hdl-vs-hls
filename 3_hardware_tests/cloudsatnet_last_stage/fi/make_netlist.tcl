# vivado -mode batch -source make_netlist.tcl -tclargs hdl|hls
set d    [lindex $argv 0]
set here [file normalize [file dirname [info script]]]
set root [file dirname $here]
if {$d eq "hdl"} {
    read_verilog $root/hdl/cloudtail.v
    set inc [list $root/hdl]
} else {
    set rtl $root/hls/cloudtail_hls_prj/sol1/syn/verilog
    set src [glob -nocomplain $rtl/*.v]
    if {[llength $src] == 0} { puts "ERROR: no HLS RTL in $rtl"; exit 1 }
    read_verilog $src
    set inc [list $rtl]
    cd $rtl
}
# -no_srlextract: keep delay lines as flip-flops so they can be injected (both designs)
synth_design -top cloudtail -part xc7a35tcpg236-1 -mode out_of_context -no_srlextract -include_dirs $inc
opt_design
file mkdir $here/$d
write_verilog -force -mode funcsim $here/$d/netlist.v
report_utilization -file $here/$d/utilization.rpt
