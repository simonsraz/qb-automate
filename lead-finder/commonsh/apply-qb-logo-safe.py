"""Patch each logo component in place; never copy raw dist JS into public cache."""
import datetime,hashlib,json,os,pathlib,subprocess,urllib.request

def read(path):
 return subprocess.check_output(['docker','exec','n8n-n8n-1','cat',path])

def write(path,data):
 subprocess.run(['docker','exec','-i','-u','0','n8n-n8n-1','sh','-c','cat > "$1"','sh',path],input=data,check=True,capture_output=True)

previous=json.loads(pathlib.Path('/root/qb-automate-backups/before-qb-brand-20261231T121647Z/manifest.json').read_text())
paths=[previous['path'],previous['cache_path']]
old='[P(R(MSe),{ref:`logo`,class:V([R(a).logo,{[R(a).dev]:R(r)===`dev`}])},null,8,[`class`]),i.value?(B(),T(R(FSe),{key:0,class:V(R(a).logoText)},null,8,[`class`])):L(``,!0),H(e.$slots,`default`)]'
new='[j(`span`,{ref:`logo`,style:`display:inline-flex;align-items:center;justify-content:center;min-width:44px;height:34px;border-radius:9px;background:#7c3aed;color:white;font:800 22px system-ui,sans-serif;letter-spacing:-1px`,"aria-label":`QB`},`QB`),H(e.$slots,`default`)]'
folder=pathlib.Path('/root/qb-automate-backups')/('before-safe-qb-logo-'+datetime.datetime.now(datetime.timezone.utc).strftime('%Y%m%dT%H%M%SZ'))
folder.mkdir(mode=0o700)
manifest=[]
changes=[]
for i,path in enumerate(paths):
 data=read(path)
 text=data.decode()
 assert text.count(old)==1,'Logo component differs; inspect before changing'
 if i==1:assert '{{BASE_PATH}}' not in text
 updated=text.replace(old,new,1)
 assert updated.replace(new,old,1)==text
 assert updated.count('{{BASE_PATH}}')==text.count('{{BASE_PATH}}')
 saved=folder/('original-'+str(i)+'.js')
 saved.write_bytes(data);os.chmod(saved,0o600)
 manifest.append({'path':path,'backup':saved.name,'sha256':hashlib.sha256(data).hexdigest()})
 changes.append((path,updated.encode()))
(folder/'manifest.json').write_text(json.dumps(manifest))
restore='''#!/bin/sh
set -eu
cd -- "$(dirname -- "$0")"
python3 - <<'PY'
import pathlib,json,hashlib,subprocess
for m in json.loads(pathlib.Path('manifest.json').read_text()):
 b=pathlib.Path(m['backup']).read_bytes()
 assert hashlib.sha256(b).hexdigest()==m['sha256']
 subprocess.run(['docker','exec','-i','-u','0','n8n-n8n-1','sh','-c','cat > "$1"','sh',m['path']],input=b,check=True)
print('Original logos restored; raw and processed files restored independently.')
PY
'''
(folder/'restore.sh').write_text(restore);os.chmod(folder/'restore.sh',0o700)
try:
 for path,data in changes:
  write(path,data)
  subprocess.run(['docker','exec','n8n-n8n-1','node','--check',path],check=True,capture_output=True)
 with urllib.request.urlopen('https://n8n.rezzentech.com/assets/'+pathlib.Path(paths[1]).name+'?qb=safe',timeout=40) as r:
  code=r.read().decode()
  assert 'javascript' in r.headers.get('Content-Type','')
  assert new in code and '{{BASE_PATH}}' not in code
 for asset in ['vendor-BpMiN8nO.css','InstanceAiView-Db1tW1fK.js','vendor-DOLkldDA.js']:
  with urllib.request.urlopen('https://n8n.rezzentech.com/assets/'+asset,timeout=30) as r:
   assert r.status==200 and 'text/html' not in r.headers.get('Content-Type','')
except Exception:
 subprocess.run(['sh',str(folder/'restore.sh')],check=True)
 raise
print(json.dumps({'logo':'QB','live_bundle':'verified','base_path_placeholders':False,'asset_types':'verified','backup':str(folder),'restart':False}))
