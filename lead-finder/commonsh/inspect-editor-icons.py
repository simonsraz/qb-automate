import subprocess,json,urllib.request,re
c=json.loads(subprocess.check_output(['docker','inspect','n8n-n8n-1']))[0]
print(json.dumps({'image':c['Config']['Image'],'mounts':[{'source':m['Source'],'destination':m['Destination']} for m in c['Mounts']]}))
r=subprocess.run(['docker','exec','n8n-n8n-1','sh','-c','find /usr/local/lib/node_modules/n8n -name favicon.ico -o -name index.html -o -name favicon.svg'],capture_output=True,text=True)
print(r.stdout)
r=subprocess.run(['docker','exec','n8n-n8n-1','sh','-c','find /home/node /usr/local/lib/node_modules/n8n -name favicon.ico 2>/dev/null'],capture_output=True,text=True)
print(r.stdout)
with urllib.request.urlopen('https://n8n.rezzentech.com/workflow',timeout=30) as response:
 html=response.read().decode()
 print(json.dumps({'status':response.status,'icons':re.findall(r'<link[^>]*(?:icon)[^>]*>',html)}))
