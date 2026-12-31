const job=$('Prepare OpenAI Instructions').first().json;
const profile=job.applicant_profile;
const baseline=parseApplication(job,profile);
const response=$json.body||$json;
const fail=reason=>[{json:{id:job.id,description_hash:job.description_hash,instructions:{...baseline,status:'needs_information',missing_fields:[reason],openai_checked:false,openai_model:'gpt-6-luna'}}}];
if($json.error||response.status!=='completed')return fail('openai_request_failed_or_incomplete');
const content=(response.output||[]).filter(x=>x.type==='message').flatMap(x=>x.content||[]);
if(content.some(x=>x.type==='refusal'))return fail('openai_refused_extraction');
let result;
try{result=JSON.parse(content.filter(x=>x.type==='output_text').map(x=>x.text).join(''));}catch{return fail('openai_invalid_json');}
const normalize=v=>String(v||'').normalize('NFKC').replace(/\s+/g,' ').trim();
const htmlText=v=>String(v||'').replace(/<a\b[^>]*href\s*=\s*["']mailto:([^"'?]+)[^"']*["'][^>]*>/gi,' $1 ').replace(/<[^>]+>/g,' ').replace(/&amp;/gi,'&').replace(/&nbsp;/gi,' ');
const source=normalize(htmlText(job.description));
const grounded=v=>!!normalize(htmlText(v))&&source.includes(normalize(htmlText(v)));
const missing=[...(result.missing_information||[]),...baseline.missing_fields.filter(x=>!['application_route_needs_review','subject_instruction_needs_parsing'].includes(x))];
if(result.application_email){
 const email=String(result.application_email).toLowerCase().trim();
 if(!/^[a-z0-9._%+-]+@[a-z0-9.-]+\.[a-z]{2,}$/.test(email)||!source.toLowerCase().includes(email)||!grounded(result.email_evidence)||!String(result.email_evidence).toLowerCase().includes(email)||!/apply|send|email|application|resume|cv/i.test(result.email_evidence))missing.push('ungrounded_application_email');
 if(baseline.email&&baseline.email!==email)missing.push('conflicting_application_email');
 if(/^(support|help|security|privacy|abuse|legal|billing|press|media|noreply|no-reply|sales|accessibility|accommodation)@/i.test(email))missing.push('excluded_application_mailbox');
 baseline.email=email;baseline.application_evidence=result.email_evidence;
}
if(result.route==='email'&&!result.application_email)missing.push('email_route_missing_recipient');
if(baseline.route==='portal'||result.route==='portal'){baseline.route='portal';missing.push('employer_portal_required');}
else baseline.route=result.route==='unclear'?'needs_review':result.route;
if(baseline.route==='needs_review')missing.push('application_route_needs_review');
if(result.required_subject){
 if(!grounded(result.subject_evidence)||!normalize(result.subject_evidence).includes(normalize(result.required_subject)))missing.push('ungrounded_subject');
 else{baseline.subject=String(result.required_subject).trim().replace(/\[(?:your\s+)?name\]/gi,profile.name).replace(/\[(?:job\s+)?(?:title|position|role)\]/gi,job.title);baseline.subject_required=true;}
}
if(baseline.subject.length>220||/[\r\n]/.test(baseline.subject)||/[\[\]{}<>]/.test(baseline.subject))missing.push('invalid_or_unresolved_subject');
const fields=[...new Set([...(baseline.required_fields||[]),...(result.required_fields||[])])];
const extra=[];
const values={tools:profile.tools?'Tools and platforms: '+profile.tools+'.':null,projects:profile.project_examples?'I have built '+profile.project_examples:null,portfolio:profile.github?'GitHub: '+profile.github+(profile.whatsapp_url?'\nWhatsApp: '+profile.whatsapp_url:''):null,country_timezone:profile.timezone?(profile.omit_country_in_email?'Time zone: '+profile.timezone+'.':'Country: '+profile.country+'. Time zone: '+profile.timezone+'.'):null,availability:profile.availability?'Availability: '+profile.availability:null,motivation:"I'm interested in "+job.company+" because I enjoy building useful tools and making work easier.",salary_or_rate:profile.salary_or_rate?'Expected rate: '+profile.salary_or_rate:null,years_experience:profile.years_experience?'Relevant experience: '+profile.years_experience:null};
for(const key of fields){if(['introduction','experience','cv'].includes(key))continue;if(!values[key])missing.push('missing_'+key);else if(!baseline.required_fields.includes(key))extra.push(values[key]);}
const starts=[],ends=[];
for(const special of result.special_text||[]){
 if(!grounded(special.evidence)||!normalize(special.evidence).includes(normalize(special.text))){missing.push('ungrounded_special_text');continue;}
 if(special.text.length>300||/https?:\/\/|[a-z0-9._%+-]+@|(?:I have|I've|I am|my salary|years of experience)/i.test(special.text)){missing.push('special_text_needs_confirmation');continue;}
 if(special.placement==='subject'){
  if(!baseline.subject.includes(special.text)){if(baseline.subject_required)missing.push('required_subject_text_missing');else baseline.subject=special.text+' - '+baseline.subject;}
 }else if(!baseline.email_body.includes(special.text))(special.placement==='body_start'?starts:ends).push(special.text);
}
if((result.application_questions||[]).length)missing.push('application_question_answers');
const additions=[...extra,...ends];
if(additions.length)baseline.email_body=baseline.email_body.replace(/Thank you for your time\.|I've attached my CV\./,match=>additions.join('\n\n')+'\n\n'+match);
if(starts.length)baseline.email_body=starts.join('\n')+'\n\n'+baseline.email_body;
baseline.email_body=normalizeEmailBody(baseline.email_body,profile);
return [{json:{id:job.id,description_hash:job.description_hash,instructions:{...baseline,required_fields:fields,missing_fields:[...new Set(missing)],status:missing.length?'needs_information':'ready',openai_checked:true,openai_model:'gpt-6-luna',openai_usage:response.usage||{},extraction:result}}}];
