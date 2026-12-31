import json,subprocess,urllib.request,uuid,datetime,os,copy
# Supplied by the small stdin bootstrap. It keeps credentials in n8n and
# avoids the SSH command-length limit for deployment source.
container=json.loads(subprocess.check_output(['docker','inspect','n8n-n8n-1']))[0]
ip=next(v['IPAddress'] for v in container['NetworkSettings']['Networks'].values() if v.get('IPAddress'))
def api(path,method='GET',body=None):
 req=urllib.request.Request('http://'+ip+':5678/api/v1/'+path,method=method,data=json.dumps(body).encode() if body is not None else None,headers={'X-N8N-API-KEY':p['key'],'Content-Type':'application/json'})
 with urllib.request.urlopen(req,timeout=90) as r:return json.load(r)
pg=json.loads(subprocess.check_output(['docker','inspect','n8n-postgres-1']))[0]
env=dict(v.split('=',1) for v in pg['Config']['Env'] if '=' in v)
def sql(q,db='rezzen_ai'):
 return subprocess.check_output(['docker','exec','-i','n8n-postgres-1','psql','-U',env.get('POSTGRES_USER','postgres'),'-d',db,'-At','-v','ON_ERROR_STOP=1'],input=q,text=True)
assert not sql("SELECT id FROM workflow_entity WHERE name='Personal Lead Engine - Company Contact Cache'",env.get('POSTGRES_DB','n8n')).strip(),'Already deployed; inspect rather than recreate'
base=api('workflows/267tuU6TqoURYodO');viewer=api('workflows/BdQAHptMDjB3az4V')
sender=api('workflows/DFwjA5pKyCvZxRSx');draft=api('workflows/BxUyHc5ECTcopH5G')
backup='/root/qb-automate-backups/before-company-cache-'+datetime.datetime.now(datetime.timezone.utc).strftime('%Y%m%dT%H%M%SZ')+'.json'
with os.fdopen(os.open(backup,os.O_WRONLY|os.O_CREAT|os.O_EXCL,0o600),'w') as f:json.dump([base,viewer,sender,draft],f)
pgcred=next(n['credentials'] for n in base['nodes'] if n['name']=='Get Qualified Jobs')
serpercred=next(n['credentials'] for n in base['nodes'] if n['name']=='Search Company Website')
huntercred={'httpHeaderAuth':{'id':'A5SGhflT36aIlmsK','name':'Hunter API'}}
def node(name,typ,params,cred=None,version=2):
 n={'id':str(uuid.uuid4()),'name':name,'type':'n8n-nodes-base.'+typ,'typeVersion':version,'position':[0,0],'parameters':params}
 if cred:n['credentials']=cred
 return n
def pg_node(name,q,replacements=None):
 options={'queryReplacement':replacements} if replacements else {}
 return node(name,'postgres',{'operation':'executeQuery','query':q,'options':options},pgcred,2.6)
def code(name,src):return node(name,'code',{'jsCode':src})
def edge(name):return {'main':[[{'node':name,'type':'main','index':0}]]}
def condition(name,expr):return node(name,'if',{'conditions':{'options':{'caseSensitive':True,'leftValue':'','typeValidation':'strict','version':2},'conditions':[{'id':str(uuid.uuid4()),'leftValue':expr,'rightValue':'','operator':{'type':'boolean','operation':'true','singleValue':True}}],'combinator':'and'},'options':{}},version=2.2)
def search(name):
 n=node(name,'httpRequest',{'method':'POST','url':'https://google.serper.dev/search','authentication':'genericCredentialType','genericAuthType':'httpHeaderAuth','sendBody':True,'specifyBody':'json','jsonBody':'={{ JSON.stringify($json.payload) }}','options':{'timeout':20000}},serpercred,4.2)
 n['onError']='continueRegularOutput';return n
sql(p['schema'])
sql('SELECT personal_refresh_company_cache();')
claim="""WITH lock AS MATERIALIZED(SELECT pg_try_advisory_xact_lock(827410) ok),c AS(
 SELECT d.company_key FROM personal_company_directory d,lock
 WHERE lock.ok AND d.next_lookup_at<=now()
 AND (d.lookup_started_at IS NULL OR d.lookup_started_at<now()-interval '30 minutes')
 AND (SELECT count(*) FROM personal_company_lookup_runs WHERE (created_at AT TIME ZONE 'Asia/Dhaka')::date=(now() AT TIME ZONE 'Asia/Dhaka')::date)<10
 ORDER BY (d.domain IS NOT NULL) DESC,d.company_key LIMIT 1 FOR UPDATE OF d SKIP LOCKED
),updated AS(UPDATE personal_company_directory d SET lookup_token=gen_random_uuid()::text,lookup_started_at=now(),next_lookup_at=now()+interval '14 days' FROM c WHERE d.company_key=c.company_key RETURNING d.*),reserved AS(INSERT INTO personal_company_lookup_runs(company_key) SELECT company_key FROM updated)
SELECT * FROM updated;"""
identity="""UPDATE personal_company_directory SET domain=NULLIF($2,''),identity_status=$3,source_url=NULLIF($4,''),evidence=$5::jsonb,checked_at=now(),lookup_started_at=CASE WHEN $3='confirmed' THEN lookup_started_at ELSE NULL END,lookup_token=CASE WHEN $3='confirmed' THEN lookup_token ELSE NULL END WHERE company_key=$1 AND lookup_token=$6 AND $3 IN('confirmed','needs_review','not_found','provider_error') RETURNING *;"""
store="""WITH input AS(SELECT * FROM jsonb_to_recordset($1::jsonb) AS x(domain text,email text,origin text,source_url text,evidence text,application_evidence boolean,priority integer)), saved AS(
 INSERT INTO personal_company_emails(domain,email,origin,source_url,evidence,application_evidence,priority)
 SELECT domain,email,origin,source_url,evidence,application_evidence,priority FROM input
 ON CONFLICT(domain,email) DO UPDATE SET
 origin=CASE WHEN excluded.origin='published' THEN 'published' ELSE personal_company_emails.origin END,
 source_url=COALESCE(excluded.source_url,personal_company_emails.source_url),
 application_evidence=personal_company_emails.application_evidence OR excluded.application_evidence,
 priority=LEAST(personal_company_emails.priority,excluded.priority),
 evidence=CASE WHEN excluded.origin='published' THEN excluded.evidence ELSE personal_company_emails.evidence END RETURNING email)
 UPDATE personal_company_directory SET lookup_started_at=NULL,lookup_token=NULL,next_lookup_at=CASE WHEN $4::boolean THEN now()+interval '1 day' ELSE next_lookup_at END
 WHERE company_key=$2 AND lookup_token=$3 RETURNING (SELECT count(*) FROM saved) AS candidates_saved;"""
manual=node('Manual','manualTrigger',{},version=1)
timer=node('Every Thirty Minutes','scheduleTrigger',{'rule':{'interval':[{'field':'minutes','minutesInterval':30}]}},version=1.2)
refresh=pg_node('Reuse Company Cache','SELECT personal_refresh_company_cache() AS jobs_updated;')
claimnode=pg_node('Claim Company Lookup',claim)
known=condition('Company Domain Cached?','={{ !!$json.domain && $json.identity_status === "confirmed" }}')
prep=code('Prepare Company Google Query',"return [{json:{...$json,payload:{q:'\"'+$json.company_name+'\" official website',num:10}}}];")
google=search('Google Company Website')
choose=code('Confirm Company Domain',p['domain_code'])
save=pg_node('Save Company Identity',identity,'={{ [$json.company_key,$json.domain||"",$json.identity_status,$json.source_url||"",JSON.stringify($json.evidence||{}),$json.lookup_token] }}')
confirmed=condition('Domain Confirmed?','={{ $json.identity_status === "confirmed" }}')
emailprep=code('Prepare Company Email Search',"return [{json:{...$json,payload:{q:'site:'+$json.domain+' (\"@'+$json.domain+'\" OR contact OR careers OR email)',num:10}}}];")
emailsearch=search('Google Published Company Emails')
extract=code('Published Emails Or Guesses',p['email_code'])
store_node=pg_node('Cache Company Email Candidates',store,'={{ [JSON.stringify($json.candidates),$json.company_key,$json.lookup_token,$json.search_failed] }}')
nodes=[manual,timer,refresh,claimnode,known,prep,google,choose,save,confirmed,emailprep,emailsearch,extract,store_node]
connections={a['name']:edge(b['name']) for a,b in [(manual,refresh),(timer,refresh),(refresh,claimnode),(claimnode,known),(prep,google),(google,choose),(choose,save),(save,confirmed),(emailprep,emailsearch),(emailsearch,extract),(extract,store_node)]}
connections[known['name']]={'main':[[{'node':choose['name'],'type':'main','index':0}],[{'node':prep['name'],'type':'main','index':0}]]}
connections[confirmed['name']]={'main':[[{'node':emailprep['name'],'type':'main','index':0}],[]]}

verifyclaim="""WITH lock AS MATERIALIZED(SELECT pg_try_advisory_xact_lock(827411) ok),c AS(
 SELECT e.domain,e.email,e.status AS previous_status FROM personal_company_emails e,lock
 WHERE lock.ok AND e.next_check_at<=now()
 AND (e.check_started_at IS NULL OR e.check_started_at<now()-interval '10 minutes')
 AND (e.status='provider_pending' OR (
 (SELECT count(*) FROM personal_email_verification_runs WHERE (created_at AT TIME ZONE 'Asia/Dhaka')::date=(now() AT TIME ZONE 'Asia/Dhaka')::date)<5
 AND (SELECT count(*) FROM personal_email_verification_runs WHERE date_trunc('month',created_at AT TIME ZONE 'Asia/Dhaka')=date_trunc('month',now() AT TIME ZONE 'Asia/Dhaka'))<40))
 AND EXISTS(SELECT 1 FROM personal_company_directory d WHERE d.domain=e.domain AND d.identity_status='confirmed')
 ORDER BY (e.status='provider_pending') DESC,(e.origin='generated'),e.application_evidence DESC,e.priority,e.created_at
 LIMIT 1 FOR UPDATE OF e SKIP LOCKED
),u AS(UPDATE personal_company_emails e SET check_token=gen_random_uuid()::text,check_started_at=now(),next_check_at=now()+interval '10 minutes',poll_count=CASE WHEN c.previous_status='provider_pending' THEN e.poll_count+1 ELSE 0 END FROM c WHERE e.domain=c.domain AND e.email=c.email RETURNING e.*,c.previous_status),r AS(INSERT INTO personal_email_verification_runs(domain,email) SELECT domain,email FROM u WHERE previous_status<>'provider_pending') SELECT * FROM u;"""
versave="""UPDATE personal_company_emails SET status=$3,provider=$4,checked_at=now(),next_check_at=CASE WHEN $3='provider_pending' THEN now()+interval '1 minute' WHEN $3='valid' THEN now()+interval '30 days' ELSE now()+interval '14 days' END,check_token=NULL,check_started_at=NULL WHERE domain=$1 AND email=$2 AND check_token=$5 RETURNING status;"""
vm=node('Manual','manualTrigger',{},version=1)
vt=node('Every Five Minutes','scheduleTrigger',{'rule':{'interval':[{'field':'minutes','minutesInterval':5}]}},version=1.2)
vc=pg_node('Claim Email Verification',verifyclaim)
dns=node('Check Domain Mail Servers','httpRequest',{'url':'https://dns.google/resolve','sendQuery':True,'queryParameters':{'parameters':[{'name':'name','value':'={{ $json.domain }}'},{'name':'type','value':'MX'}]},'options':{'timeout':15000}},version=4.2);dns['onError']='continueRegularOutput'
local=code('Local Syntax And DNS Checks',p['dns_code'])
gate=condition('Mail Server Checks Pass?','={{ $json.dns_ok === true }}')
verify=node('Hunter Mailbox Verification','httpRequest',{'url':'https://api.hunter.io/v2/email-verifier','authentication':'genericCredentialType','genericAuthType':'httpHeaderAuth','sendQuery':True,'queryParameters':{'parameters':[{'name':'email','value':'={{ $json.email }}'}]},'options':{'timeout':30000,'response':{'response':{'fullResponse':True,'neverError':True,'responseFormat':'json'}}}},huntercred,4.2);verify['onError']='continueRegularOutput'
parse=code('Classify Mailbox Result',p['verify_code'])
sv=pg_node('Cache Verification Result',versave,'={{ [$json.domain,$json.email,$json.status,$json.provider,$json.check_token] }}')
fail=pg_node('Cache Local Rejection',versave,'={{ [$json.domain,$json.email,$json.local_status,$json.local_provider,$json.check_token] }}')
sync=pg_node('Reuse Verified Company Contacts','SELECT personal_refresh_company_cache() AS jobs_updated;')
vnodes=[vm,vt,vc,dns,local,gate,verify,parse,sv,fail,sync]
vconn={a['name']:edge(b['name']) for a,b in [(vm,vc),(vt,vc),(vc,dns),(dns,local),(local,gate),(verify,parse),(parse,sv),(sv,sync),(fail,sync)]}
vconn[gate['name']]={'main':[[{'node':verify['name'],'type':'main','index':0}],[{'node':fail['name'],'type':'main','index':0}]]}
for q in [claim,verifyclaim]:sql('BEGIN;PREPARE cache_claim AS '+q+'ROLLBACK;')
for ns in [nodes,vnodes]:
 for n in ns:
  if 'jsCode' in n['parameters']:subprocess.run(['docker','exec','n8n-n8n-1','node','-e','new Function('+json.dumps(n['parameters']['jsCode'])+');'],check=True,capture_output=True)
created=[]
for name,ns,conn in [('Personal Lead Engine - Company Contact Cache',nodes,connections),('Personal Lead Engine - Cached Email Verification',vnodes,vconn)]:
 w=api('workflows','POST',{'name':name,'nodes':ns,'connections':conn,'settings':{'executionOrder':'v1','saveDataSuccessExecution':'none','saveDataErrorExecution':'none'}})
 api('workflows/'+w['id']+'/activate','POST',{'versionId':w['versionId']});created.append(w['id'])
# Freshness is required even for addresses approved before this cache existed.
for w,name in [(sender,'Claim Approved Email'),(draft,'Get Reviewed Contact')]:
 n=next(n for n in w['nodes'] if n['name']==name)
 q=n['parameters']['query'];anchor="j.verification_status='valid'";assert anchor in q
 n['parameters']['query']=q.replace(anchor,anchor+" AND j.verification_checked_at>now()-interval '30 days'")
 saved=api('workflows/'+w['id'],'PUT',{k:w[k] for k in ['name','nodes','connections','settings']})
 if w['active']:api('workflows/'+w['id']+'/activate','POST',{'versionId':saved['versionId']})
# Existing dashboard summary cards expose the cached database progress.
read=next(n for n in viewer['nodes'] if n['name']=='Read Job Progress');q=read['parameters']['query']
q=q.replace("'total_jobs',","'cached_companies',(SELECT count(*) FROM personal_company_directory WHERE identity_status='confirmed'), 'cached_emails',(SELECT count(*) FROM personal_company_emails), 'cached_valid',(SELECT count(*) FROM personal_company_emails WHERE status='valid' AND checked_at>now()-interval '30 days'), 'total_jobs',",1)
read['parameters']['query']=q
render=next(n for n in viewer['nodes'] if n['name']=='Render Job Progress');render['parameters']['jsCode']=render['parameters']['jsCode'].replace("const jobs=", "cards.push(['Cached companies',s.cached_companies],['Cached email candidates',s.cached_emails],['Cached valid emails',s.cached_valid]);\nconst jobs=",1)
sql('BEGIN READ ONLY;'+q+'ROLLBACK;')
saved=api('workflows/'+viewer['id'],'PUT',{k:viewer[k] for k in ['name','nodes','connections','settings']});api('workflows/'+viewer['id']+'/activate','POST',{'versionId':saved['versionId']})
print(json.dumps({'company_workflow':created[0],'verification_workflow':created[1],'active':True,'company_searches_per_day':10,'new_verifications_per_day':5,'new_verifications_per_month':40,'cache_valid_days':30,'generated_addresses_autoapproved':False,'backup':backup}))
