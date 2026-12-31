#!/bin/sh
python3 - <<'PY'
import json,subprocess
c=json.loads(subprocess.check_output(['docker','inspect','n8n-postgres-1']))[0];e=dict(v.split('=',1) for v in c['Config']['Env'] if '=' in v)
def sql(q,db='universal_lead_engine'):
 return subprocess.check_output(['docker','exec','n8n-postgres-1','psql','-U',e.get('POSTGRES_USER','postgres'),'-d',db,'-At','-c',q],text=True)
print(sql("SELECT json_build_object('time_dhaka',now() AT TIME ZONE 'Asia/Dhaka','total_attempts',count(*),'submitted',count(*) FILTER(WHERE status='submitted'),'failed',count(*) FILTER(WHERE status='failed'),'unknown',count(*) FILTER(WHERE status='unknown'),'pending',count(*) FILTER(WHERE status IN ('pending','sending')),'today',count(*) FILTER(WHERE (created_at AT TIME ZONE 'Asia/Dhaka')::date=(now() AT TIME ZONE 'Asia/Dhaka')::date)) FROM whatsapp_outreach_logs WHERE business_id=1;"))
print(sql("SELECT json_build_object('next_allowed_dhaka',outreach_next_allowed_at AT TIME ZONE 'Asia/Dhaka') FROM business_profiles WHERE id=1;"))
db=e.get('POSTGRES_DB','n8n')
print(sql("SELECT json_build_object('active',active,'published',\"versionId\"=\"activeVersionId\") FROM workflow_entity WHERE id='pYo1jwk45ZxPPrH9';",db))
executions=[json.loads(s) for s in sql("SELECT json_build_object('id',id,'status',status) FROM execution_entity WHERE \"workflowId\"='pYo1jwk45ZxPPrH9' ORDER BY id DESC LIMIT 2;",db).splitlines()]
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
 print(json.dumps({'execution':execution['id'],'node_counts':{name:sum(len(branch or []) for run in entries for branch in run.get('data',{}).get('main',[])) for name,entries in rd.items()},'error_node':result.get('error',{}).get('node',{}).get('name')}))
PY
