"""Distance from every cell to the nearest site of each large-site type that has a recorded opening year through 2025
(added 25 November 2026; Supplementary Note N4: comparison cells in the neighbourhood of the sites, the rule of Table N4-C1
of the ten-state analysis, and the list of states for the leave-one-state-out tasks).

Sites: the national site master after the overrides and exclusions of this run, with usable coordinates and a recorded
opening year of 2025 or earlier (the dated sites of map_types.map_cells, restricted to those operating within the panel).
Types: the flags of map_types.classify (L40SQ, HYP40SQ, COLO40SQ, HSO40SQ, NHO40SQ, and the capacity-only definitions L40
and HRAW40). Distances run from the cell centre (cell_lat, cell_lon) to the site coordinates, in km; a cell with no site of
the type within MAX_KM (20 km) gets an empty distance.

usage: python local_cells.py <run dir> <output dir>          writes <output dir>/local_cells.csv (grid_id, d_<type>_km ...)
       python local_cells.py <run dir> --states <SPEC>       prints the states that have treated cells of SPEC in the panel
                                                             (type-pure rule and the panel rules of map_types.main), space-separated
Runs under Python 3.6 with pandas 1.1 and under current versions (local test)."""
import json
import sys
from pathlib import Path

import numpy as np
import pandas as pd

sys.path.insert(0, str(Path(__file__).resolve().parent))
import map_types as mt  # noqa: E402

TYPES = ['L40SQ', 'HYP40SQ', 'COLO40SQ', 'HSO40SQ', 'NHO40SQ', 'L40', 'HRAW40']
MAX_KM = 20.0


def dated_sites(site, cfg, bundle):
    x = mt.classify(mt.apply_overrides(site, cfg, bundle))
    x = mt.apply_exclusions(x, cfg, bundle)
    x['lat'] = pd.to_numeric(x.site_lat_for_exposure, errors='coerce')
    x['lon'] = pd.to_numeric(x.site_lon_for_exposure, errors='coerce')
    x['year'] = pd.to_numeric(x.first_operational_year, errors='coerce')
    usable = x.usable_for_distance_exposure.eq(1) & x.lat.between(-90, 90) & x.lon.between(-180, 180)
    return x[usable & x.year.notna() & x.year.le(2025) & ~x.excluded].copy().reset_index(drop=True)


def distances(cells, dated):
    points = np.radians(cells[['cell_lat', 'cell_lon']].values)
    out = pd.DataFrame({'grid_id': cells.grid_id.values})
    for t in TYPES:
        a = dated[dated['flag_' + t]].reset_index(drop=True)
        d = np.full(len(cells), np.nan)
        if len(a):
            tr = mt.tree(a)
            for start in range(0, len(cells), 50000):
                d[start:start + 50000] = tr.query(points[start:start + 50000], k=1)[0][:, 0] * mt.EARTH
        d[d > MAX_KM] = np.nan
        out['d_' + t.lower() + '_km'] = d
    return out


def treated_states(run, spec):
    """States with treated cells of `spec` under the rules of map_types.main and the type-pure rule of panel_rc.do."""
    base = 'L40' if spec in ('L40', 'HRAW40') else 'L40SQ'
    m = pd.read_csv(run / 'prep' / 'mapping.csv', low_memory=False)
    c = pd.read_csv(run / 'prep' / 'grid_11_grid005_cells.csv', usecols=['grid_id', 'state'])
    m = m.merge(c, on='grid_id', how='left', validate='one_to_one')
    ok = m.nearest_dated_distance_km.le(30) & m.undated_within_2km.ne(1) & m.excluded_within_veto.ne(1)
    if 'undated_large_within_radius' in m:
        ok &= m.undated_large_within_radius.ne(1)
    g = m['g_' + spec]
    treated = ok & g.between(2006, 2025) & (g == m['g_' + base])
    return sorted(m.state[treated].dropna().unique())


def main(argv):
    run = Path(argv[1])
    if argv[2] == '--states':
        print(' '.join(treated_states(run, argv[3])))
        return
    out = Path(argv[2])
    cfg = json.loads((run / 'code' / 'design.json').read_text())
    master = Path(cfg['site_master'])
    assert master.is_file(), 'site master missing: ' + str(master)
    cells = pd.read_csv(run / 'prep' / 'grid_11_grid005_cells.csv')
    assert cells.grid_id.is_unique
    dated = dated_sites(pd.read_csv(master, low_memory=False), cfg, run / 'code')
    d = distances(cells, dated)
    out.mkdir(parents=True, exist_ok=True)
    d.to_csv(out / 'local_cells.csv', index=False)
    print('dated sites operating by 2025:', len(dated), '; cells:', len(d), flush=True)
    for t in TYPES:
        v = d['d_' + t.lower() + '_km']
        print('   %-9s sites %4d   cells within 1 km %6d   1-2 km %6d   2-5 km %7d' % (t, int(dated['flag_' + t].sum()), int((v <= 1).sum()),
              int(((v > 1) & (v <= 2)).sum()), int(((v > 2) & (v <= 5)).sum())), flush=True)


if __name__ == '__main__':
    main(sys.argv)
