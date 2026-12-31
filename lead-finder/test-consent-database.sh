#!/bin/sh
python3 /dev/fd/3 3<<'PY'
import json,sys,base64,subprocess
p=json.loads(base64.b64decode(sys.stdin.read()));c=json.loads(subprocess.check_output(['docker','inspect','n8n-postgres-1']))[0];e=dict(v.split('=',1) for v in c['Config']['Env'] if '=' in v)
r=subprocess.run(['docker','exec','-i','n8n-postgres-1','psql','-U',e.get('POSTGRES_USER','postgres'),'-d','universal_lead_engine','-v','ON_ERROR_STOP=1','-At'],input=p['sql'],text=True,capture_output=True)
print(r.stdout);print(r.stderr);sys.exit(r.returncode)
PY