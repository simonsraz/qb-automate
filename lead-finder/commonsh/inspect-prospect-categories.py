import json,subprocess
c=json.loads(subprocess.check_output(['docker','inspect','n8n-postgres-1']))[0];env=dict(v.split('=',1) for v in c['Config']['Env'] if '=' in v)
q="SELECT column_name,data_type FROM information_schema.columns WHERE table_name='prospects' ORDER BY ordinal_position;SELECT json_build_object('category',category,'count',count(*)) FROM prospects GROUP BY category ORDER BY count(*) DESC LIMIT 20;"
print(subprocess.check_output(['docker','exec','n8n-postgres-1','psql','-U',env.get('POSTGRES_USER','postgres'),'-d','universal_lead_engine','-At','-c',q],text=True))
