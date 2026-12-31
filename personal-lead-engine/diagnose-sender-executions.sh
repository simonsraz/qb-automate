#!/bin/sh
python3 - <<'PY'
import json,subprocess
c=json.loads(subprocess.check_output(['docker','inspect','n8n-postgres-1']))[0];e=dict(v.split('=',1) for v in c['Config']['Env'] if '=' in v)
def sql(q,db='universal_lead_engine'):
 return subprocess.check_output(['docker','exec','n8n-postgres-1','psql','-U',e.get('POSTGRES_USER','postgres'),'-d',db,'-At','-c',q],text=True)
db=e.get('POSTGRES_DB','n8n')
print(sql("SELECT json_build_object('active',active,'published',\"versionId\"=\"activeVersionId\") FROM workflow_entity WHERE id='DFwjA5pKyCvZxRSx';",db))
executions=[json.loads(s) for s in sql("SELECT json_build_object('id',id,'status',status) FROM execution_entity WHERE \"workflowId\"='DFwjA5pKyCvZxRSx' ORDER BY id DESC LIMIT 2;",db).splitlines()]
print(json.dumps({'executions':executions}))
for execution in executions:
 raw=sql('SELECT data FROM execution_data WHERE "executionId"='+str(execution['id'])+';',db)
 if not raw.strip():continue
 a=json.loads(raw)
 def resolve(v,depth=0):
  if depth>35:return None
  if isinstance(v,str) and v.isdigit() and int(v)<len(a):return resolve(a[int(v)],depth+1)
  if isinstance(v,dict):return {k:resolve(x,depth+1) for k,x in v.items()}
  if isinstance(v,list):return [resolve(x,depth+1) for x in v]
  return v
 result=resolve(a[0]).get('resultData',{});rd=result.get('runData',{})
 print(json.dumps({'execution':execution['id'],'node_counts':{name:sum(len(branch or []) for run in entries for branch in run.get('data',{}).get('main',[])) for name,entries in rd.items()},'error_node':result.get('error',{}).get('node',{}).get('name'),'error_message':result.get('error',{}).get('message')}))
PY
