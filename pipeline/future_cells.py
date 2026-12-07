"""Comparison cells near FUTURE large data-centre sites (added 23 November 2026; a comparison
group made only of cells that are also chosen for a large data centre, as an answer to site selection).

A future site is a site of the national site master with no data centre operating by the end of 2025:
  planned              site_status_primary = planned and no first operational year
  under_construction   site_status_primary = under_construction and no first operational year
  opens_after_2025     first operational year after 2025
  audit_not_operating  the recorded opening year was removed by the site audit because no building was operating by
                       the end of 2025 (override group AUDIT_NOT_OPERATING, year_corrected = NONE)
Undated operational sites, sites removed by the exclusion rules (crypto mines and the like) and sites without usable
coordinates are not used. Size and type are the flags of map_types.classify after the overrides: the manuscript's rule
(at least 40 MW and 100,000 square feet; for a future site these are the planned capacity and floor area) and the same
HYPERSCALE / COLOCATION / hyperscaler-owned definitions as the type clocks. The coordinates of the future sites have
not been audited (the audit of 22 November covered the operating trigger sites only).

For every type (L40SQ, HYP40SQ, COLO40SQ, HSO40SQ, NHO40SQ) a cell whose centre lies within target_radius_km (1 km) of
a future site of that type gets fs_<type> = 1. Whether such a cell becomes a comparison cell is decided in panel_rc.do
(CONTROL_GROUP=future): a cell with its own large opening by 2025 stays a treated cell.

usage: python future_cells.py <run dir> <output dir>
writes <output dir>/future_site_cells.csv  one row per flagged cell: grid_id, fs_l40sq, fs_hyp40sq, fs_colo40sq,
                                            fs_hso40sq, fs_nho40sq, n_future_sites, nearest_future_site, nearest_future_km
       <output dir>/future_sites.csv       one row per future large site: kind, type flags, size, cells within 1 km
Runs under Python 3.6 with pandas 1.1 and under current versions (local test)."""
import hashlib
import json
import sys
from pathlib import Path

import numpy as np
import pandas as pd

sys.path.insert(0, str(Path(__file__).resolve().parent))
import map_types as mt  # noqa: E402

TYPES = ['L40SQ', 'HYP40SQ', 'COLO40SQ', 'HSO40SQ', 'NHO40SQ']
KINDS = ['planned', 'under_construction', 'opens_after_2025', 'audit_not_operating']


def future_sites(site, cfg, bundle):
    """The future large sites (after overrides and exclusions) and the classified inventory they come from."""
    x = mt.classify(mt.apply_overrides(site, cfg, bundle))
    x = mt.apply_exclusions(x, cfg, bundle)
    x['lat'] = pd.to_numeric(x.site_lat_for_exposure, errors='coerce')
    x['lon'] = pd.to_numeric(x.site_lon_for_exposure, errors='coerce')
    x['year'] = pd.to_numeric(x.first_operational_year, errors='coerce')
    usable = x.usable_for_distance_exposure.eq(1) & x.lat.between(-90, 90) & x.lon.between(-180, 180)
    if 'site_status_primary' in x:
        status = x['site_status_primary'].fillna('').astype(str).str.strip().str.lower()
    else:
        status = pd.Series('', index=x.index, dtype=object)
    undated = pd.to_numeric(x.undated_operational_site, errors='coerce').eq(1)
    no_year = x.year.isna() & ~undated
    kind = pd.Series('', index=x.index, dtype=object)
    kind = kind.mask(no_year & status.eq('planned'), 'planned')
    kind = kind.mask(no_year & status.eq('under_construction'), 'under_construction')
    kind = kind.mask(no_year & x.override_group.eq('AUDIT_NOT_OPERATING') & x.year_before_override.notna(), 'audit_not_operating')
    kind = kind.mask(x.year.gt(2025), 'opens_after_2025')
    allowed = (cfg.get('future_sites') or {}).get('kinds', KINDS)
    unknown = sorted(set(allowed) - set(KINDS))
    assert not unknown, 'unknown future-site kinds in design.json: %s' % unknown
    x['future_kind'] = kind
    keep = usable & ~x.excluded & kind.isin(allowed) & x.flag_L40SQ
    return x[keep].copy().reset_index(drop=True), x


def flag_cells(cells, fut, radius_km):
    """fs_<type> flags of the cells and, per future site, the number of cells within the radius."""
    n_cells = len(cells)
    flags = dict((t, np.zeros(n_cells, dtype='int8')) for t in TYPES)
    n_sites = np.zeros(n_cells, dtype='int32')
    nearest = np.full(n_cells, '', dtype=object)
    nearest_km = np.full(n_cells, np.nan)
    site_cells = np.zeros(len(fut), dtype=int)
    if len(fut):
        points = np.radians(cells[['cell_lat', 'cell_lon']].values)
        tflag = dict((t, fut['flag_' + t].values.astype(bool)) for t in TYPES)
        ids_of = fut.site_id.astype(str).values
        tr = mt.tree(fut)
        for start in range(0, n_cells, 50000):
            ids, dist = tr.query_radius(points[start:start + 50000], r=radius_km / mt.EARTH, return_distance=True)
            for j, (ix, dd) in enumerate(zip(ids, dist)):
                if not len(ix):
                    continue
                pos = start + j
                n_sites[pos] = len(ix)
                k = int(np.argmin(dd))
                nearest[pos] = ids_of[ix[k]]
                nearest_km[pos] = float(dd[k] * mt.EARTH)
                site_cells[ix] += 1
                for t in TYPES:
                    if tflag[t][ix].any():
                        flags[t][pos] = 1
    out = pd.DataFrame({'grid_id': cells.grid_id.values})
    for t in TYPES:
        out['fs_' + t.lower()] = flags[t]
    out['n_future_sites'] = n_sites
    out['nearest_future_site'] = nearest
    out['nearest_future_km'] = nearest_km
    return out, site_cells


def main(run, out):
    cfg = json.loads((run / 'code' / 'design.json').read_text())
    master = Path(cfg['site_master'])
    assert master.is_file(), 'site master missing: ' + str(master)
    digest = hashlib.sha256(master.read_bytes()).hexdigest()
    if cfg.get('site_master_sha256'):
        assert digest == cfg['site_master_sha256'], 'site master changed: ' + digest
    cells = pd.read_csv(run / 'prep' / 'grid_11_grid005_cells.csv')
    assert cells.grid_id.is_unique
    site = pd.read_csv(master, low_memory=False)
    fut, inventory = future_sites(site, cfg, run / 'code')
    radius = mt.target_radius(run, cfg)   # the run's radius (file <run>/target_radius_km), else design.json
    m, site_cells = flag_cells(cells, fut, radius)
    out.mkdir(parents=True, exist_ok=True)
    m = m[m.fs_l40sq.eq(1)].copy()
    m.to_csv(out / 'future_site_cells.csv', index=False)
    rows = []
    for k, (_, r) in enumerate(fut.iterrows()):
        rows.append(dict(site_id=r.site_id, state=r.get('state', ''), city=r.get('city', ''), operator=r.get('site_operator_primary', ''),
                         future_kind=r.future_kind, site_status_primary=r.get('site_status_primary', ''), category_checked=r.category_checked,
                         is_hyperscaler_owned=r.get('is_hyperscaler_owned', ''), mw=r.power_capacity_mw_total, sqft=r.facility_size_sqft_total,
                         recorded_year_before_override=r.year_before_override, year_after_override=r.year,
                         flag_HYP40SQ=bool(r.flag_HYP40SQ), flag_COLO40SQ=bool(r.flag_COLO40SQ), flag_HSO40SQ=bool(r.flag_HSO40SQ),
                         flag_NHO40SQ=bool(r.flag_NHO40SQ), lat=r.lat, lon=r.lon, cells_within_1km=int(site_cells[k])))
    cols = ['site_id', 'state', 'city', 'operator', 'future_kind', 'site_status_primary', 'category_checked', 'is_hyperscaler_owned', 'mw', 'sqft',
            'recorded_year_before_override', 'year_after_override', 'flag_HYP40SQ', 'flag_COLO40SQ', 'flag_HSO40SQ', 'flag_NHO40SQ', 'lat', 'lon',
            'cells_within_1km']
    sites = pd.DataFrame(rows, columns=cols)
    sites.to_csv(out / 'future_sites.csv', index=False)
    print('future large sites (no data centre operating by the end of 2025):', len(sites),
          '; with cells within', radius, 'km:', int((sites.cells_within_1km > 0).sum()), flush=True)
    if len(sites):
        print('  by kind:', sites.future_kind.value_counts().to_dict(), flush=True)
    print('  cells within %g km of a future large site, before the panel rules (cells of the run: %d):' % (radius, len(cells)), flush=True)
    for t in TYPES:
        n_t = int(fut['flag_' + t].sum()) if len(fut) else 0
        print('   %-9s sites %4d   cells %6d' % (t, n_t, int(m['fs_' + t.lower()].sum())), flush=True)


if __name__ == '__main__':
    main(Path(sys.argv[1]), Path(sys.argv[2]))
