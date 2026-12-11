#!/usr/bin/env bash
set -euo pipefail
root="$(cd -- "$(dirname -- "$0")" && pwd -P)"
usage() {
    printf 'Usage: %s {report|genus|genus-check|waves|layout|check} RUN_DIRECTORY [WAVE_STAGE]\n' "$0"
    printf '  report  Show post-route PPA and testbench results in the terminal.\n'
    printf '  genus   Open the mapped Genus database; genus-check loads it in batch.\n'
    printf '  waves   Open a stage VCD in SimVision (default: rtl).\n'
    printf '  layout  Open the routed Innovus checkpoint in a graphical session.\n'
    printf '  check   Open the same checkpoint in batch mode and print its die box.\n'
}
if [[ $# -eq 1 && "$1" == --help ]]; then usage; exit 0; fi
if [[ $# -lt 2 || $# -gt 3 || ( $# -eq 3 && "$1" != waves ) ]]; then usage >&2; exit 2; fi
mode="$1"
run="$(cd -- "$2" && pwd -P)"
# Slide 16B / 20C / 23: doc PPA hoac khoi phuc checkpoint routed de demo.
require_display() {
    if [[ ! -v DISPLAY || -z "$DISPLAY" ]]; then
        echo 'Run from a graphical Linux session with DISPLAY set.' >&2
        exit 1
    fi
}
make_scratch() {
    scratch="$(mktemp -d -t ver5_demo.XXXXXXXX)"
    trap 'rm -rf -- "$scratch"' EXIT
    cd -- "$scratch"
}

case "$mode" in
    report)
        python3 "$root/demo_report.py" "$run"
        ;;
    genus|genus-check)
        db="$run/genus/outputs/viterbi_top.db"
        [[ -s "$db" ]] || { printf 'Missing Genus database: %s\n' "$db" >&2; exit 1; }
        command -v genus >/dev/null || { echo 'Add Genus to PATH.' >&2; exit 1; }
        if [[ "$mode" == genus ]]; then require_display; fi
        make_scratch
        export VITERBI_DEMO_DB="$db"
        printf '%s\n' 'read_db $::env(VITERBI_DEMO_DB)' 'puts "DEMO_GENUS_DB_LOADED"' > open.tcl
        if [[ "$mode" == genus ]]; then
            printf '%s\n' 'gui_show' >> open.tcl
            genus -abort_on_error -disable_user_startup -files open.tcl -log "$scratch/genus"
        else
            timeout -k 5s 120s genus -batch -no_gui -abort_on_error -disable_user_startup -files open.tcl -log "$scratch/genus"
        fi
        ;;
    waves)
        stage="rtl"
        if [[ $# -eq 3 ]]; then stage="$3"; fi
        case "$stage" in rtl|syn_min|syn_max|route_min|route_max) ;; *) usage >&2; exit 2;; esac
        wave="$run/simulation/$stage/wave.vcd"
        [[ -s "$wave" ]] || { printf 'Missing VCD: %s\n' "$wave" >&2; exit 1; }
        require_display
        command -v simvision >/dev/null || { echo 'Add SimVision to PATH.' >&2; exit 1; }
        make_scratch
        simvision "$wave"
        ;;
    layout|check)
        db="$run/innovus/checkpoints/routed"
        if [[ ! -d "$db" ]]; then printf 'Missing routed checkpoint: %s\n' "$db" >&2; exit 1; fi
        if [[ "$mode" == layout ]]; then require_display; fi
        command -v innovus >/dev/null || { echo 'Add Innovus to PATH.' >&2; exit 1; }
        make_scratch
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
