#!/usr/bin/env bash
set -Eeuo pipefail
PROJECT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd -P)"
# Slide 02 / 02B: nap profile, moi truong tool va PDK; tao run rieng.
source "$PROJECT_DIR/design.env"
source "$PROJECT_DIR/tcl/tool_env.sh"
export FLOW_PROJECT_DIR="$PROJECT_DIR"
STOP_AFTER="${FLOW_STOP_AFTER:-}"
RESUME=0
POSITIONAL=()
while (($# > 0)); do
    case "$1" in
        --resume)
            RESUME=1
            shift
            ;;
        --rtl-cov-only)
            STOP_AFTER="coverage_report"
            shift
            ;;
        --stop-after)
            STOP_AFTER="${2:?Missing stage name for --stop-after}"
            shift 2
            ;;
        *)
            POSITIONAL+=("$1")
            shift
            ;;
    esac
done
case "$STOP_AFTER" in
    ""|rtl|coverage_report|genus|syn_min|syn_max|innovus|route_min|route_max) ;;
    *) printf 'Unknown stage: %s\n' "$STOP_AFTER" >&2; exit 2 ;;
esac
export FLOW_DESIGN="${POSITIONAL[0]:-${FLOW_DESIGN:-viterbi_top}}"
[[ "$FLOW_DESIGN" =~ ^[A-Za-z_][A-Za-z0-9_]*$ ]] || { echo "Invalid top module"; exit 2; }
export FLOW_CLOCK_PERIOD="${FLOW_CLOCK_PERIOD:-4.050000000000}"
export FLOW_CPUS="${FLOW_CPUS:-16}"
OPT_TAG="$(printf '%s' "${FLOW_OPT_ID:-OPT}" | tr -cs 'A-Za-z0-9_-' '_')"
OPT_TAG="${OPT_TAG#_}"; OPT_TAG="${OPT_TAG%_}"
[[ -n "$OPT_TAG" ]] || OPT_TAG="OPT"
RUN_ID="$(date +%Y%m%d_%H%M%S)_${OPT_TAG}_${FLOW_DESIGN}_$$"
if [[ ! -v FLOW_RUN_DIR ]]; then FLOW_RUN_DIR="$PROJECT_DIR/runs/$RUN_ID"; fi
export FLOW_RUN_DIR
mkdir -p -- "$(dirname -- "$FLOW_RUN_DIR")"
if (( RESUME )); then
    if [[ ! -f "$FLOW_RUN_DIR/status.json" || ! -f "$FLOW_RUN_DIR/reports/run_configuration.json" ]]; then
        echo "Invalid run to resume: $FLOW_RUN_DIR" >&2
        exit 2
    fi
else
    mkdir -- "$FLOW_RUN_DIR"
fi
exec 9>"$FLOW_RUN_DIR/.cadence.lock"
flock -n 9 || { echo "A Cadence process is already using this run." >&2; exit 2; }
export RESUME
mkdir -p "$FLOW_RUN_DIR/logs" "$FLOW_RUN_DIR/reports"
printf 'RUN_DIRECTORY=%s\n' "$FLOW_RUN_DIR"
CURRENT_STAGE=preflight
update_status() {
    python3 - "$CURRENT_STAGE" "$1" "${2:-0}" <<'PY'
import json,os,sys,time
from pathlib import Path
p=Path(os.environ['FLOW_RUN_DIR'])/'status.json'
d=json.loads(p.read_text()) if p.exists() else {'design':os.environ['FLOW_DESIGN'],'run_dir':str(p.parent),'stages':{},'signoff':'NOT_RUN'}
d['stages'][sys.argv[1]]={'state':sys.argv[2],'exit_code':int(sys.argv[3]),'updated':time.strftime('%Y-%m-%dT%H:%M:%S%z')}
if sys.argv[2]!='FAILED' or d.get('state')!='FAILED_VALIDATION':
    d['state']=sys.argv[2] if sys.argv[2] in ('FAILED','PARTIAL') else 'RUNNING'
p.write_text(json.dumps(d,indent=2))
PY
}
on_exit() {
    code=$?
    if (( code != 0 )); then update_status FAILED "$code"; printf 'FLOW_FAILED stage=%s run=%s\n' "$CURRENT_STAGE" "$FLOW_RUN_DIR" >&2; fi
}
stage_completed() {
    python3 - "$1" <<'PY'
import json, os, sys
from pathlib import Path
status = json.loads((Path(os.environ["FLOW_RUN_DIR"]) / "status.json").read_text())
stage = status["stages"].get(sys.argv[1], {})
sys.exit(0 if stage.get("state") == "PASSED" and stage.get("exit_code") == 0 else 1)
PY
}
pause_after() {
    if [[ "$STOP_AFTER" != "$1" ]]; then return 0; fi
    python3 - <<'PY'
import json, os
from pathlib import Path
p = Path(os.environ["FLOW_RUN_DIR"]) / "status.json"
status = json.loads(p.read_text())
if status["state"] != "PASS":
    status["state"] = "PARTIAL"
    p.write_text(json.dumps(status, indent=2))
PY
    printf 'STOP_AFTER=%s\n' "$1"
    exit 0
}
stage() {
    CURRENT_STAGE="$1"; shift
    if (( RESUME )) && stage_completed "$CURRENT_STAGE"; then
        printf '\n=== %s (reuse PASSED) ===\n' "$CURRENT_STAGE"
        return 0
    fi
    update_status RUNNING
    mkdir -p "$FLOW_RUN_DIR/work/$CURRENT_STAGE"
    printf '\n=== %s ===\n' "$CURRENT_STAGE"
    (cd "$FLOW_RUN_DIR/work/$CURRENT_STAGE" && "$@") 2>&1 | tee "$FLOW_RUN_DIR/logs/$CURRENT_STAGE.log"
    update_status PASSED
}
python3 -X utf8 - <<'PY'
import hashlib,json,os,math
from pathlib import Path
root=Path(os.environ["FLOW_PROJECT_DIR"])
rtl_raw=os.environ.get("FLOW_RTL_DIR","").strip()
rtl_dir=str((root/rtl_raw).resolve() if rtl_raw and not Path(rtl_raw).is_absolute() else (Path(rtl_raw).resolve() if rtl_raw else (root/"rtl").resolve()))
period=float(os.environ["FLOW_CLOCK_PERIOD"]); utilization=float(os.environ["FLOW_UTILIZATION"])
if not math.isfinite(period) or period<=0:raise ValueError("Invalid clock period")
if not math.isfinite(utilization) or not 0<utilization<1:raise ValueError("Invalid utilization")
configuration={
    "optimization_id":os.environ["FLOW_OPT_ID"],
    "rtl_dir":rtl_dir,
    "clock_period_ns":period,
    "frequency_target_MHz":1000/period,
    "initial_utilization":utilization,
    "clock_uncertainty_ns":float(os.environ["FLOW_CLOCK_UNCERTAINTY"]),
    "io_delay_max_ns":float(os.environ["FLOW_IO_DELAY_MAX"]),
    "io_delay_min_ns":float(os.environ["FLOW_IO_DELAY_MIN"]),
    "output_load_pf":float(os.environ["FLOW_OUTPUT_LOAD"]),
    "min_frequency_MHz":float(os.environ["FLOW_MIN_FREQ_MHZ"]),
    "max_die_area_um2":float(os.environ["FLOW_MAX_DIE_AREA_UM2"]),
    "max_power_mw":float(os.environ["FLOW_MAX_POWER_MW"]),
    "pdk_root":os.environ["FLOW_PDK_ROOT"],
    "dont_use_extra":os.environ.get("FLOW_DONT_USE_EXTRA","").strip(),
    "genus":{
        "power_effort":os.environ.get("FLOW_GENUS_POWER_EFFORT","").strip(),
        "leak_to_dyn_ratio":os.environ.get("FLOW_GENUS_LEAK_TO_DYN","").strip(),
        "vcd":os.environ.get("FLOW_GENUS_VCD","").strip()
    },
    "innovus":{
        "power_effort":os.environ.get("FLOW_INNOVUS_POWER_EFFORT","high").strip(),
        "leak_to_dyn_ratio":os.environ.get("FLOW_INNOVUS_LEAK_TO_DYN","0.0").strip(),
        "cts_buffers":os.environ.get("FLOW_CTS_BUFFERS","CLKBUFX2 CLKBUFX4").strip(),
        "cts_inverters":os.environ.get("FLOW_CTS_INVERTERS","CLKINVX1 CLKINVX2 CLKINVX4").strip(),
        "cts_target_skew":os.environ.get("FLOW_CTS_TARGET_SKEW","0.05").strip(),
        "cts_max_tran":os.environ.get("FLOW_CTS_MAX_TRAN","0.30").strip(),
        "cts_useful_skew":os.environ.get("FLOW_CTS_USEFUL_SKEW","false").strip()
    }
}
cg_min=int(os.environ["FLOW_CG_MIN_FLOPS"]); cg_max=int(os.environ["FLOW_CG_MAX_FLOPS"])
if not 1<=cg_min<=cg_max:raise ValueError("Invalid clock-gating bank limits")
enable_cg=os.environ.get("FLOW_ENABLE_CG","0")!="0"
configuration["clock_gating"]={
    "implementation":"automatic_discrete_latch" if enable_cg else "disabled",
    "min_flops":cg_min,
    "max_flops":cg_max,
    "exclude_insts":os.environ.get("FLOW_CG_EXCLUDE_INSTS","").strip(),
    "additional_enable_inference":False
}
run = Path(os.environ["FLOW_RUN_DIR"])
input_files = list(Path(rtl_dir).glob("*.v")) + list(Path(rtl_dir).glob("*.sv"))
for directory in ("tb", "data", "sdc", "tcl"):
    input_files.extend(p for p in (root / directory).iterdir() if p.is_file())
input_files.extend(root / name for name in ("design.env", "profile.json", "run_flow.sh"))
configuration["resume_sources"] = {
    str(p): hashlib.sha256(p.read_bytes()).hexdigest() for p in sorted(input_files) if p.is_file()
}
config_path = run / "reports/run_configuration.json"
if os.environ["RESUME"] == "1":
    status = json.loads((run / "status.json").read_text())
    if status.get("state") not in ("PARTIAL", "PASS"):
        raise SystemExit("Only a cleanly stopped or completed run can be resumed. Start a new run for failed/interrupted output.")
    if json.loads(config_path.read_text()) != configuration:
        raise SystemExit("Run inputs or configuration changed. Start a new run.")
else:
    config_path.write_text(json.dumps(configuration, indent=2))
PY
trap on_exit EXIT
# Slide 11 (RTL): tao VCD cho Genus va coverage IMC.
stage rtl tclsh "$PROJECT_DIR/tcl/xcelium_script.tcl" rtl
pause_after rtl
stage coverage_report imc -exec "$PROJECT_DIR/tcl/coverage_report.tcl"
python3 -X utf8 - "$FLOW_RUN_DIR" <<'PY'
from pathlib import Path
import re,json,sys
run=Path(sys.argv[1]);folder=run/'reports/coverage'
texts={n:(folder/n).read_text(errors='replace') for n in ['block_detail.rpt','expression_detail.rpt','fsm_detail.rpt','uncovered.rpt']}
assert all('*** There were no refinement files applied ***' in s for s in texts.values()),'Unexpected refinement or incomplete report'
instances=re.findall(r'^Instance name:\s*(\S+)',texts['block_detail.rpt'],re.M)
assert instances and all(n=='viterbi_top' or n.startswith('viterbi_top.') for n in instances),'Coverage scope does not match DUT'
def counts(text,label):
 pairs=[(int(a),int(b)) for a,b in re.findall(r'Number of covered '+label+r':\s*(\d+) of (\d+)',text)]
 assert pairs,'Missing metric '+label
 covered=sum(a for a,b in pairs);total=sum(b for a,b in pairs)
 assert total>0 and covered<=total,'Invalid metric '+label
 return {'covered':covered,'total':total,'percent':100*covered/total,'pass':covered==total}
metrics={k:counts(texts['block_detail.rpt'],n) for k,n in [('block','blocks'),('branch','branches'),('statement','statements')]}
metrics['expression']=counts(texts['expression_detail.rpt'],'expressions')
metrics['fsm_state']=counts(texts['fsm_detail.rpt'],'states')
metrics['fsm_transition']=counts(texts['fsm_detail.rpt'],'transitions')
# Condition truth values are read from the tool's FEC sensitization tables.
# Dashes are native don't-care terms, not user exclusions. No DUT bin is excluded.
required=set();hit=set();table_count=0
for instance_chunk in re.split(r'^Instance name:\s*',texts['expression_detail.rpt'],flags=re.M)[1:]:
 instance=instance_chunk.splitlines()[0].strip()
 for chunk in re.split(r'^index:\s*',instance_chunk,flags=re.M)[1:]:
  expression_id=chunk.split()[0]
  header=re.search(r'^index\s*\|\s*hit\s*\|\s*rval\s*\|([^\n]+)\n[- ]+\n',chunk,re.M)
  if not header:continue
  terms=re.findall(r'<(\d+)>',header[1]);assert terms,'Missing FEC terms'
  rows=chunk[header.end():].split('\n\n',1)[0]
  seen_row=False
  for row in rows.splitlines():
   m=re.match(r'^\s*[\d.]+\s*\|\s*(\S+)\s*\|\s*(\S+)\s*\|\s*(.*?)\s*$',row)
   if not m:continue
   seen_row=True;values=m[3].split();assert len(values)==len(terms),'Unknown FEC row format'
   for term,value in zip(terms,values):
    if value in ['0','1']:
     key=(instance,expression_id,term,value);required.add(key)
     if m[1].isdigit() and int(m[1])>0:hit.add(key)
  assert seen_row,'Empty FEC table';table_count+=1
assert required and table_count>0,'Missing condition truth-value tables'
covered=len(required & hit);total=len(required)
metrics['condition']={'covered':covered,'total':total,'percent':100*covered/total,'pass':covered==total,'basis':'Boolean term truth-values in native Cadence FEC tables; not a separate Questa metric','fec_tables':table_count}
for text in texts.values():
 assert not re.search(r'Number of excluded [^:\n]+:\s*[1-9]',text),'Excluded coverage bins detected'
result={'scope':'viterbi_top and all DUT descendants','metrics':metrics,'all_required_passed':all(metrics[k]['pass'] for k in ['statement','branch','fsm_state','fsm_transition','condition','expression']),'raw_reports':list(texts),'refinements':[],'uncovered_report':str(folder/'uncovered.rpt'),'tool_note':'IMC 23.09 reads Xcelium coverage engine 24.09-s013; tool version notice retained in log'}
(folder/'coverage.json').write_text(json.dumps(result,indent=2)+'\n')
print(json.dumps(result))
PY
if [[ "$STOP_AFTER" == coverage_report ]]; then
    CURRENT_STAGE=coverage_report
    python3 - <<'PY'
import json, os
from pathlib import Path
p = Path(os.environ["FLOW_RUN_DIR"]) / "reports/coverage/coverage.json"
if not json.loads(p.read_text())["all_required_passed"]:
    raise SystemExit("Coverage requirements were not met.")
PY
fi
pause_after coverage_report
# Slide 03-10: Genus tu doc thu vien/SDC den mapping va xuat netlist/SDF.
stage genus genus -no_gui -batch -abort_on_error -log "$FLOW_RUN_DIR/logs/genus_tool" -files "$PROJECT_DIR/tcl/genus_script.tcl"
pause_after genus
# Slide 11 (sau Genus): chay GLS TT; Innovus doc VCD luot syn_max.
stage syn_min tclsh "$PROJECT_DIR/tcl/xcelium_script.tcl" syn_min
pause_after syn_min
stage syn_max tclsh "$PROJECT_DIR/tcl/xcelium_script.tcl" syn_max
pause_after syn_max
# Slide 12-23: physical implementation, kiem tra va xuat GDSII.
stage innovus innovus -stylus -no_gui -batch -abort_on_error -log "$FLOW_RUN_DIR/logs/innovus_tool" -files "$PROJECT_DIR/tcl/innovus_script.tcl"
pause_after innovus
# Slide 11 (sau Innovus): chay GLS voi SDF fast/slow view sau routing.
stage route_min tclsh "$PROJECT_DIR/tcl/xcelium_script.tcl" route_min
pause_after route_min
stage route_max tclsh "$PROJECT_DIR/tcl/xcelium_script.tcl" route_max
pause_after route_max
# Slide 25: kiem tra log, TB, SDF, DRC, connectivity, timing va nguong PPA.
CURRENT_STAGE=validation
python3 - "$PROJECT_DIR" <<'PY' | tee "$FLOW_RUN_DIR/reports/validation.log"
import hashlib,json,os,re,sys,time,struct,math
from pathlib import Path
root=Path(sys.argv[1]);run=Path(os.environ['FLOW_RUN_DIR']);design=os.environ['FLOW_DESIGN'];issues=[]
simulation_results={}
for stage in ['rtl','syn_min','syn_max','route_min','route_max']:
    log=(run/'logs'/(stage+'.log')).read_text(errors='replace')
    if 'FLOW_SIM_PASS' not in log or 'FLOW_STAGE_PASS '+stage not in log:issues.append(stage+': missing simulation pass marker')
    if re.search(r'\*[EF],|Timing violation|timing violation',log):issues.append(stage+': simulator errors/timing violations')
    counts=re.search(r'Total Checks\s*:\s*(\d+)\s+Passed\s*:\s*(\d+)\s+Failed\s*:\s*(\d+)',log)
    if not counts:
        issues.append(stage+': missing testbench counters')
    else:
        total,passed,failed=map(int,counts.groups())
        simulation_results[stage]={'total':total,'passed':passed,'failed':failed}
        if not total or passed!=total or failed:issues.append(stage+': testbench checks failed')
    wave=run/'simulation'/stage/'wave.vcd'
    if not wave.exists() or wave.stat().st_size==0:issues.append(stage+': missing VCD')
    if stage!='rtl':
        sdf_log=run/'simulation'/stage/'sdf.log'
        if not sdf_log.exists() or sdf_log.stat().st_size==0:issues.append(stage+': missing SDF annotation log')
        if re.search(r'\*W,SDF|\*E,SDF|\*F,SDF',log):issues.append(stage+': SDF annotation warning/error')
        path_stats=re.search(r'No\. of Pathdelays[^\n]*Annotated\s*=\s*([\d.]+)%',log)
        check_stats=re.search(r'No\. of Tchecks[^\n]*Annotated\s*=\s*([\d.]+)%',log)
        if not path_stats or float(path_stats[1])<100:issues.append(stage+': path-delay annotation below 100%')
        if not check_stats or float(check_stats[1])<=0:issues.append(stage+': timing-check annotation not confirmed')
for stage in ['genus','innovus']:
    log=(run/'logs'/(stage+'.log')).read_text(errors='replace')
    if 'FLOW_STAGE_PASS '+stage not in log:issues.append(stage+': missing completion marker')
    if re.search(r'^\s*\*\*ERROR|^Error\s*:',log,re.M):issues.append(stage+': tool errors')
out=run/'innovus/outputs'
for name in [design+'_syn.gds',design+'_syn_layout.v',design+'_syn_layout.def',design+'_syn_layout.sdc',design+'_syn_layout.spef.gz',design+'_syn_layout.sdf']:
    p=out/name
    if not p.exists() or p.stat().st_size==0:issues.append('Missing output '+name)
gds_file=out/(design+"_syn.gds")
gds_integrity={}
if gds_file.exists():
    data=gds_file.read_bytes(); offset=0; structures=set(); references=set()
    while offset<len(data):
        if data[offset:offset+4]==b"\0\0\0\0":
            if any(data[offset:]):raise RuntimeError("Invalid GDS padding")
            break
        if offset+4>len(data):raise RuntimeError("Truncated GDS header")
        size,kind,dtype=struct.unpack(">HBB",data[offset:offset+4])
        if size<4 or size%2 or offset+size>len(data):raise RuntimeError("Invalid GDS record")
        value=data[offset+4:offset+size]
        if kind==6:structures.add(value.decode("ascii").rstrip("\0"))
        if kind==18:references.add(value.decode("ascii").rstrip("\0"))
        offset+=size
    missing=sorted(references-structures)
    gds_integrity={"structure_count":len(structures),"missing_references":missing,"top_present":design in structures}
    if missing:issues.append("GDS missing master-cell definitions: "+", ".join(missing))
    if design not in structures:issues.append("GDS top structure missing")
timing={}
for mode in ['setup','hold']:
    p=run/'innovus/reports'/('postroute_'+mode+'.rpt')
    text=p.read_text(errors='replace') if p.exists() else ''
    wns=re.search(r'WNS\s*\(ns\):\s*\|\s*([-+\d.]+)',text)
    tns=re.search(r'TNS\s*\(ns\):\s*\|\s*([-+\d.]+)',text)
    if not wns or not tns:issues.append('Missing parsed '+mode+' timing summary')
    else:
        timing[mode]={'wns_ns':float(wns[1]),'tns_ns':float(tns[1])}
        if float(wns[1])<0 or float(tns[1])<0:issues.append(mode+' timing not met')
for kind in ['drc','connectivity']:
    p=run/'innovus/reports'/(kind+'.rpt')
    text=p.read_text(errors='replace') if p.exists() else ''
    clean=('No DRC violations were found' in text) if kind=='drc' else ('Found no problems or warnings' in text)
    if not clean:issues.append(kind+' report not confirmed clean')
p=run/'innovus/reports/power.rpt'
text=p.read_text(errors='replace') if p.exists() else ''
coverage=re.search(r'Design annotation coverage:\s*(\d+)\s*/\s*(\d+)',text)
activity_file=run/'innovus/reports/power_activity.rpt'
activity_text=activity_file.read_text(errors='replace') if activity_file.exists() else ''
activity_rows=re.findall(r'^(\S+)\s+(\S+)(?:\s+([+\d.eE-]+)\s+([+\d.eE-]+))?\s*$',activity_text,re.M)
vcd_nets=sum(row[1]=='activity_file' for row in activity_rows)
propagated_nets=sum(row[1]=='propagation' for row in activity_rows)
if not activity_rows or vcd_nets==0:issues.append('Live per-net VCD annotation not confirmed nonzero')
power_activity={'vcd_nets':vcd_nets,'propagated_nets':propagated_nets,'total_nets':len(activity_rows),'source':'get_activity per-net report'}
if activity_rows:power_activity['vcd_coverage_pct']=round(100*vcd_nets/len(activity_rows),2)
warnings=[]
if coverage and int(coverage[1])!=vcd_nets:
    warnings.append('Power-report header coverage differs from live per-net activity; retain both reports for review')
    power_activity['power_report_header']=coverage.group(0)

clock_gating={}
cg_report=run/'genus/reports/clock_gating_mapped.rpt'
cg_text=cg_report.read_text(errors='replace') if cg_report.exists() else ''
gate_count=re.search(r'^\s*Total Clock Gating Instances\s+(\d+)',cg_text,re.M)
gated_count=re.search(r'^\s*Total Gated Flip-flops\s+(\d+)',cg_text,re.M)
if not gate_count or not gated_count:
    issues.append('Missing mapped clock-gating coverage report')
else:
    enable_cg=os.environ.get('FLOW_ENABLE_CG','1')!='0'
    clock_gating={'implementation':'automatic_discrete_latch' if enable_cg else 'disabled','gate_count':int(gate_count[1]),'gated_flop_count':int(gated_count[1]),'report':str(cg_report)}
    if enable_cg and (int(gate_count[1])<=0 or int(gated_count[1])<=0):
        issues.append('Clock gating requested but no gated registers were confirmed')
    if (not enable_cg) and (int(gate_count[1])!=0 or int(gated_count[1])!=0):
        issues.append('Clock gating disabled (FLOW_ENABLE_CG=0) but gated cells were inferred')
for label,path in [('synthesis',run/'genus/outputs'/(design+'_syn.v')),('route',out/(design+'_syn_layout.v'))]:
    text=path.read_text(errors='replace') if path.exists() else ''
    if not text:issues.append(label+': missing netlist for clock-gating cell checks')
    if re.search(r'^\s*(?:ICGX1|SDFF[A-Za-z0-9_]*)\s+',text,re.M):
        issues.append(label+': excluded ICGX1 or scan flop present')
code_coverage={}
coverage_file=run/'reports/coverage/coverage.json'
coverage_log=run/'logs/coverage_report.log'
if coverage_file.exists():
    code_coverage=json.loads(coverage_file.read_text())
    metrics=code_coverage.get('metrics',{})
    for metric in ['statement','branch','fsm_state','fsm_transition','condition','expression']:
        values=metrics.get(metric,{})
        if not isinstance(values.get('covered'),int) or not isinstance(values.get('total'),int) or values.get('total',0)<=0 or values.get('covered')!=values.get('total'):
            issues.append('DUT coverage not 100%: '+metric)
else:
    issues.append('Missing normalized DUT coverage report')
coverage_text=coverage_log.read_text(errors='replace') if coverage_log.exists() else ''
if 'FLOW_STAGE_PASS coverage_report' not in coverage_text or re.search(r'\*E,|\*F,',coverage_text):
    issues.append('Coverage report stage incomplete or contains tool errors')
flow_checks_passed=not issues
goal_issues=[]
configuration=json.loads((run/"reports/run_configuration.json").read_text())
def opt001_number(pattern,text,label):
    match=re.search(pattern,text,re.M)
    if not match:
        goal_issues.append("Missing metric: "+label);return None
    value=float(match[1])
    if not math.isfinite(value) or value<0:
        goal_issues.append("Invalid metric: "+label);return None
    return value
geometry_path=run/"innovus/reports/geometry.rpt"
geometry_text=geometry_path.read_text(errors="replace") if geometry_path.exists() else ""
core_match=re.search(r"^core_bbox\s+\{([^}]+)\}",geometry_text,re.M)
core_area=None
if core_match:
    box=[float(value) for value in core_match[1].split()]
    if len(box)==4 and all(math.isfinite(value) for value in box) and box[2]>box[0] and box[3]>box[1]:core_area=(box[2]-box[0])*(box[3]-box[1])
box_match=re.search(r"^bbox\s+\{([^}]+)\}",geometry_text,re.M)
die_area=None
if box_match:
    box=[float(value) for value in box_match[1].split()]
    if len(box)==4 and all(math.isfinite(value) for value in box) and box[2]>box[0] and box[3]>box[1]:die_area=(box[2]-box[0])*(box[3]-box[1])
if die_area is None:goal_issues.append("Missing/invalid die bbox area")
power_path=run/"innovus/reports/power.rpt"
power_text=power_path.read_text(errors="replace") if power_path.exists() else ""
power_mw=opt001_number(r"^Total Power:\s*([-+\d.eE]+)",power_text,"total power")
if not re.search(r"Power Units\s*=\s*1\s*mW\b",power_text):
    goal_issues.append("Power units not confirmed as 1 mW");power_mw=None
cell_path=run/"innovus/reports/cell_area.rpt"
cell_text=cell_path.read_text(errors="replace") if cell_path.exists() else ""
cell_area=opt001_number(r"^"+re.escape(design)+r"\s+\d+\s+([-+\d.eE]+)",cell_text,"cell area")
frequency=configuration["frequency_target_MHz"]
goal_checks={"frequency_min":frequency>configuration["min_frequency_MHz"],"die_area":die_area is not None and die_area<configuration["max_die_area_um2"],"power":power_mw is not None and power_mw<configuration["max_power_mw"]}
if not goal_checks["frequency_min"]:goal_issues.append("Frequency below minimum")
if not goal_checks["die_area"]:goal_issues.append("Die area must be below "+str(configuration["max_die_area_um2"])+" um2")
if power_mw is not None and not goal_checks["power"]:goal_issues.append("Power exceeds "+str(configuration["max_power_mw"])+" mW: "+str(power_mw))
ppa={"frequency_target_MHz":frequency,"core_area_um2":core_area,"die_area_um2":die_area,"cell_area_um2":cell_area,"total_power_mw":power_mw,"constraints":goal_checks,"constraints_met":all(goal_checks.values()),"power_basis":"SS 1.62 V/125 C estimate; syn_max TT dataset VCD"}
issues.extend(goal_issues)
status=json.loads((run/'status.json').read_text())
status.update(optimization_id=configuration['optimization_id'],configuration=configuration,flow_checks_passed=flow_checks_passed,ppa=ppa,feasible=flow_checks_passed and not goal_issues and all(goal_checks.values()))
status['clock_gating']=clock_gating
status['code_coverage']=code_coverage
status['simulation_results']=simulation_results
status.update(gds_integrity=gds_integrity,state='PASS' if not issues else 'FAILED_VALIDATION',signoff='NOT_RUN',timing=timing,issues=issues,power_activity=power_activity,warnings=warnings)
status['assumptions']={'clock_period_ns':float(os.environ['FLOW_CLOCK_PERIOD']),'functional_scope':'K=3, rate=1/2, parallel 16-bit enable/done, free final state','synthesis_sdf':'single TT corner copied into all tuple slots; syn_min and syn_max are the same nominal TT model, not FF/SS','timing_check_coverage':'report separately; model pulse-width checks absent from synthesized SDF remain unannotated','RC':'same provided RC technology used for both PVT views; not independently signoff-qualified','IO':'max 1 ns/min 0.2 ns, load 0.005 pF; asynchronous rstn timed, including recovery/removal','clock_uncertainty_ns':float(os.environ['FLOW_CLOCK_UNCERTAINTY'])}
rtl_path_active=Path(configuration['rtl_dir'])
sha_map={}
for p in sorted(rtl_path_active.iterdir()):
    if p.is_file():
        try:
            key=str(p.relative_to(root))
        except ValueError:
            key='rtl/'+p.name
        sha_map[key]=hashlib.sha256(p.read_bytes()).hexdigest()
for folder in ['tb','sdc','tcl','data']:
    for p in sorted((root/folder).iterdir()):
        if p.is_file():sha_map[str(p.relative_to(root))]=hashlib.sha256(p.read_bytes()).hexdigest()
for name in ['design.env','run_flow.sh']:
    sha_map[name]=hashlib.sha256((root/name).read_bytes()).hexdigest()
status['source_sha256']=sha_map
(run/'status.json').write_text(json.dumps(status,indent=2))
print(json.dumps(status,indent=2))
if issues:sys.exit(1)
PY
trap - EXIT
printf '\nFLOW_PASS (implementation and configured checks; foundry signoff NOT_RUN)\nRUN_DIRECTORY=%s\n' "$FLOW_RUN_DIR"
