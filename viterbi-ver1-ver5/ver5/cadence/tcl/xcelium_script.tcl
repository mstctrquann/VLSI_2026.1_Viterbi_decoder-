# Slide 11: Xcelium chay RTL, GLS sau Genus va GLS sau Innovus.
source [file join [file dirname [info script]] set_env.tcl]
set stage [lindex $argv 0]
if {$stage ni {rtl syn_min syn_max route_min route_max}} { error "Unknown simulation stage: $stage" }
set sim_dir [file join $XCELIUM_DIR $stage]
file mkdir $sim_dir
cd $sim_dir
set command [list xrun -64bit -sv -timescale 1ns/1ps -access +rwc -top $TB_TOP -logfile [file join $sim_dir xrun.log]]
# Slide 11: RTL tao VCD va coverage; GLS nap netlist, cell model va SDF MIN/MAX.
if {$stage eq "rtl"} {
    set command [concat $command [list -coverage all -covdut $DESIGN -covfile $COVERAGE_CONFIG -covworkdir $COVERAGE_DIR -covtest rtl_spec] $RTL_LIST $TB_FILES]
} else {
    if {[string match syn_* $stage]} { set netlist $SYN_NETLIST; set sdf $SYN_SDF } else { set netlist $ROUTE_NETLIST; set sdf $ROUTE_SDF }
    foreach p [list $netlist $sdf] { if {![file isfile $p] || [file size $p] == 0} { error "Missing gate input: $p" } }
    set corner MAXIMUM
    if {[string match *_min $stage]} { set corner MINIMUM }
    set command [concat $command [list -define GATE_SIM -define [format {FLOW_SDF_FILE="%s"} $sdf] -define [format {FLOW_SDF_LOG="%s"} [file join $sim_dir sdf.log]] -define [format {FLOW_SDF_CORNER="%s"} $corner] -sdf_verbose $CELL_MODEL $netlist] $TB_FILES]
}
# Slide 11: truyen vector, chu ky va duong dan VCD rieng cho tung stage.
lappend command +INPUT_FILE=$INPUT_FILE +OUTPUT_FILE=$OUTPUT_FILE +CLOCK_PERIOD=$CLOCK_PERIOD +VCD_FILE=[file join $sim_dir wave.vcd]
if {[catch {exec {*}$command >@stdout 2>@stderr} message options]} {
    puts stderr "Simulation failed: $message"
    exit 1
}
puts "FLOW_STAGE_PASS $stage"
