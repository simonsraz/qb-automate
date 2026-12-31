import subprocess
r=subprocess.run(['docker','exec','n8n-n8n-1','sh','-c',"find /usr/local/lib/node_modules/n8n -path '*/dist/*' -type f \\( -name '*chat*' -o -name '*Chat*' -o -name '*logo*' -o -name '*Logo*' \\) | head -70"],capture_output=True,text=True)
script="""const fs=require('fs'),p=require('path');const root=fs.realpathSync('/usr/local/lib/node_modules/n8n/node_modules/n8n-editor-ui')+'/dist/assets';for(const f of fs.readdirSync(root)){if(/logo|chat.*sidebar/i.test(f))console.log(f);if(f.endsWith('.js')){const s=fs.readFileSync(p.join(root,f),'utf8');for(const term of ['n8n-logo','n8nLogo','N8nLogo']){const i=s.indexOf(term);if(i>=0)console.log(f, s.slice(Math.max(0,i-180),i+250));}}}"""
r=subprocess.run(['docker','exec','n8n-n8n-1','node','-e',script],capture_output=True,text=True)
print(r.stdout,r.stderr)
script="""const fs=require('fs');const root=fs.realpathSync('/usr/local/lib/node_modules/n8n/node_modules/n8n-editor-ui')+'/dist/assets';const f=fs.readdirSync(root).find(f=>/^app-.*\\.js$/.test(f));const s=fs.readFileSync(root+'/'+f,'utf8');const i=s.indexOf('"data-test-id":`n8n-logo`');console.log(s.slice(i-1600,i+1100));"""
r=subprocess.run(['docker','exec','n8n-n8n-1','node','-e',script],capture_output=True,text=True)
print(r.stdout,r.stderr)
