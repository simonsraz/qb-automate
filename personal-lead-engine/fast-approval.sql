CREATE OR REPLACE VIEW personal_fast_eligible_jobs AS
SELECT j.* FROM job_opportunities j
WHERE j.ai_status='analyzed' AND j.ai_score>=75 AND j.contact_score>=80
AND j.published_at>=now()-interval '30 days'
AND j.contact_status IN('pending_review','approved')
AND j.verification_status='valid' AND j.verification_checked_at>now()-interval '30 days'
AND j.ai_reason LIKE 'Category:%'
AND split_part(j.ai_reason,' | ',3) IN('Location: potentially_eligible','Location: unknown')
AND j.ai_reason ~ ' [|] Location eligibility: (potentially_eligible|unknown)$'
AND j.ai_reason NOT LIKE '%Manual application required%'
AND j.ai_reason NOT LIKE '%Budget requires manual review%'
AND NULLIF(trim(j.contact_source_url),'') IS NOT NULL
AND NULLIF(trim(j.company),'') IS NOT NULL
AND j.contact_email ~* '^[a-z0-9._%+-]+@[a-z0-9.-]+[.][a-z]{2,}$'
AND j.contact_email !~* '^(support|help|security|privacy|abuse|legal|billing|press|media|noreply|no-reply|sales|accessibility|accommodation|investor)@'
AND split_part(lower(trim(j.contact_email)),'@',2)=regexp_replace(split_part(regexp_replace(lower(trim(j.company_website)),'^https?://',''),'/',1),'^www[.]','')
AND NOT EXISTS(SELECT 1 FROM outreach_emails e JOIN job_opportunities k ON k.id=e.job_id
 WHERE e.attempt_count>0 AND (lower(trim(e.recipient_email))=lower(trim(j.contact_email)) OR personal_company_key(k.company)=personal_company_key(j.company)));

CREATE OR REPLACE VIEW personal_fast_review_drafts AS
SELECT e.id AS email_id,e.job_id,e.recipient_email,e.subject,e.email_body,e.generated_at,
j.company,j.title,j.url,j.company_website,j.ai_score,j.ai_reason,j.description,
j.contact_source,j.contact_source_url,j.contact_evidence,j.contact_kind,j.verification_status,j.verification_checked_at,
substring(j.ai_reason from 'Location eligibility: ([a-z_]+)$') AS location_status
FROM outreach_emails e JOIN personal_fast_eligible_jobs j ON j.id=e.job_id
WHERE e.status='draft' AND e.attempt_count=0
AND lower(trim(e.recipient_email))=lower(trim(j.contact_email));

CREATE TABLE IF NOT EXISTS personal_application_review_batches(
 token uuid PRIMARY KEY DEFAULT gen_random_uuid(),created_at timestamptz NOT NULL DEFAULT now(),
 expires_at timestamptz NOT NULL DEFAULT now()+interval '30 minutes',used_at timestamptz,
 snapshots jsonb NOT NULL);
REVOKE ALL ON personal_application_review_batches FROM PUBLIC;
GRANT SELECT,INSERT,UPDATE,DELETE ON personal_application_review_batches TO rezzen_ai_user;
GRANT SELECT ON personal_fast_eligible_jobs,personal_fast_review_drafts TO rezzen_ai_user;

CREATE OR REPLACE FUNCTION personal_create_review_batch() RETURNS jsonb LANGUAGE plpgsql AS $$
DECLARE snapshots jsonb; t uuid;
BEGIN
 DELETE FROM personal_application_review_batches WHERE expires_at<now()-interval '1 day';
 SELECT coalesce(jsonb_agg(to_jsonb(r)),'[]'::jsonb) INTO snapshots
 FROM(SELECT * FROM personal_fast_review_drafts ORDER BY ai_score DESC,email_id LIMIT 20)r;
 IF jsonb_array_length(snapshots)=0 THEN RETURN jsonb_build_object('drafts',snapshots); END IF;
 INSERT INTO personal_application_review_batches(snapshots) VALUES(snapshots) RETURNING token INTO t;
 RETURN jsonb_build_object('token',t,'drafts',snapshots);
END $$;

CREATE OR REPLACE FUNCTION personal_approve_review_batch(t uuid,ids jsonb) RETURNS jsonb LANGUAGE plpgsql AS $$
DECLARE batch personal_application_review_batches%ROWTYPE; wanted integer; changed integer; rowrecord record;
BEGIN
 IF jsonb_typeof(ids)<>'array' OR jsonb_array_length(ids)<1 OR jsonb_array_length(ids)>20 THEN
  RAISE EXCEPTION 'Select between 1 and 20 applications'; END IF;
 PERFORM pg_advisory_xact_lock(827416);
 SELECT * INTO batch FROM personal_application_review_batches WHERE token=t FOR UPDATE;
 IF NOT FOUND OR batch.used_at IS NOT NULL OR batch.expires_at<=now() THEN
  RAISE EXCEPTION 'Review expired or already used. Refresh the page.'; END IF;
 SELECT count(DISTINCT value::bigint) INTO wanted FROM jsonb_array_elements_text(ids);
 IF wanted<>jsonb_array_length(ids) THEN RAISE EXCEPTION 'Duplicate selection'; END IF;
 -- Lock before comparing the exact job, recipient, and draft the user reviewed.
 PERFORM 1 FROM outreach_emails e JOIN job_opportunities j ON j.id=e.job_id
 WHERE e.id IN(SELECT value::bigint FROM jsonb_array_elements_text(ids)) FOR UPDATE OF e,j;
 SELECT count(*) INTO changed FROM personal_fast_review_drafts d
 WHERE d.email_id IN(SELECT value::bigint FROM jsonb_array_elements_text(ids))
 AND batch.snapshots @> jsonb_build_array(to_jsonb(d));
 IF changed<>wanted THEN RAISE EXCEPTION 'An application changed or is no longer eligible. Refresh and review again.'; END IF;
 IF EXISTS(SELECT 1 FROM personal_fast_review_drafts d WHERE d.email_id IN(SELECT value::bigint FROM jsonb_array_elements_text(ids))
 GROUP BY lower(trim(d.recipient_email)) HAVING count(*)>1)
 OR EXISTS(SELECT 1 FROM personal_fast_review_drafts d WHERE d.email_id IN(SELECT value::bigint FROM jsonb_array_elements_text(ids))
 GROUP BY personal_company_key(d.company) HAVING count(*)>1) THEN RAISE EXCEPTION 'Select only one application per company and recipient'; END IF;
 UPDATE job_opportunities j SET contact_status='approved',contact_reviewed_at=now()
 FROM outreach_emails e WHERE e.job_id=j.id AND e.id IN(SELECT value::bigint FROM jsonb_array_elements_text(ids));
 UPDATE outreach_emails SET status='approved',approved_at=now()
 WHERE id IN(SELECT value::bigint FROM jsonb_array_elements_text(ids)) AND status='draft' AND attempt_count=0;
 GET DIAGNOSTICS changed=ROW_COUNT;
 UPDATE personal_application_review_batches SET used_at=now() WHERE token=t;
 RETURN jsonb_build_object('approved',changed);
END $$;
REVOKE ALL ON FUNCTION personal_create_review_batch(),personal_approve_review_batch(uuid,jsonb) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION personal_create_review_batch(),personal_approve_review_batch(uuid,jsonb) TO rezzen_ai_user;
