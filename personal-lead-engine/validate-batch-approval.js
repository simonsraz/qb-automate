const b=$json.body||{};
if(!/^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i.test(String(b.token||'')))throw new Error('Refresh the progress page before approving');
const origin=$json.headers?.origin;
if(origin && origin!=='https://n8n.rezzentech.com')throw new Error('Invalid request origin');
const ids=Array.isArray(b.ids)?b.ids:(b.ids?[b.ids]:[]);
if(ids.length<1||ids.length>20||ids.some(v=>!/^\d{1,15}$/.test(String(v)))||new Set(ids.map(String)).size!==ids.length)throw new Error('Select between 1 and 20 different applications');
return [{json:{token:b.token,ids:ids.map(String)}}];
