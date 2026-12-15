# CMS Event-Selection Accelerator (SKY130)

A streaming hardware block that selects collision events from CMS Open Data
using muon pT, |eta|, charge and multiplicity cuts. Written in Verilog,
verified against a Python reference model, and taken from RTL to GDSII
with Yosys, OpenROAD, Magic, Netgen and the SKY130 PDK.

Results and conclusions: [`docs/results.md`](docs/results.md).

## Goals
- Compare several architectures (single-stage, pipelined, event-parallel, multi-lane)
  on throughput, area, timing and estimated power.
- Learn the open-source ASIC flow end to end.
- Learn how trigger/DAQ-style data selection maps onto hardware.

## Scope and limitations
- Offline replay of CMS Open Data, not the real CMS trigger.
- CMS primary datasets are already filtered by the real trigger, so muon
  multiplicities and acceptance rates are biased and are not physics rates.
- Output is a post-layout GDSII plus reports, not a fabricated chip.

## Status
- [x] Python reference model and data preprocessing (validated on 100k real CMS events)
- [x] RTL v1 + testbench (matches the golden model on 100k real events, with and without input gaps)
- [x] RTL-to-GDSII flow (Yosys + OpenROAD + Magic, SKY130): v1 and v2 give DRC-clean, LVS-clean GDSII (`results/gds/`)
- [x] Architecture comparison (v0, v1, v2, 4 lanes; see `results/`)
- [x] Results writeup: [`docs/results.md`](docs/results.md)

## Repo layout
| Folder     | Contents |
|------------|----------|
| `model/`   | Python reference model and data preprocessing |
| `data/`    | Input data and stimulus files (large files are git-ignored) |
| `rtl/`     | Verilog source for each architecture |
| `tb/`      | Self-checking Verilog testbenches (Verilator) |
| `flow/`    | Scripts: synthesis, place and route, GDSII, DRC, LVS |
| `docs/`    | Results writeup, data exploration plot |
| `results/` | Summary reports and plots (area, timing, power, throughput) |

## Data
CMS Open Data, NanoAOD muon branches (`nMuon`, `Muon_pt`, `Muon_eta`,
`Muon_charge`). See `data/README.md`.

## License
MIT, see `LICENSE`.
