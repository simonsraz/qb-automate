#!/bin/sh
python3 - <<'PY'
import json,subprocess
c=json.loads(subprocess.check_output(['docker','inspect','n8n-postgres-1']))[0];e=dict(v.split('=',1) for v in c['Config']['Env'] if '=' in v)
def sql(q,db='rezzen_ai'):return subprocess.check_output(['docker','exec','n8n-postgres-1','psql','-U',e.get('POSTGRES_USER','postgres'),'-d',db,'-At','-c',q],text=True)
for line in sql("SELECT json_build_object('id',id,'nodes',nodes) FROM workflow_entity WHERE id IN ('V838vkGuKf1zi9zE','BdQAHptMDjB3az4V','267tuU6TqoURYodO')",e.get('POSTGRES_DB','n8n')).splitlines():
 w=json.loads(line)
 for n in w['nodes']:
  if n['name'] in ['Save TheirStack Jobs','Read Job Progress','Get Qualified Jobs','Save Contact Results']:print(json.dumps({'workflow':w['id'],'node':n['name'],'parameters':n['parameters']}))
print(sql("SELECT json_build_object('total',count(*),'high',count(*) FILTER(WHERE ai_score>=75),'website',count(*) FILTER(WHERE ai_score>=75 AND company_website IS NOT NULL),'manual',count(*) FILTER(WHERE ai_score>=75 AND ai_reason LIKE '%Manual application required%')) FROM job_opportunities; SELECT json_build_object('status',contact_status,'n',count(*)) FROM job_opportunities WHERE ai_score>=75 GROUP BY contact_status; SELECT json_build_object('column',column_name) FROM information_schema.columns WHERE table_name='job_opportunities';"))
PY