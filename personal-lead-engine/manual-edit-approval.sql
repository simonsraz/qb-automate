CREATE TABLE IF NOT EXISTS personal_manual_edit_audit(
 id bigserial PRIMARY KEY,email_id bigint NOT NULL,created_at timestamptz NOT NULL DEFAULT now(),
 previous_instructions jsonb NOT NULL,approved_subject text NOT NULL,approved_body text NOT NULL);
REVOKE ALL ON personal_manual_edit_audit FROM PUBLIC;
GRANT SELECT,INSERT ON personal_manual_edit_audit TO rezzen_ai_user;
GRANT USAGE,SELECT ON SEQUENCE personal_manual_edit_audit_id_seq TO rezzen_ai_user;

CREATE OR REPLACE FUNCTION personal_create_edit_batch() RETURNS jsonb LANGUAGE plpgsql AS $$
DECLARE snapshots jsonb;t uuid;
BEGIN
 DELETE FROM personal_application_review_batches WHERE expires_at<now()-interval '1 day';
 SELECT coalesce(jsonb_agg(to_jsonb(r)),'[]') INTO snapshots FROM(
 SELECT e.id AS email_id,e.job_id,e.recipient_email,e.subject,e.email_body,j.company,j.title,j.url,
 j.application_instructions,j.verification_status,md5(j.description) AS description_hash,
 (SELECT profile->>'version' FROM personal_applicant_profile WHERE singleton) AS profile_version,
 md5(e.subject||e.email_body||e.recipient_email||coalesce(j.application_instructions::text,'')) AS fingerprint
 FROM outreach_emails e JOIN job_opportunities j ON j.id=e.job_id
 WHERE e.status='draft' AND e.attempt_count=0 ORDER BY e.id LIMIT 20)r;
 IF jsonb_array_length(snapshots)=0 THEN RETURN jsonb_build_object('drafts',snapshots);END IF;
 INSERT INTO personal_application_review_batches(snapshots) VALUES(snapshots) RETURNING token INTO t;
 RETURN jsonb_build_object('token',t,'drafts',snapshots);
END $$;

CREATE OR REPLACE FUNCTION personal_edit_and_approve(t uuid,eid bigint,subj text,body text) RETURNS jsonb LANGUAGE plpgsql AS $$
DECLARE batch personal_application_review_batches%ROWTYPE;e outreach_emails%ROWTYPE;
 j job_opportunities%ROWTYPE;snapshot jsonb;rules jsonb;v text;special jsonb;phrase text;
BEGIN
 PERFORM pg_advisory_xact_lock(827401);
 SELECT * INTO batch FROM personal_application_review_batches WHERE token=t FOR UPDATE;
 IF NOT FOUND OR batch.used_at IS NOT NULL OR batch.expires_at<=now() THEN RAISE EXCEPTION 'Review expired. Refresh and review again.';END IF;
 SELECT value INTO snapshot FROM jsonb_array_elements(batch.snapshots) WHERE (value->>'email_id')::bigint=eid;
 IF snapshot IS NULL THEN RAISE EXCEPTION 'Draft was not in this review.';END IF;
 SELECT * INTO e FROM outreach_emails WHERE id=eid FOR UPDATE;
 SELECT * INTO j FROM job_opportunities WHERE id=e.job_id FOR UPDATE;
 SELECT profile->>'version' INTO v FROM personal_applicant_profile WHERE singleton;
 IF e.status<>'draft' OR e.attempt_count<>0
 OR snapshot->>'fingerprint' IS DISTINCT FROM md5(e.subject||e.email_body||e.recipient_email||coalesce(j.application_instructions::text,''))
 OR snapshot->>'description_hash' IS DISTINCT FROM md5(j.description)
 OR snapshot->>'profile_version' IS DISTINCT FROM v THEN RAISE EXCEPTION 'Draft or profile changed. Refresh and review again.';END IF;
 rules:=j.application_instructions;
 IF rules->>'openai_checked' IS DISTINCT FROM 'true' OR j.application_instructions_hash IS DISTINCT FROM md5(j.description)
 OR rules->>'route' NOT IN('email','company_contact') OR rules->>'route' IS NULL
 THEN RAISE EXCEPTION 'Employer instructions must be parsed and allow email. Portal-only jobs cannot be queued.';END IF;
 IF EXISTS(SELECT 1 FROM jsonb_array_elements_text(coalesce(rules->'missing_fields','[]')) x
 WHERE x.value ~ 'ungrounded|recipient|subject|route|portal|special_text|incomplete|refus') THEN
 RAISE EXCEPTION 'Application routing or literal instructions need correction before approval.';END IF;
 IF length(trim(subj)) NOT BETWEEN 1 AND 220 OR subj ~ E'[\r\n]' OR length(trim(body)) NOT BETWEEN 101 AND 20000 THEN
 RAISE EXCEPTION 'Use a single-line subject and a complete application body.';END IF;
 IF rules->>'subject_required'='true' AND subj IS DISTINCT FROM rules->>'subject' THEN RAISE EXCEPTION 'Keep the employer-required subject exactly.';END IF;
 FOR special IN SELECT value FROM jsonb_array_elements(coalesce(rules->'extraction'->'special_text','[]')) LOOP
 IF position(special->>'text' IN CASE WHEN special->>'placement'='subject' THEN subj ELSE body END)=0 THEN
 RAISE EXCEPTION 'Keep all employer-required literal text.';END IF;
 IF special->>'placement'='body_start' AND left(body,length(special->>'text'))<>special->>'text'
 OR special->>'placement'='body_end' AND right(rtrim(body),length(special->>'text'))<>special->>'text' THEN
 RAISE EXCEPTION 'Keep required text at the employer-specified position.';END IF;
 END LOOP;
 FOR phrase IN SELECT value FROM jsonb_array_elements_text(coalesce(rules->'required_phrases','[]')) LOOP
 IF position(phrase IN body)=0 THEN RAISE EXCEPTION 'Keep all required application keywords.';END IF;
 END LOOP;
 IF EXISTS(SELECT 1 FROM outreach_emails other JOIN job_opportunities k ON k.id=other.job_id
 WHERE other.id<>eid AND (other.status IN('approved','sending','sent','uncertain') OR other.attempt_count>0)
 AND (lower(trim(other.recipient_email))=lower(trim(e.recipient_email)) OR personal_company_key(k.company)=personal_company_key(j.company))) THEN
 RAISE EXCEPTION 'A company or recipient duplicate is already queued or attempted.';END IF;
 INSERT INTO personal_manual_edit_audit(email_id,previous_instructions,approved_subject,approved_body) VALUES(eid,rules,subj,body);
 UPDATE job_opportunities SET application_instructions=rules||jsonb_build_object('subject',subj,'email_body',body,
 'status','ready','missing_fields','[]'::jsonb,'profile_version',v,'manually_reviewed',true,'manual_reviewed_at',now()),
 contact_status='approved',contact_reviewed_at=now() WHERE id=j.id;
 IF NOT EXISTS(SELECT 1 FROM personal_fast_eligible_jobs WHERE id=j.id)
 OR lower(trim(e.recipient_email)) IS DISTINCT FROM lower(trim(j.contact_email)) THEN
 RAISE EXCEPTION 'Mailbox, job age, company, geography or eligibility checks prevent sending.';END IF;
 UPDATE outreach_emails SET subject=subj,email_body=body,status='approved',approved_at=now(),last_error=NULL WHERE id=eid;
 UPDATE personal_application_review_batches SET used_at=now() WHERE token=t;
 RETURN jsonb_build_object('approved',1);
EXCEPTION WHEN raise_exception THEN RETURN jsonb_build_object('approved',0,'message',SQLERRM);
END $$;
REVOKE ALL ON FUNCTION personal_create_edit_batch(),personal_edit_and_approve(uuid,bigint,text,text) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION personal_create_edit_batch(),personal_edit_and_approve(uuid,bigint,text,text) TO rezzen_ai_user;
