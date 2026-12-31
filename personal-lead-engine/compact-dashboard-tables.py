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

w=api('workflows/BdQAHptMDjB3az4V')
node=next(n for n in w['nodes'] if n['name']=='Render Job Progress')
node['parameters']['jsCode']=(root/'personal-lead-engine/render-progress.js').read_text(encoding='utf-8')
publish(w)
access=json.loads((root/'lead-finder/.lead-viewer-access.json').read_text())
auth='Basic '+base64.b64encode((access['username']+':'+access['password']).encode()).decode()
with urllib.request.urlopen(urllib.request.Request(base+'/webhook/personal-lead-engine',headers={'Authorization':auth}),timeout=30) as r:
 html=r.read().decode();assert r.status==200
 assert 'min-width:850px' not in html and 'table-layout:fixed' in html and 'content:attr(data-label)' in html
print('Live200; fixed desktop columns and narrow-screen labeled cards published')
