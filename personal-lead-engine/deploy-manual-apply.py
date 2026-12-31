import json,subprocess,datetime,os,urllib.request
c=json.loads(subprocess.check_output(['docker','inspect','n8n-postgres-1']))[0];env=dict(v.split('=',1) for v in c['Config']['Env'] if '=' in v)
def sql(q):return subprocess.check_output(['docker','exec','-i','n8n-postgres-1','psql','-U',env.get('POSTGRES_USER','postgres'),'-d','rezzen_ai','-At','-v','ON_ERROR_STOP=1'],input=q,text=True)
c=json.loads(subprocess.check_output(['docker','inspect','n8n-n8n-1']))[0];ip=next(v['IPAddress'] for v in c['NetworkSettings']['Networks'].values() if v.get('IPAddress'))
def api(path,method='GET',body=None):
 req=urllib.request.Request('http://'+ip+':5678/api/v1/'+path,method=method,data=json.dumps(body).encode() if body is not None else None,headers={'X-N8N-API-KEY':p['key'],'Content-Type':'application/json'})
 with urllib.request.urlopen(req,timeout=60) as r:return json.load(r)
w=api('workflows/BdQAHptMDjB3az4V')
backup='/root/qb-automate-backups/before-manual-apply-'+datetime.datetime.now(datetime.timezone.utc).strftime('%Y%m%dT%H%M%SZ')+'.json'
data={'workflow':w,'save_function':sql("SELECT pg_get_functiondef('personal_save_application_instructions(jsonb)'::regprocedure);"),'old_statuses':json.loads(sql("SELECT coalesce(jsonb_agg(jsonb_build_object('id',e.id,'status',e.status)),'[]') FROM outreach_emails e JOIN job_opportunities j ON j.id=e.job_id WHERE e.attempt_count=0 AND e.status IN('draft','approved') AND j.application_instructions->>'route'='portal';"))}
with os.fdopen(os.open(backup,os.O_WRONLY|os.O_CREAT|os.O_EXCL,0o600),'w') as out:json.dump(data,out)
print(sql('BEGIN;SELECT pg_advisory_xact_lock(827401);'+p['schema']+'COMMIT;'))
# Actual app-role regeneration must retain manual status, not return to draft.
print(sql("""BEGIN;SELECT pg_advisory_xact_lock(827401);SET LOCAL ROLE rezzen_ai_user;
SELECT personal_save_application_instructions(jsonb_agg(jsonb_build_object('id',j.id,'description_hash',md5(j.description),'instructions',j.application_instructions))) FROM job_opportunities j JOIN outreach_emails e ON e.job_id=j.id WHERE e.status='manual_apply';
DO $$ BEGIN IF EXISTS(SELECT 1 FROM outreach_emails e JOIN job_opportunities j ON j.id=e.job_id WHERE j.application_instructions->>'route'='portal' AND e.status IN('draft','approved') AND e.attempt_count=0) THEN RAISE EXCEPTION 'Portal returned to draft';END IF;
IF EXISTS(SELECT 1 FROM personal_create_edit_batch() b CROSS JOIN LATERAL jsonb_array_elements(b->'drafts') d WHERE d->'application_instructions'->>'route'='portal') THEN RAISE EXCEPTION 'Portal shown in draft editor';END IF;END $$;ROLLBACK;"""))
read=next(n for n in w['nodes'] if n['name']=='Read Job Progress')
q=read['parameters']['query']
if "'manual_apply'," not in q:
 q=q.replace(" 'drafts',", " 'manual_apply',(SELECT count(*) FROM job_opportunities j WHERE j.application_instructions->>'route'='portal' AND NOT EXISTS(SELECT 1 FROM outreach_emails e WHERE e.job_id=j.id AND e.attempt_count>0)),\n 'drafts',",1)
 q=q.replace('e.status AS email_status',"CASE WHEN j.application_instructions->>'route'='portal' AND coalesce(e.attempt_count,0)=0 THEN 'manual_apply' ELSE e.status END AS email_status")
assert "'manual_apply'," in q
read['parameters']['query']=q
next(n for n in w['nodes'] if n['name']=='Render Job Progress')['parameters']['jsCode']=p['renderer']
saved=api('workflows/'+w['id'],'PUT',{k:w[k] for k in ['name','nodes','connections','settings']});api('workflows/'+w['id']+'/activate','POST',{'versionId':saved['versionId']})
check=api('workflows/'+w['id']);assert check['activeVersionId']==check['versionId']
print(sql("SELECT jsonb_build_object('status',status,'count',count(*)) FROM outreach_emails GROUP BY status;"))
print(json.dumps({'moved_to_manual_apply':len(data['old_statuses']),'backup':backup,'manual_sends':0}))
