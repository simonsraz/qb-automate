#!/bin/sh
python3 /dev/fd/3 3<<'PY'
import json,sys,base64,subprocess,urllib.request,uuid,datetime,os,copy
p=json.loads(base64.b64decode(sys.stdin.read()))
c=json.loads(subprocess.check_output(['docker','inspect','n8n-n8n-1']))[0];ip=next(v['IPAddress'] for v in c['NetworkSettings']['Networks'].values() if v.get('IPAddress'))
def api(path,method='GET',body=None):
 req=urllib.request.Request('http://'+ip+':5678/api/v1/'+path,method=method,data=json.dumps(body).encode() if body is not None else None,headers={'X-N8N-API-KEY':p['key'],'Content-Type':'application/json'})
 with urllib.request.urlopen(req,timeout=60) as r:return json.load(r)
w=api('workflows/DFwjA5pKyCvZxRSx');gmail=next(n for n in w['nodes'] if n['name']=='Gmail - Send Email');cred=gmail['credentials']
assert not any(n['name']=='Label Job Application' for n in w['nodes']),'Already configured'
def node(name,typ,params,credentials=None,version=2):
 n={'id':str(uuid.uuid4()),'name':name,'type':'n8n-nodes-base.'+typ,'typeVersion':version,'position':[0,0],'parameters':params}
 if credentials:n['credentials']=credentials
 return n
def edge(name):return {'main':[[{'node':name,'type':'main','index':0}]]}
def http(name,url,method='GET',body=None):
 params={'url':url,'authentication':'predefinedCredentialType','nodeCredentialType':'gmailOAuth2','options':{'timeout':30000}}
 if method!='GET':params['method']=method
 if body is not None:params.update({'sendBody':True,'specifyBody':'json','jsonBody':json.dumps(body)})
 return node(name,'httpRequest',params,cred,4.2)
base='https://gmail.googleapis.com/gmail/v1/users/me'
manual=node('Manual','manualTrigger',{},version=1)
listing=http('List Labels',base+'/labels')
missing=node('Missing Labels','code',{'jsCode':"const names=['Job-personal','Job-personal-reply-got'];const existing=new Set(($json.labels||[]).map(x=>x.name));return names.filter(x=>!existing.has(x)).map(name=>({json:{name}}));"})
create=http('Create Label',base+'/labels','POST');create['parameters'].update({'sendBody':True,'specifyBody':'json','jsonBody':'={{ JSON.stringify({name:$json.name,labelListVisibility:"labelShow",messageListVisibility:"show"}) }}'})
setup=api('workflows','POST',{'name':'Personal Lead Engine - Ensure Gmail Labels','nodes':[manual,listing,missing,create],'connections':{'Manual':edge('List Labels'),'List Labels':edge('Missing Labels'),'Missing Labels':edge('Create Label')},'settings':{'executionOrder':'v1','saveDataSuccessExecution':'none','saveDataErrorExecution':'none'}})
def execute(wid):
 r=subprocess.run(['docker','exec','-e','N8N_RUNNERS_ENABLED=false','-e','N8N_RUNNERS_BROKER_PORT=5689','n8n-n8n-1','n8n','execute','--id='+wid,'--rawOutput'],capture_output=True,text=True,timeout=120)
 decoder=json.JSONDecoder()
 for i,ch in enumerate(r.stdout):
  if ch!='{':continue
  try:
   obj,_=decoder.raw_decode(r.stdout[i:]);root=obj if 'resultData' in obj else obj.get('data',{})
   if 'resultData' in root:
    result=root['resultData']
    if result.get('error'):raise RuntimeError('Label setup failed at '+str(result.get('lastNodeExecuted'))+'; inspect credential permissions')
    return result.get('runData',{})
  except (ValueError,AttributeError):pass
 raise RuntimeError('No parsed label execution; inspect before retry')
runs=execute(setup['id'])
def outputs(name):return [item['json'] for run in runs.get(name,[]) for branch in run.get('data',{}).get('main',[]) for item in (branch or [])]
labels=outputs('List Labels')[0].get('labels',[])+outputs('Create Label')
ids={x['name']:x['id'] for x in labels if x.get('name') in ['Job-personal','Job-personal-reply-got']};assert len(ids)==2
backup='/root/qb-automate-backups/before-job-labels-'+datetime.datetime.now(datetime.timezone.utc).strftime('%Y%m%dT%H%M%SZ')+'.json'
with os.fdopen(os.open(backup,os.O_WRONLY|os.O_CREAT|os.O_EXCL,0o600),'w') as f:json.dump(w,f)
label=http('Label Job Application',"={{ '"+base+"/threads/'+encodeURIComponent($('Gmail - Send Email').item.json.threadId)+'/modify' }}",'POST',{'addLabelIds':[ids['Job-personal']]})
label['onError']='continueRegularOutput';w['nodes'].append(label);w['connections']['Save Sent Email']=edge(label['name'])
saved=api('workflows/'+w['id'],'PUT',{k:w[k] for k in ['name','nodes','connections','settings']})
if w['active']:api('workflows/'+w['id']+'/activate','POST',{'versionId':saved['versionId']})
pgcred=next(n['credentials'] for n in w['nodes'] if n['name']=='Claim Approved Email')
schedule=node('Every Five Minutes','scheduleTrigger',{'rule':{'interval':[{'field':'minutes','minutesInterval':5}]}},version=1.2)
get=node('Tracked Applications','postgres',{'operation':'executeQuery','query':"SELECT id,gmail_thread_id,gmail_message_id FROM outreach_emails WHERE status='sent' AND gmail_thread_id IS NOT NULL ORDER BY reply_checked_at NULLS FIRST,id LIMIT 25;",'options':{}},pgcred,2.6)
fetch=http('Read Application Thread',"={{ '"+base+"/threads/'+encodeURIComponent($json.gmail_thread_id)+'?format=metadata&metadataHeaders=From&metadataHeaders=Auto-Submitted&metadataHeaders=Content-Type' }}")
detect=node('Detect Employer Reply','code',{'mode':'runOnceForEachItem','jsCode':"""const tracked=$('Tracked Applications').item.json;
const messages=$json.messages||[];
const sent=messages.find(m=>m.id===tracked.gmail_message_id);
if(!sent)throw new Error('Original sent application missing');
const header=(m,name)=>String((m.payload?.headers||[]).find(h=>h.name.toLowerCase()===name.toLowerCase())?.value||'');
const address=value=>(value.match(/<([^>]+)>/)?.[1]||value).trim().toLowerCase();
const self=address(header(sent,'From'));
const replies=messages.filter(m=>Number(m.internalDate)>Number(sent.internalDate)&&!(m.labelIds||[]).includes('SENT')&&!(m.labelIds||[]).includes('DRAFT')&&address(header(m,'From'))!==self&&!/mailer-daemon|postmaster/i.test(header(m,'From'))&&!/auto-generated|auto-replied/i.test(header(m,'Auto-Submitted'))&&!/multipart\/report/i.test(header(m,'Content-Type')));
return {json:{id:tracked.id,thread_id:$json.id,has_reply:replies.length>0}};"""})
record=node('Record Reply Check','postgres',{'operation':'executeQuery','query':'UPDATE outreach_emails SET reply_checked_at=now(),reply_received_at=CASE WHEN $2::boolean THEN COALESCE(reply_received_at,now()) ELSE reply_received_at END WHERE id=$1::bigint RETURNING id;','options':{'queryReplacement':"={{ [$json.id,$json.has_reply] }}"}},pgcred,2.6)
prepare=node('Prepare Thread Labels','code',{'mode':'runOnceForEachItem','jsCode':"const x=$('Detect Employer Reply').item.json;return {json:{thread_id:x.thread_id,labels:x.has_reply?"+json.dumps(list(ids.values()))+":"+json.dumps([ids['Job-personal']])+"}};"})
apply=http('Apply Job Labels',"={{ '"+base+"/threads/'+encodeURIComponent($json.thread_id)+'/modify' }}",'POST');apply['parameters'].update({'sendBody':True,'specifyBody':'json','jsonBody':'={{ JSON.stringify({addLabelIds:$json.labels}) }}'})
nodes=[schedule,get,fetch,detect,record,prepare,apply];connections={a['name']:edge(b['name']) for a,b in zip(nodes,nodes[1:])}
pg=json.loads(subprocess.check_output(['docker','inspect','n8n-postgres-1']))[0];env=dict(v.split('=',1) for v in pg['Config']['Env'] if '=' in v)
subprocess.run(['docker','exec','n8n-postgres-1','psql','-U',env.get('POSTGRES_USER','postgres'),'-d','rezzen_ai','-v','ON_ERROR_STOP=1','-c','ALTER TABLE outreach_emails ADD COLUMN IF NOT EXISTS reply_checked_at timestamptz, ADD COLUMN IF NOT EXISTS reply_received_at timestamptz;'],capture_output=True,check=True)
monitor=api('workflows','POST',{'name':'Personal Lead Engine - Application Reply Labels','nodes':nodes,'connections':connections,'settings':{'executionOrder':'v1','saveDataSuccessExecution':'none','saveDataErrorExecution':'none'}})
api('workflows/'+monitor['id']+'/activate','POST',{'versionId':monitor['versionId']})
print(json.dumps({'labels_ready':sorted(ids),'sender_labeling_published':True,'reply_monitor':monitor['id'],'monitor_active':True,'emails_sent':0,'backup':backup}))
PY
