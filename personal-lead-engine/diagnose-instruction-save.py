import json,subprocess,re
c=json.loads(subprocess.check_output(['docker','inspect','n8n-postgres-1']))[0];env=dict(v.split('=',1) for v in c['Config']['Env'] if '=' in v)
def sql(q):return subprocess.check_output(['docker','exec','-i','n8n-postgres-1','psql','-U',env.get('POSTGRES_USER','postgres'),'-d','rezzen_ai','-At','-v','ON_ERROR_STOP=1'],input=q,text=True)
j=json.loads(sql("SELECT jsonb_build_object('id',id,'description',description,'description_hash',md5(description)) FROM job_opportunities WHERE id=32668"))
i={'id':j['id'],'description_hash':j['description_hash'],'instructions':{'status':'needs_information','route':'email','email':re.findall(r'[a-zA-Z0-9._%+-]+@[a-zA-Z0-9.-]+\.[a-zA-Z]{2,}',j['description'])[0].lower(),'subject':'Fixture','email_body':'Fixture','missing_fields':[]}}
print(sql("BEGIN;SET LOCAL ROLE rezzen_ai_user;SELECT personal_save_application_instructions('"+json.dumps([i]).replace("'","''")+"'::jsonb);ROLLBACK;"))
