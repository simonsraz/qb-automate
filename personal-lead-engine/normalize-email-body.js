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
