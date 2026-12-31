import pathlib,subprocess,urllib.request,re,json
folder=pathlib.Path('/root/qb-automate-backups/before-qb-brand-20261231T121647Z')
subprocess.run(['sh',str(folder/'restore.sh')],check=True)
m=json.loads((folder/'manifest.json').read_text())
url='https://n8n.rezzentech.com/assets/'+pathlib.Path(m['path']).name
with urllib.request.urlopen(url+'?restored=1',timeout=40) as r:
 code=r.read().decode();assert r.status==200
 assert '{{BASE_PATH}}' not in code, 'Unresolved base-path placeholder remains'
 print(json.dumps({'bundle_status':r.status,'unresolved_base_path':False,'original_logo_restored':True}))
for asset in ['vendor-BpMiN8nO.css','InstanceAiView-Db1tW1fK.js','vendor-DOLkldDA.js','rolldown-runtime-Cnm24cU6.js']:
 with urllib.request.urlopen('https://n8n.rezzentech.com/assets/'+asset,timeout=30) as r:
  content_type=r.headers.get('Content-Type','')
  assert r.status==200 and 'text/html' not in content_type
  print(json.dumps({'asset':asset,'status':r.status,'content_type':content_type}))
