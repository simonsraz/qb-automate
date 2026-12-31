import json,subprocess,re
c=json.loads(subprocess.check_output(['docker','inspect','n8n-postgres-1']))[0];env=dict(v.split('=',1) for v in c['Config']['Env'] if '=' in v)
q="SELECT n->'parameters' FROM workflow_entity w CROSS JOIN LATERAL jsonb_array_elements(w.nodes::jsonb)n WHERE w.name='QB WhatsApp - Smart Follow Up V2' AND n->>'name'='Review Conversation'"
s=json.loads(subprocess.check_output(['docker','exec','n8n-postgres-1','psql','-U',env.get('POSTGRES_USER','postgres'),'-d',env.get('POSTGRES_DB','n8n'),'-At','-c',q],text=True))
body=s.get('jsonBody','');models=re.findall(r'model[\"\x27]?\s*:\s*[\"\x27]([^\"\x27]+)',body)
print(json.dumps({'url':s.get('url'),'authentication':s.get('authentication'),'nodeCredentialType':s.get('nodeCredentialType'),'models':models}))
