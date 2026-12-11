from pathlib import Path
import json
import re
import sys

# Slide 20-22 / 25: tom tat timing, DRC, connectivity, power va kiem chung.
run = Path(sys.argv[1])
status = json.loads((run / "status.json").read_text())
reports = run / "innovus" / "reports"
geometry = (reports / "geometry.rpt").read_text()
bbox = re.search(r"^bbox\s+\{([^}]+)\}", geometry, re.MULTILINE)
x0, y0, x1, y1 = map(float, bbox.group(1).split())
die = (x1 - x0) * (y1 - y0)
power = status["ppa"]["total_power_mw"]
frequency = status["ppa"]["frequency_target_MHz"]
setup = status["timing"]["setup"]["wns_ns"]
hold = status["timing"]["hold"]["wns_ns"]
drc = "No DRC violations were found" in (reports / "drc.rpt").read_text()
connectivity = "Found no problems or warnings" in (reports / "connectivity.rpt").read_text()
window = (reports / "power_activity_window.rpt").read_text()
start = float(re.search(r"^start ([\d.]+)ns", window, re.MULTILINE)[1])
end = float(re.search(r"^end ([\d.]+)ns", window, re.MULTILINE)[1])
print(run.name)
print(f"Frequency: {frequency:.3f} MHz")
print(f"Die: {die:.2f} um^2 ({x1-x0:.2f} x {y1-y0:.2f} um)")
print(f"Estimated post-route power: {power:.6f} mW")
print(f"Estimated energy over the VCD measurement window: {power*(end-start)/1000:.4f} nJ")
gating = status.get("clock_gating", {})
if gating.get("gated_flop_count") is not None:
    print(f"Genus clock gating: {gating['gate_count']} gates, {gating['gated_flop_count']} gated flip-flops")
print(f"Setup/hold WNS: {setup:+.3f} / {hold:+.3f} ns")
print(f"DRC: {'PASS' if drc else 'FAIL'}; connectivity: {'PASS' if connectivity else 'FAIL'}")
checks = []
for stage in ("rtl", "syn_min", "syn_max", "route_min", "route_max"):
    log = (run / "logs" / f"{stage}.log").read_text(errors="replace")
    match = re.search(r"Total Checks\s*:\s*(\d+)\s+Passed\s*:\s*(\d+)\s+Failed\s*:\s*(\d+)", log)
    if not match:
        raise SystemExit(f"Missing testbench counters for {stage}")
    total, passed, failed = map(int, match.groups())
    checks.append(total > 0 and total == passed and not failed)
    print(f"{stage}: {passed}/{total} passed, {failed} failed")
ok = (frequency > 200 and die < 7000 and 0 <= power < 1.5 and setup >= 0 and hold >= 0
      and drc and connectivity and all(checks) and status["state"] == "PASS")
print(f"Acceptance: {'PASS' if ok else 'FAIL'}")
print(f"Reports: {reports}")
raise SystemExit(0 if ok else 1)
