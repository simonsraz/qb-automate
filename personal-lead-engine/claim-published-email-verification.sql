WITH lock AS MATERIALIZED(SELECT pg_try_advisory_xact_lock(827411) ok),candidate AS(
 SELECT p.email FROM personal_published_email_checks p,lock WHERE lock.ok
 AND p.next_check_at<=now() AND (p.check_started_at IS NULL OR p.check_started_at<now()-interval '10 minutes')
 AND (p.status='provider_pending' OR (
 (SELECT count(*) FROM personal_email_verification_runs WHERE (created_at AT TIME ZONE 'Asia/Dhaka')::date=(now() AT TIME ZONE 'Asia/Dhaka')::date)<5
 AND (SELECT count(*) FROM personal_email_verification_runs WHERE date_trunc('month',created_at AT TIME ZONE 'Asia/Dhaka')=date_trunc('month',now() AT TIME ZONE 'Asia/Dhaka'))<40))
 AND EXISTS(SELECT 1 FROM job_opportunities j WHERE j.contact_source='jd_explicit_application' AND lower(j.contact_email)=p.email AND j.application_instructions_hash=md5(j.description) AND j.ai_score>=75 AND j.published_at>now()-interval '30 days')
 ORDER BY (p.status='provider_pending') DESC,p.next_check_at,p.email LIMIT 1 FOR UPDATE OF p SKIP LOCKED
),updated AS(UPDATE personal_published_email_checks p SET check_token=gen_random_uuid()::text,check_started_at=now(),next_check_at=now()+interval '10 minutes',poll_count=CASE WHEN p.status='provider_pending' THEN poll_count+1 ELSE 0 END FROM candidate c WHERE p.email=c.email RETURNING p.*),
reserved AS(INSERT INTO personal_email_verification_runs(domain,email) SELECT domain,email FROM updated WHERE status<>'provider_pending')
SELECT * FROM updated;
