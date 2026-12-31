#!/bin/sh
python3 /dev/fd/3 3<<'PY'
import json,sys,base64,subprocess,urllib.request,os,datetime
p=json.loads(base64.b64decode(sys.stdin.read()))
pg=json.loads(subprocess.check_output(['docker','inspect','n8n-postgres-1']))[0];env=dict(v.split('=',1) for v in pg['Config']['Env'] if '=' in v)
def sql(q,db='universal_lead_engine'):
 return subprocess.check_output(['docker','exec','n8n-postgres-1','psql','-U',env.get('POSTGRES_USER','postgres'),'-d',db,'-v','ON_ERROR_STOP=1','-At','-c',q],text=True)
c=json.loads(subprocess.check_output(['docker','inspect','n8n-n8n-1']))[0];ip=next(v['IPAddress'] for v in c['NetworkSettings']['Networks'].values() if v.get('IPAddress'))
def api(path,method='GET',body=None):
 req=urllib.request.Request('http://'+ip+':5678/api/v1/'+path,method=method,data=json.dumps(body).encode() if body is not None else None,headers={'X-N8N-API-KEY':p['key'],'Content-Type':'application/json'})
 with urllib.request.urlopen(req,timeout=60) as response:return json.load(response)
sql("""ALTER TABLE prospects ADD COLUMN IF NOT EXISTS whatsapp_status text GENERATED ALWAYS AS (
 CASE WHEN whatsapp_check_error IS NOT NULL AND length(trim(whatsapp_check_error))>0 THEN 'check_failed'
 WHEN whatsapp_exists IS TRUE THEN 'whatsapp'
 WHEN whatsapp_exists IS FALSE THEN 'no_whatsapp'
 ELSE 'not_checked' END) STORED;""")
# Ensure pre-send reservation requires a recent successful verification of the same prospect.
definition=sql("SELECT pg_get_functiondef('public.reserve_paced_outreach(bigint,text,text,integer)'::regprocedure);")
needle='AND p.whatsapp_exists IS TRUE'
if 'whatsapp_checked_at>=clock_timestamp()' not in definition:
 assert needle in definition
 definition=definition.replace(needle,needle+" AND p.whatsapp_check_error IS NULL AND p.whatsapp_checked_at>=clock_timestamp()-interval '5 minutes'")
 sql(definition)
ids=['pYo1jwk45ZxPPrH9','tIi7dicQQMSs4ezx'];report=[]
for id in ids:
 w=api('workflows/'+id)
 path='/root/qb-automate-backups/before-whatsapp-status-'+id+'-'+datetime.datetime.now(datetime.timezone.utc).strftime('%Y%m%dT%H%M%SZ')+'.json'
 with os.fdopen(os.open(path,os.O_WRONLY|os.O_CREAT|os.O_EXCL,0o600),'w') as f:json.dump(w,f)
 for n in w['nodes']:
  if n['name']=='Verification Summary':
   n['parameters']['jsCode']="""const p=$('Dry Run Gate').first().json,r=$json;
const exists=!r.error && typeof r.exists==='boolean'?r.exists:null;
return [{json:{...p,whatsapp_exists:exists,whatsapp_checked_at:new Date().toISOString(),whatsapp_check_status:exists===true?'whatsapp':exists===false?'no_whatsapp':'check_failed',whatsapp_status:exists===true?'whatsapp':exists===false?'no_whatsapp':'check_failed',whatsapp_check_error:exists===null?'Provider error or missing boolean result':null,production_eligible:false,send:false,database_writes:false,transport_enabled:false}}];"""
  if n['name']=='Read Business Leads':
   q=n['parameters']['query']
   if 'p.whatsapp_status' not in q:q=q.replace('p.whatsapp_exists,','p.whatsapp_exists,p.whatsapp_status,')
   n['parameters']['query']=q
  if n['name']=='Render Lead List':n['parameters']['jsCode']=p['renderer'].replace('__VIEW_URL__',p['base_url'].rstrip('/')+'/webhook/quick-business-leads').replace('__EXPORT_URL__',p['base_url'].rstrip('/')+'/webhook/quick-business-leads-export')
 saved=api('workflows/'+id,'PUT',{k:w[k] for k in ['name','nodes','connections','settings']})
 if w['active']:api('workflows/'+id+'/activate','POST',{'versionId':saved['versionId']})
 check=api('workflows/'+id);assert check['active']==w['active']
 assert check.get('activeVersionId')==check['versionId']
 report.append({'id':id,'published':True})
print(json.dumps({'workflows':report,'fresh_check_required_minutes':5,'sending_enabled':False}))
print(sql("SELECT json_build_object('status',whatsapp_status,'count',count(*)) FROM prospects WHERE business_id=1 AND source<>'manual_test' GROUP BY whatsapp_status;"))
# All classification branches, including errors overriding a prior result.
print(sql("""SELECT bool_and(actual=expected) FROM (SELECT
 CASE WHEN error IS NOT NULL AND length(trim(error))>0 THEN 'check_failed' WHEN exists_value IS TRUE THEN 'whatsapp' WHEN exists_value IS FALSE THEN 'no_whatsapp' ELSE 'not_checked' END actual,expected
 FROM (VALUES(NULL::boolean,NULL::text,'not_checked'),(TRUE,NULL,'whatsapp'),(FALSE,NULL,'no_whatsapp'),(NULL,'error','check_failed'),(TRUE,'error','check_failed')) t(exists_value,error,expected)) x;"""))
PY
