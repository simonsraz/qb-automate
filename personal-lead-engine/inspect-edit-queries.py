import json,subprocess
c=json.loads(subprocess.check_output(['docker','inspect','n8n-postgres-1']))[0];e=dict(v.split('=',1) for v in c['Config']['Env'] if '=' in v)
q="SELECT jsonb_build_object('workflow',id,'node',n->>'name','query',n->'parameters'->>'query') FROM workflow_entity CROSS JOIN LATERAL jsonb_array_elements(nodes::jsonb)n WHERE id IN('BdQAHptMDjB3az4V','DFwjA5pKyCvZxRSx') AND n->>'name' IN('Read Job Progress','Claim Approved Email')"
print(subprocess.check_output(['docker','exec','n8n-postgres-1','psql','-U',e.get('POSTGRES_USER','postgres'),'-d',e.get('POSTGRES_DB','n8n'),'-At','-c',q],text=True))
