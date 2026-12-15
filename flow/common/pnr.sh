#!/usr/bin/env bash
# Usage: flow/common/pnr.sh <top> <netlist.v> <clk_period_ns> <out_dir> [core_util_percent] [place_density]
set -euo pipefail
here="$(cd "$(dirname "$0")" && pwd)"
source "$here/env.sh"
export DESIGN_TOP=$1 NETLIST=$2 CLK_PERIOD_NS=$3 OUT_DIR=$4
export CORE_UTIL=${5:-40} PLACE_DENSITY=${6:-0.55}
mkdir -p "$OUT_DIR"
export SDC="$OUT_DIR/$DESIGN_TOP.sdc.in"
python3 - "$CLK_PERIOD_NS" > "$SDC" <<'PY'
import sys
p = float(sys.argv[1])
print(f"""create_clock -name clk -period {p} [get_ports clk]
set_clock_uncertainty 0.25 [get_clocks clk]
set clk_port [get_ports clk]
set in_ports [lsearch -inline -all -not -exact [all_inputs] $clk_port]
set_input_delay  0.5 -clock clk $in_ports
set_output_delay 0.5 -clock clk [all_outputs]
set_load 0.03 [all_outputs]""")
PY
openroad -no_splash -exit "$here/pnr.tcl" > "$OUT_DIR/openroad.log" 2>&1 || { tail -20 "$OUT_DIR/openroad.log"; exit 1; }
# split the "##REPORT <file>" ... "##END" blocks of the log into separate report files
awk -v dir="$OUT_DIR" '/^##REPORT /{f=dir"/"$2; if(!(f in seen)){printf "" > f; seen[f]=1}; on=1; next} /^##END/{on=0; close(f); next} on{print >> f}' "$OUT_DIR/openroad.log"
tail -n "${PNR_TAIL:-3}" "$OUT_DIR/openroad.log"
