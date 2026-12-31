#!/bin/sh
python3 /dev/fd/3 3<<'PY'
import json,sys,subprocess,urllib.request,os,datetime
p=json.load(sys.stdin)
c=json.loads(subprocess.check_output(['docker','inspect','n8n-n8n-1']))[0];ip=next(v['IPAddress'] for v in c['NetworkSettings']['Networks'].values() if v.get('IPAddress'))
def api(path,method='GET',body=None):
 req=urllib.request.Request('http://'+ip+':5678/api/v1/'+path,method=method,data=json.dumps(body).encode() if body is not None else None,headers={'X-N8N-API-KEY':p['key'],'Content-Type':'application/json'})
 with urllib.request.urlopen(req,timeout=60) as r:return json.load(r)
w=api('workflows/pYo1jwk45ZxPPrH9')
backup='/root/qb-automate-backups/before-consent-controls-'+datetime.datetime.now(datetime.timezone.utc).strftime('%Y%m%dT%H%M%SZ')+'.json'
with os.fdopen(os.open(backup,os.O_WRONLY|os.O_CREAT|os.O_EXCL,0o600),'w') as f:json.dump(w,f)
for n in w['nodes']:
 if n['name']=='Settings':
  n['parameters']['jsCode']=n['parameters']['jsCode'].replace('live_enabled: true','live_enabled: false').replace('recipient_consent_required: false','recipient_consent_required: true')
 if n['name']=='Send WhatsApp':n['disabled']=True
saved=api('workflows/'+w['id'],'PUT',{k:w[k] for k in ['name','nodes','connections','settings']})
api('workflows/'+w['id']+'/activate','POST',{'versionId':saved['versionId']})
print(json.dumps({'outreach_paused':True,'backup':backup}))
v=api('workflows/tIi7dicQQMSs4ezx');print(json.dumps({'viewer_nodes':v['nodes'],'viewer_connections':v['connections'],'viewer_settings':v['settings']}))
a=api('workflows/SRlMHPqOA0V9KQRV')
print(json.dumps({'agent_connections':a['connections'],'agent_nodes':[{'name':n['name'],'type':n['type'],'parameters':n['parameters']} for n in a['nodes'] if any(s in n['name'].lower() for s in ['webhook','normal','input','extract','filter'])]}))
PY