import json, subprocess, datetime, os
c=json.loads(subprocess.check_output(['docker','inspect','n8n-postgres-1']))[0]
env=dict(v.split('=',1) for v in c['Config']['Env'] if '=' in v)
def sql(q):
 return subprocess.check_output(['docker','exec','-i','n8n-postgres-1','psql','-U',env.get('POSTGRES_USER','postgres'),'-d','rezzen_ai','-At','-v','ON_ERROR_STOP=1'],input=q,text=True).strip()
profile=json.loads(sql('SELECT profile FROM personal_applicant_profile WHERE singleton;'))
backup='/root/qb-automate-backups/before-experience-profile-'+datetime.datetime.now(datetime.timezone.utc).strftime('%Y%m%dT%H%M%SZ')+'.json'
with os.fdopen(os.open(backup,os.O_WRONLY|os.O_CREAT|os.O_EXCL,0o600),'w') as out:json.dump(profile,out)
profile.update({'version':'20261231-v3','years_experience':'Approximately 12 years in frontend development; 4 years in DevOps; 10 years in Laravel; 8+ years with Vue and React; approximately 2 years in AI.',
 'experience_by_area':{'frontend':'approximately 12 years','devops':'4 years','laravel':'10 years','vue_and_react':'8+ years','ai':'approximately 2 years'}})
payload=json.dumps(profile).replace("'","''")
print(sql("UPDATE personal_applicant_profile SET profile='"+payload+"'::jsonb WHERE singleton RETURNING jsonb_build_object('profile_version',profile->>'version','experience',profile->>'years_experience');"))
print(sql("SELECT jsonb_build_object('calls_today',count(*),'daily_limit',50) FROM personal_job_application_ai_runs WHERE (created_at AT TIME ZONE 'Asia/Dhaka')::date=(now() AT TIME ZONE 'Asia/Dhaka')::date;"))
print(json.dumps({'backup':backup,'manual_sends':0}))
