#!/bin/sh
python3 /dev/fd/3 3<<'PY'
import json,sys,base64,subprocess,urllib.request,datetime,os
p=json.loads(base64.b64decode(sys.stdin.read()))
c=json.loads(subprocess.check_output(['docker','inspect','n8n-n8n-1']))[0];ip=next(v['IPAddress'] for v in c['NetworkSettings']['Networks'].values() if v.get('IPAddress'))
def api(path,method='GET',body=None):
 req=urllib.request.Request('http://'+ip+':5678/api/v1/'+path,method=method,data=json.dumps(body).encode() if body is not None else None,headers={'X-N8N-API-KEY':p['key'],'Content-Type':'application/json'})
 with urllib.request.urlopen(req,timeout=60) as r:return json.load(r)
id='tIi7dicQQMSs4ezx';w=api('workflows/'+id)
path='/root/qb-automate-backups/before-message-history-'+datetime.datetime.now(datetime.timezone.utc).strftime('%Y%m%dT%H%M%SZ')+'.json'
with os.fdopen(os.open(path,os.O_WRONLY|os.O_CREAT|os.O_EXCL,0o600),'w') as f:json.dump(w,f)
for n in w['nodes']:
 if n['name']=='Read Business Leads':
  q=n['parameters']['query']
  if 'message_delivery' not in q:
   q=q.replace('p.created_at,',"""p.created_at,
 COALESCE(outreach.status,'not_sent') AS message_status,
 CASE WHEN outreach.id IS NULL THEN 'not_sent'
 WHEN outreach.status IN ('submitted','sent','delivered','read') THEN 'submitted'
 WHEN outreach.status IN ('failed','error') THEN 'failed' ELSE 'pending' END AS message_delivery,
 outreach.message AS message_text,outreach.created_at AS message_attempted_at,outreach.sent_at AS message_sent_at,""")
   q=q.replace('FROM prospects p WHERE',"""FROM prospects p LEFT JOIN LATERAL (
 SELECT o.id,o.status,o.message,o.created_at,o.sent_at
 FROM whatsapp_outreach_logs o WHERE o.business_id=p.business_id AND o.phone=p.phone
 ORDER BY o.created_at DESC,o.id DESC LIMIT 1
 ) outreach ON TRUE WHERE""")
  assert 'message_delivery' in q and 'LEFT JOIN LATERAL' in q
  n['parameters']['query']=q
 if n['name']=='Render Lead List':
  n['parameters']['jsCode']=p['renderer'].replace('__VIEW_URL__',p['base_url'].rstrip('/')+'/webhook/quick-business-leads').replace('__EXPORT_URL__',p['base_url'].rstrip('/')+'/webhook/quick-business-leads-export')
saved=api('workflows/'+id,'PUT',{k:w[k] for k in ['name','nodes','connections','settings']})
api('workflows/'+id+'/activate','POST',{'versionId':saved['versionId']})
check=api('workflows/'+id);assert check['activeVersionId']==check['versionId']
print(json.dumps({'message_history_and_pagination_published':True,'page_size':10,'backup':path,'messages_sent':0}))
PY
