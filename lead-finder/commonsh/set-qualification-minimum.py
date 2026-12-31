import json, subprocess, urllib.request, datetime, os, re

c = json.loads(subprocess.check_output(['docker', 'inspect', 'n8n-n8n-1']))[0]
ip = next(v['IPAddress'] for v in c['NetworkSettings']['Networks'].values() if v.get('IPAddress'))
def api(path, method='GET', body=None):
    req = urllib.request.Request('http://' + ip + ':5678/api/v1/' + path, method=method,
        data=json.dumps(body).encode() if body is not None else None,
        headers={'X-N8N-API-KEY': p['key'], 'Content-Type': 'application/json'})
    with urllib.request.urlopen(req, timeout=60) as response:
        return json.load(response)

wid = 'dc7k6pisKuOZ2OLB'
w = api('workflows/' + wid)
node = next(n for n in w['nodes'] if n['name'] == 'Settings')
code = node['parameters']['jsCode']
pattern = r'(?m)^(\s*minimum_fit_score\s*:\s*)\d+'
assert len(re.findall(pattern, code)) == 1
old = int(re.search(r'minimum_fit_score\s*:\s*(\d+)', code).group(1))
backup = '/root/qb-automate-backups/before-minimum55-' + datetime.datetime.now(datetime.timezone.utc).strftime('%Y%m%dT%H%M%SZ') + '.json'
with os.fdopen(os.open(backup, os.O_WRONLY | os.O_CREAT | os.O_EXCL, 0o600), 'w') as out:
    json.dump(w, out)
node['parameters']['jsCode'] = re.sub(pattern, lambda m: m.group(1) + '55', code)
if old != 55:
    saved = api('workflows/' + wid, 'PUT', {k:w[k] for k in ['name','nodes','connections','settings']})
    if w['active']:
        api('workflows/' + wid + '/activate', 'POST', {'versionId':saved['versionId']})
check = api('workflows/' + wid)
assert check['nodes'] == w['nodes']
assert check['connections'] == w['connections']
assert check['active'] and check['versionId'] == check['activeVersionId']
print(json.dumps({'old_minimum':old,'minimum_fit_score':55,'active_published':True,'other_checks_unchanged':True,'historical_status_changes':0,'backup':backup}))
