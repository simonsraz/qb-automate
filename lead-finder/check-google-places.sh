#!/bin/sh
python3 /dev/fd/3 3<<'PY'
import json,sys,urllib.request,urllib.error
payload=json.load(sys.stdin)
request=urllib.request.Request('https://places.googleapis.com/v1/places:searchText',method='POST',data=json.dumps({'textQuery':'restaurants in Jashore Bangladesh','regionCode':'BD','languageCode':'en','pageSize':5}).encode(),headers={'Content-Type':'application/json','X-Goog-Api-Key':payload['google_key'],'X-Goog-FieldMask':'places.id,places.displayName,places.formattedAddress,places.internationalPhoneNumber,places.websiteUri,places.businessStatus,places.primaryType'})
try:
 with urllib.request.urlopen(request,timeout=30) as response:data=json.load(response)
 places=data.get('places',[])
 print(json.dumps({'status':200,'businesses_returned':len(places),'with_phone':sum(bool(p.get('internationalPhoneNumber')) for p in places),'with_website':sum(bool(p.get('websiteUri')) for p in places)}))
except urllib.error.HTTPError as error:
 data=json.load(error).get('error',{})
 reasons=[d.get('reason') for d in data.get('details',[]) if d.get('reason')]
 print(json.dumps({'http_status':error.code,'status':data.get('status'),'reasons':reasons,'message':str(data.get('message','')).replace(payload['google_key'],'[REDACTED]')}))
PY
