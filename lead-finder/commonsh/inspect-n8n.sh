#!/bin/sh
python3 - <<'PY'
import json
import re
import subprocess

container = json.loads(subprocess.check_output(['docker', 'inspect', 'n8n-postgres-1']))[0]
env = dict(value.split('=', 1) for value in container['Config']['Env'] if '=' in value)
query = "SELECT json_build_object('id',id,'name',name,'active',active,'nodes',nodes,'connections',connections) FROM workflow_entity WHERE name ILIKE '%Universal%WhatsApp%';"
result = subprocess.run(['docker', 'exec', 'n8n-postgres-1', 'psql', '-U', env.get('POSTGRES_USER', 'postgres'), '-d', env.get('POSTGRES_DB', env.get('POSTGRES_USER', 'postgres')), '-At', '-c', query], capture_output=True, text=True)
if result.returncode:
    print(result.stderr)
    raise SystemExit(result.returncode)
for line in result.stdout.splitlines():
    workflow = json.loads(line)
    print(json.dumps({'id': workflow['id'], 'name': workflow['name'], 'active': workflow['active']}))
    for node in workflow['nodes']:
        parameters = node.get('parameters', {})
        print(json.dumps({'node': node['name'], 'type': node['type'], 'disabled': node.get('disabled', False), 'parameter_keys': list(parameters), 'credential_types': list(node.get('credentials', {}))}))
        if node['name'] == 'Settings':
            code = parameters.get('jsCode', '')
            flags = re.findall(r'\b([A-Za-z_][A-Za-z0-9_]*)\s*:\s*(true|false|\d+)\b', code)
            print(json.dumps({'settings_flags': dict(flags)}))
    connected = {edge['node'] for value in workflow['connections'].values() for branch in value.get('main', []) for edge in branch}
    print(json.dumps({'send_node_connected': 'Send WhatsApp' in connected}))
    execution_query = 'SELECT json_build_object(\'id\',id,\'status\',status,\'startedAt\',"startedAt",\'stoppedAt\',"stoppedAt") FROM execution_entity WHERE "workflowId" = \'' + workflow['id'] + '\' ORDER BY id DESC LIMIT 5;'
    executions = subprocess.run(['docker', 'exec', 'n8n-postgres-1', 'psql', '-U', env.get('POSTGRES_USER', 'postgres'), '-d', env.get('POSTGRES_DB', env.get('POSTGRES_USER', 'postgres')), '-At', '-c', execution_query], capture_output=True, text=True)
    print('Recent executions:')
    print(executions.stdout if executions.returncode == 0 else executions.stderr)
PY
