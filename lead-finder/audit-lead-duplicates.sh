#!/bin/sh
python3 - <<'PY'
import json,subprocess
c=json.loads(subprocess.check_output(['docker','inspect','n8n-postgres-1']))[0];env=dict(v.split('=',1) for v in c['Config']['Env'] if '=' in v)
def sql(q,db='universal_lead_engine'):
 return subprocess.check_output(['docker','exec','n8n-postgres-1','psql','-U',env.get('POSTGRES_USER','postgres'),'-d',db,'-v','ON_ERROR_STOP=1','-At','-c',q],text=True)
print(sql("SELECT json_build_object('table',tablename,'definition',indexdef) FROM pg_indexes WHERE schemaname='public' AND tablename IN ('prospects','potential_leads');"))
print(sql("SELECT column_name,data_type FROM information_schema.columns WHERE table_name='prospects' ORDER BY ordinal_position;"))
print(sql("SELECT pg_get_functiondef(p.oid) FROM pg_proc p JOIN pg_namespace n ON n.oid=p.pronamespace WHERE n.nspname='public' AND (p.proname ILIKE '%save%' OR p.proname ILIKE '%upsert%' OR p.proname='v7_finish');"))
nodes=json.loads(sql("SELECT nodes FROM workflow_entity WHERE id='dc7k6pisKuOZ2OLB';",env.get('POSTGRES_DB','n8n')))
for n in nodes:
 if any(s in n['name'].lower() for s in ['duplicate','save','store','normal','existing']):print(json.dumps({'name':n['name'],'parameters':n['parameters']}))
PY