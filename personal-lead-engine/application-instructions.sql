ALTER TABLE job_opportunities ADD COLUMN IF NOT EXISTS application_instructions jsonb;
ALTER TABLE job_opportunities ADD COLUMN IF NOT EXISTS application_instructions_hash text;
GRANT UPDATE(application_instructions,application_instructions_hash) ON job_opportunities TO rezzen_ai_user;
CREATE TABLE IF NOT EXISTS personal_applicant_profile(singleton boolean PRIMARY KEY DEFAULT true CHECK(singleton),profile jsonb NOT NULL);
GRANT SELECT ON personal_applicant_profile TO rezzen_ai_user;
CREATE TABLE IF NOT EXISTS personal_published_email_checks(
 email text PRIMARY KEY,domain text NOT NULL,status text NOT NULL DEFAULT 'pending',
 checked_at timestamptz,next_check_at timestamptz NOT NULL DEFAULT now(),
 check_started_at timestamptz,check_token text,poll_count integer NOT NULL DEFAULT 0);
REVOKE ALL ON personal_published_email_checks FROM PUBLIC;
GRANT SELECT,INSERT,UPDATE ON personal_published_email_checks TO rezzen_ai_user;
GRANT UPDATE ON personal_automatic_application_approvals TO rezzen_ai_user;
CREATE OR REPLACE FUNCTION personal_application_instructions_ready(j job_opportunities) RETURNS boolean LANGUAGE sql STABLE AS $$
 SELECT coalesce(j.application_instructions_hash=md5(j.description)
 AND j.application_instructions->>'status'='ready' AND j.application_instructions->>'openai_checked'='true'
 AND j.application_instructions->>'version'='application-instructions-v1'
 AND j.application_instructions->>'profile_version'=(SELECT profile->>'version' FROM personal_applicant_profile WHERE singleton)
 AND j.application_instructions->>'route' IN('email','company_contact'),false)
$$;
CREATE OR REPLACE FUNCTION personal_explicit_email_route(j job_opportunities) RETURNS boolean LANGUAGE sql STABLE AS $$
 SELECT personal_application_instructions_ready(j)
 AND j.application_instructions->>'route'='email'
 AND lower(j.application_instructions->>'email')=lower(trim(j.contact_email))
 AND j.contact_source='jd_explicit_application'
$$;
GRANT EXECUTE ON FUNCTION personal_application_instructions_ready(job_opportunities),personal_explicit_email_route(job_opportunities) TO rezzen_ai_user;

CREATE OR REPLACE FUNCTION personal_save_application_instructions(items jsonb) RETURNS jsonb LANGUAGE plpgsql AS $$
DECLARE item jsonb;j job_opportunities%ROWTYPE;n integer:=0;contacts integer:=0;explicit_email text;parsed jsonb;
BEGIN
 PERFORM pg_advisory_xact_lock(827401);
 FOR item IN SELECT value FROM jsonb_array_elements(items) LOOP
  SELECT * INTO j FROM job_opportunities WHERE id=(item->>'id')::bigint FOR UPDATE;
  IF NOT FOUND OR md5(j.description)<>item->>'description_hash' THEN CONTINUE; END IF;
  parsed:=item->'instructions';explicit_email:=parsed->>'email';
  UPDATE job_opportunities SET application_instructions=parsed,application_instructions_hash=item->>'description_hash' WHERE id=j.id;
  n:=n+1;
  IF parsed->>'route'='email' AND explicit_email IS NOT NULL AND j.contact_processing_at IS NULL
   AND NOT EXISTS(SELECT 1 FROM outreach_emails e JOIN job_opportunities k ON k.id=e.job_id WHERE e.attempt_count>0 AND (e.job_id=j.id OR personal_company_key(k.company)=personal_company_key(j.company))) THEN
   UPDATE job_opportunities SET contact_email=explicit_email,contact_source='jd_explicit_application',contact_source_url=j.url,
    contact_score=90,contact_kind=CASE WHEN split_part(explicit_email,'@',1)~'^(hr|careers?|jobs?|hiring|recruitment)$' THEN 'role_based' ELSE 'named' END,
    contact_evidence=parsed->>'application_evidence',
    contact_status=CASE WHEN lower(coalesce(j.contact_email,''))=explicit_email THEN j.contact_status ELSE 'pending_review' END,
    verification_status=CASE WHEN lower(coalesce(j.contact_email,''))=explicit_email THEN j.verification_status ELSE 'unverified' END,
    verification_checked_at=CASE WHEN lower(coalesce(j.contact_email,''))=explicit_email THEN j.verification_checked_at ELSE NULL END,
    contact_reviewed_at=CASE WHEN lower(coalesce(j.contact_email,''))=explicit_email THEN j.contact_reviewed_at ELSE NULL END
   WHERE id=j.id;
   INSERT INTO personal_published_email_checks(email,domain)
    VALUES(explicit_email,split_part(explicit_email,'@',2)) ON CONFLICT DO NOTHING;
   contacts:=contacts+1;
  END IF;
  -- Regenerate only unattempted applications; never alter sent/uncertain messages.
  UPDATE outreach_emails e SET subject=parsed->>'subject',email_body=parsed->>'email_body',status=CASE WHEN parsed->>'route'='portal' THEN 'manual_apply' ELSE 'draft' END,approved_at=NULL,
   generated_at=now(),last_error=CASE WHEN parsed->>'status'<>'ready' THEN 'Missing application information: '||(parsed->'missing_fields')::text ELSE NULL END
   WHERE e.job_id=j.id AND e.attempt_count=0 AND e.status IN('draft','approved','manual_apply')
   AND ((parsed->>'route'='portal' AND e.status<>'manual_apply') OR (parsed->>'route'<>'portal' AND e.status='manual_apply') OR e.subject IS DISTINCT FROM parsed->>'subject' OR e.email_body IS DISTINCT FROM parsed->>'email_body' OR parsed->>'status'<>'ready');
 END LOOP;
 RETURN jsonb_build_object('parsed',n,'published_contacts',contacts);
END $$;
REVOKE ALL ON FUNCTION personal_save_application_instructions(jsonb) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION personal_save_application_instructions(jsonb) TO rezzen_ai_user;

CREATE TABLE IF NOT EXISTS personal_job_application_ai_runs(
 job_id bigint NOT NULL,description_hash text NOT NULL,profile_version text NOT NULL,
 created_at timestamptz NOT NULL DEFAULT now(),PRIMARY KEY(job_id,description_hash,profile_version));
GRANT SELECT,INSERT ON personal_job_application_ai_runs TO rezzen_ai_user;

GRANT UPDATE(subject,email_body,generated_at) ON outreach_emails TO rezzen_ai_user;
