#!/bin/sh
python3 /dev/fd/3 3<<'PY'
import json,sys,subprocess,urllib.request,datetime,os,re
p=json.load(sys.stdin)
c=json.loads(subprocess.check_output(['docker','inspect','n8n-n8n-1']))[0];ip=next(v['IPAddress'] for v in c['NetworkSettings']['Networks'].values() if v.get('IPAddress'))
def api(path,method='GET',body=None):
 req=urllib.request.Request('http://'+ip+':5678/api/v1/'+path,method=method,data=json.dumps(body).encode() if body is not None else None,headers={'X-N8N-API-KEY':p['key'],'Content-Type':'application/json'})
 with urllib.request.urlopen(req,timeout=60) as r:return json.load(r)
id='pYo1jwk45ZxPPrH9';w=api('workflows/'+id)
backup='/root/qb-automate-backups/before-enable-outreach-'+datetime.datetime.now(datetime.timezone.utc).strftime('%Y%m%dT%H%M%SZ')+'.json'
with os.fdopen(os.open(backup,os.O_WRONLY|os.O_CREAT|os.O_EXCL,0o600),'w') as f:json.dump(w,f)
for n in w['nodes']:
 if n['name']=='Settings':
  code,count=re.subn(r'\blive_enabled:\s*false', 'live_enabled: true',n['parameters']['jsCode'])
  if count!=1:raise RuntimeError('Expected disabled live state; inspect before rerun')
  n['parameters']['jsCode']=code
 if n['name'] in ['Live Only','Reserve Message','Track Outgoing','Send WhatsApp','Interpret Result','Save CRM Result','Save Outreach Result']:n['disabled']=False
 if n['name']=='Live Only':
  n['parameters']['jsCode']="""const s=$('Settings').first().json;
const saved=$json;
const p=$('Verification Summary').first().json;
if(s.live_allowed!==true||s.test_mode||s.dry_run||$execution.mode!=='production')return [];
if(saved.verification_saved!==true||saved.whatsapp_exists!==true||p.whatsapp_exists!==true||p.whatsapp_check_error)return [];
if(p.storage_approved!==true||p.eligible!==true||p.screening_saved!==true)return [];
return [{json:{...p,send:true,transport_enabled:true}}];"""
 if n['name']=='Send WhatsApp':
  n['onError']='continueRegularOutput'
 if n['name']=='Interpret Result':
  n['parameters']['jsCode']="""const r=$json;
const value=r.msgId??r.data?.msgId;
const id=typeof value==='string'||typeof value==='number'?String(value):'';
const failed=!!r.error||r.success===false;
return [{json:{provider_id:failed?'':id,status:failed?'failed':id?'submitted':'unknown',error:failed?'Provider reported send failure':id?null:'Provider result missing message ID; do not automatically retry'}}];"""
 if n['name']=='Save Outreach Result':
  n['parameters']['options']['queryReplacement']="={{ [$('Reserve Message').first().json.id,$('Interpret Result').first().json.provider_id,$('Interpret Result').first().json.status,$('Interpret Result').first().json.error] }}"
def edge(target):return {'main':[[{'node':target,'type':'main','index':0}]]}
for a,b in [('Save Verification','Live Only'),('Live Only','Reserve Message'),('Reserve Message','Track Outgoing'),('Track Outgoing','Send WhatsApp'),('Send WhatsApp','Interpret Result')]:w['connections'][a]=edge(b)
# Persist transport result in both databases independently.
w['connections']['Interpret Result']={'main':[[{'node':'Save CRM Result','type':'main','index':0},{'node':'Save Outreach Result','type':'main','index':0}]]}
saved=api('workflows/'+id,'PUT',{k:w[k] for k in ['name','nodes','connections','settings']})
api('workflows/'+id+'/activate','POST',{'versionId':saved['versionId']})
check=api('workflows/'+id);assert check['activeVersionId']==check['versionId']
assert not next(n for n in check['nodes'] if n['name']=='Send WhatsApp').get('disabled')
print(json.dumps({'live_outreach_enabled':True,'published':True,'daily_cap':20,'minimum_gap_minutes':5,'schedule':'every 15 minutes','consent_required':True,'fresh_whatsapp_verification_required':True,'backup':backup,'manually_sent_messages':0}))
PY
