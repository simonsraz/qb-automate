#!/bin/sh
python3 - <<'PY'
import json,subprocess
c=json.loads(subprocess.check_output(['docker','inspect','n8n-postgres-1']))[0];e=dict(v.split('=',1) for v in c['Config']['Env'] if '=' in v)
def sql(q,db='rezzen_ai'):return subprocess.check_output(['docker','exec','n8n-postgres-1','psql','-U',e.get('POSTGRES_USER','postgres'),'-d',db,'-At','-c',q],text=True)
print(sql("SELECT json_build_object('status',contact_status,'verification',verification_status,'reviewed',contact_reviewed_at IS NOT NULL,'count',count(*)) FROM job_opportunities WHERE contact_email IS NOT NULL GROUP BY 1=1,contact_status,verification_status,contact_reviewed_at IS NOT NULL;SELECT json_build_object('email_status',status,'count',count(*)) FROM outreach_emails GROUP BY status;SELECT json_build_object('key',setting_key,'value',setting_value) FROM lead_engine_settings WHERE setting_key IN ('EMAIL_SENDING_ENABLED','DAILY_EMAIL_LIMIT','NEXT_APPLICATION_AT');"))
print(sql("SELECT column_name,data_type FROM information_schema.columns WHERE table_name='job_sources' ORDER BY ordinal_position"))
print(sql("SELECT * FROM job_sources LIMIT 20"))
w=json.loads(sql("SELECT json_build_object('nodes',nodes,'connections',connections) FROM workflow_entity WHERE id='o9zQ7eGKL3Q6fmzx'",e.get('POSTGRES_DB','n8n')))
for n in w['nodes']:
 if n['name'] in ['Save Opportunities','Normalize We Work Remotely - Programming','Filter & Remove Duplicate Jobs','Normalize Himalayas AI automation','Normalize Remote OK']:print(json.dumps({'node':n['name'],'parameters':n['parameters']}))
print(json.dumps(w['connections']))
print(sql("SELECT json_build_object('status',status,'started',\"startedAt\") FROM execution_entity WHERE \"workflowId\"='DFwjA5pKyCvZxRSx' ORDER BY id DESC LIMIT 2",e.get('POSTGRES_DB','n8n')))
PY