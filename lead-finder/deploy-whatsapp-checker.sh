#!/bin/sh
python3 /dev/fd/3 3<<'PY'
import json,sys,subprocess,urllib.request,copy,uuid
p=json.load(sys.stdin)
c=json.loads(subprocess.check_output(['docker','inspect','n8n-n8n-1']))[0];ip=next(v['IPAddress'] for v in c['NetworkSettings']['Networks'].values() if v.get('IPAddress'))
def api(path,method='GET',body=None):
 req=urllib.request.Request('http://'+ip+':5678/api/v1/'+path,method=method,data=json.dumps(body).encode() if body is not None else None,headers={'X-N8N-API-KEY':p['key'],'Content-Type':'application/json'})
 with urllib.request.urlopen(req,timeout=60) as r:return json.load(r)
pg=json.loads(subprocess.check_output(['docker','inspect','n8n-postgres-1']))[0];env=dict(v.split('=',1) for v in pg['Config']['Env'] if '=' in v)
def sql(q,db=None):
 return subprocess.check_output(['docker','exec','n8n-postgres-1','psql','-U',env.get('POSTGRES_USER','postgres'),'-d',db or env.get('POSTGRES_DB','n8n'),'-v','ON_ERROR_STOP=1','-At','-c',q],text=True)
name='Quick Business - Lead WhatsApp Status Checker'
existing=sql("SELECT id FROM workflow_entity WHERE name='"+name+"';").strip()
if existing:raise RuntimeError('Checker already exists; inspect rather than duplicating')
source=api('workflows/pYo1jwk45ZxPPrH9')
credential=next(n['credentials']['postgres'] for n in source['nodes'] if n['name']=='Save Verification')
provider=copy.deepcopy(next(n for n in source['nodes'] if n['name']=='Check number on whatsapp'))
provider.update({'id':str(uuid.uuid4()),'name':'Check WhatsApp Registration','position':[440,80]})
provider['parameters']['phoneOrJid']='={{ $json.phone }}'
provider['onError']='continueRegularOutput'
def node(name,kind,params,version=1,pos=None,**extra):
 return dict(id=str(uuid.uuid4()),name=name,type='n8n-nodes-base.'+kind,typeVersion=version,position=pos or [0,0],parameters=params,**extra)
select="""WITH candidate AS (
 SELECT p.id,p.phone FROM prospects p JOIN business_profiles b ON b.id=p.business_id
 WHERE p.business_id=1 AND b.storage_approved AND b.enabled AND p.source<>'manual_test'
 AND p.phone ~ '^\\+[1-9][0-9]{7,14}$'
 AND NOT EXISTS(SELECT 1 FROM lead_business_exclusions x WHERE x.business_id=p.business_id AND x.match_key=regexp_replace(lower(p.name),'[^[:alnum:]]','','g'))
 AND (p.whatsapp_checked_at IS NULL OR p.whatsapp_checked_at<now()-CASE WHEN p.whatsapp_check_error IS NOT NULL OR p.whatsapp_exists IS NULL THEN interval '1 hour' ELSE interval '30 days' END)
 AND NOT EXISTS(SELECT 1 FROM prospects busy WHERE busy.business_id=p.business_id AND busy.whatsapp_check_error='verification_in_progress' AND busy.whatsapp_checked_at>now()-interval '5 minutes')
 ORDER BY p.whatsapp_checked_at NULLS FIRST,p.id LIMIT 1 FOR UPDATE OF p SKIP LOCKED
) UPDATE prospects p SET whatsapp_checked_at=now(),whatsapp_check_error='verification_in_progress',updated_at=now()
FROM candidate c WHERE p.id=c.id RETURNING p.id,p.phone;"""
parse="""const lead=$('Claim One Number').first().json,r=$json;
const exists=!r.error&&typeof r.exists==='boolean'?r.exists:null;
return [{json:{id:lead.id,phone:lead.phone,exists,error:exists===null?'Provider error or missing boolean result':null}}];"""
save="""UPDATE prospects SET whatsapp_exists=$3::boolean,whatsapp_checked_at=now(),whatsapp_check_error=NULLIF($4::text,''),updated_at=now()
WHERE id=$1::bigint AND business_id=1 AND phone=$2::text
RETURNING id,whatsapp_status,whatsapp_checked_at;"""
nodes=[node('Every 5 Minutes','scheduleTrigger',{'rule':{'interval':[{'field':'minutes','minutesInterval':5}]}},1.2),
 node('Manual Check','manualTrigger',{},1,[0,200]),
 node('Claim One Number','postgres',{'operation':'executeQuery','query':select,'options':{}},2.6,[220,80],credentials={'postgres':credential}),
 provider,node('Interpret Registration','code',{'jsCode':parse},2,[660,80]),
 node('Save WhatsApp Status','postgres',{'operation':'executeQuery','query':save,'options':{'queryReplacement':"={{ [$json.id,$json.phone,$json.exists,$json.error] }}"}},2.6,[880,80],credentials={'postgres':credential})]
def edge(n):return {'main':[[{'node':n,'type':'main','index':0}]]}
connections={'Every 5 Minutes':edge('Claim One Number'),'Manual Check':edge('Claim One Number'),'Claim One Number':edge('Check WhatsApp Registration'),'Check WhatsApp Registration':edge('Interpret Registration'),'Interpret Registration':edge('Save WhatsApp Status')}
sql('BEGIN; PREPARE checker_query AS '+select+' DEALLOCATE checker_query; ROLLBACK;','universal_lead_engine')
w=api('workflows','POST',{'name':name,'nodes':nodes,'connections':connections,'settings':{'executionOrder':'v1','timezone':'Asia/Dhaka','saveDataSuccessExecution':'none','saveDataErrorExecution':'none','saveExecutionProgress':False}})
# Prove one real registration/storage cycle before activating recurring checks.
r=subprocess.run(['docker','exec','-e','N8N_RUNNERS_ENABLED=false','-e','N8N_RUNNERS_BROKER_PORT=5689','n8n-n8n-1','n8n','execute','--id='+w['id'],'--rawOutput'],capture_output=True,text=True,timeout=120)
decoder=json.JSONDecoder();data=None
for i,char in enumerate(r.stdout):
 if char!='{':continue
 try:
  candidate,_=decoder.raw_decode(r.stdout[i:])
  if isinstance(candidate,dict) and ('data' in candidate or 'resultData' in candidate):data=candidate;break
 except ValueError:pass
if not data:raise RuntimeError('Validation returned no execution data; checker left inactive')
root=data if 'resultData' in data else data.get('data',data);result=root.get('resultData',root)
if result.get('error'):raise RuntimeError('Validation execution error; checker left inactive')
entries=result.get('runData',{}).get('Save WhatsApp Status',[])
summary=[]
for run in entries:
 for branch in run.get('data',{}).get('main',[]):
  for item in branch or []:
   summary.append({k:item['json'].get(k) for k in ['id','whatsapp_status']})
if not summary:raise RuntimeError('No number checked; inspect before activation')
api('workflows/'+w['id']+'/activate','POST',{'versionId':w['versionId']})
check=api('workflows/'+w['id']);assert check['active'] and check['activeVersionId']==check['versionId']
print(json.dumps({'workflow_id':w['id'],'active':True,'interval_minutes':5,'numbers_per_run':1,'test_results':summary,'consent_modified':False,'send_nodes':0,'leads_deleted':0}))
print(sql("SELECT json_build_object('status',whatsapp_status,'count',count(*)) FROM prospects WHERE business_id=1 AND source<>'manual_test' GROUP BY whatsapp_status;",'universal_lead_engine'))
PY
