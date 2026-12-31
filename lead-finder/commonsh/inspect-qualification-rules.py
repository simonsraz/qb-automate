import json,subprocess,re
c=json.loads(subprocess.check_output(['docker','inspect','n8n-postgres-1']))[0];env=dict(v.split('=',1) for v in c['Config']['Env'] if '=' in v)
def sql(q,db='universal_lead_engine'):return subprocess.check_output(['docker','exec','n8n-postgres-1','psql','-U',env.get('POSTGRES_USER','postgres'),'-d',db,'-At','-c',q],text=True)
for wid in ['dc7k6pisKuOZ2OLB','tIi7dicQQMSs4ezx']:
 nodes=json.loads(sql("SELECT nodes FROM workflow_entity WHERE id='"+wid+"'",env.get('POSTGRES_DB','n8n')))
 for n in nodes:
  if n['name']=='Settings' and wid=='dc7k6pisKuOZ2OLB':
   code=n['parameters'].get('jsCode','');print(json.dumps({'settings_lines':[line.strip() for line in code.splitlines() if 'minimum_fit_score' in line or 'require_contact_for_qualification' in line]}))
  if wid=='tIi7dicQQMSs4ezx' and n['type']=='n8n-nodes-base.postgres':print(json.dumps({'node':n['name'],'query':n['parameters'].get('query','')}))
print(sql("SELECT table_name,column_name,data_type FROM information_schema.columns WHERE table_schema='public' AND (table_name LIKE '%discover%' OR table_name LIKE '%search%' OR table_name LIKE '%prospect%' OR table_name LIKE '%page%') AND (data_type IN('json','jsonb') OR column_name LIKE '%reason%' OR column_name LIKE '%review%');SELECT jsonb_build_object('discovered_without_phone',count(*) FILTER(WHERE nullif(trim(phone),'') IS NULL),'discovered_with_phone',count(*) FILTER(WHERE nullif(trim(phone),'') IS NOT NULL),'discovered_with_bd_mobile',count(*) FILTER(WHERE phone ~ '^\\+8801[3-9][0-9]{8}$'),'discovered_at_least_85',count(*) FILTER(WHERE fit_score>=85)) FROM prospects WHERE business_id=1 AND status='discovered';"))
