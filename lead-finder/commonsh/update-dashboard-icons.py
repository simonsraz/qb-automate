"""Set page-specific favicons on the two existing dashboard renderers."""
import base64
import datetime
import json
import pathlib
import re
import urllib.parse
import urllib.request

ROOT = pathlib.Path(__file__).resolve().parents[2]
TARGETS = [
    ('tIi7dicQQMSs4ezx', 'Render Lead List', 'quick-business-leads',
     'lead-finder/render-leads.js', '#116856',
     '<path d="M16 43V29h7v14zm12 0V22h7v21zm12 0V15h7v28z" fill="white"/>'),
    ('BdQAHptMDjB3az4V', 'Render Job Progress', 'personal-lead-engine',
     'personal-lead-engine/render-progress.js', '#2563eb',
     '<g fill="none" stroke="white" stroke-width="4" stroke-linejoin="round"><rect x="13" y="23" width="38" height="27" rx="4"/><path d="M24 23v-7h16v7M13 34h38M28 34v6h8v-6"/></g>'),
]


def with_icon(code, tag):
    code = re.sub(r'<link\b[^>]*rel=["\'](?:shortcut )?icon["\'][^>]*>', '', code)
    marker = '<meta charset="utf-8">'
    assert code.count(marker) == 1, 'Expected one dashboard HTML head'
    return code.replace(marker, marker + tag, 1)


def main():
    cfg = {}
    for line in (ROOT / 'lead-finder/.env').read_text().splitlines():
        if '=' in line and not line.startswith('#'):
            key, value = line.split('=', 1)
            cfg[key.strip()] = value.strip().strip('"').strip("'")
    base = cfg['N8N_BASE_URL'].rstrip('/')

    def api(path, method='GET', body=None):
        req = urllib.request.Request(base + '/api/v1/' + path, method=method,
            data=json.dumps(body).encode() if body is not None else None,
            headers={'X-N8N-API-KEY': cfg['N8N_API_KEY'], 'Content-Type': 'application/json'})
        with urllib.request.urlopen(req, timeout=45) as response:
            return json.load(response)

    workflows = [api('workflows/' + target[0]) for target in TARGETS]
    backup = ROOT / 'backups' / ('before-dashboard-icons-' + datetime.datetime.now(datetime.timezone.utc).strftime('%Y%m%dT%H%M%SZ') + '.json')
    backup.parent.mkdir(exist_ok=True)
    backup.write_text(json.dumps(workflows), encoding='utf-8')
    access = json.loads((ROOT / 'lead-finder/.lead-viewer-access.json').read_text())
    auth = 'Basic ' + base64.b64encode((access['username'] + ':' + access['password']).encode()).decode()

    for workflow, (_, node_name, page, filename, color, shape) in zip(workflows, TARGETS):
        svg = '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 64 64"><rect width="64" height="64" rx="14" fill="' + color + '"/>' + shape + '</svg>'
        tag = '<link rel="icon" type="image/svg+xml" href="data:image/svg+xml,' + urllib.parse.quote(svg, safe='') + '">'
        node = next(n for n in workflow['nodes'] if n['name'] == node_name)
        node['parameters']['jsCode'] = with_icon(node['parameters']['jsCode'], tag)
        saved = api('workflows/' + workflow['id'], 'PUT', {k: workflow[k] for k in ['name', 'nodes', 'connections', 'settings']})
        if workflow['active']:
            api('workflows/' + workflow['id'] + '/activate', 'POST', {'versionId': saved['versionId']})
        check = api('workflows/' + workflow['id'])
        assert check['active'] == workflow['active']
        assert not workflow['active'] or check['versionId'] == check['activeVersionId']
        source = ROOT / filename
        source.write_text(with_icon(source.read_text(encoding='utf-8'), tag), encoding='utf-8')
        req = urllib.request.Request(base + '/webhook/' + page, headers={'Authorization': auth})
        with urllib.request.urlopen(req, timeout=45) as response:
            html = response.read().decode()
            assert response.status == 200 and html.count(tag) == 1
        print(page + ': published; live HTTP 200; page-specific favicon verified')


if __name__ == '__main__':
    main()
