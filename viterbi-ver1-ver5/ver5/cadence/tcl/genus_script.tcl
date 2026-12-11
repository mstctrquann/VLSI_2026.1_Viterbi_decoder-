# Slide 03 / 02B: nap duong dan PDK, thu muc RTL va dau ra; dat CPU va don vi power.
source [file join [file dirname [info script]] set_env.tcl]
set_multi_cpu_usage -local_cpu $LOCAL_CPUS
set_db hdl_track_filename_row_col true
set_db lp_power_unit mW
# Enable before elaboration; retain unsupported ICGX1 as dont_use.
# Slide 09D: dung clock gating latch roi cong logic. ICGX1 nam trong danh sach dont_use.
set ENABLE_CG [flow_env FLOW_ENABLE_CG 0]
if {$ENABLE_CG == 1} {
    set_db lp_insert_clock_gating true
    set_db lp_insert_discrete_clock_gating_logic true
    set_db lp_clock_gating_infer_enable false
    set_db lp_clock_gating_prefix OPT003_CG_
} else {
    set_db lp_insert_clock_gating false
    set_db lp_insert_discrete_clock_gating_logic false
}

set GENUS_POWER_EFFORT [flow_env FLOW_GENUS_POWER_EFFORT ""]
set GENUS_LEAK_TO_DYN [flow_env FLOW_GENUS_LEAK_TO_DYN ""]
if {$GENUS_POWER_EFFORT ne ""} {
    set_db design_power_effort $GENUS_POWER_EFFORT
} elseif {$GENUS_LEAK_TO_DYN ne ""} {
    set_db design_power_effort high
}
if {$GENUS_LEAK_TO_DYN ne ""} {
    set_db opt_leakage_to_dynamic_ratio $GENUS_LEAK_TO_DYN
}

set_db init_lib_search_path $LIBSEARCH_PATH
set_db script_search_path $TCL_PATH
set_db init_hdl_search_path $RTL_PATH
set_db error_on_lib_lef_pin_inconsistency true
set_db hdl_latch_keep_feedback true
set_db optimize_constant_latches false
# Slide 03: doc Liberty TT 1.80 V / 25 C cua spread. Slide minh hoa synthesis SS.
read_libs $LIB_LIST
# Exclude cells without layout/scan support plus any extra campaign exclusions.
foreach cell_name $DONT_USE_CELLS {
    set excluded_cells [get_db lib_cells */$cell_name]
    if {[llength $excluded_cells] == 0} { error "Missing expected library cell: $cell_name" }
    set_db $excluded_cells .dont_use true
}
# Slide 04: doc RTL, elaborate top, sau do kiem tra unresolved.
read_hdl $RTL_LIST
elaborate $DESIGN
set cg_design [get_db designs $DESIGN]
set CG_MIN_FLOPS [flow_env FLOW_CG_MIN_FLOPS 4]
set CG_MAX_FLOPS [flow_env FLOW_CG_MAX_FLOPS 32]
set CG_EXCLUDE_INSTS [flow_parse_list [flow_env FLOW_CG_EXCLUDE_INSTS ""]]
if {$ENABLE_CG == 1} {
    set_db $cg_design .lp_clock_gating_style latch
    # Functional-only flow: omit the unused constant-tied test OR.
    set_db $cg_design .lp_clock_gating_control_point none
    set_db $cg_design .lp_clock_gating_min_flops $CG_MIN_FLOPS
    set_db $cg_design .lp_clock_gating_max_flops $CG_MAX_FLOPS
    set_db $cg_design .lp_clock_gating_extract_common_enable false
    foreach inst_name $CG_EXCLUDE_INSTS {
        set excluded_hinst [get_db hinsts -if ".name == $inst_name"]
        if {[llength $excluded_hinst] == 0} {
            error "Missing expected hinst for FLOW_CG_EXCLUDE_INSTS: $inst_name"
        }
        set_db $excluded_hinst .lp_clock_gating_exclude true
    }
}
check_design -unresolved
# Slide 05-06: ap SDC clock, uncertainty, IO delay, slew va load.
read_sdc $GENUS_CONSTRAINTS
check_timing_intent > [file join $GENUS_REPORTS timing_intent.rpt]
set_db syn_generic_effort high
set_db syn_map_effort high
set_db syn_opt_effort high
# Slide 07: toi uu Boolean va datapath schema generic.
syn_generic
report_clock_gating > [file join $GENUS_REPORTS clock_gating_generic.rpt]
# Slide 08: anh xa logic generic sang standard cell trong Liberty.
syn_map

# Slide 09 / 11: nap VCD RTL sau mapping neu profile yeu cau, truoc syn_opt.
set GENUS_VCD_STATUS "DISABLED"
if {$GENUS_VCD_FILE ne ""} {
    if {[file isfile $GENUS_VCD_FILE]} {
        puts "FLOW_GENUS_VCD loading $GENUS_VCD_FILE with scope ${TB_TOP}.dut"
        read_vcd -static -vcd_scope ${TB_TOP}.dut $GENUS_VCD_FILE
        set GENUS_VCD_STATUS "LOADED"
    } else {
        puts "FLOW_GENUS_VCD file not found, skipping: $GENUS_VCD_FILE"
        set GENUS_VCD_STATUS "MISSING_SKIPPED"
    }
}

set settings_fd [open [file join $GENUS_REPORTS flow_settings.rpt] w]
puts $settings_fd "rtl_path $RTL_PATH"
puts $settings_fd "clock_period $CLOCK_PERIOD"
puts $settings_fd "enable_cg $ENABLE_CG"
puts $settings_fd "cg_min_flops $CG_MIN_FLOPS"
puts $settings_fd "cg_max_flops $CG_MAX_FLOPS"
puts $settings_fd "cg_exclude_insts [join $CG_EXCLUDE_INSTS ,]"
puts $settings_fd "dont_use_cells [join $DONT_USE_CELLS ,]"
puts $settings_fd "design_power_effort [get_db design_power_effort]"
puts $settings_fd "opt_leakage_to_dynamic_ratio [get_db opt_leakage_to_dynamic_ratio]"
puts $settings_fd "genus_vcd_file $GENUS_VCD_FILE"
puts $settings_fd "genus_vcd_status $GENUS_VCD_STATUS"
close $settings_fd

# Slide 09: toi uu sau mapping; ghi bao cao timing, area, power va QoR.
syn_opt
report_clock_gating > [file join $GENUS_REPORTS clock_gating_mapped.rpt]
report_timing > [file join $GENUS_REPORTS ${DESIGN}_rptiming.rpt]
report_power > [file join $GENUS_REPORTS ${DESIGN}_rppower.rpt]
report_area > [file join $GENUS_REPORTS ${DESIGN}_rparea.rpt]
report_qor > [file join $GENUS_REPORTS ${DESIGN}_rpqor.rpt]
report gates > [file join $GENUS_REPORTS ${DESIGN}_rptgate.rpt]
report_metric -file [file join $GENUS_REPORTS metric.html]
# Slide 10: xuat DB, netlist va SDC. Slide 10B-10C la luong DFT/ATPG/LEC rieng.
write_db $DESIGN -to_file [file join $GENUS_OUTPUT ${DESIGN}.db]
write_netlist > $SYN_NETLIST
write_sdc > [file join $GENUS_OUTPUT ${DESIGN}_syn.sdc]
# Make the cell exclusions portable from synthesis TT to PNR SS/FF views.
set exported_sdc [file join $GENUS_OUTPUT ${DESIGN}_syn.sdc]
set sdc_fd [open $exported_sdc r]
set sdc_text [read $sdc_fd]
close $sdc_fd
foreach cell_name $DONT_USE_CELLS {
    set sdc_text [string map [list "sky130_tt_1.8_25/$cell_name" "*/$cell_name"] $sdc_text]
}
set sdc_fd [open $exported_sdc w]
puts -nonewline $sdc_fd $sdc_text
close $sdc_fd
# Keep the original single-corner TT export for provenance.
# Slide 10 / 11: xuat SDF TT; chuan hoa tuple va removal cho model GLS.
set RAW_SYN_SDF [file join $GENUS_OUTPUT delays_tt_raw.sdf]
write_sdf -timescale ns -nonegchecks -recrem split -edges check_edge -setuphold split > $RAW_SYN_SDF
set sdf_fd [open $RAW_SYN_SDF r]
set sdf_text [read $sdf_fd]
close $sdf_fd
# Genus writes only the MAX slot for a single TT analysis view.
# Populate all slots with that same TT value; this is NOT a PVT min/max sweep.
regsub -all {\(::([+0-9.eE-]+)\)} $sdf_text {(\1:\1:\1)} sdf_text
# The supplied 9T Verilog uses $hold for reset-removal checks.
# Preserve event order and values while matching that model's check name.
regsub -all {\(REMOVAL[ \t]+} $sdf_text {(HOLD } sdf_text
set sdf_fd [open $SYN_SDF w]
puts $sdf_fd $sdf_text
close $sdf_fd
puts "FLOW_STAGE_PASS genus"
exit 0
