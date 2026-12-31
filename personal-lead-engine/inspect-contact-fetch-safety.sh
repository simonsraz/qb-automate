#!/bin/sh
python3 - <<'PY'
import json,subprocess
c=json.loads(subprocess.check_output(['docker','inspect','n8n-postgres-1']))[0];e=dict(v.split('=',1) for v in c['Config']['Env'] if '=' in v)
w=json.loads(subprocess.check_output(['docker','exec','n8n-postgres-1','psql','-U',e.get('POSTGRES_USER','postgres'),'-d',e.get('POSTGRES_DB','n8n'),'-At','-c',"SELECT nodes FROM workflow_entity WHERE id='267tuU6TqoURYodO'"],text=True))
for n in w:
 if 'Safe' in n['name'] or 'Valid' in n['name'] or n['type']=='n8n-nodes-base.httpRequest':
  print(json.dumps({'name':n['name'],'type':n['type'],'parameters':n['parameters'] if n['type']=='n8n-nodes-base.code' else {k:v for k,v in n['parameters'].items() if k in ['url','options']}}))
PY