"""Figure 7 of the main text: yearly CSDID estimates dated by first operation (panel a) and by public
announcement (panel b). Recovered from the 7 October 2026 session (originally a scratch script).

Usage:
  python make_timing_figure.py <opening_events.csv> <announcement_events.csv> <output_dir>
Inputs used for the paper:
  results_10state_v3_clean_20261004/run_20261004_090433_uFkjGF/P25_BASE/events.csv          (Table 1 sample, opening dates)
  results_10state_v3_grid_announce_20260926/run_20260925_151103_xY3P6X/csdid_L40SQ_ANNKNOWN/events.csv  (announcement dates)
Each events.csv has columns event_time, b, se (csdid event-time aggregates, log points).
Writes fig_discussion_timing.pdf and .png into <output_dir>.
"""
import csv, sys
import matplotlib
matplotlib.use("Agg")
import matplotlib.pyplot as plt
open_csv, ann_csv, figdir = sys.argv[1:4]
def load(path):
    pts = {}
    for r in csv.DictReader(open(path)):
        if r["event_time"] in ("", "."): continue
        e = int(float(r["event_time"]))
        if -6 <= e <= 10: pts[e] = (100*float(r["b"]), 100*float(r["se"]))
    pts[-1] = (0.0, 0.0)
    return pts
OPEN, ANN = load(open_csv), load(ann_csv)
plt.rcParams.update({"font.family": "Helvetica", "font.size": 8, "axes.labelsize": 8, "xtick.labelsize": 7.5, "ytick.labelsize": 7.5})
fig, axes = plt.subplots(1, 2, figsize=(7.2, 3.3), sharey=True)
col = "#1f4e9c"
def panel(ax, pts, letter, xlabel, event_label, typical_x, typical_label):
    xs = sorted(pts); xe = [x for x in xs if x != -1]
    ax.axhline(0, color="black", lw=0.6)
    ax.axvline(-0.5, color="grey", ls="--", lw=0.7)
    ax.axvline(typical_x, color="grey", ls=":", lw=0.8)
    ax.plot(xs, [pts[x][0] for x in xs], color=col, lw=0.9, zorder=2)
    ax.errorbar(xe, [pts[x][0] for x in xe], yerr=[1.96*pts[x][1] for x in xe], fmt="o", color=col, ms=3.2, capsize=1.8, lw=0.9, elinewidth=0.8, zorder=3)
    ax.plot([-1], [0], marker="o", mfc="white", mec="black", ms=3.6, lw=0, zorder=4)
    ax.text(-0.35, 8.6, event_label, ha="left", va="top", fontsize=7.5, color="dimgrey")
    ax.text(typical_x + (0.15 if typical_x > 0 else -0.15), -28.5, typical_label, ha="left" if typical_x > 0 else "right", va="bottom", fontsize=7, color="dimgrey")
    ax.set_xlim(-6.7, 10.7); ax.set_xticks(range(-6, 11))
    ax.set_xlabel(xlabel)
    ax.text(-0.04, 1.04, letter, transform=ax.transAxes, fontsize=10, fontweight="bold", va="bottom", ha="right")
    for s in ("top", "right"): ax.spines[s].set_visible(False)
panel(axes[0], OPEN, "a", "Years relative to first operation (reference year −1)", "First operation", -2, "Typical announcement\n(median lag 2 years)")
panel(axes[1], ANN, "b", "Years relative to public announcement (reference year −1)", "Announcement", 2, "Typical first operation\n(median lag 2 years)")
axes[0].set_ylim(-30, 10); axes[0].set_yticks(range(-30, 11, 10))
axes[0].set_ylabel("Price difference relative to comparison cells (%)")
fig.tight_layout(w_pad=1.5)
fig.savefig(f"{figdir}/fig_discussion_timing.pdf")
fig.savefig(f"{figdir}/fig_discussion_timing.png", dpi=300)
print("saved")
print("announcement-dated:", "  ".join(f"{e}:{ANN[e][0]:+.1f}" for e in sorted(ANN)))
