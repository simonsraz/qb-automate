import json, subprocess
c=json.loads(subprocess.check_output(['docker','inspect','n8n-postgres-1']))[0]
env=dict(v.split('=',1) for v in c['Config']['Env'] if '=' in v)
def sql(q):
 return subprocess.check_output(['docker','exec','-i','n8n-postgres-1','psql','-U',env.get('POSTGRES_USER','postgres'),'-d','rezzen_ai','-At','-v','ON_ERROR_STOP=1'],input=q,text=True)
print(sql("""SELECT jsonb_build_object('status',status,'count',count(*)) FROM outreach_emails GROUP BY status;
SELECT jsonb_build_object('email_id',e.id,'job_id',j.id,'company',j.company,'title',j.title,'attempts',e.attempt_count,'model',e.ai_model,'contact_status',j.contact_status,'verification',j.verification_status,'verified_at',j.verification_checked_at,'score',j.ai_score,'instructions_status',j.application_instructions->>'status','route',j.application_instructions->>'route','missing',j.application_instructions->'missing_fields','eligible',EXISTS(SELECT 1 FROM personal_fast_eligible_jobs f WHERE f.id=j.id),'recipient_matches',lower(trim(e.recipient_email))=lower(trim(j.contact_email)),'subject_matches',e.subject=j.application_instructions->>'subject','body_matches',e.email_body=j.application_instructions->>'email_body','duplicate',EXISTS(SELECT 1 FROM outreach_emails o JOIN job_opportunities k ON k.id=o.job_id WHERE o.id<>e.id AND (o.status IN('approved','sending','sent','uncertain') OR o.attempt_count>0) AND (lower(trim(o.recipient_email))=lower(trim(e.recipient_email)) OR personal_company_key(k.company)=personal_company_key(j.company)))) FROM outreach_emails e JOIN job_opportunities j ON j.id=e.job_id WHERE e.status='draft';
SELECT pg_get_viewdef('personal_fast_eligible_jobs'::regclass,true);
"""))
