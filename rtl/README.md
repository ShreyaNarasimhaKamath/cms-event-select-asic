# rtl/

Verilog source, one file per architecture.

| File | Architecture | Status |
|------|--------------|--------|
| `event_select_v0.v` | Single-stage streaming selector, 1 word/cycle | verified; 14 flip-flops, smallest; meets 333 MHz, fails 400 MHz after layout |
| `event_select_v1.v` | Pipelined streaming selector, 1 word/cycle, 2 stages | verified; 22 flip-flops; meets 500 MHz after layout |
| `event_select_v2.v` | Event-parallel: whole event (up to 8 muons) per clock, 188-bit input beat, 2 stages | verified; 1 event per clock; meets 370 MHz after layout |
| `event_select_lanes.v` | N independent v1 lanes, one 24-bit link each (N=4) | verified; about 4 times the area; meets 435 MHz (global routing only) |

## event_select_v1
- Input: one 24-bit stream word per clock with `in_valid` (format in `model/README.md`). Always ready, no back-pressure.
- Stage 1 evaluates the per-muon comparators (`pT >= PT_MIN_CODE`, `|eta| <= ETA_CUT_CODE`) and registers the result.
- Stage 2 keeps per-event counters (`n_pass`, `n_pos`, words remaining) and registers `out_valid` / `out_accept` when the last muon of an event arrives (or on the header of an empty event).
- Latency: 2 clocks after the last word of an event. Throughput: 1 word per clock, which averages about 3.3 words per event on the real data.
- Parameters (`PT_MIN_CODE`, `ETA_CUT_CODE`, `N_MIN`, `OPP_CHARGE`, widths) must match the `config.json` that comes with the stimulus; `tb/run_sim.sh` passes them in automatically.
- The header count is trusted: the golden model already truncates events to `max_muons`, so the RTL needs no `max_muons` limit.
