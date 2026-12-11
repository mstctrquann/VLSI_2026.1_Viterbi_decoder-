#!/usr/bin/env bash
set -euo pipefail
root="$(cd -- "$(dirname -- "$0")" && pwd -P)"
usage() {
    printf 'Usage: %s {report|layout|check} RUN_DIRECTORY\n' "$0"
    printf '  report  Show post-route PPA and testbench results in the terminal.\n'
    printf '  layout  Open the routed Innovus checkpoint in a graphical session.\n'
    printf '  check   Open the same checkpoint in batch mode and print its die box.\n'
}
if [[ $# -eq 1 && "$1" == --help ]]; then usage; exit 0; fi
if [[ $# -ne 2 ]]; then usage >&2; exit 2; fi
mode="$1"
run="$(cd -- "$2" && pwd -P)"
# Slide 16B / 20C / 23: doc PPA hoac khoi phuc checkpoint routed de demo.
case "$mode" in
    report)
        python3 "$root/demo_report.py" "$run"
        ;;
    layout|check)
        db="$run/innovus/checkpoints/routed"
        if [[ ! -d "$db" ]]; then printf 'Missing routed checkpoint: %s\n' "$db" >&2; exit 1; fi
        if [[ "$mode" == layout && -z "${DISPLAY:-}" ]]; then
            printf 'Open this command in a graphical EDABK session with DISPLAY set.\n' >&2
            exit 1
        fi
        command -v innovus >/dev/null || { echo 'Add Innovus to PATH.' >&2; exit 1; }
        scratch="$(mktemp -d -t ver5_demo.XXXXXXXX)"
        trap 'rm -rf -- "$scratch"' EXIT
        cd -- "$scratch"
        args=(-stylus -abort_on_error -disable_user_startup -db "$db" -log "$scratch/innovus")
        if [[ "$mode" == check ]]; then
            timeout -k 5s 120s innovus "${args[@]}" -batch -no_gui \
                -execute 'puts "DEMO_DIE_BBOX [get_db current_design .bbox]"'
        else
            innovus "${args[@]}"
        fi
        ;;
    *)
        usage >&2
        exit 2
        ;;
esac
