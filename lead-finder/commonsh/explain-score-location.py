import json,subprocess,collections,unicodedata,re
c=json.loads(subprocess.check_output(['docker','inspect','n8n-postgres-1']))[0];env=dict(v.split('=',1) for v in c['Config']['Env'] if '=' in v)
def sql(q,db='universal_lead_engine'):return subprocess.check_output(['docker','exec','n8n-postgres-1','psql','-U',env.get('POSTGRES_USER','postgres'),'-d',db,'-At','-v','ON_ERROR_STOP=1','-c',q],text=True)
rows=json.loads(sql("SELECT jsonb_agg(to_jsonb(p)) FROM(SELECT p.external_id,p.fit_score,p.status,p.phone FROM prospects p WHERE p.business_id=1 AND p.status<>'qualified' AND p.source<>'manual_test' AND NOT EXISTS(SELECT 1 FROM lead_business_exclusions x WHERE x.business_id=p.business_id AND x.match_key=regexp_replace(lower(p.name),'[^[:alnum:]]','','g')))p"))
wanted={r['external_id']:r for r in rows};evidence={};scanned=0;executed=0
for offset in range(0,150,25):
 raw=sql("SELECT jsonb_build_object('id',e.id,'data',d.data) FROM execution_entity e JOIN execution_data d ON d.\"executionId\"=e.id WHERE e.\"workflowId\"='dc7k6pisKuOZ2OLB' AND e.status='success' ORDER BY e.id DESC LIMIT 25 OFFSET "+str(offset),env.get('POSTGRES_DB','n8n'))
 if not raw.strip():break
 for line in raw.splitlines():
  entry=json.loads(line);a=json.loads(entry['data']);scanned+=1
  def deref(v):
   if isinstance(v,str) and v.isdigit() and int(v)<len(a):return a[int(v)]
   return v
  root=deref(a[0]);result=deref(root.get('resultData',{}));rd=deref(result.get('runData',{}))
  if 'Validate AI Results' not in rd:continue
  executed+=1
  def resolve(v,depth=0):
   if depth>35:return None
   if isinstance(v,str) and v.isdigit() and int(v)<len(a):
    target=a[int(v)]
    if isinstance(target,str):return target
    return resolve(target,depth+1)
   if isinstance(v,dict):return {k:resolve(x,depth+1) for k,x in v.items()}
   if isinstance(v,list):return [resolve(x,depth+1) for x in v]
   return v
  data=resolve(rd)
  def outputs(name):
   return [item.get('json',{}) for run in data.get(name,[]) for branch in run.get('data',{}).get('main',[]) for item in (branch or [])]
  ai={}
  for name in data:
   for item in outputs(name):
    choice=(item.get('choices') or [{}])[0]
    content=choice.get('message',{}).get('content')
    if not isinstance(content,str):continue
    try:parsed=json.loads(content)
    except ValueError:continue
    if not isinstance(parsed,dict):continue
    for r in parsed.get('results',[]):
     if isinstance(r,dict) and r.get('external_id') in wanted:ai[r['external_id']]=r
  settings=(outputs('Settings') or [{}])[0]
  def norm(v):
   return re.sub(r' +',' ',''.join(ch if unicodedata.category(ch)[0] in 'LMN' else ' ' for ch in unicodedata.normalize('NFKC',str(v or '')).lower())).strip()
  for item in outputs('Validate AI Results'):
   area=item.get('area');aliases=[area]+settings.get('area_aliases',{}).get(area,[])
   for r in item.get('results',[]):
    key=r.get('external_id');p=wanted.get(key)
    if not p or key in evidence or r.get('fit_score')!=p['fit_score'] or r.get('status')!=p['status']:continue
    evidence[key]={'review_required':r.get('review_required'),'phone_review':r.get('phone_review'),'phone_normalizable':r.get('phone_normalizable'),'area':area,'address':r.get('address'),'category':r.get('category'),'score':r.get('fit_score'),'has_website':bool(r.get('website')),'ai_reason':ai.get(key,{}).get('reason'),'aliases':aliases,'ai_category_fit':ai.get(key,{}).get('category_fit'),'ai_review_required':ai.get(key,{}).get('review_required'),'location_match':any(norm(alias) and ' '+norm(alias)+' ' in ' '+norm(r.get('address'))+' ' for alias in aliases) if area else None}
counts=collections.Counter()
for key,value in evidence.items():
 p=wanted[key]
 if p['status']=='discovered' and p['phone'] and (p['fit_score'] or 0)>=70:
  if value['phone_review']:counts['phone_review_flag']+=1
  elif value['ai_category_fit'] in ('adjacent','uncertain','excluded'):counts['ai_category_'+value['ai_category_fit']]+=1
  elif value['ai_review_required']:counts['ai_review_required']+=1
  elif value['location_match'] is False:counts['address_does_not_match_search_area']+=1
  elif value['review_required']:counts['other_review_gate']+=1
  else:counts['unresolved_despite_retained_execution']+=1
print(json.dumps({'executions_scanned':scanned,'executions_with_actual_ai_results':executed,'unqualified_rows_with_matching_retained_evidence':len(evidence),'score70plus_phone_rows_with_retained_reason':dict(counts),'score70plus_phone_without_retained_evidence':88-sum(counts.values()),'note':'Detailed classification reasons are not persisted in prospects; retained executions start December28.'}))

examples=[]
for key,value in evidence.items():
 p=wanted[key]
 if p['status']=='discovered' and p['phone'] and (p['fit_score'] or 0)>=70 and value['location_match'] is False and not value['phone_review'] and value['ai_category_fit']=='target' and not value['ai_review_required']:
  examples.append({k:value[k] for k in ['area','address','category','score','has_website','ai_category_fit','aliases']})
print(json.dumps({'location_mismatch_examples':examples[:8]},ensure_ascii=True))
print(sql("SELECT jsonb_build_object('score',fit_score,'category',category,'n',count(*)) FROM prospects p WHERE p.business_id=1 AND p.status='discovered' AND nullif(trim(p.phone),'') IS NOT NULL AND p.fit_score<70 AND p.source<>'manual_test' AND NOT EXISTS(SELECT 1 FROM lead_business_exclusions x WHERE x.business_id=p.business_id AND x.match_key=regexp_replace(lower(p.name),'[^[:alnum:]]','','g')) GROUP BY fit_score,category ORDER BY fit_score,category"))
nodes=json.loads(sql("SELECT nodes FROM workflow_entity WHERE id='dc7k6pisKuOZ2OLB'",env.get('POSTGRES_DB','n8n')))
for n in nodes:
 if n['name']=='Validate AI Results':
  code=n['parameters']['jsCode'];start=code.index('  const base=');end=code.index('  return {...r',start);print(json.dumps({'current_scoring_and_area_check':code[start:end]}))
