"""Convert a stream stimulus (stimulus.hex) into whole-event beats for event_select_v2.

Usage: python model/make_wide.py <stimulus.hex> <out.hex> [max_muons]
Beat layout (4 + 23*max_muons bits, written as one hex number per line):
    [3:0] muon count, slot i at [4+23*i +: 23] = lower 23 bits of the stream muon word
"""
import sys

src, dst = sys.argv[1], sys.argv[2]
mm = int(sys.argv[3]) if len(sys.argv) > 3 else 8
width = 4 + 23 * mm
digits = (width + 3) // 4
words = [int(l, 16) for l in open(src).read().split()]
beats, i = [], 0
while i < len(words):
    w = words[i]
    assert w >> 23 & 1, f"word {i}: expected header"
    n = w & 0xF
    assert n <= mm, f"event with {n} muons > max_muons {mm}"
    beat = n
    for j in range(n):
        beat |= (words[i + 1 + j] & 0x7FFFFF) << (4 + 23 * j)
    beats.append(beat)
    i += n + 1
open(dst, "w").write("".join(f"{b:0{digits}x}\n" for b in beats))
print(f"{len(beats)} event beats of {width} bits -> {dst}")
