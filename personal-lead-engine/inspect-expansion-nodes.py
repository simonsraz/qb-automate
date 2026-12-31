import json,subprocess
c=json.loads(subprocess.check_output(['docker','inspect','n8n-postgres-1']))[0];env=dict(v.split('=',1) for v in c['Config']['Env'] if '=' in v)
def sql(q,db='rezzen_ai'):return subprocess.check_output(['docker','exec','n8n-postgres-1','psql','-U',env.get('POSTGRES_USER','postgres'),'-d',db,'-At','-c',q],text=True)
for wid in ['o9zQ7eGKL3Q6fmzx','nt6j5Gjb7e61nWGm']:
 nodes=json.loads(sql("SELECT nodes FROM workflow_entity WHERE id='"+wid+"'",env.get('POSTGRES_DB','n8n')))
 for n in nodes:
  if n['name'] in ['Normalize Himalayas PHP','Normalize Jobicy','Filter & Remove Duplicate Jobs','Save Opportunities','Job Pre-Filter','Prepare AI Evaluation','Get Pending Jobs']:
   print(json.dumps({'workflow':wid,'node':n['name'],'parameters':n['parameters']}))
print(sql("SELECT json_build_object('pending_addresses_with_existing_valid_domain',count(*)) FROM personal_company_emails e WHERE status='pending' AND EXISTS(SELECT 1 FROM personal_company_emails v WHERE v.domain=e.domain AND v.status='valid' AND v.checked_at>now()-interval '30 days');SELECT json_build_object('contact_status',contact_status,'n',count(*)) FROM job_opportunities WHERE ai_score>=75 AND published_at>=now()-interval '30 days' AND ai_reason ~ ' [|] Location eligibility: (potentially_eligible|unknown)$' AND ai_reason NOT LIKE '%Manual application required%' GROUP BY contact_status;"))
