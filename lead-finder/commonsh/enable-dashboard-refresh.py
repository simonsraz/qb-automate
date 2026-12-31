import json, subprocess, urllib.request, datetime, os, base64

c = json.loads(subprocess.check_output(['docker','inspect','n8n-n8n-1']))[0]
ip = next(v['IPAddress'] for v in c['NetworkSettings']['Networks'].values() if v.get('IPAddress'))

def api(path, method='GET', body=None):
    request = urllib.request.Request('http://' + ip + ':5678/api/v1/' + path, method=method,
        data=json.dumps(body).encode() if body is not None else None,
        headers={'X-N8N-API-KEY':p['key'],'Content-Type':'application/json'})
    with urllib.request.urlopen(request, timeout=60) as response:
        return json.load(response)

targets = [
    ('BdQAHptMDjB3az4V','Render Job Progress','personal-lead-engine'),
    ('tIi7dicQQMSs4ezx','Render Lead List','quick-business-leads'),
]
workflows = [api('workflows/' + wid) for wid,_,_ in targets]
backup = '/root/qb-automate-backups/before-dashboard-refresh-' + datetime.datetime.now(datetime.timezone.utc).strftime('%Y%m%dT%H%M%SZ') + '.json'
with os.fdopen(os.open(backup,os.O_WRONLY|os.O_CREAT|os.O_EXCL,0o600),'w') as target:
    json.dump(workflows,target)
tag = '<meta http-equiv="refresh" content="120">'
for workflow, (_,node_name,_) in zip(workflows,targets):
    node = next(n for n in workflow['nodes'] if n['name']==node_name)
    code = node['parameters']['jsCode']
    if tag not in code:
        assert 'http-equiv="refresh"' not in code, 'Existing refresh configuration needs inspection'
        assert code.count('<meta charset="utf-8">')==1, 'Expected one HTML header'
        node['parameters']['jsCode'] = code.replace('<meta charset="utf-8">','<meta charset="utf-8">'+tag,1)
        saved = api('workflows/' + workflow['id'],'PUT',{k:workflow[k] for k in ['name','nodes','connections','settings']})
        if workflow['active']:
            api('workflows/' + workflow['id'] + '/activate','POST',{'versionId':saved['versionId']})
    check = api('workflows/' + workflow['id'])
    assert check['active'] and check['versionId']==check['activeVersionId']
access = json.loads(p['access'])
authorization = 'Basic ' + base64.b64encode((access['username']+':'+access['password']).encode()).decode()
for _,_,path in targets:
    request = urllib.request.Request('https://n8n.rezzentech.com/webhook/'+path,headers={'Authorization':authorization})
    with urllib.request.urlopen(request,timeout=45) as response:
        html = response.read().decode()
        assert response.status==200 and html.count(tag)==1
    print(json.dumps({'page':path,'refresh_seconds':120,'live_http_status':200}))
print(json.dumps({'backup':backup,'manual_sends':0}))
