import json,subprocess,urllib.request,datetime,os,uuid,copy
c=json.loads(subprocess.check_output(['docker','inspect','n8n-n8n-1']))[0];ip=next(v['IPAddress'] for v in c['NetworkSettings']['Networks'].values() if v.get('IPAddress'))
def api(path,method='GET',body=None):
 req=urllib.request.Request('http://'+ip+':5678/api/v1/'+path,method=method,data=json.dumps(body).encode() if body is not None else None,headers={'X-N8N-API-KEY':p['key'],'Content-Type':'application/json'})
 with urllib.request.urlopen(req,timeout=90) as r:return json.load(r)
pg=json.loads(subprocess.check_output(['docker','inspect','n8n-postgres-1']))[0];env=dict(v.split('=',1) for v in pg['Config']['Env'] if '=' in v)
def sql(q,db='rezzen_ai'):return subprocess.check_output(['docker','exec','-i','n8n-postgres-1','psql','-U',env.get('POSTGRES_USER','postgres'),'-d',db,'-At','-v','ON_ERROR_STOP=1'],input=q,text=True)
existing_id=sql("SELECT id FROM workflow_entity WHERE name='Personal Lead Engine - OpenAI Application Instructions'",env.get('POSTGRES_DB','n8n')).strip()
if existing_id:assert not api("workflows/"+existing_id)["active"],"Already active; inspect first"
draft=api('workflows/BxUyHc5ECTcopH5G');sender=api('workflows/DFwjA5pKyCvZxRSx');viewer=api('workflows/BdQAHptMDjB3az4V');verifier=api('workflows/SuzR5MAhsH9cyM8f')
backup='/root/qb-automate-backups/before-job-instructions-'+datetime.datetime.now(datetime.timezone.utc).strftime('%Y%m%dT%H%M%SZ')+'.json'
with os.fdopen(os.open(backup,os.O_WRONLY|os.O_CREAT|os.O_EXCL,0o600),'w') as f:json.dump([draft,sender,viewer,verifier],f)
profile={'version':'20261231-v2','name':'Razib Kumar Biswas','country':'Bangladesh','timezone':'Bangladesh time (UTC+06:00)','github':'https://github.com/simonsraz','tools':'n8n, REST APIs, webhooks, Gmail workflows and AI integrations','project_examples':'an n8n job-discovery and Gmail application workflow with contact verification, duplicate checks and reply tracking; API and AI workflow integrations','availability':'From January 2, 2027; availability window 00:00 to 23:00 Bangladesh time (UTC+06:00), except Fridays. This is an availability window, not daily working hours.','short_introduction':'Software developer based in Bangladesh, focused on n8n automation, API integration and AI-enabled workflows.','motivation':'Seeking remote opportunities building practical automation workflows and API/AI integrations.','salary_or_rate':None,'years_experience':None}
sql('BEGIN;'+p['schema']+"INSERT INTO personal_applicant_profile(singleton,profile) VALUES(true,'"+json.dumps(profile).replace("'","''")+"'::jsonb) ON CONFLICT(singleton) DO UPDATE SET profile=EXCLUDED.profile;COMMIT;")
pgcred=next(n['credentials'] for n in draft['nodes'] if n['name']=='Get Reviewed Contact')
def node(name,typ,params,cred=None,version=2):
 n={'id':str(uuid.uuid4()),'name':name,'type':'n8n-nodes-base.'+typ,'typeVersion':version,'position':[0,0],'parameters':params}
 if cred:n['credentials']=cred
 return n
def edge(name):return {'main':[[{'node':name,'type':'main','index':0}]]}
manual=node('Manual','manualTrigger',{},version=1);timer=node('Every Minute','scheduleTrigger',{'rule':{'interval':[{'field':'minutes','minutesInterval':1}]}},version=1.2)
claim=node('Claim Job Instructions','postgres',{'operation':'executeQuery','query':p['claim'],'options':{}},pgcred,2.6)
prepare=node('Prepare OpenAI Instructions','code',{'jsCode':p['prepare']})
http=node('Read Instructions With OpenAI','httpRequest',{'method':'POST','url':'https://api.openai.com/v1/responses','authentication':'predefinedCredentialType','nodeCredentialType':'openAiApi','sendBody':True,'specifyBody':'json','jsonBody':'={{ JSON.stringify($json.payload) }}','options':{'timeout':90000,'response':{'response':{'fullResponse':True,'neverError':True,'responseFormat':'json'}}}},{'openAiApi':{'id':'sn5YgEheGeATjYEU','name':'OpenAI account'}},4.2);http['onError']='continueRegularOutput'
parser_functions=p['parser'][:p['parser'].rindex('return $input.all().map')]
validate=node('Validate Instructions And Preserve Template','code',{'jsCode':parser_functions+'\n'+p['validate']})
save=node('Save Application Instructions','postgres',{'operation':'executeQuery','query':'SELECT personal_save_application_instructions(jsonb_build_array($1::jsonb)) AS result;','options':{'queryReplacement':'={{ [JSON.stringify($json)] }}'}},pgcred,2.6)
nodes=[manual,timer,claim,prepare,http,validate,save]
for n in nodes:
 if n['type']=='n8n-nodes-base.code':subprocess.run(['docker','exec','n8n-n8n-1','node','-e','new Function('+json.dumps(n['parameters']['jsCode'])+');'],capture_output=True,check=True)
settings={'executionOrder':'v1','saveDataSuccessExecution':'none','saveDataErrorExecution':'none','saveExecutionProgress':False}
body={'name':'Personal Lead Engine - OpenAI Application Instructions','nodes':nodes,'connections':{a['name']:edge(b['name']) for a,b in [(manual,claim),(timer,claim),(claim,prepare),(prepare,http),(http,validate),(validate,save)]},'settings':settings}
w=api('workflows/'+existing_id,'PUT',body) if existing_id else api('workflows','POST',body)
if existing_id:
 sql("UPDATE personal_job_application_ai_runs SET profile_version=profile_version||'-failed-save' WHERE job_id=32668 AND profile_version='20261231-v1' AND NOT EXISTS(SELECT 1 FROM job_opportunities WHERE id=32668 AND application_instructions IS NOT NULL)")
print(json.dumps({'instructions_workflow':w['id'],'created_inactive':True,'backup':backup}))
# Run one real Synvora extraction using only the existing encrypted credential.
r=subprocess.run(['docker','exec','-e','N8N_RUNNERS_ENABLED=false','-e','N8N_RUNNERS_BROKER_PORT=5689','n8n-n8n-1','n8n','execute','--id='+w['id'],'--rawOutput'],capture_output=True,text=True,timeout=180)
decoder=json.JSONDecoder();result=None
for i,ch in enumerate(r.stdout):
 if ch!='{':continue
 try:
  obj,_=decoder.raw_decode(r.stdout[i:]);root=obj if 'resultData' in obj else obj.get('data',{})
  if 'resultData' in root:result=root['resultData'];break
 except (ValueError,AttributeError):pass
assert result is not None,'Missing extraction execution result'
assert not result.get('error'),'Extraction workflow failed at '+str(result.get('lastNodeExecuted'))
parsed=json.loads(sql("SELECT jsonb_build_object('status',application_instructions->>'status','openai_checked',application_instructions->>'openai_checked','subject',application_instructions->>'subject','missing',application_instructions->'missing_fields') FROM job_opportunities WHERE id=32668"))
print(json.dumps({'synvora_live_extraction':parsed}))
assert parsed['status']=='ready' and parsed['openai_checked']=='true','Live extraction was not ready; inspect without activating'
# Only change active sender/draft gates after proving the live extraction.
original_enabled=sql("SELECT setting_value FROM lead_engine_settings WHERE setting_key='EMAIL_SENDING_ENABLED'").strip()
sql("UPDATE lead_engine_settings SET setting_value='false',updated_at=now() WHERE setting_key='EMAIL_SENDING_ENABLED'")
try:
 view=p['fast_schema'].split('CREATE OR REPLACE VIEW personal_fast_review_drafts')[0]
 view=view.replace("AND j.contact_status IN", "AND personal_application_instructions_ready(j)\nAND j.contact_status IN")
 view=view.replace("AND j.ai_reason NOT LIKE '%Manual application required%'","AND (j.ai_reason NOT LIKE '%Manual application required%' OR personal_explicit_email_route(j))")
 domainline=next(line for line in view.splitlines() if line.startswith('AND split_part(lower(trim(j.contact_email))'))
 view=view.replace(domainline,'AND ('+domainline[4:]+' OR personal_explicit_email_route(j))')
 auto=p['automatic_schema'].replace("AND length(trim(e.subject))>0", "AND e.subject=j.application_instructions->>'subject' AND e.email_body=j.application_instructions->>'email_body'\n  AND length(trim(e.subject))>0")
 auto=auto.replace("'User-authorized automatic screening: fresh valid mailbox, exact company domain, eligible recent job, supported-skill template, no portal-only route, no company/recipient duplicate');", "'User-authorized automatic screening: verified mailbox, company domain or explicit posting email, OpenAI-checked instructions and template, eligible recent job, no duplicate') ON CONFLICT(email_id) DO UPDATE SET approved_at=EXCLUDED.approved_at,verification_checked_at=EXCLUDED.verification_checked_at,reason=EXCLUDED.reason;")
 assert 'ON CONFLICT(email_id)' in auto
 sql('BEGIN;'+view+auto+'COMMIT;')
 get=next(n for n in draft['nodes'] if n['name']=='Get Reviewed Contact')
 get['parameters']['query']=get['parameters']['query'].replace('j.ai_score DESC,j.id','j.ai_score DESC,(j.title ~* \'technical lead|principal|staff|head of\') ASC,j.id')
 code=p['draft_code'].replace("const job=$('Get Reviewed Contact').first().json;","return $input.all().map(item=>{\nconst job=item.json;")+'\n});'
 next(n for n in draft['nodes'] if n['name']=='Validate Email Draft')['parameters']={'mode':'runOnceForAllItems','jsCode':code}
 send=next(n for n in sender['nodes'] if n['name']=='Claim Approved Email')
 send['parameters']['query']=send['parameters']['query'].replace("AND j.ai_reason NOT LIKE '%Manual application required%'","AND (j.ai_reason NOT LIKE '%Manual application required%' OR personal_explicit_email_route(j))")
 send['parameters']['query']=send['parameters']['query'].replace("AND e.status = 'approved'","AND e.status = 'approved'\n AND e.subject=j.application_instructions->>'subject' AND e.email_body=j.application_instructions->>'email_body'")
 read=next(n for n in viewer['nodes'] if n['name']=='Read Job Progress')
 read['parameters']['query']=read['parameters']['query'].replace('j.contact_kind,j.verification_status,','j.contact_kind,j.verification_status,j.application_instructions,')
 read['parameters']['query']=read['parameters']['query'].replace('e.status AS email_status,e.subject,e.email_body,',"e.status AS email_status,COALESCE(e.subject,j.application_instructions->>'subject') AS subject,COALESCE(e.email_body,j.application_instructions->>'email_body') AS email_body,")
 next(n for n in viewer['nodes'] if n['name']=='Render Job Progress')['parameters']['jsCode']=p['renderer']
 # Dedicated exact-posting email verification; never put gmail.com into the company cache.
 direct=copy.deepcopy(verifier)
 for n in direct['nodes']:
  n['id']=str(uuid.uuid4())
  if n['name']=='Claim Email Verification':n['parameters']['query']=p['published_claim']
  if n['name']=='Classify Mailbox Result':n['parameters']['jsCode']=n['parameters']['jsCode'].replace('d.webmail!==true && ','')
  if n['name'] in ['Cache Verification Result','Cache Local Rejection']:
   n['parameters']['query']=p['published_save']
   status='$json.local_status' if n['name']=='Cache Local Rejection' else '$json.status'
   n['parameters']['options']={'queryReplacement':'={{ [$json.email,'+status+',$json.check_token] }}'}
  if n['name']=='Reuse Verified Company Contacts':n['parameters']['query']='SELECT personal_queue_screened_applications() AS queued;'
 direct=api('workflows','POST',{'name':'Personal Lead Engine - Published Application Email Verification','nodes':direct['nodes'],'connections':direct['connections'],'settings':settings})
 api('workflows/'+direct['id']+'/activate','POST',{'versionId':direct['versionId']})
 # Preserve all budgets. Spend company-cache checks only where there is no fresh usable contact;
 # published application addresses get priority when due.
 vc=next(n for n in verifier['nodes'] if n['name']=='Claim Email Verification')
 vc['parameters']['query']=vc['parameters']['query'].replace('WHERE lock.ok AND e.next_check_at<=now()',"WHERE lock.ok AND e.next_check_at<=now()\n AND (e.status='provider_pending' OR NOT EXISTS(SELECT 1 FROM personal_company_emails v WHERE v.domain=e.domain AND v.status='valid' AND v.checked_at>now()-interval '30 days'))\n AND NOT EXISTS(SELECT 1 FROM personal_published_email_checks p WHERE p.next_check_at<=now() AND (p.check_started_at IS NULL OR p.check_started_at<now()-interval '10 minutes') AND p.status IN('pending','provider_pending'))")
 for current in [draft,sender,viewer,verifier]:
  saved=api('workflows/'+current['id'],'PUT',{k:current[k] for k in ['name','nodes','connections','settings']})
  if current['active']:api('workflows/'+current['id']+'/activate','POST',{'versionId':saved['versionId']})
 api('workflows/'+w['id']+'/activate','POST',{'versionId':w['versionId']})
 print(json.dumps({'openai_instructions_active':w['id'],'published_verifier_active':direct['id'],'maximum_openai_calls_per_day':50,'mailbox_budget_unchanged':True,'no_manual_send':True}))
finally:
 sql("UPDATE lead_engine_settings SET setting_value='"+original_enabled.replace("'","''")+"',updated_at=now() WHERE setting_key='EMAIL_SENDING_ENABLED'")
