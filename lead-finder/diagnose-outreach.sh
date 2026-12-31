#!/bin/sh
python3 - <<'PY'
import json,subprocess,re
pg=json.loads(subprocess.check_output(['docker','inspect','n8n-postgres-1']))[0];env=dict(v.split('=',1) for v in pg['Config']['Env'] if '=' in v)
def sql(q,db=None):
 return subprocess.check_output(['docker','exec','n8n-postgres-1','psql','-U',env.get('POSTGRES_USER','postgres'),'-d',db or env.get('POSTGRES_DB','n8n'),'-At','-c',q],text=True)
id='pYo1jwk45ZxPPrH9'
w=json.loads(sql("SELECT row_to_json(w) FROM workflow_entity w WHERE id='"+id+"';"))
settings=next(n['parameters']['jsCode'] for n in w['nodes'] if n['name']=='Settings')
print(json.dumps({'active':w['active'],'published_matches':w.get('activeVersionId')==w.get('versionId'),'settings':dict(re.findall(r'\b(live_enabled|daily_limit|start_hour|end_hour|verification_enabled):\s*(true|false|\d+)',settings)),'sender_disabled':next(n for n in w['nodes'] if n['name']=='Send WhatsApp').get('disabled',False)}))
print(sql("""SELECT json_build_object('bd_time',now() AT TIME ZONE 'Asia/Dhaka','in_window',extract(hour FROM now() AT TIME ZONE 'Asia/Dhaka')>=11 AND extract(hour FROM now() AT TIME ZONE 'Asia/Dhaka')<22,'qualified',count(*) FILTER(WHERE p.status='qualified'),'consented',count(*) FILTER(WHERE p.status='qualified' AND EXISTS(SELECT 1 FROM potential_leads l WHERE l.prospect_id=p.id AND l.consent AND length(trim(coalesce(l.consent_evidence,'')))>0))) FROM prospects p WHERE p.business_id=1 AND p.source<>'manual_test' AND NOT EXISTS(SELECT 1 FROM lead_business_exclusions x WHERE x.business_id=p.business_id AND x.match_key=regexp_replace(lower(p.name),'[^[:alnum:]]','','g'));""",'universal_lead_engine'))
print(sql("SELECT json_build_object('total_attempts',count(*),'submitted',count(*) FILTER(WHERE status='submitted'),'failed',count(*) FILTER(WHERE status='failed')) FROM whatsapp_outreach_logs WHERE business_id=1;",'universal_lead_engine'))
executions=[json.loads(s) for s in sql("SELECT json_build_object('id',id,'status',status,'started_at',\"startedAt\") FROM execution_entity WHERE \"workflowId\"='"+id+"' ORDER BY id DESC LIMIT 3;").splitlines()]
print(json.dumps({'recent_executions':executions}))
for execution in executions[:2]:
 raw=sql('SELECT data FROM execution_data WHERE "executionId"='+str(execution['id'])+';')
 if not raw.strip():continue
 a=json.loads(raw)
 def resolve(v,depth=0):
  if depth>35:return None
  if isinstance(v,str) and v.isdigit() and int(v)<len(a):return resolve(a[int(v)],depth+1)
  if isinstance(v,dict):return {k:resolve(x,depth+1) for k,x in v.items()}
  if isinstance(v,list):return [resolve(x,depth+1) for x in v]
  return v
 root=resolve(a[0]);rd=root.get('resultData',{}).get('runData',{})
 print(json.dumps({'execution_id':execution['id'],'executed_nodes':list(rd),'node_output_counts':{name:sum(len(branch or []) for run in entries for branch in run.get('data',{}).get('main',[])) for name,entries in rd.items()}}))
PY
