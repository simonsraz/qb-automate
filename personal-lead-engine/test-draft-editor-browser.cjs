const assert=require('assert'),fs=require('fs');
const code=fs.readFileSync(__dirname+'/draft-editor-browser.js','utf8');
const render=new Function('$json',fs.readFileSync(__dirname+'/render-progress.js','utf8'));
const html=render({summary:{},edit_batch:{token:'test',drafts:[{email_id:1,company:'<script>bad</script>',subject:'Subject',email_body:'</textarea><script>bad</script>',fingerprint:'fp',profile_version:'v',description_hash:'hash',application_instructions:{route:'email',openai_checked:true}}]}})[0].json.body;
assert(!html.includes('<script>bad</script>'));assert(html.includes('data-review="fp|v|hash"'));
for(const m of html.matchAll(/<script>([\s\S]*?)<[/]script>/g))new Function(m[1]);
async function test(mode){
 const listeners={},storage=new Map(),button={disabled:false},message={};let posts=0,postedToken,nativeSubmissions=0;
 const form={elements:{email_id:{value:'9'},subject:{value:'Subject'},body:{value:'User edited body'},token:{value:'expired'}},dataset:{review:'snapshot'},action:'/approve',append(){},querySelector:()=>button,querySelectorAll:()=>[],addEventListener:(name,fn)=>listeners[name]=fn};
 const fresh={elements:{email_id:{value:'9'},token:{value:'fresh'}},dataset:{review:mode==='changed'?'changed':'snapshot'}};
 const doc={querySelectorAll:()=>[form],createElement:()=>Object.assign(message,{setAttribute(){}}),querySelector:()=>null};
 const parser=class{parseFromString(text){return text==='page'?{querySelectorAll:()=>[fresh]}:{querySelector:s=>({textContent:s==='h1'?'Application queued':'Queued with existing pacing.'})}}};
 const fetch=async(url,options)=>{
  if(mode==='network')throw new Error('Network error');
  if(options.method==='POST'){posts++;postedToken=options.body.get('token');return {ok:mode!=='auth_required',status:mode==='auth_required'?401:200,text:async()=> 'result'};}
  if(mode==='refresh_unavailable')return {ok:false,status:401};
  return {ok:true,text:async()=> 'page'};
 };
 const sessionStorage={setItem:(k,v)=>storage.set(k,v),getItem:k=>storage.get(k),removeItem:k=>storage.delete(k)};
 new Function('document','fetch','sessionStorage','DOMParser','FormData','HTMLFormElement',code)(doc,fetch,sessionStorage,parser,class{constructor(f){return Object.entries(f.elements).map(([k,v])=>[k,v.value])}},{prototype:{submit(){nativeSubmissions++;}}});
 await listeners.submit({preventDefault(){}});
 if(['success','refresh_unavailable'].includes(mode)){assert.equal(posts,1);assert.equal(postedToken,mode==='success'?'fresh':'expired');assert.equal(storage.size,0);assert(!form.dataset.dirty);}
 else if(mode==='auth_required'){assert.equal(posts,1);assert.equal(nativeSubmissions,1);assert.equal(storage.size,1);assert.equal(form.elements.body.value,'User edited body');}
 else{assert.equal(posts,0);assert.equal(storage.size,1);assert.equal(form.elements.body.value,'User edited body');assert.equal(button.disabled,false);assert.equal(form.dataset.dirty,'true');}
}
(async()=>{for(const mode of ['success','refresh_unavailable','auth_required','changed','network'])await test(mode);console.log('Fresh-token, GET fallback, native auth fallback, changed-draft blocking, and edit preservation passed');})();
