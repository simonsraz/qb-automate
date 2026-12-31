#!/bin/sh
python3 /dev/fd/3 3<<'PY'
import json,sys,base64,subprocess,urllib.request,uuid,datetime,os,copy
p=json.loads(base64.b64decode(sys.stdin.read()))
c=json.loads(subprocess.check_output(['docker','inspect','n8n-n8n-1']))[0];ip=next(v['IPAddress'] for v in c['Config'].get('unused',[]) if False) if False else next(v['IPAddress'] for v in c['NetworkSettings']['Networks'].values() if v.get('IPAddress'))
def api(path,method='GET',body=None):
 req=urllib.request.Request('http://'+ip+':5678/api/v1/'+path,method=method,data=json.dumps(body).encode() if body is not None else None,headers={'X-N8N-API-KEY':p['key'],'Content-Type':'application/json'})
 with urllib.request.urlopen(req,timeout=60) as r:return json.load(r)
w=api('workflows/267tuU6TqoURYodO')
def node(name):return next(n for n in w['nodes'] if n['name']==name)
assert not w['active'] and 'WHERE id = 431' in node('Get Qualified Jobs')['parameters']['query']
backup='/root/qb-automate-backups/before-personal-contact-queue-'+datetime.datetime.now(datetime.timezone.utc).strftime('%Y%m%dT%H%M%SZ')+'.json'
with os.fdopen(os.open(backup,os.O_WRONLY|os.O_CREAT|os.O_EXCL,0o600),'w') as f:json.dump(w,f)
query="""WITH candidate AS (
 SELECT id FROM job_opportunities
 WHERE ai_status='analyzed' AND ai_score>=75
 AND ai_reason LIKE '% | Location eligibility: potentially_eligible'
 AND ai_reason NOT LIKE '%Manual application required%'
 AND ai_reason NOT LIKE '%Budget requires manual review%'
 AND published_at>=now()-interval '30 days'
 AND COALESCE(contact_status,'pending') IN ('pending','retry_required')
 AND (contact_next_retry_at IS NULL OR contact_next_retry_at<=now())
 AND (contact_processing_at IS NULL OR contact_processing_at<now()-interval '30 minutes')
 AND COALESCE(contact_retry_count,0)<3
 ORDER BY ai_score DESC,id LIMIT 1 FOR UPDATE SKIP LOCKED
)
UPDATE job_opportunities j SET contact_processing_at=now(),contact_processing_token=gen_random_uuid()::text
FROM candidate c WHERE j.id=c.id RETURNING j.*;"""
node('Get Qualified Jobs')['parameters']['query']=query
def target(name):return {'node':name,'type':'main','index':0}
w['connections']['Original Job URL Valid?']['main']=[[target('Fetch Original Job Page')],[target('Prepare Company Search')]]
w['connections']['Original Job Page Available?']['main']=[[target('Prepare Company Search')],[target('Prepare Company Search')]]
w['connections']['Fetch Original Job Page']['main'][1]=[target('Prepare Company Search')]
fetch=copy.deepcopy(node('Fetch Company Website'));fetch['id']=str(uuid.uuid4());fetch['name']='Fetch Validated Website Redirect';fetch['parameters']['url']='={{ $json.validated_redirect_url }}';w['nodes'].append(fetch)
w['connections']['Validate Redirect Public URL']={'main':[[target(fetch['name'])]]}
w['connections'][fetch['name']]={'main':[[target('Verify Website & Extract Contact Links')]]}
# Metadata-only Gmail monitors must not be mistaken for permission to email an
# employer. Only verified recruitment contacts may reach the application queue.
pg=json.loads(subprocess.check_output(['docker','inspect','n8n-postgres-1']))[0];env=dict(v.split('=',1) for v in pg['Config']['Env'] if '=' in v)
def sql(q):return subprocess.check_output(['docker','exec','n8n-postgres-1','psql','-U',env.get('POSTGRES_USER','postgres'),'-d','rezzen_ai','-v','ON_ERROR_STOP=1','-At','-c',q],text=True)
sql('BEGIN;PREPARE claim_job AS '+query+'EXECUTE claim_job;ROLLBACK;')
sources=[n['parameters']['jsCode'] for n in w['nodes'] if n['type']=='n8n-nodes-base.code']
subprocess.run(['docker','exec','n8n-n8n-1','node','-e','for(const s of '+json.dumps(sources)+')new Function(s);'],capture_output=True,check=True)
saved=api('workflows/'+w['id'],'PUT',{k:w[k] for k in ['name','nodes','connections','settings']})
api('workflows/'+w['id']+'/activate','POST',{'versionId':saved['versionId']})
check=api('workflows/'+w['id']);assert check['active'] and check['activeVersionId']==check['versionId']
print(json.dumps({'contact_queue_active':True,'published':True,'claim_test_rolled_back':True,'disconnected_paths_repaired':True,'emails_sent_by_update':0,'backup':backup}))
PY
