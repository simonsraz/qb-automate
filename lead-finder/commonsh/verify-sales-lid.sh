#!/bin/sh
python3 - <<'PY'
import json,subprocess,re,glob
c=json.loads(subprocess.check_output(['docker','inspect','n8n-postgres-1']))[0];e=dict(x.split('=',1) for x in c['Config']['Env'] if '=' in x)
def sql(q,db=None):return subprocess.check_output(['docker','exec','n8n-postgres-1','psql','-U',e.get('POSTGRES_USER','postgres'),'-d',db or e.get('POSTGRES_DB','n8n'),'-At','-c',q],text=True)
w=json.loads(sql("SELECT json_build_object('active',active,'versionId',\"versionId\",'activeVersionId',\"activeVersionId\",'nodes',nodes,'connections',connections) FROM workflow_entity WHERE id='SRlMHPqOA0V9KQRV'"))
nodes={n['name']:n for n in w['nodes']}
old=json.load(open(sorted(glob.glob('/root/qb-automate-backups/before-sales-lid-*.json'))[-1]))
changed=[n['name'] for n in old['nodes'] if nodes[n['name']]!=n]
assert set(changed)=={'Unresolved LID','Resolve LID'}
assert w['active'] and w['versionId']==w['activeVersionId']
assert nodes['Send LID Reply']['parameters']['to']=='={{ $json.lid }}'
assert nodes['Send text message']['parameters']['to']=='={{ $json.phone }}'
expr=nodes['LID Sales AI']['parameters']['jsonBody']
refs=set(re.findall(r"\$\('([^']+)'\)",expr))
assert refs <= {'LID Business Knowledge','Save LID Incoming'}
assert 'This chat has no verified phone number.' in expr
# Evaluate the actual AI expression with fixtures; do not call the AI or sender.
source=expr.strip().removeprefix('=').strip()[2:-2]
js="""const assert=require('assert');
const $=name=>({item:{json:name==='LID Business Knowledge'?{knowledge:{product:'fixture'}}:{history:[],sales_profile:{},special_offered:false,message:'fixture enquiry'}}});
const $json={approved:[]};const $now={setZone:()=>({toISODate:()=> '2026-12-30'})};
const request=JSON.parse(EXPRESSION);
assert.equal(request.messages.at(-1).content,'fixture enquiry');
assert(request.messages.some(x=>x.content.includes('fixture')));
assert.equal(request.response_format.type,'json_object');
console.log(JSON.stringify({ai_request_fixture:'passed',model:request.model}));""".replace('EXPRESSION','('+source+')')
print(subprocess.check_output(['docker','exec','n8n-n8n-1','node','-e',js],text=True).strip())
print(json.dumps({'active':w['active'],'published':True,'existing_nodes_changed':changed,'new_nodes':len(nodes)-len(old['nodes']),'ai_reference_nodes':sorted(refs),'customer_messages_sent_by_verifier':0}))
print(sql("SELECT json_build_object('test_records_remaining',(SELECT count(*) FROM whatsapp_lid_chats WHERE session_id='codex-lid-check'),'lid_chat_count',(SELECT count(*) FROM whatsapp_lid_chats));",'qb_whatsapp_crm').strip())
PY
