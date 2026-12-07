"""One-km clocks for the 0.005-degree cells of this run, with the static category/size definitions of the
ten-state type_definitions package (map_types.py of pipeline_10states_v3_types_20260910). Unchanged rules:
each cell takes the real operational year of the first target site within 1 km from the national site master;
R30 risk set (nearest dated site of any type within 30 km, no undated operational site within 2 km); cells
whose target opened by 2005 are dropped later by the model code. Differences from the ten-state version:
the cells and the grid-year panel are read from this run's prep folder (grid_build.do), the state code of the
cell (a column of the grid-year panel) is carried into common_panel.dta, the site master's SHA-256 is checked against design.json, and a
numpy fallback replaces scikit-learn's BallTree when scikit-learn is not installed (local tests). Added 29 October
2026: design.json 'exclusions' removes sites that are not data centres (inventory category CRYPTO, the is_crypto
flag, and the site ids of the chosen groups of exclude_sites.csv) from the site master before the clocks and the
risk set, and drops every panel cell within exclusion_veto_km of an excluded site (excluded_sites.csv lists them).
Added 24 November 2026: the treatment radius is a property of the run. A run started with TARGET_RADIUS_KM=5
has the one-line file <run>/target_radius_km; every clock then is the first target opening within that distance of the
cell centre, the veto around excluded sites is at least that distance, and cells with an undated operational LARGE site
within that distance leave the risk set (their first exposure cannot be dated). Without the file the radius is
design.json's target_radius_km (1 km) and nothing changes: the two added rules only bind beyond 2 km.
Added 24 November 2026 (capacity): four more clocks split the large HYPERSCALE and the large COLOCATION
sites at MW_SPLIT (100 MW of reported capacity): HYPLT100 / HYPGE100 and COLOLT100 / COLOGE100. They are extra columns
(g_, n_, later_) of mapping.csv and common_panel.dta; every earlier clock is computed exactly as before."""
import hashlib,json,sys
from pathlib import Path
import numpy as np
import pandas as pd
try:
 from sklearn.neighbors import BallTree
except Exception:
 BallTree=None
EARTH=6371.0088
SPECS=['L40','L40SQ','HRAW','COLO','HRAW40','COLO40','HYP40SQ','COLO40SQ','HSO40SQ','NHO40SQ',   # HYP40SQ..NHO40SQ: L40SQ split by facility type (added 1 Nov 2026)
       'HYPLT100','HYPGE100','COLOLT100','COLOGE100']   # HYP40SQ and COLO40SQ split at MW_SPLIT of reported capacity (added 24 Nov 2026)
MW_SPLIT=100.0

class NumpyTree:
 """Haversine nearest-neighbour and radius queries without scikit-learn; same call signatures as BallTree."""
 def __init__(self,X):self.X=np.asarray(X,dtype=float)
 def _dist(self,P):
  lat1=P[:,0][:,None];lon1=P[:,1][:,None];lat2=self.X[:,0][None,:];lon2=self.X[:,1][None,:]
  a=np.sin((lat2-lat1)/2)**2+np.cos(lat1)*np.cos(lat2)*np.sin((lon2-lon1)/2)**2
  return 2*np.arcsin(np.sqrt(np.clip(a,0,1)))
 def query(self,P,k=1):
  P=np.asarray(P,dtype=float);d=np.empty((len(P),1));i=np.empty((len(P),1),dtype=int)
  for s in range(0,len(P),2000):
   D=self._dist(P[s:s+2000]);j=D.argmin(axis=1);d[s:s+2000,0]=D[np.arange(len(j)),j];i[s:s+2000,0]=j
  return d,i
 def query_radius(self,P,r,return_distance=False):
  P=np.asarray(P,dtype=float);ids=np.empty(len(P),dtype=object);ds=np.empty(len(P),dtype=object)
  for s in range(0,len(P),2000):
   D=self._dist(P[s:s+2000])
   for j,row in enumerate(D):
    ix=np.nonzero(row<=r)[0];ids[s+j]=ix;ds[s+j]=row[ix]
  return (ids,ds) if return_distance else ids

def tree(frame):
 X=np.radians(frame[['lat','lon']].values)
 return BallTree(X,metric='haversine') if BallTree is not None else NumpyTree(X)

def classify(site):
 x=site.copy();cats=x.all_dc_categories.fillna('').apply(lambda value:set(v.strip().upper() for v in str(value).split(' || ') if v.strip()))
 x['category_checked']=cats.apply(lambda a:'MISSING' if not a else (next(iter(a)) if len(a)==1 else 'MIXED'))
 x['flag_L40']=pd.to_numeric(x.power_capacity_mw_total,errors='coerce').ge(40)
 x['flag_L40SQ']=x.flag_L40&pd.to_numeric(x.facility_size_sqft_total,errors='coerce').ge(100000)
 x['flag_HRAW']=x.category_checked.eq('HYPERSCALE');x['flag_COLO']=x.category_checked.eq('COLOCATION')
 x['flag_HRAW40']=x.flag_HRAW&x.flag_L40;x['flag_COLO40']=x.flag_COLO&x.flag_L40
 # L40SQ split by type: inventory category HYPERSCALE / COLOCATION (MIXED, MISSING, ENTERPRISE_GOV in neither), and
 # the hyperscaler-owned flag (is_hyperscaler_owned = 1: AWS, Microsoft, Google, Meta, Apple, ...) versus everything else
 hso=pd.to_numeric(x['is_hyperscaler_owned'],errors='coerce').eq(1) if 'is_hyperscaler_owned' in x else pd.Series(False,index=x.index)
 x['flag_HYP40SQ']=x.flag_HRAW&x.flag_L40SQ;x['flag_COLO40SQ']=x.flag_COLO&x.flag_L40SQ
 x['flag_HSO40SQ']=hso&x.flag_L40SQ;x['flag_NHO40SQ']=(~hso)&x.flag_L40SQ
 # capacity bands inside a type: reported MW below / at or above MW_SPLIT (a large site always has a reported MW of at least 40)
 big=pd.to_numeric(x.power_capacity_mw_total,errors='coerce').ge(MW_SPLIT)
 x['flag_HYPLT100']=x.flag_HYP40SQ&~big;x['flag_HYPGE100']=x.flag_HYP40SQ&big
 x['flag_COLOLT100']=x.flag_COLO40SQ&~big;x['flag_COLOGE100']=x.flag_COLO40SQ&big
 assert (x.flag_HYPLT100|x.flag_HYPGE100).equals(x.flag_HYP40SQ) and (x.flag_COLOLT100|x.flag_COLOGE100).equals(x.flag_COLO40SQ)
 x['reported_mw_missing']=pd.to_numeric(x.power_capacity_mw_total,errors='coerce').isna()
 x['reported_area_missing']=pd.to_numeric(x.facility_size_sqft_total,errors='coerce').isna()
 return x

def _blank(v):
 return v is None or (isinstance(v,float) and np.isnan(v)) or str(v).strip()==''

def apply_overrides(site,cfg,bundle):
 # corrected capacity / floor area for sites whose master values sum duplicate rows (see design.json 'overrides').
 # Added 22 November 2026 (site audit): three optional columns of site_overrides.csv; a blank cell keeps the master value.
 #   year_corrected      a year = the documented first year a data centre operated on the campus;
 #                       NONE   = no data centre was operating at this record's location by the end of 2025 (still under
 #                                construction, or the record sits at the wrong place): the site gets no clock, like every
 #                                other planned / under-construction site, and is not an undated operational site
 #   category_corrected  replaces all_dc_categories (state files without a category column)
 #   lat_corrected + lon_corrected  replace site_lat_for_exposure / site_lon_for_exposure (a record geocoded to a city
 #                       centre or to the wrong end of a road; both must be given)
 #   mw_corrected / sqft_corrected may now be blank (year-only, location-only or category-only corrections)
 ov=cfg.get('overrides') or {};groups=ov.get('groups',[])
 x=site.copy();x['override_group']='';x['mw_before_override']=pd.to_numeric(x.power_capacity_mw_total,errors='coerce');x['sqft_before_override']=pd.to_numeric(x.facility_size_sqft_total,errors='coerce')
 x['year_before_override']=pd.to_numeric(x.first_operational_year,errors='coerce');x['category_before_override']=x.all_dc_categories.fillna('').astype(str)
 x['lat_before_override']=pd.to_numeric(x.site_lat_for_exposure,errors='coerce');x['lon_before_override']=pd.to_numeric(x.site_lon_for_exposure,errors='coerce')
 if not groups:return x
 f=bundle/ov.get('file','site_overrides.csv');lst=pd.read_csv(f,dtype=str);lst=lst[lst.group.isin(groups)]
 missing=sorted(set(lst.site_id)-set(x.site_id));assert not missing,'override sites not in the site master: %s'%missing
 assert not lst.site_id.duplicated().any(),'a site is listed twice in the override file'
 x['power_capacity_mw_total']=pd.to_numeric(x.power_capacity_mw_total,errors='coerce');x['facility_size_sqft_total']=pd.to_numeric(x.facility_size_sqft_total,errors='coerce')
 x['first_operational_year']=pd.to_numeric(x.first_operational_year,errors='coerce')
 for _,r in lst.iterrows():
  i=x.index[x.site_id==r.site_id];changed=False
  if not _blank(r.get('mw_corrected')):x.loc[i,'power_capacity_mw_total']=float(r.mw_corrected);changed=True
  if not _blank(r.get('sqft_corrected')):x.loc[i,'facility_size_sqft_total']=float(r.sqft_corrected);changed=True
  y=r.get('year_corrected')
  if not _blank(y):
   if str(y).strip().upper()=='NONE':
    x.loc[i,'first_operational_year']=np.nan
    if 'undated_operational_site' in x:x.loc[i,'undated_operational_site']=0
   else:
    yy=float(y);assert yy%1==0 and 1980<=yy<=2030,'year_corrected of %s is not a year: %s'%(r.site_id,y)
    x.loc[i,'first_operational_year']=yy
   changed=True
  c=r.get('category_corrected')
  if not _blank(c):x.loc[i,'all_dc_categories']=str(c).strip();changed=True
  la,lo=r.get('lat_corrected'),r.get('lon_corrected')
  assert _blank(la)==_blank(lo),'lat_corrected and lon_corrected of %s must be given together'%r.site_id
  if not _blank(la):
   la,lo=float(la),float(lo);assert 17<=la<=72 and -180<=lo<=-64,'corrected coordinates of %s are not in the United States: %s, %s'%(r.site_id,la,lo)
   x['site_lat_for_exposure']=pd.to_numeric(x.site_lat_for_exposure,errors='coerce');x['site_lon_for_exposure']=pd.to_numeric(x.site_lon_for_exposure,errors='coerce')
   x.loc[i,'site_lat_for_exposure']=la;x.loc[i,'site_lon_for_exposure']=lo;changed=True
  assert changed,'override row of %s changes nothing (mw_corrected, sqft_corrected, year_corrected, category_corrected, lat_corrected and lon_corrected are all blank)'%r.site_id
  x.loc[i,'override_group']=r.group
 return x

def apply_exclusions(x,cfg,bundle):
 ex=cfg.get('exclusions') or {}
 reason=pd.Series('',index=x.index,dtype=object)
 cats=[c.upper() for c in ex.get('exclude_categories',[])]
 if cats:reason=reason.where(~x.category_checked.isin(cats),'category '+x.category_checked.astype(str))
 if ex.get('exclude_is_crypto_flag') and 'is_crypto' in x:reason=reason.where(~(pd.to_numeric(x.is_crypto,errors='coerce').eq(1)&reason.eq('')),'is_crypto flag')
 groups=ex.get('exclude_groups',[])
 if groups:
  f=bundle/ex.get('exclude_sites_file','exclude_sites.csv');lst=pd.read_csv(f,dtype=str)
  lst=lst[lst.group.isin(groups)];missing=sorted(set(lst.site_id)-set(x.site_id))
  assert not missing,'excluded sites not in the site master: %s'%missing
  g=dict(zip(lst.site_id,lst.group));hit=x.site_id.map(g)
  reason=reason.where(~(hit.notna()&reason.eq('')),'listed group '+hit.astype(str))
 x=x.copy();x['excluded']=reason.ne('');x['exclusion_reason']=reason
 return x

def target_radius(run,cfg=None):
 """Treatment radius of the run in km: the file <run>/target_radius_km if it exists, else design.json's target_radius_km."""
 f=Path(run)/'target_radius_km'
 r=float(f.read_text().strip()) if f.is_file() else float((cfg or {}).get('target_radius_km',1))
 assert 0.5<=r<=20,'target radius out of range: %s'%r
 return r

def map_cells(cells,site,cfg=None,bundle=None,radius_km=1.0):
 radius_km=float(radius_km);assert 0.5<=radius_km<=20
 before=classify(site)[['site_id','flag_L40SQ']].rename(columns={'flag_L40SQ':'flag_L40SQ_before_override'})
 x=classify(apply_overrides(site,cfg or {},bundle)).merge(before,on='site_id',how='left');x=apply_exclusions(x,cfg or {},bundle);x['lat']=pd.to_numeric(x.site_lat_for_exposure,errors='coerce');x['lon']=pd.to_numeric(x.site_lon_for_exposure,errors='coerce');x['year']=pd.to_numeric(x.first_operational_year,errors='coerce')
 assert x.site_id.notna().all() and not x.site_id.duplicated().any()
 usable=x.usable_for_distance_exposure.eq(1)&x.lat.between(-90,90)&x.lon.between(-180,180)
 excluded=x[usable&x.excluded].copy();veto_km=max(float((cfg or {}).get('exclusions',{}).get('exclusion_veto_km',2)),radius_km)
 dated=x[usable&x.year.notna()&~x.excluded].copy();undated=x[usable&x.undated_operational_site.eq(1)&~x.excluded].copy();assert (dated.year%1==0).all()
 points=np.radians(cells[['cell_lat','cell_lon']].values)
 m=cells[['grid_id']].copy();m['excluded_within_veto']=(tree(excluded).query(points,k=1)[0][:,0]*EARTH<=veto_km).astype('int8') if len(excluded) else 0
 exsites=[]
 if len(excluded):
  et=tree(excluded);i1=et.query_radius(points,r=1/EARTH);i2=et.query_radius(points,r=veto_km/EARTH)
  c1=np.zeros(len(excluded),dtype=int);c2=np.zeros(len(excluded),dtype=int)
  for ix in i1:c1[ix]+=1
  for ix in i2:c2[ix]+=1
  for k,(_,r) in enumerate(excluded.iterrows()):exsites.append(dict(site_id=r.site_id,state=r.get('state',''),city=r.get('city',''),operator=r.get('site_operator_primary',''),site_name=r.get('site_name_base_primary',''),category_checked=r.category_checked,is_crypto=r.get('is_crypto',''),mw=r.power_capacity_mw_total,sqft=r.facility_size_sqft_total,opening_year=r.year,reason=r.exclusion_reason,cells_within_1km=int(c1[k]),cells_within_veto_km=int(c2[k])))
 m.attrs['excluded_sites']=pd.DataFrame(exsites,columns=['site_id','state','city','operator','site_name','category_checked','is_crypto','mw','sqft','opening_year','reason','cells_within_1km','cells_within_veto_km'])
 ovs=[];ox=x[x.override_group.ne('')&usable]
 if len(ox):
  ot=tree(ox);o1=ot.query_radius(points,r=1/EARTH);c1=np.zeros(len(ox),dtype=int)
  for ix in o1:c1[ix]+=1
  # cells within 1 km of the coordinates before a location correction, and the distance moved (added 22 November 2026)
  ob=ox[['lat_before_override','lon_before_override']].rename(columns={'lat_before_override':'lat','lon_before_override':'lon'})
  o0=tree(ob).query_radius(points,r=1/EARTH);c0=np.zeros(len(ox),dtype=int)
  for ix in o0:c0[ix]+=1
  la1,lo1,la0,lo0=[np.radians(v) for v in (ox.lat.values,ox.lon.values,ob.lat.values,ob.lon.values)]
  moved=2*EARTH*np.arcsin(np.sqrt(np.clip(np.sin((la1-la0)/2)**2+np.cos(la0)*np.cos(la1)*np.sin((lo1-lo0)/2)**2,0,1)))
  for k,(_,r) in enumerate(ox.iterrows()):ovs.append(dict(site_id=r.site_id,state=r.get('state',''),city=r.get('city',''),operator=r.get('site_operator_primary',''),group=r.override_group,category_checked=r.category_checked,opening_year=r.year,mw_before=r.mw_before_override,mw_after=r.power_capacity_mw_total,sqft_before=r.sqft_before_override,sqft_after=r.facility_size_sqft_total,flag_L40SQ_before=bool(r.flag_L40SQ_before_override),flag_L40SQ_after=bool(r.flag_L40SQ),excluded=bool(r.excluded),cells_within_1km=int(c1[k]),year_before=r.year_before_override,year_after=r.year,category_before=r.category_before_override,category_after=('' if pd.isna(r.all_dc_categories) else str(r.all_dc_categories)),moved_km=round(float(moved[k]),3),cells_within_1km_before_move=int(c0[k]),lat_before=r.lat_before_override,lon_before=r.lon_before_override,lat_after=r.lat,lon_after=r.lon))
 # opening_year is the year after the correction (blank = no clock); cells_within_1km is counted at the corrected coordinates;
 # the columns from year_before on were added on 22 November 2026
 m.attrs['overridden_sites']=pd.DataFrame(ovs,columns=['site_id','state','city','operator','group','category_checked','opening_year','mw_before','mw_after','sqft_before','sqft_after','flag_L40SQ_before','flag_L40SQ_after','excluded','cells_within_1km','year_before','year_after','category_before','category_after','moved_km','cells_within_1km_before_move','lat_before','lon_before','lat_after','lon_after'])
 m['nearest_dated_distance_km']=tree(dated).query(points,k=1)[0][:,0]*EARTH
 m['undated_within_2km']=(tree(undated).query(points,k=1)[0][:,0]*EARTH<=2).astype('int8') if len(undated) else 0
 undated_large=undated[undated.flag_L40SQ] if len(undated) else undated
 m['undated_large_within_radius']=(tree(undated_large).query(points,k=1)[0][:,0]*EARTH<=radius_km).astype('int8') if (len(undated_large) and radius_km>2) else 0
 anytree=tree(dated);anyids=anytree.query_radius(points,r=2/EARTH);anyyears=dated.year.values
 m['first_any_year_2km']=[float(anyyears[ix].min()) if len(ix) else np.nan for ix in anyids]
 triggers=[]
 for spec in SPECS:
  a=dated[dated['flag_'+spec]].reset_index(drop=True);first=np.full(len(cells),np.nan);counts=np.zeros(len(cells),dtype='int32');later=np.full(len(cells),np.nan)
  if len(a):
   tr=tree(a);years=a.year.values
   for start in range(0,len(cells),50000):
    ids,dist=tr.query_radius(points[start:start+50000],r=radius_km/EARTH,return_distance=True)
    for j,(ix,dd) in enumerate(zip(ids,dist)):
     if not len(ix):continue
     pos=start+j;g=float(years[ix].min());first[pos]=g;counts[pos]=len(ix);future=years[ix][years[ix]>g]
     if len(future):later[pos]=float(future.min())
     for k,distance in zip(ix,dd):
      if years[k]==g:triggers.append(dict(spec=spec,grid_id=int(cells.iloc[pos].grid_id),site_id=str(a.iloc[k].site_id),g_first=int(g),distance_km=float(distance*EARTH),state=str(a.iloc[k].get('state',''))))
  m['g_'+spec]=first;m['n_'+spec]=counts;m['later_'+spec]=later
 return m,pd.DataFrame(triggers,columns=['spec','grid_id','site_id','g_first','distance_km','state']),x

def main(run):
 cfg=json.loads((run/'code/design.json').read_text());src=run/'prep';out=run/'prep';out.mkdir(exist_ok=True)
 marker=out/'map.complete'
 if marker.exists():marker.unlink()
 master=Path(cfg['site_master']);assert master.is_file(),'site master missing: '+str(master)
 digest=hashlib.sha256(master.read_bytes()).hexdigest()
 if cfg.get('site_master_sha256'):assert digest==cfg['site_master_sha256'],'site master changed: '+digest
 print('site master',master,'sha256',digest,'tree',('BallTree' if BallTree is not None else 'numpy fallback'),flush=True)
 cells=pd.read_csv(src/'grid_11_grid005_cells.csv');site=pd.read_csv(master,low_memory=False)
 assert cells.grid_id.is_unique and cells.state.notna().all()
 radius=target_radius(run,cfg);print('target radius (km):',radius,flush=True)
 m,t,inventory=map_cells(cells,site,cfg,run/'code',radius_km=radius);m.attrs['excluded_sites'].to_csv(out/'excluded_sites.csv',index=False);m.attrs['overridden_sites'].to_csv(out/'overridden_sites.csv',index=False)
 o=m.attrs['overridden_sites'];print('overridden sites:',len(o),'; lost the L40SQ flag:',int((o.flag_L40SQ_before&~o.flag_L40SQ_after).sum()),'; panel cells within 1 km of those:',int(o.cells_within_1km[o.flag_L40SQ_before&~o.flag_L40SQ_after].sum()),flush=True);m.to_csv(out/'mapping.csv',index=False);t.to_csv(out/'trigger_sites.csv',index=False)
 if len(o):
  yb=pd.to_numeric(o.year_before,errors='coerce');ya=pd.to_numeric(o.year_after,errors='coerce')
  print('overrides of the clock: year changed',int((yb.notna()&ya.notna()&(yb!=ya)).sum()),'; clock removed (not operating by 2025 / wrong location)',int((yb.notna()&ya.isna()).sum()),'; category changed',int((o.category_before.fillna('')!=o.category_after.fillna('')).sum()),'; site moved by more than 100 m',int((pd.to_numeric(o.moved_km,errors='coerce')>0.1).sum()),flush=True)
 print('excluded sites:',int(inventory.excluded.sum()),'of',len(inventory),'; usable excluded sites with cells within 1 km:',int((m.attrs['excluded_sites'].cells_within_1km>0).sum()),'; panel cells within the veto distance:',int(m.excluded_within_veto.eq(1).sum()),flush=True)
 inventory.to_csv(out/'site_classification_audit.csv',index=False)
 inventory.groupby(['state','category_checked','reported_mw_missing','flag_L40','flag_L40SQ']).size().rename('sites').reset_index().to_csv(out/'inventory_by_state_category_size.csv',index=False)
 panel=pd.read_stata(src/'panel_11_grid005_year_hedonic.dta',convert_categoricals=False)
 assert 'state' in panel.columns and panel.state.notna().all()
 assert not panel.duplicated(['grid_id','sale_year']).any()
 assert panel.sale_year.between(2005,2025).all()
 p=panel.merge(m,on='grid_id',how='left',validate='many_to_one',indicator=True);assert p._merge.eq('both').all()
 flow=[dict(stage='source_panel',rows=len(p),grids=p.grid_id.nunique())]
 p=p[p.nearest_dated_distance_km.le(30)&p.undated_within_2km.ne(1)&p.n_sales.ge(1)].copy()
 assert p[['qadj_ln_price','ln_price_mean','state_county_num']].notna().all().all()
 flow.append(dict(stage='R30_undated2_nsales',rows=len(p),grids=p.grid_id.nunique()))
 if radius>2:
  p=p[p.undated_large_within_radius.ne(1)].copy();flow.append(dict(stage='undated_large_within_radius',rows=len(p),grids=p.grid_id.nunique()))
 p=p[p.excluded_within_veto.ne(1)].copy();flow.append(dict(stage='excluded_site_veto',rows=len(p),grids=p.grid_id.nunique()))
 cols=['grid_id','sale_year','state','state_county_num','qadj_ln_price','ln_price_mean','n_sales','first_any_year_2km']+[c for c in m if c.startswith(('g_','n_','later_'))]
 p[cols].to_stata(out/'common_panel.dta',write_index=False,version=118);pd.DataFrame(flow).to_csv(out/'sample_flow.csv',index=False)
 support=[];cohort=[];site_support=[]
 for spec in SPECS:
  a=p[~p['g_'+spec].between(1,2005)].copy();a['g_first']=a['g_'+spec].where(a['g_'+spec].le(2025),0).fillna(0).astype(int)
  a['rel']=a.sale_year-a.g_first;treated=a[a.g_first.gt(0)];baseline=set(treated.loc[treated.rel.eq(-1),'grid_id']);short=baseline&set(treated.loc[treated.rel.between(1,5),'grid_id']);long=baseline&set(treated.loc[treated.rel.between(6,10),'grid_id'])
  one=a.drop_duplicates('grid_id').copy();one['has_short']=one.grid_id.isin(short);one['has_long']=one.grid_id.isin(long)
  shortone=one[one.has_short];longone=one[one.has_long];never=one[one.g_first.eq(0)]
  admitted=len(short)>=cfg['admission']['short_grids'] and len(never)>=cfg['admission']['never_grids'] and shortone.g_first.nunique()>=cfg['admission']['short_cohorts']
  tt=t[t.spec.eq(spec)&t.grid_id.isin(short)];counts=tt.groupby('site_id').grid_id.nunique()
  support.append(dict(spec=spec,panel_rows=len(a),panel_grids=len(one),treated_grids=int(one.g_first.gt(0).sum()),never_grids=len(never),short_grids=len(short),short_cohorts=shortone.g_first.nunique(),long_grids=len(long),long_cohorts=longone.g_first.nunique(),trigger_sites=t[t.spec.eq(spec)].site_id.nunique(),short_counties=shortone.state_county_num.nunique(),treated_states=one.loc[one.g_first.gt(0),'state'].nunique(),largest_site_share=float(counts.max()/len(short)) if len(short) else np.nan,admitted=int(admitted)))
  co=one.groupby(['g_first']).agg(grids=('grid_id','nunique'),short_grids=('has_short','sum'),long_grids=('has_long','sum')).reset_index();co['spec']=spec;cohort.append(co)
  ss=counts.rename('short_grids').reset_index();ss['spec']=spec;site_support.append(ss)
  if spec=='L40SQ':
   by_state=one.groupby('state').agg(cells=('grid_id','nunique'),treated_cells=('g_first',lambda v:int((v>0).sum())),trigger_sites=('grid_id',lambda v:t[t.spec.eq('L40SQ')&t.grid_id.isin(v)].site_id.nunique())).reset_index()
   by_state.to_csv(out/'treated_cells_by_state_L40SQ.csv',index=False)
 pd.DataFrame(support).to_csv(out/'admission.csv',index=False);pd.concat(cohort).to_csv(out/'cohort_support.csv',index=False);pd.concat(site_support).to_csv(out/'trigger_site_support.csv',index=False)
 (out/'target_radius_km.txt').write_text('%g\n'%radius)
 marker.write_text('complete\n')
 print(pd.DataFrame(support)[['spec','panel_grids','treated_grids','never_grids','short_grids','short_cohorts','trigger_sites','treated_states','admitted']].to_string(index=False),flush=True)
if __name__=='__main__':main(Path(sys.argv[1]))
