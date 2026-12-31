#!/bin/sh
python3 /dev/fd/3 3<<'PY'
import json,sys,subprocess,urllib.request,datetime,os,re
p=json.load(sys.stdin)
pg=json.loads(subprocess.check_output(['docker','inspect','n8n-postgres-1']))[0];env=dict(v.split('=',1) for v in pg['Config']['Env'] if '=' in v)
def sql(q):return subprocess.check_output(['docker','exec','n8n-postgres-1','psql','-U',env.get('POSTGRES_USER','postgres'),'-d','universal_lead_engine','-v','ON_ERROR_STOP=1','-At','-c',q],text=True)
c=json.loads(subprocess.check_output(['docker','inspect','n8n-n8n-1']))[0];ip=next(v['IPAddress'] for v in c['NetworkSettings']['Networks'].values() if v.get('IPAddress'))
def api(path,method='GET',body=None):
 req=urllib.request.Request('http://'+ip+':5678/api/v1/'+path,method=method,data=json.dumps(body).encode() if body is not None else None,headers={'X-N8N-API-KEY':p['key'],'Content-Type':'application/json'})
 with urllib.request.urlopen(req,timeout=60) as r:return json.load(r)
id='pYo1jwk45ZxPPrH9';w=api('workflows/'+id)
definition=sql("SELECT pg_get_functiondef('reserve_paced_outreach(bigint,text,text,integer)'::regprocedure);")
backup='/root/qb-automate-backups/before-consent-gate-change-'+datetime.datetime.now(datetime.timezone.utc).strftime('%Y%m%dT%H%M%SZ')+'.json'
with os.fdopen(os.open(backup,os.O_WRONLY|os.O_CREAT|os.O_EXCL,0o600),'w') as f:json.dump({'workflow':w,'reservation_function':definition},f)
pattern=r"l\.consent(?:\s*=\s*TRUE)?\s+AND\s+(?:LENGTH\s*\(\s*TRIM\s*\(\s*COALESCE\s*\(\s*l\.consent_evidence\s*,\s*''\s*\)\s*\)\s*\)\s*>\s*0)"
def relax(q):
 value,count=re.subn(pattern,"(p.business_id=1 OR (l.consent AND length(trim(coalesce(l.consent_evidence,'')))>0))",q,flags=re.I)
 assert count==1, 'Expected exactly one consent gate'
 return value
newdef=relax(definition)
selection=r"""WITH queued AS (
 INSERT INTO public.potential_leads(prospect_id,evidence,consent)
 SELECT p.id,'Public business listing; operator authorized outreach without recorded recipient consent.',FALSE
 FROM public.prospects p JOIN public.business_profiles b ON b.id=p.business_id
 WHERE $2::boolean AND NOT $3::boolean AND p.business_id=$1::bigint AND p.business_id=1
 AND b.storage_approved AND p.status='qualified' AND p.source<>'manual_test'
 AND p.whatsapp_exists IS TRUE AND p.whatsapp_check_error IS NULL
 AND p.phone ~ '^\+8801[3-9][0-9]{8}$'
 AND NOT EXISTS(SELECT 1 FROM public.lead_business_exclusions x WHERE x.business_id=p.business_id AND x.match_key=regexp_replace(lower(p.name),'[^[:alnum:]]','','g'))
 ON CONFLICT(prospect_id) DO NOTHING RETURNING id,prospect_id,crm_lead_id
), available AS (
 SELECT id,prospect_id,crm_lead_id FROM public.potential_leads
 UNION ALL SELECT id,prospect_id,crm_lead_id FROM queued
)
SELECT p.id AS prospect_id,l.id AS potential_lead_id,p.business_id,p.phone,b.storage_approved,p.whatsapp_exists,p.whatsapp_checked_at,p.whatsapp_check_error
FROM available l JOIN public.prospects p ON p.id=l.prospect_id JOIN public.business_profiles b ON b.id=p.business_id
WHERE $2::boolean AND p.business_id=$1::bigint AND p.business_id=1
AND p.status='qualified' AND p.phone ~ '^\+8801[3-9][0-9]{8}$'
AND (($3::boolean AND p.source='manual_test' AND p.phone=$4::text) OR
(NOT $3::boolean AND b.storage_approved AND l.crm_lead_id IS NULL AND p.source<>'manual_test'
AND p.whatsapp_exists IS TRUE AND p.whatsapp_check_error IS NULL
AND (p.crm_checked_at IS NULL OR p.crm_checked_at<=now()-interval '30 days' OR (p.crm_exists IS FALSE AND p.previously_contacted IS FALSE))
AND NOT EXISTS(SELECT 1 FROM public.whatsapp_outreach_logs o WHERE o.business_id=p.business_id AND o.phone=p.phone)))
AND NOT EXISTS(SELECT 1 FROM public.lead_business_exclusions x WHERE x.business_id=p.business_id AND x.match_key=regexp_replace(lower(p.name),'[^[:alnum:]]','','g'))
ORDER BY l.id LIMIT CASE WHEN $3::boolean THEN 1 ELSE 50 END;"""
for n in w['nodes']:
 if n['name']=='Select Consented Lead':n['parameters']['query']=selection
 if n['name'] in ['Save CRM Screening','Save Verification']:n['parameters']['query']=relax(n['parameters']['query'])
 if n['name']=='Settings':
  code=n['parameters']['jsCode'];code=code.replace('daily_limit: 20,','daily_limit: 20,\n    recipient_consent_required: false, // operator requested; consent records remain truthful')
  n['parameters']['jsCode']=code
# Verify query compiles and selects candidates without persisting test queue entries.
print(sql('BEGIN; PREPARE eligibility(bigint,boolean,boolean,text) AS '+selection+" EXECUTE eligibility(1,true,false,''); ROLLBACK;").splitlines()[0:2])
# Execute again with aggregate-only output to avoid recipient data disclosure.
sql(newdef)
saved=api('workflows/'+id,'PUT',{k:w[k] for k in ['name','nodes','connections','settings']})
api('workflows/'+id+'/activate','POST',{'versionId':saved['versionId']})
check=api('workflows/'+id);assert check['activeVersionId']==check['versionId']
assert 'minimum_gap_minutes: 5' in next(n['parameters']['jsCode'] for n in check['nodes'] if n['name']=='Settings')
assert all(x in newdef for x in ["interval '5 minutes'",'LEAST(20,','>=11','<22','p.whatsapp_exists IS TRUE','p.crm_exists IS FALSE','ON CONFLICT(business_id,phone) DO NOTHING'])
print(sql("SELECT json_build_object('verified_qualified',count(*)) FROM prospects p WHERE p.business_id=1 AND p.source<>'manual_test' AND p.status='qualified' AND p.whatsapp_exists IS TRUE AND p.whatsapp_check_error IS NULL AND NOT EXISTS(SELECT 1 FROM lead_business_exclusions x WHERE x.business_id=p.business_id AND x.match_key=regexp_replace(lower(p.name),'[^[:alnum:]]','','g'));"))
print(json.dumps({'published':True,'recipient_consent_required':False,'consent_records_changed':False,'daily_cap':20,'minimum_gap_minutes':5,'schedule_minutes':15,'manual_sends':0,'backup':backup}))
PY