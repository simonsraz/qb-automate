ALTER TABLE outreach_emails DROP CONSTRAINT outreach_emails_status_check;
ALTER TABLE outreach_emails ADD CONSTRAINT outreach_emails_status_check
 CHECK(status IN('draft','approved','rejected','sending','sent','failed','uncertain','manual_apply'));
DO $migration$
DECLARE definition text;
BEGIN
 SELECT pg_get_functiondef('personal_save_application_instructions(jsonb)'::regprocedure) INTO definition;
 definition:=replace(definition,
  'status=''draft'',approved_at=NULL,',
  'status=CASE WHEN parsed->>''route''=''portal'' THEN ''manual_apply'' ELSE ''draft'' END,approved_at=NULL,');
 definition:=replace(definition,'e.status IN(''draft'',''approved'')','e.status IN(''draft'',''approved'',''manual_apply'')');
 -- Apply route classification even when generated subject/body are unchanged.
 definition:=replace(definition,
  'AND (e.subject IS DISTINCT FROM',
  'AND ((parsed->>''route''=''portal'' AND e.status<>''manual_apply'') OR (parsed->>''route''<>''portal'' AND e.status=''manual_apply'') OR e.subject IS DISTINCT FROM');
 EXECUTE definition;
END $migration$;
UPDATE outreach_emails e SET status='manual_apply',approved_at=NULL,
 last_error='Apply through the employer portal; email sending is unavailable.'
FROM job_opportunities j WHERE j.id=e.job_id AND e.attempt_count=0
 AND e.status IN('draft','approved') AND j.application_instructions->>'route'='portal';
