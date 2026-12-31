import json,subprocess
c=json.loads(subprocess.check_output(['docker','inspect','n8n-postgres-1']))[0];env=dict(v.split('=',1) for v in c['Config']['Env'] if '=' in v)
q="SELECT jsonb_build_object('id',id,'company',company,'title',title,'route',application_instructions->>'route','missing',application_instructions->'missing_fields') FROM job_opportunities WHERE application_instructions->>'status'='needs_information'"
print(subprocess.check_output(['docker','exec','n8n-postgres-1','psql','-U',env.get('POSTGRES_USER','postgres'),'-d','rezzen_ai','-At','-c',q],text=True))
