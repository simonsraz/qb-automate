#!/bin/sh
python3 /dev/fd/3 3<<'PY'
import json,sys,base64,subprocess,urllib.request,uuid,copy
p=json.loads(base64.b64decode(sys.stdin.read()))
c=json.loads(subprocess.check_output(['docker','inspect','n8n-n8n-1']))[0];ip=next(v['IPAddress'] for v in c['NetworkSettings']['Networks'].values() if v.get('IPAddress'))
def api(path,method='GET',body=None):
 req=urllib.request.Request('http://'+ip+':5678/api/v1/'+path,method=method,data=json.dumps(body).encode() if body is not None else None,headers={'X-N8N-API-KEY':p['key'],'Content-Type':'application/json'})
 with urllib.request.urlopen(req,timeout=90) as r:return json.load(r)
def node(name,typ,params,version=2,cred=None):
 n={'id':str(uuid.uuid4()),'name':name,'type':'n8n-nodes-base.'+typ,'typeVersion':version,'position':[0,0],'parameters':params}
 if cred:n['credentials']=cred
 return n
def edge(name):return {'main':[[{'node':name,'type':'main','index':0}]]}
pg=json.loads(subprocess.check_output(['docker','inspect','n8n-postgres-1']))[0];env=dict(v.split('=',1) for v in pg['Config']['Env'] if '=' in v)
def sql(q,db='rezzen_ai'):return subprocess.check_output(['docker','exec','n8n-postgres-1','psql','-U',env.get('POSTGRES_USER','postgres'),'-d',db,'-At','-v','ON_ERROR_STOP=1','-c',q],text=True)
assert not sql("SELECT id FROM workflow_entity WHERE name='Personal Lead Engine - TheirStack Remote Jobs'",env.get('POSTGRES_DB','n8n')).strip(),'Already exists'
contact=api('workflows/267tuU6TqoURYodO');discovery=api('workflows/o9zQ7eGKL3Q6fmzx')
pgcred=next(n['credentials'] for n in contact['nodes'] if n['name']=='Get Qualified Jobs')
sql("CREATE TABLE IF NOT EXISTS personal_theirstack_requests(day date PRIMARY KEY,reserved_results integer NOT NULL CHECK(reserved_results=10),created_at timestamptz NOT NULL DEFAULT now()); GRANT SELECT,INSERT ON personal_theirstack_requests TO rezzen_ai_user; INSERT INTO job_sources(name,url,active) SELECT 'TheirStack','https://theirstack.com/',true WHERE NOT EXISTS(SELECT 1 FROM job_sources WHERE name='TheirStack');")
manual=node('Manual','manualTrigger',{},1);schedule=node('Daily','scheduleTrigger',{'rule':{'interval':[{'field':'hours','hoursInterval':24}]}},1.2)
claim=node('Reserve Daily Ten Results','postgres',{'operation':'executeQuery','query':"INSERT INTO personal_theirstack_requests(day,reserved_results) VALUES((now() AT TIME ZONE 'Asia/Dhaka')::date,10) ON CONFLICT DO NOTHING RETURNING day;",'options':{}},2.6,pgcred)
fetch=node('Fetch Remote Jobs','httpRequest',{'method':'POST','url':'https://api.theirstack.com/v1/jobs/search','authentication':'genericCredentialType','genericAuthType':'httpHeaderAuth','sendBody':True,'specifyBody':'json','jsonBody':json.dumps({'job_title_or':['Laravel','PHP','WordPress','Shopify','Vue','React','Flutter','AI automation','n8n','API integration','ERP developer'],'remote':True,'posted_at_max_age_days':7,'limit':10,'include_total_results':False}),'options':{'timeout':90000}},4.2,{'httpHeaderAuth':{'id':'zdXJwlNwjkyvowLG','name':'TheirStack API'}})
normalize=node('Normalize Jobs','code',{'jsCode':r"""const out=[];for(const j of $json.data||[]){const link=String(j.url||'');if(!/^https:\/\//i.test(link)||!j.job_title||!j.company)continue;const date=Date.parse(j.date_posted||'');if(!Number.isFinite(date))continue;out.push({json:{title:j.job_title,company:j.company,link,source:'TheirStack',published_at:new Date(date).toISOString(),description:'Location: '+String(j.location||'Unknown')+'\nWorkplace: Remote\nSource: TheirStack; verify original application instructions.\nCompany website: '+String(j.company_domain||'')+'\n'+String(j.description||'')}});}return out;"""})
save=copy.deepcopy(next(n for n in discovery['nodes'] if n['name']=='Save Opportunities'));save['id']=str(uuid.uuid4());save['name']='Save TheirStack Jobs'
nodes=[manual,schedule,claim,fetch,normalize,save];connections={a['name']:edge(b['name']) for a,b in [(manual,claim),(schedule,claim),(claim,fetch),(fetch,normalize),(normalize,save)]}
subprocess.run(['docker','exec','n8n-n8n-1','node','-e','new Function('+json.dumps(normalize['parameters']['jsCode'])+');'],capture_output=True,check=True)
w=api('workflows','POST',{'name':'Personal Lead Engine - TheirStack Remote Jobs','nodes':nodes,'connections':connections,'settings':{'executionOrder':'v1','saveDataSuccessExecution':'none','saveDataErrorExecution':'none'}})
print(json.dumps({'workflow':w['id'],'created':True}))
r=subprocess.run(['docker','exec','-e','N8N_RUNNERS_ENABLED=false','-e','N8N_RUNNERS_BROKER_PORT=5689','n8n-n8n-1','n8n','execute','--id='+w['id'],'--rawOutput'],capture_output=True,text=True,timeout=240)
decoder=json.JSONDecoder();result=None
for i,ch in enumerate(r.stdout):
 if ch!='{':continue
 try:
  obj,_=decoder.raw_decode(r.stdout[i:]);root=obj if 'resultData' in obj else obj.get('data',{})
  if 'resultData' in root:result=root['resultData'];break
 except (ValueError,AttributeError):pass
assert result is not None,'Missing execution result'
if result.get('error'):
 err=result['error'];print(json.dumps({'failed_node':result.get('lastNodeExecuted'),'http_code':err.get('httpCode') or err.get('context',{}).get('httpCode'),'active':False}));sys.exit(2)
data=result.get('runData',{});received=data.get('Fetch Remote Jobs',[{}])[-1].get('data',{}).get('main',[[{}]])[0][0].get('json',{}).get('data',[])
api('workflows/'+w['id']+'/activate','POST',{'versionId':w['versionId']})
print(json.dumps({'authenticated':True,'received':len(received),'active':True,'daily_result_cap':10,'emails_sent_by_this_workflow':0}))
print(sql("SELECT json_build_object('stored_theirstack_jobs',count(*)) FROM job_opportunities WHERE source_id IN(SELECT id FROM job_sources WHERE name='TheirStack');"))
PY
