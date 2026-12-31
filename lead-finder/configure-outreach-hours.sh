#!/bin/sh
python3 /dev/fd/3 3<<'PY'
import json,sys,subprocess,urllib.request,datetime,os,re
p=json.load(sys.stdin)
c=json.loads(subprocess.check_output(['docker','inspect','n8n-n8n-1']))[0];ip=next(v['IPAddress'] for v in c['NetworkSettings']['Networks'].values() if v.get('IPAddress'))
def api(path,method='GET',body=None):
 req=urllib.request.Request('http://'+ip+':5678/api/v1/'+path,method=method,data=json.dumps(body).encode() if body is not None else None,headers={'X-N8N-API-KEY':p['key'],'Content-Type':'application/json'})
 with urllib.request.urlopen(req,timeout=60) as r:return json.load(r)
pg=json.loads(subprocess.check_output(['docker','inspect','n8n-postgres-1']))[0];env=dict(v.split('=',1) for v in pg['Config']['Env'] if '=' in v)
def sql(q):
 return subprocess.check_output(['docker','exec','n8n-postgres-1','psql','-U',env.get('POSTGRES_USER','postgres'),'-d','universal_lead_engine','-v','ON_ERROR_STOP=1','-At','-c',q],text=True)
id='pYo1jwk45ZxPPrH9';w=api('workflows/'+id)
definition=sql("SELECT pg_get_functiondef('public.reserve_paced_outreach(bigint,text,text,integer)'::regprocedure);")
backup='/root/qb-automate-backups/before-outreach-hours-'+datetime.datetime.now(datetime.timezone.utc).strftime('%Y%m%dT%H%M%SZ')+'.json'
with os.fdopen(os.open(backup,os.O_WRONLY|os.O_CREAT|os.O_EXCL,0o600),'w') as f:json.dump({'workflow':w,'reservation_function':definition},f)
new,count=re.subn(r"(?i)(extract\(hour FROM now\(\) AT TIME ZONE 'Asia/Dhaka'\)>=)10",r'\g<1>11',definition);assert count==1
new,count=re.subn(r"(?i)(extract\(hour FROM now\(\) AT TIME ZONE 'Asia/Dhaka'\)<)23",r'\g<1>22',new);assert count==1
sql(new)
settings=next(n for n in w['nodes'] if n['name']=='Settings')
code,count=re.subn(r'\bstart_hour:\s*10\b','start_hour: 11',settings['parameters']['jsCode']);assert count==1
code,count=re.subn(r'\bend_hour:\s*23\b','end_hour: 22',code);assert count==1
settings['parameters']['jsCode']=code
saved=api('workflows/'+id,'PUT',{k:w[k] for k in ['name','nodes','connections','settings']})
api('workflows/'+id+'/activate','POST',{'versionId':saved['versionId']})
check=api('workflows/'+id);assert check['activeVersionId']==check['versionId']
print(sql("""SELECT bool_and(allowed=expected) FROM (SELECT local_time,expected,extract(hour FROM local_time)>=11 AND extract(hour FROM local_time)<22 AS allowed FROM (VALUES('2026-12-27 10:59:59'::timestamp,FALSE),('2026-12-27 11:00:00'::timestamp,TRUE),('2026-12-27 21:59:59'::timestamp,TRUE),('2026-12-27 22:00:00'::timestamp,FALSE)) v(local_time,expected)) tests;"""))
print(json.dumps({'published':True,'timezone':'Asia/Dhaka','start':'11:00','end_exclusive':'22:00','enforced_in':['workflow_settings','database_reservation'],'backup':backup,'messages_sent_by_this_update':0}))
PY
