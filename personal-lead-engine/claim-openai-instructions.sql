WITH lock AS MATERIALIZED(SELECT pg_try_advisory_xact_lock(827419) AS ok),candidate AS(
 SELECT j.* FROM job_opportunities j,lock
 WHERE lock.ok AND j.ai_score>=75 AND j.published_at>=now()-interval '30 days'
 AND j.ai_reason ~ ' [|] Location eligibility: (potentially_eligible|unknown)$'
 AND NOT EXISTS(SELECT 1 FROM outreach_emails e WHERE e.job_id=j.id AND e.attempt_count>0)
 AND NOT EXISTS(SELECT 1 FROM personal_job_application_ai_runs r WHERE r.job_id=j.id AND r.description_hash=md5(j.description) AND r.profile_version=(SELECT profile->>'version' FROM personal_applicant_profile WHERE singleton))
 AND (SELECT count(*) FROM personal_job_application_ai_runs WHERE (created_at AT TIME ZONE 'Asia/Dhaka')::date=(now() AT TIME ZONE 'Asia/Dhaka')::date)<50
 ORDER BY (j.id=32668) DESC,EXISTS(SELECT 1 FROM outreach_emails e WHERE e.job_id=j.id AND e.status='approved') DESC,(j.description LIKE '%@%') DESC,j.ai_score DESC,j.id
 LIMIT 1 FOR UPDATE OF j SKIP LOCKED
),reserved AS(INSERT INTO personal_job_application_ai_runs(job_id,description_hash,profile_version)
 SELECT id,md5(description),(SELECT profile->>'version' FROM personal_applicant_profile WHERE singleton) FROM candidate ON CONFLICT DO NOTHING RETURNING job_id)
SELECT j.*,md5(j.description) AS description_hash,(SELECT profile FROM personal_applicant_profile WHERE singleton) AS applicant_profile
FROM candidate j JOIN reserved r ON r.job_id=j.id;
