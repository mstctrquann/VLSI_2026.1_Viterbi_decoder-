#!/usr/bin/env bash
# Slide 02B / 03: kiem tra PATH va FLOW_PDK_ROOT cua may dang chay.
# Load site tool and license settings before running.
if [[ ! -v FLOW_PDK_ROOT || ! -d "$FLOW_PDK_ROOT" ]]; then
    echo 'Set FLOW_PDK_ROOT to an installed SKY130 9T library.' >&2
    return 1
fi
for tool in genus innovus xrun imc tclsh python3; do
    command -v "$tool" >/dev/null || { printf 'Missing executable: %s\n' "$tool" >&2; return 1; }
done
export FLOW_PDK_ROOT="$(cd -- "$FLOW_PDK_ROOT" && pwd -P)"
