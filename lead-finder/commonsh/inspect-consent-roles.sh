#!/bin/sh
python3 - <<'PY'
import json,subprocess
c=json.loads(subprocess.check_output(['docker','inspect','n8n-postgres-1']))[0];e=dict(v.split('=',1) for v in c['Config']['Env'] if '=' in v)
for db,table in [('universal_lead_engine','prospects'),('qb_whatsapp_crm','leads')]:
 q="SELECT json_build_object('role',grantee,'privilege',privilege_type) FROM information_schema.role_table_grants WHERE table_schema='public' AND table_name='"+table+"' ORDER BY grantee,privilege_type;"
 out=subprocess.check_output(['docker','exec','n8n-postgres-1','psql','-U',e.get('POSTGRES_USER','postgres'),'-d',db,'-At','-c',q],text=True)
 print(db);print(out)
PY