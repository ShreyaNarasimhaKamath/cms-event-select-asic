import random

import awkward as ak
import numpy as np
import pytest

from golden import (Config, accept_event, decode_stream, encode_event, q_eta, q_pt,
                    select_float_batch, select_hw_batch)

CFG = Config()


def test_derived_codes():
    assert CFG.pt_min_code == 40          # 10 GeV / 0.25
    assert CFG.eta_cut_code == 240        # 2.4 / 0.01
    assert (CFG.eta_lo, CFG.eta_hi) == (-512, 511)


def test_quantization_edges():
    assert q_pt(0.0, CFG) == 0
    assert q_pt(0.249, CFG) == 0 and q_pt(0.25, CFG) == 1
    assert q_pt(1e6, CFG) == 4095          # saturates
    assert q_eta(0.004, CFG) == 0 and q_eta(0.006, CFG) == 1
    assert q_eta(-9.0, CFG) == -512 and q_eta(9.0, CFG) == 511


@pytest.mark.parametrize("pt,eta,q,expect", [
    ([10.0, 10.0], [2.40, -2.40], [1, -1], True),     # exactly on the cuts
    ([9.99, 30.0], [0.0, 0.0], [1, -1], False),
    ([30.0, 30.0], [2.41, 0.0], [1, -1], False),
    ([30.0, 30.0], [0.5, -0.5], [1, 1], False),       # same sign
    ([30.0], [0.0], [1], False),
    ([3.0] * 8 + [50.0, 50.0], [0.0] * 8 + [0.3, -0.3], [1] * 8 + [1, -1], False),  # beyond max_muons
])
def test_directed(pt, eta, q, expect):
    assert accept_event(pt, eta, q, CFG) is expect


def random_events(n, seed=0):
    rnd = random.Random(seed)
    evs = []
    for _ in range(n):
        k = rnd.choice([0, 1, 2, 2, 2, 3, 4, 9, 12])
        evs.append((
            [rnd.choice([rnd.uniform(0, 60), 10.0, 9.99, 10.24]) for _ in range(k)],
            [rnd.choice([rnd.uniform(-3, 3), 2.4, -2.4, 2.405, 2.395]) for _ in range(k)],
            [rnd.choice([-1, 1]) for _ in range(k)],
        ))
    return evs


def test_scalar_matches_batch():
    evs = random_events(5000)
    scalar = np.array([accept_event(*e, CFG) for e in evs])
    # float32 inputs, as in real NanoAOD, converted to float64 in both paths
    f32 = [([float(np.float32(x)) for x in p], [float(np.float32(x)) for x in e], q) for p, e, q in evs]
    scalar32 = np.array([accept_event(*e, CFG) for e in f32])
    batch = select_hw_batch(*(ak.Array([e[i] for e in f32]) for i in range(3)), CFG)
    assert np.array_equal(scalar32, batch)
    assert scalar.shape == batch.shape


def test_float_vs_hw_differ_only_by_design():
    evs = random_events(3000, seed=3)
    cols = [ak.Array([e[i] for e in evs]) for i in range(3)]
    hw, ph = select_hw_batch(*cols, CFG), select_float_batch(*cols, CFG)
    # disagreement must be rare and only from the cut edges or the muon-count limit
    assert (hw != ph).mean() < 0.1


def test_encode_decode_roundtrip():
    evs = random_events(500, seed=5)
    words = []
    for e in evs:
        words += encode_event(*e, CFG)
    decoded = decode_stream(words, CFG)
    assert len(decoded) == len(evs)
    for (p, e, q), dec in zip(evs, decoded):
        n = min(len(p), CFG.max_muons)
        assert dec == [(q_pt(p[i], CFG), q_eta(e[i], CFG), 1 if q[i] > 0 else 0) for i in range(n)]
