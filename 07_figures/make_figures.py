"""Regenerated figures for the advisor's comments (10 Oct 2026).
  fig1_event_study    main-text Figure 1: CSDID yearly estimates, no in-panel title or text box (C26, Nature style)
  fig2_stacked_wins1  main-text Figure 2: grid stacked DiD, winsorised, no in-panel title or text box (C26)
  n4c2_wins_csdid     SI Figure N4-C2: labels 'Figure 1' / 'Table 2', no 'September 3 data' (S10)
  ed_fig2_bands       new Extended Data Fig. 2: all 25 distance-band coefficients, ZIP-by-year and county-by-year FE (C17)
  fig3_map_schematic  Figure 3 with panel b: schematic of distance bands and grid cells around one site (C46)
Numbers come from the same run outputs as the 3 October figures. Run with the research_py310 python (geopandas)."""
import os, sys
from pathlib import Path
from statistics import NormalDist
import numpy as np, pandas as pd
import matplotlib
matplotlib.use('Agg')
import matplotlib.pyplot as plt
from matplotlib.lines import Line2D
from matplotlib.patches import Patch, Circle, Rectangle

HERE = Path(__file__).resolve().parent
ROOT = Path('/Users/irenefeng/Downloads/corelogic_data')
os.environ.setdefault('MPLCONFIGDIR', str(HERE / 'mplcache'))
NAVY = '#1f4e79'; ORANGE = '#c9622b'
plt.rcParams.update({'font.size': 12, 'axes.titlesize': 13, 'pdf.fonttype': 42})
def mnum(x, d=2): return ('%.*f' % (d, x)).replace('-', '−')
def pf(p): return 'p < 0.001' if p < 0.001 else 'p = %.3f' % p
def tcrit(df, q=0.975):
    from math import lgamma, exp
    def betainc(a, b, x, n=4000):
        xs = np.linspace(0, x, n + 1); f = xs[1:-1] ** (a - 1) * (1 - xs[1:-1]) ** (b - 1); h = x / n
        return h * (f.sum() + 0.5 * (x ** (a - 1) * (1 - x) ** (b - 1))) * exp(lgamma(a + b) - lgamma(a) - lgamma(b))
    cdf = lambda t: 1 - 0.5 * betainc(df / 2, 0.5, df / (df + t * t)); lo, hi = 1.2, 2.6
    for _ in range(60):
        mid = (lo + hi) / 2; lo, hi = (mid, hi) if cdf(mid) < q else (lo, mid)
    return (lo + hi) / 2
def save(fig, name, dpi=200):
    fig.savefig(HERE / (name + '.png'), dpi=dpi, facecolor='white'); fig.savefig(HERE / (name + '.pdf'), facecolor='white'); plt.close(fig); print('saved', name)

def yearly_plain(k, b, se, crit, out, legend_label='Yearly coefficient with 95% confidence interval', xlabel='Years relative to first operation (reference: −1)'):
    fig, ax = plt.subplots(figsize=(10, 6.2), dpi=200)
    for s in ('top', 'right'): ax.spines[s].set_visible(False)
    ax.grid(axis='y', color='#e6e6e6', lw=0.8); ax.set_axisbelow(True)
    ax.axhline(0, color='#555', lw=1.2, zorder=1); ax.axvline(-0.5, color='#bbb', lw=1.2, ls='--', zorder=1)
    lo, hi = 100 * (b - crit * se), 100 * (b + crit * se)
    ax.errorbar(k, 100 * b, yerr=[100 * b - lo, hi - 100 * b], fmt='o', color=NAVY, ecolor=NAVY, elinewidth=2, capsize=4, capthick=2, ms=8, markeredgecolor='white', zorder=4)
    ax.scatter([-1], [0], marker='D', s=60, color='white', edgecolor=NAVY, linewidth=1.5, zorder=6)
    ax.set_xticks(list(range(int(min(k)), int(max(k)) + 1))); ax.set_xticklabels([mnum(x, 0) for x in range(int(min(k)), int(max(k)) + 1)])
    ax.set_xlabel(xlabel); ax.set_ylabel('Effect on adjusted log price (×100)')
    ax.set_ylim(min(np.floor(lo.min()) - 2, -16), max(np.ceil(hi.max()) + 2, 9))
    ax.legend(handles=[Line2D([], [], color=NAVY, marker='o', lw=2, ms=8, markeredgecolor='white', label=legend_label),
                       Line2D([], [], marker='D', ls='', color='white', markeredgecolor=NAVY, ms=8, label='Reference year (−1)')], loc='upper right', frameon=True, framealpha=0.95, fontsize=11)
    fig.tight_layout(); save(fig, out)

# ---------------------------------------------------------------- Figure 1
CS = ROOT / 'results_10state_v3_type_definitions_20260910/run_20260910_085641_pX78u4'
ev = pd.read_csv(CS / 'L40SQ_qadj_ln_price/events.csv'); ev = ev[ev.event_time.notna()].sort_values('event_time')
hz = pd.read_csv(CS / 'results/horizon_summary.csv'); hz = hz[(hz.spec == 'L40SQ') & (hz.outcome == 'qadj_ln_price')].set_index('statistic')
assert abs(hz.loc['short', 'b'] + 0.0446864477817914) < 1e-9 and abs(hz.loc['long', 'b'] + 0.0665683093245249) < 1e-9
yearly_plain(ev.event_time.values, ev.b.values, ev.se.values, NormalDist().inv_cdf(0.975), 'fig1_event_study')

# ---------------------------------------------------------------- Figure 2 (stacked, winsorised)
R = ROOT / 'results_10state_v3_grid_stacked_fix_20260922/run_20260922_211725_531nM0'
c = pd.read_csv(R / 'stacked_L40SQ_WINS1/coefficients.csv'); c = c[c.model == 'event']; assert (c.status == 'estimated').all()
w = c[c.term.str.match(r'^d_(m\d+|p\d+|0)$')].copy()
w['k'] = w.term.map(lambda t: 0 if t == 'd_0' else (-int(t[3:]) if t.startswith('d_m') else int(t[3:]))); w = w.sort_values('k')
hw = c.set_index('term'); assert int(w.N_clusters.iloc[0]) == 472
print('fig2 short', round(100 * hw.loc['short', 'b'], 2), 'long', round(100 * hw.loc['long', 'b'], 2))
yearly_plain(w.k.values, w.b.values, w.se.values, tcrit(471), 'fig2_stacked_wins1')

# ---------------------------------------------------------------- SI Figure N4-C2 (winsorised CSDID, labels corrected)
RW = ROOT / 'results_10state_v3_grid_outlier_radius_20260919/run_20260919_131606_vEvZTa/summary'
e = pd.read_csv(RW / 'event_paths.csv'); h = pd.read_csv(RW / 'headline.csv')
ww = e[(e.spec == 'L40SQ') & (e.radius == 'R1') & (e.estimator == 'csdid') & (e.outlier == 'WINS1') & (e.event_time >= -6)].sort_values('event_time')
hwv = h[(h.spec == 'L40SQ') & (h.radius == 'R1') & (h.estimator == 'csdid') & (h.outlier == 'WINS1')].set_index('term')
crit = NormalDist().inv_cdf(0.975); k = ww.event_time.values; b = 100 * ww.b.values; se = 100 * ww.se.values
fig, ax = plt.subplots(figsize=(10, 6.2), dpi=200)
for s in ('top', 'right'): ax.spines[s].set_visible(False)
ax.grid(axis='y', color='#e6e6e6', lw=0.8); ax.set_axisbelow(True); ax.axhline(0, color='#555', lw=1.2, zorder=1); ax.axvline(-0.5, color='#bbb', lw=1.2, ls='--', zorder=1)
ax.scatter(ev.event_time.values + 0.18, 100 * ev.b.values, marker='o', s=34, facecolor='white', edgecolor=ORANGE, linewidth=1.6, zorder=3)
ax.errorbar(k, b, yerr=crit * se, fmt='o', color=NAVY, ecolor=NAVY, elinewidth=2, capsize=4, capthick=2, ms=8, markeredgecolor='white', zorder=4)
ax.scatter([-1], [0], marker='D', s=60, color='white', edgecolor=NAVY, linewidth=1.5, zorder=6)
ax.set_xticks(list(range(-6, 11))); ax.set_xticklabels([mnum(x, 0) for x in range(-6, 11)])
ax.set_xlabel('Years relative to first operation (reference: −1); ten states'); ax.set_ylabel('Effect on adjusted log price (×100)')
lo, hi = b - crit * se, b + crit * se; ax.set_ylim(min(np.floor(lo.min()) - 6, -19), max(np.ceil(hi.max()) + 2, 9))
ax.set_title('First ≥40 MW and ≥100,000 sq ft data center within 1 km\nCSDID with the outcome winsorised at the 1st/99th percentile of its sale year: yearly estimates', fontsize=13)
ax.legend(handles=[Line2D([], [], color=NAVY, marker='o', lw=2, ms=8, markeredgecolor='white', label='Winsorised outcome: yearly coefficient with 95% confidence interval'),
                   Line2D([], [], marker='o', ls='', markerfacecolor='white', markeredgecolor=ORANGE, ms=7, label='Raw outcome (main-text Figure 2): point estimate'),
                   Line2D([], [], marker='D', ls='', color='white', markeredgecolor=NAVY, ms=8, label='Reference year (−1)')], loc='upper right', frameon=True, framealpha=0.95, fontsize=10.5)
box = 'Winsorised: years 1–5 %s (%s); years 6–10 %s (%s); joint pre-test (−5 to −2) %s\nRaw (Table 1): years 1–5 −4.47 (p = 0.002); years 6–10 −6.66 (p = 0.025); joint pre-test p = 0.223\n%d treated cells; same cells, opening dates and comparison rules as Table 1' % (
    mnum(100 * hwv.loc['short', 'b']), pf(hwv.loc['short', 'p']), mnum(100 * hwv.loc['long', 'b']), pf(hwv.loc['long', 'p']), pf(hwv.pre_joint_p.iloc[0]), int(hwv.treated_cells.iloc[0]))
print('n4c2 box:', box.replace('\n', ' | '))
ax.text(0.015, 0.03, box, transform=ax.transAxes, fontsize=10.5, va='bottom', ha='left', bbox=dict(boxstyle='round,pad=0.4', facecolor='white', edgecolor='#cccccc'))
fig.text(0.5, 0.012, 'Winsorising replaces adjusted log prices below the 1st or above the 99th percentile of their sale year by those percentiles; no cell-year is dropped.\nPercentiles are taken over the whole estimation panel. Bars are 95% confidence intervals from county-clustered standard errors.', ha='center', va='bottom', fontsize=9.5, color='#555')
plt.tight_layout(rect=(0, 0.07, 1, 1)); save(fig, 'n4c2_wins_csdid')

# ---------------------------------------------------------------- Extended Data Fig. 2: 25 distance bands, two FE versions
RB = ROOT / 'results_10state_v3_20260909/run_20260909_130709_uDqJUe'
fig, axes = plt.subplots(1, 2, figsize=(13.2, 4.8), dpi=220, sharey=True)
for ax, (folder, title) in zip(axes, (('RING_FULL25', 'a  ZIP-by-year fixed effects'), ('RING_FULL25_COUNTY', 'b  County-by-year fixed effects'))):
    co = pd.read_csv(RB / folder / 'coefficients.csv'); co = co[co.status == 'estimated'].copy(); assert len(co) == 25, len(co)
    jt = pd.read_csv(RB / folder / 'joint_tests.csv').set_index('hypothesis')
    co['mid'] = (co.lower_km + co.upper_km) / 2
    print(folder, 'N', int(co.N.iloc[0]), 'clusters', int(co.clusters.iloc[0]), 'joint close/outer/all p:', [round(float(jt.loc[hh, 'p']), 4) for hh in ('close', 'outer', 'all')],
          'first bands', [(round(100 * bb, 2), round(pp, 3)) for bb, pp in zip(co.b.values[:3], co.p.values[:3])])
    ax.axvspan(0, 5, color='#f3f3f3', zorder=0)
    ax.axhline(0, color='black', lw=0.8, zorder=1)
    ax.errorbar(co.mid, 100 * co.b, yerr=[100 * (co.b - co.lb), 100 * (co.ub - co.b)], fmt='o', color=NAVY, ecolor=NAVY, elinewidth=1.4, capsize=2.5, ms=5, markeredgecolor='white', zorder=3)
    ax.set_xlim(0, 20); ax.set_xticks([0, 1, 2, 3, 4, 5, 10, 15, 20])
    ax.set_xlabel('Distance from home to operating site (km)')
    ax.set_title(title, loc='left', fontsize=12, fontweight='bold')
    ax.spines[['top', 'right']].set_visible(False); ax.grid(axis='y', color='#dddddd', lw=0.6); ax.set_axisbelow(True)
axes[0].set_ylabel('100β per additional operating site (95% CI)')
fig.tight_layout(w_pad=2.0); save(fig, 'ed_fig2_bands', dpi=220)

# ---------------------------------------------------------------- Figure 3: national map (panel a) + schematic (panel b)
import geopandas as gpd
import matplotlib.patheffects as pe
MAPS = ROOT / 'manuscript_review_20260918'; REV = MAPS / 'maps_revised_20260918'; OLD = MAPS / 'maps'
STUDY = ['AZ', 'CA', 'GA', 'NC', 'OH', 'OR', 'TN', 'TX', 'VA', 'WA']
ORDER = ['≥40 MW', '10–<40 MW', '<10 MW', 'Not reported']
COL = ['#b2182b', '#ee9469', '#f8d8b3', '#aaaaaa']; SZ = [20, 10, 5, 5]; BLUE = '#256b99'
plt.rcParams.update({'font.size': 9})
d = pd.read_csv(REV / 'sites_revised.csv', dtype={'geo_state_fips': str, 'geo_county': str})
assert d.site_id.is_unique and d.study.equals(d.usps.isin(STUDY)) and len(d) == 1617 and d.study.sum() == 827
s = gpd.GeoDataFrame(d, geometry=gpd.points_from_xy(d.site_lon_for_exposure, d.site_lat_for_exposure), crs=4326)
st = gpd.read_file(OLD / 'cache/cb_2020_us_state_5m.zip')
coverage = []
for cat in ['All sites'] + ORDER:
    sub = d if cat == 'All sites' else d[d.mw_class.eq(cat)]
    coverage.append(dict(category=cat, study_sites=int(sub.study.sum()), national_sites=len(sub), percent=100 * sub.study.mean()))
coverage = pd.DataFrame(coverage)
def dots(ax, points):
    for cat, color, size in reversed(list(zip(ORDER, COL, SZ))):
        q = points[points.mw_class.eq(cat)]
        if len(q): q.plot(ax=ax, color=color, markersize=size, edgecolor='#333', linewidth=.25, alpha=.9, zorder=3)
H_MAP, H_SCH = 7.0, 4.9; FH = H_MAP + H_SCH
fig = plt.figure(figsize=(11, FH))
top = H_SCH / FH   # bottom of the map block in figure fractions
def fr(y0, h): return [top + y0 * (H_MAP / FH), h * (H_MAP / FH)]   # map-block coordinates (0-1 within the block) -> figure
ax = fig.add_axes([.015, fr(.22, .70)[0], .64, fr(.22, .70)[1]]); bar = fig.add_axes([.77, fr(.33, .44)[0], .20, fr(.33, .44)[1]])
main = st[~st.STATEFP.isin(['02', '15', '60', '66', '69', '72', '78'])].to_crs(5070)
main.plot(ax=ax, color='#f1f1f1', edgecolor='#bbb', linewidth=.3)
ms = main[main.STUSPS.isin(STUDY)]; ms.plot(ax=ax, color='#dceaf3', edgecolor='#555', linewidth=.6)
dots(ax, s[~s.usps.isin(['AK', 'HI'])].to_crs(5070))
for r in ms.itertuples():
    p = r.geometry.representative_point(); ax.text(p.x, p.y, r.STUSPS, fontsize=8, ha='center', color='#333', path_effects=[pe.withStroke(linewidth=2, foreground='white')], zorder=4)
ax.set_axis_off()
fig.text(.015, top + .975 * H_MAP / FH, 'a', fontsize=14, fontweight='bold', va='top')
fig.text(.045, top + .975 * H_MAP / FH, 'Sites with a recorded first operational year through 2025 · 1,617 mapped sites', fontsize=10, color='#555', va='top')
for code, rect, crs in [('AK', [.03, fr(.07, .20)[0], .19, fr(.07, .20)[1]], 3338), ('HI', [.24, fr(.09, .13)[0], .12, fr(.09, .13)[1]], 26905)]:
    a = fig.add_axes(rect); layer = st[st.STUSPS.eq(code)].to_crs(crs)
    layer.plot(ax=a, color='#f1f1f1', edgecolor='#aaa', linewidth=.4); q = s[s.usps.eq(code)].to_crs(crs); dots(a, q)
    a.set_axis_off(); a.set_title(f'{code}: {len(q)} dated sites', fontsize=8, loc='left')
cats = ['All sites'] + ORDER; colors = [BLUE] + COL
vals = [float(coverage[coverage.category.eq(c)].percent.iloc[0]) for c in cats]
y = np.arange(len(cats))[::-1]
bar.barh(y, vals, color=colors, height=.62)
for yy, v in zip(y, vals): bar.text(v + 1, yy, f'{v:.1f}%', va='center', fontsize=9)
bar.set_yticks(y); bar.set_yticklabels(cats); bar.set_xlim(0, 100); bar.set_xlabel('Located in study states (%)')
bar.set_title('Study-state share of\nnational sites', fontsize=11, loc='left')
for sp_ in ('top', 'right'): bar.spines[sp_].set_visible(False)
allc = coverage[coverage.category.eq('All sites')].iloc[0]; big = d[d.mw.ge(40)]
fig.text(.77, top + .27 * H_MAP / FH, f'All sites: {int(allc.study_sites):,} / {int(allc.national_sites):,}\nReported ≥40 MW: {int(big.study.sum())} / {len(big)}', fontsize=10.5, va='top')
handles = [Line2D([], [], marker='o', ls='', color=c, markeredgecolor='#333', markeredgewidth=.25, markersize=np.sqrt(z) + 2, label=l) for l, c, z in zip(ORDER, COL, SZ)]
handles.append(Patch(facecolor='#dceaf3', edgecolor='#555', label='Ten study states'))
fig.legend(handles=handles, loc='lower center', ncol=5, frameon=False, fontsize=10, bbox_to_anchor=(.5, top + .06 * H_MAP / FH), title='Reported site or campus capacity', title_fontsize=10)
# ---- panel b: schematic of distance bands and grid cells around one site
sch = fig.add_axes([.06, .05, .40 * FH / 11 * (H_SCH / FH) * 11 / H_SCH * 1.0, .80 * H_SCH / FH]); sch.set_aspect('equal')
LIM = 5.3; sch.set_xlim(-LIM, LIM); sch.set_ylim(-LIM, LIM)
dx, dy = 0.46, 0.556   # 0.005-degree cell at about 34 degrees north: east-west and north-south extent (km)
cx = np.arange(-np.ceil(LIM / dx) * dx - dx / 2, LIM + dx, dx); cy = np.arange(-np.ceil(LIM / dy) * dy - dy / 2, LIM + dy, dy)
treated = []
for x0 in cx:
    for y0 in cy:
        xc, yc = x0 + dx / 2, y0 + dy / 2
        if np.hypot(xc, yc) <= 1.0:
            treated.append((x0, y0))
for r_ in np.arange(0.5, 5.01, 0.5):
    sch.add_patch(Circle((0, 0), r_, facecolor='none', edgecolor='#9bb7d4', lw=0.9, ls='-', zorder=2))
sch.add_patch(Circle((0, 0), 1.0, facecolor='none', edgecolor=NAVY, lw=1.8, zorder=4))
for x0 in cx:
    sch.plot([x0, x0], [-LIM, LIM], color='#d9d9d9', lw=0.4, zorder=1)
for y0 in cy:
    sch.plot([-LIM, LIM], [y0, y0], color='#d9d9d9', lw=0.4, zorder=1)
for x0, y0 in treated:
    sch.add_patch(Rectangle((x0, y0), dx, dy, facecolor='#f4c7a1', edgecolor='#c9622b', lw=0.6, zorder=3, alpha=0.9))
rng = np.random.default_rng(7)
hx, hy = rng.uniform(-LIM, LIM, 260), rng.uniform(-LIM, LIM, 260)
sch.scatter(hx, hy, s=5, color='#666666', zorder=5, linewidths=0)
sch.scatter([0], [0], marker='s', s=90, color='#b2182b', edgecolor='black', lw=0.8, zorder=6)
for r_, lab, ang in ((0.25, '0–0.5 km', 135), (0.75, '0.5–1 km', 135), (4.75, '4.5–5 km', 45)):
    sch.text(r_ * np.cos(np.radians(ang)), r_ * np.sin(np.radians(ang)) + 0.02, lab, fontsize=7.5, color='#1f4e79', ha='center', va='center',
             path_effects=[pe.withStroke(linewidth=2.5, foreground='white')], zorder=7)
sch.annotate('', xy=(5.15, -3.6), xytext=(3.2, -3.6), arrowprops=dict(arrowstyle='->', color='#1f4e79', lw=1))
sch.text(3.2, -3.85, '1-km bands continue to 20 km', fontsize=8, color='#1f4e79', va='top', path_effects=[pe.withStroke(linewidth=2, foreground='white')])
sch.set_xticks([-5, -2.5, 0, 2.5, 5]); sch.set_yticks([-5, -2.5, 0, 2.5, 5]); sch.tick_params(labelsize=8)
sch.set_xlabel('km east of the site', fontsize=9); sch.set_ylabel('km north of the site', fontsize=9)
fig.text(.015, .05 + .80 * H_SCH / FH + .01, 'b', fontsize=14, fontweight='bold', va='bottom')
hb = [Line2D([], [], marker='s', ls='', color='#b2182b', markeredgecolor='black', ms=9, label='Data-center site, first operation in year g'),
      Line2D([], [], color='#9bb7d4', lw=1.2, label='Distance-band boundaries: 0.5-km bands to 5 km,\nthen 1-km bands to 20 km (distance-band model, Figure 3)'),
      Line2D([], [], color=NAVY, lw=2, label='1-km radius of the grid design (Table 1)'),
      Patch(facecolor='#f4c7a1', edgecolor='#c9622b', label='Treated grid cell: 0.005° cell whose centroid lies\nwithin 1 km of the site; treated from year g'),
      Patch(facecolor='white', edgecolor='#bbbbbb', label='Other grid cell: not yet treated or never treated'),
      Line2D([], [], marker='o', ls='', color='#666666', ms=4, label='Home sale; its price is related to the number of\noperating sites in each band around it')]
fig.legend(handles=hb, loc='center left', bbox_to_anchor=(.49, .05 + .40 * H_SCH / FH), frameon=False, fontsize=9.5, handlelength=1.6, labelspacing=1.0)
fig.savefig(HERE / 'fig3_map_schematic.png', dpi=300, facecolor='white'); fig.savefig(HERE / 'fig3_map_schematic.pdf', facecolor='white'); plt.close(fig); print('saved fig3_map_schematic', 'size in', (11, FH))
