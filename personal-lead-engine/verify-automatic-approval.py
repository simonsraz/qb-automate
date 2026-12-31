import json,subprocess,urllib.request,urllib.error,base64
access=json.loads(p['access']);auth='Basic '+base64.b64encode((access['username']+':'+access['password']).encode()).decode()
url='https://n8n.rezzentech.com/webhook/personal-lead-engine'
with urllib.request.urlopen(urllib.request.Request(url,headers={'Authorization':auth}),timeout=45) as r:
 html=r.read().decode();assert r.status==200;assert r.headers.get('Cache-Control')=='no-store'
assert 'No manual approval is required' in html
assert 'Approve selected and queue sending' not in html
assert 'name="token"' not in html
with urllib.request.urlopen(urllib.request.Request(url+'-approve',data=b'ids=1&ids=2',headers={'Authorization':auth,'Content-Type':'application/x-www-form-urlencoded'}),timeout=45) as r:
 html=r.read().decode();assert r.status==200;assert 'Applications now run automatically' in html
try:
 urllib.request.urlopen(url,timeout=30);raise AssertionError('Missing authentication')
except urllib.error.HTTPError as ex:assert ex.code==401
print('Authenticated automatic-mode dashboard and old approval POST both return200; manual form removed, no-store set, unauthenticated401')
js="const assert=require('assert');const h=new Function('$json',"+json.dumps(p['renderer'])+")({summary:{},jobs:[{company:'<script>bad</script>',url:'javascript:bad'}]})[0].json.body;assert(!h.includes('<script>bad</script>'));assert(!h.includes('href=\"javascript:'));for(const m of h.matchAll(/<script>([\\s\\S]*?)<[/]script>/g))new Function(m[1]);console.log('Renderer escaping and browser script syntax passed');"
print(subprocess.check_output(['docker','exec','n8n-n8n-1','node','-e',js],text=True))
pg=json.loads(subprocess.check_output(['docker','inspect','n8n-postgres-1']))[0];env=dict(v.split('=',1) for v in pg['Config']['Env'] if '=' in v)
def sql(q,db='rezzen_ai'):return subprocess.check_output(['docker','exec','n8n-postgres-1','psql','-U',env.get('POSTGRES_USER','postgres'),'-d',db,'-At','-c',q],text=True)
print(sql("SELECT json_build_object('status',status,'n',count(*)) FROM outreach_emails GROUP BY status;SELECT json_build_object('next_send_slot',next_allowed_at) FROM personal_application_pacing;"))
print(sql("SELECT json_build_object('workflow',\"workflowId\",'status',status,'started',\"startedAt\") FROM execution_entity WHERE \"workflowId\" IN('DFwjA5pKyCvZxRSx','BxUyHc5ECTcopH5G') ORDER BY id DESC LIMIT 4",env.get('POSTGRES_DB','n8n')))
