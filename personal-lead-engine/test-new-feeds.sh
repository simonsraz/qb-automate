#!/bin/sh
python3 - <<'PY'
import json,subprocess,urllib.request,xml.etree.ElementTree as ET
urls=['https://remotive.com/api/remote-jobs?limit=200','https://weworkremotely.com/categories/all-other-remote-jobs.rss','https://weworkremotely.com/categories/remote-sales-and-marketing-jobs.rss']
for url in urls:
 try:
  with urllib.request.urlopen(urllib.request.Request(url,headers={'User-Agent':'PersonalJobEngine/1.0'}),timeout=25) as r:raw=r.read()
  if 'remotive.com' in url: d=json.loads(raw); count=len(d.get('jobs',[]))
  else:count=len(ET.fromstring(raw).findall('.//item'))
  print(json.dumps({'url':url,'items':count,'ok':True}))
 except Exception as ex:print(json.dumps({'url':url,'ok':False,'error':type(ex).__name__}))
PY