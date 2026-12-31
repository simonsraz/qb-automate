import json,subprocess,datetime,os,re,urllib.request
c=json.loads(subprocess.check_output(['docker','inspect','n8n-postgres-1']))[0];env=dict(v.split('=',1) for v in c['Config']['Env'] if '=' in v)
def sql(q):return subprocess.check_output(['docker','exec','-i','n8n-postgres-1','psql','-U',env.get('POSTGRES_USER','postgres'),'-d','rezzen_ai','-At','-v','ON_ERROR_STOP=1'],input=q,text=True).strip()



profile=json.loads(sql('SELECT profile FROM personal_applicant_profile WHERE singleton;'))
rows=json.loads(sql("SELECT coalesce(jsonb_agg(jsonb_build_object('id',j.id,'rules',j.application_instructions)),'[]') FROM job_opportunities j WHERE j.application_instructions->>'email_body' IS NOT NULL AND NOT EXISTS(SELECT 1 FROM outreach_emails e WHERE e.job_id=j.id AND e.attempt_count>0);"))
backup='/root/qb-automate-backups/before-normalized-templates-'+datetime.datetime.now(datetime.timezone.utc).strftime('%Y%m%dT%H%M%SZ')+'.json'
with os.fdopen(os.open(backup,os.O_WRONLY|os.O_CREAT|os.O_EXCL,0o600),'w') as out:json.dump({'profile':profile,'rows':rows},out)
js="const fs=require('fs');const data=JSON.parse(fs.readFileSync(0,'utf8'));"+p['normalizer']+";console.log(JSON.stringify(data.rows.map(r=>({id:r.id,body:normalizeEmailBody(r.rules.email_body,data.profile)}))));"
normalized=json.loads(subprocess.check_output(['docker','exec','-i','n8n-n8n-1','node','-e',js],input=json.dumps({'profile':profile,'rows':rows}),text=True))
def lit(v):return "'"+v.replace("'","''")+"'"
q='BEGIN;SELECT pg_advisory_xact_lock(827401);'
for row in normalized:
 q+="UPDATE job_opportunities SET application_instructions=jsonb_set(application_instructions,'{email_body}',to_jsonb("+lit(row['body'])+"::text)) WHERE id="+str(row['id'])+" AND NOT EXISTS(SELECT 1 FROM outreach_emails WHERE job_id="+str(row['id'])+" AND attempt_count>0);"
 q+="UPDATE outreach_emails SET email_body="+lit(row['body'])+" WHERE job_id="+str(row['id'])+" AND attempt_count=0 AND status IN('draft','approved','manual_apply');"
q+='COMMIT;';sql(q)
print(sql("SELECT jsonb_build_object('job_id',id,'has_hiring',application_instructions->>'email_body' LIKE '%[HIRING]%','has_whatsapp',application_instructions->>'email_body' LIKE '%WhatsApp: https://wa.me/%','has_meeting',application_instructions->>'email_body' LIKE '%arrange a meeting%','status',application_instructions->>'status','missing',application_instructions->'missing_fields') FROM job_opportunities WHERE id IN(25760,32668);"))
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
print(json.dumps({'cached_templates_normalized':True,'manual_sends':0,'backup':backup}))
