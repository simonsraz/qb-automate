"""Add small channel symbols to large pinned-tab count favicons."""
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
backup = root / 'backups' / ('before-shield-count-icons-' + datetime.datetime.now(datetime.timezone.utc).strftime('%Y%m%dT%H%M%SZ') + '.json')
backup.write_text(json.dumps(workflows), encoding='utf-8')
access = json.loads((root / 'lead-finder/.lead-viewer-access.json').read_text())
auth = 'Basic ' + base64.b64encode((access['username'] + ':' + access['password']).encode()).decode()
for workflow, (_, name, page, source, title) in zip(workflows, targets):
    node = next(n for n in workflow['nodes'] if n['name'] == name)
    code = node['parameters']['jsCode']
    color = '#2563eb' if page == 'personal-lead-engine' else '#16a34a'
    svg = '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 64 64"><path d="M32 2 59 12v22c0 14-13 23-27 29C18 57 5 48 5 34V12Z" fill="'+color+'"/><text x="32" y="30" text-anchor="middle" dominant-baseline="central" fill="white" font-family="Arial,sans-serif" font-weight="700" font-size="\'+tabCountSize+\'">\'+tabCountText+\'</text></svg>'
    line = 'const tabCountIcon="data:image/svg+xml,"+encodeURIComponent(\''+svg+'\');'
    code, n = re.subn(r'const tabCountIcon=.*?;(?=\n)', lambda _: line, code, count=1)
    assert n == 1
    code = re.sub(r'const tabCountSize=.*?;', 'const tabCountSize=tabCountText.length===1?43:tabCountText.length===2?36:tabCountText.length===3?26:20;', code, count=1)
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
        assert 'today-sent-badge' not in html and 'today-zone' not in html
        assert 'data:image/svg+xml,' in html
        import urllib.parse
        icon_url=re.search(r'<link rel="icon"[^>]*href="([^"]+)"',html).group(1)
        assert 'data-channel=' not in urllib.parse.unquote(icon_url)
        assert 'M32 2 59 12' in urllib.parse.unquote(icon_url)
        actual = re.search(r'<title>(.*?)</title>', html).group(1)
        assert response.status == 200 and re.match(r'^\(\d+\) (Emails|WhatsApp) today', actual)
        assert '<meta http-equiv="refresh" content="120">' in html
        print(page + ': HTTP 200; title: ' + actual)
