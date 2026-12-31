#!/bin/sh
python3 /dev/fd/3 3<<'PY'
import json,sys,base64,subprocess,urllib.request,uuid
p=json.loads(base64.b64decode(sys.stdin.read()));c=json.loads(subprocess.check_output(['docker','inspect','n8n-n8n-1']))[0];ip=next(v['IPAddress'] for v in c['NetworkSettings']['Networks'].values() if v.get('IPAddress'))
def api(path,method='GET',body=None):
 req=urllib.request.Request('http://'+ip+':5678/api/v1/'+path,method=method,data=json.dumps(body).encode() if body is not None else None,headers={'X-N8N-API-KEY':p['key'],'Content-Type':'application/json'})
 with urllib.request.urlopen(req,timeout=60) as r:return json.load(r)
w=api('workflows/kD37bNGbYaIfoJGi');w['nodes'].append({'id':str(uuid.uuid4()),'name':'Manual Check','type':'n8n-nodes-base.manualTrigger','typeVersion':1,'position':[0,0],'parameters':{}});w['connections']['Manual Check']={'main':[[{'node':'Claim Hunter Candidate','type':'main','index':0}]]}
s=api('workflows/'+w['id'],'PUT',{k:w[k] for k in ['name','nodes','connections','settings']});api('workflows/'+w['id']+'/activate','POST',{'versionId':s['versionId']});print('Manual verification entry added')
PY