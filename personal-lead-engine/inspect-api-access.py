import json,subprocess,urllib.request,urllib.error
c=json.loads(subprocess.check_output(['docker','inspect','n8n-n8n-1']))[0];ip=next(v['IPAddress'] for v in c['NetworkSettings']['Networks'].values() if v.get('IPAddress'))
for path in ['workflows?limit=250','workflows/BxUyHc5ECTcopH5G']:
 try:
  r=urllib.request.urlopen(urllib.request.Request('http://'+ip+':5678/api/v1/'+path,headers={'X-N8N-API-KEY':p['key']}));print(path,r.status)
 except urllib.error.HTTPError as ex:print(path,ex.code,ex.read().decode()[:300])
