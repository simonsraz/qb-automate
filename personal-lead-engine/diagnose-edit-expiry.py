import pathlib,json,urllib.request,uuid,base64
root=pathlib.Path(__file__).resolve().parent.parent
cfg={}
for line in (root/'lead-finder/.env').read_text().splitlines():
 if '=' in line and not line.startswith('#'):
  k,v=line.split('=',1);cfg[k.strip()]=v.strip().strip('"').strip("'")
base=cfg['N8N_BASE_URL'].rstrip('/')
def api(path,method='GET',body=None):
 req=urllib.request.Request(base+'/api/v1/'+path,method=method,data=json.dumps(body).encode() if body is not None else None,headers={'X-N8N-API-KEY':cfg['N8N_API_KEY'],'Content-Type':'application/json'})
 with urllib.request.urlopen(req,timeout=40) as r:return json.load(r)
def publish(w):
 saved=api('workflows/'+w['id'],'PUT',{k:w[k] for k in ['name','nodes','connections','settings']})
 api('workflows/'+w['id']+'/activate','POST',{'versionId':saved['versionId']})

w=api('workflows/VD7jHIuP2lwoMw5v')
for n in w['nodes']:
 if n['type'].endswith('webhook'):print(json.dumps({'webhook':n['parameters']}))
r=api('executions?workflowId=VD7jHIuP2lwoMw5v&limit=3&includeData=true')
for ex in r.get('data',[]):
 rd=ex.get('data',{}).get('resultData',{}).get('runData',{})
 print(json.dumps({'id':ex['id'],'status':ex['status'],'started':ex.get('startedAt'),'nodes':list(rd)}))
 for name,runs in rd.items():
  for run in runs:
   for branch in run.get('data',{}).get('main',[]):
    for item in branch or []:
     j=item.get('json',{})
     if name=='Validate Draft Edit':print(json.dumps({'validator_sentinel':j.get('email_id')=='0'}))
     if 'result' in j:print(json.dumps({'result':j['result']}))
     if 'headers' in j:print(json.dumps({'body_type':type(j.get('body')).__name__,'body_keys':list(j.get('body',{})) if isinstance(j.get('body'),dict) else [],'origin':j['headers'].get('origin')}))
