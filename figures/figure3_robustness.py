"""Figure 3. The robustness checks of the hyperscale estimate in one picture.

Every row is the average over years 1-5 after the first large hyperscale opening within 1 km, twenty states, corrected
site inventory, in the order of the two robustness paragraphs of the main text.
  top panel     grid design (cell-year means; Callaway-Sant'Anna unless the row says otherwise)
  bottom panel  individual-sales design (each sale an observation)
A point is an estimate (100 x coefficient, approximately a percentage change) and its line the 95% confidence interval
from county-clustered standard errors. A filled point: the interval does not include zero; an open point: it does. The
dashed line and the shaded band mark the main estimate of the panel and its interval. Both panels have the same
horizontal axis; a panel lists only the checks that were estimated in its design. The estimates with one state left
out at a time are not drawn (the text gives their range). "Census 2000 characteristics held fixed" in the grid design
is the version with all comparison cells and regression adjustment.

Every number is read from the run (aggregates.csv of each task; SUPPORT/support_by_spec.csv for the counts under the
panel titles); nothing is typed in. The numbers quoted in the main text are asserted in the script, so the figure
cannot drift from the text.

Inputs (environment variables):
  DC_RUN_1KM       results folder of the run with treatment radius 1 km
  DC_FIGURE_DIR    where the figure is written (default: the folder of this script)
Needs the Times New Roman typeface.
Writes Figure3_robustness_20states.png / .pdf and Figure3_robustness_20states_numbers.json."""
import csv
import json
import os
from pathlib import Path
import matplotlib
matplotlib.use('Agg')
import matplotlib.pyplot as plt

HERE = Path(os.environ.get('DC_FIGURE_DIR', Path(__file__).resolve().parent))
RUN = Path(os.environ['DC_RUN_1KM'])
NAVY = '#1f4e79'; GREY = '#6b6b6b'; INK = '#222222'          # the colours of main-text Fig. 2
plt.rcParams.update({'pdf.fonttype': 42})


def est(task):
    """Years 1-5 of one task: 100 x coefficient, its 95% interval and its p-value."""
    assert (RUN / task / 'task.complete').exists(), task + ' has not finished'
    r = [x for x in csv.DictReader(open(RUN / task / 'aggregates.csv')) if x['window'] == 'years_1_5']
    assert len(r) == 1, task
    r = r[0]
    return dict(task=task, b=100 * float(r['b']), lb=100 * float(r['lb']), ub=100 * float(r['ub']), p=float(r['p']))


def mnum(x, d=2): return ('%.*f' % (d, x)).replace('-', '−')
def pnum(p): return '<0.001' if p < 0.0005 else ('%.3f' % p if p < 0.0995 else '%.2f' % p)


# ---------------------------------------------------------------------------------------------- the rows, in the order of the text
# (heading, None, None) or (label, task of the grid design or None, task of the individual-sales design or None)
ROWS = [
    ('Main estimate', 'PANEL_PAIR_HYP', 'TXN_TWFE_HYP'),
    ('#Other estimators', None, None),
    ('Winsorized prices', 'PANEL_PAIR_HYP_W1', None),
    ('Stacked difference-in-differences', 'STACKED_HYP', 'STACKED_TXN_HYP'),
    ('One regression instead of two steps', None, 'TXN_TWFE_HYP_ONESTEP'),
    ('#Other comparison cells and samples', None, None),
    ('Comparison cells 2–5 km from a site', 'PANEL_PAIR_HYP_LOCAL25', None),
    ('Comparison cells near future sites', 'PANEL_PAIR_HYP_FS', None),
    ('First data vendor only', 'PANEL_PAIR_HYP_Y2023', 'TXN_TWFE_HYP_CL'),
    ('#Checks that give smaller estimates', None, None),
    ('Census 2000 characteristics held fixed', 'PANEL_PAIR_HYP_COVREG', 'TXN_TWFE_HYP_COVLIN'),
    ('Size by capacity alone (at least 40 MW)', 'PANEL_PAIR_HRAW40', 'TXN_TWFE_HRAW40'),
]
data = [dict(head=label.startswith('#'), label=label.lstrip('#'), grid=est(g) if g else None, sales=est(t) if t else None) for label, g, t in ROWS]

# ---------------------------------------------------------------------------------------------- the numbers of the main text
R = dict((r['label'], r) for r in data)
def two(e): return (round(e['b'], 2), round(e['p'], 3))
assert two(R['Main estimate']['grid']) == (-4.87, 0.043) and two(R['Main estimate']['sales']) == (-10.91, 0.015)
assert two(R['Winsorized prices']['grid']) == (-4.53, 0.040)
assert round(R['Stacked difference-in-differences']['grid']['b'], 2) == -6.85 and round(R['Stacked difference-in-differences']['grid']['p'], 2) == 0.11
assert two(R['Stacked difference-in-differences']['sales']) == (-11.96, 0.004)
assert two(R['One regression instead of two steps']['sales']) == (-10.56, 0.016)
assert two(R['Comparison cells 2–5 km from a site']['grid']) == (-5.19, 0.037)
assert two(R['Comparison cells near future sites']['grid']) == (-6.03, 0.019)
assert two(R['First data vendor only']['grid']) == (-6.24, 0.015) and two(R['First data vendor only']['sales']) == (-13.23, 0.007)
_cov = R['Census 2000 characteristics held fixed']
assert round(_cov['grid']['b'], 2) == -1.68 and round(_cov['grid']['p'], 2) == 0.52
assert round(_cov['sales']['b'], 2) == -7.38 and round(_cov['sales']['p'], 2) == 0.13
# the five versions of the grid estimate with the characteristics held fixed: the main text gives their range
FIVE = [est(t) for t in ('PANEL_PAIR_HYP_COVREG', 'PANEL_PAIR_HYP_COVDR', 'PANEL_PAIR_HYP_LOCAL25_COVREG', 'PANEL_PAIR_HYP_LOCAL25_COVDR', 'PANEL_PAIR_HYP_FS_COVREG')]
assert (round(min(e['b'] for e in FIVE), 2), round(max(e['b'] for e in FIVE), 2), round(min(e['p'] for e in FIVE), 2)) == (-1.81, -0.71, 0.51)
_cap = R['Size by capacity alone (at least 40 MW)']
assert round(_cap['grid']['b'], 2) == -2.86 and round(_cap['grid']['p'], 2) == 0.24 and two(_cap['sales']) == (-10.73, 0.010)
SUP = dict((r['spec'], r) for r in csv.DictReader(open(RUN / 'SUPPORT' / 'support_by_spec.csv')))['HYP40SQ']
CELLS, COUNTIES, SALES = int(float(SUP['treated_cells'])), int(float(SUP['treated_counties'])), int(float(SUP['sales_all']))
assert (CELLS, COUNTIES, SALES) == (177, 25, 9006)             # main-text Table 1

# ---------------------------------------------------------------------------------------------- the figure, drawn at printed size
FS = 8.0                                                      # points
FONT = 'Times New Roman'                                      # the typeface of the manuscript text
from matplotlib import font_manager as _fm
for _w in ('normal', 'bold'):                                 # stop rather than draw the figure in a substitute face
    _fm.findfont(_fm.FontProperties(family=FONT, weight=_w), fallback_to_default=False)
rc = {'font.family': FONT, 'font.size': FS, 'axes.linewidth': 0.55, 'xtick.major.width': 0.55, 'xtick.major.size': 2.2, 'xtick.major.pad': 1.8}
X_LO, X_HI = -24.0, 6.0                                       # the same axis in both panels
TICKS_X = [-20, -15, -10, -5, 0, 5]
allb = [r[k] for r in data for k in ('grid', 'sales') if r[k] is not None]
assert X_LO < min(e['lb'] for e in allb) and max(e['ub'] for e in allb) < X_HI, 'an interval runs beyond the axis'


def panel_rows(key):
    """The rows of one design: the checks estimated in it, each heading kept only if a check follows it."""
    rows = [r for r in data if r['head'] or r[key] is not None]
    return [r for i, r in enumerate(rows) if not r['head'] or (i + 1 < len(rows) and not rows[i + 1]['head'])]


PANELS = [('grid', 'a', 'Grid design', 'Mean price of each cell and year; %d treated cells in %d counties' % (CELLS, COUNTIES)),
          ('sales', 'b', 'Individual-sales design', 'Each home sale is an observation; %s sales in the treated cells' % '{:,}'.format(SALES))]
ROWSETS = dict((p[0], panel_rows(p[0])) for p in PANELS)
FIG_W = 7.09
LABEL_W, PLOT_W, NUM_W, RIGHT = 2.42, 3.40, 1.19, 0.08                     # inches
assert abs(LABEL_W + PLOT_W + NUM_W + RIGHT - FIG_W) < 1e-9
SLOT, HEAD, TICKS, BETWEEN, BOTTOM = 0.222, 0.50, 0.20, 0.16, 0.56          # inches: one row; panel heading; tick labels; space between panels; axis label and key
heights = [len(ROWSETS[p[0]]) * SLOT for p in PANELS]
FIG_H = sum(HEAD + h + TICKS for h in heights) + BETWEEN + BOTTOM
X_EST, X_P = 1 + 0.62 / PLOT_W, 1 + 1.13 / PLOT_W                           # right edges of the two columns of numbers, in axes units


def point(ax, x, y, filled, ms):
    ax.plot([x], [y], 'o', ms=ms, color=NAVY if filled else 'white', markeredgecolor='white' if filled else NAVY,
            markeredgewidth=0.5 if filled else 0.95, zorder=4, clip_on=False)


with plt.rc_context(rc):
    fig = plt.figure(figsize=(FIG_W, FIG_H))
    y_top = FIG_H
    for (key, letter, title, sub), h in zip(PANELS, heights):
        rows = ROWSETS[key]; n = len(rows)
        y_axis_top = y_top - HEAD; y_axis_bot = y_axis_top - h
        ax = fig.add_axes([LABEL_W / FIG_W, y_axis_bot / FIG_H, PLOT_W / FIG_W, h / FIG_H])
        ax.set_xlim(X_LO, X_HI); ax.set_ylim(n - 0.5, -0.5)
        for s in ('left', 'right', 'top'): ax.spines[s].set_visible(False)
        ax.set_yticks([]); ax.set_xticks(TICKS_X); ax.set_xticklabels([mnum(t, 0) for t in TICKS_X])
        for t in TICKS_X:
            if t != 0: ax.axvline(t, color='#ededed', lw=0.5, zorder=0)
        m = R['Main estimate'][key]
        ax.axvspan(m['lb'], m['ub'], color=NAVY, alpha=0.07, lw=0, zorder=0.5)
        ax.axvline(m['b'], color=NAVY, lw=0.6, ls=(0, (3, 2)), alpha=0.75, zorder=1)
        ax.axvline(0, color='#444', lw=0.75, zorder=1.5)
        tr = ax.get_yaxis_transform()                                     # x in axes units, y in rows
        xl = -LABEL_W / PLOT_W + 0.012
        for i, r in enumerate(rows):
            if r['head']:
                ax.text(xl, i + 0.14, r['label'], transform=tr, fontsize=FS, fontweight='bold', color=INK, ha='left', va='center', clip_on=False)
                continue
            main = r['label'] == 'Main estimate'; v = r[key]
            ax.plot([xl, X_P], [i + 0.5, i + 0.5], transform=tr, color='#e6e6e6', lw=0.4, zorder=0, clip_on=False)
            ax.text(xl + (0.0 if main else 0.024), i, r['label'], transform=tr, fontsize=FS, fontweight='bold' if main else 'normal', color=INK, ha='left', va='center', clip_on=False)
            ax.hlines(i, v['lb'], v['ub'], color=NAVY, lw=1.25 if main else 1.0, zorder=3)
            point(ax, v['b'], i, filled=not (v['lb'] < 0 < v['ub']), ms=5.2 if main else 4.2)
            w = 'bold' if main else 'normal'
            ax.text(X_EST, i, mnum(v['b']), transform=tr, fontsize=FS, fontweight=w, color=INK, ha='right', va='center', clip_on=False)
            ax.text(X_P, i, pnum(v['p']), transform=tr, fontsize=FS, fontweight=w, color=INK, ha='right', va='center', clip_on=False)
        # headings: the panel, what the design is, and the two columns of numbers
        ax.text(xl, 1 + (HEAD - 0.06) / h, letter, transform=ax.transAxes, fontsize=FS + 1.6, fontweight='bold', color=INK, ha='left', va='top', clip_on=False)
        ax.text(xl + 0.048, 1 + (HEAD - 0.075) / h, title, transform=ax.transAxes, fontsize=FS + 0.6, fontweight='bold', color=INK, ha='left', va='top', clip_on=False)
        ax.text(xl + 0.048, 1 + (HEAD - 0.235) / h, sub, transform=ax.transAxes, fontsize=FS, color=GREY, ha='left', va='top', clip_on=False)
        yc = 1 + 0.07 / h
        ax.text(X_EST, yc, '100β', transform=ax.transAxes, fontsize=FS, color=GREY, ha='right', va='bottom', clip_on=False)
        ax.text(X_P, yc, 'p-value', transform=ax.transAxes, fontsize=FS, color=GREY, ha='right', va='bottom', clip_on=False)
        ax.text((m['b'] - X_LO) / (X_HI - X_LO), yc, 'main estimate', transform=ax.transAxes, fontsize=FS - 0.4, color=NAVY, ha='center', va='bottom', clip_on=False)
        y_top = y_axis_bot - TICKS - BETWEEN
    fig.text((LABEL_W + PLOT_W / 2) / FIG_W, 0.335 / FIG_H, 'Price change in years 1–5 after the first large hyperscale opening within 1 km (100β, approximately %)',
             ha='center', va='bottom', fontsize=FS + 0.4, color=INK)
    # the key
    k = fig.add_axes([LABEL_W / FIG_W, 0.05 / FIG_H, PLOT_W / FIG_W, 0.20 / FIG_H]); k.set_axis_off(); k.set_xlim(0, 1); k.set_ylim(0, 1)
    k.hlines(0.5, 0.005, 0.075, color=NAVY, lw=1.0); point(k, 0.04, 0.5, True, 4.2)
    k.text(0.092, 0.5, '95% interval does not include zero', fontsize=FS, color=INK, ha='left', va='center')
    k.hlines(0.5, 0.625, 0.695, color=NAVY, lw=1.0); point(k, 0.66, 0.5, False, 4.2)
    k.text(0.712, 0.5, '95% interval includes zero', fontsize=FS, color=INK, ha='left', va='center')
    fig.savefig(HERE / 'Figure3_robustness_20states.png', dpi=600, facecolor='white')
    fig.savefig(HERE / 'Figure3_robustness_20states.pdf', facecolor='white')
    plt.close(fig)


def rounded(e): return dict((k, (round(v, 3) if k != 'p' else round(v, 4)) if isinstance(v, float) else v) for k, v in e.items())
out = dict(run=RUN.name, window='years_1_5', unit='100 x coefficient', axis=[X_LO, X_HI], treated_cells=CELLS, treated_counties=COUNTIES, sales_in_treated_cells=SALES,
           layout='two panels, one above the other; a panel lists the checks estimated in its design; filled point = the 95% interval does not include zero',
           not_drawn=['one state left out at a time (in the text and in Supplementary Tables N4-C6 to N4-C8)',
                      'four of the five versions of the grid estimate with Census 2000 characteristics held fixed (Supplementary Table N4-C9)'],
           rows=[dict(label=r['label'], grid=None if r['grid'] is None else rounded(r['grid']), sales=None if r['sales'] is None else rounded(r['sales'])) for r in data if not r['head']],
           census_2000_grid_five_versions=[rounded(e) for e in FIVE],
           rows_per_panel=dict((p[0], [r['label'] for r in ROWSETS[p[0]]]) for p in PANELS))
json.dump(out, open(HERE / 'Figure3_robustness_20states_numbers.json', 'w'), indent=1, ensure_ascii=False)
print('written: Figure3_robustness_20states.png / .pdf / _numbers.json  (%.2f x %.2f in)' % (FIG_W, FIG_H))
