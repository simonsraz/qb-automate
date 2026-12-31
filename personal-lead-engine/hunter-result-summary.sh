#!/bin/sh
python3 - <<'PY'
import json,subprocess
c=json.loads(subprocess.check_output(['docker','inspect','n8n-postgres-1']))[0];e=dict(v.split('=',1) for v in c['Config']['Env'] if '=' in v)
q="SELECT json_build_object('company',company,'has_email',contact_email IS NOT NULL,'contact_status',contact_status,'verification_status',verification_status,'kind',contact_kind,'has_source',contact_source_url IS NOT NULL) FROM job_opportunities WHERE contact_source='hunter';SELECT json_build_object('sending_enabled',setting_value) FROM lead_engine_settings WHERE setting_key='EMAIL_SENDING_ENABLED';"
print(subprocess.check_output(['docker','exec','n8n-postgres-1','psql','-U',e.get('POSTGRES_USER','postgres'),'-d','rezzen_ai','-At','-c',q],text=True))
PY