BEGIN;
DO $test$
DECLARE target bigint; phone_value text; event jsonb; test_result jsonb; initial_events bigint;
BEGIN
 PERFORM 1 FROM business_profiles WHERE id=1 FOR UPDATE;
 SELECT id,phone INTO STRICT target,phone_value FROM prospects WHERE business_id=1 AND source<>'manual_test' AND phone IS NOT NULL LIMIT 1;
 DELETE FROM lead_contact_optouts WHERE business_id=1 AND phone_key=lead_phone_key(phone_value);
 PERFORM set_lead_consent(target,'granted',now(),'phone_call','software_intro','Synthetic consent test; rolled back');
 IF NOT lead_has_consent(target,'software_intro') OR lead_has_consent(target,'demo_pricing') THEN RAISE EXCEPTION 'Purpose eligibility regression'; END IF;
 PERFORM set_lead_consent(target,'withdrawn',now(),'manual_optout','software_intro','Synthetic withdrawal test; rolled back');
 IF lead_has_consent(target,'software_intro') THEN RAISE EXCEPTION 'Withdrawal did not block'; END IF;
 BEGIN
 PERFORM set_lead_consent(target,'granted',now()-interval '1 day','phone_call','software_intro','Old evidence must not override opt-out');
 RAISE EXCEPTION 'Old grant incorrectly accepted' USING ERRCODE='23514';
 EXCEPTION WHEN raise_exception THEN NULL;
 END;
 PERFORM set_lead_consent(target,'granted',now()+interval '1 second','phone_call','software_intro','Synthetic renewed permission test');
 IF NOT lead_has_consent(target,'software_intro') THEN RAISE EXCEPTION 'New permission rejected'; END IF;
 event:=jsonb_build_object('phone',phone_value,'session','137299','text','STOP','id','synthetic-optout-test','is_test',false);
 test_result:=apply_inbound_optout(1,event);
 IF NOT (test_result->>'opted_out')::boolean OR lead_has_consent(target,'software_intro') THEN RAISE EXCEPTION 'STOP did not withdraw'; END IF;
 SELECT count(*) INTO initial_events FROM lead_consent_events;
 PERFORM apply_inbound_optout(1,event);
 IF (SELECT count(*) FROM lead_consent_events)<>initial_events THEN RAISE EXCEPTION 'Duplicate opt-out not idempotent'; END IF;
 test_result:=apply_inbound_optout(1,event||jsonb_build_object('text','Hello','id','synthetic-normal-test'));
 IF NOT (test_result->>'opted_out')::boolean THEN RAISE EXCEPTION 'Ordinary reply cleared suppression'; END IF;
 test_result:=apply_inbound_optout(1,jsonb_build_object('phone','+999000000002','session','137299','text','মেসেজ বন্ধ করুন','id','synthetic-bangla-test','is_test',false));
 IF NOT (test_result->>'opted_out')::boolean THEN RAISE EXCEPTION 'Bangla optout not detected'; END IF;
 test_result:=apply_inbound_optout(1,jsonb_build_object('phone','+999000000003','session','other','text','STOP','id','synthetic-other-test','is_test',false));
 IF (test_result->>'opted_out')::boolean THEN RAISE EXCEPTION 'Other session affected'; END IF;
 RAISE NOTICE 'PASS: purpose matching, withdrawal, old/new permission, STOP, duplicate events, continued suppression, Bangla, session scoping';
END $test$;
ROLLBACK;