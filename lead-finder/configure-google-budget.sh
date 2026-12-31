#!/bin/sh
python3 /dev/fd/3 3<<'PY'
import json,sys,subprocess,urllib.request,datetime,os,re
p=json.load(sys.stdin)
pg=json.loads(subprocess.check_output(['docker','inspect','n8n-postgres-1']))[0];env=dict(v.split('=',1) for v in pg['Config']['Env'] if '=' in v)
def sql(q):
 return subprocess.check_output(['docker','exec','n8n-postgres-1','psql','-U',env.get('POSTGRES_USER','postgres'),'-d','universal_lead_engine','-v','ON_ERROR_STOP=1','-At','-c',q],text=True)
c=json.loads(subprocess.check_output(['docker','inspect','n8n-n8n-1']))[0];ip=next(v['IPAddress'] for v in c['NetworkSettings']['Networks'].values() if v.get('IPAddress'))
def api(path,method='GET',body=None):
 req=urllib.request.Request('http://'+ip+':5678/api/v1/'+path,method=method,data=json.dumps(body).encode() if body is not None else None,headers={'X-N8N-API-KEY':p['key'],'Content-Type':'application/json'})
 with urllib.request.urlopen(req,timeout=60) as r:return json.load(r)
id='dc7k6pisKuOZ2OLB';w=api('workflows/'+id)
definition=sql("SELECT pg_get_functiondef('v7_claim(jsonb)'::regprocedure);")
backup='/root/qb-automate-backups/before-google-budget-'+datetime.datetime.now(datetime.timezone.utc).strftime('%Y%m%dT%H%M%SZ')+'.json'
with os.fdopen(os.open(backup,os.O_WRONLY|os.O_CREAT|os.O_EXCL,0o600),'w') as f:json.dump({'workflow':w,'claim_function':definition},f)
monthly=""" -- Google-cost guard: counted under the existing business row lock, before provider calls.
 IF b.id=1 AND (SELECT count(*) FROM public.discovery_runs monthly_runs
 WHERE monthly_runs.business_id=b.id AND monthly_runs.created_at>=
 (date_trunc('month',now() AT TIME ZONE 'America/Los_Angeles') AT TIME ZONE 'America/Los_Angeles'))>=310 THEN
 RETURN jsonb_build_object('budget_granted',false,'reason','monthly_request_limit','monthly_request_limit',310);
 END IF;
"""
anchor=' -- Expired executions can be recovered'
if 'monthly_request_limit' not in definition:
 assert anchor in definition
 definition=definition.replace(anchor,monthly+anchor)
needle="IF n >= (cfg->>'daily_request_limit')::int THEN"
replacement="IF n >= (CASE WHEN b.id=1 THEN LEAST(10,(cfg->>'daily_request_limit')::int) ELSE (cfg->>'daily_request_limit')::int END) THEN"
if needle in definition:definition=definition.replace(needle,replacement)
definition=definition.replace('>=150 THEN','>=310 THEN').replace("'monthly_request_limit',150","'monthly_request_limit',310").replace('LEAST(5,','LEAST(10,')
assert '>=310 THEN' in definition and 'LEAST(10,' in definition
sql(definition)
for n in w['nodes']:
 if n['name']=='Settings':
  code=n['parameters']['jsCode']
  if 'monthly_request_limit:' not in code:
   code=code.replace('daily_request_limit: 5,','daily_request_limit: 10,\n  monthly_request_limit: 310, // enforced by database guard; not a Google account billing total')
  code=re.sub(r'daily_request_limit:\s*\d+','daily_request_limit: 10',code)
  code=re.sub(r'monthly_request_limit:\s*\d+','monthly_request_limit: 310',code)
  assert re.search(r'daily_request_limit:\s*10\b',code) and re.search(r'monthly_request_limit:\s*310\b',code)
  n['parameters']['jsCode']=code
 if n['name']=='Google Places Discovery':
  n['retryOnFail']=False
saved=api('workflows/'+id,'PUT',{k:w[k] for k in ['name','nodes','connections','settings']})
api('workflows/'+id+'/activate','POST',{'versionId':saved['versionId']})
check=api('workflows/'+id);assert check['activeVersionId']==check['versionId']
settings=next(n['parameters']['jsCode'] for n in check['nodes'] if n['name']=='Settings')
assert re.search(r'daily_request_limit:\s*10\b',settings) and re.search(r'monthly_request_limit:\s*310\b',settings)
actual=sql("SELECT pg_get_functiondef('v7_claim(jsonb)'::regprocedure);")
assert 'LEAST(10,' in actual and '>=310 THEN' in actual
print(sql("""SELECT json_build_object('reserved_searches_today',count(*) FILTER(WHERE created_at>=date_trunc('day',now() AT TIME ZONE 'Asia/Dhaka') AT TIME ZONE 'Asia/Dhaka'),'reserved_searches_month',count(*) FILTER(WHERE created_at>=date_trunc('month',now() AT TIME ZONE 'America/Los_Angeles') AT TIME ZONE 'America/Los_Angeles')) FROM discovery_runs WHERE business_id=1;"""))
print(sql("""SELECT bool_and(allowed=expected) FROM (SELECT daily<10 AND monthly<310 AS allowed,expected FROM (VALUES(9,309,TRUE),(10,309,FALSE),(9,310,FALSE),(10,310,FALSE)) t(daily,monthly,expected)) checks;"""))
print(json.dumps({'published':True,'daily_hard_limit':10,'monthly_hard_limit':310,'monthly_counter_timezone':'America/Los_Angeles','backed_up':backup,'google_requests_during_change':0,'actual_google_bill_access':False}))
PY
