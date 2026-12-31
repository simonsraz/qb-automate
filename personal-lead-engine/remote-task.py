import os,json,subprocess,pathlib,sys,base64
root=pathlib.Path(__file__).resolve().parent.parent
cfg={}
for line in (root/'lead-finder/.env').read_text().splitlines():
 if '=' in line and not line.startswith('#'):
  k,v=line.split('=',1);cfg[k.strip()]=v.strip().strip('\"').strip("'")
payload={'key':cfg['N8N_API_KEY']}
for arg in sys.argv[2:]:
 k,path=arg.split('=',1);payload[k]=(root/path).read_text(encoding='utf-8-sig')
payload['code']=(root/sys.argv[1]).read_text(encoding='utf-8-sig')
bootstrap="python3 -c \"import sys,json,base64;p=json.loads(base64.b64decode(sys.stdin.read()));exec(p['code'])\""
r=subprocess.run(['C:/Program Files/PuTTY/plink.exe','-batch','-l','root','-hostkey',cfg['STUDIO_SERVER_HOSTKEY'],'-i',cfg['STUDIO_SERVER_KEY'],cfg['STUDIO_SERVER_HOST'],bootstrap],input=base64.b64encode(json.dumps(payload).encode()).decode(),text=True,capture_output=True)
print(r.stdout);print(r.stderr,file=sys.stderr);sys.exit(r.returncode)
