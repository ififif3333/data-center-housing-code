"""Append a physical-size comparison, preserving the two existing figures."""
from pathlib import Path
import os, json, hashlib
HERE=Path(__file__).resolve().parent
REVIEW=HERE.parents[1]
os.environ.setdefault('MPLCONFIGDIR',str(HERE/'mplcache'))
import pandas as pd
import numpy as np
import geopandas as gpd
import matplotlib
matplotlib.use('Agg')
import matplotlib.pyplot as plt
from matplotlib.lines import Line2D
from matplotlib.patches import Patch

def sha(p):return hashlib.sha256(p.read_bytes()).hexdigest()
source=REVIEW/'maps_revised_20260918/sites_revised.csv'
d=pd.read_csv(source)
assert len(d)==1617 and d.site_id.is_unique
assert not d.site_status_primary.isin(['decommissioned','cancelled']).any()
l40=pd.to_numeric(d.power_capacity_mw_total,errors='coerce').ge(40)
l40sq=l40 & pd.to_numeric(d.facility_size_sqft_total,errors='coerce').ge(100000)
assert l40.equals(d.flag_L40.eq(1)) and l40sq.equals(d.flag_L40SQ.eq(1))
assert (l40sq & ~l40).sum()==0
selected=d.loc[l40].copy()
selected['definition_L40SQ']=l40sq[l40]
selected.to_csv(HERE/'l40_l40sq_site_audit.csv',index=False)
rows=[]
for name,mask in [('L40',l40),('L40SQ',l40sq)]:
 for label,gmask in [('National',pd.Series(True,index=d.index)),('Ten study states',d.study),('Other states and DC',~d.study)]:
  x=d.loc[mask & gmask]
  rows.append(dict(definition=name,group=label,sites=len(x),urban_sites=int(x.urban.sum()),urban_percent=100*x.urban.mean(),eligible_inventory_sites=int(gmask.sum()),share_of_eligible_inventory=100*len(x)/gmask.sum(),study_sites=int(x.study.sum())))
stats=pd.DataFrame(rows);stats.to_csv(HERE/'l40_l40sq_comparison.csv',index=False)
st=gpd.read_file(REVIEW/'maps/cache/cb_2020_us_state_5m.zip')
main=st[~st.STATEFP.isin(['02','15','60','66','69','72','78'])].to_crs(5070)
study=['AZ','CA','GA','NC','OH','OR','TN','TX','VA','WA']
blue='#256b99';gray='#969da3';red='#b2182b'
plt.rcParams.update({'font.family':'DejaVu Sans','font.size':10,'pdf.fonttype':42})
fig=plt.figure(figsize=(14,10))
fig.suptitle('Large data centers: capacity threshold and combined capacity–area threshold',x=.045,ha='left',y=.974,fontsize=16)
fig.text(.045,.931,'September 3 inventory · recorded first operation through 2025 · reported capacity and floor area',fontsize=11,color='#555')
for i,(name,mask,title) in enumerate([('L40',l40,'A. L40: ≥40 MW'),('L40SQ',l40sq,'B. L40SQ: ≥40 MW and ≥100,000 sq ft')]):
 ax=fig.add_axes([.035+i*.495,.48,.465,.38])
 x=d[mask]
 assert not x.usps.isin(['AK','HI']).any()
 main.plot(ax=ax,color='#f3f3f3',edgecolor='#bbb',linewidth=.3)
 main[main.STUSPS.isin(study)].plot(ax=ax,color='#dceaf3',edgecolor='#666',linewidth=.5)
 pts=gpd.GeoDataFrame(x,geometry=gpd.points_from_xy(x.site_lon_for_exposure,x.site_lat_for_exposure),crs=4326).to_crs(5070)
 pts.plot(ax=ax,color=red,markersize=17,alpha=.75,edgecolor='white',linewidth=.25)
 ax.set_axis_off();ax.set_title(title,loc='left',fontsize=12,pad=24)
 ax.text(0,1.035,f'{len(x):,} sites nationally; {int(x.study.sum()):,} in study states; {int((~x.study).sum()):,} elsewhere',transform=ax.transAxes,fontsize=10,color='#555')
fig.legend(handles=[Line2D([],[],marker='o',linestyle='',color=red,markersize=5,label='One merged site (overlapping points possible)'),Patch(facecolor='#dceaf3',edgecolor='#666',label='Ten study states')],loc='center',bbox_to_anchor=(.5,.478),ncol=2,frameon=False,fontsize=10)
a=fig.add_axes([.105,.17,.32,.22]);b=fig.add_axes([.625,.17,.32,.22])
nat=stats[stats.group.eq('National')].set_index('definition').loc[['L40','L40SQ']]
vals=100*nat.study_sites/nat.sites
a.barh([0,1],vals,color=blue,height=.48)
a.set_yticks([0,1],['L40','L40SQ']);a.invert_yaxis();a.set_xlim(0,106)
for i,(val,row) in enumerate(zip(vals,nat.itertuples())):a.text(val+1,i,f'{val:.1f}% ({row.study_sites}/{row.sites})',va='center',fontsize=10)
a.set_title('C. Study-state share of national sites',loc='left',fontsize=12,pad=15)
a.set_xlabel('Share of each definition (%)')
for i,(group,color) in enumerate([('Ten study states',blue),('Other states and DC',gray)]):
 x=stats[stats.group.eq(group)].set_index('definition').loc[['L40','L40SQ']]
 yy=np.arange(2)+(i-.5)*.32
 b.barh(yy,x.urban_percent,color=color,height=.28,label=group)
 for y,r in zip(yy,x.itertuples()):b.text(r.urban_percent+1,y,f'{r.urban_percent:.1f}%',va='center',fontsize=10)
b.set_yticks([0,1],['L40','L40SQ']);b.invert_yaxis();b.set_xlim(0,105)
b.set_title('D. Urban location within each group',loc='left',fontsize=12,pad=15)
b.set_xlabel('Inside 2020 Census urban areas (%)')
b.legend(loc='upper left',bbox_to_anchor=(-.10,-.28),ncol=2,frameon=False,fontsize=9)
for ax in [a,b]:
 ax.set_xticks([0,25,50,75,100]);ax.spines[['top','right']].set_visible(False)
fig.text(.045,.058,'L40SQ is a subset of L40; the groups overlap. Missing reported floor area does not qualify for L40SQ.',fontsize=10,color='#555')
fig.text(.045,.033,'Counts describe the inventory, not regression samples. Reported size may include later phases. All shares weight sites equally.',fontsize=10,color='#555')
fig.text(.045,.008,'Maps show the contiguous U.S.; neither definition has an eligible Alaska or Hawaii site. Full boundaries determine state and urban classifications.',fontsize=9,color='#555')
name='l40_l40sq_national_comparison'
for ext in ['png','pdf']:fig.savefig(HERE/f'{name}.{ext}',dpi=300,facecolor='white')
plt.close(fig)
notes=HERE/'figure_notes.md';text=notes.read_text();marker='\n## 图3：容量与面积双门槛（L40SQ）'
text=text.split(marker)[0]
text+=marker+'''
新增独立对比图，原两张图保持不变。L40为报告容量≥40 MW；L40SQ同时要求报告面积≥100,000平方英尺，直接核对冻结分类文件已有的flag_L40SQ，与CSDID使用相同规模定义。没有使用填补后的容量或面积。面积缺失不满足双门槛，但不能据此判断该站点实际很小。

两组均限定本图原有的1,617个有坐标、记录开业年份不晚于2025年的站点；不含主状态为退役或取消的站点。L40SQ是L40子集，不是互斥容量类别，因此不塞入原图的容量构成堆叠条形图。

| 定义 | 全国站点 | 十州 | 其余州和DC | 十州覆盖率 | 十州城市地区比例 | 其余地区城市地区比例 |
|---|---:|---:|---:|---:|---:|---:|
'''
for name in ['L40','L40SQ']:
 x=stats[stats.definition.eq(name)].set_index('group');n=x.loc['National'];t=x.loc['Ten study states'];o=x.loc['Other states and DC']
 text+=f'| {name} | {int(n.sites)} | {int(t.sites)} | {int(o.sites)} | {100*t.sites/n.sites:.1f}% | {t.urban_percent:.1f}% | {o.urban_percent:.1f}% |\n'
text+='''
Figure 3. National inventory comparison of sites with reported capacity of at least 40 MW (L40) and sites additionally reporting at least 100,000 square feet of floor area (L40SQ). Panels A–B show locations, Panel C shows the share located in the ten study states, and Panel D shows the share inside 2020 Census urban areas separately for study states and other states plus DC. L40SQ is a subset of L40; missing reported floor area does not qualify. Definitions follow the frozen classification flags. Eligibility, geographic assignment and equal site weighting are the same as Figures 1–2. These inventory counts are not final regression sample sizes; reported size may include later phases.

- `l40_l40sq_comparison.csv`: counts and shares, with explicit denominators.
- `l40_l40sq_site_audit.csv`: all L40 sites, including the L40SQ flag, reported size and audited geography.
- Reproduce the additional figure and gallery entry: `python build_l40sq_comparison.py` in this folder (after the parent script if rebuilding all figures).
'''
notes.write_text(text)
p=HERE/'index.html';page=p.read_text();start='<!-- L40SQ comparison -->'
if start in page:page=page.split(start)[0]+'</html>'
block='''<!-- L40SQ comparison --><section><h2>容量与面积双门槛：L40 与 L40SQ</h2><p>L40：报告容量≥40 MW。L40SQ：报告容量≥40 MW且报告面积≥10万平方英尺。L40SQ是L40的子集，两组不能相加。全国分别为253和224个站点，十州分别为183和163个。</p><a href="l40_l40sq_national_comparison.png"><img src="l40_l40sq_national_comparison.png" alt="L40与L40SQ的全国位置、十州覆盖率及城乡对比"></a><p><a href="l40_l40sq_national_comparison.pdf">PDF</a> · <a href="l40_l40sq_national_comparison.png">PNG</a> · <a href="l40_l40sq_comparison.csv">数字表</a></p></section>'''
p.write_text(page.replace('</html>',block+'</html>'))
manifest=json.loads((HERE/'l40sq_backup.json').read_text());backup=Path(manifest['backup'])
for fn,h in manifest['hashes'].items():assert sha(backup/fn)==h
for fn,h in manifest['hashes'].items():
 if fn.endswith(('.png','.pdf','.csv')):assert sha(HERE/fn)==h
report={'source_sha256':sha(source),'l40_flag_matches_reported_threshold':True,'l40sq_flag_matches_reported_thresholds':True,'original_figures_and_data_tables_unchanged':True,'closed_sites_in_source':0,'L40_national':253,'L40_study':183,'L40SQ_national':224,'L40SQ_study':163}
(HERE/'l40sq_validation.json').write_text(json.dumps(report,indent=2)+'\n')
print(stats.to_string(index=False))

# Maintain the shared explanatory gallery captions.
import runpy
runpy.run_path(str(Path(__file__).resolve().parent.parent / 'update_gallery_captions.py'))
