#!/bin/sh
python3 /dev/fd/3 3<<'PY'
import json,sys,base64,subprocess,urllib.request,datetime,os
p=json.loads(base64.b64decode(sys.stdin.read()))
c=json.loads(subprocess.check_output(['docker','inspect','n8n-n8n-1']))[0];ip=next(v['IPAddress'] for v in c['NetworkSettings']['Networks'].values() if v.get('IPAddress'))
def api(path,method='GET',body=None):
 req=urllib.request.Request('http://'+ip+':5678/api/v1/'+path,method=method,data=json.dumps(body).encode() if body is not None else None,headers={'X-N8N-API-KEY':p['key'],'Content-Type':'application/json'})
 with urllib.request.urlopen(req,timeout=60) as r:return json.load(r)
w=api('workflows/KrtoWatwcGhceAEq')
backup='/root/qb-automate-backups/before-prospeo-domain-'+datetime.datetime.now(datetime.timezone.utc).strftime('%Y%m%dT%H%M%SZ')+'.json'
with os.fdopen(os.open(backup,os.O_WRONLY|os.O_CREAT|os.O_EXCL,0o600),'w') as f:json.dump(w,f)
def n(name):return next(x for x in w['nodes'] if x['name']==name)
search=n('Search Prospeo Recruiters');search['parameters']['jsonBody']=r"""={{ JSON.stringify({page:1,filters:{company:{websites:{include:[String($json.company_website).split('://').pop().split('/')[0].split('www.').pop()]}},person_job_title:{include:['recruiter','talent acquisition'],match_mode:'CONTAINS'}}}) }}"""
search['parameters']['options']['response']={'response':{'neverError':True}}
prepare=next((x for x in w['nodes'] if x['name']=='Prepare Prospeo Search Payload'),None)
if prepare is None:
 prepare={'id':__import__('uuid').uuid4().hex,'name':'Prepare Prospeo Search Payload','type':'n8n-nodes-base.code','typeVersion':2,'position':[0,0],'parameters':{'mode':'runOnceForEachItem','jsCode':"const domain=String($json.company_website||'').split('://').pop().split('/')[0].replace(/^www[.]/,'');return {json:{...$json,prospeo_payload:{page:1,filters:{company:{websites:{include:[domain]}},person_job_title:{include:['recruiter','talent acquisition'],match_mode:'CONTAINS'}}}}};"}}
 w['nodes'].append(prepare)
w['connections']['Claim Prospeo Fallback']={'main':[[{'node':prepare['name'],'type':'main','index':0}]]}
w['connections'][prepare['name']]={'main':[[{'node':'Search Prospeo Recruiters','type':'main','index':0}]]}
search['parameters']['jsonBody']='={{ JSON.stringify($json.prospeo_payload) }}'
revealprep=next((x for x in w['nodes'] if x['name']=='Prepare Prospeo Reveal Payload'),None)
if revealprep is None:
 revealprep={'id':__import__('uuid').uuid4().hex,'name':'Prepare Prospeo Reveal Payload','type':'n8n-nodes-base.code','typeVersion':2,'position':[0,0],'parameters':{'mode':'runOnceForEachItem','jsCode':"return {json:{...$json,prospeo_reveal:{only_verified_email:true,enrich_mobile:false,data:{person_id:$json.person_id}}}};"}}
 w['nodes'].append(revealprep)
w['connections']['Recruiter Found?']['main'][0]=[{'node':revealprep['name'],'type':'main','index':0}]
w['connections'][revealprep['name']]={'main':[[{'node':'Reveal Verified Email','type':'main','index':0}]]}
n('Reveal Verified Email')['parameters']['jsonBody']='={{ JSON.stringify($json.prospeo_reveal) }}'
pick=n('Select Company Recruiter');pick['parameters']['jsCode']=pick['parameters']['jsCode'].replace("$json.error?'provider_error':'not_found'","$json.error?('provider_error_'+String($json.error_code||'unknown').replace(/[^A-Z0-9_]/gi,'').slice(0,80)):'not_found'")
def save():
 saved=api('workflows/'+w['id'],'PUT',{k:w[k] for k in ['name','nodes','connections','settings']});api('workflows/'+w['id']+'/activate','POST',{'versionId':saved['versionId']})
save()
# A single retry is explicitly scoped to the failed request. This does not
# reset normal per-job credit reservations or add an automatic retry loop.
claim=n('Claim Prospeo Fallback');original=claim['parameters']['query']
claim['parameters']['query']="""WITH c AS(SELECT a.job_id FROM personal_prospeo_attempts a JOIN job_opportunities j ON j.id=a.job_id WHERE a.status IN('provider_error','provider_error_unknown') AND NULLIF(trim(j.contact_email),'') IS NULL ORDER BY a.created_at DESC LIMIT 1 FOR UPDATE OF a SKIP LOCKED), updated AS(UPDATE personal_prospeo_attempts a SET status='corrected_retry' FROM c WHERE a.job_id=c.job_id RETURNING a.job_id) SELECT j.id,j.company,j.company_website FROM job_opportunities j JOIN updated u ON j.id=u.job_id;"""
try:
 save()
 r=subprocess.run(['docker','exec','-e','N8N_RUNNERS_ENABLED=false','-e','N8N_RUNNERS_BROKER_PORT=5689','n8n-n8n-1','n8n','execute','--id='+w['id'],'--rawOutput'],capture_output=True,text=True,timeout=240)
 decoder=json.JSONDecoder()
 for i,ch in enumerate(r.stdout):
  if ch!='{':continue
  try:
   obj,_=decoder.raw_decode(r.stdout[i:]);root=obj if 'resultData' in obj else obj.get('data',{})
   if 'resultData' not in root:continue
   d=root['resultData'];rd=d.get('runData',{});items=rd.get('Search Prospeo Recruiters',[{}])[-1].get('data',{}).get('main',[[{}]])[0];response=items[0].get('json',{}) if items else {}; reveal=rd.get('Reveal Verified Email',[{}])[-1].get('data',{}).get('main',[[{}]])[0]; reveal=reveal[0].get('json',{}) if reveal else {}
   print(json.dumps({'workflow_error':bool(d.get('error')),'last_node':d.get('lastNodeExecuted'),'provider_error_code':response.get('error_code'),'error_type':type(response.get('error')).__name__,'error_safe':__import__('re').sub(r'[A-Za-z0-9_=-]{20,}','[redacted]',str(response.get('error','')))[:200],'response_keys':list(response.keys()),'error_keys':list(response.get('error',{}).keys()) if isinstance(response.get('error'),dict) else [],'error_codes':__import__('re').findall(r'[A-Z][A-Z_]{4,}',str(response.get('error','')))[:12],'search_results':len(response.get('results',[])),'reveal_error':bool(reveal.get('error')),'reveal_error_code':reveal.get('error_code'),'reveal_response_keys':list(reveal.keys()),'retry_once':True}));break
  except (ValueError,AttributeError):pass
finally:
 claim['parameters']['query']=original;save()
print(json.dumps({'domain_format_fixed':True,'normal_claim_restored':True,'backup':backup}))
PY
