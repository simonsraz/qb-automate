#!/bin/sh
python3 - <<'PY'
import json,subprocess
c=json.loads(subprocess.check_output(['docker','inspect','n8n-postgres-1']))[0];e=dict(v.split('=',1) for v in c['Config']['Env'] if '=' in v)
def sql(q,db=None):return subprocess.check_output(['docker','exec','n8n-postgres-1','psql','-U',e.get('POSTGRES_USER','postgres'),'-d',db or e.get('POSTGRES_DB','n8n'),'-At','-c',q],text=True)
nodes=json.loads(sql("SELECT nodes FROM workflow_entity WHERE id='pYo1jwk45ZxPPrH9';"))
for n in []:
 if n['name'] not in ['Send WhatsApp','Check number on whatsapp']:print(json.dumps({'name':n['name'],'parameters':n['parameters']}))
print(sql("SELECT pg_get_functiondef('reserve_paced_outreach(bigint,text,text,integer)'::regprocedure);",'universal_lead_engine'))
print(sql("SELECT column_name,data_type,column_default,is_nullable FROM information_schema.columns WHERE table_name='potential_leads';",'universal_lead_engine'))
PY