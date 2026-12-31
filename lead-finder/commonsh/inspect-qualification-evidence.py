import json,subprocess
c=json.loads(subprocess.check_output(['docker','inspect','n8n-postgres-1']))[0];env=dict(v.split('=',1) for v in c['Config']['Env'] if '=' in v)
def sql(q,db='universal_lead_engine'):return subprocess.check_output(['docker','exec','n8n-postgres-1','psql','-U',env.get('POSTGRES_USER','postgres'),'-d',db,'-At','-c',q],text=True)
print(sql("SELECT table_name,column_name FROM information_schema.columns WHERE table_schema='public' AND data_type IN('json','jsonb');SELECT jsonb_build_object('status',p.status,'n',count(*)) FROM prospects p WHERE p.business_id=1 AND p.source<>'manual_test' AND NOT EXISTS(SELECT 1 FROM lead_business_exclusions x WHERE x.business_id=p.business_id AND x.match_key=regexp_replace(lower(p.name),'[^[:alnum:]]','','g')) GROUP BY p.status;"))
print(sql("SELECT settings FROM workflow_entity WHERE id='dc7k6pisKuOZ2OLB';SELECT jsonb_build_object('id',e.id,'status',e.status,'started',e.\"startedAt\",'bytes',length(d.data)) FROM execution_entity e LEFT JOIN execution_data d ON d.\"executionId\"=e.id WHERE e.\"workflowId\"='dc7k6pisKuOZ2OLB' ORDER BY e.id DESC LIMIT 5;",env.get('POSTGRES_DB','n8n')))
nodes=json.loads(sql("SELECT nodes FROM workflow_entity WHERE id='dc7k6pisKuOZ2OLB'",env.get('POSTGRES_DB','n8n')))
for n in nodes:
 if n['type']=='n8n-nodes-base.postgres' and any(x in n['name'].lower() for x in ['save','store','finish']):print(json.dumps({'node':n['name'],'query':n['parameters'].get('query','')}))
