#!/bin/sh
python3 - <<'PY'
import json, re, subprocess
c=json.loads(subprocess.check_output(['docker','inspect','n8n-postgres-1']))[0]
env=dict(v.split('=',1) for v in c['Config']['Env'] if '=' in v)
def sql(q):
 r=subprocess.run(['docker','exec','n8n-postgres-1','psql','-U',env.get('POSTGRES_USER','postgres'),'-d',env.get('POSTGRES_DB',env.get('POSTGRES_USER','postgres')),'-At','-c',q],capture_output=True,text=True)
 if r.returncode: raise RuntimeError(r.stderr)
 return r.stdout
def clean(value):
 if isinstance(value,dict): return {k:('[REDACTED]' if re.search(r'key|token|password|authorization|secret',k,re.I) else clean(v)) for k,v in value.items()}
 if isinstance(value,list): return [clean(v) for v in value]
 if isinstance(value,str):
  value=re.sub(r'(?i)(bearer\s+)[\w.\-]+',r'\1[REDACTED]',value)
  value=re.sub(r'(?i)((?:api[_-]?key|token|password|secret)\s*[:=]\s*)[\x22\x27][^\x22\x27]+[\x22\x27]',r'\1"[REDACTED]"',value)
  value=re.sub(r'(?i)([?&](?:key|api_key|token)=)[^&\s]+',r'\1[REDACTED]',value)
 return value
for line in sql("SELECT row_to_json(w) FROM (SELECT id,name,active,nodes,connections,settings FROM workflow_entity WHERE name='Universal AI Lead Finder V7 - Nationwide Automation') w;").splitlines():
 w=json.loads(line)
 print(json.dumps({'id':w['id'],'active':w['active']}))
 for n in w['nodes']:
  if n['name'] in ['Normalize Data','Check Page Progress','Filter Page Results','Filter Internal Duplicates']:
   print(json.dumps(clean(n)))
 print('Recent execution metadata:')
 print(sql("SELECT json_build_object('id',id,'status',status,'startedAt',\"startedAt\",'stoppedAt',\"stoppedAt\") FROM execution_entity WHERE \"workflowId\"='"+w['id']+"' ORDER BY id DESC LIMIT 8;"))
 print('Latest execution summary fields:')
 raw=sql("SELECT data FROM execution_data WHERE \"executionId\"=(SELECT max(id) FROM execution_entity WHERE \"workflowId\"='"+w['id']+"');")
 # n8n stores execution data as a flatted reference array. Resolve only summary fields.
 a=json.loads(raw)
 def resolve(v,depth=0):
  if depth>25:return None
  if isinstance(v,str) and v.isdigit() and int(v)<len(a):return resolve(a[int(v)],depth+1)
  if isinstance(v,dict):return {k:resolve(x,depth+1) for k,x in v.items()}
  if isinstance(v,list):return [resolve(x,depth+1) for x in v]
  return v
 root=resolve(a[0]); rd=root.get('resultData',{}).get('runData',{})
 print('Executed nodes:',list(rd))
 for name in ['Budget Summary','Unpack Claim','Execution Summary']:
  if name in rd:
   for item in rd[name]:
    for branch in item.get('data',{}).get('main',[]):
     for entry in branch or []:
      print(json.dumps({'node':name,'summary':{k:v for k,v in entry.get('json',{}).items() if k in ['reason','budget_granted','status','api_requests','prospects_saved','storage_approved','contact_storage_approved']}}))
PY
