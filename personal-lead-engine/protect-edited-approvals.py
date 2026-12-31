import json,subprocess,urllib.request
c=json.loads(subprocess.check_output(['docker','inspect','n8n-postgres-1']))[0];env=dict(v.split('=',1) for v in c['Config']['Env'] if '=' in v)
def sql(q):return subprocess.check_output(['docker','exec','-i','n8n-postgres-1','psql','-U',env.get('POSTGRES_USER','postgres'),'-d','rezzen_ai','-At','-v','ON_ERROR_STOP=1'],input=q,text=True)
definition=sql("SELECT pg_get_functiondef('personal_save_application_instructions(jsonb)'::regprocedure);")
marker="  parsed:=item->'instructions';explicit_email:=parsed->>'email';"
assert definition.count(marker)==1
guard="""  -- Preserve an explicitly reviewed current application against concurrent AI saves.
  IF j.application_instructions->>'manually_reviewed'='true'
   AND personal_application_instructions_ready(j) THEN CONTINUE;END IF;
"""
if guard not in definition:sql(definition.replace(marker,guard+marker))
sql(p['schema'])
c=json.loads(subprocess.check_output(['docker','inspect','n8n-n8n-1']))[0];ip=next(v['IPAddress'] for v in c['NetworkSettings']['Networks'].values() if v.get('IPAddress'))
def api(path,method='GET',body=None):
 req=urllib.request.Request('http://'+ip+':5678/api/v1/'+path,method=method,data=json.dumps(body).encode() if body is not None else None,headers={'X-N8N-API-KEY':p['key'],'Content-Type':'application/json'})
 with urllib.request.urlopen(req,timeout=60) as r:return json.load(r)
w=api('workflows/X3nAfaenpJ5zlQUk')
matches=[n for n in w['nodes'] if 'personal_job_application_ai_runs' in n.get('parameters',{}).get('query','') and 'WITH lock' in n['parameters']['query']]
assert len(matches)==1
n=matches[0];query=n['parameters']['query'];marker=" AND NOT EXISTS(SELECT 1 FROM outreach_emails e WHERE e.job_id=j.id AND e.attempt_count>0)"
assert query.count(marker)==1
extra="\n AND NOT (coalesce(j.application_instructions->>'manually_reviewed','false')='true' AND personal_application_instructions_ready(j))"
if extra not in query:
 n['parameters']['query']=query.replace(marker,marker+extra)
 saved=api('workflows/'+w['id'],'PUT',{k:w[k] for k in ['name','nodes','connections','settings']})
 api('workflows/'+w['id']+'/activate','POST',{'versionId':saved['versionId']})
print('Manual approvals protected from AI regeneration; literal wording checks updated; automatic applications retained')
