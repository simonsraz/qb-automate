#!/bin/sh
python3 /dev/fd/3 3<<'PY'
import json,sys,base64,subprocess,urllib.request
p=json.loads(base64.b64decode(sys.stdin.read()))
c=json.loads(subprocess.check_output(['docker','inspect','n8n-n8n-1']))[0];ip=next(v['IPAddress'] for v in c['NetworkSettings']['Networks'].values() if v.get('IPAddress'))
def api(path,method='GET',body=None):
 req=urllib.request.Request('http://'+ip+':5678/api/v1/'+path,method=method,data=json.dumps(body).encode() if body is not None else None,headers={'X-N8N-API-KEY':p['key'],'Content-Type':'application/json'})
 with urllib.request.urlopen(req,timeout=60) as r:return json.load(r)
w=api('workflows/267tuU6TqoURYodO');n=next(n for n in w['nodes'] if n['name']=='Get Qualified Jobs');q=n['parameters']['query'];anchor='ORDER BY ai_score DESC,id LIMIT 1';assert anchor in q
n['parameters']['query']=q.replace(anchor,"ORDER BY (NULLIF(trim(company_website),'') IS NOT NULL) DESC,ai_score DESC,id LIMIT 1")
saved=api('workflows/'+w['id'],'PUT',{k:w[k] for k in ['name','nodes','connections','settings']});api('workflows/'+w['id']+'/activate','POST',{'versionId':saved['versionId']})
print(json.dumps({'known_domain_priority':True,'published':True}))
PY
