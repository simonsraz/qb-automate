import json,subprocess
c=json.loads(subprocess.check_output(['docker','inspect','n8n-postgres-1']))[0];e=dict(v.split('=',1) for v in c['Config']['Env'] if '=' in v)
q="SELECT column_name,data_type,udt_name FROM information_schema.columns WHERE table_name='outreach_emails' AND column_name='status';SELECT conname,pg_get_constraintdef(oid) FROM pg_constraint WHERE conrelid='outreach_emails'::regclass;SELECT pg_get_functiondef('personal_save_application_instructions(jsonb)'::regprocedure);"
print(subprocess.check_output(['docker','exec','n8n-postgres-1','psql','-U',e.get('POSTGRES_USER','postgres'),'-d','rezzen_ai','-At','-c',q],text=True))
