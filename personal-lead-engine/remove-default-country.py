import json,subprocess,datetime,os,re,urllib.request
c=json.loads(subprocess.check_output(['docker','inspect','n8n-postgres-1']))[0];env=dict(v.split('=',1) for v in c['Config']['Env'] if '=' in v)
def sql(q):return subprocess.check_output(['docker','exec','-i','n8n-postgres-1','psql','-U',env.get('POSTGRES_USER','postgres'),'-d','rezzen_ai','-At','-v','ON_ERROR_STOP=1'],input=q,text=True).strip()

backup='/root/qb-automate-backups/before-country-wording-'+datetime.datetime.now(datetime.timezone.utc).strftime('%Y%m%dT%H%M%SZ')+'.json'
with os.fdopen(os.open(backup,os.O_WRONLY|os.O_CREAT|os.O_EXCL,0o600),'w') as out:
 out.write(sql("SELECT jsonb_build_object('profile',(SELECT profile FROM personal_applicant_profile WHERE singleton),'instructions',(SELECT coalesce(jsonb_agg(jsonb_build_object('id',j.id,'rules',j.application_instructions)),'[]') FROM job_opportunities j WHERE j.application_instructions IS NOT NULL AND NOT EXISTS(SELECT 1 FROM outreach_emails e WHERE e.job_id=j.id AND e.attempt_count>0)));"))
def clean(expr):
 for old,new in [("I'm based in Bangladesh and seeking a remote role.","I am seeking a remote role."),("I am seeking a remote role from Bangladesh.","I am seeking a remote role."),("a software developer based in Bangladesh.","a software developer."),("Software developer based in Bangladesh,", "Software developer,")]:
  expr="replace("+expr+",'"+old.replace("'","''")+"','"+new.replace("'","''")+"')"
 return expr
q="BEGIN;SELECT pg_advisory_xact_lock(827401);"
q+="UPDATE personal_applicant_profile SET profile=jsonb_set(profile,'{short_introduction}',to_jsonb("+clean("profile->>'short_introduction'")+"))||jsonb_build_object('mention_country_only_when_requested',true) WHERE singleton;"
q+="UPDATE job_opportunities j SET application_instructions=jsonb_set(application_instructions,'{email_body}',to_jsonb("+clean("application_instructions->>'email_body'")+")) WHERE application_instructions->>'email_body' IS NOT NULL AND NOT EXISTS(SELECT 1 FROM outreach_emails e WHERE e.job_id=j.id AND e.attempt_count>0);"
q+="UPDATE outreach_emails SET email_body="+clean('email_body')+" WHERE attempt_count=0 AND status IN('draft','approved','manual_apply');COMMIT;"
print(sql(q))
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
print(json.dumps({'removed_generic_country_wording':True,'employer_requested_country_timezone_preserved':True,'manual_sends':0,'backup':backup}))
