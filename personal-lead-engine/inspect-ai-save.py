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
w=api('workflows/X3nAfaenpJ5zlQUk')
n=next(n for n in w['nodes'] if 'WITH lock' in n.get('parameters',{}).get('query','') and 'personal_job_application_ai_runs' in n['parameters']['query'])
marker=" AND NOT EXISTS(SELECT 1 FROM outreach_emails e WHERE e.job_id=j.id AND e.attempt_count>0)"
extra="\n AND NOT (coalesce(j.application_instructions->>'manually_reviewed','false')='true' AND personal_application_instructions_ready(j))"
assert marker in n['parameters']['query']
if extra not in n['parameters']['query']:
 n['parameters']['query']=n['parameters']['query'].replace(marker,marker+extra);publish(w)
for node in w['nodes']:
 if 'personal_save_application_instructions' in node.get('parameters',{}).get('query',''):
  print(node['name'],node['parameters']['query'])
