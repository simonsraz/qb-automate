#!/bin/sh
python3 /dev/fd/3 3<<'PY'
import json,sys,subprocess,urllib.request,datetime,os
p=json.load(sys.stdin)
pg=json.loads(subprocess.check_output(['docker','inspect','n8n-postgres-1']))[0];env=dict(v.split('=',1) for v in pg['Config']['Env'] if '=' in v)
def sql(q,db='universal_lead_engine'):
 return subprocess.check_output(['docker','exec','n8n-postgres-1','psql','-U',env.get('POSTGRES_USER','postgres'),'-d',db,'-v','ON_ERROR_STOP=1','-At','-c',q],text=True)
c=json.loads(subprocess.check_output(['docker','inspect','n8n-n8n-1']))[0];ip=next(v['IPAddress'] for v in c['NetworkSettings']['Networks'].values() if v.get('IPAddress'))
def api(path,method='GET',body=None):
 r=urllib.request.Request('http://'+ip+':5678/api/v1/'+path,method=method,data=json.dumps(body).encode() if body is not None else None,headers={'X-N8N-API-KEY':p['key'],'Content-Type':'application/json'})
 with urllib.request.urlopen(r,timeout=60) as response:return json.load(response)
id='pYo1jwk45ZxPPrH9';w=api('workflows/'+id)
path='/root/qb-automate-backups/before-outreach-pacing-'+datetime.datetime.now(datetime.timezone.utc).strftime('%Y%m%dT%H%M%SZ')+'.json'
with os.fdopen(os.open(path,os.O_WRONLY|os.O_CREAT|os.O_EXCL,0o600),'w') as f:json.dump(w,f)
sql("""
CREATE OR REPLACE FUNCTION public.reserve_paced_outreach(lead_id bigint, target_phone text, body text, requested_limit integer)
RETURNS TABLE(id bigint,phone text,message text)
LANGUAGE plpgsql AS $fn$
DECLARE business bigint; cap integer; last_reserved timestamptz; daily_count bigint;
BEGIN
 SELECT p.business_id INTO business FROM potential_leads l JOIN prospects p ON p.id=l.prospect_id WHERE l.id=lead_id AND p.phone=target_phone;
 IF business IS NULL THEN RETURN; END IF;
 -- Serialize concurrent reservations for this business before reading counters.
 PERFORM 1 FROM business_profiles b WHERE b.id=business FOR UPDATE;
 cap:=LEAST(20,GREATEST(0,COALESCE(requested_limit,0)));
 SELECT count(*),max(o.created_at) INTO daily_count,last_reserved FROM whatsapp_outreach_logs o
 WHERE o.business_id=business AND (o.created_at AT TIME ZONE 'Asia/Dhaka')::date=(now() AT TIME ZONE 'Asia/Dhaka')::date;
 IF daily_count>=cap THEN RETURN; END IF;
 SELECT max(o.created_at) INTO last_reserved FROM whatsapp_outreach_logs o WHERE o.business_id=business;
 IF last_reserved>clock_timestamp()-interval '5 minutes' THEN RETURN; END IF;
 RETURN QUERY
 INSERT INTO whatsapp_outreach_logs AS saved(business_id,potential_lead_id,phone,message,status)
 SELECT p.business_id,l.id,p.phone,body,'sending'
 FROM potential_leads l JOIN prospects p ON p.id=l.prospect_id JOIN business_profiles b ON b.id=p.business_id
 WHERE l.id=lead_id AND p.phone=target_phone AND l.consent
 AND length(trim(coalesce(l.consent_evidence,'')))>0 AND l.crm_lead_id IS NULL
 AND p.status='qualified' AND b.storage_approved AND p.whatsapp_exists IS TRUE
 AND p.crm_exists IS FALSE AND p.previously_contacted IS FALSE
 AND NOT EXISTS(SELECT 1 FROM lead_business_exclusions x WHERE x.business_id=p.business_id AND x.match_key=regexp_replace(lower(p.name),'[^[:alnum:]]','','g'))
 AND extract(hour FROM now() AT TIME ZONE 'Asia/Dhaka')>=10
 AND extract(hour FROM now() AT TIME ZONE 'Asia/Dhaka')<23
 ON CONFLICT(business_id,phone) DO NOTHING RETURNING saved.id,saved.phone,saved.message;
END;
$fn$;
""")
for n in w['nodes']:
 if n['name']=='Reserve Message':
  n['parameters']['query']='SELECT * FROM public.reserve_paced_outreach($1::bigint,$2::text,$3::text,$4::integer);'
 if n['name']=='Settings':
  code=n['parameters']['jsCode']
  if 'minimum_gap_minutes' not in code:code=code.replace('daily_limit: 20,','daily_limit: 20,\n    minimum_gap_minutes: 5,')
  n['parameters']['jsCode']=code
saved=api('workflows/'+id,'PUT',{k:w[k] for k in ['name','nodes','connections','settings']})
if w['active']:api('workflows/'+id+'/activate','POST',{'versionId':saved['versionId']})
check=api('workflows/'+id)
assert next(n for n in check['nodes'] if n['name']=='Send WhatsApp').get('disabled') is True
assert 'live_enabled: false' in next(n for n in check['nodes'] if n['name']=='Settings')['parameters']['jsCode']
assert check.get('activeVersionId')==check['versionId']
print(sql("BEGIN; SELECT count(*) AS invalid_lead_reservations FROM reserve_paced_outreach(-1,'','test',20); ROLLBACK;"))
print(json.dumps({'published':True,'daily_cap':20,'minimum_gap_minutes':5,'concurrent_reservations_serialized':True,'sending_enabled':False,'backup':path}))
print('Knowledge verification:')
print(sql("SELECT json_build_object('id',id,'answer',answer) FROM knowledge_base WHERE id IN(32,33,34,35,36);",'qb_whatsapp_crm'))
PY
