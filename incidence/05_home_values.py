"""Step 5 of the incidence figure (new Fig. 4): value of the homes within 1 km of large sites, from the tax roll.

For the homes (single-family and condominium records of the CoreLogic property file) within 1 km of the nearest site of
each site set of step 2, in the twenty states:
   value_market      MARKET TOTAL VALUE of the roll (missing in California and for a few other records)
   value_calc        CALCULATED TOTAL VALUE (the vendor's field: market value where the county reports one, otherwise the
                     assessed or appraised value; in California this is the Proposition 13 assessed value, below market)
   value_used        value_market where reported and positive, otherwise value_calc where positive
Outputs the number of homes, the homes with a value, medians and totals, by site set, and by county for the operating
sets. No price estimate enters this file; the loss in the manuscript is (estimate) x (total value) computed in the text.

usage: python 05_home_values.py   (after step 2)
environment: DC_INCIDENCE_DIR (folder of the steps' files, default: this folder)
writes home_values_by_set.csv, home_values_by_county.csv, step5_summary.json"""
import json
import os
from pathlib import Path
import numpy as np
import pandas as pd
from sklearn.neighbors import BallTree

HERE = Path(os.environ.get('DC_INCIDENCE_DIR', Path(__file__).resolve().parent))
EARTH = 6371.0088
STATES20 = ['AZ', 'CA', 'GA', 'NC', 'OH', 'OR', 'TN', 'TX', 'VA', 'WA', 'IL', 'NV', 'NY', 'NJ', 'PA', 'IA', 'UT', 'MD', 'OK', 'IN']

def main():
    cols = ['CLIP', 'FIPS CODE', 'PROPERTY INDICATOR CODE', 'SITUS STATE', 'CALCULATED TOTAL VALUE', 'CALCULATED TOTAL VALUE SOURCE CODE',
            'ASSESSED TOTAL VALUE', 'MARKET TOTAL VALUE', 'APPRAISED TOTAL VALUE', 'TAX YEAR', 'ASSESSED YEAR', 'OWNER OCCUPANCY CODE', 'lat', 'lon']
    p = pd.read_parquet(HERE / 'properties_near_large_sites.parquet', columns=cols).drop_duplicates('CLIP')
    p = p[p['PROPERTY INDICATOR CODE'].isin(['10', '11'])].reset_index(drop=True)
    for c in ('CALCULATED TOTAL VALUE', 'ASSESSED TOTAL VALUE', 'MARKET TOTAL VALUE', 'APPRAISED TOTAL VALUE'):
        p[c] = pd.to_numeric(p[c], errors='coerce')
    p['value_market'] = p['MARKET TOTAL VALUE'].where(p['MARKET TOTAL VALUE'] > 0)
    p['value_calc'] = p['CALCULATED TOTAL VALUE'].where(p['CALCULATED TOTAL VALUE'] > 0)
    p['value_used'] = p.value_market.fillna(p.value_calc)
    p['county'] = p['FIPS CODE'].astype(str).str.zfill(5)
    sites = pd.read_csv(HERE / 'sites_used.csv')
    hl = np.radians(p[['lat', 'lon']].values)
    rows = []; crow = []; summ = {}
    for name in ('operating_large', 'operating_hyp', 'operating_hso', 'future_large', 'future_hyp', 'future_hso'):
        ss = sites[(sites.site_set == name) & sites.usps.isin(STATES20)].reset_index(drop=True)
        d, i = BallTree(np.radians(ss[['lat', 'lon']].values), metric='haversine').query(hl, k=1)
        keep = d[:, 0] * EARTH * 1000.0 <= 1000.0
        h = p[keep].copy(); h['site_id'] = ss.site_id.values[i[keep, 0]]
        r = dict(site_set=name, sites=len(ss), homes_1km=len(h), homes_with_market_value=int(h.value_market.notna().sum()),
                 homes_with_value_used=int(h.value_used.notna().sum()), median_market_value=float(h.value_market.median()),
                 median_value_used=float(h.value_used.median()), mean_value_used=float(h.value_used.mean()),
                 total_market_value=float(h.value_market.sum()), total_value_used=float(h.value_used.sum()),
                 homes_california=int(h.county.str.startswith('06').sum()),
                 tax_year_mode=str(h['TAX YEAR'].mode().iloc[0]) if h['TAX YEAR'].notna().any() else '')
        # the homes without any value get the median of the homes with a value in the same set (stated in the text when used)
        r['total_value_used_filled'] = r['total_value_used'] + (r['homes_1km'] - r['homes_with_value_used']) * r['median_value_used']
        rows.append(r); summ[name] = r
        g = h.groupby('county').agg(homes_1km=('CLIP', 'size'), homes_with_market_value=('value_market', lambda s: int(s.notna().sum())),
                                    median_market_value=('value_market', 'median'), median_value_used=('value_used', 'median'),
                                    total_value_used=('value_used', 'sum'), sites=('site_id', 'nunique')).reset_index()
        g.insert(0, 'site_set', name); crow.append(g)
    out = pd.DataFrame(rows); out.to_csv(HERE / 'home_values_by_set.csv', index=False)
    pd.concat(crow).to_csv(HERE / 'home_values_by_county.csv', index=False)
    (HERE / 'step5_summary.json').write_text(json.dumps(summ, indent=1))
    pd.set_option('display.width', 250); pd.set_option('display.max_columns', 30)
    print(out.T.to_string())
    print(p['CALCULATED TOTAL VALUE SOURCE CODE'].value_counts(dropna=False).to_string())
    print(p['TAX YEAR'].value_counts(dropna=False).head(6).to_string())

if __name__ == '__main__':
    main()
