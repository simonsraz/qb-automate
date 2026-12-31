"""Build two unpacked Chrome extensions with counts drawn inside toolbar icons."""
import json,pathlib,struct,zlib
root=pathlib.Path(__file__).resolve().parent.parent
background=r'''importScripts('config.js');
const dayKey=()=>new Intl.DateTimeFormat('en-CA',{timeZone:'Asia/Dhaka',year:'numeric',month:'2-digit',day:'2-digit'}).format(new Date());
let pending;
function parseCount(html){
 const meta=html.match(/<meta name="qb-today-sent" content="(\d+)">/);
 if(meta){const n=Number(meta[1]);if(Number.isSafeInteger(n))return n;}
 const m=html.match(/<title>\((\d+)\) (Emails|WhatsApp) today\s*\|/i);
 if(!m||m[2].toLowerCase()!==CONFIG.channel)throw new Error('Unexpected dashboard response.');
 const n=Number(m[1]);if(!Number.isSafeInteger(n))throw new Error('Invalid count.');return n;
}
async function drawIcon(text,ok){
 const images={};
 for(const size of [16,32]){
  const canvas=new OffscreenCanvas(size,size),ctx=canvas.getContext('2d');
  ctx.fillStyle=ok?CONFIG.color:'#64748b';ctx.beginPath();ctx.roundRect(0,0,size,size,size*.2);ctx.fill();
  ctx.fillStyle='white';ctx.textAlign='center';ctx.textBaseline='middle';
  const ratio=text.length<=2?.78:text.length===3?.57:.45;
  ctx.font=`700 ${size*ratio}px Arial,sans-serif`;
  ctx.fillText(text,size/2,size*.53,size*.94);
  images[size]=ctx.getImageData(0,0,size,size);
 }
 await chrome.action.setIcon({imageData:images});
 await chrome.action.setBadgeText({text:''});
}
async function refresh(){
 if(pending)return pending;
 pending=(async()=>{
  const state={day:dayKey(),checkedAt:Date.now()};
  try{
   const r=await fetch(CONFIG.url,{credentials:'include',cache:'no-store',signal:AbortSignal.timeout(20000)});
   if(r.status===401||r.status===403)throw new Error('Open the dashboard, sign in, then refresh.');
   if(!r.ok)throw new Error('Dashboard unavailable (HTTP '+r.status+').');
   state.count=parseCount(await r.text());
   if(state.day!==dayKey())throw new Error('Day changed. Refresh for today’s count.');
  }catch(e){delete state.count;state.error=e.message||'Connection failed.';}
  await chrome.storage.local.set({state});
  await drawIcon(state.error?'!':state.count>999?'999+':String(state.count),!state.error);
  await chrome.action.setTitle({title:state.error?CONFIG.name+': '+state.error:CONFIG.name+': '+state.count+' sent today (Bangladesh time)'});
  return state;
 })().finally(()=>{pending=null});return pending;
}
async function start(){await chrome.alarms.create('refresh',{periodInMinutes:2});await refresh();}
chrome.runtime.onInstalled.addListener(()=>{void start()});
chrome.runtime.onStartup.addListener(()=>{void start()});
chrome.alarms.onAlarm.addListener(a=>{if(a.name==='refresh')void refresh()});
chrome.runtime.onMessage.addListener((m,s,respond)=>{
 if(s.id!==chrome.runtime.id||m?.type!=='refresh')return;
 refresh().then(respond,()=>respond({error:'Could not refresh.'}));return true;
});
'''
popup=r'''const button=document.getElementById('refresh');
document.getElementById('name').textContent=CONFIG.name;
document.getElementById('dashboard').href=CONFIG.url;
document.documentElement.style.setProperty('--accent',CONFIG.color);
function draw(s){
 const current=s?.day===new Intl.DateTimeFormat('en-CA',{timeZone:'Asia/Dhaka',year:'numeric',month:'2-digit',day:'2-digit'}).format(new Date());
 document.getElementById('count').textContent=current&&Number.isInteger(s.count)?s.count:'—';
 document.getElementById('status').textContent=s?.error||(current?'Updated '+new Date(s.checkedAt).toLocaleTimeString([], {hour:'2-digit',minute:'2-digit'}):'Checking…');
}
async function refresh(){button.disabled=true;try{draw(await chrome.runtime.sendMessage({type:'refresh'}));}catch{draw({error:'Could not refresh.'});}finally{button.disabled=false;}}
button.addEventListener('click',refresh);
chrome.storage.local.get('state').then(({state})=>{draw(state);return refresh()});
'''
html='''<!doctype html><html lang="en"><head><meta charset="utf-8"><title>QB Count</title><link rel="stylesheet" href="popup.css"></head><body><strong id="name"></strong><div id="count">—</div><p>Sent today · Bangladesh time</p><p id="status" role="status">Checking…</p><button id="refresh">Refresh count</button><a id="dashboard" target="_blank" rel="noopener">Open dashboard / sign in</a><small>Updates every 2 minutes while Chrome is awake.</small><script src="config.js"></script><script src="popup.js"></script></body></html>'''
css='''body{width:250px;margin:0;padding:20px;font:14px system-ui;background:#f8fafc;color:#183047;text-align:center}strong{color:var(--accent)}#count{font-weight:750;font-size:60px;color:var(--accent);margin:10px}p,small{color:#64748b;font-size:12px;line-height:1.5}button{width:100%;padding:10px;border:0;border-radius:8px;background:var(--accent);color:white;cursor:pointer}button:disabled{opacity:.6}a{display:block;margin:14px 0;color:var(--accent)}'''
for slug,name,channel,path,color in [
 ('email','QB Email Count','emails','personal-lead-engine','#2563eb'),
 ('whatsapp','QB WhatsApp Count','whatsapp','quick-business-leads','#16a34a')]:
 folder=root/('chrome-qb-'+slug);folder.mkdir(exist_ok=True)
 config={'name':name,'channel':channel,'url':'https://n8n.rezzentech.com/webhook/'+path,'color':color}
 (folder/'config.js').write_text('const CONFIG='+json.dumps(config)+';\n',encoding='utf-8')
 for filename,data in [('background.js',background),('popup.js',popup),('popup.html',html),('popup.css',css)]:
  (folder/filename).write_text(data,encoding='utf-8')
 rgb=tuple(bytes.fromhex(color[1:]))
 def chunk(kind,data):return struct.pack('>I',len(data))+kind+data+struct.pack('>I',zlib.crc32(kind+data)&0xffffffff)
 for size in [16,32,48,128]:
  raw=bytearray()
  for y in range(size):
   raw.append(0)
   for x in range(size):
    dash=size*.25<x<size*.75 and size*.45<y<size*.56
    raw.extend((255,255,255,255) if dash else (*rgb,255))
  png=b'\x89PNG\r\n\x1a\n'+chunk(b'IHDR',struct.pack('>IIBBBBB',size,size,8,6,0,0,0))+chunk(b'IDAT',zlib.compress(bytes(raw)))+chunk(b'IEND',b'')
  (folder/f'icon{size}.png').write_bytes(png)
 manifest={'manifest_version':3,'name':name,'version':'1.0.0','description':name+' inside the toolbar icon, updated every two minutes.','permissions':['alarms','storage'],'host_permissions':['https://n8n.rezzentech.com/*'],'background':{'service_worker':'background.js'},'action':{'default_title':name,'default_popup':'popup.html','default_icon':{str(n):f'icon{n}.png' for n in [16,32]}},'icons':{str(n):f'icon{n}.png' for n in [16,32,48,128]}}
 (folder/'manifest.json').write_text(json.dumps(manifest,indent=2)+'\n')
 (folder/'README.md').write_text(f'''# {name}

Open chrome://extensions, enable Developer mode, choose Load unpacked and select this folder. Pin {name} in Chrome's Extensions menu. Install the sibling extension too for two independent toolbar icons. Disable/unpin the old combined QB Today Counts extension if installed; unrelated L/N extensions are not changed.

The count is drawn inside the icon ({color}); hover or click for its meaning. A dash means not loaded; ! means the count is unavailable. Sign in using Open dashboard, then Refresh. Passwords are not stored; Chrome may not reuse Basic authentication across extension/browser contexts or after restart. Counts use Bangladesh time and refresh every two minutes while Chrome is running and awake. Only this dashboard's count is fetched; no messages are sent. No browser installation has been performed automatically.
''',encoding='utf-8')
 print('Built '+str(folder))
