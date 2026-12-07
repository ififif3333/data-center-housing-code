"""Figure 1. a, The dated data center sites of the corrected inventory on a national map, with the twenty study states
shaded and, as bars, the share of each site category that lies in them. b, A schematic of the grid cells, the two
treatment radii (1 km and 5 km) and the distance bands around one site.

Inputs (environment variables):
  DC_SITES_CSV         the mapped sites: site_id, state, coordinates and reported capacity (part of the site panel,
                       which is not distributed)
  DC_RUN_1KM           results folder of the run with treatment radius 1 km; prep/site_classification_audit.csv
                       (written by pipeline/map_types.py) gives the corrected opening year, capacity and coordinates
  DC_STATE_BOUNDARIES  cb_2020_us_state_5m.zip, the cartographic boundary file of the U.S. Census Bureau
  DC_FIGURE_DIR        where the figure is written (default: the folder of this script)
Needs geopandas and the Times New Roman typeface.
Writes Figure1_map_schematic_20states.png / .pdf and Figure1_map_schematic_20states_counts.json."""
import json, os
from pathlib import Path
import numpy as np, pandas as pd
import matplotlib
matplotlib.use('Agg')
import matplotlib.pyplot as plt
from matplotlib.lines import Line2D
from matplotlib.patches import Patch, Circle, Rectangle
import matplotlib.patheffects as pe
import geopandas as gpd

HERE = Path(os.environ.get('DC_FIGURE_DIR', Path(__file__).resolve().parent))
os.environ.setdefault('MPLCONFIGDIR', str(Path(os.environ.get('TMPDIR', '/tmp')) / 'mplcache_fig1'))
SITES = Path(os.environ['DC_SITES_CSV']); STATES_ZIP = Path(os.environ['DC_STATE_BOUNDARIES'])
RUN = Path(os.environ['DC_RUN_1KM'])
NAVY = '#1f4e79'
STUDY = ['AZ', 'CA', 'GA', 'NC', 'OH', 'OR', 'TN', 'TX', 'VA', 'WA', 'IL', 'NV', 'NY', 'NJ', 'PA', 'IA', 'UT', 'MD', 'OK', 'IN']
ORDER = ['≥40 MW', '10–<40 MW', '<10 MW', 'Not reported']
COL = ['#b2182b', '#ee9469', '#f8d8b3', '#aaaaaa']; SZ = [20, 10, 5, 5]; BLUE = '#256b99'
TNR = 8.0 / 6.9          # (6 December 2026) every type size times this factor: the lettering is in Times New Roman, the typeface of the manuscript text
from matplotlib import font_manager as _fm
for _w in ('normal', 'bold'):      # stop rather than draw the figure in a substitute face
    _fm.findfont(_fm.FontProperties(family='Times New Roman', weight=_w), fallback_to_default=False)
plt.rcParams.update({'font.family': 'Times New Roman', 'font.size': 9 * TNR, 'pdf.fonttype': 42})

# ---- sites: the mapped sites, brought to the corrected inventory of the analysis
d = pd.read_csv(SITES, dtype={'geo_state_fips': str, 'geo_county': str})
assert d.site_id.is_unique and len(d) == 1617
inv = pd.read_csv(RUN / 'prep/site_classification_audit.csv', low_memory=False).set_index('site_id')
assert d.site_id.isin(inv.index).all()
same = inv.loc[d.site_id, 'override_group'].isna().values | inv.loc[d.site_id, 'override_group'].fillna('').eq('').values
assert np.allclose(d.mw[same].fillna(-1), pd.to_numeric(inv.loc[d.site_id[same], 'power_capacity_mw_total'], errors='coerce').fillna(-1).values)
d['excluded'] = inv.loc[d.site_id, 'excluded'].astype(bool).values
d['year'] = pd.to_numeric(inv.loc[d.site_id, 'first_operational_year'], errors='coerce').values
d['mw'] = pd.to_numeric(inv.loc[d.site_id, 'power_capacity_mw_total'], errors='coerce').values
d['site_lat_for_exposure'] = pd.to_numeric(inv.loc[d.site_id, 'site_lat_for_exposure'], errors='coerce').values
d['site_lon_for_exposure'] = pd.to_numeric(inv.loc[d.site_id, 'site_lon_for_exposure'], errors='coerce').values
n_before = len(d)
dropped_excluded = int(d.excluded.sum()); dropped_undated = int((~d.excluded & ~(d.year.notna() & d.year.le(2025))).sum())
d = d[~d.excluded & d.year.notna() & d.year.le(2025)].copy()
# no site of the corrected inventory with a year through 2025 may be missing from the map
usable = inv[inv.usable_for_distance_exposure.eq(1) & ~inv.excluded.astype(bool) & pd.to_numeric(inv.first_operational_year, errors='coerce').le(2025)]
missing = sorted(set(usable.index) - set(d.site_id))
assert not missing, missing
d['mw_class'] = np.select([d.mw.isna(), d.mw.ge(40), d.mw.ge(10)], ['Not reported', '≥40 MW', '10–<40 MW'], '<10 MW')
d['study'] = d.usps.isin(STUDY)
s = gpd.GeoDataFrame(d, geometry=gpd.points_from_xy(d.site_lon_for_exposure, d.site_lat_for_exposure), crs=4326)
st = gpd.read_file(STATES_ZIP)
coverage = []
for cat in ['All sites'] + ORDER:
    sub = d if cat == 'All sites' else d[d.mw_class.eq(cat)]
    coverage.append(dict(category=cat, study_sites=int(sub.study.sum()), national_sites=len(sub), percent=100 * sub.study.mean()))
coverage = pd.DataFrame(coverage)
big = d[d.mw.ge(40)]
counts = dict(mapped_sites_ten_state_figure=n_before, dropped_excluded_sites=dropped_excluded, dropped_no_operation_by_2025=dropped_undated,
              mapped_sites=len(d), study_states=len(STUDY), study_sites=int(d.study.sum()), coverage=coverage.round(2).to_dict('records'),
              reported_40mw_study=int(big.study.sum()), reported_40mw_national=len(big), sites_by_state=d[d.study].usps.value_counts().to_dict(),
              alaska=int(d.usps.eq('AK').sum()), hawaii=int(d.usps.eq('HI').sum()))
(HERE / 'Figure1_map_schematic_20states_counts.json').write_text(json.dumps(counts, indent=1, ensure_ascii=False))
print(json.dumps(counts, ensure_ascii=False))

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
# state labels: small north-eastern states are labelled beside the state, with a short leader line
OFFSET = {'NJ': (230e3, -60e3), 'MD': (300e3, -170e3)}
NUDGE = {'OK': (-95e3, 45e3)}   # label moved off a site marker, no leader line
for r in ms.itertuples():
    p = r.geometry.representative_point()
    if r.STUSPS in OFFSET:
        dx, dy = OFFSET[r.STUSPS]
        ax.annotate(r.STUSPS, xy=(p.x, p.y), xytext=(p.x + dx, p.y + dy), fontsize=8 * TNR, ha='center', va='center', color='#333',
                    arrowprops=dict(arrowstyle='-', color='#555', lw=.6, shrinkA=0, shrinkB=0), zorder=4,
                    path_effects=[pe.withStroke(linewidth=2, foreground='white')])
    else:
        nx, ny = NUDGE.get(r.STUSPS, (0, 0))
        ax.text(p.x + nx, p.y + ny, r.STUSPS, fontsize=8 * TNR, ha='center', color='#333', path_effects=[pe.withStroke(linewidth=2, foreground='white')], zorder=4)
ax.set_axis_off()
fig.text(.015, top + .975 * H_MAP / FH, 'a', fontsize=14 * TNR, fontweight='bold', va='top')
fig.text(.045, top + .975 * H_MAP / FH, 'Sites with a recorded first operational year through 2025 · %s mapped sites' % format(len(d), ','), fontsize=10 * TNR, color='#555', va='top')
for code, rect, crs in [('AK', [.03, fr(.07, .20)[0], .19, fr(.07, .20)[1]], 3338), ('HI', [.24, fr(.09, .13)[0], .12, fr(.09, .13)[1]], 26905)]:
    a = fig.add_axes(rect); layer = st[st.STUSPS.eq(code)].to_crs(crs)
    layer.plot(ax=a, color='#f1f1f1', edgecolor='#aaa', linewidth=.4); q = s[s.usps.eq(code)].to_crs(crs); dots(a, q)
    a.set_axis_off(); a.set_title(f'{code}: {len(q)} dated sites', fontsize=8 * TNR, loc='left')
cats = ['All sites'] + ORDER; colors = [BLUE] + COL
vals = [float(coverage[coverage.category.eq(c)].percent.iloc[0]) for c in cats]
y = np.arange(len(cats))[::-1]
bar.barh(y, vals, color=colors, height=.62)
for yy, v in zip(y, vals):   # the label sits beside the bar, or inside it when the bar nearly fills the axis
    inside = v > 88
    bar.text(v - 1.5 if inside else v + 1, yy, f'{v:.1f}%', va='center', fontsize=9 * TNR, color='white' if inside else 'black', ha='right' if inside else 'left')
bar.set_yticks(y); bar.set_yticklabels(cats); bar.set_xlim(0, 100); bar.set_xlabel('Located in study states (%)')
bar.set_title('Study-state share of\nnational sites', fontsize=11 * TNR, loc='left')
for sp_ in ('top', 'right'): bar.spines[sp_].set_visible(False)
allc = coverage[coverage.category.eq('All sites')].iloc[0]
fig.text(.77, top + .26 * H_MAP / FH, f'All sites: {int(allc.study_sites):,} / {int(allc.national_sites):,}\nReported ≥40 MW: {int(big.study.sum())} / {len(big)}', fontsize=10.5 * TNR, va='top')
handles = [Line2D([], [], marker='o', ls='', color=c, markeredgecolor='#333', markeredgewidth=.25, markersize=np.sqrt(z) + 2, label=l) for l, c, z in zip(ORDER, COL, SZ)]
handles.append(Patch(facecolor='#dceaf3', edgecolor='#555', label='Twenty study states'))
fig.legend(handles=handles, loc='lower center', ncol=5, frameon=False, fontsize=10 * TNR, bbox_to_anchor=(.5, top + .06 * H_MAP / FH), title='Reported site or campus capacity', title_fontsize=10 * TNR)
# ---- panel b: schematic of distance bands and grid cells around one site (unchanged except the two figure references)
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
for r_ in np.arange(0.5, 4.51, 0.5):      # thin circles every 0.5 km: a distance scale
    if abs(r_ - 1.0) > 1e-9:
        sch.add_patch(Circle((0, 0), r_, facecolor='none', edgecolor='#9bb7d4', lw=0.9, ls='-', zorder=2))
sch.add_patch(Circle((0, 0), 5.0, facecolor='none', edgecolor='#5f8fbf', lw=1.6, ls='-', zorder=2))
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
for r_, lab, ang in ((0.55, '0–1 km', 135), (3.0, '1–5 km', 135)):
    sch.text(r_ * np.cos(np.radians(ang)), r_ * np.sin(np.radians(ang)) + 0.02, lab, fontsize=8.5 * TNR, color='#1f4e79', ha='center', va='center',
             path_effects=[pe.withStroke(linewidth=2.5, foreground='white')], zorder=7)
sch.annotate('', xy=(5.2, -4.35), xytext=(3.05, -4.35), arrowprops=dict(arrowstyle='->', color='#1f4e79', lw=1))
sch.text(3.05, -4.5, '5–20 km', fontsize=8.5 * TNR, color='#1f4e79', va='top', path_effects=[pe.withStroke(linewidth=2.5, foreground='white')], zorder=7)
sch.set_xticks([-5, -2.5, 0, 2.5, 5]); sch.set_yticks([-5, -2.5, 0, 2.5, 5]); sch.tick_params(labelsize=8 * TNR)
sch.set_xlabel('km east of the site', fontsize=9 * TNR); sch.set_ylabel('km north of the site', fontsize=9 * TNR)
fig.text(.015, .05 + .80 * H_SCH / FH + .01, 'b', fontsize=14 * TNR, fontweight='bold', va='bottom')
hb = [Line2D([], [], marker='s', ls='', color='#b2182b', markeredgecolor='black', ms=9, label='Data-center site, first operation in year g'),
      Line2D([], [], color=NAVY, lw=2, label='1-km radius: first opening within 1 km in the grid design\n(Fig. 2a–d); 0–1 km band of the distance-band model (Table 2)'),
      Line2D([], [], color='#5f8fbf', lw=1.6, label='5-km radius: first opening within 5 km (Fig. 2e–h);\n1–5 km band of the distance-band model (a third band runs to 20 km)'),
      Line2D([], [], color='#9bb7d4', lw=0.9, label='Circles every 0.5 km from the site'),
      Patch(facecolor='#f4c7a1', edgecolor='#c9622b', label='Treated grid cell: 0.005° cell whose centroid lies\nwithin 1 km of the site; treated from year g'),
      Patch(facecolor='white', edgecolor='#bbbbbb', label='Other grid cell: not yet treated or never treated'),
      Line2D([], [], marker='o', ls='', color='#666666', ms=4, label='Home sale; its price is related to the number of\noperating sites in each band around it')]
fig.legend(handles=hb, loc='center left', bbox_to_anchor=(.49, .05 + .40 * H_SCH / FH), frameon=False, fontsize=9.5 * TNR, handlelength=1.6, labelspacing=0.9)
fig.savefig(HERE / 'Figure1_map_schematic_20states.png', dpi=300, facecolor='white'); fig.savefig(HERE / 'Figure1_map_schematic_20states.pdf', facecolor='white'); plt.close(fig)
print('saved Figure1_map_schematic_20states', 'size in', (11, FH))
