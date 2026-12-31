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

viewer=api('workflows/BdQAHptMDjB3az4V');approval=api('workflows/VD7jHIuP2lwoMw5v')
backup_dir=root/'backups';backup_dir.mkdir(exist_ok=True)
import datetime
(backup_dir/('before-approval-auth-'+datetime.datetime.now(datetime.timezone.utc).strftime('%Y%m%dT%H%M%SZ')+'.json')).write_text(json.dumps([viewer,approval]),encoding='utf-8')
web=next(n for n in approval['nodes'] if n['type'].endswith('webhook'))
if web['parameters']['path']!='personal-lead-engine':
 alias=json.loads(json.dumps(web));alias['id']=str(uuid.uuid4());alias['webhookId']=str(uuid.uuid4());alias['name']='Legacy Draft Approval'
 approval['nodes'].append(alias);approval['connections'][alias['name']]=json.loads(json.dumps(approval['connections'][web['name']]))
 web['parameters']['path']='personal-lead-engine'
next(n for n in viewer['nodes'] if n['name']=='Render Job Progress')['parameters']['jsCode']=(root/'personal-lead-engine/render-progress.js').read_text(encoding='utf-8')
for w in [approval,viewer]:
 publish(w);check=api('workflows/'+w['id']);assert check['active'] and check['versionId']==check['activeVersionId']
access=json.loads((root/'lead-finder/.lead-viewer-access.json').read_text())
auth='Basic '+base64.b64encode((access['username']+':'+access['password']).encode()).decode()
headers={'Authorization':auth,'Content-Type':'application/x-www-form-urlencoded'}
for path,data in [('personal-lead-engine',None),('personal-lead-engine',b'confirmed=no'),('personal-lead-engine-approve',b'confirmed=no')]:
 req=urllib.request.Request(base+'/webhook/'+path,data=data,headers=headers)
 with urllib.request.urlopen(req,timeout=30) as r:
  html=r.read().decode()
  assert ('action="/webhook/personal-lead-engine"' if data is None else 'Application not queued') in html
  print(('GET' if data is None else 'POST'),path,r.status)
import urllib.error
try:
 urllib.request.urlopen(urllib.request.Request(base+'/webhook/personal-lead-engine',data=b'confirmed=no'),timeout=30)
 raise AssertionError('Unauthenticated POST allowed')
except urllib.error.HTTPError as error:assert error.code==401
print('Same-path authenticated GET/POST and legacy POST verified; unauthenticated POST401; no approval or send')
