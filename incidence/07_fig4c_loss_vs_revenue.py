"""Step 7 of the incidence figure (Fig. 4c): the one-time loss of the homes within 1 km of operating large hyperscale sites
against one year of data-center revenue to local governments, for the places with a published revenue figure.

Places and revenue figures: fig4c_county_revenue.csv (entered by hand from public documents and news reports quoting officials;
every figure was read on the page, see its columns source / url / quote / checked). kind = county: the homes of that county;
kind = city: the homes whose nearest operating large hyperscale site is in that city (the revenue goes to the city or school
district of the site; some of these homes lie across the city line); kind = operator: the homes whose nearest
operating large hyperscale site belongs to that operator, in the counties listed (separated by ';'), for a revenue figure that a
company publishes for its own sites.

Homes: single-family and condominium records of the tax roll within 1 km of an operating large hyperscale site (step 5).
Value: homes x the median price of the homes whose last recorded sale was in 2021-2025 (sale amount above $20,000). Tax-roll
values are not comparable across states (California, Nevada and Oregon assess below market value), so the roll median is
only reported next to it; in Virginia the two agree.
Loss: value x the two main estimates of years 1-5, read from the run (grid design and individual sales: -4.87% and -10.91%).
Ratio: loss / annual revenue, low = low loss over high revenue, high = high loss over low revenue.

usage: python 07_fig4c_loss_vs_revenue.py     (after step 5)
environment: DC_RUN_1KM; DC_INCIDENCE_DIR (folder of the steps' files and of fig4c_county_revenue.csv, default: this folder)
writes fig4c_table.csv and fig4c_table.json"""
import csv, json, os
from pathlib import Path
import numpy as np, pandas as pd
from sklearn.neighbors import BallTree

HERE = Path(os.environ.get('DC_INCIDENCE_DIR', Path(__file__).resolve().parent))
RUN = Path(os.environ['DC_RUN_1KM'])
EARTH = 6371.0088
STATES20 = ['AZ', 'CA', 'GA', 'NC', 'OH', 'OR', 'TN', 'TX', 'VA', 'WA', 'IL', 'NV', 'NY', 'NJ', 'PA', 'IA', 'UT', 'MD', 'OK', 'IN']

def est(task):
    r = dict((x['window'], x) for x in csv.DictReader(open(RUN / task / 'aggregates.csv')))['years_1_5']
    return float(r['b'])

def main():
    lo, hi = est('PANEL_PAIR_HYP'), est('TXN_TWFE_HYP')
    assert (round(100 * lo, 2), round(100 * hi, 2)) == (-4.87, -10.91)
    cols = ['CLIP', 'FIPS CODE', 'PROPERTY INDICATOR CODE', 'CALCULATED TOTAL VALUE', 'MARKET TOTAL VALUE', 'SALE DATE', 'SALE AMOUNT', 'lat', 'lon']
    p = pd.read_parquet(HERE / 'properties_near_large_sites.parquet', columns=cols).drop_duplicates('CLIP')
    p = p[p['PROPERTY INDICATOR CODE'].isin(['10', '11'])].reset_index(drop=True)
    for c in ('CALCULATED TOTAL VALUE', 'MARKET TOTAL VALUE', 'SALE AMOUNT'): p[c] = pd.to_numeric(p[c], errors='coerce')
    mk = p['MARKET TOTAL VALUE'].where(p['MARKET TOTAL VALUE'] > 0); ca = p['CALCULATED TOTAL VALUE'].where(p['CALCULATED TOTAL VALUE'] > 0)
    p['value_roll'] = mk.fillna(ca); p['county'] = p['FIPS CODE'].astype(str).str.zfill(5)
    p['sale_year'] = pd.to_numeric(p['SALE DATE'].astype(str).str.replace(r'\.0$', '', regex=True).str[:4], errors='coerce')
    sites = pd.read_csv(HERE / 'sites_used.csv')
    ss = sites[(sites.site_set == 'operating_hyp') & sites.usps.isin(STATES20)].reset_index(drop=True)
    assert len(ss) == 59
    d, i = BallTree(np.radians(ss[['lat', 'lon']].values), metric='haversine').query(np.radians(p[['lat', 'lon']].values), k=1)
    keep = d[:, 0] * EARTH * 1000.0 <= 1000.0
    h = p[keep].copy(); h['site_city'] = ss.city.values[i[keep, 0]]; h['site_state'] = ss.usps.values[i[keep, 0]]
    h['site_operator'] = ss.site_operator_primary.values[i[keep, 0]]
    assert len(h) == 12892
    rev = pd.read_csv(HERE / 'fig4c_county_revenue.csv', dtype={'county': str}).fillna('')
    out = []
    for r in rev.itertuples():
        assert r.kind in ('county', 'city', 'operator'), r.kind
        x = h[h.county.isin([c.strip().zfill(5) for c in str(r.county).split(';')])]
        if r.kind == 'city': x = x[x.site_city == r.city]
        if r.kind == 'operator': x = x[x.site_operator == r.operator]
        s = x[x.sale_year.between(2021, 2025) & (x['SALE AMOUNT'] > 20000)]
        assert len(x) > 100 and len(s) >= 20, (r.key, len(x), len(s))
        price = float(s['SALE AMOUNT'].median()); value = len(x) * price
        row = dict(key=r.key, jurisdiction=r.jurisdiction, kind=r.kind, homes_1km=len(x), sales_2021_2025=len(s), median_sale_price=price,
                   median_roll_value=float(x.value_roll.median()), value_musd=value / 1e6, loss_low_musd=-lo * value / 1e6, loss_high_musd=-hi * value / 1e6,
                   revenue_low_musd=float(r.revenue_low_musd), revenue_high_musd=float(r.revenue_high_musd), revenue_year=r.year)
        row['ratio_low'] = row['loss_low_musd'] / row['revenue_high_musd']; row['ratio_high'] = row['loss_high_musd'] / row['revenue_low_musd']
        out.append(row)
    t = pd.DataFrame(out).sort_values('ratio_high').reset_index(drop=True)
    t.to_csv(HERE / 'fig4c_table.csv', index=False)
    (HERE / 'fig4c_table.json').write_text(json.dumps(dict(estimates=dict(grid=round(100 * lo, 2), sales=round(100 * hi, 2)), places=t.to_dict('records')), indent=1))
    pd.set_option('display.width', 250); pd.set_option('display.max_columns', 30)
    print(t.round(2).to_string(index=False))

if __name__ == '__main__':
    main()
