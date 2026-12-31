#!/bin/sh
python3 - <<'PY'
import json,subprocess
c=json.loads(subprocess.check_output(['docker','inspect','n8n-postgres-1']))[0];e=dict(x.split('=',1) for x in c['Config']['Env'] if '=' in x)
q="SELECT json_build_object('nodes',nodes,'connections',connections) FROM workflow_entity WHERE id='SRlMHPqOA0V9KQRV'"
w=json.loads(subprocess.check_output(['docker','exec','n8n-postgres-1','psql','-U',e.get('POSTGRES_USER','postgres'),'-d',e.get('POSTGRES_DB','n8n'),'-At','-c',q],text=True))
for n in w['nodes']:
 if n['name']=='OpenAI Bangla':
  code=n['parameters']['jsonBody'];print(code[-6500:])
 if n['name']=='Final Gate':print(json.dumps(n))
print(subprocess.check_output(['docker','exec','n8n-n8n-1','sh','-c','ls /home/node/.n8n/nodes/node_modules'],text=True))
PY