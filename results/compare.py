"""Compare architectures from results/summary.csv.

Operating point per design = the tightest tested clock that meets both setup and hold.
Throughput (million events per second):
    v0, v1       : f / words_per_event          (1 stream word per clock)
    v2           : f                            (one whole event per clock)
    lanes4       : 4 * f / words_per_event      (4 independent links)
words_per_event comes from data/run1/config.json (real CMS data, about 3.35).
Outputs: results/comparison.csv and results/area_vs_throughput.png
Run from the repo root:  python results/compare.py
"""
import csv, json
import matplotlib
matplotlib.use("Agg")
import matplotlib.pyplot as plt

cfg = json.load(open("data/run1/config.json"))
wpe = cfg["n_words"] / cfg["n_events"]
EVENTS_PER_CYCLE = {"v0": 1 / wpe, "v1": 1 / wpe, "v2": 1.0, "lanes4": 4 / wpe}
NAMES = {"v0": "v0 single-stage", "v1": "v1 pipelined", "v2": "v2 event-parallel", "lanes4": "4 lanes of v1"}

rows = list(csv.DictReader(open("results/summary.csv")))
best = {}
for r in rows:
    if float(r["setup_slack_ns"]) >= 0 and float(r["hold_slack_ns"]) >= 0:
        p = float(r["period_ns"])
        if r["label"] not in best or p < float(best[r["label"]]["period_ns"]):
            best[r["label"]] = r

out = []
for lab in ["v0", "v1", "v2", "lanes4"]:
    r = best[lab]
    f = 1000.0 / float(r["period_ns"])                 # MHz
    thr = f * EVENTS_PER_CYCLE[lab]                    # M events/s
    area = float(r["final_area_um2"]); pw = float(r["power_mW"])
    out.append(dict(design=NAMES[lab], clock_ns=r["period_ns"], clock_MHz=round(f), area_um2=area,
                    throughput_Mev_s=round(thr, 1), area_per_Mev_s=round(area / thr, 2),
                    energy_pJ_per_event=round(pw / thr * 1000, 1), routing=r["routing"]))
with open("results/comparison.csv", "w", newline="") as fh:
    w = csv.DictWriter(fh, fieldnames=list(out[0])); w.writeheader(); w.writerows(out)
for o in out: print(o)

# ---- chart: one hue, identity by direct label, no dual axis
INK, MUTED, GRID, SERIES = "#191919", "#666666", "#e6e6e6", "#257de0"
fig, ax = plt.subplots(figsize=(6.4, 4.4), dpi=150)
ax.set_axisbelow(True)
ax.grid(True, color=GRID, linewidth=0.8)
for s in ("top", "right"): ax.spines[s].set_visible(False)
for s in ("left", "bottom"): ax.spines[s].set_color(MUTED)
ax.tick_params(colors=MUTED, labelsize=9)
xs = [o["throughput_Mev_s"] for o in out]; ys = [o["area_um2"] for o in out]
ax.scatter(xs, ys, s=70, color=SERIES, edgecolor="white", linewidth=1.5, zorder=3)
offs = {"v0 single-stage": (8, -14), "v1 pipelined": (8, 6), "v2 event-parallel": (8, 6), "4 lanes of v1": (-8, 8)}
for o in out:
    dx, dy = offs[o["design"]]
    ax.annotate(f'{o["design"]}\n{o["clock_MHz"]} MHz, {o["area_per_Mev_s"]} µm² per Mev/s',
                (o["throughput_Mev_s"], o["area_um2"]), xytext=(dx, dy), textcoords="offset points",
                ha="right" if dx < 0 else "left", fontsize=8.5, color=INK, va="bottom" if dy > 0 else "top")
ax.set_xlabel("Throughput on real CMS events (million events per second)", color=INK, fontsize=9.5)
ax.set_ylabel("Area after placement and routing (µm²)", color=INK, fontsize=9.5)
ax.set_xlim(0, 620); ax.set_ylim(0, 5600)
ax.set_title("Area versus throughput by architecture",
             color=INK, fontsize=10.5, loc="left", pad=12)
fig.text(0.01, 0.01, "SKY130 typical corner. Tightest tested clock that meets setup and hold; timing uses routing-parasitic estimates. 4 lanes: global routing only.",
         fontsize=7, color=MUTED)
fig.tight_layout(rect=(0, 0.03, 1, 1))
fig.savefig("results/area_vs_throughput.png")
print("saved results/area_vs_throughput.png")
