#!/bin/sh
python3 - <<'PY'
import json,subprocess
c=json.loads(subprocess.check_output(['docker','inspect','n8n-postgres-1']))[0];e=dict(v.split('=',1) for v in c['Config']['Env'] if '=' in v)
def sql(q,db):return subprocess.check_output(['docker','exec','n8n-postgres-1','psql','-U',e.get('POSTGRES_USER','postgres'),'-d',db,'-v','ON_ERROR_STOP=1','-At','-c',q],text=True)
nodes=json.loads(sql("SELECT nodes FROM workflow_entity WHERE id='pYo1jwk45ZxPPrH9';",e.get('POSTGRES_DB','n8n')))
q=next(n['parameters']['query'] for n in nodes if n['name']=='Select Consented Lead')
r=sql('BEGIN; PREPARE candidate_check(bigint,boolean,boolean,text) AS '+q+" EXECUTE candidate_check(1,true,false,''); ROLLBACK;",'universal_lead_engine')
print(json.dumps({'selection_test_candidates':sum(1 for line in r.splitlines() if line.count('|')==7),'test_queue_changes_rolled_back':True}))
print(sql("SELECT json_build_object('attempts',count(*),'submitted',count(*) FILTER(WHERE status='submitted')) FROM whatsapp_outreach_logs WHERE business_id=1;",'universal_lead_engine'))
PY