import json,subprocess,urllib.request,uuid,datetime,os
container=json.loads(subprocess.check_output(['docker','inspect','n8n-n8n-1']))[0]
ip=next(v['IPAddress'] for v in container['NetworkSettings']['Networks'].values() if v.get('IPAddress'))
def api(path,method='GET',body=None):
 req=urllib.request.Request('http://'+ip+':5678/api/v1/'+path,method=method,data=json.dumps(body).encode() if body is not None else None,headers={'X-N8N-API-KEY':p['key'],'Content-Type':'application/json'})
 with urllib.request.urlopen(req,timeout=90) as r:return json.load(r)
pg=json.loads(subprocess.check_output(['docker','inspect','n8n-postgres-1']))[0];env=dict(v.split('=',1) for v in pg['Config']['Env'] if '=' in v)
def sql(q):return subprocess.check_output(['docker','exec','-i','n8n-postgres-1','psql','-U',env.get('POSTGRES_USER','postgres'),'-d','rezzen_ai','-At','-v','ON_ERROR_STOP=1'],input=q,text=True)
name='Personal Lead Engine - Batch Application Approval'
assert not subprocess.check_output(['docker','exec','n8n-postgres-1','psql','-U',env.get('POSTGRES_USER','postgres'),'-d',env.get('POSTGRES_DB','n8n'),'-At','-c',"SELECT id FROM workflow_entity WHERE name='"+name+"'"],text=True).strip(),'Already deployed; inspect first'
draft=api('workflows/BxUyHc5ECTcopH5G');viewer=api('workflows/BdQAHptMDjB3az4V');sender=api('workflows/DFwjA5pKyCvZxRSx')
backup='/root/qb-automate-backups/before-fast-approval-'+datetime.datetime.now(datetime.timezone.utc).strftime('%Y%m%dT%H%M%SZ')+'.json'
with os.fdopen(os.open(backup,os.O_WRONLY|os.O_CREAT|os.O_EXCL,0o600),'w') as f:json.dump([draft,viewer,sender],f)
sql('BEGIN;'+p['schema']+'COMMIT;')
selector="""WITH by_company AS(SELECT DISTINCT ON(personal_company_key(j.company)) j.*
FROM personal_fast_eligible_jobs j WHERE NOT EXISTS(SELECT 1 FROM outreach_emails e JOIN job_opportunities k ON k.id=e.job_id
WHERE lower(trim(e.recipient_email))=lower(trim(j.contact_email)) OR personal_company_key(k.company)=personal_company_key(j.company))
ORDER BY personal_company_key(j.company),j.ai_score DESC,j.id),
by_recipient AS(SELECT DISTINCT ON(lower(trim(contact_email))) * FROM by_company ORDER BY lower(trim(contact_email)),ai_score DESC,id)
SELECT * FROM by_recipient ORDER BY ai_score DESC,id LIMIT 20;"""
get=next(n for n in draft['nodes'] if n['name']=='Get Reviewed Contact');get['parameters']['query']=selector
pgcred=get['credentials']
code=p['draft_code'].replace("const job=$('Get Reviewed Contact').first().json;","return $input.all().map(item=>{\nconst job=item.json;")+ '\n});'
assert code!=p['draft_code']+'\n});'
validate=next(n for n in draft['nodes'] if n['name']=='Validate Email Draft')
validate['parameters']={'mode':'runOnceForAllItems','jsCode':code}
for n in draft['nodes']:
 if n['type']=='n8n-nodes-base.scheduleTrigger':n['parameters']={'rule':{'interval':[{'field':'minutes','minutesInterval':1}]}}
read=next(n for n in viewer['nodes'] if n['name']=='Read Job Progress')
read['parameters']['query']=read['parameters']['query'].replace(" to_char(now() AT TIME ZONE", " personal_create_review_batch() AS review_batch,\n to_char(now() AT TIME ZONE")
assert 'AS review_batch' in read['parameters']['query']
next(n for n in viewer['nodes'] if n['name']=='Render Job Progress')['parameters']['jsCode']=p['renderer']
# Validate the generated page and all embedded browser code before publishing.
js="const assert=require('assert');const render=new Function('$json',"+json.dumps(p['renderer'])+");const html=render({summary:{},review_batch:{token:'fixture',drafts:[{company:'<script>bad</script>',url:'javascript:bad',email_id:1,recipient_email:'fixture@example.invalid',email_body:'<img src=x>',subject:'Fixture'}]}})[0].json.body;assert(html.includes('Approve selected and queue sending'));assert(!html.includes('<script>bad</script>'));assert(!html.includes('href=\"javascript:'));for(const m of html.matchAll(/<script>([\\s\\S]*?)<[/]script>/g))new Function(m[1]);console.log('Review renderer escaping and client syntax passed');"
print(subprocess.check_output(['docker','exec','n8n-n8n-1','node','-e',js],text=True).strip())
# App-role query and draft generation check. Data stays inside the server.
raw=sql("SET ROLE rezzen_ai_user;SELECT coalesce(jsonb_agg(x),'[]'::jsonb) FROM("+selector.rstrip(';')+")x;")
rows=json.loads(raw.splitlines()[-1])
genjs="const rows="+json.dumps(rows)+";const result=new Function('$input',"+json.dumps(code)+")({all:()=>rows.map(json=>({json}))});console.log(JSON.stringify(result.map(x=>x.json)));"
generated=json.loads(subprocess.check_output(['docker','exec','n8n-n8n-1','node','-e',genjs],text=True))
assert len(generated)==len(rows)
# Keep the existing parameterized, idempotent save node and unique job/recipient constraint.
# A single generator handles its scheduled queue; review rejects duplicate companies/recipients again.
def node(name,typ,params,cred=None,version=2):
 n={'id':str(uuid.uuid4()),'name':name,'type':'n8n-nodes-base.'+typ,'typeVersion':version,'position':[0,0],'parameters':params}
 if cred:n['credentials']=cred
 return n
auth=next(n['credentials'] for n in viewer['nodes'] if n['type']=='n8n-nodes-base.webhook')
web=node('Approve Applications','webhook',{'httpMethod':'POST','path':'personal-lead-engine-approve','authentication':'basicAuth','responseMode':'responseNode','options':{}},auth);web['webhookId']=str(uuid.uuid4())
validate_request=node('Validate Selection','code',{'jsCode':p['request_code']})
approve=node('Approve Reviewed Batch','postgres',{'operation':'executeQuery','query':'SELECT personal_approve_review_batch($1::uuid,$2::jsonb) AS result;','options':{'queryReplacement':'={{ [$json.token, JSON.stringify($json.ids)] }}'}},pgcred,2.6)
approve['onError']='continueRegularOutput'
result=node('Approval Result','code',{'jsCode':"const n=Number($json.result?.approved||0);const ok=n>0;return [{json:{body:'<!doctype html><html><head><meta charset=\"utf-8\"><title>Application approval</title></head><body><main><h1>'+(ok?n+' applications queued':'Approval not completed')+'</h1><p>'+(ok?'Your approved applications will follow the existing daily limit and sending gaps.':'Refresh the progress page and review again. The batch may have expired or an application changed.')+'</p><a href=\"/webhook/personal-lead-engine\">Back to applications</a></main></body></html>'}}];"})
response=node('Return Approval Result','respondToWebhook',{'respondWith':'text','responseBody':'={{ $json.body }}','options':{'responseHeaders':{'entries':[{'name':'Content-Type','value':'text/html; charset=utf-8'},{'name':'Cache-Control','value':'no-store'},{'name':'X-Frame-Options','value':'DENY'},{'name':'Referrer-Policy','value':'no-referrer'}]}}},version=1.4)
nodes=[web,validate_request,approve,result,response]
settings={'executionOrder':'v1','saveDataSuccessExecution':'none','saveDataErrorExecution':'none','saveExecutionProgress':False}
new=api('workflows','POST',{'name':name,'nodes':nodes,'connections':{a['name']:{'main':[[{'node':b['name'],'type':'main','index':0}]]} for a,b in zip(nodes,nodes[1:])},'settings':settings})
api('workflows/'+new['id']+'/activate','POST',{'versionId':new['versionId']})
# Publish the page before enabling automatic drafts.
for w in [viewer,draft]:
 saved=api('workflows/'+w['id'],'PUT',{k:w[k] for k in ['name','nodes','connections','settings']})
 if w['active']:api('workflows/'+w['id']+'/activate','POST',{'versionId':saved['versionId']})
print(json.dumps({'approval_workflow':new['id'],'backup':backup,'eligible_distinct_drafts':len(generated),'automatic_drafts':'every minute, up to20','applications_approved':0,'manual_sends':0}))

