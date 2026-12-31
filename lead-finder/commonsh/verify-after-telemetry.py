import json,pathlib,subprocess,urllib.request,base64,re
c=json.loads(subprocess.check_output(['docker','inspect','n8n-n8n-1']))[0]
assert 'N8N_DIAGNOSTICS_ENABLED=false' in c['Config']['Env']
access=json.loads(p['access'])
auth='Basic '+base64.b64encode((access['username']+':'+access['password']).encode()).decode()
for path in ['/healthz','/workflow','/webhook/personal-lead-engine','/webhook/quick-business-leads']:
 req=urllib.request.Request('https://n8n.rezzentech.com'+path,headers={'Authorization':auth})
 with urllib.request.urlopen(req,timeout=30) as r:
  body=r.read().decode();assert r.status==200
  title=re.search('<title>(.*?)</title>',body)
  print(json.dumps({'path':path,'status':200,'title':title.group(1) if title else None}))
backup=sorted(pathlib.Path('/root/qb-automate-backups').glob('before-disable-telemetry-*'))[-1]
print('Configuration/assets backup: '+str(backup))
