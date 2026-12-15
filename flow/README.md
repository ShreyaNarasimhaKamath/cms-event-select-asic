# flow/

Open-source RTL-to-routed-layout flow for SKY130 (sky130_fd_sc_hd, typical corner), built from Yosys and OpenROAD.
It is a lean stand-in for OpenLane: the same tools, driven by small scripts, so every step is visible.

```
flow/run_flow.sh <label> <top> <clk_period_ns> <rtl files...>
# example
flow/run_flow.sh v1 event_select_v1 2.5 rtl/event_select_v1.v
```

Each run writes `runs/<label>_<period>ns/` (git-ignored) and appends one line to `results/summary.csv`.
Set `DETAILED_ROUTE=0` to stop after global routing (reports use global-route parasitics either way, and detailed routing of larger designs is slow in this OpenROAD build). The `routing` column records which was used.

| Step | File | Notes |
|------|------|-------|
| Synthesis | `common/synth.sh` | Yosys, ABC mapped to sky130_fd_sc_hd, `lpflow`/probe/delay cells excluded |
| Place and route | `common/pnr.sh`, `common/pnr.tcl` | floorplan 40% util, tap cells, power grid, global placement, CTS, timing repair (0.1 ns margin), global and optional detailed routing |
| Constraints | written by `pnr.sh` | one clock `clk`, 0.25 ns uncertainty, fixed 0.5 ns input and output delay, 0.03 pF output load |
| Summary | `common/summarize.py` | one CSV line per run |
| Environment | `common/env.sh` | needs `PDK_ROOT` (folder containing `sky130A`); `ASIC_ENV` optional |

## Tool setup (Linux or WSL)
Versions used: Yosys 0.38, OpenROAD (March 2022 build), SKY130A from open_pdks 1.0.471. All come from the `litex-hub` conda channel:
```
micromamba create -n asic -c litex-hub -c conda-forge openroad yosys magic netgen open_pdks.sky130a
export ASIC_ENV=$HOME/micromamba/envs/asic
export PDK_ROOT=$ASIC_ENV/share/pdk
```
That OpenROAD build is old: `repair_timing` options differ from current releases, reports print to the log (the scripts capture them), and there is no `report_cell_usage`.

## Sign-off (GDSII, DRC, LVS)
```
flow/common/signoff.sh <top> runs/<label>_<period>ns     # Magic: DEF -> GDSII, DRC, extraction
flow/common/lvs.sh     <top> runs/<label>_<period>ns     # Netgen: extracted layout vs powered netlist
python results/signoff_summary.py v1=runs/v1dr_2.5ns ... # collect results, copy GDSII to results/gds/
```
Needs a run with detailed routing (`DETAILED_ROUTE` not 0); that run also inserts filler cells. Both steps include a self-test (an injected layout violation and a shorted netlist) so a pass cannot come from a checker that is not looking.
Things found the hard way, all handled by the scripts:
- Signal routing must stay on met1 to met5. Routing on li1 next to standard cells caused local-interconnect spacing violations once filler cells were added.
- Filler cells are required for a DRC-clean layout (N-well continuity); the standard cells alone fail well and tap-coverage rules by design.
- Magic reads the power grid as unlabeled metal, so `power_labels.py` adds VPWR / VGND port labels; the power nets are named VPWR / VGND to match the netlist.
- OpenROAD's netlist has no power pins; `power_netlist.py` adds them for LVS.
- In Magic, `drc list count total` is the reliable error count; the descriptive `drc listall why` list goes blank after an in-memory edit.

## Not done yet
- Sign-off for v0 and the 4-lane design, antenna and density checks, and the foundry's own DRC deck. `drc_lines = 0` in the summary only means the router's own report is empty; the real check is Magic DRC above.
- Power is a vectorless estimate (default switching activity), so use it to compare architectures, not as an absolute number.
- Typical corner only, no multi-corner timing.
