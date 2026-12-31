import pathlib,json,subprocess,urllib.request,re
folder=sorted(pathlib.Path('/root/qb-automate-backups').glob('before-qb-brand-*'))[-1]
m=json.loads((folder/'manifest.json').read_text())
data=subprocess.check_output(['docker','exec','n8n-n8n-1','cat',m['path']])
print('Container QB present:',b'"aria-label":`QB`' in data)
print(subprocess.check_output(['docker','exec','n8n-n8n-1','sh','-c','find / -name app-C6MPzRaA.js 2>/dev/null || true']).decode())
print(subprocess.check_output(['docker','exec','n8n-n8n-1','sh','-c','ls -l "$1"*','sh',m['path']]).decode())
with urllib.request.urlopen('https://n8n.rezzentech.com/workflow',timeout=30) as r:
 html=r.read().decode();print('App URLs:',re.findall(r'[^"\s<>]*app-[^"\s<>]*\.js',html))
with urllib.request.urlopen('https://n8n.rezzentech.com/assets/'+pathlib.Path(m['path']).name+'?qb=2',timeout=40) as r:
 live=r.read();print('Live status:',r.status,'size:',len(live),'container size:',len(data),'QB:',b'"aria-label":`QB`' in live)
print('Restore: sh '+str(folder/'restore.sh'))
