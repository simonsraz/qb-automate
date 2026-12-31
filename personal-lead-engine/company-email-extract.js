const job=$('Save Company Identity').first().json;
const candidates=new Map();
const blocked=/^(support|help|privacy|security|abuse|legal|sales|billing|noreply|no-reply|press|media|accessibility|accommodation)@/i;
const add=(email,source,evidence)=>{
 email=email.toLowerCase();if(!/^[a-z0-9._%+-]+@[a-z0-9.-]+\.[a-z]{2,}$/.test(email)||email.length>254||email.split('@')[1]!==job.domain||blocked.test(email))return;
 const application=/send.{0,50}(cv|resume|application)|apply.{0,30}(email|@)|recruitment|careers|hiring/i.test(evidence);
 candidates.set(email,{domain:job.domain,email,origin:'published',source_url:source,evidence:evidence.slice(0,600),application_evidence:application,priority:/^(careers?|jobs?|hr|talent|hiring)@/i.test(email)?1:/^(info|contact)@/i.test(email)?10:20});
};
for(const r of $json.organic||[]){
 const m=String(r.link||'').match(/^https?:\/\/([a-z0-9.-]+)(?:\/|$)/i);if(!m)continue;
 const host=m[1].toLowerCase().replace(/^www\./,'');if(host!==job.domain&&!host.endsWith('.'+job.domain))continue;
 const text=(String(r.title||'')+' '+String(r.snippet||'')).replace(/\s*\[at\]\s*/gi,'@').replace(/\s*\[dot\]\s*/gi,'.').replace(/&#64;|&#x40;/gi,'@');
 for(const e of text.matchAll(/[a-z0-9._%+-]+@[a-z0-9.-]+\.[a-z]{2,}/gi))add(e[0],r.link,text);
}
// Provider failures are not evidence that no published address exists.
const failed=!!$json.error||!Array.isArray($json.organic);
if(!failed&&!candidates.size){
 for(const [i,prefix] of ['careers','jobs','hr','info','contact'].entries()){
  const email=prefix+'@'+job.domain;
  candidates.set(email,{domain:job.domain,email,origin:'generated',source_url:null,evidence:'Generated role-address candidate; mailbox existence and application suitability are unconfirmed.',application_evidence:false,priority:30+i});
 }
}
return [{json:{company_key:job.company_key,lookup_token:job.lookup_token,search_failed:failed,candidates:[...candidates.values()].sort((a,b)=>a.priority-b.priority).slice(0,10)}}];
