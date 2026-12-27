#!/bin/sh
python3 /dev/fd/3 3<<'PY'
import json, sys, subprocess, urllib.request, urllib.error, re, os, datetime
payload=json.load(sys.stdin)
c=json.loads(subprocess.check_output(['docker','inspect','n8n-n8n-1']))[0]
ip=next(n['IPAddress'] for n in c['NetworkSettings']['Networks'].values() if n.get('IPAddress'))
base='http://'+ip+':5678/api/v1/'
def api(path, method='GET', body=None):
 request=urllib.request.Request(base+path,data=json.dumps(body).encode() if body is not None else None,method=method,headers={'X-N8N-API-KEY':payload['key'],'Content-Type':'application/json'})
 with urllib.request.urlopen(request,timeout=30) as response: return json.load(response)
try:
 data=api(payload['path'])
 if payload.get('action')=='enable_discovery_storage':
  assert data['id']=='dc7k6pisKuOZ2OLB'
  settings=next(n for n in data['nodes'] if n['name']=='Settings')
  code=settings['parameters']['jsCode']
  for flag in ['storage_approved','contact_storage_approved']:
   code,count=re.subn(r'(?m)^(\s*'+flag+r'\s*:\s*)false\b',r'\g<1>true',code)
   if count!=1: raise RuntimeError('Unexpected configuration state for '+flag)
  directory='/root/qb-automate-backups'
  os.makedirs(directory,mode=0o700,exist_ok=True)
  filename=directory+'/lead-finder-'+datetime.datetime.now(datetime.timezone.utc).strftime('%Y%m%dT%H%M%SZ')+'.json'
  fd=os.open(filename,os.O_WRONLY|os.O_CREAT|os.O_EXCL,0o600)
  with os.fdopen(fd,'w') as backup: json.dump(data,backup)
  settings['parameters']['jsCode']=code
  body={k:data[k] for k in ['name','nodes','connections','settings'] if k in data}
  data=api(payload['path'],'PUT',body)
  # Publish the updated version through n8n so schedules use the new settings.
  data=api(payload['path']+'/activate','POST',{'versionId':data['versionId']})
  pg=json.loads(subprocess.check_output(['docker','inspect','n8n-postgres-1']))[0]
  env=dict(v.split('=',1) for v in pg['Config']['Env'] if '=' in v)
  result=subprocess.run(['docker','exec','n8n-postgres-1','psql','-U',env.get('POSTGRES_USER','postgres'),'-d','universal_lead_engine','-v','ON_ERROR_STOP=1','-At','-c',"UPDATE business_profiles SET storage_approved=TRUE WHERE id=1 AND name='Quick Business Software' RETURNING id,storage_approved;"],capture_output=True,text=True)
  if result.returncode: raise RuntimeError('Business storage update failed')
  print(json.dumps({'backup':filename,'business_storage_updated':result.stdout.strip()}))
  data=api(payload['path'])
  saved=next(n for n in data['nodes'] if n['name']=='Settings')['parameters']['jsCode']
  print(json.dumps({'storage_flags':dict(re.findall(r'\b(storage_approved|contact_storage_approved)\s*:\s*(true|false)',saved)),'active':data.get('active'),'versionId':data.get('versionId'),'activeVersionId':data.get('activeVersionId')}))
 print(json.dumps({'status':200,'id':data.get('id'),'name':data.get('name')}))
except urllib.error.HTTPError as error:
 print(json.dumps({'status':error.code}))
PY
