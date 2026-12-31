#!/bin/sh
python3 /dev/fd/3 3<<'PY'
import json,sys,subprocess,urllib.request,copy,uuid
p=json.load(sys.stdin)
c=json.loads(subprocess.check_output(['docker','inspect','n8n-n8n-1']))[0];ip=next(v['IPAddress'] for v in c['NetworkSettings']['Networks'].values() if v.get('IPAddress'))
def api(path,method='GET',body=None):
 req=urllib.request.Request('http://'+ip+':5678/api/v1/'+path,method=method,data=json.dumps(body).encode() if body is not None else None,headers={'X-N8N-API-KEY':p['key'],'Content-Type':'application/json'})
 with urllib.request.urlopen(req,timeout=60) as r:return json.load(r)
source=api('workflows/pYo1jwk45ZxPPrH9')
provider=copy.deepcopy(next(n for n in source['nodes'] if n['name']=='Check number on whatsapp'))
provider['id']=str(uuid.uuid4());provider['name']='Verify WhatsApp Only';provider['parameters']['phoneOrJid']=p['phone'];provider['position']=[240,0]
summary={'id':str(uuid.uuid4()),'name':'Result Only','type':'n8n-nodes-base.code','typeVersion':2,'position':[480,0],'parameters':{'jsCode':"const r=$json;const exists=!r.error&&typeof r.exists==='boolean'?r.exists:null;return [{json:{exists,status:exists===true?'whatsapp':exists===false?'no_whatsapp':'check_failed',error:exists===null?'Provider error or missing boolean result':null}}];"}}
manual={'id':str(uuid.uuid4()),'name':'Manual Verification','type':'n8n-nodes-base.manualTrigger','typeVersion':1,'position':[0,0],'parameters':{}}
def edge(n):return {'main':[[{'node':n,'type':'main','index':0}]]}
w=api('workflows','POST',{'name':'Quick Business - Manual WhatsApp Registration Check','nodes':[manual,provider,summary],'connections':{'Manual Verification':edge(provider['name']),provider['name']:edge(summary['name'])},'settings':{'executionOrder':'v1','saveDataSuccessExecution':'none','saveDataErrorExecution':'none'}})
try:
 result=subprocess.run(['docker','exec','-e','N8N_RUNNERS_ENABLED=false','-e','N8N_RUNNERS_BROKER_PORT=5689','n8n-n8n-1','n8n','execute','--id='+w['id'],'--rawOutput'],capture_output=True,text=True,timeout=120)
 decoder=json.JSONDecoder();data=None
 for i,char in enumerate(result.stdout):
  if char!='{':continue
  try:
   value,_=decoder.raw_decode(result.stdout[i:])
   if isinstance(value,dict) and ('data' in value or 'resultData' in value):data=value;break
  except ValueError:pass
 if data is None:raise RuntimeError('No execution data; inspect metadata before retry')
 root=data if 'resultData' in data else data.get('data',data)
 runs=root.get('resultData',root).get('runData',{})
 entries=runs.get('Result Only',[])
 if not entries:raise RuntimeError('Provider check did not reach result node')
 check=entries[-1]['data']['main'][0][0]['json']
 pg=json.loads(subprocess.check_output(['docker','inspect','n8n-postgres-1']))[0];env=dict(v.split('=',1) for v in pg['Config']['Env'] if '=' in v)
 def quote(s):return "'"+s.replace("'","''")+"'"
 exists='TRUE' if check['exists'] is True else 'FALSE' if check['exists'] is False else 'NULL'
 error='NULL' if check['error'] is None else quote(check['error'])
 query="UPDATE prospects SET whatsapp_exists="+exists+",whatsapp_checked_at=now(),whatsapp_check_error="+error+",updated_at=now() WHERE business_id=1 AND phone="+quote(p['phone'])+" RETURNING id,whatsapp_status;"
 saved=subprocess.check_output(['docker','exec','n8n-postgres-1','psql','-U',env.get('POSTGRES_USER','postgres'),'-d','universal_lead_engine','-At','-c',query],text=True)
 print(json.dumps({'provider_result':check,'lead_update':saved.strip(),'messages_sent':0,'consent_changed':False,'verification_workflow':w['id']}))
finally:
 # Remove the one-off phone value from saved workflow JSON.
 provider['parameters']['phoneOrJid']="={{ $json.phone }}"
 api('workflows/'+w['id'],'PUT',{'name':w['name'],'nodes':[manual,provider,summary],'connections':w['connections'],'settings':w['settings']})
PY
