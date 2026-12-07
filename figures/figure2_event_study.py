"""Figure 2. Annual event-time estimates around the first opening of a large hyperscale data center, twenty states.

Eight panels, one series each:
  top row     first opening within 1 km          bottom row   first opening within 5 km
  a / e   grid cells, Callaway-Sant'Anna estimator, all comparison cells              (task PANEL_PAIR_HYP)
  b / f   grid cells, comparison cells limited to cells near future hyperscale sites  (task PANEL_PAIR_HYP_FS)
  c / g   individual sales, two-way fixed-effects event study                          (task TXN_TWFE_HYP)
  d / h   individual sales, stacked event study with never-treated comparison cells    (task STACKED_TXN_HYP)
Both rows have the same number of units per centimetre on the vertical axis. Each panel states the average over years
1-5 and its p-value, read from aggregates.csv of the task. Every number is read from the files of the runs; nothing is
typed in. Confidence intervals are the 95% intervals written by the estimation. An interval that runs beyond the axis
is drawn to the edge with an arrowhead. The figure is drawn at its printed size (180 mm wide).

The script also draws the annual estimates for all large sites pooled (task PANEL_PAIR) as a single panel
(FigureS_event_study_all_large_20states), which the manuscript does not use.

Inputs (environment variables):
  DC_RUN_1KM, DC_RUN_5KM   results folders of the runs with treatment radius 1 km and 5 km (one folder per task with
                           events.csv, aggregates.csv, pretests.csv and status.csv)
  DC_FIGURE_DIR            where the figure is written (default: the folder of this script)
Writes Figure2_event_study_20states.png / .pdf and Figure2_event_study_20states_numbers.json."""
import json, math, os
from pathlib import Path
import numpy as np, pandas as pd
import matplotlib
matplotlib.use('Agg')
import matplotlib.pyplot as plt

HERE = Path(os.environ.get('DC_FIGURE_DIR', Path(__file__).resolve().parent))
RUN = Path(os.environ['DC_RUN_1KM'])
RUN5 = Path(os.environ['DC_RUN_5KM'])      # first opening within 5 km
# the 5 km run carries a file with its radius; the 1 km run was made before that file existed
assert (RUN5 / 'target_radius_km').read_text().strip() == '5' and not (RUN / 'target_radius_km').exists()
NAVY = '#1f4e79'; GREY = '#6b6b6b'; INK = '#222222'
Y_LO, Y_HI = -32.0, 24.0                 # top row (within 1 km); the upper limit leaves room for the line of text
YS_LO, YS_HI = -32.0, 22.0               # the single panel for the Supplementary Information (unchanged)
plt.rcParams.update({'pdf.fonttype': 42})

def mnum(x, d=0): return ('%.*f' % (d, x)).replace('-', '−')

def events(task, run=None):
    e = pd.read_csv((run or RUN) / task / 'events.csv')
    e = e[e.event_time.notna() & e.event_time.between(-6, 10)].sort_values('event_time')
    assert len(e) == 16 and -1 not in set(e.event_time), (task, len(e))
    return e.assign(b=100 * e.b, lb=100 * e.lb, ub=100 * e.ub, se=100 * e.se)

def window(task, run=None):
    run = run or RUN
    a = pd.read_csv(run / task / 'aggregates.csv').set_index('window')
    out = dict((w, dict(b=round(100 * float(a.loc[w, 'b']), 2), se=round(100 * float(a.loc[w, 'se']), 2), p=round(float(a.loc[w, 'p']), 4))) for w in ('years_1_5', 'years_6_10'))
    for f in ('pretests_event.csv', 'pretests.csv'):
        if (run / task / f).exists():
            t = pd.read_csv(run / task / f).set_index('statistic')
            for k in ('event_pre_p_m5_m2', 'pre_p_m5_m2'):
                if k in t.index:
                    out['pretest_p_m5_m2'] = round(float(t.loc[k, 'value']), 4); break
        if 'pretest_p_m5_m2' in out: break
    s = pd.read_csv(run / task / 'status.csv').iloc[0]
    out['treated_cells'] = int(s.treated_cells); out['treated_counties'] = int(s.treated_clusters)
    return out

TASKS = ('PANEL_PAIR_HYP', 'PANEL_PAIR_HYP_FS', 'TXN_TWFE_HYP', 'STACKED_TXN_HYP')
HEAD = (('Grid cells', 'All comparison cells'), ('Grid cells', 'Future-site comparison cells'),
        ('Individual sales', 'Two-way fixed effects'), ('Individual sales', 'Stacked estimator'))
E1 = dict((t, events(t)) for t in TASKS); E5 = dict((t, events(t, RUN5)) for t in TASKS)
W1 = dict((t, window(t)) for t in TASKS); W5 = dict((t, window(t, RUN5)) for t in TASKS)
allg = events('PANEL_PAIR')
# bottom row: the smallest range in steps of one that holds every interval, with room above for the line of text
Y5_LO = float(math.floor(min(e.lb.min() for e in E5.values()) - 1.5)); Y5_HI = float(math.ceil(max(e.ub.max() for e in E5.values()) + 2.5))
assert Y_LO <= Y5_LO < Y5_HI <= Y_HI, (Y5_LO, Y5_HI)

# ------------------------------------------------------------------ the eight-panel figure, drawn at printed size
FS = 8.0                                  # points (6 December 2026: Times New Roman, the typeface of the manuscript text; 6.9 in the sans-serif face before)
from matplotlib import font_manager as _fm
for _w in ('normal', 'bold'):             # stop rather than draw the figure in a substitute face
    _fm.findfont(_fm.FontProperties(family='Times New Roman', weight=_w), fallback_to_default=False)
rc = {'font.family': 'Times New Roman', 'font.size': FS, 'axes.linewidth': 0.55, 'xtick.major.width': 0.55, 'ytick.major.width': 0.55, 'xtick.major.size': 2.2, 'ytick.major.size': 2.2,
      'xtick.major.pad': 1.8, 'ytick.major.pad': 1.8}

def draw8(ax, e, ylo, yhi):
    x = e.event_time.values
    lo = np.maximum(e.lb.values, ylo); hi = np.minimum(e.ub.values, yhi)
    ax.vlines(x, lo, hi, color=NAVY, lw=0.95, zorder=3)
    cut = []
    for xi, l0, h0 in zip(x, e.lb.values, e.ub.values):       # arrowheads where the interval is cut at the axis
        if l0 < ylo: ax.plot([xi], [ylo + 0.6], marker='v', ms=3.0, color=NAVY, zorder=5, clip_on=False); cut.append(int(xi))
        if h0 > yhi: ax.plot([xi], [yhi - 0.6], marker='^', ms=3.0, color=NAVY, zorder=5, clip_on=False); cut.append(int(xi))
    ax.plot(x, e.b.values, 'o', ms=3.6, color=NAVY, markeredgecolor='white', markeredgewidth=0.45, zorder=4)
    return sorted(set(cut))

def frame8(ax, ylo, yhi, yticks, left, bottom):
    for s in ('top', 'right'): ax.spines[s].set_visible(False)
    ax.grid(axis='y', color='#e9e9e9', lw=0.5); ax.set_axisbelow(True)
    ax.axhline(0, color='#555', lw=0.7, zorder=1); ax.axvline(-0.5, color='#b5b5b5', lw=0.7, ls=(0, (3, 2)), zorder=1)
    ax.plot([-1], [0], marker='D', ms=3.4, color='white', markeredgecolor='#333', markeredgewidth=0.7, zorder=6)
    ax.set_xlim(-6.8, 10.8); ax.set_ylim(ylo, yhi)
    ax.set_xticks(range(-6, 11, 2)); ax.set_xticklabels([mnum(k) for k in range(-6, 11, 2)])
    ax.set_yticks(yticks); ax.set_yticklabels([mnum(k) for k in yticks] if left else [])
    if not left: ax.tick_params(axis='y', length=0)
    if bottom: ax.set_xlabel('Years since first opening', labelpad=2)

def ptxt(p): return 'p < 0.001' if p < 0.0005 else 'p = %.3f' % p

with plt.rc_context(rc):
    H1 = Y_HI - Y_LO; H5 = Y5_HI - Y5_LO
    UNIT = 1.72 / 54                                             # inches of axis height for one unit of the vertical axis, both rows
    top, band, title, gap, bottom_m = 0.05, 0.19, 0.30, 0.26, 0.36   # inches: margin, row heading, panel heading, tick labels, tick labels and axis label
    FIG_W = 7.09; FIG_H = top + 2 * (band + title) + (H1 + H5) * UNIT + gap + bottom_m
    fig = plt.figure(figsize=(FIG_W, FIG_H))
    left_m, right_m, wgap = 0.50, 0.06, 0.13
    pw = (FIG_W - left_m - right_m - 3 * wgap) / 4
    y1_top = FIG_H - top - band - title; y1_bot = y1_top - H1 * UNIT
    y5_top = y1_bot - gap - band - title; y5_bot = y5_top - H5 * UNIT
    cut = {}; checks = []
    for row, (E, Wd, ylo, yhi, yt, ytop, ybot, label, letters) in enumerate((
            (E1, W1, Y_LO, Y_HI, list(range(-30, 21, 10)), y1_top, y1_bot, 'First large hyperscale opening within 1 km', 'abcd'),
            (E5, W5, Y5_LO, Y5_HI, [k for k in range(-30, 21, 10) if Y5_LO <= k <= Y5_HI], y5_top, y5_bot, 'First large hyperscale opening within 5 km', 'efgh'))):
        fig.text(left_m / FIG_W, (ytop + title + 0.045) / FIG_H, label, fontsize=FS + 1.4, fontweight='bold', color=INK, ha='left', va='bottom')
        for k, t in enumerate(TASKS):
            ax = fig.add_axes([(left_m + k * (pw + wgap)) / FIG_W, ybot / FIG_H, pw / FIG_W, (ytop - ybot) / FIG_H])
            frame8(ax, ylo, yhi, yt, left=(k == 0), bottom=(row == 1))
            cut[(row, t)] = draw8(ax, E[t], ylo, yhi)
            ax.text(0, 1 + 0.185 / (ytop - ybot), letters[k], transform=ax.transAxes, fontsize=FS + 1.4, fontweight='bold', color=INK, ha='left', va='bottom')
            ax.text(0.09, 1 + 0.185 / (ytop - ybot), HEAD[k][0], transform=ax.transAxes, fontsize=FS + 0.4, fontweight='bold', color=INK, ha='left', va='bottom')
            sub = ax.text(0, 1 + 0.06 / (ytop - ybot), HEAD[k][1], transform=ax.transAxes, fontsize=FS + 0.4, color=INK, ha='left', va='bottom')
            w = Wd[t]['years_1_5']
            # the average over years 1-5 in the upper left corner, where no interval of any panel reaches (checked below)
            note = ax.text(0.03, 1 - 0.045 / (ytop - ybot), 'Years 1–5: %s\n%s' % (mnum(w['b'], 2), ptxt(w['p'])), transform=ax.transAxes, fontsize=FS, color=INK, ha='left', va='top',
                           linespacing=1.25, zorder=7, bbox=dict(boxstyle='square,pad=0.12', fc='white', ec='none'))      # the white box hides the dashed line behind the text
            checks.append((ax, sub, note, E[t], yhi))
    fig.text(0.012, ((y1_top + y5_bot) / 2) / FIG_H, 'Change in adjusted log price (×100)', rotation=90, ha='left', va='center', fontsize=FS + 0.4, color=INK)
    # nothing overlaps: a heading ends before the next panel begins, and no interval or point enters the corner with the text
    fig.canvas.draw(); rr = fig.canvas.get_renderer()
    for ax, sub, note, e, yhi in checks:
        box = ax.get_window_extent(rr); assert sub.get_window_extent(rr).x1 <= box.x1 + 0.5 * wgap * fig.dpi, sub.get_text()
        nb = note.get_window_extent(rr).transformed(ax.transData.inverted())
        inside = e[(e.event_time <= nb.x1 + 0.3) & (np.minimum(e.ub, yhi) >= nb.y0 - 0.5)]
        assert len(inside) == 0, (note.get_text(), inside[['event_time', 'ub']].values.tolist())
    fig.savefig(HERE / 'Figure2_event_study_20states.png', dpi=600, facecolor='white')
    fig.savefig(HERE / 'Figure2_event_study_20states.pdf', facecolor='white')
    plt.close(fig)
assert all(v == [] for (r, t), v in cut.items() if r == 1), cut                     # nothing is cut in the bottom row

# ------------------------------------------------------------------ the pooled estimate for all large facilities, for the Supplementary Information
# (the single panel for all large sites pooled)
def draw(ax, e, color, dx=0.0, filled=True, label=None):
    x = e.event_time.values + dx
    lo = np.maximum(e.lb.values, YS_LO); hi = np.minimum(e.ub.values, YS_HI)
    ax.vlines(x, lo, hi, color=color, lw=1.6, zorder=3)
    for xi, l, h, l0, h0 in zip(x, lo, hi, e.lb.values, e.ub.values):       # caps inside the axis, arrowheads where the interval is cut
        if l0 >= YS_LO: ax.hlines(l, xi - 0.11, xi + 0.11, color=color, lw=1.6, zorder=3)
        else: ax.plot([xi], [YS_LO + 0.7], marker='v', ms=5, color=color, zorder=5, clip_on=False)
        if h0 <= YS_HI: ax.hlines(h, xi - 0.11, xi + 0.11, color=color, lw=1.6, zorder=3)
        else: ax.plot([xi], [YS_HI - 0.7], marker='^', ms=5, color=color, zorder=5, clip_on=False)
    ax.plot(x, e.b.values, 'o', ms=6.5, color=color if filled else 'white', markeredgecolor='white' if filled else color, markeredgewidth=1.0 if filled else 1.5, zorder=4, label=label)

def frame(ax, title, ylabel=False, xlabel=True):
    for s in ('top', 'right'): ax.spines[s].set_visible(False)
    ax.grid(axis='y', color='#e6e6e6', lw=0.8); ax.set_axisbelow(True)
    ax.axhline(0, color='#555', lw=1.1, zorder=1); ax.axvline(-0.5, color='#bbb', lw=1.1, ls='--', zorder=1)
    ax.plot([-1], [0], marker='D', ms=6.5, color='white', markeredgecolor='#333', markeredgewidth=1.3, zorder=6)
    ax.set_xlim(-6.7, 10.7); ax.set_ylim(YS_LO, YS_HI)
    ax.set_xticks(range(-6, 11, 2)); ax.set_xticklabels([mnum(k) for k in range(-6, 11, 2)])
    ax.set_yticks(range(-30, 21, 10)); ax.set_yticklabels([mnum(k) for k in range(-30, 21, 10)])
    if xlabel: ax.set_xlabel('Years since first opening')
    if ylabel: ax.set_ylabel('Change in adjusted log price (×100)')
    ax.set_title(title, loc='left', fontsize=11.5, fontweight='bold')

with plt.rc_context({'font.size': 11}):
    figs, ax = plt.subplots(figsize=(5.6, 4.9))
    frame(ax, 'All large facilities: grid cells', ylabel=True)
    draw(ax, allg, GREY)
    figs.savefig(HERE / 'FigureS_event_study_all_large_20states.png', dpi=300, facecolor='white', bbox_inches='tight')
    figs.savefig(HERE / 'FigureS_event_study_all_large_20states.pdf', facecolor='white', bbox_inches='tight')
    plt.close(figs)

# ------------------------------------------------------------------ the numbers of the figure (same layout as before, read by the build scripts)
main, fs, txn, stx = (E1[t] for t in TASKS)
ALL1 = tuple((t, E1[t]) for t in TASKS) + (('PANEL_PAIR', allg),)
num = dict(run=RUN.name, y_axis=[Y_LO, Y_HI], y_axis_all_large_panel=[YS_LO, YS_HI],
           windows=dict((t, window(t)) for t in TASKS + ('PANEL_PAIR',)),
           events=dict((t, e[['event_time', 'b', 'se', 'p', 'lb', 'ub']].round(4).to_dict('records')) for t, e in ALL1),
           intervals_cut_at_axis=dict((t, [int(k) for k, l, h in zip(e.event_time, e.lb, e.ub) if l < (YS_LO if t == 'PANEL_PAIR' else Y_LO) or h > (YS_HI if t == 'PANEL_PAIR' else Y_HI)]) for t, e in ALL1))
assert all(num['intervals_cut_at_axis'][t] == cut[(0, t)] for t in TASKS)
# the 5 km panels: a block of their own, so that everything that reads the 1 km entries finds them unchanged
T5 = tuple((t, E5[t]) for t in TASKS)
num['within_5km'] = dict(run=RUN5.name, y_axis=[Y5_LO, Y5_HI], windows=dict((t, window(t, RUN5)) for t, _ in T5),
                         events=dict((t, e[['event_time', 'b', 'se', 'p', 'lb', 'ub']].round(4).to_dict('records')) for t, e in T5),
                         intervals_cut_at_axis=dict((t, [int(k) for k, l, h in zip(e.event_time, e.lb, e.ub) if l < Y5_LO or h > Y5_HI]) for t, e in T5))
num['panels'] = dict(zip('abcdefgh', [dict(radius_km=r, task=t) for r in (1, 5) for t in TASKS]))
(HERE / 'Figure2_event_study_20states_numbers.json').write_text(json.dumps(num, indent=1))
print(json.dumps(dict(windows=num['windows'], cut=num['intervals_cut_at_axis'], y_axis_5km=[Y5_LO, Y5_HI], size_in=[FIG_W, round(FIG_H, 2)]), indent=1))
