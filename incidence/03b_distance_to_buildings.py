"""Step 3b of the incidence figure (new Fig. 4a): distance from each home to the nearest data-centre BUILDING.

County setbacks are measured from the data-centre building (or its lot line) to the residential lot line or dwelling.
The site master has one point per site, so this step uses the building-level coordinates of the Aterio inventory
(export of 20 October 2026): every building with stage Active whose activation date is not after 2025 (buildings with
no activation date are kept). For the homes within 1 km of a large operating site of the twenty states (site set of
step 2), it computes
   d_point     distance to the site point of the master (step 2 and 3)
   d_centre    distance to the nearest Aterio building point (the centre of the building)
   d_wall      d_centre less the radius of a circle with the building's floor area (TOT_FACILITY_SPACE_SQFT, treated as
               a single storey, which makes the building as wide as it can be); buildings without a floor area use the
               median radius; never below zero
and counts the homes within 200, 300, 400, 500 and 1,000 feet under each measure. Sites of the master with no Aterio
building within 600 m are listed and their homes keep d_point for d_centre and d_wall (flagged).

usage: python 03b_distance_to_buildings.py     (after step 2)
environment: ATERIO_FILE; DC_INCIDENCE_DIR (folder of the steps' files, default: this folder)
writes homes_setback_coverage.csv, homes_wall_distance_profile.csv, step3b_summary.json"""
import json
import os
from pathlib import Path
import numpy as np
import pandas as pd
from sklearn.neighbors import BallTree

HERE = Path(os.environ.get('DC_INCIDENCE_DIR', Path(__file__).resolve().parent))
ATERIO = Path(os.environ['ATERIO_FILE'])     # building-level export of the Aterio inventory (licensed)
EARTH = 6371.0088
FT = 0.3048
STATES20 = ['AZ', 'CA', 'GA', 'NC', 'OH', 'OR', 'TN', 'TX', 'VA', 'WA', 'IL', 'NV', 'NY', 'NJ', 'PA', 'IA', 'UT', 'MD', 'OK', 'IN']
SETBACKS_FT = [200, 300, 400, 500, 1000]

def main():
    p = pd.read_parquet(HERE / 'properties_near_large_sites.parquet', columns=['CLIP', 'PROPERTY INDICATOR CODE', 'lat', 'lon', 'FIPS CODE'])
    p = p.drop_duplicates('CLIP')
    homes = p[p['PROPERTY INDICATOR CODE'].isin(['10', '11'])].reset_index(drop=True)
    sites = pd.read_csv(HERE / 'sites_used.csv')
    a = pd.read_csv(ATERIO, low_memory=False)
    a = a[a.LOCATION_LATITUDE.notna() & a.LOCATION_LONGITUDE.notna() & a.DATA_CENTER_STAGE.eq('Active')].copy()
    act = pd.to_datetime(a.DATA_CENTER_ACTIVATION_DATE, errors='coerce')
    a = a[act.isna() | (act <= pd.Timestamp('2025-12-31'))].copy()
    sq = pd.to_numeric(a.TOT_FACILITY_SPACE_SQFT, errors='coerce')
    a['radius_m'] = np.sqrt(sq.where(sq > 0) * 0.09290304 / np.pi)
    med_r = float(a.radius_m.median())
    a['radius_missing'] = a.radius_m.isna()
    a['radius_m'] = a.radius_m.fillna(med_r)
    bt = BallTree(np.radians(a[['LOCATION_LATITUDE', 'LOCATION_LONGITUDE']].values), metric='haversine')
    rows = []; prof = []; summ = dict(aterio_active_buildings_used=len(a), aterio_buildings_without_floor_area=int(a.radius_missing.sum()),
                                      median_building_radius_m=round(med_r, 1), radius_quartiles_m=[round(float(a.radius_m.quantile(q)), 1) for q in (.25, .75)])
    hl = np.radians(homes[['lat', 'lon']].values)
    for name in ('operating_large', 'operating_hyp', 'operating_hso'):
        ss = sites[(sites.site_set == name) & sites.usps.isin(STATES20)].reset_index(drop=True)
        st = BallTree(np.radians(ss[['lat', 'lon']].values), metric='haversine')
        d, i = st.query(hl, k=1)
        d_point = d[:, 0] * EARTH * 1000.0
        keep = d_point <= 1000.0
        h = homes[keep].copy(); h['d_point'] = d_point[keep]; h['site_id'] = ss.site_id.values[i[keep, 0]]
        # sites with an Aterio building within 600 m
        sd, _ = bt.query(np.radians(ss[['lat', 'lon']].values), k=1)
        ss['aterio_building_m'] = sd[:, 0] * EARTH * 1000.0
        covered = set(ss.site_id[ss.aterio_building_m <= 600])
        # nearest buildings: the wall distance needs the minimum of (distance - radius), so look at the 8 nearest buildings
        k = min(8, len(a))
        dd, ii = bt.query(np.radians(h[['lat', 'lon']].values), k=k)
        dd = dd * EARTH * 1000.0
        d_centre = dd[:, 0]
        d_wall = np.maximum(0.0, (dd - a.radius_m.values[ii]).min(axis=1))
        has = h.site_id.isin(covered).values
        h['d_centre'] = np.where(has, d_centre, h.d_point.values)
        h['d_wall'] = np.where(has, d_wall, h.d_point.values)
        h['site_has_aterio_building'] = has
        n = len(h)
        for measure in ('d_point', 'd_centre', 'd_wall'):
            row = dict(site_set=name, measure=measure, sites=len(ss), sites_with_aterio_building_within_600m=len(covered), homes_within_1km_of_site_point=n,
                       homes_at_sites_without_aterio_building=int((~has).sum()))
            for ft in SETBACKS_FT:
                c = int((h[measure] <= ft * FT).sum())
                row['within_%d_ft' % ft] = c; row['share_within_%d_ft' % ft] = round(100.0 * c / n, 2) if n else None
            rows.append(row)
        for m in np.arange(25, 1001, 25):
            prof.append(dict(site_set=name, within_m=int(m), homes_point=int((h.d_point <= m).sum()), homes_centre=int((h.d_centre <= m).sum()), homes_wall=int((h.d_wall <= m).sum())))
        summ[name] = dict(homes=n, median_d_point=round(float(h.d_point.median()), 0), median_d_centre=round(float(h.d_centre.median()), 0), median_d_wall=round(float(h.d_wall.median()), 0),
                          sites=len(ss), sites_with_aterio_building_within_600m=len(covered))
    out = pd.DataFrame(rows); out.to_csv(HERE / 'homes_setback_coverage.csv', index=False)
    pd.DataFrame(prof).to_csv(HERE / 'homes_wall_distance_profile.csv', index=False)
    (HERE / 'step3b_summary.json').write_text(json.dumps(summ, indent=1))
    pd.set_option('display.width', 250)
    print(json.dumps(summ, indent=1)); print(out.to_string(index=False))

if __name__ == '__main__':
    main()
