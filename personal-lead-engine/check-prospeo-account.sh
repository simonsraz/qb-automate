#!/bin/sh
python3 /dev/fd/3 3<<'PY'
import json,sys,base64,subprocess,urllib.request,uuid,datetime,os
p=json.loads(base64.b64decode(sys.stdin.read()))
c=json.loads(subprocess.check_output(['docker','inspect','n8n-n8n-1']))[0];ip=next(v['IPAddress'] for v in c['NetworkSettings']['Networks'].values() if v.get('IPAddress'))
def api(path,method='GET',body=None):
 req=urllib.request.Request('http://'+ip+':5678/api/v1/'+path,method=method,data=json.dumps(body).encode() if body is not None else None,headers={'X-N8N-API-KEY':p['key'],'Content-Type':'application/json'})
 with urllib.request.urlopen(req,timeout=60) as r:return json.load(r)
def node(name,typ,params,cred=None,version=2):
 n={'id':str(uuid.uuid4()),'name':name,'type':'n8n-nodes-base.'+typ,'typeVersion':version,'position':[0,0],'parameters':params}
 if cred:n['credentials']=cred
 return n
def edge(name):return {'main':[[{'node':name,'type':'main','index':0}]]}
hunter={'httpHeaderAuth':{'id':'CrgXP4f8sepAwtDx','name':'Prospeo API'}}
def http(name,path,query=None):
 params={'url':'https://api.prospeo.io/'+path,'authentication':'genericCredentialType','genericAuthType':'httpHeaderAuth','options':{'timeout':30000}}
 if query:params.update({'sendQuery':True,'queryParameters':{'parameters':query}})
 return node(name,'httpRequest',params,hunter,4.2)
manual=node('Manual','manualTrigger',{},version=1);account=http('Prospeo Account','account-information')
summary=node('Account Summary','code',{'jsCode':"const d=$json.response||{};return [{json:{authenticated:$json.error===false,current_plan:d.current_plan,remaining_credits:d.remaining_credits,used_credits:d.used_credits}}];"})
setup=api('workflows','POST',{'name':'Personal Lead Engine - Prospeo Connection Check','nodes':[manual,account,summary],'connections':{'Manual':edge(account['name']),account['name']:edge(summary['name'])},'settings':{'executionOrder':'v1','saveDataSuccessExecution':'none','saveDataErrorExecution':'none'}})
def execute(wid):
 r=subprocess.run(['docker','exec','-e','N8N_RUNNERS_ENABLED=false','-e','N8N_RUNNERS_BROKER_PORT=5689','n8n-n8n-1','n8n','execute','--id='+wid,'--rawOutput'],capture_output=True,text=True,timeout=120)
 decoder=json.JSONDecoder()
 for i,ch in enumerate(r.stdout):
  if ch!='{':continue
  try:
   obj,_=decoder.raw_decode(r.stdout[i:]);root=obj if 'resultData' in obj else obj.get('data',{})
   if 'resultData' not in root:continue
   result=root['resultData']
   if result.get('error'):
    error=result['error'];print(json.dumps({'api_connection_failed':True,'node':result.get('lastNodeExecuted'),'http_code':error.get('httpCode') or error.get('context',{}).get('httpCode')}));return None
   return result.get('runData',{})
  except (ValueError,AttributeError):pass
 raise RuntimeError('No execution result')
runs=execute(setup['id'])
if runs is None:sys.exit(2)
print(json.dumps(runs['Account Summary'][-1]['data']['main'][0][0]['json']))

PY
