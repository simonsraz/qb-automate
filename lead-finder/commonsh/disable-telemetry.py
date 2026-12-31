"""Disable diagnostics through Compose, preserving customized editor assets."""
import datetime,json,os,pathlib,subprocess,time,urllib.request

def execute(args, **kwargs):
 return subprocess.check_output(args, **kwargs)

container='n8n-n8n-1'
config=pathlib.Path('/opt/n8n/compose.yaml')
original=config.read_text()
assert 'N8N_DIAGNOSTICS_ENABLED' not in original, 'Inspect existing diagnostics setting first'
marker='      N8N_PORT: 5678'
assert original.count(marker)==1
stamp=datetime.datetime.now(datetime.timezone.utc).strftime('%Y%m%dT%H%M%SZ')
backup=pathlib.Path('/root/qb-automate-backups')/('before-disable-telemetry-'+stamp)
backup.mkdir(mode=0o700)
(backup/'compose.yaml').write_text(original)
os.chmod(backup/'compose.yaml',0o600)
script="const fs=require('fs');const root=fs.realpathSync('/usr/local/lib/node_modules/n8n/node_modules/n8n-editor-ui')+'/dist';const app=fs.readdirSync(root+'/assets').find(f=>/^app-.*\\.js$/.test(f));console.log(JSON.stringify([root+'/favicon.ico',root+'/assets/'+app,'/home/node/.cache/n8n/public/assets/'+app]))"
paths=json.loads(execute(['docker','exec',container,'node','-e',script]))
assets=[]
for i,path in enumerate(paths):
 data=execute(['docker','exec',container,'cat',path])
 saved=backup/('asset-'+str(i))
 saved.write_bytes(data)
 assets.append({'path':path,'backup':saved.name})
(backup/'assets.json').write_text(json.dumps(assets))
config.write_text(original.replace(marker,marker+'\n      N8N_DIAGNOSTICS_ENABLED: "false"',1))
try:
 subprocess.run(['docker','compose','-f',str(config),'config','--quiet'],check=True,capture_output=True)
except Exception:
 config.write_text(original)
 raise
print('Configuration backed up; diagnostics disabled; restarting n8n.',flush=True)
subprocess.run(['docker','compose','-f',str(config),'up','-d','--no-deps','n8n'],cwd='/opt/n8n',check=True,capture_output=True)
healthy=False
for attempt in range(50):
 try:
  with urllib.request.urlopen('https://n8n.rezzentech.com/healthz',timeout=5) as r:
   if r.status==200:
    healthy=True
    break
 except Exception:
  pass
 time.sleep(1)
assert healthy, 'n8n health did not recover; inspect container logs'
for asset in assets:
 subprocess.run(['docker','exec','-i','-u','0',container,'sh','-c','cat > "$1"','sh',asset['path']],input=(backup/asset['backup']).read_bytes(),check=True,capture_output=True)
c=json.loads(execute(['docker','inspect',container]))[0]
env=dict(item.split('=',1) for item in c['Config']['Env'] if '=' in item)
assert env['N8N_DIAGNOSTICS_ENABLED']=='false'
with urllib.request.urlopen('https://n8n.rezzentech.com/healthz',timeout=15) as r:
 assert r.status==200
app=pathlib.Path(paths[1]).name
with urllib.request.urlopen('https://n8n.rezzentech.com/assets/'+app+'?verify=telemetry-off',timeout=30) as r:
 assert b'"aria-label":`QB`' in r.read()
print(json.dumps({'diagnostics_enabled':False,'health':200,'qb_branding':'preserved','backup':str(backup)}),flush=True)
