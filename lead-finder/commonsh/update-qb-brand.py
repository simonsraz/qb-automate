"""Back up the editor bundle and replace its shared visible logo with QB."""
import subprocess,json,datetime,pathlib,os,hashlib,urllib.request

def run(*args):
 return subprocess.check_output(['docker','exec','n8n-n8n-1',*args])

script="const fs=require('fs');const root=fs.realpathSync('/usr/local/lib/node_modules/n8n/node_modules/n8n-editor-ui')+'/dist/assets';console.log(root+'/'+fs.readdirSync(root).find(f=>/^app-.*\\.js$/.test(f)))"
path=run('node','-e',script).decode().strip()
original=run('cat',path)
old='[P(R(MSe),{ref:`logo`,class:V([R(a).logo,{[R(a).dev]:R(r)===`dev`}])},null,8,[`class`]),i.value?(B(),T(R(FSe),{key:0,class:V(R(a).logoText)},null,8,[`class`])):L(``,!0),H(e.$slots,`default`)]'
new='[j(`span`,{ref:`logo`,style:`display:inline-flex;align-items:center;justify-content:center;min-width:44px;height:34px;border-radius:9px;background:#7c3aed;color:white;font:800 22px system-ui,sans-serif;letter-spacing:-1px`,"aria-label":`QB`},`QB`),H(e.$slots,`default`)]'
text=original.decode()
assert text.count(old)==1,'Expected exactly one shared logo component; inspect before patching'
folder=pathlib.Path('/root/qb-automate-backups')/('before-qb-brand-'+datetime.datetime.now(datetime.timezone.utc).strftime('%Y%m%dT%H%M%SZ'))
folder.mkdir(mode=0o700)
(folder/'original.js').write_bytes(original)
os.chmod(folder/'original.js',0o600)
(folder/'manifest.json').write_text(json.dumps({'container':'n8n-n8n-1','path':path,'sha256':hashlib.sha256(original).hexdigest()}))
restore='''#!/bin/sh
set -eu
cd -- "$(dirname -- "$0")"
python3 - <<'PY'
import json,subprocess,hashlib,pathlib
m=json.loads(pathlib.Path('manifest.json').read_text())
b=pathlib.Path('original.js').read_bytes()
assert hashlib.sha256(b).hexdigest()==m['sha256']
subprocess.run(['docker','exec','-i','-u','0',m['container'],'sh','-c','cat > "$1"','sh',m['path']],input=b,check=True)
print('Original n8n logo restored. Hard-refresh browser tabs.')
PY
'''
(folder/'restore.sh').write_text(restore)
os.chmod(folder/'restore.sh',0o700)
updated=text.replace(old,new).encode()
subprocess.run(['docker','exec','-i','-u','0','n8n-n8n-1','sh','-c','cat > "$1"','sh',path],input=updated,check=True)
check=subprocess.run(['docker','exec','n8n-n8n-1','node','--check',path],capture_output=True)
if check.returncode:
 subprocess.run(['docker','exec','-i','-u','0','n8n-n8n-1','sh','-c','cat > "$1"','sh',path],input=original,check=True)
 raise RuntimeError('Syntax check failed; restored original')
with urllib.request.urlopen('https://n8n.rezzentech.com/assets/'+pathlib.Path(path).name+'?qb=1',timeout=40) as r:
 live=r.read();assert r.status==200 and new.encode() in live and old.encode() not in live
print(json.dumps({'brand':'QB','syntax':'passed','live_asset':200,'backup':str(folder),'restore':'sh '+str(folder/'restore.sh')}))
