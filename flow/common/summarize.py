"""Collect one CSV line from a flow run directory.
Columns: label,period_ns,synth_area_um2,cells,flops,final_area_um2,util_pct,setup_slack_ns,hold_slack_ns,power_mW,fmax_est_MHz,drc_lines,routing
setup_slack is the worst slack over all path groups; fmax_est = 1/(period - setup_slack).
"""
import os, re, sys
label, period, out = sys.argv[1], float(sys.argv[2]), sys.argv[3]
def rd(f):
    try: return open(f"{out}/{f}").read()
    except FileNotFoundError: return ""
st = rd("synth_stat.rpt"); lg = rd("openroad.log"); w = rd("wns.rpt"); pw = rd("power.rpt")
area = re.search(r"Chip area for module.*?:\s*([\d.]+)", st)
cells = re.search(r"Number of cells:\s*(\d+)", st)
flops = sum(int(n) for c, n in re.findall(r"^\s*(sky130_fd_sc_hd__\w*df\w*)\s+(\d+)", st, re.M))
fin = re.search(r"Design area (\d+) u\^2 (\d+)% utilization", lg)
slacks = re.findall(r"worst slack\s+(-?[\d.]+)", w)
setup, hold = (float(slacks[0]), float(slacks[1])) if len(slacks) >= 2 else (float("nan"),) * 2
tot = re.search(r"^Total\s+\S+\s+\S+\s+\S+\s+(\S+)", pw, re.M)
power = float(tot.group(1)) * 1e3 if tot else float("nan")
fmax = 1000.0 / (period - setup) if setup == setup and period - setup > 0 else float("nan")
drc = len([l for l in rd("drc.rpt").splitlines() if l.strip()])
print(",".join(map(str, [label, period, area.group(1) if area else "", cells.group(1) if cells else "", flops,
      fin.group(1) if fin else "", fin.group(2) if fin else "", setup, hold, f"{power:.4f}", f"{fmax:.0f}", drc, 'global' if os.environ.get('DETAILED_ROUTE') == '0' else 'detailed'])))
