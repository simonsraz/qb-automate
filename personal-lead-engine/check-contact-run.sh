#!/bin/sh
python3 - <<'PY'
import json,subprocess
r=subprocess.run(['docker','exec','-e','N8N_RUNNERS_ENABLED=false','-e','N8N_RUNNERS_BROKER_PORT=5689','n8n-n8n-1','n8n','execute','--id=267tuU6TqoURYodO','--rawOutput'],capture_output=True,text=True,timeout=240)
decoder=json.JSONDecoder()
for i,ch in enumerate(r.stdout):
 if ch!='{':continue
 try:
  obj,_=decoder.raw_decode(r.stdout[i:]);root=obj if 'resultData' in obj else obj.get('data',{})
  if 'resultData' not in root:continue
  data=root['resultData'];err=data.get('error',{});print(json.dumps({'exit_code':r.returncode,'nodes_executed':list(data.get('runData',{})),'last_node':data.get('lastNodeExecuted'),'error_node':err.get('node',{}).get('name'),'error_message':str(err.get('message',''))[:250]}));break
 except (ValueError,AttributeError):pass
c=json.loads(subprocess.check_output(['docker','inspect','n8n-postgres-1']))[0];e=dict(v.split('=',1) for v in c['Config']['Env'] if '=' in v)
q="SELECT json_build_object('contact_status',contact_status,'count',count(*)) FROM job_opportunities GROUP BY contact_status;SELECT json_build_object('email_status',status,'count',count(*)) FROM outreach_emails GROUP BY status;"
print(subprocess.check_output(['docker','exec','n8n-postgres-1','psql','-U',e.get('POSTGRES_USER','postgres'),'-d','rezzen_ai','-At','-c',q],text=True))
PY