const b=$json.body||{};
const origin=$json.headers?.origin;
let error='';
// HTTP-auth/redirect navigation can send an opaque "null" Origin.
// The unpredictable, expiring, one-use review token still binds approval to
// the authenticated dashboard snapshot. Reject explicit foreign origins.
if(origin&&origin!=='null'&&origin!=='https://n8n.rezzentech.com')error='Invalid request origin';
if(!/^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i.test(String(b.token||''))||!/^\d{1,15}$/.test(String(b.email_id||'')))error='Refresh the dashboard before approving';
if(b.confirmed!=='yes')error='Confirm the application facts before approving';
if(typeof b.subject!=='string'||b.subject.length<1||b.subject.length>220||/[\r\n]/.test(b.subject)||typeof b.body!=='string'||b.body.trim().length<101||b.body.length>20000)error='Enter a valid subject and complete application text';
return [{json:{token:error?'00000000-0000-0000-0000-000000000000':b.token,email_id:error?'0':b.email_id,subject:error?'Invalid':b.subject,body:error?'Invalid':b.body,validation_error:error}}];
