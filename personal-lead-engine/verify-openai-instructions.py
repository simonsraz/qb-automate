import json,subprocess,urllib.request
c=json.loads(subprocess.check_output(['docker','inspect','n8n-n8n-1']))[0];ip=next(v['IPAddress'] for v in c['NetworkSettings']['Networks'].values() if v.get('IPAddress'))
def api(path,method='GET',body=None):
 req=urllib.request.Request('http://'+ip+':5678/api/v1/'+path,method=method,data=json.dumps(body).encode() if body is not None else None,headers={'X-N8N-API-KEY':p['key'],'Content-Type':'application/json'})
 with urllib.request.urlopen(req,timeout=90) as r:return json.load(r)
w=api('workflows/X3nAfaenpJ5zlQUk');functions=p['parser'][:p['parser'].rindex('return $input.all().map')]
next(n for n in w['nodes'] if n['name']=='Validate Instructions And Preserve Template')['parameters']['jsCode']=functions+'\n'+p['validate']
saved=api('workflows/'+w['id'],'PUT',{k:w[k] for k in ['name','nodes','connections','settings']});api('workflows/'+w['id']+'/activate','POST',{'versionId':saved['versionId']})
print('Published validated mailto extraction, known subject placeholders and literal subject keywords')
pg=json.loads(subprocess.check_output(['docker','inspect','n8n-postgres-1']))[0];env=dict(v.split('=',1) for v in pg['Config']['Env'] if '=' in v)
def sql(q):return subprocess.check_output(['docker','exec','-i','n8n-postgres-1','psql','-U',env.get('POSTGRES_USER','postgres'),'-d','rezzen_ai','-At','-v','ON_ERROR_STOP=1'],input=q,text=True)
print(sql("SELECT jsonb_build_object('synvora_subject',application_instructions->>'subject','instructions_status',application_instructions->>'status','github_present',application_instructions->>'email_body' LIKE '%https://github.com/simonsraz%','availability_present',application_instructions->>'email_body' LIKE '%January 2, 2027%','fridays_excluded',application_instructions->>'email_body' LIKE '%except Fridays%','verification',verification_status,'explicit_contact_saved',contact_source='jd_explicit_application') FROM job_opportunities WHERE id=32668;SELECT json_build_object('parsed_status',application_instructions->>'status','n',count(*)) FROM job_opportunities WHERE application_instructions IS NOT NULL GROUP BY 1=1,application_instructions->>'status';SELECT json_build_object('status',status,'n',count(*)) FROM outreach_emails GROUP BY status;"))
# Prove the direct advertised Gmail path works only after a real verifier would
# set valid. Everything is rolled back and no Gmail API is called here.
sender=api('workflows/DFwjA5pKyCvZxRSx');claim=next(n['parameters']['query'] for n in sender['nodes'] if n['name']=='Claim Approved Email')
test="""BEGIN;SET LOCAL ROLE rezzen_ai_user;
DO $$ BEGIN IF EXISTS(SELECT 1 FROM personal_fast_eligible_jobs WHERE id=32668) THEN RAISE EXCEPTION 'Unverified published email eligible';END IF;END $$;
UPDATE job_opportunities SET verification_status='valid',verification_checked_at=now(),verification_provider='rollback_fixture',contact_status='pending_review' WHERE id=32668;
INSERT INTO outreach_emails(job_id,recipient_email,subject,email_body,ai_model,status,generated_at)
SELECT id,contact_email,application_instructions->>'subject',application_instructions->>'email_body','verified-skill-template','draft',now() FROM job_opportunities WHERE id=32668 ON CONFLICT(job_id,recipient_email) DO NOTHING;
SELECT personal_queue_screened_applications();
DO $$ BEGIN IF NOT EXISTS(SELECT 1 FROM outreach_emails WHERE job_id=32668 AND status='approved') THEN RAISE EXCEPTION 'Advertised community email not queueable after verification';END IF;END $$;
UPDATE outreach_emails SET status='draft' WHERE job_id<>32668 AND status='approved';
UPDATE personal_application_pacing SET next_allowed_at=now()-interval '1 minute';
"""
print(sql(test+'CREATE TEMP TABLE test_sender_claim AS '+claim+"DO $$ BEGIN IF NOT EXISTS(SELECT 1 FROM test_sender_claim c JOIN outreach_emails e ON e.id=c.id WHERE e.job_id=32668) THEN RAISE EXCEPTION 'Sender rejected verified explicit community route';END IF;END $$;ROLLBACK;"))
print('App-role sender accepted exact advertised community email after simulated valid verification; unverified address blocked; all changes rolled back, no send')
# Shared cap must still return no published email claim after today's five uses.
print(sql("BEGIN;SET LOCAL ROLE rezzen_ai_user;CREATE TEMP TABLE verify_budget AS "+p['published_claim']+"DO $$ BEGIN IF EXISTS(SELECT 1 FROM verify_budget) THEN RAISE EXCEPTION 'Daily mailbox budget bypassed';END IF;END $$;ROLLBACK;"))
print('Existing shared five/day mailbox limit blocks due published email without provider calls')
