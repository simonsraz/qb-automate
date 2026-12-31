import pathlib,json,subprocess,urllib.request,hashlib
folder=sorted(pathlib.Path('/root/qb-automate-backups').glob('before-qb-brand-*'))[-1]
m=json.loads((folder/'manifest.json').read_text())
cache='/home/node/.cache/n8n/public/assets/'+pathlib.Path(m['path']).name
old=subprocess.check_output(['docker','exec','n8n-n8n-1','cat',cache])
assert b'"aria-label":`QB`' not in old
(folder/'original-cache.js').write_bytes(old)
updated=subprocess.check_output(['docker','exec','n8n-n8n-1','cat',m['path']])
subprocess.run(['docker','exec','-i','-u','0','n8n-n8n-1','sh','-c','cat > "$1"','sh',cache],input=updated,check=True)
m.update(cache_path=cache,cache_sha256=hashlib.sha256(old).hexdigest())
(folder/'manifest.json').write_text(json.dumps(m))
restore=(folder/'restore.sh').read_text()
restore=restore.replace("print('Original n8n logo restored. Hard-refresh browser tabs.')", "b=pathlib.Path('original-cache.js').read_bytes()\nassert hashlib.sha256(b).hexdigest()==m['cache_sha256']\nsubprocess.run(['docker','exec','-i','-u','0',m['container'],'sh','-c','cat > \"$1\"','sh',m['cache_path']],input=b,check=True)\nprint('Original n8n logo restored. Hard-refresh browser tabs.')")
(folder/'restore.sh').write_text(restore)
with urllib.request.urlopen('https://n8n.rezzentech.com/assets/'+pathlib.Path(cache).name+'?qb=3',timeout=40) as r:
 assert r.status==200 and b'"aria-label":`QB`' in r.read()
print('Live QB branding HTTP200 verified. Restore: sh '+str(folder/'restore.sh'))
