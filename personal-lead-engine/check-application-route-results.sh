#!/bin/sh
python3 - <<'PY'
import json,subprocess
c=json.loads(subprocess.check_output(['docker','inspect','n8n-postgres-1']))[0];e=dict(v.split('=',1) for v in c['Config']['Env'] if '=' in v)
q="SELECT json_build_object('provider','hunter','status',status,'n',count(*)) FROM personal_email_enrichment_attempts GROUP BY status; SELECT json_build_object('provider','prospeo','status',status,'n',count(*)) FROM personal_prospeo_attempts GROUP BY status; SELECT json_build_object('emails',count(DISTINCT lower(contact_email)),'valid',count(DISTINCT lower(contact_email)) FILTER(WHERE verification_status='valid')) FROM job_opportunities;SELECT json_build_object('sent',count(*) FILTER(WHERE status='sent'),'draft',count(*) FILTER(WHERE status='draft')) FROM outreach_emails;"
print(subprocess.check_output(['docker','exec','n8n-postgres-1','psql','-U',e.get('POSTGRES_USER','postgres'),'-d','rezzen_ai','-At','-c',q],text=True))
PY