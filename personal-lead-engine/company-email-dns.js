const job=$('Claim Email Verification').first().json;
const validSyntax=/^[a-z0-9._%+-]+@[a-z0-9.-]+\.[a-z]{2,}$/.test(job.email)&&job.email.length<=254&&job.email.split('@')[1]===job.domain;
const mx=Array.isArray($json.Answer)?$json.Answer.filter(r=>r.type===15):[];
const nullMx=mx.some(r=>/^0\s+\.$/.test(String(r.data||'').trim()));
const goodMx=Number($json.Status)===0&&mx.some(r=>!/^0\s+\.$/.test(String(r.data||'').trim()));
return [{json:{...job,dns_ok:validSyntax&&goodMx&&!nullMx,local_status:!validSyntax||nullMx||Number($json.Status)===3?'invalid':'dns_unknown',local_provider:'local_syntax_dns'}}];
