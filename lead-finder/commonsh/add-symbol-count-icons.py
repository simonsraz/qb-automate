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
backup = root / 'backups' / ('before-symbol-count-icons-' + datetime.datetime.now(datetime.timezone.utc).strftime('%Y%m%dT%H%M%SZ') + '.json')
backup.write_text(json.dumps(workflows), encoding='utf-8')
access = json.loads((root / 'lead-finder/.lead-viewer-access.json').read_text())
auth = 'Basic ' + base64.b64encode((access['username'] + ':' + access['password']).encode()).decode()
for workflow, (_, name, page, source, title) in zip(workflows, targets):
    node = next(n for n in workflow['nodes'] if n['name'] == name)
    code = node['parameters']['jsCode']
    personal = page == 'personal-lead-engine'
    symbol = ('<g data-channel="email" transform="translate(1 1)"><rect width="24" height="20" rx="5" fill="white"/><rect x="3" y="4" width="18" height="12" rx="2" fill="none" stroke="#2563eb" stroke-width="2"/><path d="m4 5 8 6 8-6" fill="none" stroke="#2563eb" stroke-width="2"/></g>' if personal else '<g data-channel="whatsapp" transform="translate(1 1)"><rect width="24" height="24" rx="6" fill="white"/><path d="M5 20 6 16a8 8 0 1 1 4 3Z" fill="none" stroke="#116856" stroke-width="2"/><path d="M9 7c-3 3 4 10 7 7l-2-2-2 1-2-2 1-2Z" fill="#116856"/></g>')
    color = '#2563eb' if personal else '#116856'
    svg = '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 64 64"><rect width="64" height="64" rx="12" fill="'+color+'"/><text x="34" y="43" text-anchor="middle" dominant-baseline="central" fill="white" font-family="Arial,sans-serif" font-weight="700" font-size="\'+tabCountSize+\'">\'+tabCountText+\'</text>'+symbol+'</svg>'
    line = 'const tabCountIcon="data:image/svg+xml,"+encodeURIComponent(\''+svg+'\');'
    code, n = re.subn(r'const tabCountIcon=.*?;(?=\n)', lambda _: line, code, count=1)
    assert n == 1
    code = code.replace('tabCountText.length<=2?48:tabCountText.length===3?34:27', 'tabCountText.length<=2?42:tabCountText.length===3?30:24')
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
        assert 'data-channel=' in urllib.parse.unquote(icon_url)
        actual = re.search(r'<title>(.*?)</title>', html).group(1)
        assert response.status == 200 and re.match(r'^\(\d+\) (Emails|WhatsApp) today', actual)
        assert '<meta http-equiv="refresh" content="120">' in html
        print(page + ': HTTP 200; title: ' + actual)
