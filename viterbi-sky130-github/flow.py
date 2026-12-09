from pathlib import Path
import argparse
import datetime
import json
import os
import re
import shutil
import signal
import subprocess
import sys
import time
import uuid

ROOT = Path(__file__).resolve().parent
VARIANTS = ROOT / "variants"
TB_TOP = "tb_viterbi_top"


def require(*commands):
    for command in commands:
        if shutil.which(command) is None:
            raise SystemExit(f"Missing executable on PATH: {command}")


def stop_posix_group(pid):
    for sig, delay in ((signal.SIGTERM, 1), (signal.SIGKILL, 0)):
        try:
            os.killpg(pid, sig)
        except ProcessLookupError:
            return
        time.sleep(delay)


def stop_run_workers(run):
    if not Path("/proc").is_dir():
        return
    for sig, delay in ((signal.SIGTERM, 1), (signal.SIGKILL, 0)):
        found = False
        for proc in Path("/proc").glob("[0-9]*"):
            try:
                if proc.stat().st_uid != os.getuid():
                    continue
                cwd = (proc / "cwd").resolve(strict=True)
                if cwd == run or run in cwd.parents:
                    os.kill(int(proc.name), sig)
                    found = True
            except OSError:
                continue
        if not found:
            return
        time.sleep(delay)


def execute(command, cwd, logfile, timeout_seconds, env, run, error_log=None):
    print(f"Log: {logfile}", flush=True)
    with logfile.open("w", encoding="utf-8") as output:
        process = subprocess.Popen(
            command, cwd=cwd, env=env, stdout=output, stderr=subprocess.STDOUT,
            stdin=subprocess.DEVNULL, start_new_session=os.name == "posix",
            creationflags=subprocess.CREATE_NEW_PROCESS_GROUP if os.name == "nt" else 0,
        )
        try:
            result = process.wait(timeout=timeout_seconds)
        except subprocess.TimeoutExpired:
            raise SystemExit(f"Command timed out after {timeout_seconds}s. See {error_log or logfile}")
        finally:
            if os.name == "posix":
                stop_posix_group(process.pid)
                stop_run_workers(run)
            elif process.poll() is None:
                subprocess.run(["taskkill", "/PID", str(process.pid), "/T", "/F"],
                               stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, check=False)
            process.wait()
    if result:
        raise SystemExit(f"Tool exited {result}. See {error_log or logfile}")


def simulate(simulator, project, run, profile, timeout_seconds, env):
    required = ("vlib", "vlog", "vsim") if simulator == "questa" else ("xrun",)
    require(*required)
    run.mkdir()
    rtl = sorted((project / "rtl").glob("*.v"))
    tb = [project / "tb" / f"{TB_TOP}.v", project / "tb" / "viterbi_reference_model.v"]
    files = [str(path) for path in [*rtl, *tb]]
    args = [f"+INPUT_FILE={project / 'data' / 'input.txt'}",
            f"+OUTPUT_FILE={project / 'data' / 'output.txt'}",
            f"+CLOCK_PERIOD={profile['FLOW_CLOCK_PERIOD']}", "+VCD_FILE=wave.vcd"]
    if simulator == "questa":
        execute(["vlib", "work"], run, run / "vlib.log", timeout_seconds, env, run)
        execute(["vlog", "-work", "work", "-sv", "-timescale", "1ns/1ps", *files],
                run, run / "vlog.log", timeout_seconds, env, run)
        command = ["vsim", "-c", "-onfinish", "stop", "-wlf", "waves.wlf", f"work.{TB_TOP}",
                   *args, "-do", "onerror {quit -code 1}; run -all; quit -f"]
    else:
        command = ["xrun", "-64bit", "-sv", "-timescale", "1ns/1ps", "-access", "+rwc",
                   "-top", TB_TOP, *files, *args]
    logfile = run / "testbench.log"
    execute(command, run, logfile, timeout_seconds, env, run)
    summary = re.search(r"Total Checks\s*:\s*(\d+)\s+.*?Passed\s*:\s*(\d+)\s+.*?Failed\s*:\s*(\d+)",
                        logfile.read_text(errors="replace"), re.S)
    if summary is None:
        raise SystemExit(f"Missing testbench counters. See {logfile}")
    total, passed, failed = map(int, summary.groups())
    print(f"Testbench: {passed}/{total} passed, {failed} failed")
    if not total or total != passed or failed:
        raise SystemExit(1)


def main():
    variants = sorted(p.name for p in VARIANTS.iterdir() if (p / "profile.json").is_file())
    parser = argparse.ArgumentParser()
    parser.add_argument("tool", choices=("list", "questa", "xcelium", "cadence"))
    parser.add_argument("variant", nargs="?", choices=variants)
    parser.add_argument("--stop-after", choices=("coverage_report", "genus", "innovus"))
    parser.add_argument("--timeout", type=int, default=1200, help="timeout in seconds")
    args = parser.parse_args()
    if args.tool == "list":
        print("\n".join(variants))
        return
    if not args.variant or args.timeout <= 0:
        parser.error("provide a variant and a positive timeout")
    if args.stop_after and args.tool != "cadence":
        parser.error("--stop-after is for cadence")
    project = VARIANTS / args.variant
    profile = json.loads((project / "profile.json").read_text())
    now = datetime.datetime.now().strftime("%Y%m%d_%H%M%S")
    run = ROOT / "runs" / args.variant / f"{now}_{args.tool}_{uuid.uuid4().hex[:8]}"
    run.parent.mkdir(parents=True, exist_ok=True)
    print(f"RUN_DIRECTORY={run}", flush=True)
    env = dict(os.environ, **profile, FLOW_RUN_DIR=str(run), FLOW_RTL_DIR=str(project / "rtl"))
    if args.tool != "cadence":
        simulate(args.tool, project, run, profile, args.timeout, env)
        return
    if os.name != "posix":
        parser.error("run the Cadence implementation flow on the Linux CAD host")
    require("bash", "python3", "tclsh", "genus", "innovus", "xrun", "imc")
    if not env.get("FLOW_PDK_ROOT"):
        parser.error("set FLOW_PDK_ROOT to your installed SKY130 9T library")
    env["FLOW_PDK_ROOT"] = str(Path(env["FLOW_PDK_ROOT"]).expanduser().resolve())
    command = ["bash", str(project / "run_flow.sh")]
    if args.stop_after:
        command.extend(["--stop-after", args.stop_after])
    # Keep output outside the flow directory until run_flow.sh creates it.
    console = run.with_suffix(".console.log")
    try:
        execute(command, project, console, args.timeout, env, run, run / "logs" / "console.log")
    finally:
        if (run / "logs").is_dir() and console.exists():
            console.rename(run / "logs" / "console.log")
            print(f"Console log: {run / 'logs' / 'console.log'}")
    if (run / "status.json").is_file():
        print(f"Status: {json.loads((run / 'status.json').read_text())['state']}")


def interrupt(signum, _frame):
    raise SystemExit(128 + signum)


if __name__ == "__main__":
    if os.name == "posix":
        signal.signal(signal.SIGTERM, interrupt)
        signal.signal(signal.SIGHUP, interrupt)
    try:
        main()
    except KeyboardInterrupt:
        raise SystemExit(130)
