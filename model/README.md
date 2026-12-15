# model/

Python reference model and data preprocessing.

| File | Purpose |
|------|---------|
| `explore.py` | Inspect a CMS NanoAOD file (nMuon distribution, pT and eta ranges, bit widths needed). |
| `golden.py` | Golden model: fixed-point quantization, the selection rule on integer codes, and the stream encoding the RTL receives. Edit `Config` to change cuts or widths. |
| `make_stimulus.py` | Writes `stimulus.hex`, `expected.txt` and `config.json` (synthetic events plus directed edge cases, or real data with `--source root`). |
| `test_golden.py` | pytest checks: quantization edges, directed cases, scalar vs vectorized model, encode/decode round trip. |

Run from the repo root:

```
pytest model
python model/make_stimulus.py                       # regenerates data/sample/
python model/make_stimulus.py --source root --file data/muons.root --n 100000 --out data/run1
```

The file is `golden.py`, not `select.py`, because `select` is a standard-library module name.

## Stream format (what the RTL receives)
24-bit words, one per line in `stimulus.hex`:
- header: bit 23 = 1, bits [3:0] = number of muon words that follow (at most `max_muons`)
- muon: bit 22 = charge (1 = positive), bits [21:12] = eta (two's complement, 0.01 per LSB), bits [11:0] = pT (0.25 GeV per LSB, saturating)

`expected.txt` has one line per event (1 = accept, 0 = reject).
