import json,subprocess
c=json.loads(subprocess.check_output(['docker','inspect','n8n-postgres-1']))[0];env=dict(v.split('=',1) for v in c['Config']['Env'] if '=' in v)
q="SELECT coalesce(jsonb_agg(application_instructions->'openai_usage'),'[]') FROM job_opportunities WHERE application_instructions->>'openai_checked'='true' AND application_instructions->'openai_usage' IS NOT NULL"
r=subprocess.check_output(['docker','exec','n8n-postgres-1','psql','-U',env.get('POSTGRES_USER','postgres'),'-d','rezzen_ai','-At','-c',q],text=True)
rows=json.loads(r);n=len(rows)
if n:
 inp=sum(int(x.get('input_tokens',0)) for x in rows);out=sum(int(x.get('output_tokens',0)) for x in rows);cached=sum(int(x.get('input_tokens_details',{}).get('cached_tokens',0)) for x in rows)
 print(json.dumps({'sample_jobs':n,'average_input_tokens':round(inp/n),'average_output_tokens':round(out/n),'average_cached_input_tokens':round(cached/n)}))
else:print('No usage samples available')
