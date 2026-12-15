"""Write a Magic Tcl snippet that labels the power nets of a routed DEF as ports.

Magic reads the power grid from the DEF as unlabeled metal, so the extracted layout has no VPWR / VGND
ports and cannot be compared with the netlist.  This picks one met4 via of each special net and
emits `label` + `port make` commands at that spot.  Usage: power_labels.py <in.def> <out.tcl>
"""
import re, sys
text = open(sys.argv[1]).read()
sec = re.search(r"\nSPECIALNETS\s+\d+\s*;(.*?)\nEND SPECIALNETS", text, re.S).group(1)
out = []
for block in re.split(r"\n\s*-\s+", "\n" + sec)[1:]:
    net = block.split()[0]
    m = re.search(r"met4\s+\d+\s*\+\s*SHAPE\s+STRIPE\s*\(\s*(\d+)\s+(\d+)\s*\)", block)
    if not m:
        sys.exit(f"no met4 via found for special net {net}")
    x, y = int(m.group(1)) / 1000.0, int(m.group(2)) / 1000.0
    out.append(f"box {x}um {y}um {x}um {y}um\nlabel {net} FreeSans 0.1um 0 0 0 center met4\nselect area label\nport make\n")
open(sys.argv[2], "w").write("".join(out))
print("labelled:", ", ".join(re.findall(r"label (\w+)", "".join(out))))
