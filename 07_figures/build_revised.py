"""Revised descriptive maps. Full boundaries classify; simplified geometry draws.
Old maps and frozen regression inputs are read-only. Run: data | figures | all.
"""
from pathlib import Path
import os,sys,json,hashlib
B=Path(__file__).resolve().parent;ROOT=B.parents[1];OLD=B.parent/'maps'
os.environ.setdefault('MPLCONFIGDIR',str(B/'cache/mpl'))
import numpy as np,pandas as pd,geopandas as gpd
import matplotlib;matplotlib.use('Agg')
import matplotlib.pyplot as plt
from matplotlib.lines import Line2D
from matplotlib.patches import Patch
from matplotlib.colors import BoundaryNorm,ListedColormap
import matplotlib.patheffects as pe
sys.path.insert(0,str(OLD));import build_maps as legacy
CRS='EPSG:5070';STATES=legacy.STATES
ORDER=['≥40 MW','10–<40 MW','<10 MW','Not reported']
COLORS={'≥40 MW':'#b2182b','10–<40 MW':'#ee9469','<10 MW':'#f8d8b3','Not reported':'#a8a8a8'}
SIZES={'≥40 MW':24,'10–<40 MW':13,'<10 MW':7,'Not reported':7}
plt.rcParams.update({'font.size':9,'axes.titlesize':11,'legend.fontsize':8,'pdf.fonttype':42})
def sha(p):return hashlib.sha256(p.read_bytes()).hexdigest()
def dump(x,p):p.write_text(json.dumps(x,indent=2,ensure_ascii=False))
def urban(points,layer):
 j=gpd.sjoin(points[['geometry']],layer[['geometry']],how='left',predicate='intersects')
 return j.index_right.notna().groupby(level=0).any().reindex(points.index).to_numpy()
def sites_frame():
 d=pd.read_csv(B/'sites_revised.csv',dtype={'geo_county':'string','geo_state_fips':'string'})
 return gpd.GeoDataFrame(d,geometry=gpd.points_from_xy(d.site_lon_for_exposure,d.site_lat_for_exposure),crs=4326)
def data():
 original={p.name:sha(p) for p in OLD.iterdir() if p.is_file()}
 dump(original,B/'original_files_sha256.json')
 s=legacy.load_sites().to_crs(4326).reset_index(drop=True)
 s['source_usps']=s.usps;s['source_study']=s.study
 co=gpd.read_file(B/'cache/tl_2020_us_county.zip').to_crs(4326)
 st=gpd.read_file(OLD/'cache/cb_2020_us_state_5m.zip')
 fips2usps=dict(zip(st.STATEFP,st.STUSPS))
 j=gpd.sjoin(s[['site_id','geometry']],co[['GEOID','STATEFP','geometry']],how='left',predicate='intersects')
 assert not j.site_id.duplicated().any(),'Ambiguous county point; inspect before publishing'
 assert j.GEOID.notna().all(),'Unmatched county point; inspect before publishing'
 s['geo_county']=j.GEOID.to_numpy();s['geo_state_fips']=j.STATEFP.to_numpy();s['usps']=s.geo_state_fips.map(fips2usps)
 assert s.usps.notna().all()
 s['study']=s.usps.isin(STATES)
 s['mw_class']=s.mw_class.replace({'10–40 MW':'10–<40 MW','Capacity not reported':'Not reported'})
 s[s.source_usps.ne(s.usps)].drop(columns='geometry').to_csv(B/'audit/state_assignment_changes.csv',index=False)
 full=gpd.read_file(B/'cache/tl_2023_us_uac20.zip').to_crs(4326)
 simple=gpd.read_file(OLD/'cache/cb_2020_us_ua20_500k.zip').to_crs(CRS)
 s['urban']=urban(s,full)
 # Replicate the old site classification, including its projected within predicate.
 so=s.to_crs(CRS)
 oldj=gpd.sjoin(so[['geometry']],simple[['geometry']],how='left',predicate='within')
 s['urban_old']=oldj.index_right.notna().groupby(level=0).any().reindex(s.index).to_numpy()
 s[s.urban.ne(s.urban_old)].drop(columns='geometry').to_csv(B/'audit/site_urban_changes.csv',index=False)
 s.drop(columns='geometry').to_csv(B/'sites_revised.csv',index=False)
 occupied=set(s.loc[s.study,'geo_county']);cs=co[co.STATEFP.isin(STATES.values())].copy()
 cs['has_site']=cs.GEOID.isin(occupied);cs.drop(columns='geometry').to_csv(B/'county_classification.csv',index=False)
 # Compare full county classification with the original generalized county layer.
 oc=gpd.read_file(OLD/'cache/cb_2020_us_county_5m.zip').to_crs(CRS)
 oj=gpd.sjoin(so[['site_id','geometry']],oc[['GEOID','geometry']],how='left',predicate='within')
 assert not oj.site_id.duplicated().any()
 cc=s[['site_id','source_usps','usps','geo_county']].merge(oj[['site_id','GEOID']],on='site_id',validate='one_to_one')
 cc.rename(columns={'GEOID':'old_county'},inplace=True)
 cc[cc.geo_county.ne(cc.old_county)].to_csv(B/'audit/county_assignment_changes.csv',index=False)
 homes=pd.read_parquet(legacy.HOMES,columns=['property_key','lat','lon','distance_group'])
 flags=[]
 for start in range(0,len(homes),500000):
  x=homes.iloc[start:start+500000].copy()
  pts=gpd.GeoDataFrame(x[['property_key']],geometry=gpd.points_from_xy(x.lon,x.lat),crs=4326)
  x['urban']=urban(pts,full)
  # Comparison uses the old boundary, CRS and within rule.
  jo=gpd.sjoin(pts.to_crs(CRS),simple[['geometry']],how='left',predicate='within')
  x['urban_old']=jo.index_right.notna().groupby(level=0).any().reindex(pts.index).to_numpy()
  flags.append(x[['property_key','distance_group','urban','urban_old']]);print('Homes classified',start+len(x),flush=True)
 h=pd.concat(flags,ignore_index=True);assert h.property_key.is_unique and len(h)==6206926
 h.to_parquet(B/'cache/home_urban_flags.parquet',index=False)
 hs=h.groupby('distance_group').agg(properties=('property_key','size'),urban_share=('urban','mean'),old_urban_share=('urban_old','mean'))
 hs.to_csv(B/'homes_urban_by_distance.csv')
 study=s[s.study]
 summary=dict(national_dated_sites=len(s),study_sites=len(study),sites_by_state=study.usps.value_counts().to_dict(),sites_by_capacity=study.mw_class.value_counts().to_dict(),source_state_disagreements=int(s.source_usps.ne(s.usps).sum()),study_counties=len(cs),counties_with_mapped_sites=int(cs.has_site.sum()),county_assignment_changes=int(cc.geo_county.ne(cc.old_county).sum()),study_sites_urban=int(study.urban.sum()),study_sites_urban_share=float(study.urban.mean()),large_sites=int(study.mw.ge(40).sum()),large_sites_urban=int(study.loc[study.mw.ge(40),'urban'].sum()),large_sites_urban_share=float(study.loc[study.mw.ge(40),'urban'].mean()),site_urban_reclassifications_study=int(study.urban.ne(study.urban_old).sum()),homes=len(h),homes_urban=int(h.urban.sum()),homes_urban_share=float(h.urban.mean()),homes_urban_share_old=float(h.urban_old.mean()),home_urban_reclassifications=int(h.urban.ne(h.urban_old).sum()),known_capacity_sites=int(study.mw.notna().sum()),capacity_weighted_share_displayed=False)
 dump(summary,B/'map_summary.json')
 dump({'files':{str(p):sha(p) for p in [legacy.MASTER,OLD/'build_maps.py',B/'cache/tl_2020_us_county.zip',B/'cache/tl_2023_us_uac20.zip',legacy.HOMES]},'classification':'Full TIGER county polygons; 2020 urban delineation from 2023 TIGER/Line. Points on polygon boundary count inside; ambiguous county assignments stop.'},B/'input_provenance.json')
 print(json.dumps(summary,indent=2),flush=True)
def save(fig,name):
 fig.savefig(B/(name+'.png'),dpi=300,facecolor='white');fig.savefig(B/(name+'.pdf'),facecolor='white');plt.close(fig)
def cap_handles(sizes=None):
 sizes=sizes or SIZES
 return [Line2D([],[],marker='o',linestyle='',markerfacecolor=COLORS[c],markeredgecolor='#292929',markeredgewidth=.35,markersize=np.sqrt(sizes[c]),label=c) for c in ORDER]
def cap_points(ax,s,scale=1):
 for c in ORDER[::-1]:
  x=s[s.mw_class.eq(c)]
  if len(x):x.plot(ax=ax,color=COLORS[c],markersize=SIZES[c]*scale,edgecolor='#292929',linewidth=.3,alpha=.9,zorder=4)
def base_layers():
 st=gpd.read_file(OLD/'cache/cb_2020_us_state_5m.zip');st=st[~st.STATEFP.isin(legacy.CONUS_EXCLUDE)].to_crs(CRS)
 co=gpd.read_file(B/'cache/tl_2020_us_county.zip');co=co[co.STATEFP.isin(STATES.values())].to_crs(CRS)
 co['geometry']=co.geometry.simplify(700,preserve_topology=True)
 return st,co

def map1(s,st,co,summ):
 fig,ax=plt.subplots(figsize=(8.2,6.5))
 st.plot(ax=ax,color='#f0f0f0',edgecolor='#c9c9c9',linewidth=.35)
 co['has_site']=co.GEOID.isin(s.loc[s.study,'geo_county'])
 co[~co.has_site].plot(ax=ax,color='white',edgecolor='#dadada',linewidth=.15)
 co[co.has_site].plot(ax=ax,color='#ccdfef',edgecolor='#b9c9d5',linewidth=.18)
 study=st[st.STUSPS.isin(STATES)];study.boundary.plot(ax=ax,color='#4b4b4b',linewidth=.75)
 conus=s[~s.geo_state_fips.isin(legacy.CONUS_EXCLUDE)]
 conus[~conus.study].plot(ax=ax,color='#a7a7a7',markersize=2,alpha=.7,zorder=3)
 cap_points(ax,conus[conus.study])
 for r in study.itertuples():
  p=r.geometry.representative_point();ax.text(p.x,p.y,r.STUSPS,ha='center',va='center',fontsize=8.5,color='#444444',path_effects=[pe.withStroke(linewidth=2.5,foreground='white')],zorder=5)
 ax.set_axis_off();ax.set_title('Data-center locations in the ten study states',loc='left',fontsize=13,pad=10)
 handles=cap_handles()
 counts=s[s.study].mw_class.value_counts()
 for handle,c in zip(handles,ORDER):handle.set_label(f'{c} (n={counts.get(c,0):,})')
 handles += [Patch(facecolor='#ccdfef',label=f'County with a mapped site (n={summ["counties_with_mapped_sites"]})'),Patch(facecolor='white',edgecolor='#aaa',label=f'County with no mapped site (n={summ["study_counties"]-summ["counties_with_mapped_sites"]})'),Line2D([],[],marker='o',linestyle='',color='#aaa',markersize=2,label='Sites outside the ten study states')]
 fig.legend(handles=handles,loc='lower center',bbox_to_anchor=(.5,.04),ncol=2,frameon=False,title='Inventory-reported capacity; recorded opening by 2025',title_fontsize=9,fontsize=8)
 fig.text(.5,.012,'County shading describes the inventory, not regression treatment or control status.',ha='center',fontsize=8,color='#555')
 fig.subplots_adjust(left=.01,right=.99,top=.93,bottom=.24);save(fig,'map1_sites_counties_revised')

def map2(s,st,summ):
 fig=plt.figure(figsize=(9.0,5.3));ax=fig.add_axes([.01,.13,.60,.75]);bar=fig.add_axes([.79,.24,.19,.57])
 st.plot(ax=ax,color='#f2f2f2',edgecolor='#d2d2d2',linewidth=.3)
 ua=gpd.read_file(B/'cache/tl_2023_us_uac20.zip').to_crs(CRS)
 ua['geometry']=ua.geometry.simplify(150,preserve_topology=True)
 # This clipping is for drawing only; classification used full national polygons.
 clip=gpd.clip(ua,st[st.STUSPS.isin(STATES)].union_all())
 clip.plot(ax=ax,color='#cbd4da',edgecolor='none',zorder=2)
 st[st.STUSPS.isin(STATES)].boundary.plot(ax=ax,color='#555',linewidth=.6)
 study=s[s.study]
 for flag,color in [(False,'#d98436'),(True,'#2166ac')]:
  x=study[study.urban.eq(flag)]
  if len(x):x.plot(ax=ax,color=color,markersize=8,edgecolor='white',linewidth=.18,zorder=4)
 ax.set_axis_off()
 fig.suptitle('Sites and sample homes inside 2020 Census urban areas',x=.03,ha='left',fontsize=12,y=.97)
 handles=[Patch(facecolor='#cbd4da',label='2020 urban area'),Line2D([],[],marker='o',linestyle='',color='#2166ac',markersize=4,label='Site inside'),Line2D([],[],marker='o',linestyle='',color='#d98436',markersize=4,label='Site outside')]
 ax.legend(handles=handles,loc='lower center',bbox_to_anchor=(.5,-.06),ncol=3,frameon=False,fontsize=8)
 sq=study[study.flag_L40SQ.eq(1)]
 assert len(sq)==163 and int(sq.urban.sum())==118
 vals=[100*summ['study_sites_urban_share'],100*summ['large_sites_urban_share'],100*sq.urban.mean(),100*summ['homes_urban_share']]
 labels=[f'All mapped sites\n(n={summ["study_sites"]})',f'Reported ≥40 MW\n(n={summ["large_sites"]})',f'≥40 MW + ≥100k sq ft\n(n={len(sq)})',f'Ring-sample homes\n(n={summ["homes"]:,})']
 bar.barh(range(4),vals,color=['#2166ac','#173f66','#4b7c70','#7e9aae'],height=.55)
 bar.set_yticks(range(4),labels,fontsize=8);bar.invert_yaxis();bar.set_xlim(0,110);bar.set_xticks([0,25,50,75,100]);bar.set_xlabel('Inside urban areas (%)',fontsize=8)
 for i,v in enumerate(vals):bar.text(v+1.2,i,f'{v:.1f}%',va='center',fontsize=9)
 bar.spines[['top','right']].set_visible(False)
 fig.text(.03,.04,'Classification uses full TIGER/Line boundaries. Geometry is simplified only for display.',fontsize=8,color='#555')
 fig.text(.03,.015,'Capacity-weighted shares omitted: inventory totals can combine operational and future phases.',fontsize=8,color='#555')
 save(fig,'map2_urban_rural_l40sq')

METROS=['Northern Virginia','Dallas–Fort Worth, TX','Columbus, OH','Phoenix, AZ']
CITY_LABELS={'Northern Virginia':[('Ashburn',-77.4874,39.0438),('Washington, DC',-77.0369,38.9072)],'Dallas–Fort Worth, TX':[('Fort Worth',-97.3308,32.7555),('Dallas',-96.7970,32.7767)],'Columbus, OH':[('Columbus',-82.9988,39.9612)],'Phoenix, AZ':[('Phoenix',-112.0740,33.4484)]}
def map3(s,tracts,var,label,cmap,name):
 fig,axes=plt.subplots(2,2,figsize=(8.2,7.8));fig.subplots_adjust(left=.035,right=.985,top=.83,bottom=.16,wspace=.08,hspace=.20)
 values=tracts[var].dropna();bounds=np.quantile(values,[0,.2,.4,.6,.8,1]);assert np.all(np.diff(bounds)>0)
 palette=ListedColormap(plt.get_cmap(cmap)(np.linspace(.14,.90,5)));norm=BoundaryNorm(bounds,5)
 stats=[]
 for ax,metro,letter in zip(axes.flat,METROS,'ABCD'):
  ax.set_facecolor('#dddddd')
  # Fixed windows as in the original; center around the median large-site location.
  bx0,bx1,by0,by1=legacy.metro_window(s.to_crs(4326),metro)
  t=tracts.cx[bx0:bx1,by0:by1];v=t[t[var].notna()];missing=t[t[var].isna()]
  v.plot(ax=ax,column=var,cmap=palette,norm=norm,edgecolor='#ffffff',linewidth=.12,zorder=1)
  if len(missing):missing.plot(ax=ax,facecolor='white',edgecolor='#999',linewidth=.15,hatch='////',zorder=1)
  ss=s.cx[bx0:bx1,by0:by1];display=ss[ss.study]
  other=ss[~ss.study]
  if len(other):other.plot(ax=ax,color='#696969',markersize=8,marker='x',linewidth=.7,zorder=3)
  cap_points(ax,display,scale=.72)
  ax.set_xlim(bx0,bx1);ax.set_ylim(by0,by1);ax.set_aspect('equal')
  ax.set_xticks([]);ax.set_yticks([])
  for sp in ax.spines.values():sp.set_color('#aaa');sp.set_linewidth(.5)
  ax.set_title(f'{letter}. {metro}\n{len(display)} study-state sites in window',loc='left',fontsize=9.5,pad=6)
  pts=CITY_LABELS[metro]
  labels=gpd.GeoSeries(gpd.points_from_xy([p[1] for p in pts],[p[2] for p in pts]),crs=4326).to_crs(CRS)
  for (lab,_,_),point in zip(pts,labels):
   if bx0<point.x<bx1 and by0<point.y<by1:
    ax.plot(point.x,point.y,marker='+',color='#222',markersize=4,zorder=6)
    dx=-1800 if metro=='Northern Virginia' else 1800
    dy=4000 if lab=='Fort Worth' else -2600
    ax.text(point.x+dx,point.y+dy,lab,ha='right' if dx<0 else 'left',va='bottom' if dy>0 else 'top',fontsize=7.5,color='#222',path_effects=[pe.withStroke(linewidth=2.3,foreground='white')],zorder=6,clip_on=True)
  ax.plot([bx0+5000,bx0+25000],[by0+6000,by0+6000],color='#222',linewidth=1.5,zorder=7)
  ax.text(bx0+15000,by0+8500,'20 km',ha='center',fontsize=7.5,path_effects=[pe.withStroke(linewidth=3,foreground='white')],zorder=7)
  stats.append(dict(window=metro,study_sites=len(display),context_sites=len(other),width_km=110,height_km=80))
 handles=cap_handles({k:v*.72 for k,v in SIZES.items()})+[Line2D([],[],marker='x',linestyle='',color='#696969',markersize=4,label='Outside-study site'),Patch(facecolor='#ddd',label='Outside tract coverage'),Patch(facecolor='white',edgecolor='#aaa',hatch='////',label='ACS estimate missing')]
 fig.suptitle('Selected data-center clusters and surrounding communities',fontsize=12,y=.99)
 fig.legend(handles=handles,loc='upper center',bbox_to_anchor=(.5,.96),ncol=4,frameon=False,fontsize=8,title='Inventory-reported site capacity; recorded opening by 2025',title_fontsize=8.5)
 cax=fig.add_axes([.13,.092,.76,.023]);cb=fig.colorbar(plt.cm.ScalarMappable(norm=norm,cmap=palette),cax=cax,orientation='horizontal',boundaries=bounds,spacing='uniform')
 cb.set_ticks(bounds);cb.set_ticklabels([f'{b/1000:,.0f}k' if '2024 $' in label else f'{b:.0f}' for b in bounds]);cb.ax.tick_params(labelsize=8)
 cb.set_label(label,fontsize=9,labelpad=4)
 fig.text(.5,.017,'ACS 2020–2024 snapshot; quintiles across all tracts in the ten study states. Equal 110 × 80 km windows.',ha='center',fontsize=7.5,color='#555')
 save(fig,name)
 dump({'variable':var,'quintile_breaks':bounds.tolist(),'windows':stats},B/'audit'/(name+'.json'))

def figures():
 s=sites_frame().to_crs(CRS);st,co=base_layers();summ=json.loads((B/'map_summary.json').read_text())
 rows=[]
 for name,(x0,x1,y0,y1) in legacy.METROS.items():
  sub=s[s.study & s.site_lon_for_exposure.between(x0,x1) & s.site_lat_for_exposure.between(y0,y1)]
  rows.append(dict(candidate=name,sites=len(sub),large_sites=int(sub.mw.ge(40).sum())))
 ranking=pd.DataFrame(rows).sort_values(['large_sites','sites'],ascending=False)
 assert ranking.candidate.head(4).tolist()==METROS
 ranking.to_csv(B/'audit/cluster_selection.csv',index=False)
 map1(s,st,co,summ);print('Saved main map',flush=True)
 map2(s,st,summ);print('Saved urban map',flush=True)
 tr=legacy.tract_layer_with_acs()
 assert tr.GEOID.is_unique
 for v in ['minority_share','poverty_rate']:assert tr[v].dropna().between(0,100).all()
 for var,label,cmap,name in [('minority_share','Minority population share (%)','Purples','map3a_minority_share_revised'),('median_income','Median household income (2024 $)','Greens','map3b_median_income_revised'),('poverty_rate','Poverty rate (%)','Oranges','map3c_poverty_rate_revised'),('median_value','Median owner-occupied home value (2024 $)','Blues','map3d_home_value_revised')]:
  map3(s,tr,var,label,cmap,name);print('Saved',name,flush=True)
 original=json.loads((B/'original_files_sha256.json').read_text())
 for name,h in original.items():assert sha(OLD/name)==h,'Original file changed: '+name
 dump({'original_files_unchanged':True,'figures':{p.name:sha(p) for p in B.glob('*.png')}},B/'render_validation.json')
if __name__=='__main__':
 stage=sys.argv[1] if len(sys.argv)>1 else 'all'
 if stage in ['data','all']:data()
 if stage in ['figures','all']:figures()
