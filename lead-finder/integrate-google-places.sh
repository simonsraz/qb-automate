#!/bin/sh
python3 /dev/fd/3 3<<'PY'
import json,sys,subprocess,urllib.request,urllib.error,os,datetime,re
p=json.load(sys.stdin)
c=json.loads(subprocess.check_output(['docker','inspect','n8n-n8n-1']))[0]
ip=next(v['IPAddress'] for v in c['NetworkSettings']['Networks'].values() if v.get('IPAddress'))
def api(path,method='GET',body=None):
 request=urllib.request.Request('http://'+ip+':5678/api/v1/'+path,method=method,data=json.dumps(body).encode() if body is not None else None,headers={'X-N8N-API-KEY':p['key'],'Content-Type':'application/json'})
 with urllib.request.urlopen(request,timeout=30) as response:return json.load(response)
path='workflows/dc7k6pisKuOZ2OLB'
try:
 w=api(path)
 nodes={n['name']:n for n in w['nodes']}
 old=nodes.get('Serper Discovery')
 if not old:raise RuntimeError('Expected original search node; integration may already be installed')
 settings=nodes['Settings']['parameters']['jsCode']
 assert 'google_maps:true' in settings and 'google_search:false' in settings
 settings,count=re.subn(r'(max_pages_per_query\s*:\s*)3\b',r'\g<1>1',settings)
 assert count==1
 # One Google Text Search page per keyword/district. Never fake Google pagination.
 settings='// Google Places provider: one page of up to 20 results per query.\n// daily_credit_limit remains a conservative legacy search-budget guard, not Google billing.\n'+settings
 normal=nodes['Normalize Data']['parameters']['jsCode']
 assert 'const data=$input.first().json;' in normal
 adapter="""const google=$input.first().json;
if(google.error || (google.places!==undefined && !Array.isArray(google.places)))throw Error('Invalid Google Places response');
const data={places:(google.places||[]).filter(p=>p.businessStatus!=='CLOSED_PERMANENTLY').map(p=>({placeId:p.id,title:p.displayName?.text,type:String(p.primaryType||'').replace(/_/g,' '),address:p.formattedAddress,phoneNumber:p.internationalPhoneNumber,website:p.websiteUri})),searchParameters:{page:cfg.page}};"""
 normal=normal.replace('const data=$input.first().json;',adapter).replace('Serper response error','Google Places response error').replace('Invalid Serper response','Invalid Google Places response')
 directory='/root/qb-automate-backups';os.makedirs(directory,mode=0o700,exist_ok=True)
 filename=directory+'/before-google-places-'+datetime.datetime.now(datetime.timezone.utc).strftime('%Y%m%dT%H%M%SZ')+'.json'
 with os.fdopen(os.open(filename,os.O_WRONLY|os.O_CREAT|os.O_EXCL,0o600),'w') as f:json.dump(w,f)
 credential=api('credentials','POST',{'name':'Google Places - Quick Business Software','type':'httpHeaderAuth','data':{'name':'X-Goog-Api-Key','value':p['google_key']}})
 old['name']='Google Places Discovery'
 old['parameters']={'method':'POST','url':'https://places.googleapis.com/v1/places:searchText','authentication':'genericCredentialType','genericAuthType':'httpHeaderAuth','sendHeaders':True,'headerParameters':{'parameters':[{'name':'X-Goog-FieldMask','value':'places.id,places.displayName,places.formattedAddress,places.internationalPhoneNumber,places.websiteUri,places.businessStatus,places.primaryType'}]},'sendBody':True,'specifyBody':'json','jsonBody':"={{ JSON.stringify({textQuery:$json.query,regionCode:$json.country_code,languageCode:$json.language,pageSize:20}) }}",'options':{'timeout':30000}}
 old['credentials']={'httpHeaderAuth':{'id':credential['id'],'name':credential['name']}}
 nodes['Settings']['parameters']['jsCode']=settings
 nodes['Normalize Data']['parameters']['jsCode']=normal
 for n in w['nodes']:
  for k,v in list(n.get('parameters',{}).items()):
   if isinstance(v,str):n['parameters'][k]=v.replace("$('Serper Discovery')","$('Google Places Discovery')")
 w['connections']['Google Places Discovery']=w['connections'].pop('Serper Discovery')
 for value in w['connections'].values():
  for branches in value.values():
   for branch in branches:
    for edge in branch:
     if edge['node']=='Serper Discovery':edge['node']='Google Places Discovery'
 # Existing Serper continuation pages cannot be resumed with Google's first-page API.
 # Close only unfinished continuation rows; fresh queued searches are untouched.
 pg=json.loads(subprocess.check_output(['docker','inspect','n8n-postgres-1']))[0]
 env=dict(v.split('=',1) for v in pg['Config']['Env'] if '=' in v)
 migration="UPDATE lead_search_queue_v7 SET page=1,seen_hashes='{}',completed_at=now(),next_at=now()+interval '30 days',last_reason='provider_changed_to_google_places' WHERE business_id=1 AND scope='live' AND source='maps' AND page>1 AND (lease_until IS NULL OR lease_until<now());"
 result=subprocess.run(['docker','exec','n8n-postgres-1','psql','-U',env.get('POSTGRES_USER','postgres'),'-d','universal_lead_engine','-v','ON_ERROR_STOP=1','-At','-c',migration],capture_output=True,text=True)
 if result.returncode:raise RuntimeError('Queue migration failed')
 saved=api(path,'PUT',{k:w[k] for k in ['name','nodes','connections','settings']})
 api(path+'/activate','POST',{'versionId':saved['versionId']})
 check=api(path)
 print(json.dumps({'status':'published','active':check['active'],'published_version_matches':check.get('activeVersionId')==check['versionId'],'backup':filename,'credential_id':credential['id'],'queue_update':result.stdout.strip(),'daily_search_limit':5,'results_per_search':20,'pages_per_query':1}))
except urllib.error.HTTPError as error:
 print(json.dumps({'http_status':error.code,'step_failed':True}))
 raise SystemExit(1)
PY
