#!/bin/sh
python3 - <<'PY'
import json,subprocess,datetime,re,urllib.parse
c=json.loads(subprocess.check_output(['docker','inspect','n8n-postgres-1']))[0];e=dict(v.split('=',1) for v in c['Config']['Env'] if '=' in v)
def sql(q):return subprocess.check_output(['docker','exec','n8n-postgres-1','psql','-U',e.get('POSTGRES_USER','postgres'),'-d',e.get('POSTGRES_DB','n8n'),'-At','-c',q],text=True)
folders=[json.loads(x) for x in sql("SELECT json_build_object('id',id,'name',name,'parent_id',\"parentFolderId\") FROM folder WHERE name ILIKE '%personal%lead%engine%';").splitlines()]
result={'checked_at_utc':datetime.datetime.now(datetime.timezone.utc).isoformat(),'folders':folders,'workflows':[]}
for folder in folders:
 fid=folder['id'].replace("'","''")
 q="WITH RECURSIVE tree AS (SELECT id FROM folder WHERE id='"+fid+"' UNION ALL SELECT f.id FROM folder f JOIN tree t ON f.\"parentFolderId\"=t.id) SELECT json_build_object('id',w.id,'name',w.name,'active',w.active,'folder_id',w.\"parentFolderId\",'nodes',w.nodes,'connections',w.connections) FROM workflow_entity w JOIN tree t ON w.\"parentFolderId\"=t.id ORDER BY w.name"
 for line in sql(q).splitlines():
  w=json.loads(line);nodes=w.pop('nodes');connections=w.pop('connections');w['node_count']=len(nodes);w['nodes']=[]
  for n in nodes:
   info={'name':n['name'],'type':n['type'],'disabled':n.get('disabled',False)}
   if n['type']=='n8n-nodes-base.scheduleTrigger':info['schedule']=n['parameters'].get('rule')
   if n['type']=='n8n-nodes-base.executeWorkflow':info['called_workflow']=n['parameters'].get('workflowId')
   w['nodes'].append(info)
  w['recent_executions']=[json.loads(x) for x in sql("SELECT json_build_object('id',id,'status',status,'started_at',\"startedAt\",'stopped_at',\"stoppedAt\") FROM execution_entity WHERE \"workflowId\"='"+w['id']+"' ORDER BY id DESC LIMIT 3").splitlines()]
  result['workflows'].append(w)
print(json.dumps(result,ensure_ascii=False))
PY