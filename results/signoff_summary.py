"""Collect GDSII / DRC / LVS results of sign-off runs into results/signoff.csv and copy the GDSII files.
Usage: python results/signoff_summary.py <label>=<run_dir> [...]   e.g. v1=runs/v1dr_2.5ns v2=runs/v2dr_3ns
"""
import csv, os, re, shutil, sys
rows = []
os.makedirs("results/gds", exist_ok=True)
for arg in sys.argv[1:]:
    label, run = arg.split("=")
    top = {"v0": "event_select_v0", "v1": "event_select_v1", "v2": "event_select_v2", "lanes4": "event_select_lanes"}[label]
    rd = lambda f: open(f"{run}/{f}").read() if os.path.exists(f"{run}/{f}") else ""
    drc = re.search(r"DRC_ERRORS (\d+)", rd("magic_drc.rpt")); inj = re.search(r"DRC_ERRORS (\d+)", rd("magic_drc_selftest.rpt"))
    lvs = rd("netgen.log"); bad = rd("netgen_selftest.log")
    dev = re.findall(r"Circuit 1 contains (\d+) devices, Circuit 2 contains (\d+) devices", lvs)[-1]
    net = re.findall(r"Circuit 1 contains (\d+) nets,\s+Circuit 2 contains (\d+) nets", lvs)[-1]
    clk = re.search(r"create_clock -name clk -period ([\d.]+)", rd(f"{top}.sdc.in")).group(1)
    shutil.copy(f"{run}/{top}.gds", f"results/gds/{top}.gds")
    rows.append(dict(design=label, clock_ns=clk, gds=f"results/gds/{top}.gds", gds_kB=os.path.getsize(f"{run}/{top}.gds") // 1024,
        magic_drc_errors=drc.group(1), drc_selftest_errors=inj.group(1),
        lvs="match" if "Circuits match uniquely" in lvs else "MISMATCH", lvs_selftest="detected" if "match uniquely" not in bad else "NOT DETECTED",
        devices=dev[0], nets=net[0]))
with open("results/signoff.csv", "w", newline="") as fh:
    w = csv.DictWriter(fh, fieldnames=list(rows[0])); w.writeheader(); w.writerows(rows)
for r in rows: print(r)
