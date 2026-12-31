"""Publish daily sent badges using aggregate queries, independent of table limits."""
import base64
import datetime
import json
import pathlib
import urllib.request

ROOT = pathlib.Path(__file__).resolve().parents[2]
cfg = {}
for line in (ROOT / 'lead-finder/.env').read_text().splitlines():
    if '=' in line and not line.startswith('#'):
        k, v = line.split('=', 1)
        cfg[k.strip()] = v.strip().strip('"').strip("'")
base = cfg['N8N_BASE_URL'].rstrip('/')

def api(path, method='GET', body=None):
    req = urllib.request.Request(base + '/api/v1/' + path, method=method,
        data=json.dumps(body).encode() if body is not None else None,
        headers={'X-N8N-API-KEY': cfg['N8N_API_KEY'], 'Content-Type': 'application/json'})
    with urllib.request.urlopen(req, timeout=45) as response:
        return json.load(response)

targets = [
    ('BdQAHptMDjB3az4V', 'Read Job Progress', 'Render Job Progress', 'personal-lead-engine', 'personal-lead-engine/render-progress.js'),
    ('tIi7dicQQMSs4ezx', 'Read Business Leads', 'Render Lead List', 'quick-business-leads', 'lead-finder/render-leads.js'),
]
workflows = [api('workflows/' + t[0]) for t in targets]
backup = ROOT / 'backups' / ('before-today-badges-' + datetime.datetime.now(datetime.timezone.utc).strftime('%Y%m%dT%H%M%SZ') + '.json')
backup.write_text(json.dumps(workflows), encoding='utf-8')
access = json.loads((ROOT / 'lead-finder/.lead-viewer-access.json').read_text())
auth = 'Basic ' + base64.b64encode((access['username'] + ':' + access['password']).encode()).decode()
for w, (_, read_name, render_name, page, source) in zip(workflows, targets):
    reader = next(n for n in w['nodes'] if n['name'] == read_name)
    renderer = next(n for n in w['nodes'] if n['name'] == render_name)
    query = reader['parameters']['query']
    personal = page == 'personal-lead-engine'
    condition = "(sent_at AT TIME ZONE 'Asia/Dhaka')::date=(now() AT TIME ZONE 'Asia/Dhaka')::date"
    count = ("SELECT count(*) FROM outreach_emails WHERE status='sent' AND " + condition) if personal else (
        "SELECT count(*) FROM whatsapp_outreach_logs WHERE business_id=1 AND status IN ('submitted','sent','delivered','read') AND " + condition)
    if 'today_sent' not in query:
        if personal:
            query = query.replace('jsonb_build_object(', "jsonb_build_object('today_sent',(" + count + '),', 1)
        else:
            assert query.startswith('SELECT ')
            query = 'SELECT (' + count + ') AS today_sent, ' + query[len('SELECT '):]
    reader['parameters']['query'] = query
    code = renderer['parameters']['jsCode']
    badge = ('<span class="today-sent-badge" title="Successful sends today, midnight to midnight in Bangladesh">'
             + ('Emails sent today' if personal else 'WhatsApp sent today')
             + ': <strong>${esc(' + ('s.today_sent' if personal else '$input.first().json.today_sent')
             + '??0)}</strong><span class="today-zone">Bangladesh time</span></span>')
    if 'today-sent-badge' not in code:
        anchor = '<h1>Personal Job Engine</h1>' if personal else '<h1>Your business leads</h1>'
        assert code.count(anchor) == 1
        code = code.replace(anchor, anchor + badge, 1)
        css = '.today-sent-badge{display:inline-flex;align-items:center;flex-wrap:wrap;gap:6px;padding:5px 10px;margin:4px 0 10px;border-radius:999px;background:#e8f7ee;color:#116856;font-size:12px;font-weight:500}.today-sent-badge strong{font-size:14px}.today-zone{font-size:10px;opacity:.75}'
        code = code.replace('</style>', css + '</style>', 1)
    renderer['parameters']['jsCode'] = code
    saved = api('workflows/' + w['id'], 'PUT', {k: w[k] for k in ['name', 'nodes', 'connections', 'settings']})
    if w['active']:
        api('workflows/' + w['id'] + '/activate', 'POST', {'versionId': saved['versionId']})
    check = api('workflows/' + w['id'])
    assert check['activeVersionId'] == check['versionId']
    (ROOT / source).write_text(code, encoding='utf-8')
    req = urllib.request.Request(base + '/webhook/' + page, headers={'Authorization': auth})
    with urllib.request.urlopen(req, timeout=45) as response:
        html = response.read().decode()
        assert response.status == 200 and 'class="today-sent-badge"' in html
        import re
        match = re.search(r'class="today-sent-badge"[^>]*>(.*?)</span></span>', html)
        assert match
        print(page + ': HTTP 200; ' + re.sub('<[^>]+>', ' ', match.group(1)))
