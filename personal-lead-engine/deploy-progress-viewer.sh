#!/bin/sh
python3 /dev/fd/3 3<<'PY'
import json,sys,base64,subprocess,urllib.request,uuid
p=json.loads(base64.b64decode(sys.stdin.read()))
c=json.loads(subprocess.check_output(['docker','inspect','n8n-n8n-1']))[0];ip=next(v['IPAddress'] for v in c['NetworkSettings']['Networks'].values() if v.get('IPAddress'))
def api(path,method='GET',body=None):
 req=urllib.request.Request('http://'+ip+':5678/api/v1/'+path,method=method,data=json.dumps(body).encode() if body is not None else None,headers={'X-N8N-API-KEY':p['key'],'Content-Type':'application/json'})
 with urllib.request.urlopen(req,timeout=60) as r:return json.load(r)
viewer=api('workflows/tIi7dicQQMSs4ezx');source=api('workflows/DFwjA5pKyCvZxRSx')
auth=next(n['credentials'] for n in viewer['nodes'] if n['type']=='n8n-nodes-base.webhook')
pgcred=next(n['credentials'] for n in source['nodes'] if n['name']=='Claim Approved Email')
pg=json.loads(subprocess.check_output(['docker','inspect','n8n-postgres-1']))[0];env=dict(v.split('=',1) for v in pg['Config']['Env'] if '=' in v)
def sql(q,db='rezzen_ai'):return subprocess.check_output(['docker','exec','n8n-postgres-1','psql','-U',env.get('POSTGRES_USER','postgres'),'-d',db,'-v','ON_ERROR_STOP=1','-At','-c',q],text=True)
assert not sql("SELECT id FROM workflow_entity WHERE name='Personal Lead Engine - Progress Viewer';",env.get('POSTGRES_DB','n8n')).strip(),'Viewer already exists'
query="""SELECT
 jsonb_build_object(
 'total_jobs',(SELECT count(*) FROM job_opportunities),
 'high_score',(SELECT count(*) FROM job_opportunities WHERE ai_score>=75),
 'eligible',(SELECT count(*) FROM job_opportunities WHERE ai_score>=75 AND published_at>=now()-interval '30 days' AND ai_reason ~ ' [|] Location eligibility: (potentially_eligible|unknown)$' AND ai_reason NOT LIKE '%Manual application required%'),
 'contacts',(SELECT count(DISTINCT lower(contact_email)) FROM job_opportunities WHERE NULLIF(trim(contact_email),'') IS NOT NULL),
 'valid',(SELECT count(DISTINCT lower(contact_email)) FROM job_opportunities WHERE verification_status='valid' AND NULLIF(trim(contact_email),'') IS NOT NULL),
 'pending_review',(SELECT count(*) FROM job_opportunities WHERE contact_status IN ('pending_review','needs_review','website_needs_review')),
 'drafts',(SELECT count(*) FROM outreach_emails WHERE status='draft'),
 'approved',(SELECT count(*) FROM outreach_emails WHERE status='approved'),
 'sent',(SELECT count(*) FROM outreach_emails WHERE status='sent'),
 'replies',(SELECT count(*) FROM outreach_emails WHERE reply_received_at IS NOT NULL),
 'failed',(SELECT count(*) FROM outreach_emails WHERE status='failed'),
 'uncertain',(SELECT count(*) FROM outreach_emails WHERE status='uncertain')) AS summary,
 COALESCE((SELECT jsonb_object_agg(setting_key,setting_value) FROM lead_engine_settings WHERE setting_key IN ('EMAIL_SENDING_ENABLED','DAILY_EMAIL_LIMIT','NEXT_APPLICATION_AT')),'{}'::jsonb) AS settings,
 COALESCE((SELECT jsonb_agg(to_jsonb(r) ORDER BY r.id DESC) FROM (
 SELECT j.id,j.company,j.title,j.url,j.ai_score,substring(j.ai_reason from 'Location eligibility: ([a-z_]+)$') AS location_status,j.contact_email,j.contact_status,j.contact_source,j.contact_source_url,j.contact_kind,j.verification_status,
 e.status AS email_status,e.subject,e.email_body,e.sent_at,e.reply_received_at,COALESCE(e.last_error,j.contact_last_error) AS last_error
 FROM job_opportunities j LEFT JOIN LATERAL(SELECT * FROM outreach_emails WHERE job_id=j.id ORDER BY id DESC LIMIT 1)e ON true
 WHERE j.ai_score>=75 OR NULLIF(trim(j.contact_email),'') IS NOT NULL ORDER BY j.id DESC LIMIT 2000)r),'[]'::jsonb) AS jobs,
 to_char(now() AT TIME ZONE 'Asia/Dhaka','YYYY-MM-DD HH24:MI')||' Bangladesh time' AS updated_at;"""
sql('BEGIN READ ONLY;'+query+'ROLLBACK;')
renderer=p['renderer'];assert isinstance(renderer,str)
js="const assert=require('assert'),render=new Function('$json',SOURCE);const out=render({summary:{},settings:{},jobs:[{company:'<script>alert(1)</script>',title:'Fixture',url:'javascript:alert(1)',contact_status:'pending'}]})[0].json.body;assert(!out.includes('<script>alert(1)</script>'));assert(out.includes('&lt;script&gt;'));assert(!out.includes('href=\"javascript:'));for(const match of out.matchAll(/<script>([\\s\\S]*?)<[/]script>/g))new Function(match[1]);console.log('Renderer escaping/URL/client syntax checks passed');".replace('SOURCE',json.dumps(renderer))
print(subprocess.check_output(['docker','exec','n8n-n8n-1','node','-e',js],text=True).strip())
def node(name,typ,params,cred=None,version=2):
 n={'id':str(uuid.uuid4()),'name':name,'type':'n8n-nodes-base.'+typ,'typeVersion':version,'position':[0,0],'parameters':params}
 if cred:n['credentials']=cred
 return n
web=node('Progress Page','webhook',{'httpMethod':'GET','path':'personal-lead-engine','authentication':'basicAuth','responseMode':'responseNode','options':{}},auth);web['webhookId']=str(uuid.uuid4())
read=node('Read Job Progress','postgres',{'operation':'executeQuery','query':query,'options':{}},pgcred,2.6)
render=node('Render Job Progress','code',{'jsCode':renderer})
respond=node('Return Progress','respondToWebhook',{'respondWith':'text','responseBody':'={{ $json.body }}','options':{'responseHeaders':{'entries':[{'name':'Content-Type','value':'text/html; charset=utf-8'},{'name':'Cache-Control','value':'no-store'},{'name':'X-Content-Type-Options','value':'nosniff'},{'name':'Referrer-Policy','value':'no-referrer'},{'name':'X-Frame-Options','value':'DENY'}]}}},version=1.4)
nodes=[web,read,render,respond]
w=api('workflows','POST',{'name':'Personal Lead Engine - Progress Viewer','nodes':nodes,'connections':{a['name']:{'main':[[{'node':b['name'],'type':'main','index':0}]]} for a,b in zip(nodes,nodes[1:])},'settings':{'executionOrder':'v1','saveDataSuccessExecution':'none','saveDataErrorExecution':'none','saveExecutionProgress':False}})
api('workflows/'+w['id']+'/activate','POST',{'versionId':w['versionId']})
print(json.dumps({'workflow':w['id'],'url':'https://n8n.rezzentech.com/webhook/personal-lead-engine','active':True,'login':'same as existing Lead Viewer','read_only':True,'emails_sent':0}))
PY
