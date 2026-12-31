import json,subprocess,re
c=json.loads(subprocess.check_output(['docker','inspect','n8n-postgres-1']))[0];env=dict(v.split('=',1) for v in c['Config']['Env'] if '=' in v)
def sql(q):return subprocess.check_output(['docker','exec','n8n-postgres-1','psql','-U',env.get('POSTGRES_USER','postgres'),'-d','rezzen_ai','-At','-c',q],text=True)
rows=json.loads(sql("SELECT coalesce(jsonb_agg(to_jsonb(j)),'[]') FROM(SELECT id,title,company,url,description,ai_score,ai_reason,contact_status,verification_status,company_website FROM job_opportunities WHERE company ILIKE '%synvora%' OR title ILIKE '%synvora%')j"))
for row in rows:
 row['description']=re.sub(r'[a-zA-Z0-9._%+-]+@[a-zA-Z0-9.-]+\.[a-zA-Z]{2,}','[published application email]',row['description']);print(json.dumps(row))
