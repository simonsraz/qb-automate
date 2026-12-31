#!/bin/sh
python3 - <<'PY'
import json,subprocess
c=json.loads(subprocess.check_output(['docker','inspect','n8n-postgres-1']))[0];e=dict(v.split('=',1) for v in c['Config']['Env'] if '=' in v)
q="SELECT json_build_object('name',name,'nodes',nodes) FROM workflow_entity WHERE id='nt6j5Gjb7e61nWGm'"
r=subprocess.check_output(['docker','exec','n8n-postgres-1','psql','-U',e.get('POSTGRES_USER','postgres'),'-d',e.get('POSTGRES_DB','n8n'),'-At','-c',q],text=True)
for n in json.loads(r)['nodes']:
 code=n.get('parameters',{}).get('jsCode','')
 if n['name']=='Parse AI Result':print(code)
PY