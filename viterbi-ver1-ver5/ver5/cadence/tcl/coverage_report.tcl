# Slide 11: IMC doc database coverage DUT cua luot Xcelium RTL.
# Raw DUT coverage only: do not load refinement or exclusion files.
set run_dir [file normalize $::env(FLOW_RUN_DIR)]
set coverage_dir [file join $run_dir coverage]
set report_dir [file join $run_dir reports coverage]
file mkdir $report_dir
set matches [glob -nocomplain -types d [file join $coverage_dir * rtl_spec]]
if {[llength $matches] != 1} { error "Expected exactly one RTL coverage run: $matches" }
load -run [lindex $matches 0]
set dut_scope viterbi_top
report -summary -metrics all -cumulative on -grading both -out [file join $report_dir summary.rpt]
foreach metric {block expression fsm} {
    report -detail -metrics $metric -all -source on -out [file join $report_dir [format {%s_detail.rpt} $metric]]
}
report -detail -metrics all -uncovered -source on -out [file join $report_dir uncovered.rpt]
report_metrics -detail -metrics all -out [file join $report_dir html] -overwrite

puts "FLOW_STAGE_PASS coverage_report"
exit
