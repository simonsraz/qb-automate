#!/bin/sh
python3 /dev/fd/3 3<<'PY'
import json,sys,base64,subprocess,urllib.request
p=json.loads(base64.b64decode(sys.stdin.read()))
c=json.loads(subprocess.check_output(['docker','inspect','n8n-n8n-1']))[0];ip=next(v['IPAddress'] for v in c['NetworkSettings']['Networks'].values() if v.get('IPAddress'))
def api(path,method='GET',body=None):
 req=urllib.request.Request('http://'+ip+':5678/api/v1/'+path,method=method,data=json.dumps(body).encode() if body is not None else None,headers={'X-N8N-API-KEY':p['key'],'Content-Type':'application/json'})
 with urllib.request.urlopen(req,timeout=60) as r:return json.load(r)
w=api('workflows/KrtoWatwcGhceAEq');n=next(x for x in w['nodes'] if x['name']=='Parse Prospeo Email');n['parameters']['jsCode']=n['parameters']['jsCode'].replace("status:valid?'found':$json.error?'provider_error':'not_verified'","status:valid?'found':$json.error_code==='NO_MATCH'?'not_found':$json.error?'provider_error':'not_verified'")
saved=api('workflows/'+w['id'],'PUT',{k:w[k] for k in ['name','nodes','connections','settings']});api('workflows/'+w['id']+'/activate','POST',{'versionId':saved['versionId']})
pg=json.loads(subprocess.check_output(['docker','inspect','n8n-postgres-1']))[0];e=dict(v.split('=',1) for v in pg['Config']['Env'] if '=' in v)
q="UPDATE personal_prospeo_attempts SET status='not_found' WHERE job_id=(SELECT job_id FROM personal_prospeo_attempts WHERE status='provider_error' ORDER BY created_at DESC LIMIT 1);SELECT json_build_object('contacts',count(DISTINCT lower(contact_email)),'valid',count(DISTINCT lower(contact_email)) FILTER(WHERE verification_status='valid')) FROM job_opportunities;"
print(subprocess.check_output(['docker','exec','n8n-postgres-1','psql','-U',e.get('POSTGRES_USER','postgres'),'-d','rezzen_ai','-At','-v','ON_ERROR_STOP=1','-c',q],text=True))
PY
