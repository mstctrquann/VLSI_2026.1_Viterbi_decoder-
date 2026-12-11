#!/bin/tclsh
source [file join [file dirname [info script]] set_env.tcl]

set_multi_cpu_usage -local_cpu $LOCAL_CPUS
# Match the provided SKY130 process instead of the tool's default 90 nm mode.
set_db design_process_node 130

# Slide 12: MMMC/Liberty/RC, LEF, netlist Genus, roi init_design.
###################### INITIALIZE #####################
set_db init_power_nets {VDD}
set_db init_ground_nets {VSS}
set_db init_mmmc_files $TCL_PATH/mmmc.tcl

read_mmmc $TCL_PATH/mmmc.tcl
read_physical -lef $LEF_LIST
read_netlist $SYN_NETLIST

init_design
# Preserve cell exclusions during physical optimization.
foreach cell_name $DONT_USE_CELLS {
    set excluded_cells [get_db base_cells $cell_name]
    if {[llength $excluded_cells] == 0} { error "Missing expected base cell: $cell_name" }
    set_db $excluded_cells .dont_use true
}
file mkdir [file join $INNOVUS_DIR checkpoints]

set INNOVUS_POWER_EFFORT [flow_env FLOW_INNOVUS_POWER_EFFORT high]
set INNOVUS_LEAK_TO_DYN [flow_env FLOW_INNOVUS_LEAK_TO_DYN [flow_env FLOW_GENUS_LEAK_TO_DYN 0.0]]
set_db design_power_effort $INNOVUS_POWER_EFFORT
set_db opt_power_effort $INNOVUS_POWER_EFFORT
set_db opt_leakage_to_dynamic_ratio $INNOVUS_LEAK_TO_DYN

set CTS_USEFUL_SKEW [string tolower [flow_env FLOW_CTS_USEFUL_SKEW false]]
set CTS_MAX_TRAN [flow_env FLOW_CTS_MAX_TRAN 0.30]
set CTS_TARGET_SKEW [flow_env FLOW_CTS_TARGET_SKEW 0.05]
set CTS_BUFFERS [flow_parse_list [flow_env FLOW_CTS_BUFFERS "CLKBUFX2 CLKBUFX4"]]
set CTS_INVERTERS [flow_parse_list [flow_env FLOW_CTS_INVERTERS "CLKINVX1 CLKINVX2 CLKINVX4"]]
if {[llength $CTS_BUFFERS] == 0} { error "Empty FLOW_CTS_BUFFERS" }
if {[llength $CTS_INVERTERS] == 0} { error "Empty FLOW_CTS_INVERTERS" }

set power_settings_fd [open [file join $INNOVUS_REPORTS opt001_power_settings.rpt] w]
foreach knob {design_power_effort opt_power_effort opt_leakage_to_dynamic_ratio} {
    puts $power_settings_fd "$knob [get_db $knob]"
}
puts $power_settings_fd "dont_use_cells [join $DONT_USE_CELLS ,]"
puts $power_settings_fd "cts_buffers [join $CTS_BUFFERS ,]"
puts $power_settings_fd "cts_inverters [join $CTS_INVERTERS ,]"
puts $power_settings_fd "cts_target_skew $CTS_TARGET_SKEW"
puts $power_settings_fd "cts_max_tran $CTS_MAX_TRAN"
puts $power_settings_fd "cts_useful_skew $CTS_USEFUL_SKEW"
close $power_settings_fd

# Slide 11 / 22: nap VCD syn_max o hai diem preplace va postroute.
# Scope la tb_viterbi_top.dut; lay cua so activity tu timestamp cua VCD.
proc flow_load_power_activity {stage} {
    global VCD_PATH TB_TOP INNOVUS_REPORTS
set activity_window [exec python3 -X utf8 -c {
from pathlib import Path
import re,sys
text=Path(sys.argv[1]).read_text(errors="replace")
match=re.search(r"\$timescale\s+(\d+)\s*(s|ms|us|ns|ps|fs)\s+\$end",text)
assert match,"Missing VCD timescale"
scale=int(match[1])*{"s":1e9,"ms":1e6,"us":1e3,"ns":1,"ps":1e-3,"fs":1e-6}[match[2]]
off=text.index("$dumpoff")
ticks=[int(x) for x in re.findall(r"^#(\d+)",text[:off],re.M)]
assert len(ticks)>1,"Missing activity window"
start=ticks[0]; end=ticks[-1]-1
assert end>start,"Invalid activity window"
print("%.9fns %.9fns"%(start*scale,end*scale))
} $VCD_PATH]
lassign $activity_window activity_start activity_end
set window_fd [open [file join $INNOVUS_REPORTS power_activity_window.rpt] w]
puts $window_fd "source $VCD_PATH"
puts $window_fd "start $activity_start"
puts $window_fd "end $activity_end"
close $window_fd
read_activity_file -reset -format VCD -scope ${TB_TOP}.dut -start $activity_start -end $activity_end $VCD_PATH
propagate_activity
    if {$stage eq "preplace"} {
        get_activity -net [get_nets *] -out_file [file join $INNOVUS_REPORTS power_activity_preplace.rpt]
        get_activity -summary -out_file [file join $INNOVUS_REPORTS power_activity_preplace_summary.rpt]
    }
    puts "FLOW_OPT001_ACTIVITY stage=$stage start=$activity_start end=$activity_end"
}

# Slide 13: tao die/core tu utilization va margin cua spread.
# Slide 15: bind VDD/VSS sau floorplan, truoc khi tao vong nguon.
###################### FLOORPLAN #####################
set_io_flow_flag 0
create_floorplan -core_density_size 1.0 $CORE_UTILIZATION 2.76 6.0 2.76 6.0

delete_global_net_connections
connect_global_net VDD -type pg_pin -pin_base_name VDD -inst_base_name *
connect_global_net VSS -type pg_pin -pin_base_name VSS -inst_base_name *

set_db assign_pins_edit_in_batch false
set_db assign_pins_edit_in_batch true

# Slide 14: gan pin theo huong tren met3 bang pin_assignment.tcl.
# Place IO
source $TCL_PATH/pin_assignment.tcl

# Slide 15: dung vong nguon VDD/VSS tren met4/met5.
###################### POWER RINGS #####################
set_db add_rings_target default
set_db add_rings_extend_over_row 0
set_db add_rings_ignore_rows 0
set_db add_rings_avoid_short 0
set_db add_rings_skip_shared_inner_ring none
set_db add_rings_stacked_via_top_layer met5
set_db add_rings_stacked_via_bottom_layer met4
set_db add_rings_via_using_exact_crossover_size 1
set_db add_rings_orthogonal_only true
set_db add_rings_skip_via_on_pin { standardcell }
set_db add_rings_skip_via_on_wire_shape {  noshape }

add_rings -nets {VDD VSS} -type core_rings -follow core -layer {top met5 bottom met5 left met4 right met4} -width {top 1.6 bottom 1.6 left 0.6 right 0.6} -spacing {top 1.72 bottom 1.72 left 0.69 right 0.69} -offset {top 0.6 bottom 0.6 left 0.6 right 0.6} -center 0 -threshold 0 -jog_distance 0 -snap_wire_center_to_grid none

# Slide 16: dung stripe met4 va route_special den rail standard cells.
################### POWER STRIPES ##################
set_db add_stripes_ignore_block_check false
set_db add_stripes_break_at none
set_db add_stripes_route_over_rows_only false
set_db add_stripes_rows_without_stripes_only false
set_db add_stripes_extend_to_closest_target none
set_db add_stripes_stop_at_last_wire_for_area false
set_db add_stripes_partial_set_through_domain false
set_db add_stripes_ignore_non_default_domains false
set_db add_stripes_trim_antenna_back_to_shape none
set_db add_stripes_spacing_type edge_to_edge
set_db add_stripes_spacing_from_block 0
set_db add_stripes_stripe_min_length stripe_width
set_db add_stripes_stacked_via_top_layer met5
set_db add_stripes_stacked_via_bottom_layer met4
set_db add_stripes_via_using_exact_crossover_size false
set_db add_stripes_split_vias false
set_db add_stripes_orthogonal_only true
set_db add_stripes_allow_jog { padcore_ring  block_ring }
set_db add_stripes_skip_via_on_pin {  standardcell }
set_db add_stripes_skip_via_on_wire_shape {  noshape   }

add_stripes -nets {VDD VSS} -layer met4 -direction vertical -width 2 -spacing 1 -set_to_set_distance 100 -start_from left -start_offset 20 -switch_layer_over_obs false -max_same_layer_jog_length 2 -pad_core_ring_top_layer_limit met5 -pad_core_ring_bottom_layer_limit met4 -block_ring_top_layer_limit met5 -block_ring_bottom_layer_limit met4 -use_wire_group 0 -snap_wire_center_to_grid grid

############## CONNECT POWER TO STD CELLROWS ############
set_db route_special_via_connect_to_shape { noshape }

route_special -connect {block_pin pad_pin pad_ring core_pin floating_stripe} -layer_change_range { met1(2) met5(6) } -block_pin_target {nearest_target} -pad_pin_port_connect {all_port one_geom} -pad_pin_target {nearest_target} -core_pin_target {first_after_row_end} -floating_stripe_target {block_ring pad_ring ring stripe ring_pin block_pin followpin} -allow_jogging 1 -crossover_via_layer_range { met1(2) met5(6) } -allow_layer_change 1 -block_pin use_lef -target_via_layer_range { met1(2) met5(6) }

# Slide 17: nap activity, place_opt_design va bao cao pre-CTS.
################# PLACING STD CELLS ################
set_db place_design_floorplan_mode false
flow_load_power_activity preplace
place_opt_design

################# PRE CTS ################
set_db timing_analysis_type ocv
time_design -pre_cts > ${INNOVUS_REPORTS}/${DESIGN_SYN}_rptiming_prects.log
report_timing > ${INNOVUS_REPORTS}/${DESIGN_SYN}_rptiming_slack.log

# Slide 18: tao CTS spec, ccopt_design va toi uu setup/hold sau CTS.
################# CLOCK TREE SYNTHESIS ################
create_clock_tree_spec
get_clocks
if {$CTS_USEFUL_SKEW in {true 1 yes on}} {
    catch { set_db opt_useful_skew true }
    catch { set_db opt_useful_skew_ccopt standard }
} else {
    catch { set_db opt_useful_skew false }
    catch { set_db opt_useful_skew_ccopt none }
}
set_db cts_target_max_transition_time $CTS_MAX_TRAN
set_db cts_target_skew $CTS_TARGET_SKEW
set_db cts_buffer_cells $CTS_BUFFERS
set_db cts_inverter_cells $CTS_INVERTERS
ccopt_design

################# POST CTS ################
set_db timing_analysis_type ocv
opt_design -post_cts
opt_design -post_cts -hold
time_design -post_cts -report_dir [file join $INNOVUS_REPORTS postcts_setup] > [file join $INNOVUS_REPORTS postcts_setup.rpt]
time_design -post_cts -hold -report_dir [file join $INNOVUS_REPORTS postcts_hold] > [file join $INNOVUS_REPORTS postcts_hold.rpt]

# Slide 19: NanoRoute global/detail va antenna fix. Spread tat timing-driven/SI-driven o buoc route.
################### ROUTING ##################
set_db route_design_detail_fix_antenna 1
set_db route_design_antenna_diode_insertion 1
set_db route_design_with_timing_driven 0
set_db route_design_with_eco 0
set_db route_design_with_litho_driven 0
set_db route_design_detail_post_route_litho_repair 0
set_db route_design_with_si_driven 0
set_db route_design_detail_auto_stop 1
set_db route_design_selected_net_only 0
set_db route_design_detail_end_iteration 20

route_design -global_detail

# Slide 20: toi uu setup va hold sau routing voi OCV.
################### POST ROUTE TIMING ANALYSIS ##################
set_db timing_analysis_type ocv
opt_design -post_route
opt_design -post_route -hold

# Slide 21: chen filler; ghi timing, DRC, connectivity va bao cao area.
################### ADD FILLER ##################
add_fillers -base_cells {FILL64 FILL32 FILL16 FILL8 FILL4 FILL2 FILL1} -prefix FILLER -mark_fixed

################### WRITE REPORT ##################
time_design -post_route -report_dir [file join $INNOVUS_REPORTS postroute_setup] > [file join $INNOVUS_REPORTS postroute_setup.rpt]
time_design -post_route -hold -report_dir [file join $INNOVUS_REPORTS postroute_hold] > [file join $INNOVUS_REPORTS postroute_hold.rpt]
check_drc -out_file [file join $INNOVUS_REPORTS drc.rpt]
check_connectivity -out_file [file join $INNOVUS_REPORTS connectivity.rpt]
report_area > ${INNOVUS_REPORTS}/${DESIGN_SYN}_rparea.log
report_qor -format html -out_file ${INNOVUS_REPORTS}/${DESIGN_SYN}_rpqor.html

# Slide 22: do power tren layout sau routing bang VCD syn_max va bao cao activity tung net.
flow_load_power_activity postroute
set_power_output_dir ${INNOVUS_DIR}
report_power -out_file [file join $INNOVUS_REPORTS power.rpt]
# Per-net activity sources are authoritative; the power header can be stale.
get_activity -net [get_nets *] -out_file [file join $INNOVUS_REPORTS power_activity.rpt]
get_activity -summary -out_file [file join $INNOVUS_REPORTS power_activity_summary.rpt]

set geometry_fd [open [file join $INNOVUS_REPORTS geometry.rpt] w]
foreach attribute {bbox core_bbox area} {
    if {![catch {get_db current_design .$attribute} value]} { puts $geometry_fd "$attribute $value" }
}
close $geometry_fd
if {![catch {get_db current_design .core_bbox} core_box]} {
    set core_box [concat {*}$core_box]
    report_density_in_area -area $core_box > [file join $INNOVUS_REPORTS density_core.rpt]
}
report_area > [file join $INNOVUS_REPORTS cell_area.rpt]

# Slide 23: xuat SDC/netlist/DEF/LEF, checkpoint va merge cell GDS.
# Slide 22: reset/extract RC va xuat SPEF trong khoi export ben duoi.
# Slide 24: flow nay xuat cell LEF; macro abstract va ETM la luong rieng.
################### WRITE DB ##################
write_sdc ${INNOVUS_OUTPUT}/${DESIGN_SYN}_layout.sdc
write_netlist ${INNOVUS_OUTPUT}/${DESIGN_SYN}_layout.v
write_def -routing ${INNOVUS_OUTPUT}/${DESIGN_SYN}_layout.def
write_lef_library ${INNOVUS_OUTPUT}/${DESIGN_SYN}_library.lef

reset_parasitics
extract_rc
write_parasitics -spef_file ${INNOVUS_OUTPUT}/${DESIGN_SYN}_layout.spef.gz

write_db [file join $INNOVUS_DIR checkpoints routed]
write_stream ${INNOVUS_OUTPUT}/${DESIGN_SYN}.gds \
	-lib_name DesignLib \
	-merge [list $CELL_GDS] \
	-unit 2000 -mode all

# Slide 11 / 23: SDF Innovus tu view hold/setup cho GLS sau route.
# Timing data from the same final extracted design, for gate-level simulation.
write_sdf $ROUTE_SDF -min_view default_analysis_view_hold -max_view default_analysis_view_setup -typical_view default_analysis_view_setup -target_application verilog -version 2.1 -edges check_edge -map_negative_checks -map_removal -map_recrem split -map_setuphold merge_when_paired
puts "FLOW_STAGE_PASS innovus"
exit 0
