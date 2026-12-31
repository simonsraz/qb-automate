import json, subprocess, urllib.request, datetime, os

container = json.loads(subprocess.check_output(['docker', 'inspect', 'n8n-n8n-1']))[0]
ip = next(v['IPAddress'] for v in container['NetworkSettings']['Networks'].values() if v.get('IPAddress'))

def api(path, method='GET', body=None):
    request = urllib.request.Request(
        'http://' + ip + ':5678/api/v1/' + path,
        method=method,
        data=json.dumps(body).encode() if body is not None else None,
        headers={'X-N8N-API-KEY': p['key'], 'Content-Type': 'application/json'},
    )
    with urllib.request.urlopen(request, timeout=60) as response:
        return json.load(response)

wid = 'pYo1jwk45ZxPPrH9'
workflow = api('workflows/' + wid)
settings = next(n for n in workflow['nodes'] if n['name'] == 'Settings')
original = 'প্রতিদিনের বিক্রি, স্টক আর লাভ-লোকসানের হিসাব যদি মুহূর্তেই দেখতে পারতেন, কেমন হতো?'
replacement = 'আপনার রেস্টুরেন্টের প্রতিদিনের বিক্রি, খরচ ও স্টকের হিসাব রাখার জন্য আমরা সফটওয়্যার দিয়ে থাকি।'
code = settings['parameters']['jsCode']
assert code.count(original) == 1, 'Expected original sentence exactly once; inspect current state'
backup = '/root/qb-automate-backups/before-outreach-message-' + datetime.datetime.now(datetime.timezone.utc).strftime('%Y%m%dT%H%M%SZ') + '.json'
with os.fdopen(os.open(backup, os.O_WRONLY | os.O_CREAT | os.O_EXCL, 0o600), 'w') as target:
    json.dump(workflow, target)
settings['parameters']['jsCode'] = code.replace(original, replacement)
saved = api('workflows/' + wid, 'PUT', {k: workflow[k] for k in ['name', 'nodes', 'connections', 'settings']})
if workflow['active']:
    api('workflows/' + wid + '/activate', 'POST', {'versionId': saved['versionId']})
current = api('workflows/' + wid)
current_code = next(n for n in current['nodes'] if n['name'] == 'Settings')['parameters']['jsCode']
assert replacement in current_code and original not in current_code
assert current['active'] == workflow['active']
assert not current['active'] or current['activeVersionId'] == current['versionId']
print(json.dumps({'message_updated': True, 'active': current['active'], 'published': current['activeVersionId'] == current['versionId'], 'manual_sends': 0, 'backup': backup}))
