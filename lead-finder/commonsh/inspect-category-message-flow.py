import json,subprocess
c=json.loads(subprocess.check_output(['docker','inspect','n8n-postgres-1']))[0];env=dict(v.split('=',1) for v in c['Config']['Env'] if '=' in v)
nodes=json.loads(subprocess.check_output(['docker','exec','n8n-postgres-1','psql','-U',env.get('POSTGRES_USER','postgres'),'-d',env.get('POSTGRES_DB','n8n'),'-At','-c',"SELECT nodes FROM workflow_entity WHERE id='pYo1jwk45ZxPPrH9'"],text=True))
for n in nodes:
 if n['type']=='n8n-nodes-base.postgres' or n['type']=='n8n-nodes-base.code':
  if n['name']=='Settings':continue
  print(json.dumps({'name':n['name'],'parameters':n['parameters']},ensure_ascii=True))
print(subprocess.check_output(['docker','exec','n8n-postgres-1','psql','-U',env.get('POSTGRES_USER','postgres'),'-d',env.get('POSTGRES_DB','n8n'),'-At','-c',"SELECT connections FROM workflow_entity WHERE id='pYo1jwk45ZxPPrH9'"],text=True))
