#!/usr/bin/env bash
# Yosys synthesis to sky130_fd_sc_hd.
# Usage: flow/common/synth.sh <top> <clk_period_ns> <out_dir> <rtl files...>
# Optional: YOSYS_PARAMS="-set NAME VALUE ..." is not needed; set parameters in the RTL defaults.
set -euo pipefail
here="$(cd "$(dirname "$0")" && pwd)"
source "$here/env.sh"
top=$1; period_ns=$2; out=$3; shift 3
mkdir -p "$out"
period_ps=$(python3 -c "print(int(float('$period_ns')*1000))")
{
  for f in "$@"; do echo "read_verilog -sv $f"; done
  echo "hierarchy -check -top $top"
  echo "synth -top $top -flatten"
  echo "opt -purge"
  echo "dfflibmap -liberty $LIB_TT -dont_use sky130_fd_sc_hd__lpflow_*"
  echo "opt"
  echo "abc -liberty $LIB_TT -dont_use sky130_fd_sc_hd__lpflow_* -dont_use sky130_fd_sc_hd__probe_* -dont_use sky130_fd_sc_hd__probec_* -dont_use sky130_fd_sc_hd__clkdlybuf* -dont_use sky130_fd_sc_hd__lpflow* -D $period_ps"
  echo "hilomap -singleton -hicell sky130_fd_sc_hd__conb_1 HI -locell sky130_fd_sc_hd__conb_1 LO"
  echo "opt_clean -purge"
  echo "splitnets"
  echo "tee -o $out/synth_stat.rpt stat -liberty $LIB_TT"
  echo "write_verilog -noattr -noexpr -nohex -nodec $out/${top}_synth.v"
} > "$out/synth.ys"
yosys -q -l "$out/yosys.log" -s "$out/synth.ys"
grep -E "Chip area|Number of cells" "$out/synth_stat.rpt" || true
