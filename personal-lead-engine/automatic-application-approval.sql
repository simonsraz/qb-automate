CREATE TABLE IF NOT EXISTS personal_automatic_application_approvals(
 email_id bigint PRIMARY KEY REFERENCES outreach_emails(id),job_id bigint NOT NULL,
 approved_at timestamptz NOT NULL DEFAULT now(),mode text NOT NULL DEFAULT 'automatic_screening',
 verification_checked_at timestamptz NOT NULL,reason text NOT NULL);
REVOKE ALL ON personal_automatic_application_approvals FROM PUBLIC;
GRANT SELECT,INSERT ON personal_automatic_application_approvals TO rezzen_ai_user;
CREATE OR REPLACE FUNCTION personal_queue_screened_applications() RETURNS integer LANGUAGE plpgsql AS $$
DECLARE candidate record; total integer:=0;
BEGIN
 -- Same lock as the sender: promotion and send claims cannot race.
 IF NOT pg_try_advisory_xact_lock(827401) THEN RETURN 0; END IF;
 FOR candidate IN
  SELECT e.id,e.job_id,e.recipient_email,j.company,j.verification_checked_at
  FROM outreach_emails e JOIN personal_fast_eligible_jobs j ON j.id=e.job_id
  WHERE e.status='draft' AND e.attempt_count=0 AND e.ai_model='verified-skill-template'
  AND length(trim(e.subject))>0 AND length(trim(e.email_body))>100
  AND lower(trim(e.recipient_email))=lower(trim(j.contact_email))
  ORDER BY j.ai_score DESC,e.id LIMIT 20 FOR UPDATE OF e SKIP LOCKED
 LOOP
  IF EXISTS(SELECT 1 FROM outreach_emails other JOIN job_opportunities k ON k.id=other.job_id
   WHERE other.id<>candidate.id AND (other.status IN('approved','sending','sent','uncertain') OR other.attempt_count>0)
   AND (lower(trim(other.recipient_email))=lower(trim(candidate.recipient_email))
    OR personal_company_key(k.company)=personal_company_key(candidate.company))) THEN CONTINUE; END IF;
  -- Lock/recheck current job eligibility and recipient before approval.
  PERFORM 1 FROM job_opportunities WHERE id=candidate.job_id FOR UPDATE;
  IF NOT EXISTS(SELECT 1 FROM personal_fast_eligible_jobs j WHERE j.id=candidate.job_id
   AND lower(trim(j.contact_email))=lower(trim(candidate.recipient_email))) THEN CONTINUE; END IF;
  UPDATE job_opportunities SET contact_status='approved',contact_reviewed_at=now() WHERE id=candidate.job_id;
  UPDATE outreach_emails SET status='approved',approved_at=now()
   WHERE id=candidate.id AND status='draft' AND attempt_count=0;
  INSERT INTO personal_automatic_application_approvals(email_id,job_id,verification_checked_at,reason)
  VALUES(candidate.id,candidate.job_id,candidate.verification_checked_at,
   'User-authorized automatic screening: fresh valid mailbox, exact company domain, eligible recent job, supported-skill template, no portal-only route, no company/recipient duplicate');
  total:=total+1;
 END LOOP;
 RETURN total;
END $$;
REVOKE ALL ON FUNCTION personal_queue_screened_applications() FROM PUBLIC;
GRANT EXECUTE ON FUNCTION personal_queue_screened_applications() TO rezzen_ai_user;
