from pathlib import Path
import urllib.request,hashlib,json,zipfile
B=Path(__file__).resolve().parent;out={}
urls={'tl_2020_us_county.zip':'https://www2.census.gov/geo/tiger/TIGER2020/COUNTY/tl_2020_us_county.zip','tl_2023_us_uac20.zip':'https://www2.census.gov/geo/tiger/TIGER2023/UAC/tl_2023_us_uac20.zip'}
for name,url in urls.items():
 p=B/'cache'/name
 if not p.exists():
  print('Downloading',name,flush=True)
  req=urllib.request.Request(url,headers={'User-Agent':'Research maps boundary verification'})
  with urllib.request.urlopen(req,timeout=120) as r, p.with_suffix('.part').open('wb') as f:
   while True:
    block=r.read(1024**2)
    if not block:break
    f.write(block)
  p.with_suffix('.part').replace(p)
 assert zipfile.is_zipfile(p)
 out[name]={'url':url,'sha256':hashlib.sha256(p.read_bytes()).hexdigest(),'bytes':p.stat().st_size}
 print('Verified',name,flush=True)
(B/'boundary_provenance.json').write_text(json.dumps(out,indent=2))
