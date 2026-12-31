import json,subprocess
c=json.loads(subprocess.check_output(['docker','inspect','n8n-postgres-1']))[0];env=dict(v.split('=',1) for v in c['Config']['Env'] if '=' in v)
def sql(q):return subprocess.check_output(['docker','exec','n8n-postgres-1','psql','-U',env.get('POSTGRES_USER','postgres'),'-d',env.get('POSTGRES_DB','n8n'),'-At','-c',q],text=True)
print(sql("SELECT json_build_object('id',id,'name',name,'type',type) FROM credentials_entity WHERE type ILIKE '%openai%' OR name ILIKE '%openai%'"))
print(sql("SELECT json_build_object('workflow',w.name,'node',n->>'name','type',n->>'type','credential_refs',n->'credentials') FROM workflow_entity w CROSS JOIN LATERAL jsonb_array_elements(w.nodes::jsonb)n WHERE (n->>'type' ILIKE '%openai%' OR n->'parameters'->>'url' LIKE 'https://api.openai.com/%') AND w.name NOT ILIKE '%GI-YT%' LIMIT 8"))
