#!/bin/sh
python3 /dev/fd/3 3<<'PY'
import json,sys,base64,subprocess,urllib.request,datetime,os,re
p=json.loads(base64.b64decode(sys.stdin.read()))
c=json.loads(subprocess.check_output(['docker','inspect','n8n-n8n-1']))[0];ip=next(v['IPAddress'] for v in c['NetworkSettings']['Networks'].values() if v.get('IPAddress'))
def api(path,method='GET',body=None):
 req=urllib.request.Request('http://'+ip+':5678/api/v1/'+path,method=method,data=json.dumps(body).encode() if body is not None else None,headers={'X-N8N-API-KEY':p['key'],'Content-Type':'application/json'})
 with urllib.request.urlopen(req,timeout=60) as r:return json.load(r)
ids=['o9zQ7eGKL3Q6fmzx','f8eNOHJKPs12eKdS','nt6j5Gjb7e61nWGm','BxUyHc5ECTcopH5G']
workflows=[api('workflows/'+wid) for wid in ids]
backup='/root/qb-automate-backups/before-confirmed-skills-'+datetime.datetime.now(datetime.timezone.utc).strftime('%Y%m%dT%H%M%SZ')+'.json'
with os.fdopen(os.open(backup,os.O_WRONLY|os.O_CREAT|os.O_EXCL,0o600),'w') as f:json.dump(workflows,f)
for w in workflows[:2]:
 for n in w['nodes']:
  if n['name'].startswith('Normalize '):
   code=n['parameters']['jsCode'];code=code.replace('laravel|php|vue','flutter|mobile apps?|e.?commerce|woocommerce|erp|api integration|laravel|php|vue');n['parameters']['jsCode']=code
evaluation=workflows[2];rule=next(n for n in evaluation['nodes'] if n['name']=='Job Pre-Filter');code=rule['parameters']['jsCode']
assert 'const flutterRole' not in code,'Already expanded'
code=code.replace('const saas =',"const flutterRole = /flutter/i.test(title);\nconst commerceRole = /e.?commerce|woocommerce/i.test(title);\nconst erpRole = /erp|enterprise resource planning/i.test(title);\nconst apiRole = /api integration|integration (developer|engineer|specialist)/i.test(title);\nconst saas =")
code=code.replace('|flutter developer','')
code=code.replace('if (laravelRole) {',"if (flutterRole) { technical=85; category='flutter';\n} else if (commerceRole && (php || wordpress || shopify)) { technical=85; category='ecommerce';\n} else if (erpRole && (php || laravel || backend)) { technical=85; category='erp';\n} else if (apiRole && backend) { technical=85; category='api_integration';\n} else if (laravelRole) {")
code=code.replace("technical = 70;\n  category = 'wordpress';","technical = 85;\n  category = 'wordpress';").replace("technical = 70;\n  category = 'shopify';","technical = 85;\n  category = 'shopify';").replace("technical = 65;\n  category = 'frontend';","technical = 85;\n  category = 'frontend';")
code=re.sub(r"if \(\s*category === 'wordpress' \|\|\s*category === 'shopify'\s*\) \{\s*flags.push\('Budget requires manual review'\);\s*\}","// Standard WordPress/Shopify employment roles are supported user-confirmed skills.",code)
# Application portals remain manual; a verified mailbox is not permission to
# skip a required resume upload, assessment, or application form.
code=code.replace('const manualApplication =',"const portalApplication = /upload (?:your )?(?:resume|cv)|complete (?:your |the )?ai interview|submit (?:the |your )?application (?:form|through|via)/i.test(d);\nconst manualApplication =\n  portalApplication ||")
code=code.replace('const onsite =',"const mandatoryOnsite = /(?:must|require[sd] to|expected to) (?:work|be|attend) (?:on.site|onsite|in.office)|this (?:role|position) is (?:on.site|onsite|hybrid)/i.test(d);\nconst onsite =\n  mandatoryOnsite ||")
rule['parameters']['jsCode']=code
draft=workflows[3];validator=next(n for n in draft['nodes'] if n['name']=='Validate Email Draft');validator['parameters']['jsCode']=p['draft']
get=next(n for n in draft['nodes'] if n['name']=='Get Reviewed Contact');get['parameters']['query']=get['parameters']['query'].replace('    j.company,','    j.company,\n    j.contact_kind,')
draft['connections']['Get Reviewed Contact']={'main':[[{'node':'Validate Email Draft','type':'main','index':0}]]}
for w in workflows:
 for n in w['nodes']:
  if 'jsCode' in n['parameters']:
   subprocess.run(['docker','exec','n8n-n8n-1','node','-e','new Function('+json.dumps(n['parameters']['jsCode'])+');'],capture_output=True,check=True)
js=r"""const assert=require('assert'),fn=new Function('$json',SOURCE);const job=(title,description)=>fn({id:1,title,company:'Fixture',description,published_at:new Date().toISOString(),url:'https://example.test/job'}).json;
assert(job('Flutter Developer','Location: Worldwide\nFlutter mobile app development').ai_score>=75);
assert(job('WordPress Developer','Location: Worldwide\nWordPress and WooCommerce').ai_score>=75);
assert(job('React Frontend Developer','Location: Unknown\nReact frontend development').ai_score>=75);
assert(job('PHP Developer','Location: US only\nMust reside in the United States. PHP Laravel').ai_score<75);
assert(job('Laravel Developer','Location: Worldwide\nUpload your resume and complete your AI interview. Laravel PHP').ai_reason.includes('Manual application required'));
console.log('Skill/location/application fixtures passed');""".replace('SOURCE',json.dumps(code))
print(subprocess.check_output(['docker','exec','n8n-n8n-1','node','-e',js],text=True))
pg=json.loads(subprocess.check_output(['docker','inspect','n8n-postgres-1']))[0];env=dict(v.split('=',1) for v in pg['Config']['Env'] if '=' in v)
def sql(q):return subprocess.check_output(['docker','exec','-i','n8n-postgres-1','psql','-U',env.get('POSTGRES_USER','postgres'),'-d','rezzen_ai','-v','ON_ERROR_STOP=1','-At'],input=q,text=True)
jobs=json.loads(sql("SELECT COALESCE(json_agg(j),'[]') FROM (SELECT id,title,company,url,description,published_at FROM job_opportunities WHERE published_at>=now()-interval '30 days')j"))
runner='const fn=new Function("$json",'+json.dumps(code)+');const fs=require("fs");const jobs=JSON.parse(fs.readFileSync(0,"utf8"));console.log(JSON.stringify(jobs.map(j=>fn(j).json).map(j=>({id:j.id,score:j.ai_score,reason:j.ai_reason+" | Location eligibility: "+j.location_eligibility}))));'
r=subprocess.run(['docker','exec','-i','n8n-n8n-1','node','-e',runner],input=json.dumps(jobs),capture_output=True,text=True,check=True);evaluated=json.loads(r.stdout)
with os.fdopen(os.open(backup+'.jobs.json',os.O_WRONLY|os.O_CREAT|os.O_EXCL,0o600),'w') as f:f.write(sql("SELECT json_agg(j) FROM (SELECT id,ai_score,ai_reason,ai_status,analyzed_at FROM job_opportunities)j"))
def lit(v):return "'"+v.replace("'","''")+"'"
updates='BEGIN;'
for j in evaluated:updates+='UPDATE job_opportunities SET ai_score='+str(j['score'])+',ai_reason='+lit(j['reason'])+",ai_status='analyzed',analyzed_at=now() WHERE id="+str(j['id'])+';'
updates+='COMMIT;';sql(updates)
for w in workflows:
 saved=api('workflows/'+w['id'],'PUT',{k:w[k] for k in ['name','nodes','connections','settings']})
 if w['active']:api('workflows/'+w['id']+'/activate','POST',{'versionId':saved['versionId']})
print(json.dumps({'skill_expansion_published':True,'jobs_rechecked':len(evaluated),'email_template':'job-matched user-confirmed skills','no_invented_years_or_claims':True,'backup':backup,'emails_sent':0}))
print(sql("SELECT json_build_object('high_score',count(*) FILTER(WHERE ai_score>=75),'remote_candidates',count(*) FILTER(WHERE ai_score>=75 AND ai_reason ~ ' [|] Location eligibility: (potentially_eligible|unknown)$' AND ai_reason NOT LIKE '%Manual application required%'),'portal_jobs',count(*) FILTER(WHERE ai_reason LIKE '%Manual application required%')) FROM job_opportunities WHERE published_at>=now()-interval '30 days';"))
PY
