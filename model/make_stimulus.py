"""Write stimulus + expected-output files for the RTL testbench.

Outputs (in --out):
    stimulus.hex   one 24-bit word per line (6 hex digits), see golden.py
    expected.txt   one line per event: 1 = accept, 0 = reject
    config.json    quantization and cut parameters used

Sources:
    synthetic (default): NanoAOD-like random events plus directed edge cases
    root: first --n events of a CMS NanoAOD file (--file path-or-url)

Examples:
    python model/make_stimulus.py
    python model/make_stimulus.py --source root --file data/muons.root --n 100000 --out data/run1
"""
import argparse
import dataclasses
import json
from pathlib import Path

import awkward as ak
import numpy as np

from golden import Config, accept_event, encode_event, select_float_batch, select_hw_batch

# (pt list, eta list, charge list): directed edge cases, always placed first.
DIRECTED = [
    ([], [], []),                                                   # empty event
    ([10.0, 10.0], [2.40, -2.40], [1, -1]),                         # exactly on both cuts -> accept
    ([9.99, 30.0], [0.0, 0.0], [1, -1]),                            # one muon just below pT cut
    ([30.0, 30.0], [2.41, 0.0], [1, -1]),                           # one muon just outside eta
    ([30.0, 30.0], [0.5, -0.5], [1, 1]),                            # same-sign pair
    ([5000.0, 40.0], [0.1, 0.2], [-1, 1]),                          # pT saturates at 1023.75 GeV
    ([25.0], [0.0], [1]),                                           # single muon
    ([20.0, 20.0, 20.0], [0.0, 0.5, 1.0], [1, 1, 1]),               # three same-sign muons
    ([3.0] * 8 + [50.0, 50.0], [0.0] * 8 + [0.3, -0.3],
     [1] * 8 + [1, -1]),                                            # pair only beyond max_muons
]


def synthetic(n: int, seed: int):
    rng = np.random.default_rng(seed)
    probs = np.array([0.02, 0.08, 0.72, 0.09, 0.05, 0.02, 0.01, 0.005, 0.003, 0.001, 0.001])
    probs /= probs.sum()
    nm = rng.choice(len(probs), size=n, p=probs)
    tot = int(nm.sum())
    pt = ak.unflatten((3 + rng.exponential(12, tot)).astype(np.float32), nm)
    eta = ak.unflatten(rng.uniform(-2.6, 2.6, tot).astype(np.float32), nm)
    q = ak.unflatten(rng.choice([-1, 1], tot).astype(np.int32), nm)
    return pt, eta, q


def from_root(path: str, n: int):
    import uproot

    with uproot.open(path) as f:
        a = f["Events"].arrays(["Muon_pt", "Muon_eta", "Muon_charge"], entry_stop=n)
    return a["Muon_pt"], a["Muon_eta"], a["Muon_charge"]


def main() -> None:
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("--source", choices=["synthetic", "root"], default="synthetic")
    ap.add_argument("--file", help="ROOT file (path or URL) when --source root")
    ap.add_argument("--n", type=int, default=2000, help="number of events")
    ap.add_argument("--seed", type=int, default=1)
    ap.add_argument("--out", default="data/sample")
    args = ap.parse_args()
    cfg = Config()

    if args.source == "root":
        if not args.file:
            ap.error("--file is required with --source root")
        pt, eta, q = from_root(args.file, args.n)
        directed = []
    else:
        pt, eta, q = synthetic(args.n, args.seed)
        directed = DIRECTED
    events = directed + list(zip(ak.to_list(pt), ak.to_list(eta), ak.to_list(q)))

    words, expected = [], []
    for p, e, c in events:
        words += encode_event(p, e, c, cfg)
        expected.append(int(accept_event(p, e, c, cfg)))

    # cross-check: the scalar model must agree with the vectorized one
    jp, je, jq = (ak.Array([ev[i] for ev in events]) for i in range(3))
    batch = select_hw_batch(jp, je, jq, cfg)
    assert np.array_equal(batch, np.array(expected, dtype=bool)), "scalar/batch model mismatch"
    phys = select_float_batch(jp, je, jq, cfg)

    out = Path(args.out)
    out.mkdir(parents=True, exist_ok=True)
    (out / "stimulus.hex").write_text("".join(f"{w:06x}\n" for w in words))
    (out / "expected.txt").write_text("".join(f"{x}\n" for x in expected))
    meta = dataclasses.asdict(cfg) | {
        "pt_min_code": cfg.pt_min_code,
        "eta_cut_code": cfg.eta_cut_code,
        "n_events": len(events),
        "n_words": len(words),
    }
    (out / "config.json").write_text(json.dumps(meta, indent=2) + "\n")

    n_dis = int((phys != batch).sum())
    print(f"events {len(events)}  words {len(words)}  -> {out}/")
    print(f"accepted (hardware model): {sum(expected)} ({100 * sum(expected) / len(events):.2f}%)")
    print(f"accepted (float physics) : {int(phys.sum())}")
    print(f"hardware vs float disagree on {n_dis} events "
          f"(from quantization at the cuts and the max_muons={cfg.max_muons} limit)")


if __name__ == "__main__":
    main()
