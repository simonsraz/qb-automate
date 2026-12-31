#!/bin/sh
python3 - <<'PY'
import json, subprocess
c=json.loads(subprocess.check_output(['docker','inspect','n8n-postgres-1']))[0]; env=dict(x.split('=',1) for x in c['Config']['Env'] if '=' in x)
def sql(q): return subprocess.check_output(['docker','exec','n8n-postgres-1','psql','-U',env.get('POSTGRES_USER','postgres'),'-d',env.get('POSTGRES_DB',env.get('POSTGRES_USER','postgres')),'-At','-c',q],text=True)
w=json.loads(sql("SELECT json_build_object('nodes',nodes) FROM workflow_entity WHERE id='SRlMHPqOA0V9KQRV'"))
import glob
for f in glob.glob('/root/qb-automate-backups/before-consent-system*'):
 old=json.load(open(f))['agent']; before={n['name']:n for n in old['nodes']};after={n['name']:n for n in w['nodes']}
 for name in ['Normalize','Needs LID Resolution?','Resolve LID','Phone Resolved?','Restore Customer Data','Resolved Identity','Unresolved LID']:
  print(json.dumps({'node':name,'unchanged_since_before_last_fix':before.get(name)==after.get(name)}))
PY