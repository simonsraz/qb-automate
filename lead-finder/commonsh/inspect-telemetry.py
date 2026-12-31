import json,subprocess,urllib.request
c=json.loads(subprocess.check_output(['docker','inspect','n8n-n8n-1']))[0]
env=dict(x.split('=',1) for x in c['Config']['Env'] if '=' in x)
print(json.dumps({'diagnostics':env.get('N8N_DIAGNOSTICS_ENABLED','default'),'compose_directory':c['Config']['Labels'].get('com.docker.compose.project.working_dir'),'compose_files':c['Config']['Labels'].get('com.docker.compose.project.config_files')}))
ip=next(v['IPAddress'] for v in c['NetworkSettings']['Networks'].values() if v.get('IPAddress'))
with urllib.request.urlopen('http://'+ip+':5678/rest/settings',timeout=30) as r:
 d=json.load(r).get('data',{})
 print(json.dumps({'diagnostics_settings':d.get('diagnostics'),'telemetry':d.get('telemetry')}))
 print(json.dumps({k:v for k,v in d.items() if any(s in k.lower() for s in ['telemetry','diagnostic'])}))
compose=open('/opt/n8n/compose.yaml').read()
print('\n'.join(line for line in compose.splitlines() if any(s in line for s in ['n8n:', 'environment:', 'DIAGNOSTICS', 'N8N_', 'image:']) and not any(s in line for s in ['KEY','SECRET','PASSWORD','TOKEN'])))
logs=subprocess.check_output(['docker','logs','--since','15m','--tail','150','n8n-n8n-1'],stderr=subprocess.STDOUT).decode()
print(json.dumps({'recent_rate_limit_lines':sum('429' in x or 'Too Many Requests' in x for x in logs.splitlines())}))
