document.querySelectorAll('form[action="/webhook/personal-lead-engine"]').forEach(form=>{
 const id=form.elements.email_id.value;
 const key='personal-application-edit-'+id;
 const message=document.createElement('p');message.setAttribute('role','status');form.append(message);
 const stopRefresh=()=>document.querySelector('meta[http-equiv="refresh"]')?.remove();
 const save=()=>{try{sessionStorage.setItem(key,JSON.stringify({subject:form.elements.subject.value,body:form.elements.body.value}));}catch{}};
 try{
  const saved=JSON.parse(sessionStorage.getItem(key)||'null');
  if(saved){if(!form.elements.subject.readOnly)form.elements.subject.value=saved.subject;form.elements.body.value=saved.body;form.dataset.dirty='true';stopRefresh();message.textContent='Your unsent edits were restored. Review the current employer instructions and confirm again before approving.';}
 }catch{}
 form.addEventListener('input',save);
 form.addEventListener('submit',async event=>{
  event.preventDefault();form.dataset.dirty='true';save();stopRefresh();
  const button=form.querySelector('button[type=submit]');button.disabled=true;
  message.textContent='Checking the current draft and refreshing your review…';
  try{
   // A browser/proxy may reject the background GET even while the form's
   // original review remains valid. The approval function always rechecks
   // expiry, snapshot identity and eligibility, including this fallback.
   let page;
   try{page=await fetch('/webhook/personal-lead-engine',{cache:'no-store',credentials:'same-origin'});}catch{}
   if(page?.ok){
    const doc=new DOMParser().parseFromString(await page.text(),'text/html');
    const fresh=[...doc.querySelectorAll('form[action="/webhook/personal-lead-engine"]')].find(f=>f.elements.email_id.value===id);
    if(!fresh||fresh.dataset.review!==form.dataset.review)throw new Error('This draft or your profile changed. Reload the dashboard and review again. Your edits will be restored.');
    form.elements.token.value=fresh.elements.token.value;
   }
   const response=await fetch(form.action,{method:'POST',credentials:'same-origin',body:new URLSearchParams(new FormData(form))});
   if(response.status===401){
    // Native navigation can show the browser's HTTP login prompt; fetch cannot.
    message.textContent='Opening the secure approval page. Sign in if the browser asks. Your edits have been saved.';
    delete form.dataset.dirty;HTMLFormElement.prototype.submit.call(form);return;
   }
   if(!response.ok)throw new Error('Approval request failed (HTTP '+response.status+'). Your edits are still here. Reload the dashboard, sign in again if asked, and retry.');
   const result=new DOMParser().parseFromString(await response.text(),'text/html');
   const heading=result.querySelector('h1')?.textContent||'Application not queued';
   message.textContent=heading+'. '+(result.querySelector('p')?.textContent||'');
   if(heading==='Application queued'){
    delete form.dataset.dirty;try{sessionStorage.removeItem(key);}catch{}
    form.querySelectorAll('input,textarea,button').forEach(el=>el.disabled=true);
    return;
   }
  }catch(error){message.textContent=error.message;}
  button.disabled=false;
 });
});
