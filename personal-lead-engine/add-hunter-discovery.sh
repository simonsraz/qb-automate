#!/bin/sh
python3 /dev/fd/3 3<<'PY'
import json,sys,base64,subprocess,urllib.request,uuid,datetime,os
p=json.loads(base64.b64decode(sys.stdin.read()))
c=json.loads(subprocess.check_output(['docker','inspect','n8n-n8n-1']))[0];ip=next(v['IPAddress'] for v in c['NetworkSettings']['Networks'].values() if v.get('IPAddress'))
def api(path,method='GET',body=None):
 req=urllib.request.Request('http://'+ip+':5678/api/v1/'+path,method=method,data=json.dumps(body).encode() if body is not None else None,headers={'X-N8N-API-KEY':p['key'],'Content-Type':'application/json'})
 with urllib.request.urlopen(req,timeout=60) as r:return json.load(r)
def node(name,typ,params,cred=None,version=2):
 n={'id':str(uuid.uuid4()),'name':name,'type':'n8n-nodes-base.'+typ,'typeVersion':version,'position':[0,0],'parameters':params}
 if cred:n['credentials']=cred
 return n
def edge(name):return {'main':[[{'node':name,'type':'main','index':0}]]}
hunter={'httpHeaderAuth':{'id':'A5SGhflT36aIlmsK','name':'Hunter API'}}
def http(name,path,query=None):
 params={'url':'https://api.hunter.io/v2/'+path,'authentication':'genericCredentialType','genericAuthType':'httpHeaderAuth','options':{'timeout':30000}}
 if query:params.update({'sendQuery':True,'queryParameters':{'parameters':query}})
 return node(name,'httpRequest',params,hunter,4.2)
manual=node('Manual','manualTrigger',{},version=1);account=http('Hunter Account','account')
summary=node('Account Summary','code',{'jsCode':"const d=$json.data||{};return [{json:{authenticated:!!d.requests,requests:d.requests||null}}];"})
setup=api('workflows','POST',{'name':'Personal Lead Engine - Hunter Connection Check','nodes':[manual,account,summary],'connections':{'Manual':edge(account['name']),account['name']:edge(summary['name'])},'settings':{'executionOrder':'v1','saveDataSuccessExecution':'none','saveDataErrorExecution':'none'}})
def execute(wid):
 r=subprocess.run(['docker','exec','-e','N8N_RUNNERS_ENABLED=false','-e','N8N_RUNNERS_BROKER_PORT=5689','n8n-n8n-1','n8n','execute','--id='+wid,'--rawOutput'],capture_output=True,text=True,timeout=120)
 decoder=json.JSONDecoder()
 for i,ch in enumerate(r.stdout):
  if ch!='{':continue
  try:
   obj,_=decoder.raw_decode(r.stdout[i:]);root=obj if 'resultData' in obj else obj.get('data',{})
   if 'resultData' not in root:continue
   result=root['resultData']
   if result.get('error'):
    error=result['error'];print(json.dumps({'api_connection_failed':True,'node':result.get('lastNodeExecuted'),'http_code':error.get('httpCode') or error.get('context',{}).get('httpCode')}));return None
   return result.get('runData',{})
  except (ValueError,AttributeError):pass
 raise RuntimeError('No execution result')
runs=execute(setup['id'])
if runs is None:sys.exit(2)
print(json.dumps(runs['Account Summary'][-1]['data']['main'][0][0]['json']))
source=api('workflows/267tuU6TqoURYodO');pgcred=next(n['credentials'] for n in source['nodes'] if n['name']=='Get Qualified Jobs')
pg=json.loads(subprocess.check_output(['docker','inspect','n8n-postgres-1']))[0];env=dict(v.split('=',1) for v in pg['Config']['Env'] if '=' in v)
def sql(q):return subprocess.check_output(['docker','exec','n8n-postgres-1','psql','-U',env.get('POSTGRES_USER','postgres'),'-d','rezzen_ai','-v','ON_ERROR_STOP=1','-At','-c',q],text=True)
schema="""CREATE TABLE IF NOT EXISTS personal_email_enrichment_attempts(job_id bigint PRIMARY KEY REFERENCES job_opportunities(id),created_at timestamptz NOT NULL DEFAULT now(),status text NOT NULL DEFAULT 'claimed');"""
claim="""WITH lock AS MATERIALIZED(SELECT pg_try_advisory_xact_lock(827402) AS ok),candidate AS (
 SELECT j.id FROM job_opportunities j,lock
 WHERE lock.ok AND j.ai_score>=75 AND j.ai_status='analyzed'
 AND j.ai_reason LIKE '% | Location eligibility: potentially_eligible'
 AND j.ai_reason NOT LIKE '%Manual application required%'
 AND j.published_at>=now()-interval '30 days'
 AND NULLIF(trim(j.contact_email),'') IS NULL
 AND j.company_website ~ '^https://[a-zA-Z0-9.-]+/?$'
 AND j.contact_status IN ('not_found','website_needs_review')
 AND NOT EXISTS(SELECT 1 FROM personal_email_enrichment_attempts a WHERE a.job_id=j.id)
 AND (SELECT count(*) FROM personal_email_enrichment_attempts WHERE (created_at AT TIME ZONE 'Asia/Dhaka')::date=(now() AT TIME ZONE 'Asia/Dhaka')::date)<20
 ORDER BY j.ai_score DESC,j.id LIMIT 1 FOR UPDATE OF j SKIP LOCKED
),saved AS(INSERT INTO personal_email_enrichment_attempts(job_id) SELECT id FROM candidate ON CONFLICT DO NOTHING RETURNING job_id)
SELECT j.id,j.company,j.company_website FROM job_opportunities j JOIN saved s ON s.job_id=j.id;"""
schedule=node('Every Thirty Minutes','scheduleTrigger',{'rule':{'interval':[{'field':'minutes','minutesInterval':30}]}},version=1.2)
claimnode=node('Claim Hunter Candidate','postgres',{'operation':'executeQuery','query':claim,'options':{}},pgcred,2.6)
search=http('Hunter Recruitment Domain Search','domain-search',[{'name':'domain','value':"={{ $json.company_website.replace(/^https:\/\//,'').replace(/\/$/,'') }}"},{'name':'department','value':'hr'},{'name':'limit','value':'5'}]);search['onError']='continueRegularOutput'
parse=node('Select Recruitment Contact','code',{'jsCode':r"""const job=$('Claim Hunter Candidate').item.json;const host=String(job.company_website).split('://')[1].split('/')[0].replace(/^www[.]/,'').toLowerCase();
const data=$json.data||{};const candidates=(data.emails||[]).filter(e=>{
 const email=String(e.value||'').toLowerCase();const role=String(e.position||'')+' '+String(e.department||'');
 return /^[a-z0-9._%+-]+@[a-z0-9.-]+[.][a-z]{2,}$/.test(email)&&email.split('@')[1]===host
 &&(/recruit|talent|human resources|\bhr\b/i.test(role)||/^(careers?|jobs?|talent|hiring|recruitment|hr)@/i.test(email))
 &&!/^(support|privacy|security|sales|legal|billing|noreply|no-reply)@/i.test(email);
});
candidates.sort((a,b)=>Number(b.verification?.status==='valid')-Number(a.verification?.status==='valid'));
const best=candidates[0];const raw=best?.verification?.status||'unknown';const state=raw==='accept_all'?'catch_all':raw==='valid'?'valid':raw==='invalid'?'invalid':'unverified';
return [{json:{id:job.id,email:best?.value||'',source:best?.sources?.[0]?.uri||'',verification:state,kind:best?.type==='personal'?'named':'role_based',evidence:JSON.stringify({provider:'hunter',position:best?.position||null,department:best?.department||null,sources:best?.sources||[]}),result:$json.error?'provider_error':best?'found':'not_found'}}];"""})
save=node('Save Hunter Review Candidate','postgres',{'operation':'executeQuery','query':"""WITH saved AS(UPDATE job_opportunities SET contact_email=$2,contact_source='hunter',contact_source_url=NULLIF($3,''),contact_status='pending_review',contact_score=80,verification_status=$4,verification_provider='hunter',verification_checked_at=now(),contact_kind=$5,contact_evidence=$6,contact_checked_at=now() WHERE id=$1::bigint AND NULLIF(trim(contact_email),'') IS NULL AND NULLIF($2,'') IS NOT NULL RETURNING id) UPDATE personal_email_enrichment_attempts SET status=$7 WHERE job_id=$1::bigint RETURNING status;""",'options':{'queryReplacement':"={{ [$json.id,$json.email,$json.source,$json.verification,$json.kind,$json.evidence,$json.result] }}"}},pgcred,2.6)
nodes=[schedule,claimnode,search,parse,save]
sql('BEGIN;'+schema+'PREPARE hunter_claim AS '+claim+'ROLLBACK;')
subprocess.run(['docker','exec','n8n-n8n-1','node','-e','new Function('+json.dumps(parse['parameters']['jsCode'])+');'],capture_output=True,check=True)
sql(schema)
w=api('workflows','POST',{'name':'Personal Lead Engine - Hunter Recruitment Discovery','nodes':nodes,'connections':{a['name']:edge(b['name']) for a,b in zip(nodes,nodes[1:])},'settings':{'executionOrder':'v1','saveDataSuccessExecution':'none','saveDataErrorExecution':'none'}})
api('workflows/'+w['id']+'/activate','POST',{'versionId':w['versionId']})
print(json.dumps({'hunter_discovery_workflow':w['id'],'active':True,'daily_search_cap':20,'contacts_require_review':True,'emails_sent':0}))
PY
