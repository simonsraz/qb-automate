import json, subprocess, datetime, os

c = json.loads(subprocess.check_output(['docker', 'inspect', 'n8n-postgres-1']))[0]
env = dict(v.split('=', 1) for v in c['Config']['Env'] if '=' in v)
def sql(query):
    return subprocess.check_output(['docker','exec','-i','n8n-postgres-1','psql',
        '-U',env.get('POSTGRES_USER','postgres'),'-d','universal_lead_engine',
        '-At','-v','ON_ERROR_STOP=1'], input=query, text=True).strip()

scope = """p.business_id=1 AND p.source<>'manual_test'
AND NOT EXISTS(SELECT 1 FROM lead_business_exclusions x
 WHERE x.business_id=p.business_id
 AND x.match_key=regexp_replace(lower(p.name),'[^[:alnum:]]','','g'))"""
rows = json.loads(sql("SELECT coalesce(jsonb_agg(jsonb_build_object('id',p.id,'status',p.status,'fit_score',p.fit_score)),'[]') FROM prospects p WHERE " + scope + " AND p.fit_score>=55 AND p.status IN ('discovered','rejected');"))
backup = '/root/qb-automate-backups/before-existing-score55-' + datetime.datetime.now(datetime.timezone.utc).strftime('%Y%m%dT%H%M%SZ') + '.json'
with os.fdopen(os.open(backup,os.O_WRONLY|os.O_CREAT|os.O_EXCL,0o600),'w') as out:
    json.dump(rows,out)
snapshot = json.dumps(rows).replace("'", "''")
result = sql("""WITH changed AS (
 UPDATE prospects p SET status='qualified',updated_at=now()
 FROM jsonb_to_recordset('""" + snapshot + """'::jsonb) AS previous(id bigint,status text,fit_score numeric)
 WHERE p.id=previous.id AND p.status=previous.status AND p.fit_score=previous.fit_score
 AND p.fit_score>=55 AND """ + scope + """
 RETURNING p.id
) SELECT jsonb_build_object('updated',count(*)) FROM changed;""")
print(result)
print(sql("SELECT jsonb_build_object('total',count(*),'qualified',count(*) FILTER(WHERE status='qualified'),'discovered',count(*) FILTER(WHERE status='discovered'),'rejected',count(*) FILTER(WHERE status='rejected'),'score55plus_not_qualified',count(*) FILTER(WHERE fit_score>=55 AND status<>'qualified')) FROM prospects p WHERE " + scope + ';'))
print(json.dumps({'backup':backup,'manual_sends':0}))
