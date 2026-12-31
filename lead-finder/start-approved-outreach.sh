#!/bin/sh
python3 /dev/fd/3 3<<'PY'
import json,sys,base64,subprocess,urllib.request,datetime,os,re
p=json.loads(base64.b64decode(sys.stdin.read()))
pg=json.loads(subprocess.check_output(['docker','inspect','n8n-postgres-1']))[0];env=dict(v.split('=',1) for v in pg['Config']['Env'] if '=' in v)
def sql(q,db='universal_lead_engine'):
 return subprocess.check_output(['docker','exec','n8n-postgres-1','psql','-U',env.get('POSTGRES_USER','postgres'),'-d',db,'-v','ON_ERROR_STOP=1','-At','-c',q],text=True)
c=json.loads(subprocess.check_output(['docker','inspect','n8n-n8n-1']))[0];ip=next(v['IPAddress'] for v in c['NetworkSettings']['Networks'].values() if v.get('IPAddress'))
def api(path,method='GET',body=None):
 req=urllib.request.Request('http://'+ip+':5678/api/v1/'+path,method=method,data=json.dumps(body).encode() if body is not None else None,headers={'X-N8N-API-KEY':p['key'],'Content-Type':'application/json'})
 with urllib.request.urlopen(req,timeout=60) as r:return json.load(r)
wid='pYo1jwk45ZxPPrH9';w=api('workflows/'+wid)
assert not w['active'],'Already active; inspect instead of starting twice'
def node(name):return next(n for n in w['nodes'] if n['name']==name)
assert node('Send WhatsApp').get('disabled') is True
definition=sql("SELECT pg_get_functiondef('reserve_paced_outreach(bigint,text,text,integer)'::regprocedure);")
assert 'outreach_next_allowed_at' not in definition,'Already configured'
backup='/root/qb-automate-backups/before-approved-outreach-'+datetime.datetime.now(datetime.timezone.utc).strftime('%Y%m%dT%H%M%SZ')+'.json'
with os.fdopen(os.open(backup,os.O_WRONLY|os.O_CREAT|os.O_EXCL,0o600),'w') as f:json.dump({'workflow':w,'reservation_function':definition},f)
message='হ্যালো, Quick Business Software থেকে রায়হান বলছি।\n\nপ্রতিদিনের বিক্রি, স্টক আর লাভ-লোকসানের হিসাব যদি মুহূর্তেই দেখতে পারতেন, কেমন হতো?\n\nবর্তমানে আপনার ব্যবসার হিসাব হাতে-কলমে রাখেন, নাকি কোনো সফটওয়্যার ব্যবহার করেন?'
# Keep recipient consent truthful. The operator's explicit campaign authorization
# is scoped to business 1, and never overrides a recorded recipient opt-out.
schema="""ALTER TABLE public.business_profiles ADD COLUMN IF NOT EXISTS outreach_next_allowed_at timestamptz;
CREATE OR REPLACE FUNCTION public.operator_outreach_allowed(prospect bigint,purpose text)
RETURNS boolean LANGUAGE sql STABLE AS $$
 SELECT EXISTS(SELECT 1 FROM public.prospects p WHERE p.id=prospect
 AND (public.lead_has_consent(p.id,purpose) OR (p.business_id=1 AND purpose='software_intro' AND p.source<>'manual_test'))
 AND NOT EXISTS(SELECT 1 FROM public.lead_contact_optouts o WHERE o.business_id=p.business_id AND o.phone_key=public.lead_phone_key(p.phone)));
$$;
"""
newdef=definition.replace("public.lead_has_consent(p.id,'software_intro')","public.operator_outreach_allowed(p.id,'software_intro')")
assert newdef!=definition
# Avoid collision between the table's phone column and the RETURNS TABLE phone
# variable; the existing unique business/phone constraint still prevents repeats.
assert 'ON CONFLICT(business_id,phone) DO NOTHING' in newdef
newdef=newdef.replace('ON CONFLICT(business_id,phone) DO NOTHING','ON CONFLICT DO NOTHING')
newdef=newdef.replace('daily_count bigint;','daily_count bigint; reserved_count bigint;')
anchor='cap:=LEAST(20,GREATEST(0,COALESCE(requested_limit,0)));'
assert anchor in newdef
newdef=newdef.replace(anchor,"IF EXISTS(SELECT 1 FROM business_profiles b WHERE b.id=business AND b.outreach_next_allowed_at>clock_timestamp()) THEN RETURN; END IF;\n "+anchor)
tail='saved.id,saved.phone,saved.message;'
assert tail in newdef
newdef=newdef.replace(tail,tail+"\n GET DIAGNOSTICS reserved_count = ROW_COUNT;\n IF reserved_count>0 THEN\n UPDATE business_profiles b SET outreach_next_allowed_at=clock_timestamp()+make_interval(secs => 300+floor(random()*3241)::integer) WHERE b.id=business;\n END IF;")
newdef=newdef.rstrip().rstrip(';')+';\n'
# Poll every minute; persisted 5-59 minute due times produce approximately
# 5-60 minute actual gaps with scheduler rounding, never a burst after restart.
selection=p['selection'].replace('LIMIT CASE WHEN $3::boolean THEN 1 ELSE 50 END','LIMIT 1')
selection=selection.replace('WHERE $2::boolean AND NOT $3::boolean AND p.business_id=',"WHERE $2::boolean AND NOT $3::boolean AND public.operator_outreach_allowed(p.id,'software_intro') AND (b.outreach_next_allowed_at IS NULL OR b.outreach_next_allowed_at<=clock_timestamp()) AND p.business_id=",1)
selection=selection.replace('WHERE $2::boolean AND p.business_id=',"WHERE $2::boolean AND public.operator_outreach_allowed(p.id,'software_intro') AND (b.outreach_next_allowed_at IS NULL OR b.outreach_next_allowed_at<=clock_timestamp()) AND (SELECT count(*) FROM whatsapp_outreach_logs o WHERE o.business_id=p.business_id AND (o.created_at AT TIME ZONE 'Asia/Dhaka')::date=(now() AT TIME ZONE 'Asia/Dhaka')::date)<20 AND p.business_id=",1)
node('Select Consented Lead')['parameters']['query']=selection
for name in ['Save CRM Screening','Save Verification','Recheck Consent Before Send']:
 n=node(name);q=n['parameters']['query'];assert 'lead_has_consent(' in q
 n['parameters']['query']=q.replace('lead_has_consent(','operator_outreach_allowed(')
code=node('Settings')['parameters']['jsCode']
code,count=re.subn(r'\blive_enabled:\s*false','live_enabled: true',code);assert count==1
code,count=re.subn(r'\brecipient_consent_required:\s*true[^\n]*','recipient_consent_required: false, // operator explicitly authorized; opt-outs remain mandatory',code);assert count==1
code=code.replace('minimum_gap_minutes: 5,','minimum_gap_minutes: 5,\n    maximum_gap_minutes: 60,')
code,count=re.subn(r'    message:\s*"(?:[^"\\]|\\.)*"',lambda _: '    message: '+json.dumps(message,ensure_ascii=False),code);assert count==1
node('Settings')['parameters']['jsCode']=code
schedule=node('Every 15 Minutes');schedule['parameters']['rule']['interval']=[{'field':'minutes','minutesInterval':1}]
for name in ['Live Only','Reserve Message','Recheck Consent Before Send','Track Outgoing','Send WhatsApp','Interpret Result','Save CRM Result','Save Outreach Result']:node(name)['disabled']=False
assert w['connections']['Reserve Message']['main'][0][0]['node']=='Recheck Consent Before Send'
assert w['connections']['Recheck Consent Before Send']['main'][0][0]['node']=='Track Outgoing'
track=node('Track Outgoing')
assert 'VALUES($1,$2,$3,' in track['parameters']['query']
track['parameters']['query']="""INSERT INTO outgoing_message_tracking(session_id,phone,message,sender_type,status)
SELECT $1,$2,$3,'ai','pending' WHERE NOT EXISTS(SELECT 1 FROM public.whatsapp_contact_optouts WHERE phone_key=regexp_replace($2::text,'[^0-9]','','g')) RETURNING id AS tracking_id,phone,message AS reply;"""
node('Send WhatsApp')['retryOnFail']=False
node('Send WhatsApp')['parameters']['requestOptions']={'retryOnFail':False}
# Compile JS and prepare SQL in a rollback transaction, without invoking providers.
sources=[n['parameters']['jsCode'] for n in w['nodes'] if n['type']=='n8n-nodes-base.code']
js='for(const code of '+json.dumps(sources)+')new Function(code);console.log("JS compilation passed");'
print(subprocess.check_output(['docker','exec','n8n-n8n-1','node','-e',js],text=True).strip())
test='BEGIN;'+schema+newdef
for i,n in enumerate(w['nodes']):
 q=n['parameters'].get('query','')
 if not q or 'operator_outreach_allowed' not in q:continue
 count=max(map(int,re.findall(r'\$(\d+)',q)))
 test+='PREPARE outreach_sql_'+str(i)+'('+','.join(['text']*count)+') AS '+q+'\n'
test+="SELECT count(*) FROM reserve_paced_outreach(-1,'','fixture',20);"
fixture=selection
for k,v in [(4,"''"),(3,'false'),(2,'true'),(1,'1')]:fixture=fixture.replace('$'+str(k),v)
test+='CREATE TEMP TABLE outreach_candidate_fixture AS '+fixture
test+="""DO $$ DECLARE c record; count_reserved integer; due timestamptz; BEGIN
 SELECT * INTO c FROM outreach_candidate_fixture LIMIT 1;
 IF NOT FOUND THEN RAISE EXCEPTION 'No qualified candidate available for rollback validation'; END IF;
 UPDATE prospects SET crm_exists=false,previously_contacted=false,whatsapp_exists=true,whatsapp_check_error=NULL,whatsapp_checked_at=clock_timestamp() WHERE id=c.prospect_id;
 SELECT count(*) INTO count_reserved FROM reserve_paced_outreach(c.potential_lead_id,c.phone,'rollback fixture',20);
 IF count_reserved<>1 THEN RAISE EXCEPTION 'Eligible reservation failed'; END IF;
 SELECT outreach_next_allowed_at INTO due FROM business_profiles WHERE id=1;
 IF due NOT BETWEEN clock_timestamp()+interval '299 seconds' AND clock_timestamp()+interval '3541 seconds' THEN RAISE EXCEPTION 'Next due outside range'; END IF;
 SELECT count(*) INTO count_reserved FROM reserve_paced_outreach(c.potential_lead_id,c.phone,'rollback fixture',20);
 IF count_reserved<>0 THEN RAISE EXCEPTION 'Duplicate/delay gate failed'; END IF;
 UPDATE business_profiles SET outreach_next_allowed_at=NULL WHERE id=1;
 UPDATE whatsapp_outreach_logs SET created_at=clock_timestamp()-interval '2 hours' WHERE business_id=1 AND phone=c.phone;
 SELECT count(*) INTO count_reserved FROM reserve_paced_outreach(c.potential_lead_id,c.phone,'rollback fixture',20);
 IF count_reserved<>0 THEN RAISE EXCEPTION 'Repeat recipient allowed after delay expired'; END IF;
 INSERT INTO lead_contact_optouts(business_id,phone_key,source,evidence) VALUES(1,lead_phone_key(c.phone),'manual_optout','Rolled-back validation') ON CONFLICT DO NOTHING;
 IF operator_outreach_allowed(c.prospect_id,'software_intro') THEN RAISE EXCEPTION 'Optout gate failed'; END IF;
 END $$;"""
test+="DO $$ BEGIN IF EXISTS(SELECT 1 FROM generate_series(1,10000) WHERE (300+floor(random()*3241)::integer) NOT BETWEEN 300 AND 3540) THEN RAISE EXCEPTION 'Delay out of range'; END IF; END $$;ROLLBACK;"
sql(test)
print(json.dumps({'validation':'JS/SQL, eligible reservation, repeat blocked after delay expiry, optout, delay bounds passed; rolled back','daily_cap':20,'message':message}))
if p.get('check_only'):print(json.dumps({'check_only':True,'backup':backup}));sys.exit(0)
sql('BEGIN;'+schema+newdef+'COMMIT;')
saved=api('workflows/'+wid,'PUT',{k:w[k] for k in ['name','nodes','connections','settings']})
api('workflows/'+wid+'/activate','POST',{'versionId':saved['versionId']})
check=api('workflows/'+wid);assert check['active'] and check['activeVersionId']==check['versionId']
assert next(n for n in check['nodes'] if n['name']=='Send WhatsApp')['disabled'] is False
print(json.dumps({'active':True,'published':True,'maximum_messages_per_day':20,'random_gap_minutes_approx':[5,60],'hours_dhaka':'11:00-22:00','recipient_consent_records_changed':False,'manual_sends':0,'backup':backup}))
PY
