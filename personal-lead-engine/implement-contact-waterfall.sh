#!/bin/sh
python3 /dev/fd/3 3<<'PY'
import json,sys,base64,subprocess,urllib.request,uuid,datetime,os,copy
p=json.loads(base64.b64decode(sys.stdin.read()))
c=json.loads(subprocess.check_output(['docker','inspect','n8n-n8n-1']))[0];ip=next(v['IPAddress'] for v in c['NetworkSettings']['Networks'].values() if v.get('IPAddress'))
def api(path,method='GET',body=None):
 req=urllib.request.Request('http://'+ip+':5678/api/v1/'+path,method=method,data=json.dumps(body).encode() if body is not None else None,headers={'X-N8N-API-KEY':p['key'],'Content-Type':'application/json'})
 with urllib.request.urlopen(req,timeout=60) as r:return json.load(r)
w=api('workflows/267tuU6TqoURYodO');draft=api('workflows/BxUyHc5ECTcopH5G');sender=api('workflows/DFwjA5pKyCvZxRSx')
assert not any(n['name']=='Parse Published Job Contact' for n in w['nodes']),'Already configured'
backup='/root/qb-automate-backups/before-contact-waterfall-'+datetime.datetime.now(datetime.timezone.utc).strftime('%Y%m%dT%H%M%SZ')+'.json'
with os.fdopen(os.open(backup,os.O_WRONLY|os.O_CREAT|os.O_EXCL,0o600),'w') as f:json.dump([w,draft,sender],f)
def node(name):return next(n for n in w['nodes'] if n['name']==name)
def add(name,typ,params,cred=None,version=2):
 n={'id':str(uuid.uuid4()),'name':name,'type':'n8n-nodes-base.'+typ,'typeVersion':version,'position':[0,0],'parameters':params}
 if cred:n['credentials']=cred
 w['nodes'].append(n);return n
def target(name):return {'node':name,'type':'main','index':0}
def edge(a,b):w['connections'][a]={'main':[[target(b)]]}
def branch(name,yes,no):w['connections'][name]={'main':[[target(yes)],[target(no)]]}
source=p['parser']
add('Parse Published Job Contact','code',{'mode':'runOnceForEachItem','jsCode':source})
add('Parse Published Page Contact','code',{'mode':'runOnceForEachItem','jsCode':source})
for name in ['Published Contact Found?','Page Contact Found?']:
 add(name,'if',{'conditions':{'options':{'caseSensitive':True,'leftValue':'','typeValidation':'strict','version':2},'conditions':[{'id':str(uuid.uuid4()),'leftValue':'={{ $json.published_contact_found }}','rightValue':'','operator':{'type':'boolean','operation':'true','singleValue':True}}],'combinator':'and'},'options':{}},version=2.2)
save=add('Save Published Contact For Review','postgres',{'operation':'executeQuery','query':"""UPDATE job_opportunities SET contact_email=$2,contact_source_url=$3,contact_source='jd_parsed',contact_status='pending_review',contact_score=$4::integer,verification_status='unverified',contact_kind=$5,contact_evidence=$6,contact_checked_at=now(),contact_processing_at=NULL,contact_processing_token=NULL WHERE id=$1::bigint AND contact_processing_token=$7 RETURNING id,contact_status;""",'options':{'queryReplacement':"={{ [$json.id,$json.contact_email,$json.contact_source_url,$json.contact_score,$json.contact_kind,$json.contact_evidence,$('Get Qualified Jobs').item.json.contact_processing_token] }}"}},node('Save Contact Results')['credentials'],2.6)
edge('Job Claimed?','Parse Published Job Contact');edge('Parse Published Job Contact','Published Contact Found?')
branch('Published Contact Found?','Save Published Contact For Review','Validate Original Job URL')
w['connections']['Original Job Page Available?']['main'][0]=[target('Parse Published Page Contact')]
edge('Parse Published Page Contact','Page Contact Found?');branch('Page Contact Found?','Save Published Contact For Review','Prepare Company Search')
# Every existing finder output passes through the same review state. A page
# match is provenance evidence, not mailbox deliverability verification.
normal=add('Stage Contact Review','code',{'mode':'runOnceForEachItem','jsCode':"const x=$json;return {json:{...x,contact_status:x.contact_email?'pending_review':x.contact_status,verification_status:'unverified'}};"})
for name,conn in list(w['connections'].items()):
 for branches in conn.values():
  for links in branches:
   for link in links:
    if link['node']=='Save Contact Results':link['node']=normal['name']
edge(normal['name'],'Save Contact Results')
q=node('Save Contact Results')['parameters']['query'];q=q.replace('company_website = NULLIF($1, \'\'),',"company_website = NULLIF($1, ''),\n    contact_source='website_search',verification_status='unverified',contact_kind=CASE WHEN split_part($2,'@',1) ~* '^(hr|careers?|jobs?|talent|recruitment|hiring)$' THEN 'role_based' ELSE 'named' END,")
node('Save Contact Results')['parameters']['query']=q
for work,name in [(draft,'Get Reviewed Contact'),(sender,'Claim Approved Email')]:
 n=next(n for n in work['nodes'] if n['name']==name);q=n['parameters']['query']
 anchor="j.contact_status = 'approved'" if name=='Claim Approved Email' else "j.contact_status='approved'"
 assert anchor in q
 n['parameters']['query']=q.replace(anchor,anchor+"\n AND j.verification_status='valid'\n AND j.contact_reviewed_at IS NOT NULL")
# Drafts require a second explicit approval rather than auto-approving content.
n=next(n for n in draft['nodes'] if n['name']=='Save Email Draft');n['parameters']['query']=n['parameters']['query'].replace("    'approved',","    'draft',").replace('    NOW()\n)\nON CONFLICT','    NULL\n)\nON CONFLICT')
pg=json.loads(subprocess.check_output(['docker','inspect','n8n-postgres-1']))[0];env=dict(v.split('=',1) for v in pg['Config']['Env'] if '=' in v)
def sql(q):return subprocess.check_output(['docker','exec','n8n-postgres-1','psql','-U',env.get('POSTGRES_USER','postgres'),'-d','rezzen_ai','-v','ON_ERROR_STOP=1','-At','-c',q],text=True)
schema="""ALTER TABLE job_opportunities ADD COLUMN IF NOT EXISTS contact_source text,ADD COLUMN IF NOT EXISTS verification_status text NOT NULL DEFAULT 'unverified',ADD COLUMN IF NOT EXISTS contact_kind text,ADD COLUMN IF NOT EXISTS contact_evidence text,ADD COLUMN IF NOT EXISTS contact_reviewed_at timestamptz,ADD COLUMN IF NOT EXISTS verification_provider text,ADD COLUMN IF NOT EXISTS verification_checked_at timestamptz;"""
js='new Function('+json.dumps(source)+');'
subprocess.run(['docker','exec','n8n-n8n-1','node','-e',js],capture_output=True,check=True)
sql('BEGIN;'+schema+'COMMIT;')
for work in [w,draft,sender]:
 saved=api('workflows/'+work['id'],'PUT',{k:work[k] for k in ['name','nodes','connections','settings']})
 if work['active']:api('workflows/'+work['id']+'/activate','POST',{'versionId':saved['versionId']})
print(json.dumps({'published_contact_first':True,'review_required':True,'verification_required':'valid','draft_autoapproval':False,'sending_enabled':False,'paid_enrichment_connected':False,'backup':backup,'emails_sent_by_update':0}))
PY
