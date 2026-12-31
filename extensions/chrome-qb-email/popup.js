const button=document.getElementById('refresh');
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
