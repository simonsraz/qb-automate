import json,subprocess,urllib.request,datetime,os,uuid
c=json.loads(subprocess.check_output(['docker','inspect','n8n-n8n-1']))[0];ip=next(v['IPAddress'] for v in c['NetworkSettings']['Networks'].values() if v.get('IPAddress'))
def api(path,method='GET',body=None):
 req=urllib.request.Request('http://'+ip+':5678/api/v1/'+path,method=method,data=json.dumps(body).encode() if body is not None else None,headers={'X-N8N-API-KEY':p['key'],'Content-Type':'application/json'})
 with urllib.request.urlopen(req,timeout=90) as r:return json.load(r)
pg=json.loads(subprocess.check_output(['docker','inspect','n8n-postgres-1']))[0];env=dict(v.split('=',1) for v in pg['Config']['Env'] if '=' in v)
def sql(q):return subprocess.check_output(['docker','exec','-i','n8n-postgres-1','psql','-U',env.get('POSTGRES_USER','postgres'),'-d','rezzen_ai','-At','-v','ON_ERROR_STOP=1'],input=q,text=True)
ids=['BxUyHc5ECTcopH5G','BdQAHptMDjB3az4V','VD7jHIuP2lwoMw5v','DFwjA5pKyCvZxRSx']
draft,viewer,approval,sender=[api('workflows/'+wid) for wid in ids]
assert not any(n['name']=='Automatically Queue Eligible Drafts' for n in draft['nodes']),'Already deployed; inspect first'
backup='/root/qb-automate-backups/before-automatic-approval-'+datetime.datetime.now(datetime.timezone.utc).strftime('%Y%m%dT%H%M%SZ')+'.json'
with os.fdopen(os.open(backup,os.O_WRONLY|os.O_CREAT|os.O_EXCL,0o600),'w') as f:json.dump([draft,viewer,approval,sender],f)
sql('BEGIN;'+p['schema']+'COMMIT;')
# Verify with the real n8n role, rolling back every queued application.
print(sql("""BEGIN;SET LOCAL ROLE rezzen_ai_user;
DO $$ DECLARE n integer; BEGIN
 n:=personal_queue_screened_applications();IF n<1 THEN RAISE EXCEPTION 'No candidates promoted in preflight';END IF;
 IF EXISTS(SELECT 1 FROM outreach_emails e JOIN job_opportunities j ON j.id=e.job_id WHERE e.status='approved' GROUP BY personal_company_key(j.company) HAVING count(*)>1) THEN RAISE EXCEPTION 'Duplicate company approval';END IF;
 IF EXISTS(SELECT 1 FROM outreach_emails WHERE status='approved' GROUP BY lower(trim(recipient_email)) HAVING count(*)>1) THEN RAISE EXCEPTION 'Duplicate recipient approval';END IF;
 IF personal_queue_screened_applications()<>0 THEN RAISE EXCEPTION 'Promotion not idempotent';END IF;
 RAISE NOTICE 'App-role automatic approval, duplicates and idempotency passed for % applications; rolled back',n;
END $$;ROLLBACK;
BEGIN;UPDATE job_opportunities SET verification_status='catch_all' WHERE id IN(SELECT job_id FROM outreach_emails WHERE status='draft');
SET LOCAL ROLE rezzen_ai_user;
DO $$ BEGIN IF personal_queue_screened_applications()<>0 THEN RAISE EXCEPTION 'Unverified contact approved';END IF;END $$;ROLLBACK;
BEGIN;UPDATE job_opportunities SET ai_reason=replace(ai_reason,'Category:','Manual application required Category:') WHERE id IN(SELECT job_id FROM outreach_emails WHERE status='draft');
SET LOCAL ROLE rezzen_ai_user;
DO $$ BEGIN IF personal_queue_screened_applications()<>0 THEN RAISE EXCEPTION 'Portal job approved';END IF;END $$;ROLLBACK;"""))
get=next(n for n in draft['nodes'] if n['name']=='Get Reviewed Contact');pgcred=get['credentials']
def queue_node(name,x):return {'id':str(uuid.uuid4()),'name':name,'type':'n8n-nodes-base.postgres','typeVersion':2.6,'position':[x,0],'executeOnce':True,'credentials':pgcred,'parameters':{'operation':'executeQuery','query':'SELECT personal_queue_screened_applications() AS queued;','options':{}}}
first=queue_node('Automatically Queue Eligible Drafts',0);last=queue_node('Queue New Applications',1000)
draft['nodes'] += [first,last]
for trigger in ['Manual Trigger','Schedule Trigger']:
 draft['connections'][trigger]={'main':[[{'node':first['name'],'type':'main','index':0}]]}
draft['connections'][first['name']]={'main':[[{'node':'Get Reviewed Contact','type':'main','index':0}]]}
draft['connections']['Save Email Draft']={'main':[[{'node':last['name'],'type':'main','index':0}]]}
read=next(n for n in viewer['nodes'] if n['name']=='Read Job Progress');read['parameters']['query']=read['parameters']['query'].replace(' personal_create_review_batch() AS review_batch,\n','')
next(n for n in viewer['nodes'] if n['name']=='Render Job Progress')['parameters']['jsCode']=p['renderer']
# Old tabs now get a useful response instead of executing stale manual approval code.
web=next(n for n in approval['nodes'] if n['type']=='n8n-nodes-base.webhook');respond=next(n for n in approval['nodes'] if n['type']=='n8n-nodes-base.respondToWebhook')
respond['parameters']['responseBody']='<!doctype html><html><head><meta charset="utf-8"><title>Automatic applications</title></head><body><h1>Applications now run automatically</h1><p>No manual approval is needed. Verified eligible applications queue automatically under your existing sending limits.</p><a href="/webhook/personal-lead-engine">View application progress</a></body></html>'
approval['nodes']=[web,respond];approval['connections']={web['name']:{'main':[[{'node':respond['name'],'type':'main','index':0}]]}}
for w in [approval,viewer,draft]:
 saved=api('workflows/'+w['id'],'PUT',{k:w[k] for k in ['name','nodes','connections','settings']})
 if w['active']:api('workflows/'+w['id']+'/activate','POST',{'versionId':saved['versionId']})
# User explicitly requested automatic applications. Queue the current batch now;
# the existing sender schedule performs sends with the established CV and pacing.
print(sql('SET ROLE rezzen_ai_user;SELECT personal_queue_screened_applications() AS queued_now;'))
print(sql("SELECT json_build_object('status',status,'n',count(*)) FROM outreach_emails GROUP BY status;SELECT json_build_object('automatic_approvals',count(*)) FROM personal_automatic_application_approvals;"))
print(json.dumps({'automatic_queueing_published':True,'manual_approval_removed':True,'old_form_returns_guidance':True,'backup':backup,'manual_sender_executions':0}))
