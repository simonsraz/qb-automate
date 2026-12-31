#!/bin/sh
python3 - <<'PY'
import json,subprocess
c=json.loads(subprocess.check_output(['docker','inspect','n8n-postgres-1']))[0];e=dict(v.split('=',1) for v in c['Config']['Env'] if '=' in v)
def sql(q,db='rezzen_ai'):return subprocess.check_output(['docker','exec','n8n-postgres-1','psql','-U',e.get('POSTGRES_USER','postgres'),'-d',db,'-At','-c',q],text=True)
for line in sql("SELECT json_build_object('name',name,'nodes',nodes) FROM workflow_entity WHERE id IN ('nt6j5Gjb7e61nWGm','BxUyHc5ECTcopH5G')",e.get('POSTGRES_DB','n8n')).splitlines():
 w=json.loads(line)
 for n in w['nodes']:
  if n['name']=='Job Pre-Filter':
   code=n['parameters']['jsCode'];start=code.index('// 9.');end=code.index('// 12.');print(code[start:end]);start=code.index('// 13.');end=code.index('// 14.');print(code[start:end])
  if n['name']=='Validate Email Draft':print(n['parameters']['jsCode'][-2100:])
print(sql("SELECT json_build_object('id',id,'title',title,'company',company,'url',url,'description',left(description,14000),'reason',ai_reason,'score',ai_score,'contact_source',contact_source,'contact_evidence',contact_evidence,'contact_source_url',contact_source_url) FROM job_opportunities WHERE verification_status='valid' AND contact_email IS NOT NULL"))
PY