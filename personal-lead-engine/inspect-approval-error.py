import json,subprocess
c=json.loads(subprocess.check_output(['docker','inspect','n8n-postgres-1']))[0];env=dict(v.split('=',1) for v in c['Config']['Env'] if '=' in v)
def sql(q,db=None):return subprocess.check_output(['docker','exec','n8n-postgres-1','psql','-U',env.get('POSTGRES_USER','postgres'),'-d',db or env.get('POSTGRES_DB','n8n'),'-At','-c',q],text=True)
for line in sql("SELECT json_build_object('id',id,'status',status) FROM execution_entity WHERE \"workflowId\"='VD7jHIuP2lwoMw5v' ORDER BY id DESC LIMIT 4").splitlines():
 ex=json.loads(line);raw=sql('SELECT data FROM execution_data WHERE "executionId"='+str(ex['id']))
 if not raw.strip():print(ex);continue
 a=json.loads(raw)
 def resolve(v,d=0):
  if d>35:return None
  if isinstance(v,str) and v.isdigit() and int(v)<len(a):return resolve(a[int(v)],d+1)
  if isinstance(v,dict):return {k:resolve(x,d+1) for k,x in v.items()}
  if isinstance(v,list):return [resolve(x,d+1) for x in v]
  return v
 r=resolve(a[0]).get('resultData',{});err=r.get('error',{})
 print(json.dumps({'id':ex['id'],'status':ex['status'],'node':err.get('node',{}).get('name'),'message':str(err.get('message',''))[:160]}))
print(sql("SELECT json_build_object('status',status,'n',count(*)) FROM outreach_emails GROUP BY status",'rezzen_ai'))
