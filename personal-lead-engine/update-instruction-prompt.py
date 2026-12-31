import json,subprocess,urllib.request
c=json.loads(subprocess.check_output(['docker','inspect','n8n-n8n-1']))[0];ip=next(v['IPAddress'] for v in c['NetworkSettings']['Networks'].values() if v.get('IPAddress'))
def api(path,method='GET',body=None):
 req=urllib.request.Request('http://'+ip+':5678/api/v1/'+path,method=method,data=json.dumps(body).encode() if body is not None else None,headers={'X-N8N-API-KEY':p['key'],'Content-Type':'application/json'})
 with urllib.request.urlopen(req,timeout=90) as r:return json.load(r)
w=api('workflows/X3nAfaenpJ5zlQUk');next(n for n in w['nodes'] if n['name']=='Prepare OpenAI Instructions')['parameters']['jsCode']=p['prepare']
subprocess.run(['docker','exec','n8n-n8n-1','node','-e','new Function('+json.dumps(p['prepare'])+');'],capture_output=True,check=True)
saved=api('workflows/'+w['id'],'PUT',{k:w[k] for k in ['name','nodes','connections','settings']});api('workflows/'+w['id']+'/activate','POST',{'versionId':saved['versionId']})
print('OpenAI now receives confirmed CV attachment metadata; no extra model request or send performed')
