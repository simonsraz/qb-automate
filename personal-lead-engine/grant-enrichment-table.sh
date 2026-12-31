#!/bin/sh
python3 - <<'PY'
import json,subprocess
c=json.loads(subprocess.check_output(['docker','inspect','n8n-postgres-1']))[0];e=dict(v.split('=',1) for v in c['Config']['Env'] if '=' in v)
q="DO $$ DECLARE r record; BEGIN FOR r IN SELECT grantee FROM information_schema.role_table_grants WHERE table_schema='public' AND table_name='job_opportunities' AND privilege_type='UPDATE' AND grantee<>'PUBLIC' LOOP EXECUTE format('GRANT SELECT,INSERT,UPDATE ON TABLE public.personal_email_enrichment_attempts TO %I',r.grantee); END LOOP; END $$;"
subprocess.run(['docker','exec','n8n-postgres-1','psql','-U',e.get('POSTGRES_USER','postgres'),'-d','rezzen_ai','-v','ON_ERROR_STOP=1','-c',q],check=True)
PY