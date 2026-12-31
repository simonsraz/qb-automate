#!/bin/sh
python3 - <<'PY'
import json,subprocess
c=json.loads(subprocess.check_output(['docker','inspect','n8n-postgres-1']))[0];e=dict(v.split('=',1) for v in c['Config']['Env'] if '=' in v)
q='GRANT SELECT,INSERT,UPDATE,DELETE ON TABLE public.whatsapp_contact_optouts TO qb_crm_user;'
subprocess.check_call(['docker','exec','n8n-postgres-1','psql','-U',e.get('POSTGRES_USER','postgres'),'-d','qb_whatsapp_crm','-v','ON_ERROR_STOP=1','-At','-c',q])
print(json.dumps({'table':'whatsapp_contact_optouts','application_role':'qb_crm_user','public_grants_added':False}))
PY