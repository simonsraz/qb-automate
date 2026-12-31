#!/bin/sh
python3 /dev/fd/3 3<<'PY'
import json,sys,subprocess,urllib.request
p=json.load(sys.stdin);c=json.loads(subprocess.check_output(['docker','inspect','n8n-n8n-1']))[0];ip=next(v['IPAddress'] for v in c['NetworkSettings']['Networks'].values() if v.get('IPAddress'))
req=urllib.request.Request('http://'+ip+':5678/api/v1/workflows/SRlMHPqOA0V9KQRV',headers={'X-N8N-API-KEY':p['key']})
w=json.load(urllib.request.urlopen(req))
for n in w['nodes']:
 if n['name'] in ['Resolved Identity','Restore Customer Data','Save Incoming','AI Gate','Final Gate','Discount Final Gate','Track AI Message','Track Discount Message']:
  print(json.dumps({'name':n['name'],'parameters':n['parameters']}))
PY