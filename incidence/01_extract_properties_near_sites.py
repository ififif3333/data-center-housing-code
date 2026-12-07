"""Step 1 of the incidence figure (new Fig. 4): every property of the CoreLogic property (tax-roll) file that lies
near a data-centre site of the national site master.

One streaming pass over the pipe-delimited property file (about 145 GB, delivery of 23 Dec 2024). A property is kept
when its coordinates (parcel-level; block-level when the parcel-level pair is blank) fall in a 0.01-degree cell that
touches the 2.2-km box around any usable site of the site master, at the master coordinates or at the coordinates
corrected by the site audit. Exact distances are computed in step 2. All property types are kept (homes and, for
locating the facilities themselves, commercial and industrial parcels). Owner name and street address are kept only
for corporate owners (OWNER 1 CORPORATE INDICATOR = Y); they are blank for every other record.

usage: python 01_extract_properties_near_sites.py            (pyarrow, pandas, numpy)
environment: PROP_FILE, SITE_MASTER, PIPELINE_DIR; DC_INCIDENCE_DIR (output folder, default: this folder)
writes properties_near_sites.parquet, extract_summary.json, extract.log in this folder."""
import hashlib, json, os, sys, time
from pathlib import Path
import numpy as np
import pandas as pd
import pyarrow as pa
import pyarrow.csv as pc
import pyarrow.parquet as pq

HERE = Path(os.environ.get('DC_INCIDENCE_DIR', Path(__file__).resolve().parent))
PROP = Path(os.environ['PROP_FILE'])          # the property (tax-roll) file of CoreLogic, pipe-delimited
MASTER = Path(os.environ['SITE_MASTER'])      # the national site master (the site panel)
BUNDLE = Path(os.environ['PIPELINE_DIR'])     # the folder pipeline/ of this repository, with the site corrections beside design.json
RADIUS_KM = 2.2
CELL = 0.01
KEEP = ['CLIP', 'FIPS CODE', 'LAND USE CODE', 'PROPERTY INDICATOR CODE', 'MANUFACTURED HOME INDICATOR', 'NUMBER OF BUILDINGS',
        'BLOCK LEVEL LATITUDE', 'BLOCK LEVEL LONGITUDE', 'PARCEL LEVEL LATITUDE', 'PARCEL LEVEL LONGITUDE', 'SITUS STATE',
        'SITUS ZIP CODE', 'SITUS STREET ADDRESS', 'OWNER 1 FULL NAME', 'OWNER 1 CORPORATE INDICATOR', 'OWNER OCCUPANCY CODE',
        'CALCULATED TOTAL VALUE', 'CALCULATED TOTAL VALUE SOURCE CODE', 'ASSESSED TOTAL VALUE', 'MARKET TOTAL VALUE',
        'APPRAISED TOTAL VALUE', 'TAX YEAR', 'ASSESSED YEAR', 'RESIDENTIAL INDICATOR', 'TOTAL LAND SQUARE FOOTAGE', 'YEAR BUILT',
        'TOTAL NUMBER OF UNITS - ALL BUILDINGS', 'UNIVERSAL BUILDING SQUARE FEET', 'SALE DATE', 'SALE AMOUNT', 'RECORD ACTION INDICATOR']

def log(*a):
    line = time.strftime('%H:%M:%S ') + ' '.join(str(x) for x in a)
    print(line, flush=True)
    with open(HERE / 'extract.log', 'a') as f:
        f.write(line + '\n')

def site_cells():
    sys.path.insert(0, str(BUNDLE))
    import map_types as mt
    cfg = json.loads((BUNDLE / 'design.json').read_text())
    digest = hashlib.sha256(MASTER.read_bytes()).hexdigest()
    assert digest == cfg['site_master_sha256'], 'the site master on the drive is not the one of the package: ' + digest
    site = pd.read_csv(MASTER, low_memory=False)
    x = mt.apply_overrides(site, cfg, BUNDLE)
    pts = []
    for la, lo in (('site_lat_for_exposure', 'site_lon_for_exposure'), ('lat_before_override', 'lon_before_override')):
        p = pd.DataFrame({'lat': pd.to_numeric(x[la], errors='coerce'), 'lon': pd.to_numeric(x[lo], errors='coerce')})
        pts.append(p[x.usable_for_distance_exposure.eq(1) & p.lat.between(17, 72) & p.lon.between(-180, -64)])
    p = pd.concat(pts).drop_duplicates()
    keys = set()
    for la, lo in zip(p.lat.values, p.lon.values):
        dla = RADIUS_KM / 111.19
        dlo = RADIUS_KM / (111.19 * np.cos(np.radians(la)))
        for i in range(int(np.floor((la - dla) / CELL)), int(np.floor((la + dla) / CELL)) + 1):
            for j in range(int(np.floor((lo - dlo) / CELL)), int(np.floor((lo + dlo) / CELL)) + 1):
                keys.add((i + 9000) * 100000 + (j + 18000))
    return np.array(sorted(keys), dtype=np.int64), len(p), digest

def main():
    out = HERE / 'properties_near_sites.parquet'
    (HERE / 'extract.log').write_text('')
    keys, n_points, digest = site_cells()
    log('site points', n_points, '; 0.01-degree cells kept', len(keys), '; site master sha256', digest[:12])
    size = PROP.stat().st_size
    with open(PROP, 'rb') as f:
        head = f.read(64 << 20)
    avg = len(head) / max(1, head.count(b'\n'))
    est_rows = size / avg
    log('property file %.1f GB; about %.0f bytes per row; about %.0f million rows' % (size / 1e9, avg, est_rows / 1e6))
    bad = {'n': 0}
    def handler(row):
        bad['n'] += 1
        return 'skip'
    reader = pc.open_csv(
        str(PROP),
        read_options=pc.ReadOptions(block_size=128 << 20, use_threads=True),
        parse_options=pc.ParseOptions(delimiter='|', quote_char=False, escape_char=False, newlines_in_values=False, invalid_row_handler=handler),
        convert_options=pc.ConvertOptions(include_columns=KEEP, column_types=dict((c, pa.string()) for c in KEEP), check_utf8=False,
                                          strings_can_be_null=False))
    writer = None
    n_rows = n_keep = n_block = n_nocoord = 0
    t0 = time.time(); k = 0
    for batch in reader:
        k += 1
        n = batch.num_rows
        n_rows += n
        plat = pd.to_numeric(pd.Series(batch.column('PARCEL LEVEL LATITUDE').to_numpy(zero_copy_only=False)), errors='coerce').values
        plon = pd.to_numeric(pd.Series(batch.column('PARCEL LEVEL LONGITUDE').to_numpy(zero_copy_only=False)), errors='coerce').values
        miss = ~(np.isfinite(plat) & np.isfinite(plon)) | (plat == 0) | (plon == 0)
        src = np.where(miss, 'block', 'parcel')
        if miss.any():
            blat = pd.to_numeric(pd.Series(batch.column('BLOCK LEVEL LATITUDE').to_numpy(zero_copy_only=False)), errors='coerce').values
            blon = pd.to_numeric(pd.Series(batch.column('BLOCK LEVEL LONGITUDE').to_numpy(zero_copy_only=False)), errors='coerce').values
            plat = np.where(miss, blat, plat); plon = np.where(miss, blon, plon)
        ok = np.isfinite(plat) & np.isfinite(plon) & (plat != 0) & (plon != 0)
        n_nocoord += int((~ok).sum())
        key = np.full(n, -1, dtype=np.int64)
        key[ok] = (np.floor(plat[ok] / CELL).astype(np.int64) + 9000) * 100000 + (np.floor(plon[ok] / CELL).astype(np.int64) + 18000)
        mask = np.isin(key, keys)
        if mask.any():
            t = batch.filter(pa.array(mask)).to_pandas()
            t['lat'] = plat[mask]; t['lon'] = plon[mask]; t['coord_source'] = src[mask]
            corp = t['OWNER 1 CORPORATE INDICATOR'].eq('Y')
            t.loc[~corp, ['OWNER 1 FULL NAME', 'SITUS STREET ADDRESS']] = ''
            t = t.drop(columns=['BLOCK LEVEL LATITUDE', 'BLOCK LEVEL LONGITUDE', 'PARCEL LEVEL LATITUDE', 'PARCEL LEVEL LONGITUDE'])
            n_keep += len(t); n_block += int((t.coord_source == 'block').sum())
            tb = pa.Table.from_pandas(t, preserve_index=False)
            if writer is None:
                writer = pq.ParquetWriter(str(out), tb.schema, compression='zstd')
            writer.write_table(tb.cast(writer.schema))
        if k % 40 == 0:
            el = time.time() - t0
            log('rows %.1f M (%.0f%% of the estimate), kept %d, %.0f s elapsed, about %.0f min left' % (
                n_rows / 1e6, 100 * n_rows / est_rows, n_keep, el, (est_rows - n_rows) / max(1, n_rows) * el / 60))
    if writer is not None:
        writer.close()
    summary = dict(property_file=str(PROP), property_file_bytes=size, rows_read=n_rows, rows_skipped_wrong_column_count=bad['n'],
                   rows_without_coordinates=n_nocoord, rows_kept=n_keep, kept_with_block_level_coordinates=n_block,
                   site_points=n_points, cells=len(keys), radius_km=RADIUS_KM, cell_degrees=CELL, site_master_sha256=digest,
                   seconds=round(time.time() - t0))
    (HERE / 'extract_summary.json').write_text(json.dumps(summary, indent=1))
    log('done', json.dumps(summary))

if __name__ == '__main__':
    main()
