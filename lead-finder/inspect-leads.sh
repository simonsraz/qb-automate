#!/bin/sh
python3 - <<'PY'
import json, re, subprocess
c = json.loads(subprocess.check_output(['docker','inspect','n8n-postgres-1']))[0]
env = dict(v.split('=',1) for v in c['Config']['Env'] if '=' in v)
def sql(query, database=None):
    result = subprocess.run(['docker','exec','n8n-postgres-1','psql','-U',env.get('POSTGRES_USER','postgres'),'-d',database or env.get('POSTGRES_DB',env.get('POSTGRES_USER','postgres')),'-At','-c',query], capture_output=True,text=True)
    if result.returncode:
        raise RuntimeError(result.stderr)
    return result.stdout
rows = sql("SELECT nodes FROM workflow_entity WHERE id='pYo1jwk45ZxPPrH9';")
nodes = json.loads(rows)
for node in nodes:
    if node['name'] == 'Select Consented Lead':
        query = node.get('parameters',{}).get('query','')
        print('Lead selection query (literal values redacted):')
        print(re.sub(r"'[^']*'", "'<literal>'", query))
for database in sql("SELECT datname FROM pg_database WHERE datallowconn AND NOT datistemplate;").splitlines():
    tables = sql("SELECT table_name FROM information_schema.tables WHERE table_schema='public' AND table_name IN ('potential_leads','prospects','business_profiles');", database).splitlines()
    if tables:
        print(json.dumps({'lead_database':database,'tables':tables}))
        for table in tables:
            print(json.dumps({'table':table,'columns':sql("SELECT column_name FROM information_schema.columns WHERE table_schema='public' AND table_name='"+table+"' ORDER BY ordinal_position;",database).splitlines()}))
        if 'potential_leads' in tables and 'prospects' in tables:
            print(sql("SELECT json_build_object('prospects',(SELECT count(*) FROM prospects WHERE business_id=1),'potential_leads',(SELECT count(*) FROM potential_leads l JOIN prospects p ON p.id=l.prospect_id WHERE p.business_id=1),'consented_with_evidence',(SELECT count(*) FROM potential_leads l JOIN prospects p ON p.id=l.prospect_id WHERE p.business_id=1 AND l.consent=TRUE AND LENGTH(TRIM(COALESCE(l.consent_evidence,'')))>0));",database))
            selection = next(n['parameters']['query'] for n in nodes if n['name']=='Select Consented Lead').strip().rstrip(';')
            print('Eligible for non-test selection with verification enabled (up to workflow batch limit):')
            print(sql("BEGIN READ ONLY; PREPARE lead_check(bigint,boolean,boolean,text) AS SELECT count(*) FROM ("+selection+") selected; EXECUTE lead_check(1,true,false,''); ROLLBACK;", database))
            print('Lead source and screening totals:')
            print(sql("SELECT json_build_object('source',source,'status',status,'count',count(*),'whatsapp_verified',count(*) FILTER (WHERE whatsapp_exists=TRUE)) FROM prospects WHERE business_id=1 GROUP BY source,status;",database))
            print('Configured discovery profiles:')
            print(sql("SELECT json_build_object('id',id,'name',name,'country',country,'locations',locations,'keywords',keywords,'enabled',enabled,'storage_approved',storage_approved) FROM business_profiles WHERE id=1;",database))
print('Related workflow names:')
print(sql("SELECT json_build_object('name',name,'active',active) FROM workflow_entity WHERE name ~* 'lead|discover|prospect|scrap';"))
PY
