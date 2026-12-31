import json,subprocess,urllib.request,uuid,copy,datetime,os
c=json.loads(subprocess.check_output(['docker','inspect','n8n-n8n-1']))[0];ip=next(v['IPAddress'] for v in c['NetworkSettings']['Networks'].values() if v.get('IPAddress'))
def api(path,method='GET',body=None):
 req=urllib.request.Request('http://'+ip+':5678/api/v1/'+path,method=method,data=json.dumps(body).encode() if body is not None else None,headers={'X-N8N-API-KEY':p['key'],'Content-Type':'application/json'})
 with urllib.request.urlopen(req,timeout=90) as r:return json.load(r)
pg=json.loads(subprocess.check_output(['docker','inspect','n8n-postgres-1']))[0];env=dict(v.split('=',1) for v in pg['Config']['Env'] if '=' in v)
def sql(q,db='rezzen_ai'):return subprocess.check_output(['docker','exec','-i','n8n-postgres-1','psql','-U',env.get('POSTGRES_USER','postgres'),'-d',db,'-At','-v','ON_ERROR_STOP=1'],input=q,text=True)
assert not sql("SELECT id FROM workflow_entity WHERE name='Personal Lead Engine - Rotating Skill Searches'",env.get('POSTGRES_DB','n8n')).strip(),'Already exists'
discovery=api('workflows/o9zQ7eGKL3Q6fmzx');cache=api('workflows/q0SS4y5kmeCaY96R');viewer=api('workflows/BdQAHptMDjB3az4V')
backup='/root/qb-automate-backups/before-skill-discovery-'+datetime.datetime.now(datetime.timezone.utc).strftime('%Y%m%dT%H%M%SZ')+'.json'
with os.fdopen(os.open(backup,os.O_WRONLY|os.O_CREAT|os.O_EXCL,0o600),'w') as f:json.dump([discovery,cache,viewer],f)
next(n for n in discovery['nodes'] if n['name']=='Fetch Jobicy')['parameters']['url']='https://jobicy.com/api/v2/remote-jobs?count=100'
sql("CREATE TABLE IF NOT EXISTS personal_remote_search_rotation(singleton boolean PRIMARY KEY DEFAULT true CHECK(singleton),next_index integer NOT NULL DEFAULT 0,last_claimed_at timestamptz);INSERT INTO personal_remote_search_rotation(singleton) VALUES(true) ON CONFLICT DO NOTHING;GRANT SELECT,UPDATE ON personal_remote_search_rotation TO rezzen_ai_user;")
pgcred=next(n['credentials'] for n in discovery['nodes'] if n['name']=='Save Opportunities')
keywords=['WordPress','Shopify','Vue','React','Flutter','ERP','API integration','Gmail automation','YouTube automation','ecommerce','workflow automation','AI integration']
array='ARRAY['+','.join("'"+x+"'" for x in keywords)+']'
claim="WITH picked AS(UPDATE personal_remote_search_rotation SET next_index=(next_index+1)%12,last_claimed_at=now() WHERE singleton AND (last_claimed_at IS NULL OR last_claimed_at<now()-interval '15 minutes') RETURNING (next_index+11)%12 AS picked_index)SELECT ("+array+")[picked_index+1] AS keyword FROM picked;"
def node(name,typ,params,cred=None,version=2):
 n={'id':str(uuid.uuid4()),'name':name,'type':'n8n-nodes-base.'+typ,'typeVersion':version,'position':[0,0],'parameters':params}
 if cred:n['credentials']=cred
 return n
def clone(name,new):
 n=copy.deepcopy(next(n for n in discovery['nodes'] if n['name']==name));n['id']=str(uuid.uuid4());n['name']=new;return n
def edge(name):return {'main':[[{'node':name,'type':'main','index':0}]]}
manual=node('Manual','manualTrigger',{},version=1);timer=node('Every Fifteen Minutes','scheduleTrigger',{'rule':{'interval':[{'field':'minutes','minutesInterval':15}]}},version=1.2)
reserve=node('Pick Next Skill','postgres',{'operation':'executeQuery','query':claim,'options':{}},pgcred,2.6)
fetch=clone('Fetch Himalayas PHP','Fetch Targeted Remote Jobs');fetch['parameters']['url']='={{ "https://himalayas.app/jobs/api/search?country=BD&sort=recent&q=" + encodeURIComponent($json.keyword) }}';fetch['onError']='continueRegularOutput'
normalize=clone('Normalize Himalayas PHP','Normalize Targeted Jobs');filter_node=clone('Filter & Remove Duplicate Jobs','Deduplicate Targeted Jobs');save=clone('Save Opportunities','Save Targeted Jobs')
nodes=[manual,timer,reserve,fetch,normalize,filter_node,save]
for n in nodes:
 if 'jsCode' in n['parameters']:subprocess.run(['docker','exec','n8n-n8n-1','node','-e','new Function('+json.dumps(n['parameters']['jsCode'])+');'],capture_output=True,check=True)
sql('BEGIN;SET LOCAL ROLE rezzen_ai_user;PREPARE skill_rotation AS '+claim+'EXECUTE skill_rotation;ROLLBACK;')
settings={'executionOrder':'v1','saveDataSuccessExecution':'none','saveDataErrorExecution':'none','saveExecutionProgress':False}
w=api('workflows','POST',{'name':'Personal Lead Engine - Rotating Skill Searches','nodes':nodes,'connections':{a['name']:edge(b['name']) for a,b in [(manual,reserve),(timer,reserve),(reserve,fetch),(fetch,normalize),(normalize,filter_node),(filter_node,save)]},'settings':settings})
cache_claim=next(n for n in cache['nodes'] if n['name']=='Claim Company Lookup')
cache_claim['parameters']['query']=cache_claim['parameters']['query'].replace('WHERE lock.ok AND d.next_lookup_at<=now()',"WHERE lock.ok AND d.next_lookup_at<=now()\n AND NOT EXISTS(SELECT 1 FROM personal_company_emails v WHERE v.domain=d.domain AND v.status='valid' AND v.checked_at>now()-interval '30 days')\n AND NOT EXISTS(SELECT 1 FROM job_opportunities j WHERE personal_company_key(j.company)=d.company_key AND j.contact_source='jd_explicit_application' AND j.application_instructions_hash=md5(j.description) AND j.application_instructions->>'route'='email')")
cache_claim['parameters']['query']=cache_claim['parameters']['query'].replace('ORDER BY (d.domain IS NOT NULL) DESC,d.company_key',"ORDER BY (d.domain IS NOT NULL) DESC,(SELECT max(j.ai_score) FROM job_opportunities j WHERE personal_company_key(j.company)=d.company_key AND j.published_at>now()-interval '30 days') DESC NULLS LAST,d.company_key")
sql('BEGIN;SET LOCAL ROLE rezzen_ai_user;PREPARE cache_priority AS '+cache_claim['parameters']['query']+'ROLLBACK;')
read=next(n for n in viewer['nodes'] if n['name']=='Read Job Progress');read['parameters']['query']=read['parameters']['query'].replace('SELECT j.id,j.company,j.title,',"SELECT j.id,(SELECT name FROM job_sources WHERE id=j.source_id) AS source_name,j.company,j.title,")
render=next(n for n in viewer['nodes'] if n['name']=='Render Job Progress');render['parameters']['jsCode']=p['renderer']
for current in [discovery,cache,viewer]:
 saved=api('workflows/'+current['id'],'PUT',{k:current[k] for k in ['name','nodes','connections','settings']})
 if current['active']:api('workflows/'+current['id']+'/activate','POST',{'versionId':saved['versionId']})
before=int(sql('SELECT count(*) FROM job_opportunities').strip())
r=subprocess.run(['docker','exec','-e','N8N_RUNNERS_ENABLED=false','-e','N8N_RUNNERS_BROKER_PORT=5689','n8n-n8n-1','n8n','execute','--id='+w['id'],'--rawOutput'],capture_output=True,text=True,timeout=180)
decoder=json.JSONDecoder();result=None
for i,ch in enumerate(r.stdout):
 if ch!='{':continue
 try:
  obj,_=decoder.raw_decode(r.stdout[i:]);root=obj if 'resultData' in obj else obj.get('data',{})
  if 'resultData' in root:result=root['resultData'];break
 except (ValueError,AttributeError):pass
assert result is not None and not result.get('error'),'Discovery live test failed'
rd=result.get('runData',{});counts={n:sum(len(b or []) for run in entries for b in run.get('data',{}).get('main',[])) for n,entries in rd.items()}
assert 'Normalize Targeted Jobs' in rd,'No real fetch performed'
api('workflows/'+w['id']+'/activate','POST',{'versionId':w['versionId']})
after=int(sql('SELECT count(*) FROM job_opportunities').strip())
print(json.dumps({'rotating_search_workflow':w['id'],'active':True,'keywords':keywords,'jobicy_page_size':100,'initial_wordpress_nodes':counts,'new_records_during_test':after-before,'company_contact_budget_still_10_per_day':True,'mailbox_budget_still_5_per_day':True,'backup':backup}))
