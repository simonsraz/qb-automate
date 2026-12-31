#!/bin/sh
python3 - <<'PY'
import json,subprocess
OLD='NE25RxMP4Rc';NEW='5n_vvwSCzWY'
pg=json.loads(subprocess.check_output(['docker','inspect','n8n-postgres-1']))[0]
env=dict(v.split('=',1) for v in pg['Config']['Env'] if '=' in v)
def sql(q):
 r=subprocess.run(['docker','exec','n8n-postgres-1','psql','-U',env.get('POSTGRES_USER','postgres'),'-d',env.get('POSTGRES_DB',env.get('POSTGRES_USER','postgres')),'-At','-c',q],capture_output=True,text=True,check=True)
 return r.stdout
def references(value,needle,path='$'):
 found=[]
 if isinstance(value,dict):
  for key,item in value.items():found+=references(item,needle,path+'.'+key)
 elif isinstance(value,list):
  for i,item in enumerate(value):found+=references(item,needle,path+'['+str(i)+']')
 elif isinstance(value,str) and needle in value:found.append({'path':path,'occurrences':value.count(needle)})
 return found
workflows=[json.loads(line) for line in sql('SELECT row_to_json(w) FROM workflow_entity w;').splitlines()]
old_matches=[];new_workflows=[];new_count=0
for w in workflows:
 old=references(w,OLD);new=references(w,NEW)
 if old:old_matches.append({'id':w['id'],'name':w['name'],'active':w['active'],'references':old})
 if new:new_workflows.append({'id':w['id'],'name':w['name'],'active':w['active'],'occurrences':sum(x['occurrences'] for x in new)});new_count+=sum(x['occurrences'] for x in new)
# Include the published snapshot referenced by each currently active workflow,
# not obsolete execution records or historical revisions.
published=[]
if workflows and 'activeVersionId' in workflows[0]:
 columns=sql("SELECT column_name FROM information_schema.columns WHERE table_name='workflow_history' AND table_schema='public';").splitlines()
 if 'versionId' in columns:
  published=[json.loads(line) for line in sql('SELECT row_to_json(h) FROM workflow_history h JOIN workflow_entity w ON h."versionId"=w."activeVersionId" WHERE w.active=TRUE;').splitlines()]
published_old=[]
for w in published:
 found=references(w,OLD)
 if found:published_old.append({'workflow_id':w.get('workflowId'),'version_id':w.get('versionId'),'references':found})
print(json.dumps({'gi_yt_workflows':[{'id':w['id'],'name':w['name'],'active':w['active']} for w in workflows if 'GI-YT' in w['name'].upper()],'scanned_workflows':len(workflows),'active_workflows':sum(bool(w['active']) for w in workflows),'inactive_workflows':sum(not bool(w['active']) for w in workflows),'old_link_matches':old_matches,'published_versions_scanned':len(published),'published_old_link_matches':published_old,'new_link_occurrences':new_count,'new_link_workflows':new_workflows},ensure_ascii=True))
PY
