#!/bin/sh
python3 /dev/fd/3 3<<'PY'
import json,sys,base64,subprocess,urllib.request,datetime,os
p=json.loads(base64.b64decode(sys.stdin.read()))
c=json.loads(subprocess.check_output(['docker','inspect','n8n-n8n-1']))[0];ip=next(v['IPAddress'] for v in c['NetworkSettings']['Networks'].values() if v.get('IPAddress'))
def api(path,method='GET',body=None):
 req=urllib.request.Request('http://'+ip+':5678/api/v1/'+path,method=method,data=json.dumps(body).encode() if body is not None else None,headers={'X-N8N-API-KEY':p['key'],'Content-Type':'application/json'})
 with urllib.request.urlopen(req,timeout=60) as r:return json.load(r)
w=api('workflows/DFwjA5pKyCvZxRSx');n=next(n for n in w['nodes'] if n['name']=='Claim Approved Email');q=n['parameters']['query']
assert 'NEXT_APPLICATION_AT' not in q,'Already configured; inspect before repeating'
backup='/root/qb-automate-backups/before-email-gap-'+datetime.datetime.now(datetime.timezone.utc).strftime('%Y%m%dT%H%M%SZ')+'.json'
with os.fdopen(os.open(backup,os.O_WRONLY|os.O_CREAT|os.O_EXCL,0o600),'w') as f:json.dump(w,f)
anchor='AND sending_enabled.enabled';assert anchor in q
q=q.replace(anchor,anchor+"\n    AND NOT EXISTS (SELECT 1 FROM lead_engine_settings WHERE setting_key='NEXT_APPLICATION_AT' AND setting_value::timestamptz>clock_timestamp())")
marker='\nUPDATE outreach_emails e';assert marker in q
prefix,update=q.split(marker,1)
# Persist the chosen interval in the same transaction as the single-attempt
# email claim. Polling never redraws the interval or retries an attempted email.
q=prefix.rstrip()+",\nclaimed AS (\nUPDATE outreach_emails e"+update.rstrip().rstrip(';')+"""\n),paced AS (
 INSERT INTO lead_engine_settings(setting_key,setting_value,description,updated_at)
 SELECT 'NEXT_APPLICATION_AT',(clock_timestamp()+make_interval(secs=>300+floor(random()*841)::integer))::text,'Persisted random application gap: approximately 5-20 minutes',now()
 FROM claimed
 ON CONFLICT(setting_key) DO UPDATE SET setting_value=EXCLUDED.setting_value,updated_at=EXCLUDED.updated_at
 RETURNING setting_key
)
SELECT claimed.* FROM claimed CROSS JOIN paced;"""
n['parameters']['query']=q
schedule=next(n for n in w['nodes'] if n['name']=='Schedule Trigger');schedule['parameters']['rule']['interval']=[{'field':'minutes','minutesInterval':1}]
pg=json.loads(subprocess.check_output(['docker','inspect','n8n-postgres-1']))[0];env=dict(v.split('=',1) for v in pg['Config']['Env'] if '=' in v)
def sql(q):return subprocess.check_output(['docker','exec','n8n-postgres-1','psql','-U',env.get('POSTGRES_USER','postgres'),'-d','rezzen_ai','-v','ON_ERROR_STOP=1','-At','-c',q],text=True)
sql('BEGIN;PREPARE paced_email_claim AS '+q+"EXECUTE paced_email_claim;DO $$ BEGIN IF EXISTS(SELECT 1 FROM generate_series(1,10000) WHERE 300+floor(random()*841)::integer NOT BETWEEN 300 AND 1140) THEN RAISE EXCEPTION 'Bad gap'; END IF; END $$;ROLLBACK;")
saved=api('workflows/'+w['id'],'PUT',{k:w[k] for k in ['name','nodes','connections','settings']})
if w['active']:api('workflows/'+w['id']+'/activate','POST',{'versionId':saved['versionId']})
check=api('workflows/'+w['id']);assert check['active'] and check['activeVersionId']==check['versionId']
print(json.dumps({'active_published':True,'random_gap_minutes_approx':[5,20],'poll_minutes':1,'gap_persisted_on_attempt':True,'sql_and_bounds_tests':'passed; rolled back','manual_sends':0,'backup':backup}))
print(sql("SELECT json_build_object('key',setting_key,'value',setting_value) FROM lead_engine_settings WHERE setting_key IN ('EMAIL_SENDING_ENABLED','DAILY_EMAIL_LIMIT','NEXT_APPLICATION_AT');SELECT json_build_object('approved_queued',count(*) FILTER(WHERE status='approved' AND attempt_count=0),'sent',count(*) FILTER(WHERE status='sent')) FROM outreach_emails;"))
PY
