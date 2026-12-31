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

w=api('workflows/VD7jHIuP2lwoMw5v')
backup_dir=root/'backups';backup_dir.mkdir(exist_ok=True)
import datetime
(backup_dir/('before-origin-fix-'+datetime.datetime.now(datetime.timezone.utc).strftime('%Y%m%dT%H%M%SZ')+'.json')).write_text(json.dumps(w),encoding='utf-8')
next(n for n in w['nodes'] if n['name']=='Validate Draft Edit')['parameters']['jsCode']=(root/'personal-lead-engine/validate-draft-edit.js').read_text(encoding='utf-8')
publish(w)
access=json.loads((root/'lead-finder/.lead-viewer-access.json').read_text())
auth='Basic '+base64.b64encode((access['username']+':'+access['password']).encode()).decode()
import urllib.parse
body=urllib.parse.urlencode({'token':'00000000-0000-0000-0000-000000000000','email_id':'0','confirmed':'yes','subject':'Origin check','body':'This is a diagnostic request using a nonexistent review token. It must never approve an application or send an email.'}).encode()
for origin in ['null','https://untrusted.example','https://n8n.rezzentech.com']:
 req=urllib.request.Request(base+'/webhook/personal-lead-engine',data=body,headers={'Authorization':auth,'Content-Type':'application/x-www-form-urlencoded','Origin':origin})
 with urllib.request.urlopen(req,timeout=30) as r:
  html=r.read().decode();assert 'Application not queued' in html
  if origin=='https://untrusted.example':assert 'Invalid request origin' in html
  else:assert 'Review expired' in html and 'Invalid request origin' not in html
 print('Origin test passed:',origin)
print('Opaque/canonical origins reach token checks; foreign origin rejected; nonexistent tokens never approve; no sends')
