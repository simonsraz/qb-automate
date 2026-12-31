import json,subprocess
c=json.loads(subprocess.check_output(['docker','inspect','n8n-postgres-1']))[0];e=dict(v.split('=',1) for v in c['Config']['Env'] if '=' in v)
print(subprocess.check_output(['docker','exec','n8n-postgres-1','psql','-U',e.get('POSTGRES_USER','postgres'),'-d','rezzen_ai','-At','-c',"SELECT jsonb_build_object('state',state,'wait',wait_event,'duration',now()-query_start,'kind',left(query,90)) FROM pg_stat_activity WHERE datname='rezzen_ai' AND pid<>pg_backend_pid() AND state<>'idle'"],text=True))
