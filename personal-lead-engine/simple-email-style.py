import json,subprocess,datetime,os,re,urllib.request
c=json.loads(subprocess.check_output(['docker','inspect','n8n-postgres-1']))[0];env=dict(v.split('=',1) for v in c['Config']['Env'] if '=' in v)
def sql(q):return subprocess.check_output(['docker','exec','-i','n8n-postgres-1','psql','-U',env.get('POSTGRES_USER','postgres'),'-d','rezzen_ai','-At','-v','ON_ERROR_STOP=1'],input=q,text=True).strip()


backup='/root/qb-automate-backups/before-simple-email-'+datetime.datetime.now(datetime.timezone.utc).strftime('%Y%m%dT%H%M%SZ')+'.json'
with os.fdopen(os.open(backup,os.O_WRONLY|os.O_CREAT|os.O_EXCL,0o600),'w') as out:
 out.write(sql("SELECT jsonb_build_object('profile',(SELECT profile FROM personal_applicant_profile WHERE singleton),'instructions',(SELECT jsonb_agg(jsonb_build_object('id',j.id,'rules',j.application_instructions)) FROM job_opportunities j WHERE j.application_instructions IS NOT NULL AND NOT EXISTS(SELECT 1 FROM outreach_emails e WHERE e.job_id=j.id AND e.attempt_count>0)));"))
replacements=[('My experience includes ','I work with '),('My background is in software development and application integration.','I build software and connect apps.'),('Relevant project examples: ','I have built '),('I have attached my CV for your consideration.','My CV is attached.'),('remote collaboration','remote work'),('because the role focuses on practical automation and integrations that improve business workflows.','because I enjoy building useful tools and making work easier.'),('because this role focuses on practical automation and business integrations.','because I enjoy building useful tools and making work easier.'),('I would welcome the opportunity to discuss your requirements and share relevant examples of my work.','I would be happy to talk and share my work.')]
def simplify(body):
 for old,new in replacements:body=body.replace(old,new)
 return body
profile=json.loads(sql('SELECT profile FROM personal_applicant_profile WHERE singleton;'))
profile.update({'email_style':'Short, warm and natural. Use simple everyday English, short sentences, and around 80 to 120 words unless more is needed to answer employer questions. Keep GitHub then WhatsApp.','project_examples':'an n8n job search and email workflow with email checks, duplicate checks and reply tracking; API and AI workflows'})
for override in profile.get('cover_letter_overrides',{}).values():override['body']=simplify(override['body'])
def literal(v):return "'"+v.replace("'","''")+"'"
q="BEGIN;SELECT pg_advisory_xact_lock(827401);UPDATE personal_applicant_profile SET profile="+literal(json.dumps(profile))+"::jsonb WHERE singleton;"
rows=json.loads(sql("SELECT coalesce(jsonb_agg(jsonb_build_object('id',j.id,'rules',j.application_instructions)),'[]') FROM job_opportunities j WHERE j.application_instructions->>'email_body' IS NOT NULL AND NOT EXISTS(SELECT 1 FROM outreach_emails e WHERE e.job_id=j.id AND e.attempt_count>0);"))
for row in rows:
 body=simplify(row['rules']['email_body'])
 q+="UPDATE job_opportunities SET application_instructions=jsonb_set(application_instructions,'{email_body}',to_jsonb("+literal(body)+"::text)) WHERE id="+str(row['id'])+";"
 q+="UPDATE outreach_emails SET email_body="+literal(body)+" WHERE job_id="+str(row['id'])+" AND attempt_count=0 AND status IN('draft','approved','manual_apply');"
q+='COMMIT;';sql(q)
print(json.dumps({'unsent_instruction_templates_updated':len(rows)}))
c=json.loads(subprocess.check_output(['docker','inspect','n8n-n8n-1']))[0];ip=next(v['IPAddress'] for v in c['NetworkSettings']['Networks'].values() if v.get('IPAddress'))
def api(path,method='GET',body=None):
 req=urllib.request.Request('http://'+ip+':5678/api/v1/'+path,method=method,data=json.dumps(body).encode() if body is not None else None,headers={'X-N8N-API-KEY':p['key'],'Content-Type':'application/json'})
 with urllib.request.urlopen(req,timeout=60) as r:return json.load(r)
ai=api('workflows/X3nAfaenpJ5zlQUk');viewer=api('workflows/BdQAHptMDjB3az4V')
with os.fdopen(os.open(backup+'.workflows',os.O_WRONLY|os.O_CREAT|os.O_EXCL,0o600),'w') as out:json.dump([ai,viewer],out)
next(n for n in ai['nodes'] if n['name']=='Prepare OpenAI Instructions')['parameters']['jsCode']=p['prepare']
functions=p['parser'][:p['parser'].rindex('return $input.all().map')]
next(n for n in ai['nodes'] if n['name']=='Validate Instructions And Preserve Template')['parameters']['jsCode']=functions+'\n'+p['validate']
next(n for n in viewer['nodes'] if n['name']=='Render Job Progress')['parameters']['jsCode']=p['renderer']
for w in [ai,viewer]:
 saved=api('workflows/'+w['id'],'PUT',{k:w[k] for k in ['name','nodes','connections','settings']});api('workflows/'+w['id']+'/activate','POST',{'versionId':saved['versionId']})
 check=api('workflows/'+w['id']);assert check['versionId']==check['activeVersionId']
print(json.dumps({'simple_short_english':True,'openai_whatsapp_instruction':True,'manual_sends':0,'backup':backup}))
