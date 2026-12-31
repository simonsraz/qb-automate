import pathlib,json,urllib.request,uuid,base64
root=pathlib.Path(__file__).resolve().parent.parent
cfg={}
for line in (root/'lead-finder/.env').read_text().splitlines():
 if '=' in line and not line.startswith('#'):
  k,v=line.split('=',1);cfg[k.strip()]=v.strip().strip('"').strip("'")
base=cfg['N8N_BASE_URL'].rstrip('/')
def api(path,method='GET',body=None):
 req=urllib.request.Request(base+'/api/v1/'+path,method=method,data=json.dumps(body).encode() if body is not None else None,headers={'X-N8N-API-KEY':cfg['N8N_API_KEY'],'Content-Type':'application/json'})
 with urllib.request.urlopen(req,timeout=40) as r:return json.load(r)
def publish(w):
 saved=api('workflows/'+w['id'],'PUT',{k:w[k] for k in ['name','nodes','connections','settings']})
 api('workflows/'+w['id']+'/activate','POST',{'versionId':saved['versionId']})
access=json.loads((root/'lead-finder/.lead-viewer-access.json').read_text())
auth='Basic '+base64.b64encode((access['username']+':'+access['password']).encode()).decode()
for path,data in [('personal-lead-engine',None),('personal-lead-engine-approve',b'confirmed=no')]:
 req=urllib.request.Request(base+'/webhook/'+path,data=data,headers={'Authorization':auth,'Content-Type':'application/x-www-form-urlencoded'})
 with urllib.request.urlopen(req,timeout=30) as r:
  html=r.read().decode();assert ('Edit and approve drafts' if data is None else 'Application not queued') in html
  print(path,r.status)
