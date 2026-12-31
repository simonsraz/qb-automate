#!/bin/sh
python3 /dev/fd/3 3<<'PY'
import json,sys,subprocess,urllib.request,copy,uuid
p=json.load(sys.stdin)
c=json.loads(subprocess.check_output(['docker','inspect','n8n-n8n-1']))[0];ip=next(v['IPAddress'] for v in c['NetworkSettings']['Networks'].values() if v.get('IPAddress'))
def api(path,method='GET',body=None):
 req=urllib.request.Request('http://'+ip+':5678/api/v1/'+path,method=method,data=json.dumps(body).encode() if body is not None else None,headers={'X-N8N-API-KEY':p['key'],'Content-Type':'application/json'})
 with urllib.request.urlopen(req,timeout=60) as r:return json.load(r)
w0=api('workflows/pYo1jwk45ZxPPrH9')
sender=copy.deepcopy(next(n for n in w0['nodes'] if n['name']=='Send WhatsApp'))
sender.update({'id':str(uuid.uuid4()),'name':'Send One Authorized Test','position':[240,0],'disabled':False,'retryOnFail':False,'onError':'continueRegularOutput'})
sender['parameters']['to']=p['phone'];sender['parameters']['text']='Quick Business: This is the one WhatsApp test message you requested to verify our WaSender connection. Please confirm receipt.'
manual={'id':str(uuid.uuid4()),'name':'Manual Test','type':'n8n-nodes-base.manualTrigger','typeVersion':1,'position':[0,0],'parameters':{}}
connections={'Manual Test':{'main':[[{'node':sender['name'],'type':'main','index':0}]]}}
w=api('workflows','POST',{'name':'Quick Business - Single Authorized WaSender Test','nodes':[manual,sender],'connections':connections,'settings':{'executionOrder':'v1','saveDataSuccessExecution':'none','saveDataErrorExecution':'none'}})
print(json.dumps({'test_workflow':w['id'],'send_attempts_requested':1}),flush=True)
try:
 result=subprocess.run(['docker','exec','-e','N8N_RUNNERS_ENABLED=false','-e','N8N_RUNNERS_BROKER_PORT=5689','n8n-n8n-1','n8n','execute','--id='+w['id'],'--rawOutput'],capture_output=True,text=True,timeout=120)
 decoder=json.JSONDecoder();data=None
 for i,char in enumerate(result.stdout):
  if char!='{':continue
  try:
   value,_=decoder.raw_decode(result.stdout[i:])
   if isinstance(value,dict) and ('data' in value or 'resultData' in value):data=value;break
  except ValueError:pass
 if data is None:raise RuntimeError('No parsed execution result; do not retry automatically')
 root=data if 'resultData' in data else data.get('data',data)
 rd=root.get('resultData',root);runs=rd.get('runData',{})
 entries=runs.get(sender['name'],[])
 output=[item.get('json',{}) for entry in entries for branch in entry.get('data',{}).get('main',[]) for item in (branch or [])]
 def safe(v):
  if isinstance(v,dict):return {k:safe(x) for k,x in v.items() if not any(t in k.lower() for t in ['token','authorization','apikey','api_key','credential','headers','stack','request'])}
  if isinstance(v,list):return [safe(x) for x in v]
  if isinstance(v,str):return v.replace(p['key'],'[redacted]')[:2500]
  return v
 print(json.dumps({'exit_code':result.returncode,'provider_output':safe(output),'execution_error':safe(rd.get('error')),'automatic_retry':False}))
finally:
 sender['parameters']['to']='={{ $json.phone }}';sender['parameters']['text']='={{ $json.message }}'
 api('workflows/'+w['id'],'PUT',{'name':w['name'],'nodes':[manual,sender],'connections':connections,'settings':w['settings']})
PY