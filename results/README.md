# results/

| File | What it is |
|------|------------|
| `summary.csv` | one line per (design, clock target) run of `flow/run_flow.sh` |
| `comparison.csv`, `area_vs_throughput.png` | architecture comparison, regenerate with `python results/compare.py` |
| `signoff.csv`, `gds/` | GDSII layouts and their DRC / LVS results, regenerate with `results/signoff_summary.py` |

## Architecture comparison (SKY130 hd, typical corner, real CMS events: 3.35 stream words per event)
Each design at the tightest tested clock that meets setup and hold.

| Design | Clock | Area (um^2) | Throughput (M events/s) | um^2 per (M events/s) | Energy per event |
|---|---|---|---|---|---|
| v0 single-stage streaming | 333 MHz | 1030 | 100 | 10.4 | 5.4 pJ |
| v1 pipelined streaming | 500 MHz | 1179 | 149 | 7.9 | 6.7 pJ |
| v2 event-parallel (whole event per clock) | 370 MHz | 1550 | 370 | 4.2 | 2.3 pJ |
| 4 lanes of v1 (4 independent links) | 435 MHz | 4922 | 519 | 9.5 | 6.3 pJ |

![area vs throughput](area_vs_throughput.png)

What it shows:
- v2 is the most area-efficient per event: 1.3x the area of v1 for 2.5x the throughput, because the 8 muon comparators work in parallel and there is no per-word serial bookkeeping.
- v1 beats v0: 8 extra flip-flops (+14% area) buy a 50% higher clock, so it is better per event.
- 4 lanes cost 4.2x the area of one v1 for 3.5x the throughput (a bigger die and clock tree lower the clock), so replication is less efficient than v1 alone and far less efficient than v2.
- v2 is only as fast as its input: it needs a 188-bit-wide beat per event (v1 needs 24 bits per word, about 80 bits per event on this data). The area figures do not include supplying that bandwidth.

## Sign-off checks (v1 and v2)
| Design | Layout | Magic DRC (full SKY130 rules) | LVS (Netgen, transistor level) |
|---|---|---|---|
| v1 at 2.5 ns | `gds/event_select_v1.gds` | 0 errors | circuits match uniquely: 113 devices, 142 nets |
| v2 at 3.0 ns | `gds/event_select_v2.gds` | 0 errors | circuits match uniquely: 171 devices, 340 nets |

Both checkers are proven able to fail: a deliberately injected 0.05 um metal sliver is reported by the DRC run, and a netlist with two nets shorted is rejected by LVS. LVS compares the layout (extracted down to transistors, including tap and filler cells and the power nets) with the routed gate-level netlist.

Not covered: v0 and the 4-lane design were not taken through GDSII, antenna / density rules and the foundry's own DRC deck were not run, and timing is not re-extracted from the final layout.

## Run table (final flow)
| Design | Clock target | Setup slack | Hold slack | Area | Power | Routing | Result |
|---|---|---|---|---|---|---|---|
| v0 | 3.0 ns | +0.16 | +0.14 | 1030 | 0.53 mW | detailed | met |
| v0 | 2.5 ns | -0.16 | +0.14 | 1129 | 0.65 mW | detailed | fails |
| v1 | 4.0 ns | +1.83 | +0.10 | 1114 | 0.50 mW | detailed | met |
| v1 | 2.5 ns | +0.33 | +0.10 | 1114 | 0.79 mW | detailed | met |
| v1 | 2.0 ns | +0.05 | +0.12 | 1179 | 1.00 mW | detailed | met |
| v2 | 4.0 ns | +1.26 | +0.11 | 1523 | 0.56 mW | detailed | met |
| v2 | 3.0 ns | +0.26 | +0.11 | 1523 | 0.74 mW | detailed | met |
| v2 | 2.7 ns | +0.01 | +0.11 | 1550 | 0.84 mW | detailed | met |
| lanes4 | 3.0 ns | +0.60 | +0.11 | 4820 | 2.51 mW | detailed | met |
| lanes4 | 2.5 ns | +0.10 | +0.11 | 4820 | 3.01 mW | global | met |
| lanes4 | 2.3 ns | +0.06 | +0.11 | 4922 | 3.29 mW | global | met |

Slack in ns, area in um^2 (before filler cells are added). Tap cells and clock buffers are included.

## Caveats
- Timing uses parasitic estimates from the routing, not an extraction of the final layout.
- Power is a vectorless estimate (default switching activity): use it to rank designs, not as an absolute figure.
- Typical corner only. Tool versions are old (OpenROAD March 2022, Yosys 0.38, Magic 8.3.465), so absolute numbers would change with a current flow.
