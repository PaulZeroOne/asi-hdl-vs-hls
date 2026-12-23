# vivado -mode batch -source make_netlist.tcl -tclargs hdl|hls_fx|hls
# The fp32 HLS design uses Xilinx floating-point IP. Vitis HLS leaves one *_ip.tcl
# script per operator next to the RTL; they must be run before synthesis.
set d    [lindex $argv 0]
set here [file normalize [file dirname [info script]]]
set root [file dirname $here]
if {$d eq "hdl"} {
    read_verilog $root/hdl/esperta.v
    set inc [list $root/hdl]
} elseif {$d eq "hls_fx"} {
    set rtl $root/hls_fx/esperta_fx_prj/sol1/syn/verilog
    set src [glob -nocomplain $rtl/*.v]
    if {[llength $src] == 0} { puts "ERROR: no HLS RTL in $rtl"; exit 1 }
    read_verilog $src
    set inc [list $rtl]
} else {
    set rtl $root/hls/esperta_hls_prj/sol1/syn/verilog
    set src [glob -nocomplain $rtl/*.v]
    if {[llength $src] == 0} { puts "ERROR: no HLS RTL in $rtl"; exit 1 }
    # IP project goes to a short temp path (Windows path-length limit)
    set tmp [expr {[info exists ::env(TEMP)] ? $::env(TEMP) : "/tmp"}]
    create_project -force ip [file normalize $tmp/esp_ip] -part xc7a35tcpg236-1
    read_verilog $src
    foreach t [glob -nocomplain $rtl/*_ip.tcl] { puts "IP script: $t"; source $t }
    set ips [get_ips -quiet]
    if {[llength $ips] == 0} { puts "ERROR: no *_ip.tcl scripts found in $rtl"; exit 1 }
    # synthesise the IP together with the design, not as separate checkpoints
    foreach ip $ips { set_property generate_synth_checkpoint false [get_files [get_property IP_FILE $ip]] }
    generate_target all $ips
    set inc [list $rtl]
}
synth_design -top esperta -part xc7a35tcpg236-1 -mode out_of_context -include_dirs $inc
opt_design
file mkdir $here/$d
write_verilog -force -mode funcsim $here/$d/netlist.v
report_utilization -file $here/$d/utilization.rpt
