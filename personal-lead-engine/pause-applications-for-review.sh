#!/bin/sh
python3 - <<'PY'
import json,subprocess
c=json.loads(subprocess.check_output(['docker','inspect','n8n-postgres-1']))[0];e=dict(v.split('=',1) for v in c['Config']['Env'] if '=' in v)
q="UPDATE lead_engine_settings SET setting_value='false',updated_at=now() WHERE setting_key='EMAIL_SENDING_ENABLED';SELECT json_build_object('status',status,'count',count(*)) FROM outreach_emails GROUP BY status;"
print(subprocess.check_output(['docker','exec','n8n-postgres-1','psql','-U',e.get('POSTGRES_USER','postgres'),'-d','rezzen_ai','-v','ON_ERROR_STOP=1','-At','-c',q],text=True))
PY