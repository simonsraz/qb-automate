#!/bin/sh
python3 - <<'PY'
import json,subprocess,re
pg=json.loads(subprocess.check_output(['docker','inspect','n8n-postgres-1']))[0]
env=dict(v.split('=',1) for v in pg['Config']['Env'] if '=' in v)
def sql(query,database=None):
 r=subprocess.run(['docker','exec','n8n-postgres-1','psql','-U',env.get('POSTGRES_USER','postgres'),'-d',database or env.get('POSTGRES_DB',env.get('POSTGRES_USER','postgres')),'-At','-c',query],capture_output=True,text=True,check=True)
 return r.stdout
pattern=re.compile(r'(?<!\d)(?:800|8400|8,400|৮০০|৮৪০০|৮,৪০০)(?!\d)')
def inspect(v,path=''):
 found=[]
 if isinstance(v,dict):
  for k,x in v.items():
   if not re.search(r'password|token|secret|api.?key|authorization',k,re.I):found+=inspect(x,path+'.'+k)
 elif isinstance(v,list):
  for i,x in enumerate(v):found+=inspect(x,path+'['+str(i)+']')
 elif isinstance(v,(str,int,float)) and pattern.search(str(v)):
  text=str(v)
  snippets=[]
  for m in pattern.finditer(text):
   snippets.append(text[max(0,m.start()-65):min(len(text),m.end()+85)])
  found.append({'path':path,'snippets':snippets[:15]})
 return found
for line in sql('SELECT row_to_json(w) FROM workflow_entity w;').splitlines():
 w=json.loads(line)
 if 'GI-YT' in w['name'].upper():continue
 found=inspect({k:w.get(k) for k in ['nodes','settings','staticData','pinData']})
 if found:print(json.dumps({'workflow_id':w['id'],'name':w['name'],'active':w['active'],'matches':found},ensure_ascii=True))
for database in sql('SELECT datname FROM pg_database WHERE datallowconn AND NOT datistemplate;').splitlines():
 columns=sql("""SELECT json_build_object('table',table_name,'column',column_name,'type',data_type) FROM information_schema.columns WHERE table_schema='public' AND (table_name ~* 'pric|product|knowledge|package|subscription|plan|config' OR column_name ~* '(^|_)(price|pricing|monthly|yearly|annual|amount)(_|$)') AND table_name !~* 'history|execution|credential|token|secret|agent_plan|migration|skill|workflow|eval|annotation|binary|auth|oauth';""",database)
 rows=[json.loads(s) for s in columns.splitlines()]
 if rows:print(json.dumps({'database':database,'candidate_columns':rows},ensure_ascii=True))
PY
