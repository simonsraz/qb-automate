const job=$('Get Reviewed Contact').first().json;
const rules=job.application_instructions;
if(!rules||rules.status!=='ready'||!['email','company_contact'].includes(rules.route))throw new Error('Application instructions are incomplete');
const recipient=String(job.contact_email||'').trim().toLowerCase();
if(!/^[a-z0-9._%+-]+@[a-z0-9.-]+\.[a-z]{2,}$/.test(recipient))throw new Error('Invalid application recipient');
if(rules.email&&rules.email!==recipient)throw new Error('Advertised application recipient changed');
if(!rules.subject||!rules.email_body)throw new Error('Missing application content');
return {json:{job_id:job.id,recipient_email:recipient,subject:rules.subject,email_body:rules.email_body,ai_model:'verified-skill-template',personalization_source:'published_application_instructions',personalization_choice:(rules.required_fields||[]).join(', ')}};
