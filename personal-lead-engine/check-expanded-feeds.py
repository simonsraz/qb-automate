import urllib.request,json
for name,url in [('Himalayas','https://himalayas.app/jobs/api/search?country=BD&sort=recent&q=WordPress'),('Jobicy','https://jobicy.com/api/v2/remote-jobs?count=100')]:
 try:
  with urllib.request.urlopen(urllib.request.Request(url,headers={'User-Agent':'PersonalLeadEngine/1.0'}),timeout=35) as r:d=json.load(r)
  rows=d.get('jobs',d.get('data',[]));print(json.dumps({'source':name,'rows':len(rows),'fields':list(rows[0]) if rows else [],'root_fields':list(d)}))
 except Exception as ex:print(json.dumps({'source':name,'error_type':type(ex).__name__}))
