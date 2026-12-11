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
VERSIONS = ("ver1", "ver2", "ver3", "ver4", "ver5")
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
                # A rejected resume never acquired the lock for that run.
                with logfile.open(encoding="utf-8", errors="replace") as stream:
                    owns_run = error_log is None or any(
                        line.rstrip() == f"RUN_DIRECTORY={run}" for line in stream
                    )
                if owns_run:
                    stop_run_workers(run)
            elif process.poll() is None:
                subprocess.run(["taskkill", "/PID", str(process.pid), "/T", "/F"],
                               stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, check=False)
            process.wait()
    if result:
        raise SystemExit(f"Tool exited {result}. See {error_log or logfile}")


# Slide 11: diem vao mo phong RTL doc lap; co them QuestaSim cho may ca nhan.
def simulate(tool, version, run, timeout, coverage, wave):
    rtl = sorted((ROOT / version / "rtl").glob("*.v"))
    tb = ROOT / "tb" / f"{TB_TOP}.v"
    if len(rtl) != 9 or not tb.is_file():
        raise SystemExit(f"Incomplete sources for {version}")
    pm_zero = version in ("ver3", "ver4", "ver5")
    vectors = ROOT / "vectors" / "pm0" if pm_zero else ROOT / "vectors"
    vector_arg = Path(os.path.relpath(vectors, run)).as_posix()
    plusargs = [f"+VECTOR_DIR={vector_arg}", f"+PM_ZERO={int(pm_zero)}", f"+VER={version}"]
    env = os.environ.copy()
    run.mkdir()
    if tool == "questa":
        extra = ["+cover=bcesf"] if coverage else []
        execute(["vlib", "work"], run, run / "vlib.log", timeout, env, run)
        execute(["vlog", "-work", "work", "-sv", "-timescale", "1ns/1ps",
                 *extra, *map(str, rtl)], run, run / "vlog_rtl.log", timeout, env, run)
        execute(["vlog", "-work", "work", "-sv", "-timescale", "1ns/1ps", str(tb)],
                run, run / "vlog_tb.log", timeout, env, run)
        commands = ["onerror {quit -code 1}"]
        if wave:
            commands.append(f"log -r /{TB_TOP}/u_dut/*")
        commands.append("run -all")
        if coverage:
            commands.append("coverage save coverage.ucdb")
        commands.append("quit -f")
        options = ["-coverage"] if coverage else []
        if wave:
            options += ["-voptargs=+acc", "-wlf", "waves.wlf"]
        cmd = ["vsim", "-c", "-onfinish", "stop", *options, f"work.{TB_TOP}",
               *plusargs, "-do", "; ".join(commands)]
    else:
        cmd = ["xrun", "-64bit", "-sv", "-timescale", "1ns/1ps",
               "-top", TB_TOP, *map(str, rtl), str(tb), *plusargs]
    logfile = run / "testbench.log"
    execute(cmd, run, logfile, timeout, env, run)
    if coverage:
        execute(["vcover", "report", "-code", "bcesf", f"-instance=/{TB_TOP}/u_dut",
                 "-recursive", "coverage.ucdb"], run, run / "coverage.txt", timeout, env, run)

    log = logfile.read_text(errors="replace")
    counts = re.search(r"Total Checks\s*:\s*(\d+).*?Passed\s*:\s*(\d+).*?Failed\s*:\s*(\d+)", log, re.S)
    cases = re.search(r"Testcases Executed\s*:\s*(\d+)\s*/\s*(\d+)", log)
    if counts is None or cases is None:
        raise SystemExit(f"Missing testbench results. See {logfile}")
    total, passed, failed = map(int, counts.groups())
    run_cases, expected_cases = map(int, cases.groups())
    print(f"{version}: {run_cases}/{expected_cases} cases; {passed}/{total} passed, {failed} failed")
    if (run_cases, expected_cases) != (26, 26) or not total or passed != total or failed:
        raise SystemExit(f"Testbench failed. See {logfile}")


# Slide 02: nap profile spread va chay chuoi lenh Genus/Xcelium/Innovus.
def run_cadence(run, timeout, stop_after, resume):
    project = ROOT / "ver5" / "cadence"
    profile = json.loads((project / "profile.json").read_text())
    env = dict(os.environ, **profile, FLOW_RUN_DIR=str(run), FLOW_RTL_DIR=str(ROOT / "ver5" / "rtl"))
    if not env.get("FLOW_PDK_ROOT"):
        raise SystemExit("Set FLOW_PDK_ROOT to your installed SKY130 9T library")
    env["FLOW_PDK_ROOT"] = str(Path(env["FLOW_PDK_ROOT"]).expanduser().resolve())
    command = ["bash", str(project / "run_flow.sh")]
    if resume:
        command.append("--resume")
    if stop_after:
        command.extend(["--stop-after", stop_after])
    console = run.with_name(f"{run.name}.{uuid.uuid4().hex[:8]}.console.log")
    try:
        execute(command, project, console, timeout, env, run, run / "logs" / (console.name if resume else "console.log"))
    finally:
        if (run / "logs").is_dir() and console.exists():
            destination = run / "logs" / ("console.log" if not resume else console.name)
            console.rename(destination)
            print(f"Console log: {destination}")
    print(f"Status: {json.loads((run / 'status.json').read_text())['state']}")


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("tool", choices=("questa", "xcelium", "cadence"))
    parser.add_argument("version", choices=(*VERSIONS, "all"))
    parser.add_argument("--timeout", type=int, default=1200, help="seconds per tool command")
    parser.add_argument("--coverage", action="store_true", help="export QuestaSim DUT coverage")
    parser.add_argument("--wave", action="store_true", help="record a QuestaSim WLF waveform")
    parser.add_argument("--stop-after", choices=("rtl", "coverage_report", "genus", "syn_min", "syn_max", "innovus", "route_min", "route_max"))
    locations = parser.add_mutually_exclusive_group()
    locations.add_argument("--run-dir", type=Path, help="create this Cadence run directory")
    locations.add_argument("--resume", type=Path, help="continue a cleanly stopped Cadence run")
    args = parser.parse_args()
    if args.timeout <= 0:
        parser.error("--timeout must be positive")
    if args.tool != "questa" and (args.wave or args.coverage):
        parser.error("--wave and --coverage are available with QuestaSim")
    if args.tool != "cadence" and (args.stop_after or args.resume or args.run_dir):
        parser.error("--stop-after, --run-dir and --resume require the Cadence flow")
    if args.tool == "questa":
        require("vlib", "vlog", "vsim")
        if args.coverage:
            require("vcover")
    elif args.tool == "xcelium":
        require("xrun")
    else:
        if os.name != "posix" or args.version != "ver5":
            parser.error("the Cadence implementation flow runs ver5 on Linux")
        require("bash", "python3", "tclsh", "genus", "innovus", "xrun", "imc", "flock")

    for version in VERSIONS if args.version == "all" else (args.version,):
        now = datetime.datetime.now().strftime("%Y%m%d_%H%M%S")
        run = ROOT / "runs" / version / f"{now}_{args.tool}_{uuid.uuid4().hex[:8]}"
        if args.resume or args.run_dir:
            run = (args.resume or args.run_dir).expanduser().resolve()
            if run.exists() != bool(args.resume):
                parser.error("--resume needs an existing run; --run-dir needs a new directory")
        run.parent.mkdir(parents=True, exist_ok=True)
        print(f"RUN_DIRECTORY={run}", flush=True)
        if args.tool == "cadence":
            run_cadence(run, args.timeout, args.stop_after, bool(args.resume))
        else:
            simulate(args.tool, version, run, args.timeout, args.coverage, args.wave)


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
