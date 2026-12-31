#!/bin/sh
python3 /dev/fd/3 3<<'PY'
import json,sys,base64,subprocess,urllib.request,uuid,datetime,os,copy
p=json.loads(base64.b64decode(sys.stdin.read()))
c=json.loads(subprocess.check_output(['docker','inspect','n8n-n8n-1']))[0];ip=next(v['IPAddress'] for v in c['NetworkSettings']['Networks'].values() if v.get('IPAddress'))
def api(path,method='GET',body=None):
 req=urllib.request.Request('http://'+ip+':5678/api/v1/'+path,method=method,data=json.dumps(body).encode() if body is not None else None,headers={'X-N8N-API-KEY':p['key'],'Content-Type':'application/json'})
 with urllib.request.urlopen(req,timeout=60) as r:return json.load(r)
discovery=api('workflows/o9zQ7eGKL3Q6fmzx');evaluation=api('workflows/nt6j5Gjb7e61nWGm');sender=api('workflows/DFwjA5pKyCvZxRSx')
backup='/root/qb-automate-backups/before-more-remote-jobs-'+datetime.datetime.now(datetime.timezone.utc).strftime('%Y%m%dT%H%M%SZ')+'.json'
with os.fdopen(os.open(backup,os.O_WRONLY|os.O_CREAT|os.O_EXCL,0o600),'w') as f:json.dump({'discovery':discovery,'evaluation':evaluation,'sender':sender},f)
def find(w,name):return next(n for n in w['nodes'] if n['name']==name)
pg=json.loads(subprocess.check_output(['docker','inspect','n8n-postgres-1']))[0];env=dict(v.split('=',1) for v in pg['Config']['Env'] if '=' in v)
def sql(q,db='rezzen_ai'):return subprocess.check_output(['docker','exec','n8n-postgres-1','psql','-U',env.get('POSTGRES_USER','postgres'),'-d',db,'-v','ON_ERROR_STOP=1','-At','-c',q],text=True)
assert not sql("SELECT id FROM workflow_entity WHERE name='Personal Lead Engine - Additional Remote Sources';",env.get('POSTGRES_DB','n8n')).strip(),'Already deployed'
# Keep pacing state in its own narrowly granted table, avoiding write access to
# general engine settings for the n8n application database role.
schema="""CREATE TABLE IF NOT EXISTS personal_application_pacing(singleton boolean PRIMARY KEY DEFAULT true CHECK(singleton),next_allowed_at timestamptz NOT NULL);
DO $$ DECLARE r record; BEGIN FOR r IN SELECT DISTINCT grantee FROM information_schema.role_table_grants WHERE table_schema='public' AND table_name='outreach_emails' AND privilege_type IN ('UPDATE','INSERT') AND grantee<>'PUBLIC' LOOP EXECUTE format('GRANT SELECT,INSERT,UPDATE ON TABLE public.personal_application_pacing TO %I',r.grantee); END LOOP; END $$;"""
claim=find(sender,'Claim Approved Email')['parameters']['query']
claim=claim.replace("SELECT 1 FROM lead_engine_settings WHERE setting_key='NEXT_APPLICATION_AT' AND setting_value::timestamptz>clock_timestamp()","SELECT 1 FROM personal_application_pacing WHERE next_allowed_at>clock_timestamp()")
start=claim.index(' INSERT INTO lead_engine_settings(',claim.index('paced AS'))
end=claim.index('\nSELECT claimed.*',start)
claim=claim[:start]+""" INSERT INTO personal_application_pacing(singleton,next_allowed_at)
 SELECT true,clock_timestamp()+make_interval(secs=>300+floor(random()*841)::integer) FROM claimed
 ON CONFLICT(singleton) DO UPDATE SET next_allowed_at=EXCLUDED.next_allowed_at
 RETURNING singleton
)
"""+claim[end:]
find(sender,'Claim Approved Email')['parameters']['query']=claim
sql('BEGIN;'+schema+'PREPARE fixed_claim AS '+claim+'EXECUTE fixed_claim;ROLLBACK;')
sql(schema)
keywords='youtube automation|gmail automation|email automation|google workspace automation|'
for w in [discovery,evaluation]:
 for n in w['nodes']:
  code=n['parameters'].get('jsCode','')
  if not code:continue
  if w==discovery and n['name'].startswith('Normalize '):
   code=code.replace('ai automation|workflow automation|','ai automation|'+keywords+'workflow automation|')
  if w==evaluation and n['name']=='Job Pre-Filter':
   code=code.replace('workflow automation|ai automation|','workflow automation|'+keywords+'ai automation|')
  n['parameters']['jsCode']=code
def clone(n,name):
 v=copy.deepcopy(n);v['id']=str(uuid.uuid4());v['name']=name;v['position']=[0,0];return v
manual={'id':str(uuid.uuid4()),'name':'Manual Discovery','type':'n8n-nodes-base.manualTrigger','typeVersion':1,'position':[0,0],'parameters':{}}
schedule={'id':str(uuid.uuid4()),'name':'Every Six Hours','type':'n8n-nodes-base.scheduleTrigger','typeVersion':1.2,'position':[0,0],'parameters':{'rule':{'interval':[{'field':'hours','hoursInterval':6}]}}}
nodes=[manual,schedule];connections={}
def edge(name):return {'main':[[{'node':name,'type':'main','index':0}]]}
sources=[('Remotive','https://remotive.com/api/remote-jobs?limit=200','json'),('We Work Remotely - All Other','https://weworkremotely.com/categories/all-other-remote-jobs.rss','rss'),('We Work Remotely - Sales and Marketing','https://weworkremotely.com/categories/remote-sales-and-marketing-jobs.rss','rss'),('We Work Remotely - DevOps','https://weworkremotely.com/categories/remote-devops-sysadmin-jobs.rss','rss')]
filter_node=clone(find(discovery,'Filter & Remove Duplicate Jobs'),'Filter and Deduplicate')
save=clone(find(discovery,'Save Opportunities'),'Save Additional Jobs');nodes.extend([filter_node,save]);connections[filter_node['name']]=edge(save['name'])
for name,url,kind in sources:
 fetch=clone(find(discovery,'Fetch We Work Remotely - Programming') if kind=='rss' else find(discovery,'Fetch Jobicy'),'Fetch '+name)
 fetch['parameters']['url']=url;fetch['onError']='continueRegularOutput'
 normalize=clone(find(discovery,'Normalize We Work Remotely - Programming'),'Normalize '+name)
 normalize['parameters']['jsCode']=normalize['parameters']['jsCode'].replace('const source = "We Work Remotely - Programming";','const source = '+json.dumps(name)+';')
 nodes.extend([fetch,normalize]);connections[fetch['name']]=edge(normalize['name']);connections[normalize['name']]=edge(filter_node['name'])
 for trigger in [manual,schedule]:connections.setdefault(trigger['name'],{'main':[[]]})['main'][0].append({'node':fetch['name'],'type':'main','index':0})
 def lit(v):return "'"+v.replace("'","''")+"'"
 sql('INSERT INTO job_sources(name,url,active) SELECT '+lit(name)+','+lit(url)+',true WHERE NOT EXISTS(SELECT 1 FROM job_sources WHERE name='+lit(name)+');')
code_sources=[n['parameters']['jsCode'] for w in [discovery,evaluation] for n in w['nodes'] if 'jsCode' in n['parameters']]+[n['parameters']['jsCode'] for n in nodes if 'jsCode' in n['parameters']]
js='for(const s of '+json.dumps(code_sources)+')new Function(s);'
subprocess.run(['docker','exec','n8n-n8n-1','node','-e',js],capture_output=True,check=True)
for w in [discovery,evaluation,sender]:
 saved=api('workflows/'+w['id'],'PUT',{k:w[k] for k in ['name','nodes','connections','settings']})
 if w['active']:api('workflows/'+w['id']+'/activate','POST',{'versionId':saved['versionId']})
w=api('workflows','POST',{'name':'Personal Lead Engine - Additional Remote Sources','nodes':nodes,'connections':connections,'settings':{'executionOrder':'v1','saveDataSuccessExecution':'none','saveDataErrorExecution':'none'}})
api('workflows/'+w['id']+'/activate','POST',{'versionId':w['versionId']})
print(json.dumps({'additional_discovery_workflow':w['id'],'active':True,'new_sources':[x[0] for x in sources],'automation_keywords_added':True,'sender_pacing_permission_fix':True,'backup':backup,'emails_sent_by_update':0}))
PY
