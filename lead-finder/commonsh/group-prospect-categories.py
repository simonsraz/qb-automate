import json,subprocess
c=json.loads(subprocess.check_output(['docker','inspect','n8n-postgres-1']))[0];env=dict(v.split('=',1) for v in c['Config']['Env'] if '=' in v)
q="SELECT jsonb_agg(x ORDER BY x.n DESC,x.category) FROM(SELECT category,count(*) n FROM prospects WHERE business_id=1 GROUP BY category)x"
print(subprocess.check_output(['docker','exec','n8n-postgres-1','psql','-U',env.get('POSTGRES_USER','postgres'),'-d','universal_lead_engine','-At','-c',q],text=True))
