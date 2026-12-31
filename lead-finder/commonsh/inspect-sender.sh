#!/bin/sh
python3 - <<'PY'
import json,subprocess
c=json.loads(subprocess.check_output(['docker','inspect','n8n-postgres-1']))[0];e=dict(v.split('=',1) for v in c['Config']['Env'] if '=' in v)
a=subprocess.check_output(['docker','exec','n8n-postgres-1','psql','-U',e.get('POSTGRES_USER','postgres'),'-d',e.get('POSTGRES_DB','n8n'),'-At','-c',"SELECT nodes FROM workflow_entity WHERE id='pYo1jwk45ZxPPrH9';"],text=True)
for n in json.loads(a):
 if n['name']=='Send WhatsApp':print(json.dumps({'type':n['type'],'typeVersion':n['typeVersion'],'parameters':n['parameters']}))
PY