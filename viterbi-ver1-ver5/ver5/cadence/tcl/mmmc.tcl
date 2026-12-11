# Slide 12: tao library set, RC corner, delay corner, constraint mode va analysis views.
# Setup/power SS, hold FF; doc SDC da xuat tu Genus.
# Sourced after set_env.tcl. PVT and RC assumptions are recorded in run reports.
create_library_set -name default_libset_max -timing [list $LIB_SLOW]
create_library_set -name default_libset_min -timing [list $LIB_FAST]
create_timing_condition -name default_mapping_tc_1 -library_sets [list default_libset_max]
create_timing_condition -name default_mapping_tc_2 -library_sets [list default_libset_min]
create_rc_corner -name default_rc_corner_worst \
    -pre_route_res 1 -post_route_res 1 -pre_route_cap 1 -post_route_cap 1 \
    -post_route_cross_cap 1 -pre_route_clock_res 0 -pre_route_clock_cap 0 \
    -qrc_tech $QRC_TECH
create_delay_corner -name default_delay_corner_max -timing_condition default_mapping_tc_1 -rc_corner default_rc_corner_worst
create_delay_corner -name default_delay_corner_min -timing_condition default_mapping_tc_2 -rc_corner default_rc_corner_worst
create_constraint_mode -name default_constraint_mode -sdc_files [list [file join $GENUS_OUTPUT ${DESIGN}_syn.sdc]]
create_analysis_view -name default_analysis_view_setup -constraint_mode default_constraint_mode -delay_corner default_delay_corner_max
create_analysis_view -name default_analysis_view_hold -constraint_mode default_constraint_mode -delay_corner default_delay_corner_min
set_analysis_view -setup [list default_analysis_view_setup] -hold [list default_analysis_view_hold]
