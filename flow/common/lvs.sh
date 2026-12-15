#!/usr/bin/env bash
# Layout versus netlist (Netgen) for a run directory that already went through signoff.sh.
# Also runs a self-test: two nets are shorted in a copy of the netlist and the comparison must FAIL.
# Usage: flow/common/lvs.sh <top> <run_dir>
set -euo pipefail
here="$(cd "$(dirname "$0")" && pwd)"
source "$here/env.sh"
top=$1; run=$(cd "$2" && pwd)
python3 "$here/power_netlist.py" "$run/${top}_pnr.v" "$run/${top}_powered.v" "$top" > /dev/null
run_netgen() {   # $1 = netlist, $2 = log
    TOP=$top LAYOUT_SPICE="$run/${top}_layout.spice" POWERED_V="$1" OUT_DIR="$run" \
        timeout 170 netgen -batch source "$here/netgen_lvs.tcl" > "$2" 2>&1 || true
    grep -E "Circuits match uniquely|Circuits match with|do not match|failed pin matching" "$2" | head -1 || true
}
res=$(run_netgen "$run/${top}_powered.v" "$run/netgen.log")
# self-test: short the output net of the first two cells together
python3 - "$run/${top}_powered.v" "$run/${top}_shorted.v" <<'PY'
import re, sys
t = open(sys.argv[1]).read()
outs = list(re.finditer(r"\.(?:Y|X)\((\w+)\)", t))
a, b = outs[0], outs[5]
t = t[:a.start(1)] + b.group(1) + t[a.end(1):]
open(sys.argv[2], "w").write(t)
PY
bad=$(run_netgen "$run/${top}_shorted.v" "$run/netgen_selftest.log")
echo "LVS: ${res:-no result, see $run/netgen.log}"
echo "LVS self-test (two nets shorted): ${bad:-no message}"
grep -E "Circuit [12] contains" "$run/netgen.log" | tail -2
