#!/bin/sh
python3 - <<'PY'
import json,subprocess
c=json.loads(subprocess.check_output(['docker','inspect','n8n-postgres-1']))[0];e=dict(v.split('=',1) for v in c['Config']['Env'] if '=' in v)
def sql(q,db):return subprocess.check_output(['docker','exec','n8n-postgres-1','psql','-U',e.get('POSTGRES_USER','postgres'),'-d',db,'-At','-c',q],text=True)
print(sql("SELECT pg_get_functiondef('reserve_paced_outreach(bigint,text,text,integer)'::regprocedure)",'universal_lead_engine'))
nodes=json.loads(sql("SELECT nodes FROM workflow_entity WHERE id='pYo1jwk45ZxPPrH9'",e.get('POSTGRES_DB','n8n')))
for n in nodes:
 if 'lead_has_consent' in n.get('parameters',{}).get('query','') or n['name'] in ['Save Verification','Save CRM Screening','Send WhatsApp']: print(json.dumps(n))
print(sql("SELECT connections FROM workflow_entity WHERE id='pYo1jwk45ZxPPrH9'",e.get('POSTGRES_DB','n8n')))
PY