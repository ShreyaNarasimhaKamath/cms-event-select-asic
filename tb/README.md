# tb/

| File | Purpose |
|------|---------|
| `tb_event_select.v` | Self-checking Verilog testbench. Reads `stimulus.hex` and `expected.txt`, compares every event, optionally inserts random idle cycles between words (`+BUBBLE=<percent>`). Prints `TEST PASSED` / `TEST FAILED`. |
| `tb_wide.v` | Testbench for `event_select_v2`: one whole-event beat per clock (beats made by `model/make_wide.py`). |
| `tb_lanes.v` | Testbench for `event_select_lanes`: every lane fed the whole stimulus with its own random idle pattern, each lane checked. |
| `run_sim.sh` | Builds with Verilator and runs. Reads the cut parameters from `config.json`. Pick the design with `DUT=`. |

```
tb/run_sim.sh data/sample          # synthetic stimulus + directed edge cases
tb/run_sim.sh data/run1            # 100k real CMS events
tb/run_sim.sh data/run1 30 7       # same, 30% idle cycles, seed 7
DUT=event_select_v2 tb/run_sim.sh data/run1       # also event_select_v0, event_select_lanes
```

Needs Verilator 5 (Linux or WSL). The build goes to `sim_build/` (git-ignored); set `BUILD=/some/dir` to put it elsewhere.

## Verified so far
| Stimulus | Events | Idle gaps | Result |
|----------|--------|-----------|--------|
| `data/sample` (synthetic + directed) | 2,009 | 0% / 70% | pass |
| `data/run1` (CMS 2012 DoubleMuParked) | 100,000 | 0% / 30% | pass for v0, v1, v2 and lanes |

A deliberately wrong cut (`eta_cut_code` 241 against expected values made with 240) is caught by the testbench, so a pass is meaningful.
