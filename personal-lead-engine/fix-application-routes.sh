#!/bin/sh
python3 /dev/fd/3 3<<'PY'
import json,sys,base64,subprocess,urllib.request,uuid,datetime,os,re
p=json.loads(base64.b64decode(sys.stdin.read()))
c=json.loads(subprocess.check_output(['docker','inspect','n8n-n8n-1']))[0];ip=next(v['IPAddress'] for v in c['NetworkSettings']['Networks'].values() if v.get('IPAddress'))
def api(path,method='GET',body=None):
 req=urllib.request.Request('http://'+ip+':5678/api/v1/'+path,method=method,data=json.dumps(body).encode() if body is not None else None,headers={'X-N8N-API-KEY':p['key'],'Content-Type':'application/json'})
 with urllib.request.urlopen(req,timeout=90) as r:return json.load(r)
pg=json.loads(subprocess.check_output(['docker','inspect','n8n-postgres-1']))[0];env=dict(v.split('=',1) for v in pg['Config']['Env'] if '=' in v)
def sql(q):return subprocess.check_output(['docker','exec','-i','n8n-postgres-1','psql','-U',env.get('POSTGRES_USER','postgres'),'-d','rezzen_ai','-At','-v','ON_ERROR_STOP=1'],input=q,text=True)
ids=['V838vkGuKf1zi9zE','267tuU6TqoURYodO','BdQAHptMDjB3az4V'];work=[api('workflows/'+x) for x in ids]
backup='/root/qb-automate-backups/before-application-routes-'+datetime.datetime.now(datetime.timezone.utc).strftime('%Y%m%dT%H%M%SZ')+'.json'
with os.fdopen(os.open(backup,os.O_WRONLY|os.O_CREAT|os.O_EXCL,0o600),'w') as f:json.dump(work,f)
def n(w,name):return next(x for x in w['nodes'] if x['name']==name)
ts,contact,viewer=work
save=n(ts,'Save TheirStack Jobs');q=save['parameters']['query'];assert 'company_website' not in q,'Already patched'
q=q.replace('    published_at\n)','    published_at,\n    company_website\n)').replace("    NULLIF($5, '')::timestamptz","    NULLIF($5, '')::timestamptz,\n    NULLIF($7, '')")
save['parameters']['query']=q
save['parameters']['options']['queryReplacement']="={{ [$json.title||'',$json.company||'',$json.link||'',$json.description||'',$json.published_at||'',$json.source||'',$json.company_website||''] }}"
norm=n(ts,'Normalize Jobs');code=norm['parameters']['jsCode']
code=code.replace("title:j.job_title,company:j.company,link,", "title:j.job_title,company:j.company,company_website:domain(j.company_domain),link,")
domain_js=r"""const domain=v=>{const h=String(v||'').trim().toLowerCase().replace(/^https?:\/\//,'').replace(/\/$/,'').replace(/^www\./,'');return /^(?=.{4,253}$)(?:[a-z0-9](?:[a-z0-9-]{0,61}[a-z0-9])?\.)+[a-z]{2,}$/.test(h)&&!/(^|\.)(linkedin\.com|theirstack\.com|greenhouse\.io|lever\.co|ashbyhq\.com|workday\.com|myworkdayjobs\.com|indeed\.com)$/.test(h)?'https://'+h:'';};"""
norm['parameters']['jsCode']=domain_js+code
# Recover only provider-labelled company domains; never infer a domain from a name.
jobs=json.loads(sql("SELECT COALESCE(json_agg(j),'[]') FROM(SELECT id,description FROM job_opportunities WHERE source_id IN(SELECT id FROM job_sources WHERE name='TheirStack') AND NULLIF(trim(company_website),'') IS NULL)j"))
updates=[]
for j in jobs:
 m=re.search(r'^Company website:\s*([^\s<]+)',j['description'] or '',re.M)
 if m:
  h=m.group(1).lower().removeprefix('https://').removeprefix('http://').removeprefix('www.').rstrip('/')
  if re.fullmatch(r'(?:[a-z0-9](?:[a-z0-9-]{0,61}[a-z0-9])?\.)+[a-z]{2,}',h) and not re.search(r'(^|\.)(linkedin\.com|theirstack\.com|greenhouse\.io|lever\.co|ashbyhq\.com|workday\.com|myworkdayjobs\.com|indeed\.com)$',h):updates.append((j['id'],'https://'+h))
for jid,url in updates:sql("UPDATE job_opportunities SET company_website='"+url+"' WHERE id="+str(jid)+" AND NULLIF(trim(company_website),'') IS NULL;")
# Preserve known domain if fallback web search finds nothing, and protect a
# contact saved by another worker while a discovery lease was in flight.
save=n(contact,'Save Contact Results');save['parameters']['query']=save['parameters']['query'].replace("company_website = NULLIF($1, ''),","company_website = COALESCE(NULLIF($1, ''),company_website),").replace('WHERE id = $7',"WHERE NULLIF(trim(contact_email),'') IS NULL AND id = $7")
# After checking published contact text/original page, a known company domain
# can go straight to Hunter rather than another speculative website search.
gate={'id':str(uuid.uuid4()),'name':'Known Company Domain?','type':'n8n-nodes-base.if','typeVersion':2.2,'position':[0,0],'parameters':{'conditions':{'options':{'caseSensitive':True,'leftValue':'','typeValidation':'strict','version':2},'conditions':[{'id':str(uuid.uuid4()),'leftValue':"={{ /^https:\/\/[a-zA-Z0-9.-]+\/?$/.test($('Get Qualified Jobs').item.json.company_website||'') }}",'rightValue':'','operator':{'type':'boolean','operation':'true','singleValue':True}}],'combinator':'and'},'options':{}}}
stage={'id':str(uuid.uuid4()),'name':'Stage Known Domain For Enrichment','type':'n8n-nodes-base.code','typeVersion':2,'position':[0,0],'parameters':{'mode':'runOnceForEachItem','jsCode':"const j=$('Get Qualified Jobs').item.json;return {json:{...j,job_id:j.id,contact_email:'',contact_source_url:'',contact_status:'not_found',contact_score:0,contact_last_error:''}};"}}
assert not any(x['name']==gate['name'] for x in contact['nodes']),'Already patched'
for conn in contact['connections'].values():
 for branches in conn.values():
  for links in branches:
   for link in links:
    if link['node']=='Prepare Company Search':link['node']=gate['name']
def target(name):return {'node':name,'type':'main','index':0}
contact['nodes'] += [gate,stage]
contact['connections'][gate['name']]={'main':[[target(stage['name'])],[target('Prepare Company Search')]]}
contact['connections'][stage['name']]={'main':[[target('Stage Contact Review')]]}
# Expose a read-only application queue. Unknown hiring geography remains a
# visible confirmation task; explicit restrictions and stale jobs are excluded.
view="""CREATE OR REPLACE VIEW personal_remote_application_queue AS
SELECT j.id,j.company,j.title,j.url,j.description,j.ai_score,j.published_at,
 substring(j.ai_reason from 'Location eligibility: ([a-z_]+)$') AS location_status,
 CASE WHEN e.status='sent' THEN 'already_sent'
 WHEN j.ai_reason LIKE '%Manual application required%' OR j.url ~* '(linkedin[.]com/jobs|boards[.]greenhouse[.]io|job-boards[.]greenhouse[.]io|jobs[.]lever[.]co|jobs[.]ashbyhq[.]com|myworkdayjobs[.]com)' THEN 'apply_manually'
 WHEN e.status='approved' THEN 'email_queued'
 WHEN e.status='draft' THEN 'review_email_draft'
 WHEN NULLIF(trim(j.contact_email),'') IS NOT NULL THEN 'review_contact'
 ELSE 'contact_needed' END AS application_route,
 CASE WHEN e.status='sent' THEN 'Application recorded; watch for an employer reply.'
 WHEN j.ai_reason LIKE '%Manual application required%' OR j.url ~* '(linkedin[.]com/jobs|boards[.]greenhouse[.]io|job-boards[.]greenhouse[.]io|jobs[.]lever[.]co|jobs[.]ashbyhq[.]com|myworkdayjobs[.]com)' THEN 'Check the posting, complete the employer application form and upload your CV.'
 WHEN e.status='approved' THEN 'Approved email is waiting for the scheduled sender.'
 WHEN e.status='draft' THEN 'Review the recipient, role-specific text and CV before approval.'
 WHEN NULLIF(trim(j.contact_email),'') IS NOT NULL THEN 'Contact needs verification or review; check the employer application instructions.'
 WHEN NULLIF(trim(j.company_website),'') IS NOT NULL THEN 'Company domain saved; recruitment contact discovery is available. You can also apply using the posting.'
 ELSE 'Check the original posting for its application form or advertised recruitment email; company domain is still missing.' END AS next_action
FROM job_opportunities j JOIN job_sources s ON s.id=j.source_id
LEFT JOIN LATERAL(SELECT status FROM outreach_emails WHERE job_id=j.id ORDER BY id DESC LIMIT 1)e ON true
WHERE j.ai_status='analyzed' AND j.ai_score>=75 AND j.published_at>=now()-interval '30 days'
 AND j.ai_reason ~ ' [|] Location eligibility: (potentially_eligible|unknown)$'
 AND j.ai_reason NOT LIKE '%Budget requires manual review%'
 AND (j.title||' '||j.description ~* '\\mremote\\M|work from anywhere|work from home' OR s.url ~* '(weworkremotely[.]com|remotive[.]com|remoteok[.]com|himalayas[.]app)');
GRANT SELECT ON personal_remote_application_queue TO rezzen_ai_user;"""
sql(view)
read=n(viewer,'Read Job Progress');query=read['parameters']['query'];assert 'application_queue AS' not in query
anchor=" to_char(now() AT TIME ZONE 'Asia/Dhaka'"
assert anchor in query
query=query.replace(anchor," (SELECT count(*) FROM personal_remote_application_queue WHERE application_route<>'already_sent') AS application_queue_count,\n COALESCE((SELECT jsonb_agg(to_jsonb(q) ORDER BY q.ai_score DESC,q.published_at DESC) FROM(SELECT * FROM personal_remote_application_queue WHERE application_route<>'already_sent' ORDER BY ai_score DESC,published_at DESC LIMIT 200)q),'[]'::jsonb) AS application_queue,\n"+anchor)
sql('BEGIN READ ONLY;'+query+'ROLLBACK;')
read['parameters']['query']=query;n(viewer,'Render Job Progress')['parameters']['jsCode']=p['renderer']
test=r"""const assert=require('assert'),fn=new Function('$json',SOURCE);const html=fn({application_queue:[{title:'Laravel Developer',company:'<script>bad</script>',url:'javascript:bad',description:'PHP Laravel',application_route:'apply_manually',next_action:'Upload CV',location_status:'unknown'}]})[0].json.body;assert(html.includes('Remote application queue'));assert(html.includes('My experience includes Laravel, PHP.'));assert(html.includes('&lt;script&gt;bad'));assert(!html.includes('href="javascript:'));for(const m of html.matchAll(/<script>([\s\S]*?)<[/]script>/g))new Function(m[1]);console.log('Application queue/template/escaping checks passed');""".replace('SOURCE',json.dumps(p['renderer']))
print(subprocess.check_output(['docker','exec','n8n-n8n-1','node','-e',test],text=True).strip())
for w in work:
 for x in w['nodes']:
  if 'jsCode' in x.get('parameters',{}):subprocess.run(['docker','exec','n8n-n8n-1','node','-e','new Function('+json.dumps(x['parameters']['jsCode'])+');'],capture_output=True,check=True)
 saved=api('workflows/'+w['id'],'PUT',{k:w[k] for k in ['name','nodes','connections','settings']})
 if w['active']:api('workflows/'+w['id']+'/activate','POST',{'versionId':saved['versionId']})
print(json.dumps({'published':True,'domains_recovered':len(updates),'backup':backup,'emails_sent_by_update':0}))
print(sql("SELECT json_build_object('route',application_route,'jobs',count(*)) FROM personal_remote_application_queue GROUP BY application_route;"))
PY
