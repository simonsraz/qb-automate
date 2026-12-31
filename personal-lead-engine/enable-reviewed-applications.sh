#!/bin/sh
python3 - <<'PY'
import json,subprocess
c=json.loads(subprocess.check_output(['docker','inspect','n8n-postgres-1']))[0];e=dict(v.split('=',1) for v in c['Config']['Env'] if '=' in v)
def sql(q,db='rezzen_ai'):
 return subprocess.check_output(['docker','exec','n8n-postgres-1','psql','-U',e.get('POSTGRES_USER','postgres'),'-d',db,'-v','ON_ERROR_STOP=1','-At','-c',q],text=True)
w=json.loads(sql("SELECT json_build_object('active',active,'published',\"versionId\"=\"activeVersionId\",'nodes',nodes) FROM workflow_entity WHERE id='DFwjA5pKyCvZxRSx';",e.get('POSTGRES_DB','n8n')))
assert w['active'] and w['published'],'Sender must be active and published'
claim=next(n['parameters']['query'] for n in w['nodes'] if n['name']=='Claim Approved Email')
for gate in ["e.status = 'approved'","e.attempt_count = 0","j.verification_status='valid'","j.contact_reviewed_at IS NOT NULL","'Location: unknown'"]:
 assert gate in claim,'Missing required sender gate'
cv=subprocess.run(['docker','exec','n8n-n8n-1','sh','-c','test -s /files/attachments/Razib_Kumar_Biswas_CV.pdf'],capture_output=True)
assert cv.returncode==0,'CV unavailable'
print(sql("BEGIN;UPDATE lead_engine_settings SET setting_value='true',updated_at=now() WHERE setting_key='EMAIL_SENDING_ENABLED';SELECT json_build_object('setting',setting_key,'value',setting_value) FROM lead_engine_settings WHERE setting_key IN ('EMAIL_SENDING_ENABLED','DAILY_EMAIL_LIMIT');COMMIT;"))
print(sql("SELECT json_build_object('approved_unattempted_drafts',count(*) FILTER(WHERE status='approved' AND attempt_count=0),'drafts_waiting_approval',count(*) FILTER(WHERE status='draft'),'sent',count(*) FILTER(WHERE status='sent')) FROM outreach_emails;"))
print(json.dumps({'sender_active_published':True,'cv_available':True,'verification_review_and_duplicate_gates_retained':True,'manual_sends':0}))
PY
