import json, subprocess, urllib.request, datetime, os, re, uuid

container = json.loads(subprocess.check_output(['docker', 'inspect', 'n8n-n8n-1']))[0]
ip = next(v['IPAddress'] for v in container['NetworkSettings']['Networks'].values() if v.get('IPAddress'))

def api(path, method='GET', body=None):
    request = urllib.request.Request('http://' + ip + ':5678/api/v1/' + path, method=method,
        data=json.dumps(body).encode() if body is not None else None,
        headers={'X-N8N-API-KEY':p['key'], 'Content-Type':'application/json'})
    with urllib.request.urlopen(request, timeout=60) as response:
        return json.load(response)

pg = json.loads(subprocess.check_output(['docker','inspect','n8n-postgres-1']))[0]
env = dict(v.split('=',1) for v in pg['Config']['Env'] if '=' in v)
def sql(query):
    return subprocess.check_output(['docker','exec','-i','n8n-postgres-1','psql','-U',env.get('POSTGRES_USER','postgres'),
        '-d','universal_lead_engine','-At','-v','ON_ERROR_STOP=1'],input=query,text=True)
def literal(value):
    return "'" + value.replace("'", "''") + "'"
def normalize(value):
    return re.sub(r'\s+', ' ', re.sub(r'[_-]+', ' ', value or '').strip().lower())

wid = 'pYo1jwk45ZxPPrH9'
workflow = api('workflows/' + wid)
assert not any(n['name']=='Personalize Outreach Message' for n in workflow['nodes']), 'Already deployed; inspect first'
groups = json.loads(p['groups'])
aliases = {normalize(alias): group['key'] for group in groups for alias in group['aliases']}
categories = json.loads(sql("SELECT jsonb_agg(x) FROM(SELECT category,count(*) n FROM prospects WHERE business_id=1 GROUP BY category)x"))
for row in categories:
    key = normalize(row['category'])
    if key not in aliases:
        aliases[key] = 'restaurant' if re.search(r'\brestaurant\b', key) else 'general'
backup = '/root/qb-automate-backups/before-category-messages-' + datetime.datetime.now(datetime.timezone.utc).strftime('%Y%m%dT%H%M%SZ') + '.json'
with os.fdopen(os.open(backup,os.O_WRONLY|os.O_CREAT|os.O_EXCL,0o600),'w') as target:
    json.dump({'workflow':workflow,'category_counts':categories},target)

schema = """
CREATE TABLE IF NOT EXISTS public.outreach_category_groups(
 group_key text PRIMARY KEY,owner_bn text NOT NULL,accounts_bn text NOT NULL);
CREATE TABLE IF NOT EXISTS public.outreach_category_aliases(
 category_key text PRIMARY KEY,group_key text NOT NULL REFERENCES public.outreach_category_groups(group_key));
CREATE OR REPLACE FUNCTION public.outreach_category_key(raw_category text) RETURNS text
LANGUAGE sql IMMUTABLE AS $$
 SELECT regexp_replace(lower(trim(regexp_replace(coalesce(raw_category,''),'[_-]+',' ','g'))),'[[:space:]]+',' ','g')
$$;
CREATE OR REPLACE FUNCTION public.outreach_category_for(raw_category text)
RETURNS TABLE(category_group text,category_owner_bn text,category_accounts_bn text)
LANGUAGE sql STABLE AS $$
 SELECT g.group_key,g.owner_bn,g.accounts_bn FROM public.outreach_category_groups g
 WHERE g.group_key=coalesce((SELECT a.group_key FROM public.outreach_category_aliases a
 WHERE a.category_key=public.outreach_category_key(raw_category)),
 CASE WHEN public.outreach_category_key(raw_category) ~ '(^| )restaurant( |$)' THEN 'restaurant' ELSE 'general' END)
$$;
REVOKE ALL ON FUNCTION public.outreach_category_key(text),public.outreach_category_for(text) FROM PUBLIC;
DO $$ DECLARE r record; BEGIN
 FOR r IN SELECT DISTINCT grantee FROM (
  SELECT grantee FROM information_schema.role_table_grants WHERE table_schema='public' AND table_name='prospects' AND privilege_type='SELECT'
  UNION SELECT grantee FROM information_schema.role_column_grants WHERE table_schema='public' AND table_name='prospects' AND privilege_type='SELECT'
 )roles WHERE grantee<>'PUBLIC' LOOP
  EXECUTE format('GRANT SELECT ON public.outreach_category_groups,public.outreach_category_aliases TO %I',r.grantee);
  EXECUTE format('GRANT EXECUTE ON FUNCTION public.outreach_category_key(text),public.outreach_category_for(text) TO %I',r.grantee);
 END LOOP;
END $$;
"""
for group in groups:
    schema += 'INSERT INTO outreach_category_groups(group_key,owner_bn,accounts_bn) VALUES(' + ','.join(literal(group[k]) for k in ['key','owner','accounts']) + ') ON CONFLICT(group_key) DO UPDATE SET owner_bn=EXCLUDED.owner_bn,accounts_bn=EXCLUDED.accounts_bn;\n'
for key, group in aliases.items():
    schema += 'INSERT INTO outreach_category_aliases(category_key,group_key) VALUES(' + literal(key) + ',' + literal(group) + ') ON CONFLICT(category_key) DO UPDATE SET group_key=EXCLUDED.group_key;\n'

def node(name):
    return next(n for n in workflow['nodes'] if n['name']==name)
original = 'আপনার রেস্টুরেন্টের প্রতিদিনের বিক্রি, খরচ ও স্টকের হিসাব রাখার জন্য আমরা সফটওয়্যার দিয়ে থাকি।'
generic = 'আপনার ব্যবসার প্রতিদিনের আয়-ব্যয়ের হিসাব রাখার জন্য আমরা সফটওয়্যার দিয়ে থাকি।'
settings = node('Settings')
assert settings['parameters']['jsCode'].count(original)==1
settings['parameters']['jsCode'] = settings['parameters']['jsCode'].replace(original,generic)
selection = node('Select Consented Lead')
anchor='SELECT p.id AS prospect_id,l.id AS potential_lead_id,p.business_id,p.phone,'
assert anchor in selection['parameters']['query']
selection['parameters']['query'] = selection['parameters']['query'].replace(anchor,
    'SELECT p.id AS prospect_id,l.id AS potential_lead_id,p.business_id,p.phone,p.category,cg.category_group,cg.category_owner_bn,cg.category_accounts_bn,')
anchor='FROM available l JOIN public.prospects p ON p.id=l.prospect_id JOIN public.business_profiles b ON b.id=p.business_id'
assert anchor in selection['parameters']['query']
selection['parameters']['query'] = selection['parameters']['query'].replace(anchor,anchor+' CROSS JOIN LATERAL public.outreach_category_for(p.category) cg')
builder={'id':str(uuid.uuid4()),'name':'Personalize Outreach Message','type':'n8n-nodes-base.code','typeVersion':2,
 'position':[400,0],'parameters':{'jsCode':p['builder']}}
workflow['nodes'].append(builder)
assert workflow['connections']['Select Consented Lead']['main'][0][0]['node']=='Check CRM'
workflow['connections']['Select Consented Lead']={'main':[[{'node':builder['name'],'type':'main','index':0}]]}
workflow['connections'][builder['name']]={'main':[[{'node':'Check CRM','type':'main','index':0}]]}
gate=node('Dry Run Gate')
assert "$('Select Consented Lead').all()" in gate['parameters']['jsCode']
gate['parameters']['jsCode']=gate['parameters']['jsCode'].replace("$('Select Consented Lead').all()","$('Personalize Outreach Message').all()").replace('message: s.message,','message: p.message || s.message,')
reserve=node('Reserve Message')
assert "$('Settings').first().json.message" in reserve['parameters']['options']['queryReplacement']
reserve['parameters']['options']['queryReplacement']=reserve['parameters']['options']['queryReplacement'].replace("$('Settings').first().json.message",'$json.message')

# Read-only message fixtures cover the actual categories without executing the sender.
sql('BEGIN;'+schema+'PREPARE category_selection AS '+selection['parameters']['query']+'ROLLBACK;')
sql('BEGIN;'+schema+'COMMIT;')
mapped=json.loads(sql("SELECT jsonb_agg(x) FROM(SELECT p.category,count(*) n,cg.* FROM prospects p CROSS JOIN LATERAL outreach_category_for(p.category) cg WHERE p.business_id=1 GROUP BY p.category,cg.category_group,cg.category_owner_bn,cg.category_accounts_bn)x"))
assert len(mapped)==len(categories) and all(row['category_owner_bn'] for row in mapped)
fixtures=json.loads(sql("SELECT jsonb_agg(x) FROM(SELECT raw,cg.* FROM unnest(ARRAY['Chinese restaurant','Vegetarian restaurant','Thai restaurant',' FAST_FOOD_RESTAURANT ','electronics store','service','manufacturer','home goods store','new unknown category',NULL])raw CROSS JOIN LATERAL outreach_category_for(raw) cg)x"))
expected=['restaurant','restaurant','restaurant','restaurant','electronics','service','manufacturer','home_goods','general','general']
assert [r['category_group'] for r in fixtures]==expected
js = "const assert=require('assert');const build=new Function('$input','$'," + json.dumps(p['builder']) + ");const samples="+json.dumps(fixtures+mapped)+";const s={message:'INTRO\\n\\n'+"+json.dumps(generic)+"+'\\n\\nQUESTION'};const out=build({all:()=>samples.map(json=>({json}))},()=>({first:()=>({json:s})}));for(const x of out){assert(x.json.message.startsWith('INTRO\\n\\n'));assert(x.json.message.endsWith('\\n\\nQUESTION'));assert(!x.json.message.includes('undefined'));}assert(out[0].json.message.includes("+json.dumps(original)+"));assert(out[5].json.message.includes('আয়-ব্যয়ের'));console.log('All database categories and restaurant variants, service wording, fallback and message preservation passed');"
print(subprocess.check_output(['docker','exec','n8n-n8n-1','node','-e',js],text=True))
for changed in [settings,gate,builder]:
    subprocess.run(['docker','exec','n8n-n8n-1','node','-e','new Function('+json.dumps(changed['parameters']['jsCode'])+');'],check=True,capture_output=True)
saved=api('workflows/'+wid,'PUT',{k:workflow[k] for k in ['name','nodes','connections','settings']})
if workflow['active']:
    api('workflows/'+wid+'/activate','POST',{'versionId':saved['versionId']})
check=api('workflows/'+wid)
assert check['active']==workflow['active'] and (not check['active'] or check['versionId']==check['activeVersionId'])
assert '$json.message' in next(n for n in check['nodes'] if n['name']=='Reserve Message')['parameters']['options']['queryReplacement']
summary={}
for row in mapped:
    summary[row['category_group']]=summary.get(row['category_group'],0)+row['n']
print(json.dumps({'raw_database_categories':len(categories),'bengali_groups':len(groups),'group_counts':summary,'active':check['active'],'published':check['versionId']==check['activeVersionId'],'manual_sends':0,'backup':backup}))
