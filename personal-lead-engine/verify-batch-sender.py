import json,subprocess,urllib.request
c=json.loads(subprocess.check_output(['docker','inspect','n8n-n8n-1']))[0];ip=next(v['IPAddress'] for v in c['NetworkSettings']['Networks'].values() if v.get('IPAddress'))
def api(path,method='GET',body=None):
 req=urllib.request.Request('http://'+ip+':5678/api/v1/'+path,method=method,data=json.dumps(body).encode() if body is not None else None,headers={'X-N8N-API-KEY':p['key'],'Content-Type':'application/json'})
 with urllib.request.urlopen(req,timeout=60) as r:return json.load(r)
w=api('workflows/DFwjA5pKyCvZxRSx');n=next(n for n in w['nodes'] if n['name']=='Claim Approved Email');anchor="AND j.contact_status = 'approved'"
assert anchor in n['parameters']['query']
if 'personal_fast_eligible_jobs screened' not in n['parameters']['query']:
 n['parameters']['query']=n['parameters']['query'].replace(anchor,anchor+'\n AND EXISTS(SELECT 1 FROM personal_fast_eligible_jobs screened WHERE screened.id=j.id)')
 saved=api('workflows/'+w['id'],'PUT',{k:w[k] for k in ['name','nodes','connections','settings']});api('workflows/'+w['id']+'/activate','POST',{'versionId':saved['versionId']})
pg=json.loads(subprocess.check_output(['docker','inspect','n8n-postgres-1']))[0];env=dict(v.split('=',1) for v in pg['Config']['Env'] if '=' in v)
def sql(q):return subprocess.check_output(['docker','exec','-i','n8n-postgres-1','psql','-U',env.get('POSTGRES_USER','postgres'),'-d','rezzen_ai','-At','-v','ON_ERROR_STOP=1'],input=q,text=True)
setup="""BEGIN;SET LOCAL ROLE rezzen_ai_user;
WITH batch AS(SELECT personal_create_review_batch() AS b)
SELECT personal_approve_review_batch((b->>'token')::uuid,(SELECT jsonb_agg(value->'email_id') FROM jsonb_array_elements(b->'drafts'))) FROM batch;
"""
out=sql(setup+'CREATE TEMP TABLE test_claim AS '+n['parameters']['query']+"DO $$ BEGIN IF (SELECT count(*) FROM test_claim)<>1 THEN RAISE EXCEPTION 'Sender did not claim an approved application';END IF;END $$;ROLLBACK;")
print('Real sender query claimed exactly one batch-approved draft under the application role; transaction rolled back, no send executed')
print(sql("SELECT json_build_object('drafts',count(*) FILTER(WHERE status='draft'),'approved',count(*) FILTER(WHERE status='approved'),'sent',count(*) FILTER(WHERE status='sent')) FROM outreach_emails;"))
