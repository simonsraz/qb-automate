function parseApplication(job,profile){
 const raw=String(job.description||'');
 const text=raw.replace(/<script\b[^>]*>[\s\S]*?<\/script>/gi,' ').replace(/<style\b[^>]*>[\s\S]*?<\/style>/gi,' ').replace(/<\/(?:p|div|li|h[1-6])>|<br\s*\/?>/gi,'\n').replace(/<a\b[^>]*href\s*=\s*["']mailto:([^"'?]+)[^"']*["'][^>]*>/gi,' $1 ').replace(/<[^>]+>/g,' ').replace(/&#64;|&#x40;|&commat;/gi,'@').replace(/&nbsp;|&#160;/gi,' ').replace(/&amp;/gi,'&').replace(/&quot;|&#34;/gi,'"').replace(/&#39;|&apos;/gi,"'").replace(/\r/g,'');
 const applicationStart=text.search(/how\s+to\s+apply|application\s+(?:instructions|process)|to\s+apply\s*[:,]/i);
 const section=applicationStart>=0?text.slice(applicationStart):text;
 const blocked=/^(support|help|security|privacy|abuse|legal|billing|press|media|noreply|no-reply|sales|accessibility|accommodation)@/i;
 const candidates=[];
 for(const m of section.matchAll(/[a-z0-9._%+-]+@[a-z0-9.-]+\.[a-z]{2,}/gi)){
  const context=section.slice(Math.max(0,m.index-180),Math.min(section.length,m.index+m[0].length+180));
  if(blocked.test(m[0])||!/send\s+(?:an?\s+)?(?:email|your\s+(?:cv|resume|application))|apply\s+(?:by|via)\s+email|email\s+(?:your\s+)?(?:cv|resume|application)|submit\s+(?:your\s+)?(?:cv|resume|application)/i.test(context))continue;
  candidates.push({email:m[0].toLowerCase(),evidence:context.trim()});
 }
 const unique=[...new Map(candidates.map(x=>[x.email,x])).values()];
 const portal=/do not (?:send|email)|no unsolicited|only (?:apply|applications) (?:via|through)|applications? (?:must|should) be (?:submitted|made) (?:via|through)|upload (?:your )?(?:resume|cv)|complete (?:your |the )?ai interview|submit (?:the |your )?application (?:form|through|via)/i.test(section);
 const manualCommunity=/community\.n8n\.io/i.test(job.url||'');
 const route=portal?'portal':unique.length===1?'email':manualCommunity||unique.length>1?'needs_review':'company_contact';
 const subjectMatch=section.match(/(?:email\s+subject|subject\s+line|subject)\s*[:\-]\s*([^\n]+)/i)||section.match(/subject\s+(?:should|must)\s+be\s*[:\-]?\s*([^\n]+)/i);
 const clean=v=>String(v||'').replace(/[\r\n]+/g,' ').trim();
 let subject=subjectMatch?clean(subjectMatch[1]).replace(/^["“”']|["“”']$/g,''):'';
 subject=subject.replace(/\[(?:your\s+)?name\]/gi,profile.name).replace(/\[(?:job\s+)?(?:title|position|role)\]/gi,clean(job.title));
 const roleTitle=clean(job.title).replace(/\[HIRING\]\s*/gi,'').replace(/\s*\(Remote[^)]*\)\s*$/i,'').trim();
 const fields=[];const missing=[];const parts=[];
 const request=(key,pattern,value,required=true)=>{if(pattern.test(section)){fields.push(key);if(value){if(!parts.includes(value))parts.push(value);}else if(required)missing.push(key);}};
 const skillPatterns=[['Laravel',/\blaravel\b/i],['PHP',/\bphp\b/i],['WordPress',/wordpress|woocommerce/i],['Shopify',/shopify/i],['Vue.js',/\bvue\b/i],['React',/\breact\b/i],['Flutter',/flutter/i],['ERP development',/\berp\b/i],['API integration',/rest\s*api|api integration|webhooks/i],['AI integration',/openai|gemini|claude|ai integration|llm|ai.agent/i],['workflow automation',/n8n|workflow automation|automation/i]];
 const matched=skillPatterns.filter(([,r])=>r.test(job.title+' '+text)).map(([s])=>s).slice(0,5);
 const portfolio=profile.github?'GitHub: '+profile.github+(profile.whatsapp_url?'\nWhatsApp: '+profile.whatsapp_url:''):null;
 const intro="I'm "+profile.name+", a software developer. I'm applying for the "+roleTitle+" role at "+clean(job.company)+'.';
 parts.push(intro);
 parts.push(matched.length?'I work with '+matched.slice(0,3).join(', ')+'.':'I build software and connect apps.');
 request('introduction',/short introduction|introduce yourself/i,null,false);
 request('experience',/relevant experience|automation experience|your experience/i,null,false);
 request('tools',/tools and platforms|strongest platforms|platforms you (?:use|work with)/i,profile.tools?'Tools and platforms: '+profile.tools+'.':null);
 request('projects',/examples of (?:workflows|automation|projects)|projects you.{0,20}built|examples of previous work/i,profile.project_examples?'I have built '+profile.project_examples:null);
 request('portfolio',/portfolio|github|demonstration links|demo links/i,portfolio);
 request('country_timezone',/country and (?:time ?zone)|country.{0,20}time ?zone/i,profile.timezone?(profile.omit_country_in_email?'Time zone: '+profile.timezone+'.':'Country: '+profile.country+'. Time zone: '+profile.timezone+'.'):null);
 request('availability',/(?:weekly )?availability|hours per week|start date|earliest start/i,profile.availability?'Availability: '+profile.availability:null);
 request('motivation',/why you.{0,25}interested|why.{0,20}join/i,"I'm interested in "+clean(job.company)+" because I enjoy building useful tools and making work easier.");
 request('salary_or_rate',/expected salary|salary expectations|hourly rate|your rate/i,profile.salary_or_rate?'Expected rate: '+profile.salary_or_rate:null);
 request('years_experience',/(?:number of |how many )?years of (?:relevant )?experience/i,profile.years_experience?'Relevant experience: '+profile.years_experience:null);
 if(/answer (?:the )?(?:following|these) questions|include (?:the )?answers|cover (?:the )?following questions/i.test(section))missing.push('application_question_answers');
 if(/subject/i.test(section)&&!subjectMatch)missing.push('subject_instruction_needs_parsing');
 if(/[\[\]{}<>]/.test(subject))missing.push('subject_placeholder');
 if(subject.length>220)missing.push('subject_too_long');
 if(unique.length>1)missing.push('multiple_application_recipients');
 if(!subject)subject='Application: '+clean(job.title)+' - '+profile.name;
 if(route==='portal'||route==='needs_review')missing.push(route==='portal'?'employer_portal_required':'application_route_needs_review');
 const phrases=[];
 for(const match of section.matchAll(/(?:include|mention|write)\s+(?:the\s+)?(?:word|phrase|code|keyword)\s*[“"']([^”"'\n]{1,80})[”"']/gi))phrases.push(match[1]);
 if(phrases.length)parts.push(phrases.join('\n'));
 if(!fields.includes('country_timezone'))parts.push('I am seeking a remote role.');
 parts.push('My CV is attached.');
 parts.push('Thank you for your time.\n\nBest regards,\n'+profile.name+(fields.includes('portfolio')?'':'\n'+portfolio));
 return {version:'application-instructions-v1',profile_version:profile.version,description_hash:job.description_hash,
 route,status:missing.length?'needs_information':'ready',email:unique.length===1?unique[0].email:null,
 subject,email_body:normalizeEmailBody(profile.cover_letter_overrides?.[String(job.id)]?.description_hash===job.description_hash?profile.cover_letter_overrides[String(job.id)].body:'Hello Hiring Team,\n\n'+parts.join('\n\n'),profile),required_fields:fields,missing_fields:[...new Set(missing)],
 required_phrases:phrases,application_evidence:unique.length===1?unique[0].evidence:'',
 instruction_excerpt:section.slice(0,12000),subject_required:!!subjectMatch};
}
function normalizeEmailBody(body,profile){
 let text=String(body||'');
 text=text.replace(/(applying for (?:the )?)\[HIRING\]\s*/gi,'$1')
  .replace(/\s*\(Remote[^)\n]*\)(?= role at)/gi,'')
  .replace(/My experience includes /g,'I work with ')
  .replace(/Relevant project examples: /g,'I have built ')
  .replace(/I have attached my CV for your consideration\./g,'My CV is attached.')
  .replace(/an n8n job-discovery and Gmail application workflow with contact verification, duplicate checks and reply tracking; API and AI workflow integrations/g,'an n8n job search and email workflow with email checks, duplicate checks and reply tracking');
 const meeting=profile.availability;
 if(meeting&&/arrange a meeting/i.test(meeting)&&!/arrange a meeting/i.test(text)){
  text=text.replace(/(?:Availability: )?(?:Available now|From January 2, 2027)[^\n]*/gi,'');
  const marker=text.search(/My CV is attached\.|I've attached my CV\.|Thank you for your time\./);
  text=marker>=0?text.slice(0,marker)+meeting+'\n\n'+text.slice(marker):text+'\n\n'+meeting;
 }
 if(profile.github){
  const github='GitHub: '+profile.github;
  if(!text.includes(profile.github))text+='\n'+github;
  if(profile.whatsapp_url){
   text=text.replace(/^WhatsApp:\s*https:\/\/wa\.me\/\d+\s*$/gm,'');
   text=text.replace(github,github+'\nWhatsApp: '+profile.whatsapp_url);
  }
 }
 text=text.replace(/My CV is attached\.(?:\s*Thank you for your time\.)?/g,"I've attached my CV. Please take a look when you have time. Thank you for your consideration.")
  .replace(/(I work with [^\n]+\.)\n\nI am seeking a remote role\./g,'$1 I am looking for a remote role.');
 return text.replace(/\n{3,}/g,'\n\n').trim();
}

return $input.all().map(item=>({json:{id:item.json.id,description_hash:item.json.description_hash,instructions:parseApplication(item.json,item.json.applicant_profile||{})}}));
