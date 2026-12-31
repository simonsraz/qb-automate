#!/bin/sh
python3 /dev/fd/3 3<<'PY'
import json,sys,subprocess,urllib.request
p=json.load(sys.stdin);c=json.loads(subprocess.check_output(['docker','inspect','n8n-n8n-1']))[0];ip=next(v['IPAddress'] for v in c['NetworkSettings']['Networks'].values() if v.get('IPAddress'))
def api(path,method='GET',body=None):
 req=urllib.request.Request('http://'+ip+':5678/api/v1/'+path,method=method,data=json.dumps(body).encode() if body is not None else None,headers={'X-N8N-API-KEY':p['key'],'Content-Type':'application/json'})
 with urllib.request.urlopen(req,timeout=60) as r:return json.load(r)
id='pYo1jwk45ZxPPrH9';w=api('workflows/'+id)
if w['active']:api('workflows/'+id+'/deactivate','POST',{})
w=api('workflows/'+id)
settings=next(n['parameters']['jsCode'] for n in w['nodes'] if n['name']=='Settings')
sender=next(n for n in w['nodes'] if n['name']=='Send WhatsApp')
assert not w['active'] and 'live_enabled: false' in settings and sender.get('disabled') is True
print(json.dumps({'outreach_active':w['active'],'live_enabled':False,'sender_disabled':True,'discovery_active':api('workflows/dc7k6pisKuOZ2OLB')['active'],'registration_checker_active':api('workflows/HauXqXefl335wM9O')['active']}))
PY