#!/bin/sh
python3 /dev/fd/3 3<<'PY'
import json,sys,base64,subprocess,urllib.request,uuid,copy,datetime,os
p=json.loads(base64.b64decode(sys.stdin.read()))
c=json.loads(subprocess.check_output(['docker','inspect','n8n-n8n-1']))[0];ip=next(v['IPAddress'] for v in c['NetworkSettings']['Networks'].values() if v.get('IPAddress'))
def api(path,method='GET',body=None):
 req=urllib.request.Request('http://'+ip+':5678/api/v1/'+path,method=method,data=json.dumps(body).encode() if body is not None else None,headers={'X-N8N-API-KEY':p['key'],'Content-Type':'application/json'})
 with urllib.request.urlopen(req,timeout=60) as r:return json.load(r)
source=api('workflows/kD37bNGbYaIfoJGi')
backup='/root/qb-automate-backups/before-prospeo-fallback-'+datetime.datetime.now(datetime.timezone.utc).strftime('%Y%m%dT%H%M%SZ')+'.json'
with os.fdopen(os.open(backup,os.O_WRONLY|os.O_CREAT|os.O_EXCL,0o600),'w') as f:json.dump(source,f)
def node(name,typ,params,cred=None,version=2):
 n={'id':str(uuid.uuid4()),'name':name,'type':'n8n-nodes-base.'+typ,'typeVersion':version,'position':[0,0],'parameters':params}
 if cred:n['credentials']=cred
 return n
def edge(name):return {'main':[[{'node':name,'type':'main','index':0}]]}
pgcred=next(n['credentials'] for n in source['nodes'] if n['name']=='Claim Hunter Candidate')
credential={'httpHeaderAuth':{'id':'CrgXP4f8sepAwtDx','name':'Prospeo API'}}
def post(name,path,body):
 n=node(name,'httpRequest',{'method':'POST','url':'https://api.prospeo.io/'+path,'authentication':'genericCredentialType','genericAuthType':'httpHeaderAuth','sendBody':True,'specifyBody':'json','jsonBody':body,'options':{'timeout':30000,'response':{'response':{'neverError':True}}}},credential,4.2)
 n['onError']='continueRegularOutput';return n
query="""WITH lock AS MATERIALIZED(SELECT pg_try_advisory_xact_lock(827403) ok),candidate AS (
 SELECT j.id FROM job_opportunities j JOIN personal_email_enrichment_attempts h ON h.job_id=j.id,lock
 WHERE lock.ok AND h.status='not_found' AND j.ai_score>=75
 AND j.published_at>=now()-interval '30 days'
 AND j.ai_reason LIKE '% | Location eligibility: potentially_eligible'
 AND j.ai_reason NOT LIKE '%Manual application required%'
 AND NULLIF(trim(j.contact_email),'') IS NULL AND j.company_website ~ '^https://[a-zA-Z0-9.-]+/?$'
 AND NOT EXISTS(SELECT 1 FROM personal_prospeo_attempts a WHERE a.job_id=j.id)
 AND (SELECT count(*) FROM personal_prospeo_attempts WHERE (created_at AT TIME ZONE 'Asia/Dhaka')::date=(now() AT TIME ZONE 'Asia/Dhaka')::date)<5
 ORDER BY j.ai_score DESC,j.id LIMIT 1 FOR UPDATE OF j SKIP LOCKED
),saved AS(INSERT INTO personal_prospeo_attempts(job_id) SELECT id FROM candidate ON CONFLICT DO NOTHING RETURNING job_id)
SELECT j.id,j.company,j.company_website FROM job_opportunities j JOIN saved s ON s.job_id=j.id;"""
schedule=node('Every Thirty Minutes','scheduleTrigger',{'rule':{'interval':[{'field':'minutes','minutesInterval':30}]}},version=1.2)
manual=node('Manual Check','manualTrigger',{},version=1)
claim=node('Claim Prospeo Fallback','postgres',{'operation':'executeQuery','query':query,'options':{}},pgcred,2.6)
search=post('Search Prospeo Recruiters','search-person',"={{ JSON.stringify({page:1,filters:{company:{websites:{include:[$json.company_website]}},person_job_title:{include:['recruiter','talent acquisition'],match_mode:'CONTAINS'}}}) }}")
pick=node('Select Company Recruiter','code',{'jsCode':"""const job=$('Claim Prospeo Fallback').item.json;
const host=v=>String(v||'').split('://').pop().split('/')[0].replace(/^www[.]/,'').toLowerCase();
const expected=host(job.company_website);
const rows=($json.results||[]).filter(r=>r.person?.person_id&&host(r.company?.website)===expected&&/recruit|talent acquisition/i.test(r.person.current_job_title||''));
if(!rows.length)return [{json:{id:job.id,search_failed:true,search_status:$json.error?'provider_error':'not_found'}}];
return [{json:{id:job.id,person_id:rows[0].person.person_id,expected_domain:expected,search_failed:false}}];"""})
gate=node('Recruiter Found?','if',{'conditions':{'options':{'version':2,'leftValue':'','caseSensitive':True,'typeValidation':'strict'},'conditions':[{'id':str(uuid.uuid4()),'leftValue':'={{ $json.search_failed === false }}','rightValue':'','operator':{'type':'boolean','operation':'true','singleValue':True}}],'combinator':'and'},'options':{}},version=2.2)
enrich=post('Reveal Verified Email','enrich-person',"={{ JSON.stringify({only_verified_email:true,enrich_mobile:false,data:{person_id:$json.person_id}}) }}")
parse=node('Parse Prospeo Email','code',{'jsCode':"""const selected=$('Select Company Recruiter').item.json;const person=$json.person||{};const email=String(person.email?.email||'').toLowerCase();
const valid=$json.error===false&&person.person_id===selected.person_id&&person.email?.status==='VERIFIED'&&person.email?.revealed===true&&person.email?.verification_method==='SMTP'&&email.split('@')[1]===selected.expected_domain;
return [{json:{id:selected.id,email:valid?email:'',source:person.linkedin_url||'',status:valid?'found':$json.error?'provider_error':'not_verified',evidence:JSON.stringify({provider:'prospeo',person_id:person.person_id,title:person.current_job_title,verification_method:person.email?.verification_method})}}];"""})
save=node('Save Prospeo Candidate','postgres',{'operation':'executeQuery','query':"""WITH saved AS(UPDATE job_opportunities SET contact_email=$2,contact_source='prospeo',contact_source_url=NULLIF($3,''),contact_status='pending_review',contact_score=80,verification_status='valid',verification_provider='prospeo',verification_checked_at=now(),contact_kind='named',contact_evidence=$4,contact_checked_at=now() WHERE id=$1::bigint AND NULLIF(trim(contact_email),'') IS NULL AND NULLIF($2,'') IS NOT NULL RETURNING id) UPDATE personal_prospeo_attempts SET status=$5 WHERE job_id=$1::bigint RETURNING status;""",'options':{'queryReplacement':"={{ [$json.id,$json.email,$json.source,$json.evidence,$json.status] }}"}},pgcred,2.6)
miss=node('Save Prospeo No Match','postgres',{'operation':'executeQuery','query':'UPDATE personal_prospeo_attempts SET status=$2 WHERE job_id=$1::bigint RETURNING status;','options':{'queryReplacement':'={{ [$json.id,$json.search_status] }}'}},pgcred,2.6)
nodes=[schedule,manual,claim,search,pick,gate,enrich,parse,save,miss]
connections={a['name']:edge(b['name']) for a,b in [(schedule,claim),(manual,claim),(claim,search),(search,pick),(pick,gate),(enrich,parse),(parse,save)]}
connections[gate['name']]={'main':[[{'node':enrich['name'],'type':'main','index':0}],[{'node':miss['name'],'type':'main','index':0}]]}
pg=json.loads(subprocess.check_output(['docker','inspect','n8n-postgres-1']))[0];env=dict(v.split('=',1) for v in pg['Config']['Env'] if '=' in v)
def sql(q):return subprocess.check_output(['docker','exec','n8n-postgres-1','psql','-U',env.get('POSTGRES_USER','postgres'),'-d','rezzen_ai','-v','ON_ERROR_STOP=1','-At','-c',q],text=True)
schema="""CREATE TABLE IF NOT EXISTS personal_prospeo_attempts(job_id bigint PRIMARY KEY REFERENCES job_opportunities(id),created_at timestamptz NOT NULL DEFAULT now(),status text NOT NULL DEFAULT 'claimed');
DO $$ DECLARE r record; BEGIN FOR r IN SELECT grantee FROM information_schema.role_table_grants WHERE table_schema='public' AND table_name='job_opportunities' AND privilege_type='UPDATE' AND grantee<>'PUBLIC' LOOP EXECUTE format('GRANT SELECT,INSERT,UPDATE ON TABLE public.personal_prospeo_attempts TO %I',r.grantee); END LOOP; END $$;
"""
sql('BEGIN;'+schema+'PREPARE prospeo_claim AS '+query+'ROLLBACK;')
for n in [pick,parse]:subprocess.run(['docker','exec','n8n-n8n-1','node','-e','new Function('+json.dumps(n['parameters']['jsCode'])+');'],capture_output=True,check=True)
sql(schema)
w=api('workflows','POST',{'name':'Personal Lead Engine - Prospeo Final Fallback','nodes':nodes,'connections':connections,'settings':{'executionOrder':'v1','saveDataSuccessExecution':'none','saveDataErrorExecution':'none'}})
api('workflows/'+w['id']+'/activate','POST',{'versionId':w['versionId']})
print(json.dumps({'workflow':w['id'],'active':True,'runs_after':'Hunter not_found only','daily_job_cap':5,'review_required':True,'emails_sent':0}))
PY
