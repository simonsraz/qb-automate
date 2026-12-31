#!/bin/sh
python3 /dev/fd/3 3<<'PY'
import json,sys,subprocess,urllib.request,urllib.error,base64,datetime,os,uuid,hashlib,time,html,re
p=json.loads(base64.b64decode(sys.stdin.read()))
c=json.loads(subprocess.check_output(['docker','inspect','n8n-n8n-1']))[0]
ip=next(v['IPAddress'] for v in c['NetworkSettings']['Networks'].values() if v.get('IPAddress'))
base='http://'+ip+':5678'
def api(path,method='GET',body=None):
 req=urllib.request.Request(base+'/api/v1/'+path,method=method,data=json.dumps(body).encode() if body is not None else None,headers={'X-N8N-API-KEY':p['key'],'Content-Type':'application/json'})
 try:
  with urllib.request.urlopen(req,timeout=60) as r:return json.load(r)
 except urllib.error.HTTPError as error:
  raise RuntimeError('API '+str(error.code)+' '+error.read().decode().replace(p['key'],'[REDACTED]')[:400]) from None
pg=json.loads(subprocess.check_output(['docker','inspect','n8n-postgres-1']))[0]
env=dict(v.split('=',1) for v in pg['Config']['Env'] if '=' in v)
def sql(q):
 r=subprocess.run(['docker','exec','n8n-postgres-1','psql','-U',env.get('POSTGRES_USER','postgres'),'-d',env.get('POSTGRES_DB',env.get('POSTGRES_USER','postgres')),'-At','-c',q],capture_output=True,text=True,check=True)
 return r.stdout
cfg=p['config'];old='NE25RxMP4Rc';new='5n_vvwSCzWY'
image=base64.b64decode(p['image'])
if not image.startswith(bytes.fromhex('ffd8')) or len(image)>5*1024*1024:raise RuntimeError('Expected JPEG below 5MB')
targets=[json.loads(s) for s in sql("SELECT json_build_object('id',id,'active',active) FROM workflow_entity WHERE nodes::text LIKE '%NE25RxMP4Rc%';").splitlines()]
if not targets:raise RuntimeError('No old references remain; inspect before rerunning')
directory='/root/qb-automate-backups';os.makedirs(directory,mode=0o700,exist_ok=True)
stamp=datetime.datetime.now(datetime.timezone.utc).strftime('%Y%m%dT%H%M%SZ')
def backup(w):
 path=directory+'/before-video-card-'+w['id']+'-'+stamp+'.json'
 with os.fdopen(os.open(path,os.O_WRONLY|os.O_CREAT|os.O_EXCL,0o600),'w') as f:json.dump(w,f)
 return path
originals=[api('workflows/'+x['id']) for x in targets]
backups=[backup(w) for w in originals]
for w in originals:
 sender=next(n for n in w['nodes'] if n['name']=='Send text message')
 if sender['parameters'].get('text')!='={{ $json.reply }}':raise RuntimeError('Unexpected sender expression; review before changing')
def replace(v):
 if isinstance(v,dict):return {k:replace(x) for k,x in v.items()}
 if isinstance(v,list):return [replace(x) for x in v]
 if isinstance(v,str):return v.replace(old,new)
 return v
def node(name,kind,params,version=1,x=0,y=0):
 return {'id':str(uuid.uuid4()),'name':name,'type':'n8n-nodes-base.'+kind,'typeVersion':version,'position':[x,y],'parameters':params}
def edge(target):return {'main':[[{'node':target,'type':'main','index':0}]]}
existing_asset=sql("SELECT id FROM workflow_entity WHERE name='Quick Business - Overview Video Card';").strip()
if existing_asset:raise RuntimeError('Card asset workflow already exists; review before redeploying')
esc=html.escape
card='<!doctype html><html lang="bn"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1"><title>'+esc(cfg['title'])+'</title><meta name="description" content="'+esc(cfg['description'])+'"><meta property="og:title" content="'+esc(cfg['title'])+'"><meta property="og:description" content="'+esc(cfg['description'])+'"><meta property="og:image" content="'+esc(cfg['thumbnailUrl'])+'"><meta property="og:url" content="'+esc(cfg['cardUrl'])+'"><meta property="og:type" content="website"><style>body{margin:0;padding:32px;background:#f0f4fa;font-family:system-ui,sans-serif;color:#17233b}main{max-width:850px;margin:20px auto;background:white;border-radius:20px;overflow:hidden;box-shadow:0 12px 45px #142a4a18}img{width:100%;display:block}.copy{padding:28px}h1{font-size:26px}p{line-height:1.8;color:#52637c}a{color:#116856}.button{display:inline-block;background:#116856;color:white;padding:14px 22px;border-radius:9px;text-decoration:none}</style></head><body><main><a target="_blank" rel="noopener" href="'+esc(cfg['videoUrl'])+'"><img src="'+esc(cfg['thumbnailUrl'])+'" alt="'+esc(cfg['title'])+'"></a><div class="copy"><h1>'+esc(cfg['title'])+'</h1><p>'+esc(cfg['description'])+'</p><a class="button" target="_blank" rel="noopener" href="'+esc(cfg['videoUrl'])+'">YouTube-এ ভিডিও দেখুন</a><p><a target="_blank" rel="noopener" href="'+esc(cfg['videoUrl'])+'">'+esc(cfg['videoUrl'])+'</a></p></div></main></body></html>'
web=node('Overview Card','webhook',{'httpMethod':'GET','path':'quick-business-overview','responseMode':'responseNode','options':{}},2)
web['webhookId']=str(uuid.uuid4())
thumb=node('Overview Thumbnail','webhook',{'httpMethod':'GET','path':'quick-business-overview-thumbnail','responseMode':'responseNode','options':{}},2,0,240)
thumb['webhookId']=str(uuid.uuid4())
image_code='return [{json:{},binary:{data:{data:'+json.dumps(p['image'])+',mimeType:"image/jpeg",fileName:"quick-business-overview.jpg",fileExtension:"jpg"}}}];'
nodes=[web,thumb,node('Return Card','respondToWebhook',{'respondWith':'text','responseBody':card,'options':{'responseHeaders':{'entries':[{'name':'Content-Type','value':'text/html; charset=utf-8'},{'name':'Cache-Control','value':'public, max-age=3600'}]}}},1.4,300,0),node('Load Thumbnail','code',{'jsCode':image_code},2,260,240),node('Return Thumbnail','respondToWebhook',{'respondWith':'binary','responseDataSource':'set','inputFieldName':'data','options':{'responseHeaders':{'entries':[{'name':'Content-Type','value':'image/jpeg'},{'name':'Cache-Control','value':'public, max-age=86400'},{'name':'X-Content-Type-Options','value':'nosniff'}]}}},1.4,520,240)]
asset=api('workflows','POST',{'name':'Quick Business - Overview Video Card','nodes':nodes,'connections':{'Overview Card':edge('Return Card'),'Overview Thumbnail':edge('Load Thumbnail'),'Load Thumbnail':edge('Return Thumbnail')},'settings':{'executionOrder':'v1','saveDataSuccessExecution':'none','saveDataErrorExecution':'none','saveExecutionProgress':False}})
api('workflows/'+asset['id']+'/activate','POST',{'versionId':asset['versionId']})
time.sleep(2)
with urllib.request.urlopen(base+'/webhook/quick-business-overview-thumbnail',timeout=60) as r:
 served=r.read()
 if hashlib.sha256(served).digest()!=hashlib.sha256(image).digest():raise RuntimeError('Thumbnail bytes mismatch')
title=json.dumps(cfg['title']);description=json.dumps(cfg['description'])
caption="={{ (() => { const reply=String($json.reply || ''); if (!reply.includes('5n_vvwSCzWY')) return reply; return '*'+ "+title+" +'*\\n'+ "+description+" +'\\n\\n'+reply; })() }}"
operation="={{ String($json.reply || '').includes('5n_vvwSCzWY') ? 'sendImage' : 'sendText' }}"
changed=[]
for original in originals:
 w=replace(original)
 sender=next(n for n in w['nodes'] if n['name']=='Send text message')
 sender['parameters'].update({'operation':operation,'imageUrl':cfg['thumbnailUrl'],'text':caption})
 knowledge=next((n for n in w['nodes'] if n['name']=='Business Knowledge'),None)
 if knowledge:
  code=knowledge['parameters']['jsCode']
  pattern=r'(overview_video:\s*"https://youtu.be/5n_vvwSCzWY",)'
  additions=chr(10)+'    overview_title: '+json.dumps(cfg['title'])+','+chr(10)+'    overview_description: '+json.dumps(cfg['description'])+','+chr(10)+'    overview_thumbnail: '+json.dumps(cfg['thumbnailUrl'])+','
  code,count=re.subn(pattern,lambda m:m.group(1)+additions,code)
  if count!=1:raise RuntimeError('Unexpected knowledge layout')
  knowledge['parameters']['jsCode']=code
 body={k:w[k] for k in ['name','nodes','connections','settings']}
 saved=api('workflows/'+w['id'],'PUT',body)
 if original['active']:api('workflows/'+w['id']+'/activate','POST',{'versionId':saved['versionId']})
 check=api('workflows/'+w['id'])
 if check['active']!=original['active']:raise RuntimeError('Activation state changed unexpectedly')
 if old in json.dumps(check['nodes']):raise RuntimeError('Old video remains')
 if original['active'] and check.get('activeVersionId')!=check['versionId']:raise RuntimeError('Published version mismatch')
 changed.append({'id':w['id'],'name':w['name'],'active':check['active'],'video_card_configured':True})
remaining=sql("SELECT count(*) FROM workflow_entity WHERE nodes::text LIKE '%NE25RxMP4Rc%';").strip()
print(json.dumps({'updated':changed,'old_reference_workflows_remaining':remaining,'card_workflow_id':asset['id'],'card_url':cfg['cardUrl'],'thumbnail_url':cfg['thumbnailUrl'],'video_url':cfg['videoUrl'],'image_sha256':hashlib.sha256(image).hexdigest(),'backups':backups,'messages_sent':0},ensure_ascii=True))
PY
