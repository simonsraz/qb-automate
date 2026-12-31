import json,subprocess,datetime,os,re,urllib.request
c=json.loads(subprocess.check_output(['docker','inspect','n8n-postgres-1']))[0];env=dict(v.split('=',1) for v in c['Config']['Env'] if '=' in v)
def sql(q):return subprocess.check_output(['docker','exec','-i','n8n-postgres-1','psql','-U',env.get('POSTGRES_USER','postgres'),'-d','rezzen_ai','-At','-v','ON_ERROR_STOP=1'],input=q,text=True).strip()



backup='/root/qb-automate-backups/before-meeting-wording-'+datetime.datetime.now(datetime.timezone.utc).strftime('%Y%m%dT%H%M%SZ')+'.json'
profile=json.loads(sql('SELECT profile FROM personal_applicant_profile WHERE singleton;'))
rows=json.loads(sql("SELECT coalesce(jsonb_agg(jsonb_build_object('id',j.id,'rules',j.application_instructions)),'[]') FROM job_opportunities j WHERE j.application_instructions->>'email_body' IS NOT NULL AND NOT EXISTS(SELECT 1 FROM outreach_emails e WHERE e.job_id=j.id AND e.attempt_count>0);"))
with os.fdopen(os.open(backup,os.O_WRONLY|os.O_CREAT|os.O_EXCL,0o600),'w') as out:json.dump({'profile':profile,'rows':rows},out)
wording="I'm available now for remote work. To arrange a meeting, please reply to this email or contact me on WhatsApp."
def update(body):
 body=re.sub(r'(?im)^(?:Availability: )?(?:Available now|From January 2, 2027)[^\n]*',lambda m:wording,body)
 body=re.sub(r'(?im)^Country: Bangladesh\. Time zone:[^\n]*\n?', '',body)
 body=re.sub(r'(?im)^Time zone:[^\n]*\n?', '',body)
 return body
profile['availability']=wording
for override in profile.get('cover_letter_overrides',{}).values():override['body']=update(override['body'])
def lit(v):return "'"+v.replace("'","''")+"'"
q="BEGIN;SELECT pg_advisory_xact_lock(827401);UPDATE personal_applicant_profile SET profile="+lit(json.dumps(profile))+"::jsonb WHERE singleton;"
changed=0
for row in rows:
 body=update(row['rules']['email_body'])
 if body==row['rules']['email_body']:continue
 changed+=1
 q+="UPDATE job_opportunities SET application_instructions=jsonb_set(application_instructions,'{email_body}',to_jsonb("+lit(body)+"::text)) WHERE id="+str(row['id'])+";"
 q+="UPDATE outreach_emails SET email_body="+lit(body)+" WHERE job_id="+str(row['id'])+" AND attempt_count=0 AND status IN('draft','approved','manual_apply');"
q+='COMMIT;';sql(q)
print(json.dumps({'updated_unsent_templates':changed,'availability':wording,'manual_sends':0,'backup':backup}))
