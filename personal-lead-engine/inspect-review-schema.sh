#!/bin/sh
python3 - <<'PY'
import json,subprocess
c=json.loads(subprocess.check_output(['docker','inspect','n8n-postgres-1']))[0];e=dict(v.split('=',1) for v in c['Config']['Env'] if '=' in v)
def sql(q,db='rezzen_ai'):return subprocess.check_output(['docker','exec','n8n-postgres-1','psql','-U',e.get('POSTGRES_USER','postgres'),'-d',db,'-At','-c',q],text=True)
print(sql("SELECT conname,pg_get_constraintdef(oid) FROM pg_constraint WHERE conrelid IN ('job_opportunities'::regclass,'outreach_emails'::regclass) AND contype='c'"))
for line in sql("SELECT json_build_object('name',name,'parameters',parameters) FROM (SELECT n->>'name' name,n->'parameters' parameters FROM workflow_entity w CROSS JOIN LATERAL jsonb_array_elements(w.nodes::jsonb) n WHERE w.id='267tuU6TqoURYodO') x WHERE name IN ('Original Job Page Available?','Fetch Original Job Page','Job Claimed?','Verify Recruitment Contact')",e.get('POSTGRES_DB','n8n')).splitlines():print(line)
PY