#!/bin/sh
python3 - <<'PY'
import json,subprocess,re
c=json.loads(subprocess.check_output(['docker','inspect','n8n-postgres-1']))[0];e=dict(v.split('=',1) for v in c['Config']['Env'] if '=' in v)
def sql(q,db=None):return subprocess.check_output(['docker','exec','n8n-postgres-1','psql','-U',e.get('POSTGRES_USER','postgres'),'-d',db or e.get('POSTGRES_DB','n8n'),'-v','ON_ERROR_STOP=1','-At','-c',q],text=True)
workflows=[json.loads(x) for x in sql("SELECT json_build_object('name',name,'nodes',nodes,'active',active,'published',\"versionId\"=\"activeVersionId\") FROM workflow_entity WHERE id IN ('267tuU6TqoURYodO','BxUyHc5ECTcopH5G','DFwjA5pKyCvZxRSx')").splitlines()]
contact=next(w for w in workflows if w['name'].startswith('03.'))
source=next(n['parameters']['jsCode'] for n in contact['nodes'] if n['name']=='Parse Published Job Contact')
js=r'''const assert=require('assert');const fn=new Function('$json','$',SOURCE);const run=text=>fn({},()=>({item:{json:{id:1,url:'https://example.test/jobs/1',description:text}}})).json;assert.equal(run('Send your CV to careers@example.test').published_contact_found,true);assert.equal(run('Send your CV to careers@example.test').verification_status,'unverified');assert.equal(run('Apply via email to jane@example.test').contact_kind,'named');assert.equal(run('For technical support email support@example.test').published_contact_found,false);assert.equal(run('Do not email your CV to hr@example.test').published_contact_found,false);assert.equal(run('Send your CV to hr@example.test or jobs@example.test').published_contact_found,false);console.log('Published-contact parser fixtures passed');'''.replace('SOURCE',json.dumps(source))
print(subprocess.check_output(['docker','exec','n8n-n8n-1','node','-e',js],text=True))
checks='BEGIN;'
for w in workflows:
 for n in w['nodes']:
  q=n['parameters'].get('query','')
  if not q:continue
  count=max([0]+list(map(int,re.findall(r'\$(\d+)',q))))
  ident='verify_'+re.sub('[^a-z]','',n['name'].lower())
  checks+='PREPARE '+ident+' AS '+q+'\n'
checks+='ROLLBACK;';sql(checks,'rezzen_ai')
print(json.dumps({'all_workflow_sql_prepared':True,'all_active_published':all(w['active'] and w['published'] for w in workflows)}))
print(sql("SELECT json_build_object('setting',setting_key,'value',setting_value) FROM lead_engine_settings WHERE setting_key IN ('EMAIL_SENDING_ENABLED','DAILY_EMAIL_LIMIT');SELECT json_build_object('application_records',count(*)) FROM outreach_emails;",'rezzen_ai'))
PY