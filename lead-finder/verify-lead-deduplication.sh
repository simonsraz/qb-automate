#!/bin/sh
python3 - <<'PY'
import json,subprocess
c=json.loads(subprocess.check_output(['docker','inspect','n8n-postgres-1']))[0];env=dict(v.split('=',1) for v in c['Config']['Env'] if '=' in v)
def sql(q):return subprocess.check_output(['docker','exec','n8n-postgres-1','psql','-U',env.get('POSTGRES_USER','postgres'),'-d','universal_lead_engine','-v','ON_ERROR_STOP=1','-At','-c',q],text=True)
print(sql("""WITH keys AS (SELECT external_id,lower(regexp_replace(trim(name),'[[:space:]]+',' ','g')) n,lower(regexp_replace(trim(address),'[[:space:]]+',' ','g')) a,CASE WHEN regexp_replace(phone,'[^0-9]','','g') ~ '^01[3-9][0-9]{8}$' THEN '88'||regexp_replace(phone,'[^0-9]','','g') WHEN regexp_replace(phone,'[^0-9]','','g') LIKE '00%' THEN substring(regexp_replace(phone,'[^0-9]','','g') from 3) ELSE regexp_replace(phone,'[^0-9]','','g') END ph FROM prospects WHERE business_id=1 AND source<>'manual_test') SELECT json_build_object('duplicate_external_id_groups',(SELECT count(*) FROM (SELECT external_id FROM keys WHERE NULLIF(trim(external_id),'') IS NOT NULL GROUP BY external_id HAVING count(*)>1) x),'duplicate_name_address_groups',(SELECT count(*) FROM (SELECT n,a FROM keys WHERE NULLIF(a,'') IS NOT NULL GROUP BY n,a HAVING count(*)>1) x),'duplicate_phone_groups',(SELECT count(*) FROM (SELECT ph FROM keys WHERE NULLIF(ph,'') IS NOT NULL GROUP BY ph HAVING count(*)>1) x));"""))
print(sql(r"""BEGIN;
DO $test$
DECLARE q public.lead_search_queue_v7%ROWTYPE; r public.prospects%ROWTYPE; run bigint; before_count bigint; result jsonb;
BEGIN
PERFORM 1 FROM business_profiles WHERE id=1 FOR UPDATE;
SELECT * INTO STRICT q FROM lead_search_queue_v7 WHERE business_id=1 AND scope='live' LIMIT 1 FOR UPDATE;
SELECT * INTO STRICT r FROM prospects WHERE business_id=1 AND source<>'manual_test' AND NULLIF(trim(address),'') IS NOT NULL AND phone ~ '^\+8801[3-9][0-9]{8}$' LIMIT 1;
SELECT max(id) INTO run FROM discovery_runs WHERE business_id=1;
UPDATE lead_search_queue_v7 SET lease_run_id=run,lease_until=now()+interval '5 minutes' WHERE id=q.id;
SELECT count(*) INTO before_count FROM prospects WHERE business_id=1;
result:=v7_finish(jsonb_build_object('business_id',1,'job_id',q.id,'run_id',run,'page',q.page,'storage_approved',true,'contact_storage_approved',true,'results',jsonb_build_array(
jsonb_build_object('external_id',r.external_id,'name','duplicate test changed name','address','duplicate test changed address','status','discovered'),
jsonb_build_object('external_id','duplicate-rollback-test-name','name','  '||upper(r.name)||'  ','address','  '||upper(r.address)||'  ','status','discovered'),
jsonb_build_object('external_id','duplicate-rollback-test-phone','name','duplicate test phone','address','duplicate test phone address','phone',r.phone,'status','discovered')),'urls','[]'::jsonb,'page_keys','[]'::jsonb,'max_pages',1,'refresh_days',30,'raw_count',3));
IF (result->>'prospects_saved')::int<>0 OR (SELECT count(*) FROM prospects WHERE business_id=1)<>before_count THEN RAISE EXCEPTION 'Duplicate storage regression'; END IF;
RAISE NOTICE 'PASS: existing Place ID, normalized name/address, and phone all skipped; zero new leads';
END $test$;
ROLLBACK;"""))
print(json.dumps({'duplicate_save_tests_passed':3,'test_changes_rolled_back':True,'google_requests':0,'whatsapp_messages':0}))
PY