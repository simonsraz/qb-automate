#!/bin/sh
python3 /dev/fd/3 3<<'PY'
import json,sys,subprocess,urllib.request,urllib.error,datetime,os
p=json.load(sys.stdin)
pg=json.loads(subprocess.check_output(['docker','inspect','n8n-postgres-1']))[0]
env=dict(v.split('=',1) for v in pg['Config']['Env'] if '=' in v)
def sql(query):
 r=subprocess.run(['docker','exec','n8n-postgres-1','psql','-U',env.get('POSTGRES_USER','postgres'),'-d','universal_lead_engine','-v','ON_ERROR_STOP=1','-At','-c',query],capture_output=True,text=True,check=True)
 return r.stdout
c=json.loads(subprocess.check_output(['docker','inspect','n8n-n8n-1']))[0]
ip=next(v['IPAddress'] for v in c['NetworkSettings']['Networks'].values() if v.get('IPAddress'))
def api(path,method='GET',body=None):
 req=urllib.request.Request('http://'+ip+':5678/api/v1/'+path,method=method,data=json.dumps(body).encode() if body is not None else None,headers={'X-N8N-API-KEY':p['key'],'Content-Type':'application/json'})
 with urllib.request.urlopen(req,timeout=60) as r:return json.load(r)
names=['Addakhanaa','Pachfhoron Hotel & Restaurant','Ahar Poli']
def quote(s):return "'"+s.replace("'","''")+"'"
values=','.join('(1,'+quote(''.join(c for c in name.lower() if c.isalnum()))+','+quote(name)+')' for name in names)
sql("""CREATE TABLE IF NOT EXISTS public.lead_business_exclusions (
 business_id bigint NOT NULL REFERENCES public.business_profiles(id),
 match_key text NOT NULL, business_name text NOT NULL,
 reason text NOT NULL DEFAULT 'user_requested',
 created_at timestamptz NOT NULL DEFAULT now(),
 PRIMARY KEY (business_id,match_key)
);
INSERT INTO public.lead_business_exclusions(business_id,match_key,business_name) VALUES """+values+""" ON CONFLICT(business_id,match_key) DO NOTHING;""")
items=[('tIi7dicQQMSs4ezx','Read Business Leads'),('pYo1jwk45ZxPPrH9','Select Consented Lead'),('dc7k6pisKuOZ2OLB','Check Existing Prospects')]
stamp=datetime.datetime.now(datetime.timezone.utc).strftime('%Y%m%dT%H%M%SZ')
directory='/root/qb-automate-backups';os.makedirs(directory,mode=0o700,exist_ok=True)
updated=[]
for id,node_name in items:
 w=api('workflows/'+id)
 assert 'GI-YT' not in w['name'].upper()
 target=next(n for n in w['nodes'] if n['name']==node_name)
 query=target['parameters']['query']
 if 'lead_business_exclusions' in query:
  updated.append({'id':id,'already_configured':True});continue
 path=directory+'/before-lead-exclusion-'+id+'-'+stamp+'.json'
 with os.fdopen(os.open(path,os.O_WRONLY|os.O_CREAT|os.O_EXCL,0o600),'w') as f:json.dump(w,f)
 guard="NOT EXISTS (SELECT 1 FROM public.lead_business_exclusions ignored WHERE ignored.business_id=p.business_id AND ignored.match_key=regexp_replace(lower(p.name),'[^[:alnum:]]','','g'))"
 if node_name=='Read Business Leads':
  needle="WHERE p.business_id=1 AND p.source <> 'manual_test'"
  assert query.count(needle)==1
  query=query.replace(needle,needle+' AND '+guard)
 elif node_name=='Select Consented Lead':
  needle='WHERE $2::boolean'
  assert query.count(needle)==1
  query=query.replace(needle,needle+' AND '+guard)
 else:
  needle=' AS duplicate,'
  assert query.count(needle)==1
  query=query.replace(needle," OR EXISTS (SELECT 1 FROM public.lead_business_exclusions ignored WHERE ignored.business_id=(j->>'business_id')::bigint AND ignored.match_key=regexp_replace(lower(r->>'name'),'[^[:alnum:]]','','g'))"+needle)
 # Parse/type-check the modified statement in a read-only transaction, without running discovery/sending.
 if node_name=='Read Business Leads':sql('BEGIN READ ONLY; PREPARE ignore_query AS '+query+' DEALLOCATE ignore_query; ROLLBACK;')
 elif node_name=='Check Existing Prospects':sql('BEGIN READ ONLY; PREPARE ignore_query(jsonb) AS '+query+' DEALLOCATE ignore_query; ROLLBACK;')
 else:sql('BEGIN READ ONLY; PREPARE ignore_query(bigint,boolean,boolean,text) AS '+query+' DEALLOCATE ignore_query; ROLLBACK;')
 target['parameters']['query']=query
 saved=api('workflows/'+id,'PUT',{k:w[k] for k in ['name','nodes','connections','settings']})
 if w['active']:api('workflows/'+id+'/activate','POST',{'versionId':saved['versionId']})
 check=api('workflows/'+id)
 assert check['active']==w['active']
 assert 'lead_business_exclusions' in next(n for n in check['nodes'] if n['name']==node_name)['parameters']['query']
 updated.append({'id':id,'name':w['name'],'active':check['active'],'backup':path})
print(json.dumps({'updated':updated,'ignored_existing':json.loads(sql("""SELECT COALESCE(jsonb_agg(jsonb_build_object('id',p.id,'name',p.name)),'[]'::jsonb) FROM prospects p JOIN lead_business_exclusions x ON x.business_id=p.business_id AND x.match_key=regexp_replace(lower(p.name),'[^[:alnum:]]','','g') WHERE p.business_id=1;""")),'requested_names':names,'messages_sent':0}))
PY
