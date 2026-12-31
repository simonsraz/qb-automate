const job=$('Claim Company Lookup').first().json;
const clean=v=>String(v||'').toLowerCase().replace(/[^a-z0-9]/g,'');
const blocked=/(^|\.)(linkedin\.com|facebook\.com|indeed\.com|glassdoor\.com|crunchbase\.com|zoominfo\.com|google\.com|weworkremotely\.com|remoteok\.com|himalayas\.app|theirstack\.com|lever\.co|greenhouse\.io|ashbyhq\.com|workable\.com|myworkdayjobs\.com|github\.com|upwork\.com|apollo\.io|rocketreach\.co)$/i;
const safe=h=>h.length<=253 && /^(?:[a-z0-9](?:[a-z0-9-]{0,61}[a-z0-9])?\.)+[a-z]{2,}$/.test(h) && !/(^|\.)(local|internal|test|invalid|localhost|onion|lan|home|arpa|corp)$/.test(h) && !blocked.test(h);
if(job.domain && safe(job.domain))return [{json:{...job,identity_status:'confirmed',source_url:job.source_url||'',evidence:{source:'cached_provider_domain'}}}];
if($json.error || !Array.isArray($json.organic))return [{json:{...job,domain:'',identity_status:'provider_error',source_url:'',evidence:{reason:'search_failed'}}}];
const found=new Map();
for(const r of $json.organic){
 const m=String(r.link||'').match(/^https?:\/\/([a-z0-9.-]+)(?:\/|$)/i);if(!m)continue;
 const host=m[1].toLowerCase().replace(/^www\./,'');if(!safe(host))continue;
 const parts=host.split('.');const compound=/\.(co\.uk|com\.au|co\.in|com\.bd|co\.nz|co\.za|com\.sg|com\.br|co\.jp)$/.test(host);const brand=parts[parts.length-(compound?3:2)];
 // Ambiguous/short brand names and non-exact domains stay for review.
 if(job.company_key.length<4 || clean(brand)!==job.company_key || !clean(r.title).includes(job.company_key))continue;
 found.set(host,{domain:host,source_url:r.link,evidence:{source:'google_index',title:String(r.title||'').slice(0,250),snippet:String(r.snippet||'').slice(0,500)}});
}
const best=found.size===1?[...found.values()][0]:null;
return [{json:{...job,domain:best?.domain||'',identity_status:best?'confirmed':found.size>1?'needs_review':'not_found',source_url:best?.source_url||'',evidence:best?.evidence||{candidate_count:found.size}}}];
