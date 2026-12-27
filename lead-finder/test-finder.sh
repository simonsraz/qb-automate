#!/bin/sh
python3 - <<'PY'
import json, subprocess
command=['docker','exec','-e','N8N_RUNNERS_ENABLED=false','-e','N8N_RUNNERS_BROKER_PORT=5689','n8n-n8n-1','n8n','execute','--id=dc7k6pisKuOZ2OLB','--rawOutput']
try:
 result=subprocess.run(command,capture_output=True,text=True,timeout=180)
 print(json.dumps({'cli_exit_code':result.returncode}))
 # Return aggregate fields only; execution output can contain contact records.
 text=result.stdout
 decoder=json.JSONDecoder()
 data=None
 for i,char in enumerate(text):
  if char=='{':
   try:
    candidate,_=decoder.raw_decode(text[i:])
    if isinstance(candidate,dict) and ('data' in candidate or 'resultData' in candidate):data=candidate;break
   except ValueError:pass
 if data:
  root=data if 'resultData' in data else data.get('data',data)
  result_data=root.get('resultData',root)
  rd=result_data.get('runData',{})
  print(json.dumps({'executed_nodes':list(rd)}))
  for name in ['Execution Summary','Budget Summary','Failure Summary']:
   for execution in rd.get(name,[]):
    for branch in execution.get('data',{}).get('main',[]):
     for item in branch or []:
      allowed=['status','reason','provider_results','discovered','qualified','prospects_saved','sources_saved','api_requests','requests_today','storage_approved','contact_storage_approved','crm_excluded']
      print(json.dumps({'node':name,'summary':{k:v for k,v in item.get('json',{}).items() if k in allowed}}))
  error=result_data.get('error')
  if error: print(json.dumps({'error_name':error.get('name'),'error_node':error.get('node',{}).get('name')}))
 else:
  for marker in ['EADDRINUSE','Unrecognized node type','Execution was successful','Error executing workflow','task runner','Task runner']:
   if marker in result.stdout+result.stderr:print('CLI diagnostic marker: '+marker)
except subprocess.TimeoutExpired:
 print('CLI validation timed out; inspect execution state before retrying.')
PY
