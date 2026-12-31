import json,subprocess,urllib.request,datetime,os,uuid,base64
c=json.loads(subprocess.check_output(['docker','inspect','n8n-n8n-1']))[0]
ip=next(v['IPAddress'] for v in c['NetworkSettings']['Networks'].values() if v.get('IPAddress'))
def api(path,method='GET',body=None):
 req=urllib.request.Request('http://'+ip+':5678/api/v1/'+path,method=method,data=json.dumps(body).encode() if body is not None else None,headers={'X-N8N-API-KEY':p['key'],'Content-Type':'application/json'})
 with urllib.request.urlopen(req,timeout=60) as r:return json.load(r)
pg=json.loads(subprocess.check_output(['docker','inspect','n8n-postgres-1']))[0]
env=dict(v.split('=',1) for v in pg['Config']['Env'] if '=' in v)
def sql(q):return subprocess.check_output(['docker','exec','-i','n8n-postgres-1','psql','-U',env.get('POSTGRES_USER','postgres'),'-d','rezzen_ai','-At','-v','ON_ERROR_STOP=1'],input=q,text=True)
viewer=api('workflows/BdQAHptMDjB3az4V');approval=api('workflows/VD7jHIuP2lwoMw5v')
assert not any(n['name']=='Edit And Approve Draft' for n in approval['nodes']),'Already deployed'
backup='/root/qb-automate-backups/before-draft-editor-'+datetime.datetime.now(datetime.timezone.utc).strftime('%Y%m%dT%H%M%SZ')+'.json'
with os.fdopen(os.open(backup,os.O_WRONLY|os.O_CREAT|os.O_EXCL,0o600),'w') as out:json.dump([viewer,approval],out)
sql('BEGIN;'+p['schema']+'COMMIT;')
# Exercise actual app-role writes, eligibility, idempotency and negative cases;
# every test mutation and approval is rolled back before scheduled sends can run.
print(sql("""BEGIN;SELECT pg_advisory_xact_lock(827401);SET LOCAL ROLE rezzen_ai_user;
DO $$ DECLARE b jsonb;r jsonb;e outreach_emails%ROWTYPE; BEGIN
 SELECT * INTO e FROM outreach_emails WHERE job_id=11205 AND status='draft' AND attempt_count=0;
 IF NOT FOUND THEN RAISE EXCEPTION 'Expected Ideasoft test draft';END IF;
 b:=personal_create_edit_batch();
 r:=personal_edit_and_approve((b->>'token')::uuid,e.id,e.subject,e.email_body||E'\n\nRelevant experience: approximately 12 years frontend; Vue and React 8+ years.');
 IF r->>'approved'<>'1' THEN RAISE EXCEPTION 'Approval failed: %',r;END IF;
 IF NOT EXISTS(SELECT 1 FROM personal_fast_eligible_jobs WHERE id=e.job_id) THEN RAISE EXCEPTION 'Sender eligibility failed';END IF;
 IF NOT EXISTS(SELECT 1 FROM outreach_emails o JOIN job_opportunities j ON j.id=o.job_id WHERE o.id=e.id AND o.status='approved' AND o.subject=j.application_instructions->>'subject' AND o.email_body=j.application_instructions->>'email_body') THEN RAISE EXCEPTION 'Sender text mismatch';END IF;
 r:=personal_edit_and_approve((b->>'token')::uuid,e.id,e.subject,e.email_body);
 IF r->>'approved'<>'0' THEN RAISE EXCEPTION 'Replay accepted';END IF;
 END $$;ROLLBACK;
BEGIN;SELECT pg_advisory_xact_lock(827401);SET LOCAL ROLE rezzen_ai_user;
DO $$ DECLARE b jsonb;r jsonb;e outreach_emails%ROWTYPE;BEGIN
 SELECT * INTO e FROM outreach_emails WHERE job_id=54017 AND status='draft';
 b:=personal_create_edit_batch();r:=personal_edit_and_approve((b->>'token')::uuid,e.id,e.subject,e.email_body);
 IF r->>'approved'<>'0' THEN RAISE EXCEPTION 'Portal approval accepted';END IF;
END $$;ROLLBACK;
BEGIN;SELECT pg_advisory_xact_lock(827401);
UPDATE job_opportunities SET verification_status='catch_all' WHERE id=11205;
SET LOCAL ROLE rezzen_ai_user;
DO $$ DECLARE b jsonb;r jsonb;e outreach_emails%ROWTYPE;BEGIN
 SELECT * INTO e FROM outreach_emails WHERE job_id=11205 AND status='draft';
 b:=personal_create_edit_batch();r:=personal_edit_and_approve((b->>'token')::uuid,e.id,e.subject,e.email_body);
 IF r->>'approved'<>'0' THEN RAISE EXCEPTION 'Unverified approval accepted';END IF;
 IF EXISTS(SELECT 1 FROM outreach_emails WHERE id=e.id AND status='approved') THEN RAISE EXCEPTION 'Failed approval left mutation';END IF;
END $$;ROLLBACK;"""))
js="const assert=require('assert');const render=new Function('$json',"+json.dumps(p['renderer'])+");const html=render({summary:{},edit_batch:{token:'fixture',drafts:[{email_id:1,company:'<script>bad</script>',subject:'<img src=x>',email_body:'</textarea><script>bad</script>',application_instructions:{route:'company_contact',openai_checked:true},url:'javascript:bad'}]}})[0].json.body;assert(html.includes('Approve &amp; Send Queue'));assert(!html.includes('<script>bad</script>'));assert(!html.includes('href=\"javascript:'));for(const m of html.matchAll(/<script>([\\s\\S]*?)<[/]script>/g))new Function(m[1]);console.log('Editor escaping and browser syntax passed');"
print(subprocess.check_output(['docker','exec','n8n-n8n-1','node','-e',js],text=True))
read=next(n for n in viewer['nodes'] if n['name']=='Read Job Progress')
assert ' AS edit_batch' not in read['parameters']['query']
read['parameters']['query']=read['parameters']['query'].replace(" to_char(now() AT TIME ZONE", " personal_create_edit_batch() AS edit_batch,\n to_char(now() AT TIME ZONE",1)
assert ' AS edit_batch' in read['parameters']['query']
next(n for n in viewer['nodes'] if n['name']=='Render Job Progress')['parameters']['jsCode']=p['renderer']
web=next(n for n in approval['nodes'] if n['type']=='n8n-nodes-base.webhook')
respond=next(n for n in approval['nodes'] if n['type']=='n8n-nodes-base.respondToWebhook')
cred=read['credentials']
def node(name,typ,params,version=2):return {'id':str(uuid.uuid4()),'name':name,'type':'n8n-nodes-base.'+typ,'typeVersion':version,'position':[0,0],'parameters':params}
validate=node('Validate Draft Edit','code',{'jsCode':p['validate']})
save=node('Edit And Approve Draft','postgres',{'operation':'executeQuery','query':'SELECT personal_edit_and_approve($1::uuid,$2::bigint,$3::text,$4::text) AS result;','options':{'queryReplacement':'={{ [$json.token,$json.email_id,$json.subject,$json.body] }}'}},2.6);save['credentials']=cred
result=node('Render Edit Result','code',{'jsCode':"const esc=v=>String(v||'').replace(/[&<>\"']/g,c=>({'&':'&amp;','<':'&lt;','>':'&gt;','\"':'&quot;',\"'\":'&#39;'}[c]));const ok=Number($json.result?.approved)===1;return [{json:{body:'<!doctype html><html><head><meta charset=\"utf-8\"><title>Application approval</title></head><body><h1>'+(ok?'Application queued':'Application not queued')+'</h1><p>'+esc(ok?'Your edited application will follow the existing daily limit and sending gaps.':$json.result?.message||'Refresh the dashboard and review again.')+'</p><a href=\"/webhook/personal-lead-engine\">Back to applications</a></body></html>'}}];"})
respond['parameters']['responseBody']='={{ $json.body }}'
approval['nodes']=[web,validate,save,result,respond]
approval['connections']={a['name']:{'main':[[{'node':b['name'],'type':'main','index':0}]]} for a,b in zip(approval['nodes'],approval['nodes'][1:])}
approval['settings'].update({'saveDataSuccessExecution':'none','saveDataErrorExecution':'none','saveExecutionProgress':False})
for w in [approval,viewer]:
 saved=api('workflows/'+w['id'],'PUT',{k:w[k] for k in ['name','nodes','connections','settings']})
 if w['active']:api('workflows/'+w['id']+'/activate','POST',{'versionId':saved['versionId']})
 check=api('workflows/'+w['id']);assert check['active'] and check['versionId']==check['activeVersionId']
access=json.loads(p['access']);auth='Basic '+base64.b64encode((access['username']+':'+access['password']).encode()).decode()
url='https://n8n.rezzentech.com/webhook/personal-lead-engine'
with urllib.request.urlopen(urllib.request.Request(url,headers={'Authorization':auth}),timeout=60) as r:
 html=r.read().decode();assert r.status==200 and 'Approve &amp; Send Queue' in html and 'Edit and approve drafts' in html
with urllib.request.urlopen(urllib.request.Request(url+'-approve',data=b'confirmed=no',headers={'Authorization':auth,'Content-Type':'application/x-www-form-urlencoded','Origin':'https://n8n.rezzentech.com'}),timeout=60) as r:
 html=r.read().decode();assert r.status==200 and 'Application not queued' in html
print(json.dumps({'deployed':True,'live_page_and_invalid_post_tested':True,'test_approvals_rolled_back':True,'manual_sends':0,'backup':backup}))
