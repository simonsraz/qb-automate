#!/bin/sh
python3 - <<'PY'
import json,subprocess
c=json.loads(subprocess.check_output(['docker','inspect','n8n-postgres-1']))[0];e=dict(v.split('=',1) for v in c['Config']['Env'] if '=' in v)
q="SELECT nodes FROM workflow_entity WHERE id='267tuU6TqoURYodO'"
w=json.loads(subprocess.check_output(['docker','exec','n8n-postgres-1','psql','-U',e.get('POSTGRES_USER','postgres'),'-d',e.get('POSTGRES_DB','n8n'),'-At','-c',q],text=True))
for n in w:
 if n['type']=='n8n-nodes-base.code' and any(s in n['name'].lower() for s in ['website','company','domain']):print(json.dumps({'name':n['name'],'code':n['parameters']['jsCode']}))
PY