"""Band counts for the twenty-state distance-band model (added 23 November 2026).

The state files of the 3 September release carry, for every transaction, the number of operating sites in 25 distance
bands, counted on the ORIGINAL site master (all dated sites, crypto mines included, before the site audit) and without
any split by facility type. This step recounts them on the inventory of the analysis (overrides and exclusions of
design.json, exactly as map_types.py) and by facility type.

For every transaction of ring20_points.dta (ring_row, lat, lon, sale_year; written by ring20_base.do) and every dated
site that began operating by 2025 (any state: a site across the state line counts), a site is counted in a band when
its distance from the home falls in the band and sale_year >= first operational year (the rule of the release:
'active' from the opening year on). Bands as in the release and in Fig. 3: ten 0.5-km bands to 5 km, the first one
closed at both ends ([0, 0.5], then (0.5, 1], ...), and fifteen 1-km bands from 5 to 20 km, right-closed.
Four counts per band:
   a_k  all dated sites                                   (the model of the ten-state Fig. 3)
   l_k  large sites: at least 40 MW and 100,000 sq ft     (flag_L40SQ)
   h_k  large sites of inventory category HYPERSCALE      (flag_HYP40SQ, the headline treatment)
   s_k  large sites owned by a hyperscaler                (flag_HSO40SQ)
Sample rules computed here, on the same inventory, and applied by keeping only the rows that pass:
   within 30 km of a dated site (R30); not within 2 km of an undated operational site; not within exclusion_veto_km of
   an excluded site (the veto of the grid design). The numbers of rows at each stage go to ring20_counts_flow.csv.

usage: python ring_counts.py <run dir> <ring dir>
writes <ring dir>/ring20_counts.dta (ring_row and the 100 counts of the kept rows), ring20_counts_flow.csv,
       ring20_sites.csv (the dated sites with their type flags and the number of transactions within 20 km)
Runs under Python 3.6 with pandas 1.1 and under current versions (local test)."""
import hashlib
import json
import sys
import time
from pathlib import Path

import numpy as np
import pandas as pd

sys.path.insert(0, str(Path(__file__).resolve().parent))
import map_types as mt  # noqa: E402

UPPER = np.array([0.5 * k for k in range(1, 11)] + [float(k) for k in range(6, 21)])   # upper edges of the 25 bands (km)
GROUPS = [('a', None, 'int16'), ('l', 'flag_L40SQ', 'int8'), ('h', 'flag_HYP40SQ', 'int8'), ('s', 'flag_HSO40SQ', 'int8')]


def log(*a):
    print(time.strftime('%H:%M:%S'), *a, flush=True)


def main(run, ring):
    cfg = json.loads((run / 'code' / 'design.json').read_text())
    master = Path(cfg['site_master'])
    assert master.is_file(), 'site master missing: ' + str(master)
    digest = hashlib.sha256(master.read_bytes()).hexdigest()
    if cfg.get('site_master_sha256'):
        assert digest == cfg['site_master_sha256'], 'site master changed: ' + digest
    site = pd.read_csv(master, low_memory=False)
    x = mt.classify(mt.apply_overrides(site, cfg, run / 'code'))
    x = mt.apply_exclusions(x, cfg, run / 'code')
    x['lat'] = pd.to_numeric(x.site_lat_for_exposure, errors='coerce')
    x['lon'] = pd.to_numeric(x.site_lon_for_exposure, errors='coerce')
    x['year'] = pd.to_numeric(x.first_operational_year, errors='coerce')
    usable = x.usable_for_distance_exposure.eq(1) & x.lat.between(-90, 90) & x.lon.between(-180, 180)
    dated = x[usable & ~x.excluded & x.year.notna() & x.year.le(2025)].reset_index(drop=True)
    undated = x[usable & ~x.excluded & pd.to_numeric(x.undated_operational_site, errors='coerce').eq(1)].reset_index(drop=True)
    excluded = x[usable & x.excluded].reset_index(drop=True)
    veto_km = float((cfg.get('exclusions') or {}).get('exclusion_veto_km', 2))
    log('sites: dated through 2025', len(dated), '; large', int(dated.flag_L40SQ.sum()), '; large hyperscale', int(dated.flag_HYP40SQ.sum()),
        '; large hyperscaler-owned', int(dated.flag_HSO40SQ.sum()), '; undated operational', len(undated), '; excluded', len(excluded))

    pts = pd.read_stata(ring / 'ring20_points.dta')
    n = len(pts)
    assert n > 0 and pts.ring_row.is_unique and pts[['lat', 'lon', 'sale_year']].notna().all().all()
    yr = pts.sale_year.values.astype(np.int32)
    log('transactions', n, '; building the tree')
    tree = mt.tree(pts[['lat', 'lon']])
    cnt = dict((g, np.zeros((n, 25), dtype=dt)) for g, _, dt in GROUPS)
    within30 = np.zeros(n, dtype=bool)
    near20 = np.zeros(len(dated), dtype=np.int64)
    site_xy = np.radians(dated[['lat', 'lon']].values)
    flags = dict((g, dated[f].values.astype(bool)) for g, f, _ in GROUPS if f)
    years = dated.year.values
    for k in range(len(dated)):
        ids, dist = tree.query_radius(site_xy[k:k + 1], r=30.0 / mt.EARTH, return_distance=True)
        ids = ids[0]; d = dist[0] * mt.EARTH
        if not len(ids):
            continue
        within30[ids] = True
        m = (d <= 20.0) & (yr[ids] >= years[k])
        near20[k] = int((d <= 20.0).sum())
        if not m.any():
            continue
        ii = ids[m]; bb = np.searchsorted(UPPER, d[m], side='left')
        assert bb.max() <= 24
        cnt['a'][ii, bb] += 1          # one site: every transaction appears once, so the index pairs are unique
        for g in flags:
            if flags[g][k]:
                cnt[g][ii, bb] += 1
        if (k + 1) % 200 == 0:
            log('  sites done', k + 1, 'of', len(dated))
    near_undated = np.zeros(n, dtype=bool)
    if len(undated):
        for ids in tree.query_radius(np.radians(undated[['lat', 'lon']].values), r=2.0 / mt.EARTH):
            near_undated[ids] = True
    near_excluded = np.zeros(n, dtype=bool)
    if len(excluded):
        for ids in tree.query_radius(np.radians(excluded[['lat', 'lon']].values), r=veto_km / mt.EARTH):
            near_excluded[ids] = True
    for g, _, dt in GROUPS:
        assert cnt[g].min() >= 0 and cnt[g].max() < np.iinfo(dt).max, 'band count of group %s overflows %s' % (g, dt)
    for g in ('l', 'h', 's'):
        assert (cnt[g] <= cnt['a']).all()
    assert (cnt['h'] <= cnt['l']).all() and (cnt['s'] <= cnt['l']).all()
    keep = within30 & ~near_undated & ~near_excluded
    flow = [('transactions_in_main_sample_2005_2025', n), ('within_30km_of_a_dated_site', int(within30.sum())),
            ('not_within_2km_of_an_undated_operational_site', int((within30 & ~near_undated).sum())),
            ('not_within_the_veto_distance_of_an_excluded_site', int(keep.sum()))]
    pd.DataFrame(flow, columns=['stage', 'rows']).to_csv(ring / 'ring20_counts_flow.csv', index=False)
    log('rows kept', int(keep.sum()), 'of', n, '; writing')
    out = {'ring_row': pts.ring_row.values[keep]}
    for g, _, _ in GROUPS:
        for b in range(25):
            out['%s_%d' % (g, b + 1)] = cnt[g][keep, b]
    pd.DataFrame(out).to_stata(str(ring / 'ring20_counts.dta'), write_index=False, version=118)
    cols = ['site_id', 'state', 'city', 'site_operator_primary', 'category_checked', 'year', 'power_capacity_mw_total', 'facility_size_sqft_total',
            'flag_L40SQ', 'flag_HYP40SQ', 'flag_HSO40SQ', 'lat', 'lon']
    s = pd.DataFrame(dict((c, dated[c] if c in dated else '') for c in cols), columns=cols)   # the test master has no city / operator
    s['transactions_within_20km'] = near20
    s.to_csv(ring / 'ring20_sites.csv', index=False)
    tot = dict((g, [int(v) for v in (cnt[g][keep] > 0).sum(axis=0)]) for g, _, _ in GROUPS)
    (ring / 'ring20_counts_summary.json').write_text(json.dumps(dict(site_master_sha256=digest, dated_sites=len(dated), undated_sites=len(undated),
                                                                      excluded_sites=len(excluded), flow=flow, rows_with_a_site_in_band=tot), indent=1))
    log('done; rows with at least one site in the first band (0-0.5 km): all', tot['a'][0], 'large', tot['l'][0], 'hyperscale', tot['h'][0], 'hyperscaler-owned', tot['s'][0])


if __name__ == '__main__':
    main(Path(sys.argv[1]), Path(sys.argv[2]))
