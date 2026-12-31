#!/bin/sh
python3 - <<'PY'
import json,subprocess
c=json.loads(subprocess.check_output(['docker','inspect','n8n-postgres-1']))[0];e=dict(v.split('=',1) for v in c['Config']['Env'] if '=' in v)
q="SELECT json_build_object('source',s.name,'collected',count(j.id)) FROM job_sources s LEFT JOIN job_opportunities j ON j.source_id=s.id WHERE s.name IN ('Remotive','We Work Remotely - All Other','We Work Remotely - Sales and Marketing','We Work Remotely - DevOps') GROUP BY s.name;SELECT json_build_object('total_jobs',count(*),'valid_contacts',count(*) FILTER(WHERE verification_status='valid' AND contact_email IS NOT NULL),'approved_contacts',count(*) FILTER(WHERE contact_status='approved' AND contact_reviewed_at IS NOT NULL)) FROM job_opportunities;"
print(subprocess.check_output(['docker','exec','n8n-postgres-1','psql','-U',e.get('POSTGRES_USER','postgres'),'-d','rezzen_ai','-At','-c',q],text=True))
PY