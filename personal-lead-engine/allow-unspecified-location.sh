#!/bin/sh
python3 /dev/fd/3 3<<'PY'
import json,sys,base64,subprocess,urllib.request,datetime,os,re
p=json.loads(base64.b64decode(sys.stdin.read()))
c=json.loads(subprocess.check_output(['docker','inspect','n8n-n8n-1']))[0];ip=next(v['IPAddress'] for v in c['NetworkSettings']['Networks'].values() if v.get('IPAddress'))
def api(path,method='GET',body=None):
 req=urllib.request.Request('http://'+ip+':5678/api/v1/'+path,method=method,data=json.dumps(body).encode() if body is not None else None,headers={'X-N8N-API-KEY':p['key'],'Content-Type':'application/json'})
 with urllib.request.urlopen(req,timeout=60) as r:return json.load(r)
ids=['267tuU6TqoURYodO','BxUyHc5ECTcopH5G','DFwjA5pKyCvZxRSx','kD37bNGbYaIfoJGi','KrtoWatwcGhceAEq']
workflows=[api('workflows/'+wid) for wid in ids]
backup='/root/qb-automate-backups/before-unspecified-location-'+datetime.datetime.now(datetime.timezone.utc).strftime('%Y%m%dT%H%M%SZ')+'.json'
with os.fdopen(os.open(backup,os.O_WRONLY|os.O_CREAT|os.O_EXCL,0o600),'w') as f:json.dump(workflows,f)
pg=json.loads(subprocess.check_output(['docker','inspect','n8n-postgres-1']))[0];env=dict(v.split('=',1) for v in pg['Config']['Env'] if '=' in v)
def sql(q):return subprocess.check_output(['docker','exec','n8n-postgres-1','psql','-U',env.get('POSTGRES_USER','postgres'),'-d','rezzen_ai','-v','ON_ERROR_STOP=1','-At','-c',q],text=True)
changed=[];test='BEGIN;'
for w in workflows:
 count=0
 for n in w['nodes']:
  q=n['parameters'].get('query','')
  if not q:continue
  new,num=re.subn(r"((?:j\.)?ai_reason)\s+LIKE\s+'% \| Location eligibility: potentially_eligible'",r"\1 ~ ' [|] Location eligibility: (potentially_eligible|unknown)$'",q,flags=re.I)
  new,num2=re.subn(r"(SPLIT_PART\(j.ai_reason,\s*' \| ',\s*3\))\s*=\s*'Location: potentially_eligible'",r"\1 IN ('Location: potentially_eligible','Location: unknown')",new,flags=re.I)
  if not num and not num2:continue
  n['parameters']['query']=new;count+=1
  test+='PREPARE check_location_'+str(len(changed))+'_'+str(count)+' AS '+new+'\n'
 assert count>0,'No expected location guard found: '+w['name']
 changed.append({'workflow':w['name'],'queries_updated':count})
# Test acceptance explicitly without rewriting existing job evaluation evidence.
test+="""DO $$ BEGIN
 IF NOT ('Category: php | Location eligibility: unknown' ~ ' [|] Location eligibility: (potentially_eligible|unknown)$') THEN RAISE EXCEPTION 'Unknown rejected'; END IF;
 IF 'Category: php | Location eligibility: restricted' ~ ' [|] Location eligibility: (potentially_eligible|unknown)$' THEN RAISE EXCEPTION 'Restriction allowed'; END IF;
 IF 'Category: php | Location eligibility: verify_relocation' ~ ' [|] Location eligibility: (potentially_eligible|unknown)$' THEN RAISE EXCEPTION 'Relocation bypassed'; END IF;
 END $$;ROLLBACK;"""
sql(test)
for w in workflows:
 saved=api('workflows/'+w['id'],'PUT',{k:w[k] for k in ['name','nodes','connections','settings']})
 if w['active']:api('workflows/'+w['id']+'/activate','POST',{'versionId':saved['versionId']})
 check=api('workflows/'+w['id']);assert check['active']==w['active'] and (not check['active'] or check['activeVersionId']==check['versionId'])
print(json.dumps({'changed':changed,'validation':'SQL and location fixtures passed','backup':backup}))
print(sql("""SELECT json_build_object('high_score',count(*) FILTER(WHERE ai_score>=75),'recent_previously_eligible',count(*) FILTER(WHERE ai_score>=75 AND published_at>=now()-interval '30 days' AND ai_reason LIKE '% | Location eligibility: potentially_eligible' AND ai_reason NOT LIKE '%Manual application required%'),'recent_now_eligible',count(*) FILTER(WHERE ai_score>=75 AND published_at>=now()-interval '30 days' AND ai_reason ~ ' [|] Location eligibility: (potentially_eligible|unknown)$' AND ai_reason NOT LIKE '%Manual application required%')) FROM job_opportunities;SELECT json_build_object('sending_enabled',setting_value) FROM lead_engine_settings WHERE setting_key='EMAIL_SENDING_ENABLED';"""))
PY
