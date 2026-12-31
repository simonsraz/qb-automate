#!/bin/sh
python3 - <<'PY'
import json,subprocess
def execute(wid):
 r=subprocess.run(['docker','exec','-e','N8N_RUNNERS_ENABLED=false','-e','N8N_RUNNERS_BROKER_PORT=5689','n8n-n8n-1','n8n','execute','--id='+wid,'--rawOutput'],capture_output=True,text=True,timeout=240)
 decoder=json.JSONDecoder()
 for i,ch in enumerate(r.stdout):
  if ch!='{':continue
  try:
   obj,_=decoder.raw_decode(r.stdout[i:]);root=obj if 'resultData' in obj else obj.get('data',{})
   if 'resultData' not in root:continue
   d=root['resultData'];rd=d.get('runData',{});err=d.get('error',{})
   out={'workflow':wid,'last_node':d.get('lastNodeExecuted'),'failed':bool(err),'nodes_executed':list(rd)}
   for name,fields in [('Cache Company Email Candidates',['candidates_saved']),('Cache Verification Result',['status']),('Cache Local Rejection',['status']),('Reuse Verified Company Contacts',['jobs_updated'])]:
    rows=rd.get(name,[{}])[-1].get('data',{}).get('main',[[]])[0]
    if rows:out[name]={k:rows[0].get('json',{}).get(k) for k in fields}
   if err:out['error_node']=err.get('node',{}).get('name');out['error_message']=str(err.get('message',''))[:160]
   print(json.dumps(out));return not bool(err)
  except (ValueError,AttributeError):pass
 raise RuntimeError('Missing execution result')
assert execute('q0SS4y5kmeCaY96R')
assert execute('SuzR5MAhsH9cyM8f')
c=json.loads(subprocess.check_output(['docker','inspect','n8n-postgres-1']))[0];e=dict(v.split('=',1) for v in c['Config']['Env'] if '=' in v)
q="SELECT json_build_object('company_status',identity_status,'n',count(*)) FROM personal_company_directory GROUP BY identity_status; SELECT json_build_object('origin',origin,'verification',status,'n',count(*)) FROM personal_company_emails GROUP BY origin,status;SELECT json_build_object('sent',count(*) FILTER(WHERE status='sent')) FROM outreach_emails;"
print(subprocess.check_output(['docker','exec','n8n-postgres-1','psql','-U',e.get('POSTGRES_USER','postgres'),'-d','rezzen_ai','-At','-c',q],text=True))
PY
