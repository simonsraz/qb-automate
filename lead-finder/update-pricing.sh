#!/bin/sh
python3 /dev/fd/3 3<<'PY'
import json,sys,re,subprocess,urllib.request,urllib.error,datetime,os
p=json.load(sys.stdin)
pg=json.loads(subprocess.check_output(['docker','inspect','n8n-postgres-1']))[0]
env=dict(v.split('=',1) for v in pg['Config']['Env'] if '=' in v)
def sql(q,db=None):
 r=subprocess.run(['docker','exec','n8n-postgres-1','psql','-U',env.get('POSTGRES_USER','postgres'),'-d',db or env.get('POSTGRES_DB',env.get('POSTGRES_USER','postgres')),'-v','ON_ERROR_STOP=1','-At','-c',q],capture_output=True,text=True,check=True)
 return r.stdout
def quote(s):return "'"+s.replace("'","''")+"'"
def transform(text):
 original=text
 # Preserve the mathematically correct equivalent of the 9600 annual plan.
 text=re.sub(r'(?i)(equivalent(?: of| to)?\s*)800\b',r'\1__ANNUAL_EQ__',text)
 text=re.sub(r'(?i)\b800(?=/month equivalent)', '__ANNUAL_EQ__',text)
 text=text.replace('বার্ষিক প্যাকেজ নিলে মাসে ৮০০','বার্ষিক প্যাকেজ নিলে মাসে __ANNUAL_EQ_BN__')
 text=text.replace('800/8400 are regular prices, not special offers. Previous 1000/9600 prices, free setup, 500 monthly and first-two-month offers are obsolete for new customers.','1000/9600 are the current regular subscription prices, not special offers. Setup, installation and training are free. Earlier subscription prices and first-two-month offers are obsolete for new customers.')
 # Remove the added fee from executable payment calculations and payment captions.
 text=re.sub(r'\b(PRICES|prices)\[period\]\s*\+\s*1000\b',r'\1[period]',text)
 text=text.replace(' + সেটআপ ও ট্রেনিং ১,০০০)',') — সেটআপ ও ইনস্টলেশন ফ্রি')
 text=re.sub(r'সেটআপ\s+ও\s+ট্রেনিং\s+(?:(?:বাবদ|মিলিয়ে|এককালীন)\s+)*(?:১,?০০০|1,?000)(?:\s*টাকা)?','সেটআপ ও ইনস্টলেশন ফ্রি',text)
 text=re.sub(r'(?i)One-time setup and training combined:\s*1000\.','Setup, installation and training: free (0 BDT).',text)
 text=re.sub(r'(\b(?:setup_charge|one_time_setup_and_training|installation_fee|setup_fee)\s*:\s*)1000\b',r'\g<1>0',text)
 text=re.sub(r'(\bsetup_charge_required\s*:\s*)true\b',r'\g<1>false',text)
 text=text.replace('and disclose setup/training charge if not already communicated.','and explain that setup and installation are free if asked.')
 # First-payment totals now equal subscription amounts.
 for old,new in [('1800','1000'),('9400','9600'),('১,৮০০','১,০০০'),('৯,৪০০','৯,৬০০'),('১৮০০','১০০০'),('৯৪০০','৯৬০০')]:
  text=re.sub(r'(?<![\w])'+re.escape(old)+r'(?![\w])',new,text)
 # Replace old subscription amounts only inside identified pricing parameters.
 for old,new in [('8,400','9,600'),('8400','9600'),('800','1000'),('৮,৪০০','৯,৬০০'),('৮৪০০','৯৬০০'),('৮০০','১,০০০')]:
  text=re.sub(r'(?<![A-Za-z0-9_০-৯])'+re.escape(old)+r'(?![A-Za-z0-9_০-৯])',new,text)
 text=text.replace(r'\b8400\b',r'\b9600\b').replace(r'\b800\b',r'\b1000\b')
 text=text.replace('8sho|8so','1hajar|1000').replace('8sho er ta','1hajar er ta')
 text=re.sub(r'(?i)(saves\s*)1200\b',r'\g<1>2400',text)
 text=re.sub(r'(?i)(equivalent(?: of| to)?\s*(?:to\s*)?)700(?=/month)',r'\g<1>800',text)
 text=text.replace('__ANNUAL_EQ__','800').replace('__ANNUAL_EQ_BN__','৮০০')
 # A dormant legacy workflow must not require discount approval for the new regular prices.
 text=re.sub(r'const discounted=price===1000\|\|price===9600;', 'const discounted=false;',text)
 text=text.replace('[1000,1000]','[1000]').replace('[9600,9600]','[9600]')
 return text
pricing_marker=re.compile(r'8400|8,400|৮৪০০|৮,৪০০|monthly_starting_price|yearly_starting_price|setup_charge|one_time_setup_and_training|Standard monthly|Standard yearly|PRICING AND DISCOUNTS|BUSINESS POLICIES|agreed_price|const prices=|const PRICES|মাসিক\s*৮০০|সেটআপ.*(?:১,০০০|1000)')
workflows=[json.loads(s) for s in sql("SELECT row_to_json(w) FROM workflow_entity w WHERE name ILIKE '%QB WhatsApp%';").splitlines()]
plans=[]
for w in workflows:
 if 'GI-YT' in w['name'].upper() or w.get('isArchived'):continue
 changed=[];updated=json.loads(json.dumps(w))
 for n in updated['nodes']:
  for key,value in list(n.get('parameters',{}).items()):
   if key not in ['jsCode','jsonBody','query'] or not isinstance(value,str) or not pricing_marker.search(value):continue
   new=transform(value)
   if new!=value:n['parameters'][key]=new;changed.append({'node':n['name'],'field':key})
 if changed:plans.append((w,updated,changed))
knowledge=[json.loads(s) for s in sql('SELECT row_to_json(k) FROM knowledge_base k;','qb_whatsapp_crm').splitlines()]
db_changes=[]
for row in knowledge:
 answer=row.get('answer') or ''
 if not pricing_marker.search(answer) and not re.search(r'(?<!\d)(800|8400)(?!\d)|৮০০|৮৪০০|৮,৪০০',answer):continue
 new=transform(answer)
 normalized=transform(row.get('normalized_answer') or '')
 if new!=answer:db_changes.append((row,new,normalized))
cache=[json.loads(s) for s in sql('SELECT row_to_json(c) FROM ai_answer_cache c;','qb_whatsapp_crm').splitlines()]
stale=[r for r in cache if pricing_marker.search(r.get('answer') or '') and transform(r.get('answer') or '')!=(r.get('answer') or '')]
# Compile modified JS/expression sources before any remote update.
tests=[]
for original,updated,changed in plans:
 for change in changed:
  n=next(x for x in updated['nodes'] if x['name']==change['node'])
  if change['field']=='jsCode':tests.append({'name':updated['id']+'/'+n['name'],'code':n['parameters']['jsCode'],'expression':False})
  elif change['field']=='jsonBody' and n['parameters']['jsonBody'].startswith('={{'):tests.append({'name':updated['id']+'/'+n['name'],'code':n['parameters']['jsonBody'][3:-2],'expression':True})
js="const tests=JSON.parse(require('fs').readFileSync(0,'utf8')),AsyncFunction=Object.getPrototypeOf(async function(){}).constructor;for(const t of tests){try{if(t.expression)new Function('return ('+t.code+');');else new AsyncFunction(t.code);}catch(e){console.error(t.name+': '+e.message);process.exit(1)}}console.log(tests.length);"
result=subprocess.run(['docker','exec','-i','n8n-n8n-1','node','-e',js],input=json.dumps(tests),capture_output=True,text=True)
if result.returncode:raise RuntimeError('Syntax validation failed: '+result.stderr[:500])
active_plan=next((u for o,u,c in plans if u['id']=='SRlMHPqOA0V9KQRV'),None)
if active_plan:
 parser=next(n['parameters']['jsCode'] for n in active_plan['nodes'] if n['name']=='Parse Reply')
 knowledge=next(n['parameters']['jsCode'] for n in active_plan['nodes'] if n['name']=='Business Knowledge')
 assert re.search(r'monthly_starting_price:\s*1000\b',knowledge) and re.search(r'yearly_starting_price:\s*9600\b',knowledge)
 assert re.search(r'setup_charge:\s*0\b',knowledge) and not re.search(r'setup_charge_required:\s*true\b',knowledge)
 harness="""const code=require('fs').readFileSync(0,'utf8'),assert=require('assert'),AsyncFunction=Object.getPrototypeOf(async function(){}).constructor;async function run(){for(const [period,price,bn] of [['monthly',1000,'১,০০০'],['yearly',9600,'৯,৬০০']]){const r={reply:'Send Money',handover:false,positive_lead:true,business_type:'retail',lead_summary:'test',cache_knowledge_id:null,interest:'ready_to_buy',sales_stage:'payment_pending',next_action:'collect_order',discount_action:'none',second_reply:'',send_order_link:false,subscription_period:period,agreed_price:price,customer_profile:{business_name:'Test Business',mobile:'',address:'Test Area',email:'test@example.invalid'}};const contexts={'History':{history:[],special_offered:false,last_order:{}},'Resolved Identity':{id:1,customer_id:1,conversation_id:1,phone:'',name:'Test'},'Save Incoming':{id:1,message:period+' nibo'}};const out=await new AsyncFunction('$json',String.fromCharCode(36),code)({choices:[{message:{content:JSON.stringify(r)}}]},name=>({item:{json:contexts[name]}}));const data=Array.isArray(out)?out[0].json:(out.json||out);assert(data.reply.includes(bn),period+' total is wrong '+JSON.stringify({keys:Object.keys(data),positive:data.positive_lead,stage:data.sales_stage,price:data.agreed_price,replyUnchanged:data.reply===r.reply}));assert(!data.reply.includes(' + সেটআপ'),period+' setup fee remains');assert.equal(data.agreed_price,price);console.log(JSON.stringify({period,subscription:price,setup_fee:0,payment_test:'passed'}));}}run().catch(e=>{console.error(e.stack);process.exit(1)});"""
 runtime=subprocess.run(['docker','exec','-i','n8n-n8n-1','node','-e',harness],input=parser,capture_output=True,text=True,timeout=30)
 if runtime.returncode:raise RuntimeError('Payment behavior test failed: '+runtime.stderr[:500])
 print(runtime.stdout.strip())

report={'workflows':[{'id':w['id'],'name':w['name'],'active':w['active'],'changed_fields':changes} for w,_,changes in plans],'knowledge_ids':[r['id'] for r,_,_ in db_changes],'stale_cache_count':len(stale),'syntax_checks':len(tests),'policy':{'monthly':1000,'yearly':9600,'setup_fee':0,'initial_monthly':1000,'initial_yearly':9600}}
if p.get('action')!='apply':
 print(json.dumps({'preview':report}));raise SystemExit(0)
stamp=datetime.datetime.now(datetime.timezone.utc).strftime('%Y%m%dT%H%M%SZ')
directory='/root/qb-automate-backups';os.makedirs(directory,mode=0o700,exist_ok=True)
def backup(name,data):
 path=directory+'/'+name+'-'+stamp+'.json'
 with os.fdopen(os.open(path,os.O_WRONLY|os.O_CREAT|os.O_EXCL,0o600),'w') as f:json.dump(data,f)
 return path
backup('before-pricing-knowledge',{'knowledge':[r for r,_,_ in db_changes],'cache':stale})
for w,_,_ in plans:backup('before-pricing-'+w['id'],w)
c=json.loads(subprocess.check_output(['docker','inspect','n8n-n8n-1']))[0]
ip=next(v['IPAddress'] for v in c['NetworkSettings']['Networks'].values() if v.get('IPAddress'))
def api(path,method='GET',body=None):
 req=urllib.request.Request('http://'+ip+':5678/api/v1/'+path,method=method,data=json.dumps(body).encode() if body is not None else None,headers={'X-N8N-API-KEY':p['key'],'Content-Type':'application/json'})
 try:
  with urllib.request.urlopen(req,timeout=60) as r:return json.load(r)
 except urllib.error.HTTPError as error:raise RuntimeError('n8n API '+str(error.code)+' '+error.read().decode().replace(p['key'],'[REDACTED]')[:1200]) from None
for original,updated,changes in plans:
 saved=api('workflows/'+original['id'],'PUT',{k:updated[k] for k in ['name','nodes','connections','settings']})
 if original['active']:api('workflows/'+original['id']+'/activate','POST',{'versionId':saved['versionId']})
 check=api('workflows/'+original['id'])
 if check['active']!=original['active']:raise RuntimeError('Activation state changed')
 if original['active'] and check.get('activeVersionId')!=check['versionId']:raise RuntimeError('Publication mismatch')
statements=['BEGIN;']
for row,new,normalized in db_changes:
 statements.append('UPDATE knowledge_base SET answer='+quote(new)+',normalized_answer='+quote(normalized)+',updated_at=now() WHERE id='+str(row['id'])+' AND answer='+quote(row['answer'])+';')
for row in stale:
 statements.append('UPDATE ai_answer_cache SET expires_at=now() WHERE normalized_question='+quote(row['normalized_question'])+' AND answer='+quote(row['answer'])+';')
statements.append('COMMIT;')
sql('\n'.join(statements),'qb_whatsapp_crm')
print(json.dumps({'applied':report,'backup_timestamp':stamp,'messages_sent':0}))
PY
