"""Golden (reference) model for the muon event selector.

Everything the RTL must reproduce lives here:
  * fixed-point quantization of pT / eta / charge,
  * the selection rule, evaluated on the quantized (integer) values,
  * the stream encoding the hardware receives (header word + one word per muon).

NOTE: this file is called golden.py (not select.py) because `select` is a
standard-library module name.

Stream word layout (24 bits, hex-printed as 6 digits):
    header word: bit23 = 1, bits[3:0] = number of muon words that follow
    muon word  : bit23 = 0, bit22 = charge (1 = positive),
                 bits[21:12] = eta code (two's complement), bits[11:0] = pT code

Selection rule (provisional, edit Config to change):
    a muon "passes" if pT code >= pt_min_code and |eta code| <= eta_cut_code;
    an event is accepted if >= n_min muons pass and, when opposite_charge is set,
    at least one passing muon is positive and one is negative.
The hardware only sees the first `max_muons` muons of an event.
"""
from __future__ import annotations

import math
from dataclasses import dataclass

import awkward as ak
import numpy as np

HEADER_FLAG = 1 << 23


@dataclass(frozen=True)
class Config:
    pt_step: float = 0.25      # GeV per LSB
    pt_bits: int = 12          # unsigned, saturates at 1023.75 GeV
    eta_step: float = 0.01     # per LSB
    eta_bits: int = 10         # signed two's complement
    max_muons: int = 8         # muons the hardware looks at per event
    pt_min: float = 10.0       # GeV
    eta_max: float = 2.4
    n_min: int = 2
    opposite_charge: bool = True

    def __post_init__(self):
        if self.pt_bits + self.eta_bits + 1 > 23:
            raise ValueError("muon word does not fit in 23 bits")
        if not 1 <= self.max_muons <= 15:
            raise ValueError("max_muons must be 1..15 (4-bit header count)")

    @property
    def pt_max_code(self) -> int:
        return (1 << self.pt_bits) - 1

    @property
    def eta_lo(self) -> int:
        return -(1 << (self.eta_bits - 1))

    @property
    def eta_hi(self) -> int:
        return (1 << (self.eta_bits - 1)) - 1

    @property
    def pt_min_code(self) -> int:
        return math.ceil(self.pt_min / self.pt_step - 1e-9)

    @property
    def eta_cut_code(self) -> int:
        return math.floor(self.eta_max / self.eta_step + 1e-9)


# ---------------------------------------------------------------- scalar model
def q_pt(pt: float, cfg: Config) -> int:
    return int(min(max(math.floor(float(pt) / cfg.pt_step), 0), cfg.pt_max_code))


def q_eta(eta: float, cfg: Config) -> int:
    return int(min(max(round(float(eta) / cfg.eta_step), cfg.eta_lo), cfg.eta_hi))


def q_charge(q: int) -> int:
    return 1 if q > 0 else 0


def accept_codes(pt_codes, eta_codes, charge_bits, cfg: Config) -> bool:
    """Selection on integer codes, exactly what the RTL must compute."""
    n_pass = n_pos = 0
    for p, e, c in list(zip(pt_codes, eta_codes, charge_bits))[: cfg.max_muons]:
        if p >= cfg.pt_min_code and abs(e) <= cfg.eta_cut_code:
            n_pass += 1
            n_pos += c
    ok = n_pass >= cfg.n_min
    if cfg.opposite_charge:
        ok = ok and n_pos >= 1 and (n_pass - n_pos) >= 1
    return ok


def accept_event(pt, eta, q, cfg: Config) -> bool:
    """Hardware-accurate decision for one event given float inputs."""
    return accept_codes(
        [q_pt(x, cfg) for x in pt],
        [q_eta(x, cfg) for x in eta],
        [q_charge(x) for x in q],
        cfg,
    )


# ------------------------------------------------------------- stream encoding
def encode_event(pt, eta, q, cfg: Config) -> list[int]:
    n = min(len(pt), cfg.max_muons)
    words = [HEADER_FLAG | n]
    mask = (1 << cfg.eta_bits) - 1
    for i in range(n):
        w = (q_charge(q[i]) << 22) | ((q_eta(eta[i], cfg) & mask) << 12) | q_pt(pt[i], cfg)
        words.append(w)
    return words


def decode_stream(words, cfg: Config):
    """Inverse of encode_event over a whole stream.

    Returns a list of events; each event is a list of (pt_code, eta_code, charge_bit).
    """
    events, i = [], 0
    while i < len(words):
        w = words[i]
        if not w & HEADER_FLAG:
            raise ValueError(f"word {i}: expected header, got muon word {w:#08x}")
        n = w & 0xF
        ev = []
        for j in range(1, n + 1):
            m = words[i + j]
            if m & HEADER_FLAG:
                raise ValueError(f"word {i + j}: header inside event")
            eta = (m >> 12) & ((1 << cfg.eta_bits) - 1)
            if eta >> (cfg.eta_bits - 1):
                eta -= 1 << cfg.eta_bits
            ev.append((m & cfg.pt_max_code, eta, (m >> 22) & 1))
        events.append(ev)
        i += n + 1
    return events


# ---------------------------------------------------------------- batch models
def _combine(ok, pos, cfg: Config) -> np.ndarray:
    n_pass = ak.sum(ok, axis=1)
    n_pos = ak.sum(ok & pos, axis=1)
    acc = n_pass >= cfg.n_min
    if cfg.opposite_charge:
        acc = acc & (n_pos >= 1) & ((n_pass - n_pos) >= 1)
    return ak.to_numpy(acc)


def select_hw_batch(pt, eta, q, cfg: Config) -> np.ndarray:
    """Vectorized hardware-accurate decision (quantized, truncated to max_muons)."""
    pt = ak.values_astype(ak.Array(pt), np.float64)
    eta = ak.values_astype(ak.Array(eta), np.float64)
    q = ak.Array(q)
    ptc = np.minimum(np.maximum(np.floor(pt / cfg.pt_step), 0), cfg.pt_max_code)
    etc = np.minimum(np.maximum(np.rint(eta / cfg.eta_step), cfg.eta_lo), cfg.eta_hi)
    m = cfg.max_muons
    ptc, etc, q = ptc[:, :m], etc[:, :m], q[:, :m]
    ok = (ptc >= cfg.pt_min_code) & (abs(etc) <= cfg.eta_cut_code)
    return _combine(ok, q > 0, cfg)


def select_float_batch(pt, eta, q, cfg: Config) -> np.ndarray:
    """Physics-level decision: no quantization, all muons considered."""
    pt = ak.values_astype(ak.Array(pt), np.float64)
    eta = ak.values_astype(ak.Array(eta), np.float64)
    q = ak.Array(q)
    ok = (pt >= cfg.pt_min) & (abs(eta) <= cfg.eta_max)
    return _combine(ok, q > 0, cfg)
