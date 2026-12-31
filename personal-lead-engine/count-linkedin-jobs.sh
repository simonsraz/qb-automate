#!/bin/sh
python3 - <<'PY'
import json,subprocess
c=json.loads(subprocess.check_output(['docker','inspect','n8n-postgres-1']))[0];e=dict(v.split('=',1) for v in c['Config']['Env'] if '=' in v)
q="SELECT json_build_object('linkedin_jobs',count(*)) FROM job_opportunities j JOIN job_sources s ON s.id=j.source_id WHERE s.name='LinkedIn - Public Search';SELECT json_build_object('emails_sent',count(*) FILTER(WHERE status='sent'),'drafts',count(*) FILTER(WHERE status='draft')) FROM outreach_emails;"
print(subprocess.check_output(['docker','exec','n8n-postgres-1','psql','-U',e.get('POSTGRES_USER','postgres'),'-d','rezzen_ai','-At','-c',q],text=True))
PY