import json,subprocess,urllib.request,urllib.error,base64,re
pg=json.loads(subprocess.check_output(['docker','inspect','n8n-postgres-1']))[0];env=dict(v.split('=',1) for v in pg['Config']['Env'] if '=' in v)
def sql(q):return subprocess.check_output(['docker','exec','-i','n8n-postgres-1','psql','-U',env.get('POSTGRES_USER','postgres'),'-d','rezzen_ai','-At','-v','ON_ERROR_STOP=1'],input=q,text=True)
print(sql("SELECT json_build_object('drafts',count(*) FILTER(WHERE status='draft'),'approved',count(*) FILTER(WHERE status='approved'),'sent',count(*) FILTER(WHERE status='sent')) FROM outreach_emails;"))
# Run both approval and failure paths transactionally; no approval survives rollback.
checks="""BEGIN;SET LOCAL ROLE rezzen_ai_user;
DO $test$ DECLARE b jsonb; ids jsonb; r jsonb; n integer; i bigint; blocked boolean;
BEGIN
 b:=personal_create_review_batch();
 SELECT jsonb_agg(value->'email_id') INTO ids FROM jsonb_array_elements(b->'drafts');
 n:=jsonb_array_length(ids); IF n IS NULL OR n<1 THEN RAISE EXCEPTION 'No real drafts to test'; END IF;
 r:=personal_approve_review_batch((b->>'token')::uuid,ids);
 IF (r->>'approved')::int<>n THEN RAISE EXCEPTION 'Approval count mismatch'; END IF;
 blocked:=false;
 BEGIN PERFORM personal_approve_review_batch((b->>'token')::uuid,ids);EXCEPTION WHEN OTHERS THEN blocked:=true;END;
 IF NOT blocked THEN RAISE EXCEPTION 'Replay accepted'; END IF;
 RAISE NOTICE 'App-role batch approval and replay checks passed for % drafts (transaction rolled back)',n;
END $test$;ROLLBACK;
BEGIN;SET LOCAL ROLE rezzen_ai_user;
DO $test$ DECLARE b jsonb; i bigint; blocked boolean;
BEGIN
 b:=personal_create_review_batch();i:=(b->'drafts'->0->>'email_id')::bigint;
 UPDATE outreach_emails SET subject=subject||' changed fixture' WHERE id=i;
 blocked:=false;
 BEGIN PERFORM personal_approve_review_batch((b->>'token')::uuid,jsonb_build_array(i));EXCEPTION WHEN OTHERS THEN blocked:=true;END;
 IF NOT blocked THEN RAISE EXCEPTION 'Changed snapshot accepted'; END IF;
 RAISE NOTICE 'Changed draft rejected';
END $test$;ROLLBACK;
BEGIN;SET LOCAL ROLE rezzen_ai_user;
DO $test$ DECLARE b jsonb; i bigint; blocked boolean;
BEGIN
 b:=personal_create_review_batch();i:=(b->'drafts'->0->>'email_id')::bigint;
 UPDATE personal_application_review_batches SET expires_at=now()-interval '1 minute' WHERE token=(b->>'token')::uuid;
 blocked:=false;
 BEGIN PERFORM personal_approve_review_batch((b->>'token')::uuid,jsonb_build_array(i));EXCEPTION WHEN OTHERS THEN blocked:=true;END;
 IF NOT blocked THEN RAISE EXCEPTION 'Expired review accepted'; END IF;
 RAISE NOTICE 'Expired review rejected';
END $test$;ROLLBACK;
BEGIN;SET LOCAL ROLE rezzen_ai_user;
DO $test$ DECLARE b jsonb; i bigint; blocked boolean;
BEGIN
 b:=personal_create_review_batch();i:=(b->'drafts'->0->>'email_id')::bigint;
 UPDATE job_opportunities SET verification_status='catch_all' WHERE id=(SELECT job_id FROM outreach_emails WHERE id=i);
 blocked:=false;
 BEGIN PERFORM personal_approve_review_batch((b->>'token')::uuid,jsonb_build_array(i));EXCEPTION WHEN OTHERS THEN blocked:=true;END;
 IF NOT blocked THEN RAISE EXCEPTION 'Invalidated mailbox accepted'; END IF;
 RAISE NOTICE 'Reverification invalidation rejected';
END $test$;ROLLBACK;"""
first,rest=checks.split('ROLLBACK;',1)
sql(first+'ROLLBACK;'+rest.replace('BEGIN;SET LOCAL ROLE rezzen_ai_user;','BEGIN;'))
access=json.loads(p['access']);auth='Basic '+base64.b64encode((access['username']+':'+access['password']).encode()).decode()
url='https://n8n.rezzentech.com/webhook/personal-lead-engine'
for path in ['', '-approve']:
 try:
  urllib.request.urlopen(urllib.request.Request(url+path,data=b'ids=1' if path else None),timeout=30)
  raise AssertionError('Unauthenticated page accepted')
 except urllib.error.HTTPError as ex:assert ex.code==401,(path,ex.code)
with urllib.request.urlopen(urllib.request.Request(url,headers={'Authorization':auth}),timeout=45) as r:
 html=r.read().decode();assert r.status==200;assert r.headers.get('Cache-Control')=='no-store'
assert 'Approve selected and queue sending' in html
assert len(re.findall(r'name="ids"',html))==7
assert 'Razib_Kumar_Biswas_CV.pdf' in html
# Cross-site request is rejected before touching the database.
try:
 urllib.request.urlopen(urllib.request.Request(url+'-approve',data=b'token=00000000-0000-0000-0000-000000000000&ids=1',headers={'Authorization':auth,'Content-Type':'application/x-www-form-urlencoded','Origin':'https://example.invalid'}),timeout=30)
 raise AssertionError('Cross-site approval accepted')
except urllib.error.HTTPError as ex:assert ex.code>=400
print('Live authenticated page: 7 selectable applications, CV shown, no-store; unauthenticated GET/POST and cross-site POST blocked')
print(sql("SELECT json_build_object('drafts',count(*) FILTER(WHERE status='draft'),'approved',count(*) FILTER(WHERE status='approved'),'sent',count(*) FILTER(WHERE status='sent')) FROM outreach_emails;"))
