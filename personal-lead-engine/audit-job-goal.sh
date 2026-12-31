#!/bin/sh
python3 - <<'PY'
import json,subprocess,re
c=json.loads(subprocess.check_output(['docker','inspect','n8n-postgres-1']))[0];e=dict(v.split('=',1) for v in c['Config']['Env'] if '=' in v)
def sql(q,db):return subprocess.check_output(['docker','exec','n8n-postgres-1','psql','-U',e.get('POSTGRES_USER','postgres'),'-d',db,'-At','-c',q],text=True)
for db in ['rezzen_ai','universal_lead_engine']:
 found=sql("SELECT count(*) FROM information_schema.tables WHERE table_schema='public' AND table_name='job_opportunities'",db).strip()
 if found!='1':continue
 print('DATABASE '+db)
 print(sql("SELECT json_build_object('table',table_name,'column',column_name,'type',data_type) FROM information_schema.columns WHERE table_name IN ('job_opportunities','outreach_emails','lead_engine_settings') ORDER BY table_name,ordinal_position",db))
 print(sql("SELECT json_build_object('total',count(*),'pending_ai',count(*) FILTER(WHERE ai_status='pending'),'analyzed',count(*) FILTER(WHERE ai_status='analyzed'),'score_75_plus',count(*) FILTER(WHERE ai_score>=75),'approved_contact',count(*) FILTER(WHERE contact_status='approved'),'pending_contact',count(*) FILTER(WHERE coalesce(contact_status,'pending')='pending')) FROM job_opportunities",db))
 print(sql("SELECT json_build_object('status',status,'count',count(*)) FROM outreach_emails GROUP BY status",db))
 print(sql("SELECT json_build_object('key',setting_key,'value',setting_value) FROM lead_engine_settings WHERE setting_key IN ('DAILY_EMAIL_LIMIT','EMAIL_SENDING_ENABLED')",db))
for line in sql("SELECT json_build_object('name',name,'nodes',nodes) FROM workflow_entity WHERE id IN ('nt6j5Gjb7e61nWGm','BxUyHc5ECTcopH5G')",e.get('POSTGRES_DB','n8n')).splitlines():
 w=json.loads(line)
 for n in w['nodes']:
  if n['name'] in ['Job Pre-Filter','Evaluate Job with AI1','Generate Email with Ollama','Validate Email Draft']:
   params=n['parameters'];out={k:v for k,v in params.items() if k in ['jsCode','jsonBody','bodyParameters']};print(json.dumps({'workflow':w['name'],'node':n['name'],'parameters':out},ensure_ascii=False))
result=subprocess.run(['docker','exec','n8n-n8n-1','sh','-c',"test -s /files/attachments/Razib_Kumar_Biswas_CV.pdf && head -c 5 /files/attachments/Razib_Kumar_Biswas_CV.pdf"],capture_output=True,text=True)
print(json.dumps({'cv_exists_and_pdf_header':result.returncode==0 and result.stdout=='%PDF-'}))
PY