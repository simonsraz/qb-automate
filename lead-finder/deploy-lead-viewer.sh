#!/bin/sh
python3 /dev/fd/3 3<<'PY'
import json,sys,subprocess,urllib.request,urllib.error,secrets,uuid,base64,time
p=json.load(sys.stdin)
c=json.loads(subprocess.check_output(['docker','inspect','n8n-n8n-1']))[0]
ip=next(v['IPAddress'] for v in c['NetworkSettings']['Networks'].values() if v.get('IPAddress'))
base='http://'+ip+':5678'
def api(path,method='GET',body=None):
 req=urllib.request.Request(base+'/api/v1/'+path,method=method,data=json.dumps(body).encode() if body is not None else None,headers={'X-N8N-API-KEY':p['key'],'Content-Type':'application/json'})
 try:
  with urllib.request.urlopen(req,timeout=30) as r:return json.load(r)
 except urllib.error.HTTPError as e:
  message=e.read().decode().replace(p['key'],'[REDACTED]')
  raise RuntimeError('n8n API '+str(e.code)+' '+message[:500]) from None
name='Quick Business - Lead Viewer and CSV Export'
pg_container=json.loads(subprocess.check_output(['docker','inspect','n8n-postgres-1']))[0]
env=dict(v.split('=',1) for v in pg_container['Config']['Env'] if '=' in v)
existing=subprocess.run(['docker','exec','n8n-postgres-1','psql','-U',env.get('POSTGRES_USER','postgres'),'-d',env.get('POSTGRES_DB',env.get('POSTGRES_USER','postgres')),'-At','-c',"SELECT id FROM workflow_entity WHERE name='Quick Business - Lead Viewer and CSV Export';"],capture_output=True,text=True)
if existing.returncode:raise RuntimeError('Unable to check existing viewer')
if existing.stdout.strip():raise RuntimeError('Viewer already exists; inspect before redeploying')
source=api('workflows/dc7k6pisKuOZ2OLB')
pg=next(n['credentials']['postgres'] for n in source['nodes'] if n['name']=='Check Existing Prospects')
if not isinstance(p.get('renderer'),str):raise RuntimeError('Renderer must be a string')
user='leadviewer';password=secrets.token_urlsafe(24)
credential=api('credentials','POST',{'name':'Quick Business Lead Viewer Login','type':'httpBasicAuth','data':{'user':user,'password':password}})
public=p['base_url'].rstrip('/')
view_path='quick-business-leads';csv_path='quick-business-leads-export'
view_url=public+'/webhook/'+view_path;csv_url=public+'/webhook/'+csv_path
code=p['renderer'].replace('__VIEW_URL__',view_url).replace('__EXPORT_URL__',csv_url)
def node(name,kind,parameters,version=1,position=None,**extra):
 return dict(id=str(uuid.uuid4()),name=name,type='n8n-nodes-base.'+kind,typeVersion=version,position=position or [0,0],parameters=parameters,**extra)
auth={'httpBasicAuth':{'id':credential['id'],'name':credential['name']}}
triggers=[node('Lead List','webhook',{'httpMethod':'GET','path':view_path,'authentication':'basicAuth','responseMode':'responseNode','options':{}},2,[0,0],credentials=auth,webhookId=str(uuid.uuid4())),node('CSV Export','webhook',{'httpMethod':'GET','path':csv_path,'authentication':'basicAuth','responseMode':'responseNode','options':{}},2,[0,200],credentials=auth,webhookId=str(uuid.uuid4()))]
query="""SELECT COALESCE(jsonb_agg(to_jsonb(r) ORDER BY r.id DESC),'[]'::jsonb) AS leads FROM (
 SELECT p.id,p.name,p.category,p.address,p.phone,p.website,p.fit_score,p.status,p.source,p.whatsapp_exists,p.crm_exists,p.previously_contacted,p.created_at,
 EXISTS(SELECT 1 FROM potential_leads l WHERE l.prospect_id=p.id AND l.consent=TRUE AND length(trim(COALESCE(l.consent_evidence,'')))>0) AS consent
 FROM prospects p WHERE p.business_id=1 AND p.source <> 'manual_test' ORDER BY p.id DESC LIMIT 2000
) r;"""
nodes=triggers+[node('Read Business Leads','postgres',{'operation':'executeQuery','query':query,'options':{}},2.6,[260,80],credentials={'postgres':pg}),node('Render Lead List','code',{'jsCode':code},2,[520,80]),node('Return Lead List','respondToWebhook',{'respondWith':'text','responseBody':'={{ $json.body }}','options':{'responseHeaders':{'entries':[{'name':'Content-Type','value':'={{ $json.type }}'},{'name':'Content-Disposition','value':'={{ $json.disposition }}'},{'name':'Cache-Control','value':'no-store'},{'name':'X-Content-Type-Options','value':'nosniff'},{'name':'Referrer-Policy','value':'no-referrer'}]}}},1.4,[780,80])]
def edge(target):return {'main':[[{'node':target,'type':'main','index':0}]]}
w=api('workflows','POST',{'name':name,'nodes':nodes,'connections':{'Lead List':edge('Read Business Leads'),'CSV Export':edge('Read Business Leads'),'Read Business Leads':edge('Render Lead List'),'Render Lead List':edge('Return Lead List')},'settings':{'executionOrder':'v1','saveDataSuccessExecution':'none','saveDataErrorExecution':'none','saveExecutionProgress':False}})
api('workflows/'+w['id']+'/activate','POST',{'versionId':w['versionId']})
authorization='Basic '+base64.b64encode((user+':'+password).encode()).decode()
def check(path,authenticated):
 req=urllib.request.Request(base+'/webhook/'+path,headers={'Authorization':authorization} if authenticated else {})
 try:
  with urllib.request.urlopen(req,timeout=60) as r:return r.status,r.headers.get('Content-Type',''),r.read().decode()
 except urllib.error.HTTPError as e:return e.code,'',''
time.sleep(2)
unauth=check(view_path,False)[0]
page=check(view_path,True)
csv=check(csv_path,True)
print(json.dumps({'workflow_id':w['id'],'workflow_url':public+'/workflow/'+w['id'],'view_url':view_url,'export_url':csv_url,'username':user,'password':password,'checks':{'unauthenticated':unauth,'page_status':page[0],'page_content_type':page[1],'page_contains_title':'Your business leads' in page[2],'csv_status':csv[0],'csv_content_type':csv[1],'csv_has_header':'id,name,category' in csv[2]}}))
if unauth!=401 or page[0]!=200 or csv[0]!=200:raise SystemExit(1)
PY
