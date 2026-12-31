#!/bin/sh
python3 - <<'PY'
import json,subprocess
c=json.loads(subprocess.check_output(['docker','inspect','n8n-postgres-1']))[0];e=dict(v.split('=',1) for v in c['Config']['Env'] if '=' in v)
def sql(q):return subprocess.check_output(['docker','exec','n8n-postgres-1','psql','-U',e.get('POSTGRES_USER','postgres'),'-d',e.get('POSTGRES_DB','n8n'),'-At','-c',q],text=True)
for line in sql("SELECT json_build_object('name',name,'nodes',nodes,'connections',connections) FROM workflow_entity WHERE id IN ('DFwjA5pKyCvZxRSx','BxUyHc5ECTcopH5G','267tuU6TqoURYodO','nt6j5Gjb7e61nWGm')").splitlines():
 w=json.loads(line); print('WORKFLOW '+w['name'])
 for n in w['nodes']:
  if n['type']=='n8n-nodes-base.postgres' or (w['name'].startswith('05.') and n['type'] in ['n8n-nodes-base.gmail','n8n-nodes-base.readWriteFile','n8n-nodes-base.code']):print(json.dumps({'node':n['name'],'parameters':n['parameters']},ensure_ascii=False))
print(sql("SELECT datname FROM pg_database WHERE datistemplate=false"))
PY