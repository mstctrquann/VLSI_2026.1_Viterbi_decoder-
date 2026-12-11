# Slide 02B-02C: anh xa Liberty, technology/cell LEF, QRC, cell model Verilog va cell GDS.
# Slide 02: cac stage dung chung RUN_DIRECTORY va dau ra cua stage truoc.
# Common design configuration. All stages in a run share FLOW_RUN_DIR.
proc flow_env {name fallback} {
    if {[info exists ::env($name)] && $::env($name) ne ""} { return $::env($name) }
    return $fallback
}
proc flow_parse_list {raw} {
    set norm [string map {, " " : " " ; " "} [string trim $raw]]
    set items {}
    foreach tok [split $norm] {
        if {$tok ne ""} { lappend items $tok }
    }
    return $items
}
set PROJECT_DIR [file dirname [file dirname [file normalize [info script]]]]
set RUN_DIR $PROJECT_DIR
if {![info exists ::env(FLOW_RUN_DIR)]} { error "Run bash $PROJECT_DIR/run_flow.sh to select a unique run directory." }
set FLOW_OUT_DIR [file normalize $::env(FLOW_RUN_DIR)]
set DESIGN [flow_env FLOW_DESIGN viterbi_top]
set DESIGN_SYN ${DESIGN}_syn
set TB_TOP [flow_env FLOW_TB_TOP tb_viterbi_top]
set CLOCK_PORT [flow_env FLOW_CLOCK_PORT clk]
set CLOCK_PERIOD [flow_env FLOW_CLOCK_PERIOD 4.050000000000]
set CLOCK_UNCERTAINTY [flow_env FLOW_CLOCK_UNCERTAINTY 0.1]
set LOCAL_CPUS [flow_env FLOW_CPUS 16]
set CORE_UTILIZATION [flow_env FLOW_UTILIZATION 0.75]
set IO_DELAY_MAX [flow_env FLOW_IO_DELAY_MAX 1.0]
set IO_DELAY_MIN [flow_env FLOW_IO_DELAY_MIN 0.2]
set OUTPUT_LOAD [flow_env FLOW_OUTPUT_LOAD 0.005]
# Demo assumptions: ns time unit, pF capacitance unit; 0.005 pF = 5 fF.
set TCL_PATH [file join $PROJECT_DIR tcl]
set RTL_PATH [flow_env FLOW_RTL_DIR [file join $PROJECT_DIR rtl]]
if {[file pathtype $RTL_PATH] eq "relative"} {
    set RTL_PATH [file join $PROJECT_DIR $RTL_PATH]
}
set RTL_PATH [file normalize $RTL_PATH]
set TB_PATH [file join $PROJECT_DIR tb]
set TB_FILE [flow_env FLOW_TB_FILE [file join $TB_PATH ${TB_TOP}.v]]
set TB_FILES [list $TB_FILE [file join $TB_PATH viterbi_reference_model.v]]
if {[info exists ::env(FLOW_TB_FILES)]} { set TB_FILES [split $::env(FLOW_TB_FILES) :] }
set INPUT_FILE [flow_env FLOW_INPUT_FILE [file join $PROJECT_DIR data input.txt]]
set OUTPUT_FILE [flow_env FLOW_OUTPUT_FILE [file join $PROJECT_DIR data output.txt]]
set SDC_PATH [file join $PROJECT_DIR sdc]
set GENUS_CONSTRAINTS [flow_env FLOW_SDC_FILE [file join $SDC_PATH ${DESIGN}.sdc]]
if {[info exists ::env(FLOW_RTL_FILES)]} {
    set RTL_LIST [split $::env(FLOW_RTL_FILES) :]
} else {
    set RTL_LIST [lsort [glob -nocomplain -directory $RTL_PATH *.v *.sv]]
}
if {[llength $RTL_LIST] == 0} { error "No RTL files in $RTL_PATH" }
set PDK_ROOT [flow_env FLOW_PDK_ROOT ""]
if {$PDK_ROOT eq ""} { error "Set FLOW_PDK_ROOT to the SKY130 9T library" }
set LIB_PATH [file join $PDK_ROOT lib]
set LEF_PATH [file join $PDK_ROOT lef]
set LIB_LIST [list [file join $LIB_PATH sky130_tt_1.8_25_nldm.lib]]
set LIB_SLOW [file join $LIB_PATH sky130_ss_1.62_125_nldm.lib]
set LIB_FAST [file join $LIB_PATH sky130_ff_1.98_0_nldm.lib]
set LEF_LIST [list [file join $LEF_PATH sky130_scl_9T.tlef] [file join $LEF_PATH sky130_scl_9T.lef]]
set QRC_TECH [file join $PDK_ROOT pgv tech_pgv techonly.cl qrcTechFile_RCgen]
set CELL_GDS [file join $PDK_ROOT gds sky130_scl_9T.gds]
set CELL_MODEL [file join $PDK_ROOT verilog sky130_scl_9T.v]
set LIBSEARCH_PATH [list $LIB_PATH $LEF_PATH]
set SCRIPT_PATH [list $TCL_PATH $SDC_PATH]
set GENUS_DIR [file join $FLOW_OUT_DIR genus]
set GENUS_OUTPUT [file join $GENUS_DIR outputs]
set GENUS_REPORTS [file join $GENUS_DIR reports]
set INNOVUS_DIR [file join $FLOW_OUT_DIR innovus]
set INNOVUS_OUTPUT [file join $INNOVUS_DIR outputs]
set INNOVUS_REPORTS [file join $INNOVUS_DIR reports]
set XCELIUM_DIR [file join $FLOW_OUT_DIR simulation]
set XCELIUM_OUTPUT $XCELIUM_DIR
set COVERAGE_CONFIG [file join $TCL_PATH coverage.ccf]
set COVERAGE_DIR [file join $FLOW_OUT_DIR coverage]
set COVERAGE_REPORTS [file join $FLOW_OUT_DIR reports coverage]
set WAVE_PATH [file join $XCELIUM_DIR syn_max]
set VCD_PATH [file join $WAVE_PATH wave.vcd]
set SYN_NETLIST [file join $GENUS_OUTPUT ${DESIGN}_syn.v]
set SYN_SDF [file join $GENUS_OUTPUT delays.sdf]
set ROUTE_NETLIST [file join $INNOVUS_OUTPUT ${DESIGN_SYN}_layout.v]
set ROUTE_SDF [file join $INNOVUS_OUTPUT ${DESIGN_SYN}_layout.sdf]

set BASE_DONT_USE_CELLS {ICGX1 XNOR2X1 SDFFRX1 SDFFRX4 SDFFSRX1 SDFFSRX4 SDFFSX1 SDFFSX4 SDFFX1 SDFFX4}
set EXTRA_DONT_USE_CELLS [flow_parse_list [flow_env FLOW_DONT_USE_EXTRA ""]]
set DONT_USE_CELLS $BASE_DONT_USE_CELLS
foreach cell_name $EXTRA_DONT_USE_CELLS {
    if {$cell_name ni $DONT_USE_CELLS} { lappend DONT_USE_CELLS $cell_name }
}

set GENUS_VCD_RAW [string trim [flow_env FLOW_GENUS_VCD ""]]
set GENUS_VCD_FILE ""
if {$GENUS_VCD_RAW eq "RTL" || $GENUS_VCD_RAW eq "AUTO_RTL"} {
    set GENUS_VCD_FILE [file join $XCELIUM_DIR rtl wave.vcd]
} elseif {$GENUS_VCD_RAW ne ""} {
    if {[file pathtype $GENUS_VCD_RAW] eq "relative"} {
        set GENUS_VCD_FILE [file normalize [file join $PROJECT_DIR $GENUS_VCD_RAW]]
    } else {
        set GENUS_VCD_FILE [file normalize $GENUS_VCD_RAW]
    }
}

foreach p [concat $RTL_LIST $TB_FILES $LIB_LIST $LEF_LIST [list $INPUT_FILE $OUTPUT_FILE $GENUS_CONSTRAINTS $LIB_SLOW $LIB_FAST $QRC_TECH $CELL_GDS $CELL_MODEL $COVERAGE_CONFIG]] {
    if {![file isfile $p] || ![file readable $p]} { error "Missing/unreadable input: $p" }
}
foreach d [list $GENUS_OUTPUT $GENUS_REPORTS $INNOVUS_OUTPUT $INNOVUS_REPORTS $XCELIUM_DIR] { file mkdir $d }
