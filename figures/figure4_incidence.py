"""Figure 4. Which homes lie near large hyperscale data centers, what county setbacks cover, and how the one-time loss
compares with one year of data center revenue to local governments. Panels a and b are counts only; no price estimate
enters them.

  a  Homes within 1 km of an operating large hyperscale site in the twenty states, by distance from the nearest
     data center building (cumulative share), against the setbacks of recent county ordinances (200 to 500 feet).
  b  Homes within 1 km of large hyperscale sites operating by 2025 and of large hyperscale sites that are planned,
     under construction or not yet operating at the end of 2025, by state.
  c  For the places with a published figure: the one-time loss of the homes within 1 km of operating large hyperscale
     sites (homes x median price of the homes sold in 2021-2025 x the two main estimates) and one year of data center
     revenue to local governments, on one logarithmic dollar axis; the ratio is written beside each row.

Inputs (environment variable DC_INCIDENCE_DIR): the tables written by the steps in incidence/ (02, 03b, 05 and 07):
homes_wall_distance_profile.csv, homes_setback_coverage.csv, homes_by_site.csv, home_values_by_set.csv and
fig4c_table.csv. Every number in the figure is read from those files.
DC_FIGURE_DIR: where the figure is written (default: the folder of this script). Needs the Times New Roman typeface.
Writes Figure4_incidence_ab.png / .pdf (panels a, b), Figure4_incidence_abc.png / .pdf (with panel c) and
Figure4_incidence_numbers.json."""
import json
import os
from pathlib import Path
import numpy as np, pandas as pd
import matplotlib
matplotlib.use('Agg')
import matplotlib.pyplot as plt

HERE = Path(os.environ.get('DC_FIGURE_DIR', Path(__file__).resolve().parent))
DATA = Path(os.environ['DC_INCIDENCE_DIR'])
NAVY = '#1f4e79'; ORANGE = '#c9622b'; AMBER = '#e0a458'; GREY = '#8a8a8a'
FT = 0.3048
TNR = 8.0 / 6.9          # (6 December 2026) every type size times this factor: the lettering is in Times New Roman, the typeface of the manuscript text
from matplotlib import font_manager as _fm
for _w in ('normal', 'bold'):      # stop rather than draw the figure in a substitute face
    _fm.findfont(_fm.FontProperties(family='Times New Roman', weight=_w), fallback_to_default=False)
plt.rcParams.update({'font.family': 'Times New Roman', 'font.size': 11 * TNR, 'pdf.fonttype': 42})
wall = pd.read_csv(DATA / 'homes_wall_distance_profile.csv')
cov = pd.read_csv(DATA / 'homes_setback_coverage.csv')
site = pd.read_csv(DATA / 'homes_by_site.csv')
vals = pd.read_csv(DATA / 'home_values_by_set.csv').set_index('site_set')

TEAL = '#2a9d8f'
places = pd.read_csv(DATA / 'fig4c_table.csv')
num = {}

def panels_ab(a, b):
    # ---- a
    for name, lab, col, lw in (('operating_large', 'All large sites', GREY, 1.6), ('operating_hyp', 'Hyperscale sites', NAVY, 2.6)):
        w = wall[wall.site_set == name].sort_values('within_m')
        n1 = int(cov[(cov.site_set == name) & (cov.measure == 'd_wall')].homes_within_1km_of_site_point.iloc[0])
        if name == 'operating_hyp':      # only the hyperscale line is drawn
            a.plot(np.r_[0, w.within_m.values], np.r_[0, 100 * w.homes_wall.values / n1], color=col, lw=lw, zorder=3, label='%s (%s homes)' % (lab, format(n1, ',')))
        c = cov[(cov.site_set == name) & (cov.measure == 'd_wall')].iloc[0]
        num[name] = dict(homes_within_1km=n1, sites=int(c.sites), share_within_ft=dict((ft, float(c['share_within_%d_ft' % ft])) for ft in (200, 300, 400, 500, 1000)),
                         homes_within_500_ft=int(c.within_500_ft), share_beyond_500_ft=round(100 - float(c.share_within_500_ft), 2),
                         share_within_500_ft_of_site_point=float(cov[(cov.site_set == name) & (cov.measure == 'd_point')].share_within_500_ft.iloc[0]))
    a.axvspan(200 * FT, 500 * FT, color='#f4c7a1', alpha=0.6, lw=0, zorder=0)
    for ft in (200, 300, 400, 500):
        a.axvline(ft * FT, color=ORANGE, lw=0.8, ls='--', zorder=1)
    a.annotate('County setbacks\n200–500 ft', xy=(500 * FT, 58), xytext=(205, 66), color=ORANGE, fontsize=10 * TNR, va='center', arrowprops=dict(arrowstyle='-', color=ORANGE, lw=0.8))
    hyp500 = num['operating_hyp']['share_within_ft'][500]
    a.annotate('%.0f%% of homes near hyperscale sites\nlie within 500 ft of a building' % hyp500, xy=(500 * FT, hyp500), xytext=(470, 11), color=NAVY, fontsize=10 * TNR, va='center',
               arrowprops=dict(arrowstyle='->', color=NAVY, lw=0.9))
    a.set_xlim(0, 1000); a.set_ylim(0, 100)
    a.set_xlabel('Distance from the nearest data-center building (m)'); a.set_ylabel('Homes within 1 km of a site (cumulative %)')
    top = a.secondary_xaxis('top', functions=(lambda m: m / FT, lambda f: f * FT)); top.set_xlabel('feet'); top.set_xticks([0, 500, 1000, 1500, 2000, 2500, 3000])
    a.spines['right'].set_visible(False)
    a.grid(axis='y', color='#e6e6e6', lw=0.7); a.set_axisbelow(True)
    a.legend(loc='upper left', bbox_to_anchor=(0.16, 1.0), frameon=False, fontsize=10 * TNR)
    a.text(-0.12, 1.13, 'a', transform=a.transAxes, fontweight='bold', fontsize=14 * TNR, va='bottom')
    # ---- b
    op = site[site.site_set == 'operating_hyp'].groupby('usps').homes_1km.sum()
    fu = site[site.site_set == 'future_hyp'].groupby('usps').homes_1km.sum()
    t = pd.concat([op.rename('operating'), fu.rename('future')], axis=1).fillna(0).astype(int)
    t['total'] = t.operating + t.future
    t = t[t.total > 0].sort_values('total', ascending=True)
    yy = np.arange(len(t))
    n_op = int((site.site_set == 'operating_hyp').sum()); n_fu = int((site.site_set == 'future_hyp').sum())
    b.barh(yy, t.operating, color=NAVY, height=0.7, label='Operating by 2025\n(%s homes, %d sites)' % (format(int(t.operating.sum()), ','), n_op))
    b.barh(yy, t.future, left=t.operating, color=AMBER, height=0.7, label='Planned or under construction\n(%s homes, %d sites)' % (format(int(t.future.sum()), ','), n_fu))
    b.set_yticks(yy); b.set_yticklabels(t.index)
    b.set_xlabel('Homes within 1 km of a large hyperscale site')
    b.xaxis.set_major_formatter(matplotlib.ticker.FuncFormatter(lambda v, _: format(int(v), ',')))
    for s in ('top', 'right'): b.spines[s].set_visible(False)
    b.legend(loc='lower right', frameon=False, fontsize=10 * TNR, labelspacing=0.9)
    b.text(-0.1, 1.13, 'b', transform=b.transAxes, fontweight='bold', fontsize=14 * TNR, va='bottom')
    return t, n_op, n_fu


def panel_c(c):
    """One logarithmic dollar axis; per place the loss range (bar) above the annual revenue (bar or diamond); the ratio as text."""
    n = len(places)
    for k, r in enumerate(places.itertuples()):
        y = n - 1 - k
        c.barh(y + 0.19, r.loss_high_musd - r.loss_low_musd, left=r.loss_low_musd, height=0.30, color=NAVY, zorder=3,
               label='One-time loss of homes within 1 km (two main estimates)' if k == 0 else None)
        if r.revenue_high_musd > r.revenue_low_musd:      # a range of published figures: a thin line under the diamond
            c.plot([r.revenue_low_musd, r.revenue_high_musd], [y - 0.19, y - 0.19], color=TEAL, lw=3.0, solid_capstyle='butt', zorder=3)
        c.plot([(r.revenue_low_musd * r.revenue_high_musd) ** 0.5], [y - 0.19], marker='D', ms=7.5, color=TEAL, markeredgecolor='white', markeredgewidth=0.8, ls='none', zorder=4,
               label='Data-center revenue to local governments, one year' if k == 0 else None)
        if r.ratio_high < 1.005:
            txt = '%.0f–%.0f%% of one year' % (100 * r.ratio_low, 100 * r.ratio_high)
        else:
            lo_s = ('%.1f' % r.ratio_low).rstrip('0').rstrip('.') if r.ratio_low < 10 else '%.0f' % r.ratio_low
            txt = '%s–%.0f years of revenue' % (lo_s, r.ratio_high)
        c.text(1.015, y, txt, transform=c.get_yaxis_transform(), ha='left', va='center', fontsize=10.5 * TNR, color='#222222')
    c.set_xscale('log'); c.set_xlim(0.3, 3000); c.set_ylim(-0.6, n - 0.4)
    c.set_xticks([0.3, 1, 3, 10, 30, 100, 300, 1000, 3000]); c.set_xticklabels(['0.3', '1', '3', '10', '30', '100', '300', '1,000', '3,000'])
    c.xaxis.set_minor_formatter(matplotlib.ticker.NullFormatter())
    c.set_yticks(range(n)); c.set_yticklabels(['%s\n%s homes' % (r.jurisdiction.replace(', Virginia', ', VA').replace(', California', ', CA').replace(', Oregon (The Dalles)', ', OR').replace(', Ohio (Franklin County)', ', OH').replace(', Ohio (Google campus)', ', OH (Google)').replace(' counties, Washington (Microsoft)', ', WA (Microsoft)'),
                                                                 format(int(r.homes_1km), ',')) for r in places.itertuples()][::-1], linespacing=0.95)      # (6 December 2026) the two lines of a label a little closer: in the larger type each label must stay apart from the next
    c.set_xlabel('US$ million (logarithmic scale)')
    for s_ in ('top', 'right'): c.spines[s_].set_visible(False)
    c.grid(axis='x', color='#e6e6e6', lw=0.7); c.set_axisbelow(True); c.tick_params(axis='y', length=0)
    c.text(1.015, n - 0.42, 'Loss relative to revenue', transform=c.get_yaxis_transform(), ha='left', va='bottom', fontsize=10.5 * TNR, fontweight='bold', color='#222222')
    hd, lb = c.get_legend_handles_labels(); order = sorted(range(len(lb)), key=lambda j: not lb[j].startswith('One-time'))
    c.legend([hd[j] for j in order], [lb[j] for j in order], loc='upper left', bbox_to_anchor=(-0.01, 1.0 + 0.22 * 5.0 / n), ncol=2, frameon=False, fontsize=10 * TNR, columnspacing=2.2, handletextpad=0.6)


fig, (a, b) = plt.subplots(1, 2, figsize=(13.0, 4.9), gridspec_kw=dict(width_ratios=[1.2, 1], wspace=0.26))
t, n_op, n_fu = panels_ab(a, b)
fig.savefig(HERE / 'Figure4_incidence_ab.png', dpi=300, facecolor='white', bbox_inches='tight')
fig.savefig(HERE / 'Figure4_incidence_ab.pdf', facecolor='white', bbox_inches='tight')
plt.close(fig)
HC = 2.9 * len(places) / 5.0      # the height of panel c grows with the number of places (2.9 inches for the five of 25 November)
fig = plt.figure(figsize=(13.0, 6.0 + HC))
gs = fig.add_gridspec(2, 2, width_ratios=[1.2, 1], height_ratios=[4.9, HC], wspace=0.26, hspace=0.52 * 7.8 / (4.9 + HC))
a = fig.add_subplot(gs[0, 0]); b = fig.add_subplot(gs[0, 1]); cgs = gs[1, :].subgridspec(1, 3, width_ratios=[0.27, 1, 0.22]); c = fig.add_subplot(cgs[0, 1])
panels_ab(a, b); panel_c(c)
c.text(-0.45, 1.0 + 0.2 * 2.9 / HC, 'c', transform=c.transAxes, fontweight='bold', fontsize=14 * TNR, va='bottom')
# (6 December 2026) The canvas keeps the size it had in the manuscript before the change of typeface (3547 x 2711 pixels at 300 dpi), centred
# on the drawing, so that the picture replaces the old one without a change of its size on the page. bbox_inches='tight' would trim it
# to 3416 x 2724 pixels, because the labels at the left edge are narrower in Times New Roman.
from matplotlib.transforms import Bbox
fig.canvas.draw()
_tb = fig.get_tightbbox(fig.canvas.get_renderer())      # inches
_w, _h = 3547 / 300, 2711 / 300
assert _tb.width <= _w and _tb.height <= _h, (_tb.width, _tb.height)
_box = Bbox.from_bounds((_tb.x0 + _tb.x1) / 2 - _w / 2, (_tb.y0 + _tb.y1) / 2 - _h / 2, _w, _h)
fig.savefig(HERE / 'Figure4_incidence_abc.png', dpi=300, facecolor='white', bbox_inches=_box)
fig.savefig(HERE / 'Figure4_incidence_abc.pdf', facecolor='white', bbox_inches=_box)
num['loss_vs_revenue'] = json.loads(places.to_json(orient='records'))
num['by_state_hyperscale'] = t.reset_index().rename(columns={'usps': 'state'}).to_dict('records')
num['operating_hyp_sites'] = n_op; num['future_hyp_sites'] = n_fu
num['operating_hyp_homes'] = int(t.operating.sum()); num['future_hyp_homes'] = int(t.future.sum())
num['future_to_operating_ratio'] = round(t.future.sum() / t.operating.sum(), 2)
for k in ('operating_large', 'operating_hyp', 'operating_hso', 'future_large', 'future_hyp', 'future_hso'):
    num.setdefault('home_counts', {})[k] = dict(sites=int(vals.loc[k, 'sites']), homes_1km=int(vals.loc[k, 'homes_1km']))
(HERE / 'Figure4_incidence_numbers.json').write_text(json.dumps(num, indent=1))
print(json.dumps({k: v for k, v in num.items() if k != 'by_state_hyperscale'}, indent=1))
print(t.sort_values('total', ascending=False).to_string())
