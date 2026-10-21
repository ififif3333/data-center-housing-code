"""National context map: all data-center sites with a recorded opening year through 2025, by reported capacity,
with the ten study states highlighted, plus the study states' share of national sites by capacity class and
the state ranking by number of >=40 MW sites. Sites and capacity classes are taken from the audited copy
maps_revised_20260918/sites_revised.csv (state membership by coordinates); state membership for the ranking is
recomputed here from full 2020 TIGER/Line county boundaries."""
import json, math
from pathlib import Path
import numpy as np, pandas as pd, geopandas as gpd
import matplotlib; matplotlib.use('Agg')
import matplotlib.pyplot as plt
from matplotlib.lines import Line2D
from matplotlib.patches import Patch

HERE = Path(__file__).resolve().parent; ROOT = HERE.parents[1]
REV = ROOT / 'manuscript_review_20260918/maps_revised_20260918'
CB = ROOT / 'manuscript_review_20260918/maps/cache'
STUDY = ['AZ', 'CA', 'GA', 'NC', 'OH', 'OR', 'TN', 'TX', 'VA', 'WA']
NONCONUS = {'02', '15', '72', '60', '66', '69', '78'}
ALBERS = 'EPSG:5070'
ORDER = ['≥40 MW', '10–<40 MW', '<10 MW', 'Not reported']
COLOR = {'≥40 MW': '#b2182b', '10–<40 MW': '#ef8a62', '<10 MW': '#fddbc7', 'Not reported': '#bdbdbd'}
SIZE = {'≥40 MW': 26, '10–<40 MW': 12, '<10 MW': 6, 'Not reported': 6}
plt.rcParams.update({'font.size': 8, 'axes.titlesize': 9, 'legend.fontsize': 7})

s = pd.read_csv(REV / 'sites_revised.csv', low_memory=False)
assert len(s) == 1617 and s.mw_class.isin(ORDER).all()
g = gpd.GeoDataFrame(s, geometry=gpd.points_from_xy(s.site_lon, s.site_lat), crs='EPSG:4326').to_crs(ALBERS)
co = gpd.read_file('zip://' + str(REV / 'cache/tl_2020_us_county.zip'))[['STATEFP', 'geometry']].to_crs(ALBERS)
j = gpd.sjoin(g[['geometry']], co, how='left', predicate='within'); j = j[~j.index.duplicated(keep='first')]
g['STATEFP'] = j.STATEFP
st = gpd.read_file('zip://' + str(CB / 'cb_2020_us_state_5m.zip')).to_crs(ALBERS)
fp2usps = dict(zip(st.STATEFP, st.STUSPS)); g['usps_here'] = g.STATEFP.map(fp2usps)
# The audited copy resolves the few coastal/boundary points that a strict within-join leaves unassigned; use its state fields.
g['usps'] = s.usps.values; g['STATEFP'] = pd.to_numeric(s.geo_state_fips, errors='coerce').map(lambda v: '' if pd.isna(v) else '%02d' % int(v)).replace('', np.nan).values
g['study_coord'] = g.usps.isin(STUDY)
g['study_coord'] = g.usps.isin(STUDY); diff = g[g.study_coord != g.study]
diff.drop(columns='geometry')[['site_id', 'city', 'state', 'usps', 'STATEFP', 'study', 'study_coord', 'mw_class', 'site_lat', 'site_lon']].to_csv(HERE / 'study_flag_disagreements.csv', index=False)
print('study-flag disagreements with the audited copy:', len(diff)); print('usps missing:', int(g.usps.isna().sum()), ' strict-within unassigned here:', int(g.usps_here.isna().sum()))
g['study'] = g.study.astype(bool)  # keep the audited flag for all shares
g['conus'] = ~g.STATEFP.isin(NONCONUS) & g.STATEFP.notna()

# ----- numbers
nat = g.mw_class.value_counts().reindex(ORDER).fillna(0).astype(int)
stu = g[g.study].mw_class.value_counts().reindex(ORDER).fillna(0).astype(int)
share = (stu / nat).round(4)
by_state = g.groupby('usps').agg(sites=('site_id', 'size'), large=('mw_class', lambda x: int((x == '≥40 MW').sum()))).sort_values(['large', 'sites'], ascending=False)
by_state['study'] = by_state.index.isin(STUDY)
summary = dict(national_dated_sites=int(len(g)), national_by_class=nat.to_dict(), study_by_class=stu.to_dict(), study_share_by_class=share.to_dict(),
               study_share_all=round(float(g.study.mean()), 4), non_conus_sites=int((~g.conus).sum()), non_conus_states=g.loc[~g.conus, 'usps'].value_counts().to_dict(),
               unassigned_state=int(g.STATEFP.isna().sum()), top_states_large=by_state.head(15).reset_index().to_dict('records'))
(HERE / 'national_summary.json').write_text(json.dumps(summary, indent=1, ensure_ascii=False) + '\n')
by_state.reset_index().to_csv(HERE / 'sites_by_state_national.csv', index=False)

# ----- figure
fig = plt.figure(figsize=(7.2, 4.9), dpi=300)
ax = fig.add_axes([0.0, 0.2, 0.66, 0.74]); axb = fig.add_axes([0.73, 0.62, 0.25, 0.28]); axs = fig.add_axes([0.73, 0.08, 0.25, 0.42])
conus = st[~st.STATEFP.isin(NONCONUS)]
conus.plot(ax=ax, facecolor='#f4f4f4', edgecolor='#c8c8c8', linewidth=0.3)
conus[conus.STUSPS.isin(STUDY)].plot(ax=ax, facecolor='#dfe9f3', edgecolor='#4a4a4a', linewidth=0.6)
x0, y0, x1, y1 = conus.total_bounds; pad = 60000; ax.set_xlim(x0 - pad, x1 + pad); ax.set_ylim(y0 - pad, y1 + pad)
gc = g[g.conus]
for cls in reversed(ORDER):
    sub = gc[gc.mw_class.eq(cls)]
    sub.plot(ax=ax, color=COLOR[cls], markersize=SIZE[cls], edgecolor='black', linewidth=0.2, alpha=0.9)
ax.set_axis_off()
handles = [Line2D([], [], marker='o', linestyle='', markerfacecolor=COLOR[c], markeredgecolor='black', markeredgewidth=0.2, markersize=math.sqrt(SIZE[c]) * 1.1, label='%s (n=%d, %d in study states)' % (c, nat[c], stu[c])) for c in ORDER]
handles.append(Patch(facecolor='#dfe9f3', edgecolor='#4a4a4a', label='Ten study states'))
fig.legend(handles=handles, loc='lower left', bbox_to_anchor=(0.02, 0.0), ncol=2, frameon=False, columnspacing=1.2, title='Sites with a recorded opening year through 2025 (contiguous U.S.; n=%d, %d in study states)' % (len(gc), int(gc.study.sum())), title_fontsize=7)
ax.set_title('National context: data-center sites by reported capacity; study states shaded', loc='left', fontsize=8.5)
# share of national sites in study states by class
vals = [100 * share[c] for c in ORDER]
axb.barh(range(len(ORDER)), vals, color=[COLOR[c] for c in ORDER], edgecolor='black', linewidth=0.3)
axb.set_yticks(range(len(ORDER))); axb.set_yticklabels(ORDER, fontsize=6.5); axb.invert_yaxis(); axb.set_xlim(0, 100)
for i, v in enumerate(vals): axb.text(min(v + 1.5, 90), i, '%.0f%%' % v, va='center', fontsize=6.5)
axb.set_title('Share of national sites located\nin the ten study states', fontsize=7, loc='left'); axb.tick_params(axis='x', labelsize=6.5); axb.spines[['top', 'right']].set_visible(False)
# state ranking by >=40 MW sites
top = by_state.head(15)
cols = ['#b2182b' if x else '#bdbdbd' for x in top.study]
axs.barh(range(len(top)), top.large, color=cols, edgecolor='black', linewidth=0.3)
axs.set_yticks(range(len(top))); axs.set_yticklabels(top.index, fontsize=6.5); axs.invert_yaxis()
for i, v in enumerate(top.large): axs.text(v + 0.8, i, str(int(v)), va='center', fontsize=6)
axs.set_title('≥40 MW sites by state (top 15;\nred = study state)', fontsize=7, loc='left'); axs.tick_params(axis='x', labelsize=6.5); axs.spines[['top', 'right']].set_visible(False)
fig.savefig(HERE / 'map0_national_context.png'); fig.savefig(HERE / 'map0_national_context.pdf'); plt.close(fig)
print(json.dumps(summary, indent=1, ensure_ascii=False))
