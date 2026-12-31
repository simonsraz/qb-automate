#!/bin/sh
python3 - <<'PY'
import json,subprocess
c=json.loads(subprocess.check_output(['docker','inspect','n8n-postgres-1']))[0];e=dict(v.split('=',1) for v in c['Config']['Env'] if '=' in v)
def sql(q,db='universal_lead_engine'):
 return subprocess.check_output(['docker','exec','n8n-postgres-1','psql','-U',e.get('POSTGRES_USER','postgres'),'-d',db,'-v','ON_ERROR_STOP=1','-At','-c','BEGIN READ ONLY;'+q+'COMMIT;'],text=True)
print(sql("""SELECT json_build_object('visible_leads',count(*),'has_whatsapp',count(*) FILTER(WHERE p.whatsapp_status='whatsapp'),'qualified_has_whatsapp',count(*) FILTER(WHERE p.status='qualified' AND p.whatsapp_status='whatsapp'),'qualified_with_intro_permission',count(*) FILTER(WHERE p.status='qualified' AND public.lead_has_consent(p.id,'software_intro')),'qualified_whatsapp_with_intro_permission',count(*) FILTER(WHERE p.status='qualified' AND p.whatsapp_status='whatsapp' AND public.lead_has_consent(p.id,'software_intro'))) FROM prospects p WHERE p.business_id=1 AND p.source<>'manual_test' AND NOT EXISTS(SELECT 1 FROM lead_business_exclusions x WHERE x.business_id=p.business_id AND x.match_key=regexp_replace(lower(p.name),'[^[:alnum:]]','','g'));"""))
raw=sql("SELECT nodes FROM workflow_entity WHERE id='pYo1jwk45ZxPPrH9';",e.get('POSTGRES_DB','n8n'))
nodes=json.loads(next(line for line in raw.splitlines() if line.startswith('[')))
for name in ['Select Consented Lead','Pre-send Consent Check','Reserve Message','Send WhatsApp']:
 for n in nodes:
  if n['name']==name:
   q=n['parameters'].get('query','');print(json.dumps({'node':name,'consent_guard':'lead_has_consent' in q,'disabled':n.get('disabled',False),'type':n['type']}))
raw=sql("SELECT pg_get_functiondef('reserve_paced_outreach(bigint,text,text,integer)'::regprocedure);")
print(json.dumps({'reservation_guards':{s:s in raw for s in ['lead_has_consent','20','5 minutes','Asia/Dhaka','whatsapp_exists','whatsapp_checked_at','lead_business_exclusions']}}))
PY
