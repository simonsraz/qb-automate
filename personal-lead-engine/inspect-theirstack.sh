#!/bin/sh
python3 - <<'PY'
import json,subprocess,urllib.request
c=json.loads(subprocess.check_output(['docker','inspect','n8n-postgres-1']))[0];e=dict(v.split('=',1) for v in c['Config']['Env'] if '=' in v)
q="SELECT json_build_object('id',id,'name',name,'type',type) FROM credentials_entity WHERE name ILIKE '%theirstack%';"
print(subprocess.check_output(['docker','exec','n8n-postgres-1','psql','-U',e.get('POSTGRES_USER','postgres'),'-d',e.get('POSTGRES_DB','n8n'),'-At','-c',q],text=True))
s=json.load(urllib.request.urlopen('https://api.theirstack.com/openapi.json'));b=s['paths']['/v1/jobs/search']['post']['requestBody']['content']['application/json']['schema'];b=s['components']['schemas'][b['$ref'].split('/')[-1]] if '$ref' in b else b
print(json.dumps({k:v for k,v in b.get('properties',{}).items() if k in ['remote','job_title_or','posted_at_max_age_days','limit','order_by','include_total_results']}))
PY