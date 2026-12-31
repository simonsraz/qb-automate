#!/bin/sh
python3 /dev/fd/3 3<<'PY'
import json,sys,base64,subprocess,urllib.request,datetime,os,copy,uuid
p=json.loads(base64.b64decode(sys.stdin.read()))
pg=json.loads(subprocess.check_output(['docker','inspect','n8n-postgres-1']))[0];env=dict(v.split('=',1) for v in pg['Config']['Env'] if '=' in v)
def sql(q,db='universal_lead_engine'):
 return subprocess.check_output(['docker','exec','n8n-postgres-1','psql','-U',env.get('POSTGRES_USER','postgres'),'-d',db,'-v','ON_ERROR_STOP=1','-At','-c',q],text=True)
c=json.loads(subprocess.check_output(['docker','inspect','n8n-n8n-1']))[0];ip=next(v['IPAddress'] for v in c['NetworkSettings']['Networks'].values() if v.get('IPAddress'))
def api(path,method='GET',body=None):
 req=urllib.request.Request('http://'+ip+':5678/api/v1/'+path,method=method,data=json.dumps(body).encode() if body is not None else None,headers={'X-N8N-API-KEY':p['key'],'Content-Type':'application/json'})
 with urllib.request.urlopen(req,timeout=60) as r:return json.load(r)
def publish(w):
 saved=api('workflows/'+w['id'],'PUT',{k:w[k] for k in ['name','nodes','connections','settings']})
 if w['active']:api('workflows/'+w['id']+'/activate','POST',{'versionId':saved['versionId']})
 check=api('workflows/'+w['id']);assert not check['active'] or check['activeVersionId']==check['versionId']
 return check
def node(w,name):return next(n for n in w['nodes'] if n['name']==name)
def edge(name):return {'main':[[{'node':name,'type':'main','index':0}]]}
def newnode(name,typ,params,position,credentials=None,version=2):
 n={'id':str(uuid.uuid4()),'name':name,'type':typ,'typeVersion':version,'position':position,'parameters':params}
 if credentials:n['credentials']=credentials
 return n
viewer=api('workflows/tIi7dicQQMSs4ezx');outreach=api('workflows/pYo1jwk45ZxPPrH9');agent=api('workflows/SRlMHPqOA0V9KQRV')
assert not any(n['name']=='Consent Update' for n in viewer['nodes']), 'Already deployed; inspect before rerunning'
function=sql("SELECT pg_get_functiondef('reserve_paced_outreach(bigint,text,text,integer)'::regprocedure);")
backup='/root/qb-automate-backups/before-consent-system-'+datetime.datetime.now(datetime.timezone.utc).strftime('%Y%m%dT%H%M%SZ')+'.json'
with os.fdopen(os.open(backup,os.O_WRONLY|os.O_CREAT|os.O_EXCL,0o600),'w') as f:json.dump({'viewer':viewer,'outreach':outreach,'agent':agent,'reservation_function':function},f)
sql('BEGIN;\n'+p['schema']+'\nCOMMIT;')
# Restore mandatory consent, including scope and phone suppression.
old="(p.business_id=1 OR (l.consent AND length(trim(coalesce(l.consent_evidence,'')))>0))"
assert old in function
function=function.replace(old,"public.lead_has_consent(p.id,'software_intro')")
sql(function)
for name in ['Save Verification','Save CRM Screening']:
 n=node(outreach,name);assert old in n['parameters']['query'];n['parameters']['query']=n['parameters']['query'].replace(old,"public.lead_has_consent(p.id,'software_intro')")
selection=r"""SELECT p.id AS prospect_id,l.id AS potential_lead_id,p.business_id,p.phone,b.storage_approved,p.whatsapp_exists,p.whatsapp_checked_at,p.whatsapp_check_error
FROM public.potential_leads l JOIN public.prospects p ON p.id=l.prospect_id JOIN public.business_profiles b ON b.id=p.business_id
WHERE $2::boolean AND p.business_id=$1::bigint AND public.lead_has_consent(p.id,'software_intro')
AND p.status='qualified' AND p.phone ~ '^\+8801[3-9][0-9]{8}$'
AND (($3::boolean AND p.source='manual_test' AND p.phone=$4::text) OR
(NOT $3::boolean AND b.storage_approved AND l.crm_lead_id IS NULL AND p.source<>'manual_test'
AND p.whatsapp_exists IS TRUE AND p.whatsapp_check_error IS NULL
AND (p.crm_checked_at IS NULL OR p.crm_checked_at<=now()-interval '30 days' OR (p.crm_exists IS FALSE AND p.previously_contacted IS FALSE))
AND NOT EXISTS(SELECT 1 FROM public.whatsapp_outreach_logs o WHERE o.business_id=p.business_id AND o.phone=p.phone)))
AND NOT EXISTS(SELECT 1 FROM public.lead_business_exclusions x WHERE x.business_id=p.business_id AND x.match_key=regexp_replace(lower(p.name),'[^[:alnum:]]','','g'))
ORDER BY l.id LIMIT CASE WHEN $3::boolean THEN 1 ELSE 50 END;"""
node(outreach,'Select Consented Lead')['parameters']['query']=selection
settings=node(outreach,'Settings');settings['parameters']['jsCode']=settings['parameters']['jsCode'].replace('live_enabled: true','live_enabled: false').replace('recipient_consent_required: false','recipient_consent_required: true').replace('// operator requested; consent records remain truthful','// explicit recipient permission required')
node(outreach,'Send WhatsApp')['disabled']=True
pgcred=node(viewer,'Read Business Leads')['credentials'];crmcred=node(agent,'Save Incoming')['credentials']
pre=newnode('Recheck Consent Before Send','n8n-nodes-base.postgres',{'operation':'executeQuery','query':"SELECT o.id,o.phone,o.message FROM whatsapp_outreach_logs o JOIN potential_leads l ON l.id=o.potential_lead_id WHERE o.id=$1::bigint AND o.status='sending' AND lead_has_consent(l.prospect_id,'software_intro');",'options':{'queryReplacement':"={{ [$json.id] }}"}},[1900,400],pgcred,2.6)
outreach['nodes'].append(pre);outreach['connections']['Reserve Message']=edge(pre['name']);outreach['connections'][pre['name']]=edge('Track Outgoing')
publish(outreach)
# Shared CRM opt-out mirror prevents delayed AI or discount replies.
crm_schema="""CREATE TABLE IF NOT EXISTS public.whatsapp_contact_optouts(phone_key text PRIMARY KEY,withdrawn_at timestamptz NOT NULL DEFAULT now());"""
sql(crm_schema,'qb_whatsapp_crm')
keyexpr="(CASE WHEN regexp_replace($4::text,'[^0-9]','','g') ~ '^01[3-9][0-9]{8}$' THEN '88'||regexp_replace($4::text,'[^0-9]','','g') ELSE regexp_replace($4::text,'[^0-9]','','g') END)"
for name in ['Final Gate','Discount Final Gate']:
 n=node(agent,name);q=n['parameters']['query'];q=q.replace('RETURNING',"AND NOT EXISTS(SELECT 1 FROM public.whatsapp_contact_optouts opt WHERE opt.phone_key="+keyexpr+")\nRETURNING",1);n['parameters']['query']=q
# Record inbound requests before contact lookup or the AI path. Unrecognized messages don't grant consent.
original=agent['connections']['Resolved Identity']
inbound=newnode('Apply Recipient Optout','n8n-nodes-base.postgres',{'operation':'executeQuery','query':'SELECT public.apply_inbound_optout(1,$1::jsonb) AS event;','options':{'queryReplacement':"={{ [JSON.stringify($json)] }}"}},[700,-240],pgcred,2.6)
mirror=newnode('Mirror Recipient Optout','n8n-nodes-base.postgres',{'operation':'executeQuery','query':"WITH saved AS (INSERT INTO public.whatsapp_contact_optouts(phone_key) SELECT regexp_replace($1::text,'[^0-9]','','g') WHERE $2::boolean ON CONFLICT(phone_key) DO NOTHING), paused AS (UPDATE leads SET ai_enabled=false,ai_resume_at=NULL,updated_at=now() WHERE $2::boolean AND regexp_replace(phone,'[^0-9]','','g')=regexp_replace($1::text,'[^0-9]','','g')) SELECT $3::jsonb AS event;",'options':{'queryReplacement':"={{ [$json.event.phone,$json.event.opted_out===true,JSON.stringify($json.event)] }}"}},[940,-240],crmcred,2.6)
gate=newnode('Honor Recipient Optout','n8n-nodes-base.code',{'jsCode':"const e=$json.event;return e.opted_out===true?[]:[{json:e}];"},[1180,-240])
agent['nodes'] += [inbound,mirror,gate]
agent['connections']['Resolved Identity']=edge(inbound['name']);agent['connections'][inbound['name']]=edge(mirror['name']);agent['connections'][mirror['name']]=edge(gate['name']);agent['connections'][gate['name']]=original
publish(agent)
# Add authenticated consent endpoint to existing viewer workflow.
base=p['base_url'].rstrip('/');hook=copy.deepcopy(node(viewer,'Lead List'))
hook.update({'id':str(uuid.uuid4()),'name':'Consent Update','webhookId':str(uuid.uuid4()),'position':[0,440]});hook['parameters'].update({'httpMethod':'POST','path':'quick-business-leads-consent'})
validate=newnode('Validate Consent Update','n8n-nodes-base.code',{'jsCode':p['validator'].replace('__BASE_URL__',base)},[240,440])
write=newnode('Save Recipient Consent','n8n-nodes-base.postgres',{'operation':'executeQuery','query':"SELECT CASE WHEN $1::boolean THEN public.set_lead_consent($2::bigint,$3::text,$4::timestamptz,$5::text,$6::text,$7::text) ELSE jsonb_build_object('ok',false,'error',$8::text) END AS result;",'options':{'queryReplacement':"={{ [$json.valid,$json.prospect_id,$json.action,$json.at,$json.source,$json.scope,$json.evidence,$json.error] }}"}},[480,440],pgcred,2.6)
mirrorwrite=newnode('Sync Consent Optout','n8n-nodes-base.postgres',{'operation':'executeQuery','query':"WITH saved AS (INSERT INTO whatsapp_contact_optouts(phone_key) SELECT $1::text WHERE $2::boolean AND $3::text='withdrawn' ON CONFLICT(phone_key) DO UPDATE SET withdrawn_at=now()), removed AS (DELETE FROM whatsapp_contact_optouts WHERE phone_key=$1::text AND $2::boolean AND $3::text='granted'), paused AS (UPDATE leads SET ai_enabled=false,ai_resume_at=NULL,updated_at=now() WHERE $2::boolean AND $3::text='withdrawn' AND regexp_replace(phone,'[^0-9]','','g')=$1::text) SELECT $4::jsonb AS result;",'options':{'queryReplacement':"={{ [$json.result.phone_key||'',$json.result.ok===true,$json.result.status||'',JSON.stringify($json.result)] }}"}},[720,440],crmcred,2.6)
respond=newnode('Return Consent Result','n8n-nodes-base.respondToWebhook',{'respondWith':'json','responseBody':"={{ {ok:$json.result.ok===true,prospect_id:$json.result.prospect_id,status:$json.result.status,error:$json.result.error} }}",'options':{'responseCode':"={{ $json.result.ok===true ? 200 : 400 }}",'responseHeaders':{'entries':[{'name':'Cache-Control','value':'no-store'},{'name':'X-Content-Type-Options','value':'nosniff'}]}}},[960,440],version=1.4)
viewer['nodes'] += [hook,validate,write,mirrorwrite,respond]
for a,b in [(hook,validate),(validate,write),(write,mirrorwrite),(mirrorwrite,respond)]:viewer['connections'][a['name']]=edge(b['name'])
n=node(viewer,'Read Business Leads');q=n['parameters']['query'];start=q.index(' EXISTS(SELECT 1 FROM potential_leads');end=q.index('\n FROM prospects p',start)
q=q[:start]+""" public.lead_has_consent(p.id,'software_intro') AS consent,
 CASE WHEN EXISTS(SELECT 1 FROM lead_contact_optouts o WHERE o.business_id=p.business_id AND o.phone_key=lead_phone_key(p.phone)) THEN 'withdrawn' ELSE coalesce((SELECT c.status FROM lead_consent_records c WHERE c.prospect_id=p.id),'not_recorded') END AS consent_status,
 (SELECT c.consent_at FROM lead_consent_records c WHERE c.prospect_id=p.id) AS consent_at,
 (SELECT c.source FROM lead_consent_records c WHERE c.prospect_id=p.id) AS consent_source,
 (SELECT c.scope FROM lead_consent_records c WHERE c.prospect_id=p.id) AS consent_scope,
 (SELECT c.evidence FROM lead_consent_records c WHERE c.prospect_id=p.id) AS consent_evidence"""+q[end:]
n['parameters']['query']=q
node(viewer,'Render Lead List')['parameters']['jsCode']=p['renderer'].replace('__VIEW_URL__',base+'/webhook/quick-business-leads').replace('__EXPORT_URL__',base+'/webhook/quick-business-leads-export').replace('__CONSENT_URL__',base+'/webhook/quick-business-leads-consent')
publish(viewer)
print(json.dumps({'published':True,'outreach_paused':True,'consent_required':True,'purpose':'software_intro','inbound_optouts_enabled':True,'viewer_controls_enabled':True,'backup':backup,'test_messages_sent':0}))
PY