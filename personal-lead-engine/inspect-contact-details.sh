#!/bin/sh
python3 - <<'PY'
import json,subprocess
c=json.loads(subprocess.check_output(['docker','inspect','n8n-postgres-1']))[0];e=dict(v.split('=',1) for v in c['Config']['Env'] if '=' in v)
def sql(q):return subprocess.check_output(['docker','exec','n8n-postgres-1','psql','-U',e.get('POSTGRES_USER','postgres'),'-d',e.get('POSTGRES_DB','n8n'),'-At','-c',q],text=True)
for line in sql("SELECT json_build_object('id',id,'nodes',nodes,'connections',connections) FROM workflow_entity WHERE id IN ('267tuU6TqoURYodO','DFwjA5pKyCvZxRSx')").splitlines():
 w=json.loads(line);print(json.dumps({'id':w['id'],'connections':w['connections']}))
 for n in w['nodes']:
  if w['id']=='267tuU6TqoURYodO' and n['type'] in ['n8n-nodes-base.code','n8n-nodes-base.httpRequest']:print(json.dumps({'node':n['name'],'parameters':n['parameters']}))
print(subprocess.check_output(['docker','exec','n8n-n8n-1','sh','-c',"find /usr/local/lib/node_modules/n8n -path '*Gmail*' -name '*description*' | head -8"],text=True))
PY