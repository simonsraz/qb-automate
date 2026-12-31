importScripts('config.js');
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
