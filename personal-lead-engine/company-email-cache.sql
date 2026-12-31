CREATE TABLE IF NOT EXISTS personal_company_directory (
 company_key text PRIMARY KEY, company_name text NOT NULL,
 domain text, identity_status text NOT NULL DEFAULT 'pending',
 source_url text, evidence jsonb NOT NULL DEFAULT '{}',
 checked_at timestamptz, next_lookup_at timestamptz NOT NULL DEFAULT now(),
 lookup_token text, lookup_started_at timestamptz,
 CHECK(domain IS NULL OR domain ~ '^[a-z0-9.-]+[.][a-z]{2,}$')
);
CREATE TABLE IF NOT EXISTS personal_company_emails (
 domain text NOT NULL,email text NOT NULL,
 origin text NOT NULL CHECK(origin IN('published','generated','provider')),
 source_url text,evidence text,application_evidence boolean NOT NULL DEFAULT false,
 priority integer NOT NULL DEFAULT 50,
 status text NOT NULL DEFAULT 'pending',
 provider text,checked_at timestamptz,next_check_at timestamptz NOT NULL DEFAULT now(),
 check_token text,check_started_at timestamptz,poll_count integer NOT NULL DEFAULT 0,
 created_at timestamptz NOT NULL DEFAULT now(),
 PRIMARY KEY(domain,email),
 CHECK(email=lower(email) AND split_part(email,'@',2)=domain AND length(email)<=254)
);
CREATE TABLE IF NOT EXISTS personal_company_lookup_runs (
 company_key text NOT NULL,created_at timestamptz NOT NULL DEFAULT now()
);
CREATE TABLE IF NOT EXISTS personal_email_verification_runs (
 domain text NOT NULL,email text NOT NULL,created_at timestamptz NOT NULL DEFAULT now()
);
GRANT SELECT,INSERT,UPDATE ON personal_company_directory,personal_company_emails TO rezzen_ai_user;
GRANT SELECT,INSERT ON personal_company_lookup_runs,personal_email_verification_runs TO rezzen_ai_user;

CREATE OR REPLACE FUNCTION personal_company_key(value text) RETURNS text
LANGUAGE sql IMMUTABLE STRICT AS $$
 SELECT regexp_replace(regexp_replace(lower(value),'\m(inc|llc|ltd|limited|corp|corporation|pvt|plc|llp)\M[.]?','','g'),'[^a-z0-9]','','g')
$$;

CREATE OR REPLACE FUNCTION personal_refresh_company_cache() RETURNS integer
LANGUAGE plpgsql AS $$
DECLARE changed integer;
BEGIN
 INSERT INTO personal_company_directory(company_key,company_name)
 SELECT DISTINCT ON(personal_company_key(company)) personal_company_key(company),company
 FROM job_opportunities
 WHERE ai_score>=75 AND published_at>=now()-interval '30 days'
 AND ai_reason ~ ' [|] Location eligibility: (potentially_eligible|unknown)$'
 AND length(personal_company_key(company))>=3
 AND company NOT ILIKE '%requires review%'
 ORDER BY personal_company_key(company),id DESC
 ON CONFLICT DO NOTHING;

 WITH known AS(
 SELECT personal_company_key(j.company) AS company_key,
 regexp_replace(regexp_replace(lower(j.company_website),'^https://(www[.])?',''),'/$','') AS domain,
 j.url
 FROM job_opportunities j JOIN job_sources s ON s.id=j.source_id
 WHERE j.company_website ~ '^https://[a-zA-Z0-9.-]+/?$'
 AND (s.name='TheirStack' OR j.verification_status='valid')
 ), unique_domain AS(
 SELECT company_key,min(domain) AS domain,min(url) AS source_url FROM known
 GROUP BY company_key HAVING count(DISTINCT domain)=1)
 UPDATE personal_company_directory d SET domain=k.domain,identity_status='confirmed',
 source_url=k.source_url,evidence='{"source":"existing_provider_domain"}'::jsonb
 FROM unique_domain k WHERE k.company_key=d.company_key AND d.domain IS NULL;

 INSERT INTO personal_company_emails(domain,email,origin,source_url,evidence,status,provider,checked_at,next_check_at)
 SELECT DISTINCT ON(lower(j.contact_email)) d.domain,lower(j.contact_email),'provider',j.contact_source_url,
 j.contact_evidence,
 CASE WHEN j.verification_status='valid' AND j.verification_checked_at>now()-interval '30 days' THEN 'valid' ELSE 'pending' END,
 j.verification_provider,j.verification_checked_at,
 CASE WHEN j.verification_status='valid' AND j.verification_checked_at>now()-interval '30 days' THEN j.verification_checked_at+interval '30 days' ELSE now() END
 FROM job_opportunities j JOIN personal_company_directory d ON d.company_key=personal_company_key(j.company)
 WHERE d.identity_status='confirmed' AND lower(j.contact_email) ~ '^[a-z0-9._%+-]+@[a-z0-9.-]+[.][a-z]{2,}$'
 AND split_part(lower(j.contact_email),'@',2)=d.domain
 AND j.contact_email !~* '^(support|help|privacy|security|abuse|legal|sales|billing|noreply|no-reply|press|media)@'
 ORDER BY lower(j.contact_email),j.verification_checked_at DESC NULLS LAST
 ON CONFLICT DO NOTHING;

 UPDATE job_opportunities j SET company_website=COALESCE(NULLIF(j.company_website,''),'https://'||d.domain)
 FROM personal_company_directory d
 WHERE personal_company_key(j.company)=d.company_key AND d.identity_status='confirmed'
 AND NULLIF(trim(j.company_website),'') IS NULL;

 -- Reverification can revoke deliverability even for an already reviewed
 -- contact. Preserve approval only when the same address remains valid.
 UPDATE job_opportunities j SET
 verification_status=CASE WHEN e.status IN('valid','invalid','catch_all') THEN e.status ELSE 'unverified' END,
 verification_provider=e.provider,verification_checked_at=e.checked_at,
 contact_status=CASE WHEN e.status='valid' THEN j.contact_status ELSE 'needs_review' END,
 contact_reviewed_at=CASE WHEN e.status='valid' THEN j.contact_reviewed_at ELSE NULL END
 FROM personal_company_emails e
 WHERE lower(j.contact_email)=e.email AND e.checked_at>COALESCE(j.verification_checked_at,'epoch'::timestamptz);

 WITH best AS(
 SELECT DISTINCT ON(d.company_key) d.company_key,e.*
 FROM personal_company_directory d JOIN personal_company_emails e ON e.domain=d.domain
 WHERE d.identity_status='confirmed' AND e.status='valid' AND e.checked_at>now()-interval '30 days'
 ORDER BY d.company_key,e.application_evidence DESC,(e.origin='generated'),e.priority,e.checked_at DESC)
 UPDATE job_opportunities j SET contact_email=b.email,contact_source='company_cache_'||b.origin,
 contact_source_url=b.source_url,contact_status='pending_review',contact_score=80,
 verification_status='valid',verification_provider=b.provider,verification_checked_at=b.checked_at,
 contact_reviewed_at=NULL,contact_kind=CASE WHEN split_part(b.email,'@',1) ~ '^(careers?|jobs?|hr|info|contact|talent|hiring)$' THEN 'role_based' ELSE 'named' END,
 contact_evidence=json_build_object('origin',b.origin,'application_evidence',b.application_evidence,'source',b.source_url,'evidence',b.evidence)::text
 FROM best b WHERE personal_company_key(j.company)=b.company_key
 AND j.ai_score>=75 AND j.published_at>=now()-interval '30 days'
 AND j.ai_reason ~ ' [|] Location eligibility: (potentially_eligible|unknown)$'
 AND j.ai_reason NOT LIKE '%Manual application required%'
 AND (NULLIF(trim(j.company_website),'') IS NULL OR
 regexp_replace(regexp_replace(lower(j.company_website),'^https://(www[.])?',''),'/$','')=b.domain)
 AND NULLIF(trim(j.contact_email),'') IS NULL
 AND j.contact_processing_at IS NULL;
 GET DIAGNOSTICS changed=ROW_COUNT;
 RETURN changed;
END $$;
GRANT EXECUTE ON FUNCTION personal_refresh_company_cache() TO rezzen_ai_user;
