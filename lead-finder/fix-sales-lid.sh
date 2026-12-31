#!/bin/sh
python3 /dev/fd/3 3<<'PY'
import json,sys,base64,subprocess,urllib.request,datetime,os,copy,uuid,re
p=json.loads(base64.b64decode(sys.stdin.read()))
pg=json.loads(subprocess.check_output(['docker','inspect','n8n-postgres-1']))[0]; env=dict(v.split('=',1) for v in pg['Config']['Env'] if '=' in v)
def sql(q):
 return subprocess.check_output(['docker','exec','n8n-postgres-1','psql','-U',env.get('POSTGRES_USER','postgres'),'-d','qb_whatsapp_crm','-v','ON_ERROR_STOP=1','-At','-c',q],text=True)
c=json.loads(subprocess.check_output(['docker','inspect','n8n-n8n-1']))[0]; ip=next(v['IPAddress'] for v in c['NetworkSettings']['Networks'].values() if v.get('IPAddress'))
def api(path,method='GET',body=None):
 req=urllib.request.Request('http://'+ip+':5678/api/v1/'+path,method=method,data=json.dumps(body).encode() if body is not None else None,headers={'X-N8N-API-KEY':p['key'],'Content-Type':'application/json'})
 with urllib.request.urlopen(req,timeout=60) as r:return json.load(r)
w=api('workflows/SRlMHPqOA0V9KQRV')
def node(name):return next(n for n in w['nodes'] if n['name']==name)
assert not any(n['name']=='LID Reply Gate' for n in w['nodes']), 'Already deployed; inspect first'
assert 'manual review required' in node('Unresolved LID')['parameters']['jsCode']
backup='/root/qb-automate-backups/before-sales-lid-'+datetime.datetime.now(datetime.timezone.utc).strftime('%Y%m%dT%H%M%SZ')+'.json'
with os.fdopen(os.open(backup,os.O_WRONLY|os.O_CREAT|os.O_EXCL,0o600),'w') as f:json.dump(w,f)
cred=node('Save Incoming')['credentials']
def add(name,typ,params,version=2,credentials=None):
 n={'id':str(uuid.uuid4()),'name':name,'type':typ,'typeVersion':version,'position':[1800+len(added)*240,2400],'parameters':params}
 if credentials:n['credentials']=credentials
 w['nodes'].append(n);added.append(n);return n
def code(name,source):return add(name,'n8n-nodes-base.code',{'jsCode':source})
def db(name,query,values):return add(name,'n8n-nodes-base.postgres',{'operation':'executeQuery','query':query,'options':{'queryReplacement':values}},2.6,cred)
def clone(old,new):
 n=copy.deepcopy(node(old));n['id']=str(uuid.uuid4());n['name']=new;n['position']=[1800+len(added)*240,2400];w['nodes'].append(n);added.append(n);return n
def connect(a,b):w['connections'][a]={'main':[[{'node':b,'type':'main','index':0}]]}
added=[]
schema="""
CREATE TABLE IF NOT EXISTS public.whatsapp_lid_chats (
 session_id text NOT NULL, lid text NOT NULL CHECK(lid ~ '^[0-9]+@lid$'),
 opted_out boolean NOT NULL DEFAULT false, human_paused boolean NOT NULL DEFAULT false,
 updated_at timestamptz NOT NULL DEFAULT now(), PRIMARY KEY(session_id,lid));
CREATE TABLE IF NOT EXISTS public.whatsapp_lid_messages (
 session_id text NOT NULL, lid text NOT NULL, message_id text NOT NULL,
 direction text NOT NULL CHECK(direction IN ('incoming','outgoing','human')),
 message text NOT NULL, status text NOT NULL DEFAULT 'received',
 provider_id text, created_at timestamptz NOT NULL DEFAULT now(),
 PRIMARY KEY(session_id,lid,message_id),
 FOREIGN KEY(session_id,lid) REFERENCES public.whatsapp_lid_chats(session_id,lid));
GRANT SELECT,INSERT,UPDATE ON public.whatsapp_lid_chats,public.whatsapp_lid_messages TO qb_crm_user;
"""
# Never put a LID into a phone field or a phone-based opt-out table.
node('Unresolved LID')['parameters']['jsCode']=r"""const x=$('Normalize').item.json;
if (!/^\d+@lid$/.test(x.lid||'') || x.remote_jid!==x.lid || x.session!=='137299' || x.phone) throw new Error('Invalid LID fallback identity');
return [{json:{...x,phone:null,lid_only:true}}];"""
node('Unresolved LID')['parameters'].pop('mode',None)
node('Resolve LID')['onError']='continueRegularOutput'
node('Resolve LID')['parameters']['requestOptions']={'retryOnFail':False}
contact=clone('Fetch WhatsApp Contacts','Fetch LID Contact')
contact['parameters']['contactJid']['value']='={{ $json.lid }}'
contact['parameters']['requestOptions']={'retryOnFail':False}
code('LID Contact Gate',r"""const x=$('Unresolved LID').item.json,c=$json;
const error=String(c.error?.message||c.error||'');
// A missing contact (422) is supported; other lookup errors stay blocked.
if (!/\b422\b/.test(error)) {
 if(c.error||c.success===false||c.id!==x.lid||!Object.prototype.hasOwnProperty.call(c,'name')) return [];
 if(String(c.name||'').trim()) return [];
}
const text=String(x.text||'').trim().replace(/\s+/g,' ');
const opted_out=/^(stop|unsubscribe|opt[ -]?out|cancel messages|remove me|stop messaging me|don't (?:call|message|contact)(?: me)?|do not (?:call|message|contact)(?: me)?|বন্ধ|বন্ধ করুন|মেসেজ বন্ধ|মেসেজ বন্ধ করুন|আর মেসেজ দিবেন না|আর মেসেজ দেবেন না|আর যোগাযোগ করবেন না)[.!।\s]*$/i.test(text)
 || /(please (stop messaging|stop sending|remove me)|do not (message|contact|send me)|don't (message|contact|send me)|আর (মেসেজ|ম্যাসেজ|বার্তা) (দিবেন|দেবেন|পাঠাবেন) না|মেসেজ (পাঠানো )?বন্ধ করুন)/i.test(text);
return [{json:{...x,opted_out}}];""")
db('Save LID Incoming',"""WITH state AS (
 INSERT INTO whatsapp_lid_chats(session_id,lid,opted_out) VALUES($1,$2,$5::boolean)
 ON CONFLICT(session_id,lid) DO UPDATE SET opted_out=whatsapp_lid_chats.opted_out OR EXCLUDED.opted_out,updated_at=now()
 RETURNING opted_out,human_paused
), saved AS (
 INSERT INTO whatsapp_lid_messages(session_id,lid,message_id,direction,message)
 VALUES($1,$2,$3,'incoming',$4) ON CONFLICT DO NOTHING RETURNING message_id
)
SELECT $1::text AS session,$2::text AS lid,$3::text AS incoming_id,$4::text AS message,
 COALESCE((SELECT jsonb_agg(jsonb_build_object('direction',direction,'text',message) ORDER BY created_at,message_id)
 FROM (SELECT * FROM whatsapp_lid_messages WHERE session_id=$1 AND lid=$2 ORDER BY created_at DESC,message_id DESC LIMIT 29) h),'[]'::jsonb)
 ||jsonb_build_array(jsonb_build_object('direction','incoming','text',$4::text)) AS history,
 '{}'::jsonb AS sales_profile,false AS special_offered
FROM state,saved WHERE NOT state.opted_out AND NOT state.human_paused AND length(trim($4::text))>0;""",
"={{ [$json.session,$json.lid,$json.id,$json.text,$json.opted_out] }}")
knowledge=clone('Business Knowledge','LID Business Knowledge')
faq=clone('Load Approved Knowledge','LID Approved Knowledge');faq['parameters']['options']['queryReplacement']="={{ [$('Save LID Incoming').item.json.message] }}"
ai=clone('OpenAI Bangla','LID Sales AI')
ai['parameters']['jsonBody']=ai['parameters']['jsonBody'].replace("$('Business Knowledge')","$('LID Business Knowledge')").replace("$('History')","$('Save LID Incoming')").replace("$('Save Incoming')","$('Save LID Incoming')")
# Keep the same sales policies; phone-dependent actions are handled by the main agent only.
ai['parameters']['jsonBody']=ai['parameters']['jsonBody'].replace('RAIHAN V3.0 — FIXED CORE','RAIHAN V3.0 — FIXED CORE\nThis chat has no verified phone number. Answer sales enquiries normally. Never invent a phone number or claim a CRM notification/order was submitted. For a callback or confirmed purchase, request their contact number and explain that the sales team needs it. Do not generate phone-based order links.')
code('Parse LID Reply',r"""const incoming=$('Save LID Incoming').item.json;
const raw=$json.choices?.[0]?.message?.content;
if(typeof raw!=='string') throw new Error('Missing LID AI response');
let answer;try{answer=JSON.parse(raw)}catch{throw new Error('Invalid LID AI JSON')}
const reply=String(answer.reply||'').trim();
if(!reply||reply.length>6000||answer.handover===true) return [];
return [{json:{...incoming,reply}}];""")
db('LID Reply Gate',"""WITH lock AS (
 UPDATE whatsapp_lid_chats SET updated_at=now() WHERE session_id=$1 AND lid=$2 AND NOT opted_out AND NOT human_paused RETURNING lid
), reserved AS (
 INSERT INTO whatsapp_lid_messages(session_id,lid,message_id,direction,message,status)
 SELECT $1,$2,'reply:'||$3,'outgoing',$4,'pending' FROM lock
 WHERE NOT EXISTS(SELECT 1 FROM whatsapp_lid_messages newer JOIN whatsapp_lid_messages original ON original.session_id=newer.session_id AND original.lid=newer.lid AND original.message_id=$3
 WHERE newer.session_id=$1 AND newer.lid=$2 AND newer.direction IN ('incoming','human') AND (newer.created_at,newer.message_id)>(original.created_at,original.message_id))
 ON CONFLICT DO NOTHING RETURNING message
)
SELECT $1::text AS session,$2::text AS lid,$3::text AS incoming_id,message AS reply FROM reserved;""",
"={{ [$json.session,$json.lid,$json.incoming_id,$json.reply] }}")
sender=clone('Send text message','Send LID Reply');sender['parameters']['to']='={{ $json.lid }}'
db('Save LID Reply Result',"""UPDATE whatsapp_lid_messages SET status=CASE WHEN NULLIF($4::text,'') IS NOT NULL THEN 'submitted' ELSE 'unknown' END,provider_id=NULLIF($4::text,'') WHERE session_id=$1 AND lid=$2 AND message_id='reply:'||$3 RETURNING status;""",
"={{ [$('LID Reply Gate').item.json.session,$('LID Reply Gate').item.json.lid,$('LID Reply Gate').item.json.incoming_id,String($json.msgId ?? $json.data?.msgId ?? '')] }}")
chain=['Unresolved LID','Fetch LID Contact','LID Contact Gate','Save LID Incoming','LID Business Knowledge','LID Approved Knowledge','LID Sales AI','Parse LID Reply','LID Reply Gate','Send LID Reply','Save LID Reply Result']
for a,b in zip(chain,chain[1:]):connect(a,b)
# Watch outgoing LID events as well, pausing AI when an unmatched human reply appears.
code('Normalize LID Outgoing',r"""const b=$json.body??$json;
if(!['messages.upsert','messages.sent'].includes(b.event))return [];
const list=Array.isArray(b.data?.messages)?b.data.messages:[b.data?.messages];
return list.filter(m=>m?.key?.fromMe===true&&/^\d+@lid$/.test(m.key.remoteJid||'')).map(m=>({json:{session:String(b.selectedSessionId||b.selectedSession?.id||b.sessionId||''),lid:m.key.remoteJid,id:m.key.id||m.id,text:String(m.messageBody??m.message?.conversation??m.message?.extendedTextMessage?.text??m.message?.imageMessage?.caption??'')}})).filter(x=>x.json.session==='137299'&&x.json.id);""")
db('Honor LID Human Reply',"""WITH paused AS (
 UPDATE whatsapp_lid_chats c SET human_paused=true,updated_at=now()
 WHERE session_id=$1 AND lid=$2 AND NOT EXISTS(
 SELECT 1 FROM whatsapp_lid_messages m WHERE m.session_id=$1 AND m.lid=$2 AND m.direction='outgoing'
 AND (m.provider_id=$3 OR (m.status='pending' AND m.created_at>now()-interval '5 minutes' AND strpos($4::text,m.message)>0)))
 RETURNING session_id,lid
)
INSERT INTO whatsapp_lid_messages(session_id,lid,message_id,direction,message)
SELECT session_id,lid,$3,'human',$4 FROM paused ON CONFLICT DO NOTHING RETURNING direction;""",
"={{ [$json.session,$json.lid,$json.id,$json.text] }}")
w['connections']['WasenderAPI Trigger']['main'][0].append({'node':'Normalize LID Outgoing','type':'main','index':0})
connect('Normalize LID Outgoing','Honor LID Human Reply')
# Suppression follows the LID if the provider later supplies a phone number.
db('Check Prior LID Suppression',"""SELECT $1::jsonb AS event WHERE NOT EXISTS(
 SELECT 1 FROM whatsapp_lid_chats WHERE session_id=$1::jsonb->>'session' AND lid=$1::jsonb->>'lid' AND (opted_out OR human_paused));""",
"={{ [JSON.stringify($json)] }}")
code('Restore Phone Identity After LID Check',"return [{json:$json.event}];")
connect('Resolved Identity','Check Prior LID Suppression')
connect('Check Prior LID Suppression','Restore Phone Identity After LID Check')
connect('Restore Phone Identity After LID Check','Apply Recipient Optout')
# Compile all generated JS and the AI expression without executing any external actions.
sources=[n['parameters']['jsCode'] for n in w['nodes'] if n['type']=='n8n-nodes-base.code']
expr=ai['parameters']['jsonBody'].strip().removeprefix('=').strip();assert expr.startswith('{{') and expr.endswith('}}');sources.append('return ('+expr[2:-2]+');')
testjs='const sources='+json.dumps(sources)+';for(const source of sources)new Function(source); console.log(JSON.stringify({compiled:sources.length}));'
print(subprocess.check_output(['docker','exec','-i','n8n-n8n-1','node','-e',testjs],text=True).strip())
fixtures={n['name']:n['parameters']['jsCode'] for n in w['nodes'] if n['type']=='n8n-nodes-base.code'}
testjs=r"""const assert=require('assert'),sources=FIXTURES;
const original={phone:null,lid:'123456789@lid',remote_jid:'123456789@lid',session:'137299',id:'fixture',text:'Hello',type:'text'};
const run=(name,json,refs={})=>new Function('$json','$',sources[name])(json,n=>({item:{json:refs[n]}}));
assert.equal(run('Unresolved LID',{}, {Normalize:original})[0].json.phone,null);
assert.throws(()=>run('Unresolved LID',{}, {Normalize:{...original,remote_jid:'999@lid'}}));
const gate=(contact,text='Hello')=>run('LID Contact Gate',contact,{'Unresolved LID':{...original,text}});
assert.equal(gate({id:original.lid,name:''}).length,1);
assert.equal(gate({id:original.lid,name:'Saved Customer'}).length,0);
assert.equal(gate({error:'HTTP 500'}).length,0);
assert.equal(gate({error:{message:'HTTP 422'}}).length,1);
assert.equal(gate({id:'999@lid',name:''}).length,0);
assert.equal(gate({id:original.lid,name:''},'STOP')[0].json.opted_out,true);
assert.equal(gate({id:original.lid,name:''},'বন্ধ করুন')[0].json.opted_out,true);
assert.equal(run('Parse LID Reply',{choices:[{message:{content:JSON.stringify({reply:'Hello'})}}]},{'Save LID Incoming':original})[0].json.reply,'Hello');
assert.throws(()=>run('Parse LID Reply',{choices:[{message:{content:'invalid'}}]},{'Save LID Incoming':original}));
console.log(JSON.stringify({identity_contact_optout_reply_checks:'passed'}));""".replace('FIXTURES',json.dumps(fixtures))
print(subprocess.check_output(['docker','exec','n8n-n8n-1','node','-e',testjs],text=True).strip())
if p.get('check_only'):
 print(json.dumps({'check_only':True,'nodes_added':len(added),'backup':backup}));sys.exit(0)
def literal(v):return "'"+str(v).replace("'","''")+"'"
def prepared(name,values):
 q=node(name)['parameters']['query'];count=max(map(int,re.findall(r'\$(\d+)',q)))
 assert count==len(values)
 ident='test_'+re.sub('[^a-z]','',name.lower())
 return 'PREPARE '+ident+'('+','.join(['text']*count)+') AS '+q+'\nEXECUTE '+ident+'('+','.join(map(literal,values))+');\n'
session='codex-lid-check';lid='999000000001@lid'
tests='BEGIN;'+schema+'SET LOCAL ROLE qb_crm_user;'
tests+=prepared('Save LID Incoming',[session,lid,'fixture-1','Hello','false'])
tests+="DO $$ BEGIN IF (SELECT count(*) FROM whatsapp_lid_messages WHERE session_id='codex-lid-check')<>1 THEN RAISE EXCEPTION 'Incoming not saved'; END IF; END $$;"
tests+="EXECUTE test_savelidincoming('codex-lid-check','999000000001@lid','fixture-1','Hello','false');"
tests+=prepared('LID Reply Gate',[session,lid,'fixture-1','Fixture reply'])
tests+="EXECUTE test_lidreplygate('codex-lid-check','999000000001@lid','fixture-1','Fixture reply');"
tests+="DO $$ BEGIN IF (SELECT count(*) FROM whatsapp_lid_messages WHERE session_id='codex-lid-check' AND direction='outgoing')<>1 THEN RAISE EXCEPTION 'Reply dedup failed'; END IF; END $$;"
tests+=prepared('Honor LID Human Reply',[session,lid,'echo-1','Fixture reply'])
tests+="DO $$ BEGIN IF (SELECT human_paused FROM whatsapp_lid_chats WHERE session_id='codex-lid-check') THEN RAISE EXCEPTION 'AI echo paused chat'; END IF; END $$;"
tests+=prepared('Save LID Reply Result',[session,lid,'fixture-1','fixture-provider-id'])
tests+="EXECUTE test_honorlidhumanreply('codex-lid-check','999000000001@lid','human-1','Human message');"
tests+="DO $$ BEGIN IF NOT (SELECT human_paused FROM whatsapp_lid_chats WHERE session_id='codex-lid-check') THEN RAISE EXCEPTION 'Human pause failed'; END IF; END $$;"
tests+="EXECUTE test_savelidincoming('codex-lid-check','999000000001@lid','stop-1','STOP','true');"
tests+="DO $$ BEGIN IF NOT (SELECT opted_out FROM whatsapp_lid_chats WHERE session_id='codex-lid-check') THEN RAISE EXCEPTION 'Optout failed'; END IF; END $$;"
tests+=prepared('Check Prior LID Suppression',[json.dumps({'session':session,'lid':lid})])
tests+='ROLLBACK;'
sql(tests)
print(json.dumps({'database_checks':'passed; rolled back','application_role':'qb_crm_user'}))
sql('BEGIN;'+schema+'COMMIT;')
saved=api('workflows/'+w['id'],'PUT',{k:w[k] for k in ['name','nodes','connections','settings']})
if w['active']:api('workflows/'+w['id']+'/activate','POST',{'versionId':saved['versionId']})
check=api('workflows/'+w['id']);assert check['active']==w['active'];assert not check['active'] or check['activeVersionId']==check['versionId']
assert node('Send text message')['parameters']['to']=='={{ $json.phone }}'
print(json.dumps({'updated':check['id'],'active':check['active'],'published':check['activeVersionId']==check['versionId'],'nodes_added':len(added),'backup':backup,'messages_sent_by_deployment':0}))
PY
