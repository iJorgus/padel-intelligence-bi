"""One-page authenticated inspection; not the production PDI pipeline."""
import argparse, os, json, urllib.request, urllib.parse, urllib.error, datetime, pathlib
p=argparse.ArgumentParser();p.add_argument('resource',choices=['me','seasons','players','tournaments','matches','rankings']);p.add_argument('--params',default='{}');a=p.parse_args()
token=os.getenv('PADEL_API_TOKEN'); params=json.loads(a.params)
if not token: p.error('Definir PADEL_API_TOKEN en el entorno (no en Git)')
if not isinstance(params,dict):p.error('params debe ser objeto JSON')
if a.resource!='me':params={'per_page':5,**params}
url='https://padelapi.org/api/'+a.resource+'?'+urllib.parse.urlencode(params,doseq=True)
req=urllib.request.Request(url,headers={'Authorization':'Bearer '+token,'Accept':'application/json'})
try:
    with urllib.request.urlopen(req,timeout=30) as r: payload=json.load(r)
except urllib.error.HTTPError as e:
    raise SystemExit(f'HTTP {e.code}; Retry-After={e.headers.get("Retry-After")}; revisar token, plan o cuota')
root=pathlib.Path(__file__).resolve().parents[1]/'data'/'raw';root.mkdir(parents=True,exist_ok=True)
path=root/(a.resource+'_'+datetime.datetime.now(datetime.timezone.utc).strftime('%Y%m%dT%H%M%S%f')+'.json');path.write_text(json.dumps(payload,ensure_ascii=False,indent=2),encoding='utf-8');print(path)
