#!/bin/sh
python3 - <<'PY'
import json,subprocess
c=json.loads(subprocess.check_output(['docker','inspect','n8n-postgres-1']))[0];e=dict(v.split('=',1) for v in c['Config']['Env'] if '=' in v)
def sql(q):return subprocess.check_output(['docker','exec','n8n-postgres-1','psql','-U',e.get('POSTGRES_USER','postgres'),'-d',e.get('POSTGRES_DB','n8n'),'-At','-c',q],text=True)
id=sql("SELECT id FROM execution_entity WHERE \"workflowId\"='tIi7dicQQMSs4ezx' AND status='error' ORDER BY id DESC LIMIT 1;").strip()
raw=sql('SELECT data FROM execution_data WHERE "executionId"='+id+';')
if raw.strip():
 a=json.loads(raw)
 def resolve(v,d=0):
  if d>30:return None
  if isinstance(v,str) and v.isdigit() and int(v)<len(a):return resolve(a[int(v)],d+1)
  if isinstance(v,dict):return {k:resolve(x,d+1) for k,x in v.items()}
  if isinstance(v,list):return [resolve(x,d+1) for x in v]
  return v
 root=resolve(a[0]);print(json.dumps({'root_keys':list(root),'result_keys':list(root.get('resultData',{}))}));r=root.get('resultData',{})
 print(json.dumps({'nodes':{k:[{'error':x.get('error',{}).get('message'),'description':x.get('error',{}).get('description')} for x in v] for k,v in r.get('runData',{}).items()}}))
 print(json.dumps({'execution':id,'last_node':r.get('lastNodeExecuted'),'message':r.get('error',{}).get('message'),'description':r.get('error',{}).get('description')}))
else:
 print('No retained execution data; reading container error lines')
 r=subprocess.check_output(['docker','logs','--tail','50','n8n-n8n-1'],text=True,stderr=subprocess.STDOUT)
 for line in r.splitlines():
  if any(x in line.lower() for x in ['parameter','syntax','cast','consent','column','error in']):print(line[:400])
logs=subprocess.check_output(['docker','logs','--tail','70','n8n-n8n-1'],text=True,stderr=subprocess.STDOUT)
for line in logs.splitlines():
 if any(x in line.lower() for x in ['error','parameter','consent','syntax','column','invalid','undefined']):print(line[:500])
PY
