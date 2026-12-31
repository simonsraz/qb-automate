#!/bin/sh
python3 - <<'PY'
import json,subprocess
c=json.loads(subprocess.check_output(['docker','inspect','n8n-postgres-1']))[0];e=dict(v.split('=',1) for v in c['Config']['Env'] if '=' in v)
q="""SELECT json_build_object('total_jobs',count(*),'score75',count(*) FILTER(WHERE ai_score>=75),'suitable_recent',count(*) FILTER(WHERE ai_score>=75 AND published_at>=now()-interval '30 days' AND ai_reason LIKE '% | Location eligibility: potentially_eligible' AND ai_reason NOT LIKE '%Manual application required%'),'jobs_with_contact',count(*) FILTER(WHERE contact_email IS NOT NULL),'distinct_emails',count(DISTINCT lower(contact_email)),'valid',count(*) FILTER(WHERE contact_email IS NOT NULL AND verification_status='valid'),'suitable_with_domain',count(*) FILTER(WHERE ai_score>=75 AND published_at>=now()-interval '30 days' AND ai_reason LIKE '% | Location eligibility: potentially_eligible' AND ai_reason NOT LIKE '%Manual application required%' AND company_website IS NOT NULL)) FROM job_opportunities;
SELECT json_build_object('hunter_attempt_status',status,'count',count(*)) FROM personal_email_enrichment_attempts GROUP BY status;"""
print(subprocess.check_output(['docker','exec','n8n-postgres-1','psql','-U',e.get('POSTGRES_USER','postgres'),'-d','rezzen_ai','-At','-c',q],text=True))
PY