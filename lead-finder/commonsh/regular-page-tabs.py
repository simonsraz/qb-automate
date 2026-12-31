"""Show the existing daily sent totals at the start of browser tab titles."""
import base64
import datetime
import json
import pathlib
import re
import urllib.request

root = pathlib.Path(__file__).resolve().parents[2]
cfg = {}
for line in (root / 'lead-finder/.env').read_text().splitlines():
    if '=' in line and not line.startswith('#'):
        key, value = line.split('=', 1)
        cfg[key.strip()] = value.strip().strip('"').strip("'")
base = cfg['N8N_BASE_URL'].rstrip('/')

def api(path, method='GET', body=None):
    request = urllib.request.Request(base + '/api/v1/' + path, method=method,
        data=json.dumps(body).encode() if body is not None else None,
        headers={'X-N8N-API-KEY': cfg['N8N_API_KEY'], 'Content-Type': 'application/json'})
    with urllib.request.urlopen(request, timeout=45) as response:
        return json.load(response)

targets = [
    ('BdQAHptMDjB3az4V', 'Render Job Progress', 'personal-lead-engine', 'personal-lead-engine/render-progress.js', '<title>(${esc(s.today_sent??0)}) Emails today | Personal Job Engine</title>'),
    ('tIi7dicQQMSs4ezx', 'Render Lead List', 'quick-business-leads', 'lead-finder/render-leads.js', '<title>(${esc($input.first().json.today_sent??0)}) WhatsApp today | QB Leads</title>'),
]
workflows = [api('workflows/' + target[0]) for target in targets]
backup = root / 'backups' / ('before-regular-page-tabs-' + datetime.datetime.now(datetime.timezone.utc).strftime('%Y%m%dT%H%M%SZ') + '.json')
backup.write_text(json.dumps(workflows), encoding='utf-8')
access = json.loads((root / 'lead-finder/.lead-viewer-access.json').read_text())
auth = 'Basic ' + base64.b64encode((access['username'] + ':' + access['password']).encode()).decode()
for workflow, (_, name, page, source, title) in zip(workflows, targets):
    node = next(n for n in workflow['nodes'] if n['name'] == name)
    code = node['parameters']['jsCode']
    personal = page == 'personal-lead-engine'
    label = 'Personal Job Engine' if personal else 'Quick Business Leads'
    field = 's.today_sent' if personal else '$input.first().json.today_sent'
    color = '#2563eb' if personal else '#116856'
    shape = '<g fill="none" stroke="white" stroke-width="4" stroke-linejoin="round"><rect x="13" y="23" width="38" height="27" rx="4"/><path d="M24 23v-7h16v7M13 34h38M28 34v6h8v-6"/></g>' if personal else '<path d="M16 43V29h7v14zm12 0V22h7v21zm12 0V15h7v28z" fill="white"/>'
    import urllib.parse
    svg='<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 64 64"><rect width="64" height="64" rx="14" fill="'+color+'"/>'+shape+'</svg>'
    icon='<link rel="icon" type="image/svg+xml" href="data:image/svg+xml,'+urllib.parse.quote(svg,safe='')+'">'
    code=re.sub(r'<title>.*?</title>',lambda _: '<title>'+label+'</title>',code,count=1)
    code,n=re.subn(r'<link rel="icon"[^>]*>',lambda _:icon,code,count=1);assert n==1
    code=re.sub(r'^const tab(?:SentCount|CountText|CountSize|CountIcon)=.*?;\n','',code,flags=re.M)
    assert 'qb-today-sent' not in code
    meta='<meta name="qb-today-sent" content="${esc('+field+'??0)}">'
    code=code.replace('<meta charset="utf-8">','<meta charset="utf-8">'+meta,1)
    node['parameters']['jsCode'] = code
    saved = api('workflows/' + workflow['id'], 'PUT', {k: workflow[k] for k in ['name', 'nodes', 'connections', 'settings']})
    if workflow['active']:
        api('workflows/' + workflow['id'] + '/activate', 'POST', {'versionId': saved['versionId']})
    check = api('workflows/' + workflow['id'])
    assert check['activeVersionId'] == check['versionId']
    (root / source).write_text(code, encoding='utf-8')
    request = urllib.request.Request(base + '/webhook/' + page, headers={'Authorization': auth})
    with urllib.request.urlopen(request, timeout=45) as response:
        html = response.read().decode()
        actual = re.search(r'<title>(.*?)</title>', html).group(1)
        assert response.status == 200 and actual == label
        assert re.search(r'<meta name="qb-today-sent" content="\d+">',html)
        assert '<meta http-equiv="refresh" content="120">' in html
        print(page + ': HTTP 200; title: ' + actual)
