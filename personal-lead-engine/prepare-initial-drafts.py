import subprocess,json
r=subprocess.run(['docker','exec','-e','N8N_RUNNERS_ENABLED=false','-e','N8N_RUNNERS_BROKER_PORT=5689','n8n-n8n-1','n8n','execute','--id=BxUyHc5ECTcopH5G','--rawOutput'],capture_output=True,text=True,timeout=180)
decoder=json.JSONDecoder()
for i,ch in enumerate(r.stdout):
 if ch!='{':continue
 try:
  obj,_=decoder.raw_decode(r.stdout[i:]);root=obj if 'resultData' in obj else obj.get('data',{})
  if 'resultData' not in root:continue
  d=root['resultData'];print(json.dumps({'exit':r.returncode,'nodes':list(d.get('runData',{})),'error_node':d.get('error',{}).get('node',{}).get('name'),'has_error':bool(d.get('error'))}));break
 except (ValueError,AttributeError):pass
else:raise RuntimeError('No execution result')
