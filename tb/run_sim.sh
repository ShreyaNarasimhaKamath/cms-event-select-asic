#!/usr/bin/env bash
# Run an RTL testbench with Verilator.
# Usage: [DUT=<design>] tb/run_sim.sh [stimulus_dir] [bubble_percent] [seed]
#   DUT           event_select_v0 | event_select_v1 (default) | event_select_v2 | event_select_lanes
#   stimulus_dir  folder with stimulus.hex, expected.txt, config.json (default data/sample)
# Cut parameters are read from config.json so RTL and golden model agree.
set -euo pipefail
cd "$(dirname "$0")/.."
DUT=${DUT:-event_select_v1}
DIR=${1:-data/sample}
BUBBLE=${2:-0}
SEED=${3:-1}
BUILD=${BUILD:-sim_build/${DUT}_$(basename "$DIR")}   # override with BUILD=/tmp/x if the folder cannot delete files
mkdir -p "$BUILD"

G=$(python3 - "$DIR/config.json" <<'PY'
import json, sys
c = json.load(open(sys.argv[1]))
print(" ".join([
    f"-GPT_BITS={c['pt_bits']}", f"-GETA_BITS={c['eta_bits']}",
    f"-GPT_MIN_CODE={c['pt_min_code']}", f"-GETA_CUT_CODE={c['eta_cut_code']}",
    f"-GN_MIN={c['n_min']}", f"-GOPP_CHARGE={int(c['opposite_charge'])}"]))
PY
)
NW=$(wc -l < "$DIR/stimulus.hex")
NE=$(wc -l < "$DIR/expected.txt")
STIM="$DIR/stimulus.hex"
case "$DUT" in
  event_select_v2)
      TB=tb_wide; FILES="rtl/event_select_v2.v tb/tb_wide.v"; DEF=""
      python3 model/make_wide.py "$DIR/stimulus.hex" "$BUILD/stimulus_wide.hex" "$(python3 -c "import json;print(json.load(open('$DIR/config.json'))['max_muons'])")" > /dev/null
      STIM="$BUILD/stimulus_wide.hex"; NW=$NE ;;
  event_select_lanes)
      TB=tb_lanes; FILES="rtl/event_select_v1.v rtl/event_select_lanes.v tb/tb_lanes.v"; DEF="" ;;
  *)  TB=tb_event_select; FILES="rtl/$DUT.v tb/tb_event_select.v"; DEF="-DDUT_MODULE=$DUT" ;;
esac

VERILATOR=${VERILATOR:-$(command -v verilator || command -v verilator-cli)}
"$VERILATOR" --binary --timing -Wall -Wno-fatal -Wno-DECLFILENAME -Wno-UNUSEDSIGNAL \
    --top-module $TB $G $DEF -Mdir "$BUILD" $FILES >"$BUILD/verilator.log" 2>&1 \
    || { cat "$BUILD/verilator.log"; exit 1; }
"$BUILD/V$TB" +STIM="$STIM" +EXP="$DIR/expected.txt" \
    +NWORDS="$NW" +NEVENTS="$NE" +BUBBLE="$BUBBLE" +SEED="$SEED"
