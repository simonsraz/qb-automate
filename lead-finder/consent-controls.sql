CREATE OR REPLACE FUNCTION public.lead_phone_key(value text) RETURNS text LANGUAGE sql IMMUTABLE AS $$
 SELECT CASE WHEN d ~ '^01[3-9][0-9]{8}$' THEN '88'||d WHEN d LIKE '00%' THEN substring(d from 3) ELSE d END FROM (SELECT regexp_replace(coalesce(value,''),'[^0-9]','','g') d) q;
$$;
CREATE TABLE IF NOT EXISTS public.lead_consent_records(
 prospect_id bigint PRIMARY KEY REFERENCES prospects(id),
 status text NOT NULL CHECK(status IN ('granted','withdrawn')),
 consent_at timestamptz NOT NULL,source text NOT NULL,
 scope text NOT NULL CHECK(scope IN ('software_intro','demo_pricing','software_updates')),
 evidence text NOT NULL,recorded_at timestamptz NOT NULL DEFAULT now());
CREATE TABLE IF NOT EXISTS public.lead_contact_optouts(
 business_id bigint NOT NULL REFERENCES business_profiles(id),phone_key text NOT NULL,
 withdrawn_at timestamptz NOT NULL DEFAULT now(),source text NOT NULL,evidence text NOT NULL,
 PRIMARY KEY(business_id,phone_key));
CREATE TABLE IF NOT EXISTS public.lead_consent_events(
 id bigserial PRIMARY KEY,business_id bigint NOT NULL,prospect_id bigint,phone_key text NOT NULL,
 action text NOT NULL,consent_at timestamptz NOT NULL,source text NOT NULL,scope text,evidence text NOT NULL,recorded_at timestamptz NOT NULL DEFAULT now());
CREATE OR REPLACE FUNCTION public.lead_has_consent(prospect bigint,purpose text)
RETURNS boolean LANGUAGE sql STABLE AS $$
 SELECT EXISTS(SELECT 1 FROM prospects p JOIN potential_leads l ON l.prospect_id=p.id
 JOIN lead_consent_records c ON c.prospect_id=p.id
 WHERE p.id=prospect AND l.consent AND length(trim(coalesce(l.consent_evidence,'')))>0
 AND c.status='granted' AND c.scope=purpose AND length(trim(c.evidence))>=5
 AND NOT EXISTS(SELECT 1 FROM lead_contact_optouts o WHERE o.business_id=p.business_id AND o.phone_key=lead_phone_key(p.phone)));
$$;
CREATE OR REPLACE FUNCTION public.set_lead_consent(prospect bigint,action text,event_at timestamptz,origin text,purpose text,proof text)
RETURNS jsonb LANGUAGE plpgsql AS $$
DECLARE p prospects%ROWTYPE; key text;
BEGIN
 IF action NOT IN ('granted','withdrawn') OR action IS NULL THEN RAISE EXCEPTION 'Invalid consent status'; END IF;
 IF event_at IS NULL OR event_at>now()+interval '5 minutes' THEN RAISE EXCEPTION 'A valid consent date is required'; END IF;
 IF origin NOT IN ('website_form','phone_call','whatsapp_request','in_person','manual_optout') OR origin IS NULL THEN RAISE EXCEPTION 'Invalid consent source'; END IF;
 IF purpose NOT IN ('software_intro','demo_pricing','software_updates') OR purpose IS NULL THEN RAISE EXCEPTION 'Invalid consent purpose'; END IF;
 IF proof IS NULL OR length(trim(proof))<5 OR length(proof)>2000 THEN RAISE EXCEPTION 'Evidence must contain 5 to 2000 characters'; END IF;
 PERFORM 1 FROM business_profiles WHERE id=1 FOR UPDATE;
 SELECT * INTO p FROM prospects WHERE id=prospect AND business_id=1 AND source<>'manual_test' FOR UPDATE;
 IF NOT FOUND OR NULLIF(lead_phone_key(p.phone),'') IS NULL THEN RAISE EXCEPTION 'Lead with phone required'; END IF;
 key:=lead_phone_key(p.phone);
 IF EXISTS(SELECT 1 FROM lead_contact_optouts o WHERE o.business_id=1 AND o.phone_key=key AND o.withdrawn_at>=event_at) AND action='granted' THEN RAISE EXCEPTION 'New permission must be later than the opt-out'; END IF;
 INSERT INTO potential_leads(prospect_id,evidence,consent,consent_evidence)
 VALUES(p.id,'Consent recorded by lead viewer',action='granted',CASE WHEN action='granted' THEN proof END)
 ON CONFLICT(prospect_id) DO UPDATE SET consent=EXCLUDED.consent,consent_evidence=EXCLUDED.consent_evidence;
 INSERT INTO lead_consent_records(prospect_id,status,consent_at,source,scope,evidence)
 VALUES(p.id,action,event_at,origin,purpose,proof)
 ON CONFLICT(prospect_id) DO UPDATE SET status=EXCLUDED.status,consent_at=EXCLUDED.consent_at,source=EXCLUDED.source,scope=EXCLUDED.scope,evidence=EXCLUDED.evidence,recorded_at=now();
 IF action='withdrawn' THEN
 INSERT INTO lead_contact_optouts(business_id,phone_key,withdrawn_at,source,evidence) VALUES(1,key,event_at,origin,proof)
 ON CONFLICT(business_id,phone_key) DO UPDATE SET withdrawn_at=greatest(lead_contact_optouts.withdrawn_at,EXCLUDED.withdrawn_at),source=EXCLUDED.source,evidence=EXCLUDED.evidence;
 UPDATE potential_leads l SET consent=false,consent_evidence=NULL FROM prospects x WHERE x.id=l.prospect_id AND x.business_id=1 AND lead_phone_key(x.phone)=key;
 UPDATE whatsapp_outreach_logs SET status='cancelled',error_message='Recipient opted out',updated_at=now() WHERE business_id=1 AND lead_phone_key(phone)=key AND status IN ('pending','queued','sending');
 ELSE
 DELETE FROM lead_contact_optouts WHERE business_id=1 AND phone_key=key;
 END IF;
 INSERT INTO lead_consent_events(business_id,prospect_id,phone_key,action,consent_at,source,scope,evidence) VALUES(1,p.id,key,action,event_at,origin,purpose,proof);
 RETURN jsonb_build_object('ok',true,'prospect_id',p.id,'status',action,'phone',p.phone,'phone_key',key);
END;
$$;
CREATE OR REPLACE FUNCTION public.apply_inbound_optout(business bigint,event jsonb)
RETURNS jsonb LANGUAGE plpgsql AS $$
DECLARE text_value text; key text; optout boolean; suppressed boolean;
BEGIN
 IF business<>1 OR event->>'session'<>'137299' OR coalesce((event->>'is_test')::boolean,false) THEN RETURN event||jsonb_build_object('opted_out',false,'optout_request',false); END IF;
 key:=lead_phone_key(event->>'phone');
 IF key !~ '^[1-9][0-9]{6,14}$' THEN RETURN event||jsonb_build_object('opted_out',false,'optout_request',false); END IF;
 text_value:=lower(trim(regexp_replace(coalesce(event->>'text',''),'[[:space:]]+',' ','g')));
 optout:=text_value ~ '^(stop|unsubscribe|opt out|cancel messages|remove me|stop messaging me|do not message me|don''t message me|আর মেসেজ দিবেন না|আর মেসেজ দেবেন না|মেসেজ বন্ধ করুন|বন্ধ করুন)[.! ।]*$'
 OR text_value ~ '(please (stop messaging|stop sending|remove me)|do not (message|contact|send me)|don''t (message|contact|send me)|আর (মেসেজ|ম্যাসেজ|বার্তা) (দিবেন|দেবেন|পাঠাবেন) না|মেসেজ (পাঠানো )?বন্ধ করুন)';
 IF optout THEN
 PERFORM 1 FROM business_profiles WHERE id=business FOR UPDATE;
 IF NOT EXISTS(SELECT 1 FROM lead_consent_events WHERE business_id=business AND phone_key=key AND source='whatsapp_request' AND action='withdrawn' AND evidence='Inbound opt-out message: '||coalesce(event->>'id','')) THEN
 INSERT INTO lead_contact_optouts(business_id,phone_key,source,evidence) VALUES(business,key,'whatsapp_request','Explicit inbound opt-out')
 ON CONFLICT(business_id,phone_key) DO UPDATE SET withdrawn_at=now(),source=EXCLUDED.source,evidence=EXCLUDED.evidence;
 UPDATE potential_leads l SET consent=false,consent_evidence=NULL FROM prospects p WHERE p.id=l.prospect_id AND p.business_id=business AND lead_phone_key(p.phone)=key;
 UPDATE lead_consent_records c SET status='withdrawn',consent_at=now(),source='whatsapp_request',evidence='Explicit inbound opt-out',recorded_at=now() FROM prospects p WHERE p.id=c.prospect_id AND p.business_id=business AND lead_phone_key(p.phone)=key;
 INSERT INTO lead_consent_events(business_id,phone_key,action,consent_at,source,evidence) VALUES(business,key,'withdrawn',now(),'whatsapp_request','Inbound opt-out message: '||coalesce(event->>'id',''));
 UPDATE whatsapp_outreach_logs SET status='cancelled',error_message='Recipient opted out',updated_at=now() WHERE business_id=business AND lead_phone_key(phone)=key AND status IN ('pending','queued','sending');
 END IF;
 END IF;
 SELECT EXISTS(SELECT 1 FROM lead_contact_optouts o WHERE o.business_id=business AND o.phone_key=key) INTO suppressed;
 RETURN event||jsonb_build_object('opted_out',suppressed,'optout_request',optout);
END;
$$;