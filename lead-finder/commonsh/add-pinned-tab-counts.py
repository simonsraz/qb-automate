"""Render daily sent counts as SVG favicons for pinned dashboard tabs."""
import base64,datetime,json,pathlib,re,urllib.request,urllib.parse
root=pathlib.Path(__file__).resolve().parents[2]
cfg={}
for line in (root/'lead-finder/.env').read_text().splitlines():
 if '=' in line and not line.startswith('#'):
  k,v=line.split('=',1);cfg[k.strip()]=v.strip().strip('"').strip("'")
base=cfg['N8N_BASE_URL'].rstrip('/')
def api(path,method='GET',body=None):
 req=urllib.request.Request(base+'/api/v1/'+path,method=method,data=json.dumps(body).encode() if body is not None else None,headers={'X-N8N-API-KEY':cfg['N8N_API_KEY'],'Content-Type':'application/json'})
 with urllib.request.urlopen(req,timeout=45) as r:return json.load(r)
targets=[('BdQAHptMDjB3az4V','Render Job Progress','personal-lead-engine','personal-lead-engine/render-progress.js','s.today_sent','#2563eb'),('tIi7dicQQMSs4ezx','Render Lead List','quick-business-leads','lead-finder/render-leads.js','$input.first().json.today_sent','#116856')]
workflows=[api('workflows/'+t[0]) for t in targets]
(root/'backups'/('before-pinned-counts-'+datetime.datetime.now(datetime.timezone.utc).strftime('%Y%m%dT%H%M%SZ')+'.json')).write_text(json.dumps(workflows),encoding='utf-8')
access=json.loads((root/'lead-finder/.lead-viewer-access.json').read_text())
auth='Basic '+base64.b64encode((access['username']+':'+access['password']).encode()).decode()
for w,(_,name,page,source,field,color) in zip(workflows,targets):
 node=next(n for n in w['nodes'] if n['name']==name)
 code=node['parameters']['jsCode']
 # A full-size number maximizes readability at Chrome's 16px pinned-tab size.
 declaration=('const tabSentCount=Math.max(0,Math.floor(Number('+field+')||0));\n'
  'const tabCountText=tabSentCount>999?"999+":String(tabSentCount);\n'
  'const tabCountSize=tabCountText.length<=2?48:tabCountText.length===3?34:27;\n'
  'const tabCountIcon="data:image/svg+xml,"+encodeURIComponent(\'<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 64 64"><rect width="64" height="64" rx="12" fill="'+color+'"/><text x="32" y="34" text-anchor="middle" dominant-baseline="central" fill="white" font-family="Arial,sans-serif" font-weight="700" font-size="\'+tabCountSize+\'">\'+tabCountText+\'</text></svg>\');\n')
 assert 'const tabSentCount=' not in code
 anchor='const html=' if page=='quick-business-leads' else 'return [{json:{body:`<!doctype html>'
 assert code.count(anchor)==1
 code=code.replace(anchor,declaration+anchor,1)
 code,n=re.subn(r'<link rel="icon" type="image/svg\+xml" href="[^"]*">','<link rel="icon" type="image/svg+xml" href="${tabCountIcon}">',code,count=1)
 assert n==1
 node['parameters']['jsCode']=code
 saved=api('workflows/'+w['id'],'PUT',{k:w[k] for k in ['name','nodes','connections','settings']})
 api('workflows/'+w['id']+'/activate','POST',{'versionId':saved['versionId']})
 (root/source).write_text(code,encoding='utf-8')
 req=urllib.request.Request(base+'/webhook/'+page,headers={'Authorization':auth})
 with urllib.request.urlopen(req,timeout=45) as r:
  html=r.read().decode();assert r.status==200
  href=re.search(r'<link rel="icon"[^>]*href="([^"]+)"',html).group(1)
  svg=urllib.parse.unquote(href.split(',',1)[1]);assert '<text ' in svg and color in svg
  count=re.search(r'>(\d+\+?)</text>',svg).group(1)
  assert '<meta http-equiv="refresh" content="120">' in html
  print(page+': live count favicon '+count+' verified')
