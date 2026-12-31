#!/bin/sh
python3 - <<'PY'
import json,subprocess
c=json.loads(subprocess.check_output(['docker','inspect','n8n-postgres-1']))[0];e=dict(v.split('=',1) for v in c['Config']['Env'] if '=' in v)
def sql(q,db='rezzen_ai'):return subprocess.check_output(['docker','exec','n8n-postgres-1','psql','-U',e.get('POSTGRES_USER','postgres'),'-d',db,'-At','-v','ON_ERROR_STOP=1','-c',q],text=True)
print(sql("SELECT json_build_object('setting',setting_key,'value',setting_value) FROM lead_engine_settings WHERE setting_key IN ('EMAIL_SENDING_ENABLED','DAILY_EMAIL_LIMIT');SELECT json_build_object('contact_status',contact_status,'verification',verification_status,'reviewed',contact_reviewed_at IS NOT NULL,'count',count(*)) FROM job_opportunities WHERE contact_email IS NOT NULL GROUP BY contact_status,verification_status,contact_reviewed_at IS NOT NULL;SELECT json_build_object('email_status',status,'count',count(*)) FROM outreach_emails GROUP BY status;SELECT json_build_object('company_identity',identity_status,'count',count(*)) FROM personal_company_directory GROUP BY identity_status;SELECT json_build_object('cached_email_status',status,'count',count(*)) FROM personal_company_emails GROUP BY status;"))
db=e.get('POSTGRES_DB','n8n')
for wid in ['DFwjA5pKyCvZxRSx','BxUyHc5ECTcopH5G','267tuU6TqoURYodO','q0SS4y5kmeCaY96R','SuzR5MAhsH9cyM8f']:
 print(sql("SELECT json_build_object('workflow',name,'active',active,'published',\"versionId\"=\"activeVersionId\") FROM workflow_entity WHERE id='"+wid+"'",db))
 executions=[json.loads(s) for s in sql("SELECT json_build_object('id',id,'status',status,'started',\"startedAt\") FROM execution_entity WHERE \"workflowId\"='"+wid+"' ORDER BY id DESC LIMIT 2",db).splitlines()]
 for ex in executions:
  raw=sql('SELECT data FROM execution_data WHERE "executionId"='+str(ex['id']),db)
  if not raw.strip():print(json.dumps(ex));continue
  a=json.loads(raw)
  def resolve(v,d=0):
   if d>35:return None
   if isinstance(v,str) and v.isdigit() and int(v)<len(a):return resolve(a[int(v)],d+1)
   if isinstance(v,dict):return {k:resolve(x,d+1) for k,x in v.items()}
   if isinstance(v,list):return [resolve(x,d+1) for x in v]
   return v
  r=resolve(a[0]).get('resultData',{})
  ex['node_counts']={name:sum(len(b or []) for run in entries for b in run.get('data',{}).get('main',[])) for name,entries in r.get('runData',{}).items()}
  ex['error_node']=r.get('error',{}).get('node',{}).get('name');ex['has_error']=bool(r.get('error'))
  print(json.dumps(ex))
PY