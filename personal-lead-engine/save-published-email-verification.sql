WITH updated AS(UPDATE personal_published_email_checks SET status=$2,checked_at=now(),next_check_at=CASE WHEN $2='provider_pending' THEN now()+interval '5 minutes' WHEN $2='valid' THEN now()+interval '30 days' ELSE now()+interval '14 days' END,check_started_at=NULL,check_token=NULL WHERE email=$1 AND check_token=$3 RETURNING *),
jobs AS(UPDATE job_opportunities j SET verification_status=CASE WHEN u.status IN('valid','invalid','catch_all') THEN u.status ELSE 'unverified' END,verification_provider='hunter_published_application',verification_checked_at=u.checked_at,
contact_status=CASE WHEN u.status='valid' THEN 'pending_review' ELSE 'needs_review' END,contact_reviewed_at=NULL
FROM updated u WHERE j.contact_source='jd_explicit_application' AND lower(j.contact_email)=u.email AND j.application_instructions->>'email'=u.email AND j.application_instructions_hash=md5(j.description) RETURNING j.id)
SELECT count(*) AS jobs_updated FROM jobs;
