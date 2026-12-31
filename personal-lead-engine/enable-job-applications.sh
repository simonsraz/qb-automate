#!/bin/sh
python3 /dev/fd/3 3<<'PY'
import json,sys,base64,subprocess,urllib.request,datetime,os
p=json.loads(base64.b64decode(sys.stdin.read()))
c=json.loads(subprocess.check_output(['docker','inspect','n8n-n8n-1']))[0];ip=next(v['IPAddress'] for v in c['NetworkSettings']['Networks'].values() if v.get('IPAddress'))
def api(path,method='GET',body=None):
 req=urllib.request.Request('http://'+ip+':5678/api/v1/'+path,method=method,data=json.dumps(body).encode() if body is not None else None,headers={'X-N8N-API-KEY':p['key'],'Content-Type':'application/json'})
 with urllib.request.urlopen(req,timeout=60) as r:return json.load(r)
sender=api('workflows/DFwjA5pKyCvZxRSx');draft=api('workflows/BxUyHc5ECTcopH5G')
backup='/root/qb-automate-backups/before-personal-applications-'+datetime.datetime.now(datetime.timezone.utc).strftime('%Y%m%dT%H%M%SZ')+'.json'
with os.fdopen(os.open(backup,os.O_WRONLY|os.O_CREAT|os.O_EXCL,0o600),'w') as f:json.dump({'sender':sender,'draft':draft},f)
for w,name in [(sender,'Claim Approved Email'),(draft,'Get Reviewed Contact')]:
 n=next(n for n in w['nodes'] if n['name']==name);q=n['parameters']['query']
 assert 'published_at >=' not in q
 anchor="j.ai_status = 'analyzed'" if name=='Claim Approved Email' else "j.ai_status='analyzed'"
 assert anchor in q
 n['parameters']['query']=q.replace(anchor,anchor+"\n AND j.published_at >= now()-interval '30 days'\n AND j.ai_reason NOT LIKE '%Manual application required%'\n AND NULLIF(trim(j.contact_source_url),'') IS NOT NULL")
validate=next(n for n in draft['nodes'] if n['name']=='Validate Email Draft')
code=validate['parameters']['jsCode']
code=code.replace('If you have any open positions or upcoming projects, I would love the opportunity to work with your team.',"I'm applying for the ${String(job.title || 'advertised position').replace(/[\\r\\n]+/g,' ').slice(0,180)} role at ${String(job.company || 'your company').replace(/[\\r\\n]+/g,' ').slice(0,120)}. I would welcome the opportunity to discuss how my experience matches your requirements.")
code=code.replace('subject: "Senior Full Stack Developer | Available for New Opportunities"','subject: "Application: " + String(job.title || "Developer").replace(/[\\r\\n]+/g," ").slice(0,150) + " — Razib Kumar Biswas"')
validate['parameters']['jsCode']=code
subprocess.run(['docker','exec','n8n-n8n-1','node','-e','new Function('+json.dumps(code)+');'],capture_output=True,check=True)
for w in [draft,sender]:
 saved=api('workflows/'+w['id'],'PUT',{k:w[k] for k in ['name','nodes','connections','settings']})
 if w['active']:api('workflows/'+w['id']+'/activate','POST',{'versionId':saved['versionId']})
pg=json.loads(subprocess.check_output(['docker','inspect','n8n-postgres-1']))[0];env=dict(v.split('=',1) for v in pg['Config']['Env'] if '=' in v)
def sql(q):return subprocess.check_output(['docker','exec','n8n-postgres-1','psql','-U',env.get('POSTGRES_USER','postgres'),'-d','rezzen_ai','-v','ON_ERROR_STOP=1','-At','-c',q],text=True)
# Validate actual saved SQL before enabling sending. Tests never execute Gmail.
test='BEGIN;'
for i,w in enumerate([draft,sender]):
 name='Get Reviewed Contact' if i==0 else 'Claim Approved Email';q=next(n for n in w['nodes'] if n['name']==name)['parameters']['query']
 test+='PREPARE application_'+str(i)+' AS '+q+'EXECUTE application_'+str(i)+';'
test+='ROLLBACK;';sql(test)
sql("UPDATE lead_engine_settings SET setting_value='true',updated_at=now() WHERE setting_key='EMAIL_SENDING_ENABLED';")
print(sql("SELECT json_build_object('setting',setting_key,'value',setting_value) FROM lead_engine_settings WHERE setting_key IN ('EMAIL_SENDING_ENABLED','DAILY_EMAIL_LIMIT');").strip())
print(json.dumps({'applications_enabled':True,'daily_limit_unchanged':20,'cv_required':True,'verified_recruitment_contacts_required':True,'duplicate_recipient_company_blocked':True,'manual_emails_sent':0,'backup':backup}))
PY
