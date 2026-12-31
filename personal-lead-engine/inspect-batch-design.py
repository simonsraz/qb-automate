import json,subprocess
c=json.loads(subprocess.check_output(['docker','inspect','n8n-postgres-1']))[0];e=dict(v.split('=',1) for v in c['Config']['Env'] if '=' in v)
def sql(q,db='rezzen_ai'):return subprocess.check_output(['docker','exec','n8n-postgres-1','psql','-U',e.get('POSTGRES_USER','postgres'),'-d',db,'-At','-c',q],text=True)
for wid in ['BxUyHc5ECTcopH5G','DFwjA5pKyCvZxRSx','BdQAHptMDjB3az4V']:
 nodes=json.loads(sql("SELECT nodes FROM workflow_entity WHERE id='"+wid+"'",e.get('POSTGRES_DB','n8n')))
 for n in nodes:
  if n['type']=='n8n-nodes-base.postgres':print(json.dumps({'workflow':wid,'name':n['name'],'parameters':n['parameters']}))
print(sql("SELECT column_name,data_type,column_default FROM information_schema.columns WHERE table_name='outreach_emails' ORDER BY ordinal_position"))
