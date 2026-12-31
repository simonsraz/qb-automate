import json,subprocess,urllib.request
c=json.loads(subprocess.check_output(['docker','inspect','n8n-n8n-1']))[0]
ip=next(v['IPAddress'] for v in c['NetworkSettings']['Networks'].values() if v.get('IPAddress'))
for wid in ['BdQAHptMDjB3az4V','tIi7dicQQMSs4ezx']:
 req=urllib.request.Request('http://'+ip+':5678/api/v1/workflows/'+wid,headers={'X-N8N-API-KEY':p['key']})
 with urllib.request.urlopen(req) as r:w=json.load(r)
 for n in w['nodes']:
  if n['type'].endswith('.postgres'): print(json.dumps({'workflow':wid,'node':n['name'],'query':n['parameters'].get('query')}))
