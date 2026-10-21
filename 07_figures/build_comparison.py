"""National inventory context. Existing national maps are preserved.
Uses the audited full-boundary site classifications; no regression changes.
"""
from pathlib import Path
import os,json,hashlib,html
B=Path(__file__).resolve().parent;OUT=B/'comparison_revised';OUT.mkdir(exist_ok=True)
os.environ.setdefault('MPLCONFIGDIR',str(OUT/'mplcache'))
os.environ.setdefault('XDG_CACHE_HOME',str(OUT/'cache'))
import pandas as pd,numpy as np,geopandas as gpd
import matplotlib;matplotlib.use('Agg')
import matplotlib.pyplot as plt
from matplotlib.lines import Line2D
from matplotlib.patches import Patch
import matplotlib.patheffects as pe
REV=B.parent/'maps_revised_20260918';OLD=B.parent/'maps'
STUDY=['AZ','CA','GA','NC','OH','OR','TN','TX','VA','WA']
ORDER=['≥40 MW','10–<40 MW','<10 MW','Not reported']
COL=['#b2182b','#ee9469','#f8d8b3','#aaaaaa'];SZ=[20,10,5,5]
BLUE='#256b99';GRAY='#8a9298'
plt.rcParams.update({'font.size':9,'pdf.fonttype':42})
def sha(p):return hashlib.sha256(p.read_bytes()).hexdigest()
original={p.name:sha(p) for p in B.iterdir() if p.is_file() and p.name not in ['build_comparison.py','comparison_build.log']}
d=pd.read_csv(REV/'sites_revised.csv',dtype={'geo_state_fips':str,'geo_county':str})
assert d.site_id.is_unique and d.study.equals(d.usps.isin(STUDY))
assert len(d)==1617 and d.study.sum()==827
assert d.usps.notna().all() and d.mw_class.isin(ORDER).all()
s=gpd.GeoDataFrame(d,geometry=gpd.points_from_xy(d.site_lon_for_exposure,d.site_lat_for_exposure),crs=4326)
st=gpd.read_file(OLD/'cache/cb_2020_us_state_5m.zip')
assert set(d.usps)<=set(st.STUSPS)
rows=[]
for label,mask in [('Ten study states',d.study),('Other states and DC',~d.study)]:
 x=d[mask]
 for cat in ORDER:
  n=x.mw_class.eq(cat).sum();rows.append(dict(group=label,measure='Capacity composition',category=cat,numerator=int(n),denominator=len(x),percent=100*n/len(x)))
 for cat,sub in [('All sites',x),('Reported ≥40 MW',x[x.mw.ge(40)])]:
  rows.append(dict(group=label,measure='Inside urban areas',category=cat,numerator=int(sub.urban.sum()),denominator=len(sub),percent=100*sub.urban.mean()))
stats=pd.DataFrame(rows);stats.to_csv(OUT/'national_comparison.csv',index=False)
coverage=[]
for cat in ['All sites']+ORDER:
 sub=d if cat=='All sites' else d[d.mw_class.eq(cat)]
 coverage.append(dict(category=cat,study_sites=int(sub.study.sum()),national_sites=len(sub),percent=100*sub.study.mean()))
coverage=pd.DataFrame(coverage);coverage.to_csv(OUT/'study_coverage.csv',index=False)
# Include zero-inventory states, plus DC, in the state summary.
states=st[~st.STATEFP.isin(['60','66','69','72','78'])][['STUSPS','NAME']].rename(columns={'STUSPS':'usps'})
counts=d.groupby('usps').agg(sites=('site_id','size'),large_sites=('mw',lambda x:int(x.ge(40).sum())),urban_sites=('urban','sum'))
statecounts=states.merge(counts,on='usps',how='left').fillna({'sites':0,'large_sites':0,'urban_sites':0})
for c in ['sites','large_sites','urban_sites']:statecounts[c]=statecounts[c].astype(int)
statecounts['study']=statecounts.usps.isin(STUDY)
statecounts.sort_values(['large_sites','sites','usps'],ascending=[False,False,True]).to_csv(OUT/'all_states_comparison.csv',index=False)
def dots(ax,points):
 for cat,color,size in reversed(list(zip(ORDER,COL,SZ))):
  q=points[points.mw_class.eq(cat)]
  if len(q):q.plot(ax=ax,color=color,markersize=size,edgecolor='#333',linewidth=.25,alpha=.9,zorder=3)
def save(fig,name):
 fig.savefig(OUT/(name+'.png'),dpi=300,facecolor='white');fig.savefig(OUT/(name+'.pdf'),facecolor='white');plt.close(fig)

fig=plt.figure(figsize=(11,7.6));ax=fig.add_axes([.015,.26,.64,.63]);bar=fig.add_axes([.77,.37,.20,.39])
main=st[~st.STATEFP.isin(['02','15','60','66','69','72','78'])].to_crs(5070)
main.plot(ax=ax,color='#f1f1f1',edgecolor='#bbb',linewidth=.3)
ms=main[main.STUSPS.isin(STUDY)];ms.plot(ax=ax,color='#dceaf3',edgecolor='#555',linewidth=.6)
dots(ax,s[~s.usps.isin(['AK','HI'])].to_crs(5070))
for r in ms.itertuples():
 p=r.geometry.representative_point();ax.text(p.x,p.y,r.STUSPS,fontsize=8,ha='center',color='#333',path_effects=[pe.withStroke(linewidth=2,foreground='white')],zorder=4)
ax.set_axis_off()
fig.suptitle('National data-center distribution and coverage of the ten study states',x=.035,ha='left',fontsize=14,y=.98)
fig.text(.035,.93,'September 3 inventory · recorded first operation through 2025 · 1,617 mapped sites',fontsize=10,color='#555')
for code,rect,crs in [('AK',[.03,.13,.19,.19],3338),('HI',[.24,.15,.12,.12],26905)]:
 a=fig.add_axes(rect);layer=st[st.STUSPS.eq(code)].to_crs(crs)
 layer.plot(ax=a,color='#f1f1f1',edgecolor='#aaa',linewidth=.4);q=s[s.usps.eq(code)].to_crs(crs);dots(a,q)
 a.set_axis_off();a.set_title(f'{code}: {len(q)} dated sites in inventory',fontsize=8,loc='left')
fig.text(.035,.105,'AK and HI insets use different scales.',fontsize=8,color='#666')
bar.barh(range(5),coverage.percent,color=[BLUE]+COL,height=.58)
bar.set_yticks(range(5),coverage.category,fontsize=9);bar.invert_yaxis();bar.set_xlim(0,103);bar.set_xticks([0,25,50,75,100]);bar.set_xlabel('Located in study states (%)',fontsize=9)
for i,r in coverage.iterrows():bar.text(r.percent+1,i,f'{r.percent:.1f}%',va='center',fontsize=9)
bar.set_title('Study-state share of\nnational inventory',loc='left',fontsize=11,pad=15)
bar.spines[['top','right']].set_visible(False)
fig.text(.75,.245,'All sites: 827 / 1,617\nReported ≥40 MW: 183 / 253',fontsize=10,linespacing=1.7)
handles=[Line2D([],[],marker='o',linestyle='',markerfacecolor=c,markeredgecolor='#333',markeredgewidth=.3,markersize=np.sqrt(z),label=k) for k,c,z in zip(ORDER,COL,SZ)]
handles.append(Patch(facecolor='#dceaf3',edgecolor='#555',label='Ten study states'))
fig.legend(handles=handles,loc='lower center',bbox_to_anchor=(.5,.035),ncol=5,frameon=False,title='Inventory-reported site/campus capacity',title_fontsize=9)
fig.text(.5,.012,'Reported capacity may include later phases. Inventory coverage does not establish national representativeness.',ha='center',fontsize=8,color='#555')
save(fig,'national_distribution_coverage')

fig,(a,b)=plt.subplots(1,2,figsize=(11,5.5));fig.subplots_adjust(left=.15,right=.965,bottom=.26,top=.77,wspace=.80)
groups=['Ten study states','Other states and DC'];left=np.zeros(2)
for cat,color in zip(ORDER,COL):
 v=stats[(stats.measure=='Capacity composition') & stats.category.eq(cat)].set_index('group').loc[groups,'percent'].to_numpy()
 a.barh([0,1],v,left=left,color=color,edgecolor='white',height=.5,label=cat)
 for i,n in enumerate(v):a.text(left[i]+n/2,i,f'{n:.1f}\n%' if n<12 else f'{n:.1f}%',ha='center',va='center',fontsize=8 if n<12 else 9,color='white' if cat=='≥40 MW' else '#222')
 left+=v
a.set_yticks([0,1],['Ten study states\n827 sites','Other states + DC\n790 sites']);a.invert_yaxis();a.set_xlim(0,100);a.set_xlabel('Share of sites in each group (%)');a.set_title('A. Reported capacity composition',loc='left',fontsize=11,pad=18)
for i,(group,color) in enumerate(zip(groups,[BLUE,GRAY])):
 v=stats[stats.measure.eq('Inside urban areas') & stats.group.eq(group)].set_index('category').loc[['All sites','Reported ≥40 MW']]
 y=np.arange(2)+(i-.5)*.30;b.barh(y,v.percent,height=.27,color=color,label=group)
 for yy,r in zip(y,v.itertuples()):b.text(r.percent+1,yy,f'{r.percent:.1f}%',va='center',fontsize=9)
b.set_yticks([0,1],['All sites','Reported\n≥40 MW']);b.invert_yaxis();b.set_xlim(0,110);b.set_xticks([0,25,50,75,100]);b.set_xlabel('Inside 2020 urban areas (%)');b.set_title('B. Urban location',loc='left',fontsize=11,pad=18)
for axis in [a,b]:axis.spines[['top','right']].set_visible(False)
a.legend(loc='upper left',bbox_to_anchor=(-.20,-.16),ncol=2,frameon=False,fontsize=8)
b.legend(loc='upper left',bbox_to_anchor=(-.20,-.16),frameon=False,fontsize=8)
fig.suptitle('How do sites in the ten study states compare with the rest of the inventory?',fontsize=13,y=.965)
fig.text(.5,.885,'Both groups use the same site eligibility rules, capacity definitions and full geographic boundaries.',ha='center',fontsize=9,color='#555')
fig.text(.035,.04,'Shares count sites equally; missing capacity remains a separate category. Urban boundaries describe 2020.',fontsize=9,color='#555')
fig.text(.035,.012,'These are descriptive comparisons within the collected inventory, not comparisons of housing-price effects.',fontsize=9,color='#555')
save(fig,'study_vs_other_states')

notes='''# 全国对比修订版

原文件夹里的图与脚本保留，新图在 comparison_revised/。

## 范围与比较口径
全国指本清单中50州与DC的已记录站点，不是完整官方普查。纳入有坐标且记录开业年份不晚于2025年的1,617个站点。十州827个，其余地区790个。AK三个站点绘于插图；HI本口径为零，不表示没有数据中心。州归属和城乡分类直接使用精细边界审计后的地图副本，没有修改回归输入。

## 图1：全国分布与研究覆盖
十州占清单全部站点的51.1%，占报告容量≥40 MW站点的72.3%（183/253）。这说明大站点覆盖较高，不证明十州样本具备全国代表性。图例和柱状图均以同一全国分母统计。图中规模指当前清单报告容量，可能包含未来建设阶段，不能解释为2025年实际投运容量。

## 图2：十州与其余地区
比较各组站点的容量构成与城乡比例。十州≥40 MW站点占22.1%，其余地区为8.9%。全部站点位于城市地区的比例分别为86.1%与91.8%；≥40 MW站点分别为68.9%与74.3%。这些是站点等权描述，不使用容量权重，不比较房价效应。也不能把研究区外地区称为回归对照组。

## English captions
Figure 1. Data-center locations and study-state coverage within the September 3 inventory. Sites have recorded opening years through 2025. The map includes the contiguous United States and separate Alaska and Hawaii insets; insets use different scales. Study states are shaded. Bars report the fraction of each national inventory category located in the study states. State assignment follows site coordinates and full 2020 TIGER/Line county boundaries. Reported site/campus capacity can include later phases and does not measure installed capacity in 2025. Inventory coverage alone does not establish national representativeness.

Figure 2. Descriptive comparison of sites in the ten study states and other states plus DC. Panel A reports capacity-category shares, retaining sites with missing capacity as a separate category. Panel B reports the fraction inside 2020 Census urban areas, using full boundaries from the 2023 TIGER/Line urban-area file. All shares weight sites equally. The two groups use identical inventory eligibility rules. These are contemporary geographic descriptions, not pre-opening characteristics or causal estimates.

## Sources and files
- Audited input: ../maps_revised_20260918/sites_revised.csv (relative to the parent national-map folder).
- County classification: https://www2.census.gov/geo/tiger/TIGER2020/COUNTY/
- Urban classification: https://www2.census.gov/geo/tiger/TIGER2023/UAC/
- Generalized state boundaries are used only for drawing.
- national_comparison.csv: denominators, numerators and percentages for both comparison panels.
- study_coverage.csv: national and study-state counts in every capacity class.
- all_states_comparison.csv: all 50 states and DC, including zero-count entries.
- Reproduce: run build_comparison.py from the parent folder.
'''
(OUT/'figure_notes.md').write_text(notes)
page='<html lang="zh"><meta charset="utf-8"><title>全国对比地图</title><style>body{max-width:1250px;margin:30px auto;font-family:system-ui;background:#f6f8fa;color:#233b4d;padding:20px}section{background:white;padding:20px;margin:25px 0}img{width:100%}p{line-height:1.8}a{color:#176591}</style><h1>全国分布与十州样本对比</h1><p>原图保留。本页展示全国清单覆盖、十州与其余地区的规模构成及城乡差异。<br>全国范围指本数据库中符合日期和坐标条件的站点，不能据此证明全国代表性。</p><a href="figure_notes.md">图注与数据口径</a>'
for n,t in [('national_distribution_coverage','全国分布与十州覆盖'),('study_vs_other_states','十州与其余地区：规模构成、城乡比例')]:
 page+=f'<section><h2>{t}</h2><a href="{n}.png"><img src="{n}.png"></a><p><a href="{n}.pdf">PDF</a> · <a href="{n}.png">PNG</a></p></section>'
(OUT/'index.html').write_text(page+'</html>')
for name,h in original.items():assert sha(B/name)==h,name
report={'original_files_unchanged':True,'original_hashes':original,'source':str(REV/'sites_revised.csv'),'source_sha256':sha(REV/'sites_revised.csv'),'national_sites':len(d),'study_sites':int(d.study.sum()),'other_sites':int((~d.study).sum())}
(OUT/'validation.json').write_text(json.dumps(report,indent=2))
print(stats.to_string(index=False));print('Saved two PNG/PDF figures, tables and gallery:',OUT)

# Maintain the shared explanatory gallery captions.
import runpy
runpy.run_path(str(Path(__file__).resolve().parent / 'update_gallery_captions.py'))
