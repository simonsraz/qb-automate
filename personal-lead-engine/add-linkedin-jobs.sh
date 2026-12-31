#!/bin/sh
python3 /dev/fd/3 3<<'PY'
import json,sys,base64,subprocess,urllib.request,uuid,copy
p=json.loads(base64.b64decode(sys.stdin.read()))
c=json.loads(subprocess.check_output(['docker','inspect','n8n-n8n-1']))[0];ip=next(v['IPAddress'] for v in c['NetworkSettings']['Networks'].values() if v.get('IPAddress'))
def api(path,method='GET',body=None):
 req=urllib.request.Request('http://'+ip+':5678/api/v1/'+path,method=method,data=json.dumps(body).encode() if body is not None else None,headers={'X-N8N-API-KEY':p['key'],'Content-Type':'application/json'})
 with urllib.request.urlopen(req,timeout=60) as r:return json.load(r)
discovery=api('workflows/o9zQ7eGKL3Q6fmzx');contact=api('workflows/267tuU6TqoURYodO')
def node(name,typ,params,version=2):return {'id':str(uuid.uuid4()),'name':name,'type':'n8n-nodes-base.'+typ,'typeVersion':version,'position':[0,0],'parameters':params}
def edge(name):return {'main':[[{'node':name,'type':'main','index':0}]]}
manual=node('Manual Search','manualTrigger',{},1)
schedule=node('Every Six Hours','scheduleTrigger',{'rule':{'interval':[{'field':'hours','hoursInterval':6}]}},1.2)
prepare=node('Choose Remote Search','code',{'jsCode':"""const groups=['(Laravel OR PHP OR ecommerce OR WordPress OR Shopify)','(Flutter OR Vue OR React OR ERP OR "API integration")','("AI automation" OR n8n OR "AI integration")','("YouTube automation" OR "Gmail automation" OR "email automation")'];const index=Math.floor(Date.now()/21600000)%groups.length;return [{json:{query:'site:linkedin.com/jobs/view/ remote '+groups[index]}}];"""})
search=copy.deepcopy(next(n for n in contact['nodes'] if n['name']=='Search Company Website'));search['id']=str(uuid.uuid4());search['name']='Search Indexed LinkedIn Jobs';search['parameters']['jsonBody']='={{ JSON.stringify({q:$json.query,num:10,tbs:"qdr:m"}) }}'
parse=node('Normalize Public Job Results','code',{'jsCode':r"""const out=[],seen=new Set();for(const r of $json.organic||[]){const link=String(r.link||'');const match=link.match(/^https?:[/][/]([a-z.]+[.])?linkedin[.]com[/]jobs[/]view[/]([^?#]+)$/i);if(!match)continue;const url='https://www.linkedin.com/jobs/view/'+match[2].replace(/[/]$/,'');if(seen.has(url))continue;seen.add(url);const raw=String(r.title||'').replace(/ [|] LinkedIn.*$/i,'').trim();const snippet=String(r.snippet||'');if(!/remote/i.test(raw+' '+snippet))continue;if(!/laravel|php|e.?commerce|wordpress|shopify|flutter|vue|react|erp|api integration|ai integration|automation|n8n/i.test(raw+' '+snippet))continue;let title=raw,company='Company requires review';const hiring=raw.match(/^(.+?) hiring (.+?)(?: in .+)?$/i);if(hiring){company=hiring[1];title=hiring[2];}const date=Date.parse(String(r.date||''));out.push({json:{title,company,link:url,source:'LinkedIn - Public Search',published_at:Number.isFinite(date)?new Date(date).toISOString():'',description:'Location: Unknown\nWorkplace: Remote mentioned in public search result; verify on LinkedIn.\nApplication method: manual review required\nSource: LinkedIn via public search. Snippet only; publication date and current availability must be confirmed.\n'+snippet}});}return out;"""})
save=copy.deepcopy(next(n for n in discovery['nodes'] if n['name']=='Save Opportunities'));save['id']=str(uuid.uuid4());save['name']='Save LinkedIn Discovery'
nodes=[manual,schedule,prepare,search,parse,save];connections={a['name']:edge(b['name']) for a,b in [(manual,prepare),(schedule,prepare),(prepare,search),(search,parse),(parse,save)]}
pg=json.loads(subprocess.check_output(['docker','inspect','n8n-postgres-1']))[0];env=dict(v.split('=',1) for v in pg['Config']['Env'] if '=' in v)
def sql(q,db='rezzen_ai'):return subprocess.check_output(['docker','exec','n8n-postgres-1','psql','-U',env.get('POSTGRES_USER','postgres'),'-d',db,'-At','-v','ON_ERROR_STOP=1','-c',q],text=True)
assert not sql("SELECT id FROM workflow_entity WHERE name='Personal Lead Engine - LinkedIn Remote Discovery'",env.get('POSTGRES_DB','n8n')).strip(),'Already exists'
for n in [prepare,parse]:subprocess.run(['docker','exec','n8n-n8n-1','node','-e','new Function('+json.dumps(n['parameters']['jsCode'])+');'],capture_output=True,check=True)
sql("INSERT INTO job_sources(name,url,active) SELECT 'LinkedIn - Public Search','https://www.linkedin.com/jobs/',true WHERE NOT EXISTS(SELECT 1 FROM job_sources WHERE name='LinkedIn - Public Search');")
w=api('workflows','POST',{'name':'Personal Lead Engine - LinkedIn Remote Discovery','nodes':nodes,'connections':connections,'settings':{'executionOrder':'v1','saveDataSuccessExecution':'none','saveDataErrorExecution':'none'}})
api('workflows/'+w['id']+'/activate','POST',{'versionId':w['versionId']})
viewer=api('workflows/BdQAHptMDjB3az4V');read=next(n for n in viewer['nodes'] if n['name']=='Read Job Progress');q=read['parameters']['query'];anchor="WHERE j.ai_score>=75 OR NULLIF(trim(j.contact_email),'') IS NOT NULL";assert anchor in q
read['parameters']['query']=q.replace(anchor,anchor+" OR j.source_id IN (SELECT id FROM job_sources WHERE name='LinkedIn - Public Search')")
saved=api('workflows/'+viewer['id'],'PUT',{k:viewer[k] for k in ['name','nodes','connections','settings']});api('workflows/'+viewer['id']+'/activate','POST',{'versionId':saved['versionId']})
print(json.dumps({'workflow':w['id'],'active':True,'serper_searches_per_day':4,'indexed_public_results_only':True,'manual_application_review':True,'viewer_includes_linkedin':True,'emails_sent':0}))
PY
