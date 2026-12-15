#!/usr/bin/env bash
# One architecture, one clock target: Yosys synthesis -> OpenROAD place/CTS/route -> summary line.
# Usage: flow/run_flow.sh <label> <top_module> <clk_period_ns> <rtl files...>
# Env:   ASIC_ENV (dir with bin/yosys, bin/openroad), PDK_ROOT (folder containing sky130A),
#        CORE_UTIL (default 40), PLACE_DENSITY (default 0.55), RUNS_DIR (default runs)
# Output: $RUNS_DIR/<label>_<period>ns/  and a line appended to results/summary.csv
set -euo pipefail
cd "$(dirname "$0")/.."
label=$1; top=$2; period=$3; shift 3
out="${RUNS_DIR:-runs}/${label}_${period}ns"
mkdir -p "$out" results
flow/common/synth.sh "$top" "$period" "$out" "$@" > "$out/synth_summary.txt" 2>&1 | true
flow/common/pnr.sh "$top" "$out/${top}_synth.v" "$period" "$out" "${CORE_UTIL:-40}" "${PLACE_DENSITY:-0.55}" > /dev/null
python3 flow/common/summarize.py "$label" "$period" "$out" | tee -a results/summary.csv
