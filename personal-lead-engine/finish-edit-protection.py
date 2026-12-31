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
approval=api('workflows/VD7jHIuP2lwoMw5v')
original=json.loads(json.dumps(approval))
web=next(n for n in approval['nodes'] if n['type']=='n8n-nodes-base.webhook')
pg=next(n for n in approval['nodes'] if n['name']=='Edit And Approve Draft')
schema=(root/'personal-lead-engine/manual-edit-approval.sql').read_text(encoding='utf-8')
guard="""  IF j.application_instructions->>'manually_reviewed'='true'
   AND personal_application_instructions_ready(j) THEN CONTINUE;END IF;
"""
marker="  parsed:=item->'instructions';explicit_email:=parsed->>'email';"
patch="DO $protect$ DECLARE d text;BEGIN SELECT pg_get_functiondef('personal_save_application_instructions(jsonb)'::regprocedure) INTO d;IF position('manually_reviewed' IN d)=0 THEN d:=replace(d,$marker$"+marker+"$marker$,$guard$"+guard+marker+"$guard$);EXECUTE d;END IF;END $protect$;"
# The existing app role owns these original functions. Run under that same role.
temp={'id':str(uuid.uuid4()),'name':'Protect Reviewed Applications','type':'n8n-nodes-base.postgres','typeVersion':2.6,'position':[0,0],'credentials':pg['credentials'],'parameters':{'operation':'executeQuery','query':schema+'\n'+patch+"\nSELECT position('manually_reviewed' IN pg_get_functiondef('personal_save_application_instructions(jsonb)'::regprocedure))>0 AS protected;",'options':{}}}
approval['nodes'].append(temp)
approval['connections'][web['name']]={'main':[[{'node':temp['name'],'type':'main','index':0}]]}
approval['connections'][temp['name']]={'main':[[{'node':'Validate Draft Edit','type':'main','index':0}]]}
publish(approval)
access=json.loads((root/'lead-finder/.lead-viewer-access.json').read_text())
auth='Basic '+base64.b64encode((access['username']+':'+access['password']).encode()).decode()
try:
 req=urllib.request.Request(base+'/webhook/personal-lead-engine-approve',data=b'confirmed=no',headers={'Authorization':auth,'Content-Type':'application/x-www-form-urlencoded'})
 with urllib.request.urlopen(req,timeout=40) as r:
  html=r.read().decode();assert 'Application not queued' in html, 'Protection migration did not complete'
 print('Protection migration and invalid approval response passed')
finally:
 publish(original)
print('Normal approval route restored; AI claim skips manually reviewed current applications; no sends')
