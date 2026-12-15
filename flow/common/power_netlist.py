"""Add power pins to an OpenROAD gate-level Verilog netlist so it can be compared with the layout.

Every sky130_fd_sc_hd instance gets .VPWR(VPWR) .VPB(VPWR) .VGND(VGND) .VNB(VGND) and the top module gets
VPWR / VGND ports.  Usage: power_netlist.py <in.v> <out.v> <top>
"""
import re, sys
src, dst, top = sys.argv[1:4]
text = open(src).read()
PINS = ".VGND(VGND), .VNB(VGND), .VPB(VPWR), .VPWR(VPWR)"
TAP_PINS = ".VGND(VGND), .VPWR(VPWR)"   # the tap cell has no well pins in its SPICE model

def inst(m):
    head, body = m.group(1), m.group(2)
    if "VPWR" in body:
        return m.group(0)
    body = body.rstrip()
    sep = ",\n    " if body.strip() else ""
    pins = TAP_PINS if "tapvpwrvgnd" in head else PINS
    return f"{head}{body}{sep}{pins});"

# instance: "  sky130_fd_sc_hd__xxx NAME ( ... );"   (names may be escaped identifiers)
text, n = re.subn(r"(^\s*sky130_fd_sc_hd__\w+\s+\S+\s*\()(.*?)\);", inst, text, flags=re.S | re.M)
# top-level ports
text = re.sub(rf"(module\s+{re.escape(top)}\s*\()", r"\1VPWR, VGND,\n    ", text, count=1)
text = re.sub(r"(module\s+%s\s*\(.*?\);)" % re.escape(top), r"\1\n inout VPWR;\n inout VGND;", text, count=1, flags=re.S)
open(dst, "w").write(text)
print(f"powered {n} instances -> {dst}")
