#!/bin/sh
python3 - <<'PY'
import json,subprocess
c=json.loads(subprocess.check_output(['docker','inspect','n8n-postgres-1']))[0];e=dict(v.split('=',1) for v in c['Config']['Env'] if '=' in v)
def sql(q):return subprocess.check_output(['docker','exec','n8n-postgres-1','psql','-U',e.get('POSTGRES_USER','postgres'),'-d',e.get('POSTGRES_DB','n8n'),'-At','-c',q],text=True)
print(sql("SELECT json_build_object('name',name,'type',type,'id',id) FROM credentials_entity WHERE name ILIKE '%hunter%' OR name ILIKE '%serper%' OR type ILIKE '%hunter%';"))
for line in sql("SELECT json_build_object('workflow',name,'nodes',nodes) FROM workflow_entity WHERE nodes::text ILIKE '%hunter%' OR id='267tuU6TqoURYodO';").splitlines():
 w=json.loads(line)
 for n in w['nodes']:
  params=n.get('parameters',{});raw=json.dumps(params).lower()
  if 'hunter' not in raw and 'serper' not in raw and 'hunter' not in n['type'].lower():continue
  print(json.dumps({'workflow':w['workflow'],'node':n['name'],'type':n['type'],'credential_refs':n.get('credentials',{}),'authentication':params.get('authentication'),'url_host':str(params.get('url','')).split('?')[0] if str(params.get('url','')).startswith('https://') else None,'inline_auth_present':any(x in raw for x in ['api_key','x-api-key','apikey'])}))
PY