#!/usr/bin/env bash
# GDSII export and DRC for a run directory produced by flow/run_flow.sh (with detailed routing).
# Usage: flow/common/signoff.sh <top> <run_dir>
set -euo pipefail
here="$(cd "$(dirname "$0")" && pwd)"
source "$here/env.sh"
top=$1; run=$(cd "$2" && pwd)
export TOP=$top DEF="$run/$top.def" OUT_DIR="$run" PDKPATH="$PDK_ROOT/sky130A" PDK=sky130A
rc="$PDK_ROOT/sky130A/libs.tech/magic/sky130A.magicrc"
cd "$run"   # Magic writes its .ext extraction files into the current folder
python3 "$here/power_labels.py" "$DEF" "$run/power_labels.tcl" > /dev/null
magic -dnull -noconsole -rcfile "$rc" "$here/magic_gds.tcl" > "$run/magic_gds.log" 2>&1 < /dev/null
grep -q GDS_WRITTEN "$run/magic_gds.log" || { echo "GDS export failed, see $run/magic_gds.log"; exit 1; }
magic -dnull -noconsole -rcfile "$rc" "$here/magic_drc.tcl" > "$run/magic_drc.log" 2>&1 < /dev/null
real=$(grep -E "^DRC_ERRORS" "$run/magic_drc.log" | awk '{print $2}')
# self-test: the same checker must find the violation we inject
INJECT=1 magic -dnull -noconsole -rcfile "$rc" "$here/magic_drc.tcl" > "$run/magic_drc_selftest.log" 2>&1 < /dev/null
inj=$(grep -E "^DRC_ERRORS" "$run/magic_drc_selftest.log" | awk '{print $2}')
if [ "${inj:-0}" -gt "${real:-0}" ]; then st=OK; else st=FAILED; fi
echo "DRC_ERRORS $real  (self-test with injected violation: $inj errors, $st)"
