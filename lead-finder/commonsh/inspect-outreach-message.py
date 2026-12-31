import json,subprocess
c=json.loads(subprocess.check_output(['docker','inspect','n8n-postgres-1']))[0];env=dict(v.split('=',1) for v in c['Config']['Env'] if '=' in v)
q="SELECT nodes FROM workflow_entity WHERE id='pYo1jwk45ZxPPrH9'"
nodes=json.loads(subprocess.check_output(['docker','exec','n8n-postgres-1','psql','-U',env.get('POSTGRES_USER','postgres'),'-d',env.get('POSTGRES_DB','n8n'),'-At','-c',q],text=True))
for n in nodes:
 if n['name']=='Settings':print(json.dumps({'name':n['name'],'code':n['parameters']['jsCode']},ensure_ascii=True))
