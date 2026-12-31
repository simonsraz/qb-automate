import subprocess,json
c=json.loads(subprocess.check_output(['docker','inspect','n8n-postgres-1']))[0];env=dict(v.split('=',1) for v in c['Config']['Env'] if '=' in v)
def sql(q,db='rezzen_ai'):return subprocess.check_output(['docker','exec','n8n-postgres-1','psql','-U',env.get('POSTGRES_USER','postgres'),'-d',db,'-At','-c',q],text=True)
print(sql('SELECT count(*) FROM personal_fast_eligible_jobs;SELECT count(*) FROM outreach_emails;'))
w=json.loads(sql("SELECT json_build_object('nodes',nodes,'connections',connections) FROM workflow_entity WHERE id='BxUyHc5ECTcopH5G'",env.get('POSTGRES_DB','n8n')))
print(json.dumps({'connections':w['connections']}))
for n in w['nodes']:
 if n['name']=='Get Reviewed Contact':print(n['parameters']['query']);print(sql('SET ROLE rezzen_ai_user;SELECT count(*) FROM('+n['parameters']['query'].rstrip(';')+')x;'))
