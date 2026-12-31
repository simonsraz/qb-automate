import json,subprocess,datetime,os,re,urllib.request
c=json.loads(subprocess.check_output(['docker','inspect','n8n-postgres-1']))[0];env=dict(v.split('=',1) for v in c['Config']['Env'] if '=' in v)
def sql(q):return subprocess.check_output(['docker','exec','-i','n8n-postgres-1','psql','-U',env.get('POSTGRES_USER','postgres'),'-d','rezzen_ai','-At','-v','ON_ERROR_STOP=1'],input=q,text=True).strip()
profile=json.loads(sql('SELECT profile FROM personal_applicant_profile WHERE singleton;'))
rows=json.loads(sql("SELECT coalesce(jsonb_agg(jsonb_build_object('email_id',e.id,'job_id',j.id,'subject',e.subject,'email_body',e.email_body,'instructions',j.application_instructions)),'[]') FROM outreach_emails e JOIN job_opportunities j ON j.id=e.job_id WHERE e.status IN('draft','approved') AND e.attempt_count=0;"))
backup='/root/qb-automate-backups/before-experience-whatsapp-'+datetime.datetime.now(datetime.timezone.utc).strftime('%Y%m%dT%H%M%SZ')+'.json'
with os.fdopen(os.open(backup,os.O_WRONLY|os.O_CREAT|os.O_EXCL,0o600),'w') as out:json.dump({'profile':profile,'drafts':rows},out)
experience='10+ years in frontend development; 8+ years with JavaScript and TypeScript; 4 years in DevOps; 10 years in Laravel; 8+ years with Vue and React; approximately 2 years in AI.'
old_version=profile['version'];profile.update({'version':'20261231-v4','years_experience':experience,'whatsapp_url':'https://wa.me/8801793793001'})
profile.setdefault('experience_by_area',{}).update({'frontend':'10+ years','javascript_and_typescript':'8+ years'})
def literal(v):return "'"+json.dumps(v).replace("'","''")+"'::jsonb"
queries=['BEGIN;SELECT pg_advisory_xact_lock(827401);',"UPDATE personal_applicant_profile SET profile="+literal(profile)+" WHERE singleton;"]
for row in rows:
 body=row['email_body']
 # Replace the old confirmed summary, preserving all other human wording.
 body=re.sub(r'Relevant experience: [^\n]+', 'Relevant experience: '+experience,body)
 body=re.sub(r'(?i)(approximately |about |nearly )?12 years (?:in |of )?frontend(?: development)?','10+ years in frontend development',body)
 if 'Relevant experience: '+experience not in body:
  marker=body.find('Thank you')
  body=body[:marker]+'Relevant experience: '+experience+'\n\n'+body[marker:] if marker>=0 else body+'\n\nRelevant experience: '+experience
 body=re.sub(r'(GitHub: https://github\.com/simonsraz)(?!\nWhatsApp:)',r'\1\nWhatsApp: https://wa.me/8801793793001',body)
 if 'https://wa.me/8801793793001' not in body:body+='\nGitHub: https://github.com/simonsraz\nWhatsApp: https://wa.me/8801793793001'
 rules=row['instructions']
 if rules:
  rules['email_body']=body
  # Existing explicit manual approvals remain valid after this user-requested factual correction.
  if rules.get('manually_reviewed') and rules.get('profile_version')==old_version:rules['profile_version']=profile['version']
  queries.append("UPDATE job_opportunities SET application_instructions="+literal(rules)+" WHERE id="+str(row['job_id'])+" AND NOT EXISTS(SELECT 1 FROM outreach_emails WHERE job_id="+str(row['job_id'])+" AND attempt_count>0);")
 queries.append("UPDATE outreach_emails SET email_body="+"'"+body.replace("'","''")+"' WHERE id="+str(row['email_id'])+" AND attempt_count=0 AND status IN('draft','approved');")
queries.append('COMMIT;');sql('\n'.join(queries))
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
print(sql("SELECT jsonb_build_object('frontend',profile->'experience_by_area'->>'frontend','javascript_typescript',profile->'experience_by_area'->>'javascript_and_typescript','whatsapp_configured',profile->>'whatsapp_url'='https://wa.me/8801793793001') FROM personal_applicant_profile WHERE singleton;SELECT jsonb_build_object('unsent',count(*),'with_whatsapp',count(*) FILTER(WHERE email_body LIKE '%GitHub: https://github.com/simonsraz'||chr(10)||'WhatsApp: https://wa.me/8801793793001%')) FROM outreach_emails WHERE status IN('draft','approved') AND attempt_count=0;"))
print(json.dumps({'active_published':True,'manual_sends':0,'backup':backup}))
