"""Style the existing QB logo and editor favicon, preserving processed assets."""
import datetime,json,pathlib,subprocess,os,struct,urllib.request

def read(path):return subprocess.check_output(['docker','exec','n8n-n8n-1','cat',path])
def write(path,data):subprocess.run(['docker','exec','-i','-u','0','n8n-n8n-1','sh','-c','cat > "$1"','sh',path],input=data,check=True,capture_output=True)

m=json.loads(pathlib.Path('/root/qb-automate-backups/before-qb-brand-20261231T121647Z/manifest.json').read_text())
paths=[m['path'],m['cache_path']]
folder=pathlib.Path('/root/qb-automate-backups')/('before-blue-qb-ai-'+datetime.datetime.now(datetime.timezone.utc).strftime('%Y%m%dT%H%M%SZ'))
folder.mkdir(mode=0o700)
backups=[]
def backup(path):
 data=read(path);name='original-'+str(len(backups));(folder/name).write_bytes(data);os.chmod(folder/name,0o600)
 backups.append({'path':path,'backup':name});return data

old='border-radius:9px;background:#7c3aed;color:white;font:800 22px system-ui,sans-serif;letter-spacing:-1px'
new='background:transparent;color:#3b82f6;font:800 25px system-ui,sans-serif;letter-spacing:-1px'
for i,path in enumerate(paths):
 text=backup(path).decode();assert text.count(old)==1
 changed=text.replace(old,new,1)
 assert changed.replace(new,old,1)==text
 if i==1:assert '{{BASE_PATH}}' not in changed
 write(path,changed.encode())
 subprocess.run(['docker','exec','n8n-n8n-1','node','--check',path],check=True,capture_output=True)

# Original pixel AI monogram inside a blue outlined microchip on transparency.
glyphs={'A':['01110','11011','11011','11111','11011','11011','11011'],
        'I':['111','010','010','010','010','010','111']}
ink=set()
for glyph,start in [('A',6),('I',19)]:
 for y,row in enumerate(glyphs[glyph]):
  for x,v in enumerate(row):
   if v=='1':
    for dx in range(2):
     for dy in range(2):ink.add((start+x*2+dx,9+y*2+dy))
for x in range(3,29):
 for y in [3,4,27,28]:ink.add((x,y))
for y in range(3,29):
 for x in [3,4,27,28]:ink.add((x,y))
for t in [9,15,21]:
 for a in range(3):
  for b in range(2):
   ink.update([(t+b,a),(t+b,31-a),(a,t+b),(31-a,t+b)])
pixels=bytearray();mask=bytearray()
for y in reversed(range(32)):
 bits=0
 for x in range(32):
  filled=(x,y) in ink
  pixels.extend((246,130,59,255) if filled else (0,0,0,0))
  if not filled:bits|=1<<(31-x)
 mask.extend(bits.to_bytes(4,'big'))
bmp=struct.pack('<IiiHHIIiiII',40,32,64,1,32,0,len(pixels),0,0,0,0)+pixels+mask
icon=struct.pack('<HHH',0,1,1)+struct.pack('<BBBBHHII',32,32,0,0,1,32,len(bmp),22)+bmp
favicon=str(pathlib.Path(paths[0]).parents[1]/'favicon.ico')
backup(favicon);write(favicon,icon)
(folder/'manifest.json').write_text(json.dumps(backups))
(folder/'restore.sh').write_text('''#!/bin/sh
set -eu
cd -- "$(dirname -- "$0")"
python3 - <<'PY'
import json,pathlib,subprocess
for m in json.loads(pathlib.Path('manifest.json').read_text()):
 subprocess.run(['docker','exec','-i','-u','0','n8n-n8n-1','sh','-c','cat > "$1"','sh',m['path']],input=pathlib.Path(m['backup']).read_bytes(),check=True)
PY
''');os.chmod(folder/'restore.sh',0o700)
with urllib.request.urlopen('https://n8n.rezzentech.com/assets/'+pathlib.Path(paths[1]).name+'?brand=blue',timeout=40) as r:
 text=r.read().decode();assert new in text and '{{BASE_PATH}}' not in text
with urllib.request.urlopen('https://n8n.rezzentech.com/favicon.ico?brand=ai-blue',timeout=30) as r:
 assert r.status==200 and r.read()==icon
print(json.dumps({'logo':'blue QB, transparent background','favicon':'blue AI microchip','live_checks':'passed','backup':str(folder)}))
