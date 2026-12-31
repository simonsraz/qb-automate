const job=$('Claim Email Verification').first().json;
const code=Number($json.statusCode||0),d=$json.body?.data||{};
let status='provider_error';
if(code===202)status=Number(job.poll_count)>=2?'unknown':'provider_pending';
else if(code===200 && String(d.email||'').toLowerCase()===job.email){
 if(d.status==='valid' && d.accept_all!==true && d.disposable!==true && d.webmail!==true && d.mx_records!==false && d.smtp_check!==false)status='valid';
 else if(d.status==='accept_all'||d.accept_all===true)status='catch_all';
 else if(['invalid','disposable','webmail'].includes(d.status))status='invalid';
 else status='unknown';
}
return [{json:{...job,status,provider:'hunter',provider_http_code:code}}];
