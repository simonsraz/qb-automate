import json,subprocess,datetime,os,re,urllib.request
c=json.loads(subprocess.check_output(['docker','inspect','n8n-postgres-1']))[0];env=dict(v.split('=',1) for v in c['Config']['Env'] if '=' in v)
def sql(q):return subprocess.check_output(['docker','exec','-i','n8n-postgres-1','psql','-U',env.get('POSTGRES_USER','postgres'),'-d','rezzen_ai','-At','-v','ON_ERROR_STOP=1'],input=q,text=True).strip()


backup='/root/qb-automate-backups/before-concise-application-'+datetime.datetime.now(datetime.timezone.utc).strftime('%Y%m%dT%H%M%SZ')+'.json'
with os.fdopen(os.open(backup,os.O_WRONLY|os.O_CREAT|os.O_EXCL,0o600),'w') as out:
 out.write(sql("SELECT jsonb_build_object('profile',(SELECT profile FROM personal_applicant_profile WHERE singleton),'instructions',(SELECT application_instructions FROM job_opportunities WHERE id=32668));"))
body="Hello Hiring Team,\n\nI'm Razib Kumar Biswas, applying for the Automation Developer role at Synvora. I have around 2 years of AI experience and build n8n workflows, API integrations and Gmail automations.\n\nMy projects include a job-discovery and application workflow with contact verification, duplicate checks and reply tracking. I'd like to bring this practical automation experience to Synvora.\n\nAvailable now for remote collaboration, except Fridays. Time zone: UTC+06:00.\n\nMy CV is attached.\n\nBest regards,\nRazib Kumar Biswas\nGitHub: https://github.com/simonsraz\nWhatsApp: https://wa.me/8801793793001"
availability='Available now; collaboration window 00:00 to 23:00 (UTC+06:00), except Fridays.'
def lit(v):return "'"+v.replace("'","''")+"'"
q="BEGIN;SELECT pg_advisory_xact_lock(827401);UPDATE personal_applicant_profile SET profile=profile||jsonb_build_object('availability',"+lit(availability)+",'omit_country_in_email',true) WHERE singleton;"
q+="UPDATE job_opportunities j SET application_instructions=jsonb_set(application_instructions,'{email_body}',to_jsonb("+lit(body)+"::text)) WHERE id=32668 AND application_instructions IS NOT NULL AND NOT EXISTS(SELECT 1 FROM outreach_emails e WHERE e.job_id=j.id AND e.attempt_count>0);"
q+="UPDATE personal_applicant_profile SET profile=jsonb_set(profile,'{cover_letter_overrides}',coalesce(profile->'cover_letter_overrides','{}')||jsonb_build_object('32668',jsonb_build_object('description_hash',(SELECT md5(description) FROM job_opportunities WHERE id=32668),'body',"+lit(body)+"))) WHERE singleton;"
q+="UPDATE outreach_emails SET email_body="+lit(body)+" WHERE job_id=32668 AND attempt_count=0 AND status IN('draft','approved');COMMIT;"
print(sql(q))
print(sql("SELECT jsonb_build_object('synvora_email_status',e.status,'attempted',coalesce(e.attempt_count,0)>0) FROM job_opportunities j LEFT JOIN outreach_emails e ON e.job_id=j.id WHERE j.id=32668;"))
c=json.loads(subprocess.check_output(['docker','inspect','n8n-n8n-1']))[0];ip=next(v['IPAddress'] for v in c['NetworkSettings']['Networks'].values() if v.get('IPAddress'))
def api(path,method='GET',body=None):
 req=urllib.request.Request('http://'+ip+':5678/api/v1/'+path,method=method,data=json.dumps(body).encode() if body is not None else None,headers={'X-N8N-API-KEY':p['key'],'Content-Type':'application/json'})
 with urllib.request.urlopen(req,timeout=60) as r:return json.load(r)
ai=api('workflows/X3nAfaenpJ5zlQUk');viewer=api('workflows/BdQAHptMDjB3az4V')
with os.fdopen(os.open(backup+'.workflows',os.O_WRONLY|os.O_CREAT|os.O_EXCL,0o600),'w') as out:json.dump([ai,viewer],out)
functions=p['parser'][:p['parser'].rindex('return $input.all().map')]
next(n for n in ai['nodes'] if n['name']=='Validate Instructions And Preserve Template')['parameters']['jsCode']=functions+'\n'+p['validate']
next(n for n in viewer['nodes'] if n['name']=='Render Job Progress')['parameters']['jsCode']=p['renderer']
for w in [ai,viewer]:
 saved=api('workflows/'+w['id'],'PUT',{k:w[k] for k in ['name','nodes','connections','settings']});api('workflows/'+w['id']+'/activate','POST',{'versionId':saved['versionId']})
 check=api('workflows/'+w['id']);assert check['versionId']==check['activeVersionId']
print(json.dumps({'concise_synvora_template':True,'availability_now':True,'manual_sends':0,'backup':backup}))
