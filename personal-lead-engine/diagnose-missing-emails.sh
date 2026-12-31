#!/bin/sh
python3 - <<'PY'
import json,subprocess
c=json.loads(subprocess.check_output(['docker','inspect','n8n-postgres-1']))[0];e=dict(v.split('=',1) for v in c['Config']['Env'] if '=' in v)
def sql(q,db='rezzen_ai'):return subprocess.check_output(['docker','exec','n8n-postgres-1','psql','-U',e.get('POSTGRES_USER','postgres'),'-d',db,'-At','-c',q],text=True)
print(sql("SELECT json_build_object('contact_status',contact_status,'count',count(*),'with_website',count(*) FILTER(WHERE company_website IS NOT NULL),'with_email',count(*) FILTER(WHERE contact_email IS NOT NULL)) FROM job_opportunities WHERE ai_score>=75 GROUP BY contact_status"))
print(sql("SELECT json_build_object('company',company,'status',contact_status,'error',contact_last_error,'has_website',company_website IS NOT NULL) FROM job_opportunities WHERE ai_score>=75 AND contact_checked_at IS NOT NULL ORDER BY contact_checked_at DESC LIMIT 5"))
nodes=json.loads(sql("SELECT nodes FROM workflow_entity WHERE id='267tuU6TqoURYodO'",e.get('POSTGRES_DB','n8n')))
for n in nodes:
 if n['name'] in ['Extract Employer Domain Evidence','Prepare Verification Page','Search Company Website']:
  params=n['parameters'];print(json.dumps({'node':n['name'],'code':params.get('jsCode'),'body':params.get('bodyParameters'),'jsonBody':params.get('jsonBody')}))
PY