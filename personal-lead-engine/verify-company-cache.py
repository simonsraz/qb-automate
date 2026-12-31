import json,subprocess
c=json.loads(subprocess.check_output(['docker','inspect','n8n-postgres-1']))[0]
env=dict(v.split('=',1) for v in c['Config']['Env'] if '=' in v)
def sql(q,db='rezzen_ai'):
 return subprocess.check_output(['docker','exec','-i','n8n-postgres-1','psql','-U',env.get('POSTGRES_USER','postgres'),'-d',db,'-At','-v','ON_ERROR_STOP=1'],input=q,text=True)
sql(p['schema'])
raw=sql("SELECT nodes FROM workflow_entity WHERE id='SuzR5MAhsH9cyM8f'",env.get('POSTGRES_DB','n8n'))
claim=next(n['parameters']['query'] for n in json.loads(raw) if n['name']=='Claim Email Verification')
# A due candidate must exist inside each test transaction so that an empty
# claim demonstrates the cap, rather than an already empty queue.
for cap in [5,40]:
 setup="BEGIN;INSERT INTO personal_company_directory(company_key,company_name,domain,identity_status) VALUES('fixturecap','Fixture Cap','fixture.invalid','confirmed');INSERT INTO personal_company_emails(domain,email,origin) VALUES('fixture.invalid','test@fixture.invalid','generated');"
 setup+="INSERT INTO personal_email_verification_runs(domain,email) SELECT 'fixture.invalid','test@fixture.invalid' FROM generate_series(1,"+str(cap)+");SET LOCAL ROLE rezzen_ai_user;"
 out=sql(setup+claim+'ROLLBACK;')
 assert not any('|' in line for line in out.splitlines()),'Budget boundary claimed a candidate'
print('Daily and monthly claim caps blocked a due candidate in rolled-back transactions')
# Invoker permissions and reuse function must work under the n8n app role.
sql("BEGIN;SET LOCAL ROLE rezzen_ai_user;SELECT personal_refresh_company_cache();ROLLBACK;")
print('Company cache refresh passed with the actual n8n database role')
print(sql("SELECT json_build_object('confirmed_companies',count(*) FILTER(WHERE identity_status='confirmed'),'all_companies',count(*)) FROM personal_company_directory;SELECT json_build_object('origin',origin,'status',status,'count',count(*)) FROM personal_company_emails GROUP BY origin,status;SELECT json_build_object('sent',count(*) FILTER(WHERE status='sent'),'drafts',count(*) FILTER(WHERE status='draft')) FROM outreach_emails;"))
