# Results writeup: a CMS dimuon event selector in SKY130

This is the end-to-end summary of the project: what was built, how it was checked, and what the four architectures cost in silicon. Every number here comes from files in this repository (`results/*.csv`, `runs/`); the commands to regenerate them are at the end.

## 1. What the block does
It reads muons from collision events as a stream and decides, event by event, whether to keep the event. An event is accepted when it has at least 2 muons that pass all of:

- pT at least 10 GeV
- |eta| at most 2.4
- and, among the passing muons, at least one positive and one negative charge (opposite-charge pair)

This is the first cut of a dimuon analysis (Z, J/psi, Upsilon candidates) and the kind of decision a trigger or DAQ filter makes. It is a replay of open data, not the real CMS trigger.

## 2. Data
CERN Open Data record 12341: CMS 2012 DoubleMuParked, NanoAOD reduced to muons (61.5 million events, 2.1 GiB). The file was streamed with `uproot` over HTTPS instead of downloaded. Only `nMuon`, `Muon_pt`, `Muon_eta` and `Muon_charge` are used.

What the first 500,000 events showed, and how it set the design:

| Finding | Design decision |
|---|---|
| 99.81% of events have 8 or fewer muons (maximum 39) | hardware looks at the first 8 muons of an event (0.19% of events are truncated) |
| pT reaches 157 TeV (detector glitches) | 12-bit pT in 0.25 GeV steps, saturating; saturation never changes a decision |
| eta reaches about -6.6 to +9.1 | 10-bit signed eta in 0.01 steps, saturating; the cut is at 2.4, so saturation is harmless |
| charge is balanced | 1 charge bit |

The 100,000-event stimulus used for all verification has 334,819 stream words (3.35 per event) and the hardware model accepts 34.79% of events. This acceptance rate is a property of the trigger-selected dataset and is not a physics rate.

## 3. Reference model
`model/golden.py` holds the selection rule on integer codes (the exact thing the hardware computes) and the stream encoding. A second, floating-point model applies the same cuts with no quantization and no 8-muon limit. On the 100,000 events the two disagree on 43 events (0.043%), which comes from quantization at the cut edges and the 8-muon limit. 11 pytest tests check the model, including quantization edges and encode/decode round trips.

Stream format, 24-bit words: a header (bit 23 set, number of muons in bits 3:0) followed by one word per muon (charge, 10-bit eta, 12-bit pT).

## 4. Architectures
| Design | Idea | Input per clock |
|---|---|---|
| v0 | single stage: compare and count in the same cycle | 1 word (24 bits) |
| v1 | 2 stages: comparators registered, then counters | 1 word (24 bits) |
| v2 | event-parallel: 8 muon comparators side by side, whole event in one beat, 2 stages | 1 event (188 bits) |
| 4 lanes | four independent copies of v1, one link each | 4 words (4 x 24 bits) |

All of them accept every input word every clock (no back-pressure) and produce the same decisions.

## 5. Verification
Every design reproduces the golden model bit for bit in Verilator simulation:

- 2,009 synthetic and directed-edge events, with 0% and 70% idle cycles between words
- 100,000 real CMS events, with 0% and 30% idle cycles
- 34,793 accepted events on the real data, equal to the model
- deliberately wrong cuts (eta code 241 instead of 240) are caught for v1, v2 and the 4-lane design, so a pass is meaningful

## 6. Implementation flow
Yosys 0.38 synthesis and OpenROAD (March 2022 build) place and route on sky130_fd_sc_hd, typical corner, 40% core utilisation, clock tree synthesis, timing repair with 0.1 ns margin. Constraints: one clock with 0.25 ns uncertainty, fixed 0.5 ns input and output delays, 0.03 pF output load. Each design is run at several clock targets and the tightest one that meets both setup and hold is taken as its operating point. Details in `flow/README.md`.

## 7. Results
![Area versus throughput](../results/area_vs_throughput.png)

| Design | Clock | Area (um^2) | Throughput (M events/s) | um^2 per (M events/s) | Energy per event |
|---|---|---|---|---|---|
| v0 single-stage | 333 MHz | 1030 | 100 | 10.4 | 5.4 pJ |
| v1 pipelined | 500 MHz | 1179 | 149 | 7.9 | 6.7 pJ |
| v2 event-parallel | 370 MHz | 1550 | 370 | 4.2 | 2.3 pJ |
| 4 lanes of v1 | 435 MHz | 4922 | 519 | 9.5 | 6.3 pJ |

Throughput is clock frequency divided by 3.35 stream words per event for v0, v1 and the lanes (times 4 for the lanes), and equal to the clock frequency for v2. Area is after routing, before filler cells. Energy per event is the vectorless power estimate divided by throughput.

What to take from it:

1. **Pipelining pays for itself.** v1 adds 8 flip-flops (14% more area than v0 after layout) and runs 50% faster, so area per event drops from 10.4 to 7.9.
2. **Doing a whole event per clock is the most efficient choice.** v2 is 1.3 times the area of v1 and 2.5 times the throughput, because the eight comparators work in parallel and no per-word counters are needed. It also uses the least energy per event.
3. **Replication is the worst way to scale.** Four lanes cost 4.2 times the area of one v1 for 3.5 times the throughput, because the larger die and clock tree lower the clock.
4. **v2 depends on its input.** It needs 188 bits per beat, against about 80 bits per event (3.35 words of 24 bits) in the stream format. The area numbers do not include whatever supplies those bits, so the comparison favours v2 more than a full system would.

## 8. Sign-off
Layouts of v1 (at 2.5 ns) and v2 (at 3.0 ns) were exported to GDSII (`results/gds/`) and checked:

| Design | Magic DRC (full SKY130 rule set) | Netgen LVS (transistor level) |
|---|---|---|
| v1 | 0 errors | circuits match uniquely: 113 devices, 142 nets |
| v2 | 0 errors | circuits match uniquely: 171 devices, 340 nets |

Both checkers were shown to be able to fail: an injected 0.05 um metal sliver gives a DRC error, and a netlist with two nets shorted fails LVS. Getting there needed three fixes that are documented in `flow/README.md`: filler cells for N-well continuity, signal routing kept to met1-met5 (routing on li1 beside cells broke spacing rules), and power nets named and labelled consistently so LVS can compare them.

## 9. Limitations
- Sign-off is Magic DRC and Netgen LVS only. Antenna, density and the foundry's own rule deck were not run.
- v0 and the 4-lane design were not taken to GDSII, and the 4-lane clock point (2.3 ns) used global routing only.
- Timing uses routing-parasitic estimates, not an extraction of the final layout. Typical process corner only.
- Power is a vectorless estimate (default switching activity). It ranks the designs but is not an absolute figure.
- The tool versions are old (OpenROAD from March 2022), so absolute numbers would move with a current flow.
- One dataset and one selection cut. The multiplicity statistics come from a trigger-selected sample.

## 10. Reproduce
```
pytest model
python model/make_stimulus.py --source root --file <url or path> --n 100000 --out data/run1
DUT=event_select_v1 tb/run_sim.sh data/run1
flow/run_flow.sh v1 event_select_v1 2.5 rtl/event_select_v1.v
flow/common/signoff.sh event_select_v1 runs/v1_2.5ns && flow/common/lvs.sh event_select_v1 runs/v1_2.5ns
python results/compare.py
```
Tool installation is described in `flow/README.md`.

## 11. Possible next steps
- Sign off v0 and the 4-lane design, and re-run the lanes with detailed routing.
- Estimate power from real switching activity (simulation dump) instead of defaults.
- Try a narrower v2 input (for example 4 muons per beat) to see how much of its advantage is the wide input.
- Re-run the flow with a current OpenROAD or OpenLane release and the foundry DRC deck.
