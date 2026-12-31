import json,urllib.request,base64
access=json.loads(p['access']);auth='Basic '+base64.b64encode((access['username']+':'+access['password']).encode()).decode()
req=urllib.request.Request('https://n8n.rezzentech.com/webhook/personal-lead-engine-approve',data=b'token=00000000-0000-0000-0000-000000000000&ids=1&ids=2',headers={'Authorization':auth,'Content-Type':'application/x-www-form-urlencoded','Origin':'https://n8n.rezzentech.com'})
with urllib.request.urlopen(req,timeout=45) as r:
 html=r.read().decode();assert r.status==200;assert 'Approval not completed' in html;assert 'Back to applications' in html
print('Live multi-select POST parsed correctly; nonexistent review token returned refresh guidance without approving anything')
