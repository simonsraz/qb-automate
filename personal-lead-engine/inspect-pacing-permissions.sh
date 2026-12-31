#!/bin/sh
python3 - <<'PY'
import json,subprocess
c=json.loads(subprocess.check_output(['docker','inspect','n8n-postgres-1']))[0];e=dict(v.split('=',1) for v in c['Config']['Env'] if '=' in v)
q="SELECT grantee,table_name,string_agg(privilege_type,',') FROM information_schema.role_table_grants WHERE table_name IN ('job_opportunities','outreach_emails','lead_engine_settings','personal_application_pacing') GROUP BY grantee,table_name ORDER BY grantee,table_name;SELECT json_build_object('credential_refs',n->'credentials') FROM workflow_entity w CROSS JOIN LATERAL jsonb_array_elements(w.nodes::jsonb)n WHERE w.id='DFwjA5pKyCvZxRSx' AND n->>'name'='Claim Approved Email';"
for db in ['rezzen_ai',e.get('POSTGRES_DB','n8n')]:
 r=subprocess.run(['docker','exec','n8n-postgres-1','psql','-U',e.get('POSTGRES_USER','postgres'),'-d',db,'-At','-c',q.split(';')[0]+';' if db=='rezzen_ai' else q.split(';')[1]+';'],capture_output=True,text=True);print(r.stdout)
PY