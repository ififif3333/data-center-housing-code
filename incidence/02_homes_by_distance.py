"""Step 2 of the incidence figure (new Fig. 4): homes of the tax roll by distance to large data-centre sites.

Inputs: properties_near_sites.parquet (step 1: every property of the CoreLogic property file within about 2 km of a
site of the site master), the site master with the audited corrections and exclusions of the analysis package, and
the future (planned / under-construction) large sites of future_cells.py.

Site sets (all after exclusions and overrides; 'large' = at least 40 MW and 100,000 square feet, the L40SQ rule):
  operating_large   first operation by 2025
  operating_hyp     operating_large, inventory category HYPERSCALE (the headline treatment)
  operating_hso     operating_large, hyperscaler-owned
  future_large      no data centre operating by the end of 2025 (planned, under construction, opening after 2025, or
                    found not operating in the site audit); future_hyp / future_hso the same split
Property types (PROPERTY INDICATOR CODE of the tax roll): home = 10 single-family residence or 11 condominium;
small_multifamily = 21 (duplex to fourplex); apartment = 22 (parcel count and dwelling units).
Distance: from the parcel coordinates to the coordinates of the NEAREST site of the set (a point, usually the campus
address or centre, not the property line or the building wall; see the note printed with the results).

usage: python 02_homes_by_distance.py
environment: SITE_MASTER, PIPELINE_DIR; DC_INCIDENCE_DIR (folder of the steps' files, default: this folder)
writes homes_by_distance_band.csv, homes_by_site.csv, homes_by_county.csv, sites_used.csv, step2_summary.json"""
import json, os, sys
from pathlib import Path
import numpy as np
import pandas as pd
import pyarrow.parquet as pq
from sklearn.neighbors import BallTree

HERE = Path(os.environ.get('DC_INCIDENCE_DIR', Path(__file__).resolve().parent))
BUNDLE = Path(os.environ['PIPELINE_DIR'])
MASTER = Path(os.environ['SITE_MASTER'])
EARTH = 6371.0088
FT = 0.3048
BANDS = [('300 ft', 300 * FT), ('400 ft', 400 * FT), ('500 ft', 500 * FT), ('1,000 ft', 1000 * FT), ('0.5 km', 500.0), ('1 km', 1000.0),
         ('1 mile', 1609.344), ('2 km', 2000.0)]
STATES20 = ['AZ', 'CA', 'GA', 'NC', 'OH', 'OR', 'TN', 'TX', 'VA', 'WA', 'IL', 'NV', 'NY', 'NJ', 'PA', 'IA', 'UT', 'MD', 'OK', 'IN']
NAME2USPS = {'Alabama': 'AL', 'Alaska': 'AK', 'Arizona': 'AZ', 'Arkansas': 'AR', 'California': 'CA', 'Colorado': 'CO', 'Connecticut': 'CT',
             'Delaware': 'DE', 'District of Columbia': 'DC', 'Florida': 'FL', 'Georgia': 'GA', 'Hawaii': 'HI', 'Idaho': 'ID', 'Illinois': 'IL',
             'Indiana': 'IN', 'Iowa': 'IA', 'Kansas': 'KS', 'Kentucky': 'KY', 'Louisiana': 'LA', 'Maine': 'ME', 'Maryland': 'MD',
             'Massachusetts': 'MA', 'Michigan': 'MI', 'Minnesota': 'MN', 'Mississippi': 'MS', 'Missouri': 'MO', 'Montana': 'MT', 'Nebraska': 'NE',
             'Nevada': 'NV', 'New Hampshire': 'NH', 'New Jersey': 'NJ', 'New Mexico': 'NM', 'New York': 'NY', 'North Carolina': 'NC',
             'North Dakota': 'ND', 'Ohio': 'OH', 'Oklahoma': 'OK', 'Oregon': 'OR', 'Pennsylvania': 'PA', 'Rhode Island': 'RI',
             'South Carolina': 'SC', 'South Dakota': 'SD', 'Tennessee': 'TN', 'Texas': 'TX', 'Utah': 'UT', 'Vermont': 'VT', 'Virginia': 'VA',
             'Washington': 'WA', 'West Virginia': 'WV', 'Wisconsin': 'WI', 'Wyoming': 'WY', 'Puerto Rico': 'PR'}

def load_sites():
    sys.path.insert(0, str(BUNDLE))
    import map_types as mt, future_cells as fc
    cfg = json.loads((BUNDLE / 'design.json').read_text())
    site = pd.read_csv(MASTER, low_memory=False)
    fut, x = fc.future_sites(site, cfg, BUNDLE)          # x: classified inventory after overrides and exclusions, with lat/lon/year
    usable = x.usable_for_distance_exposure.eq(1) & x.lat.between(-90, 90) & x.lon.between(-180, 180)
    op = x[usable & ~x.excluded & x.year.notna() & x.year.le(2025) & x.flag_L40SQ].copy()
    op['future_kind'] = ''
    sets = {'operating_large': op, 'operating_hyp': op[op.flag_HYP40SQ], 'operating_hso': op[op.flag_HSO40SQ],
            'future_large': fut, 'future_hyp': fut[fut.flag_HYP40SQ], 'future_hso': fut[fut.flag_HSO40SQ]}
    out = {}
    for k, v in sets.items():
        v = v.copy()
        v['usps'] = v.state.map(NAME2USPS)
        assert v.usps.notna().all(), v.state[v.usps.isna()].unique()
        out[k] = v.reset_index(drop=True)
    return out

def nearest(sites, lat, lon):
    tree = BallTree(np.radians(sites[['lat', 'lon']].values), metric='haversine')
    d, i = tree.query(np.radians(np.column_stack([lat, lon])), k=1)
    return d[:, 0] * EARTH * 1000.0, i[:, 0]

def main():
    sets = load_sites()
    # the step-1 extract holds every property near ANY site of the master (about 13 million rows); keep the properties within
    # 2.05 km of a large operating or future site, all property types and all columns, for this step and for step 3
    union = pd.concat([sets['operating_large'], sets['future_large']]).drop_duplicates('site_id')
    tree = BallTree(np.radians(union[['lat', 'lon']].values), metric='haversine')
    pf = pq.ParquetFile(HERE / 'properties_near_sites.parquet')
    parts = []; n_extract = 0
    for rg in range(pf.num_row_groups):
        t = pf.read_row_group(rg).to_pandas()
        n_extract += len(t)
        dd, _ = tree.query(np.radians(t[['lat', 'lon']].values), k=1)
        parts.append(t[dd[:, 0] * EARTH * 1000.0 <= 2050.0])
    p = pd.concat(parts, ignore_index=True); del parts
    p.to_parquet(HERE / 'properties_near_large_sites.parquet', index=False)
    print('properties in the step-1 extract:', n_extract, '; within 2.05 km of a large operating or future site:', len(p), flush=True)
    n_all = len(p)
    kind = p['PROPERTY INDICATOR CODE'].map({'10': 'home', '11': 'home', '21': 'small_multifamily', '22': 'apartment'})
    p = p[kind.notna()].copy(); p['kind'] = kind[kind.notna()].values
    p['ptype'] = p['PROPERTY INDICATOR CODE'].map({'10': 'single_family', '11': 'condominium', '21': 'small_multifamily', '22': 'apartment'})
    dup = int(p.CLIP.duplicated().sum())
    p = p.drop_duplicates('CLIP')
    p['units'] = pd.to_numeric(p['TOTAL NUMBER OF UNITS - ALL BUILDINGS'], errors='coerce')
    p['value'] = pd.to_numeric(p['MARKET TOTAL VALUE'], errors='coerce')
    p['county'] = p['FIPS CODE'].str.zfill(5)
    pd.concat([v.assign(site_set=k)[['site_set', 'site_id', 'usps', 'city', 'site_operator_primary', 'future_kind', 'category_checked',
                                     'is_hyperscaler_owned', 'year', 'power_capacity_mw_total', 'facility_size_sqft_total', 'lat', 'lon']]
               for k, v in sets.items()]).to_csv(HERE / 'sites_used.csv', index=False)
    band_rows = []; site_rows = []; county_rows = []
    lat = p.lat.values; lon = p.lon.values
    for name, sites in sets.items():
        for region, ss in (('20 states', sites[sites.usps.isin(STATES20)]), ('United States', sites)):
            ss = ss.reset_index(drop=True)
            if not len(ss):
                continue
            d, i = nearest(ss, lat, lon)
            near = d <= 2000.0
            q = p[near].copy(); q['d'] = d[near]; q['site_id'] = ss.site_id.values[i[near]]
            for ptype, sub in [('home (single-family + condominium)', q[q.kind.eq('home')]), ('single_family', q[q.ptype.eq('single_family')]),
                               ('condominium', q[q.ptype.eq('condominium')]), ('small_multifamily parcels', q[q.kind.eq('small_multifamily')]),
                               ('apartment parcels', q[q.kind.eq('apartment')])]:
                row = dict(site_set=name, region=region, sites=len(ss), property_type=ptype)
                for lab, m in BANDS:
                    row['within ' + lab] = int((sub.d <= m).sum())
                band_rows.append(row)
            if region == '20 states':
                h = q[q.kind.eq('home')]
                g = h.groupby('site_id').agg(homes_300ft=('d', lambda s: int((s <= 300 * FT).sum())), homes_500ft=('d', lambda s: int((s <= 500 * FT).sum())),
                                             homes_1000ft=('d', lambda s: int((s <= 1000 * FT).sum())), homes_500m=('d', lambda s: int((s <= 500).sum())),
                                             homes_1km=('d', lambda s: int((s <= 1000).sum())), nearest_home_m=('d', 'min')).reset_index()
                g = ss[['site_id', 'usps', 'city', 'site_operator_primary', 'future_kind', 'category_checked', 'year', 'power_capacity_mw_total']].merge(g, on='site_id', how='left')
                for c in ('homes_300ft', 'homes_500ft', 'homes_1000ft', 'homes_500m', 'homes_1km'):
                    g[c] = g[c].fillna(0).astype(int)
                g.insert(0, 'site_set', name); site_rows.append(g)
                h1 = h[h.d <= 1000]
                c = h1.groupby('county').agg(homes_1km=('CLIP', 'size'), homes_1km_market_value_reported=('value', lambda s: int(s.notna().sum())),
                                             median_market_value=('value', 'median'), sites=('site_id', 'nunique')).reset_index()
                c.insert(0, 'site_set', name); county_rows.append(c)
    bands = pd.DataFrame(band_rows); bands.to_csv(HERE / 'homes_by_distance_band.csv', index=False)
    pd.concat(site_rows).to_csv(HERE / 'homes_by_site.csv', index=False)
    pd.concat(county_rows).to_csv(HERE / 'homes_by_county.csv', index=False)
    summary = dict(properties_in_step1_extract=n_extract, properties_near_large_sites=n_all, residential_records=len(p), duplicate_clip_dropped=dup,
                   coord_source=p.coord_source.value_counts().to_dict(), sites=dict((k, dict(united_states=len(v), twenty_states=int(v.usps.isin(STATES20).sum()))) for k, v in sets.items()))
    (HERE / 'step2_summary.json').write_text(json.dumps(summary, indent=1))
    print(json.dumps(summary, indent=1))
    pd.set_option('display.width', 250)
    show = bands[bands.property_type.str.startswith('home')]
    print(show.to_string(index=False))
    print('\nNote: distances run from the parcel point to the site point of the inventory. A campus covers tens of hectares, so the number of homes within\n'
          'a few hundred feet of the site POINT understates the number within that distance of the property line or the building.')

if __name__ == '__main__':
    main()
