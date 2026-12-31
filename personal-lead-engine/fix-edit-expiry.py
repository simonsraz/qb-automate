import pathlib,json,urllib.request,base64,datetime
root=pathlib.Path(__file__).resolve().parent.parent
cfg={}
for line in (root/'lead-finder/.env').read_text().splitlines():
 if '=' in line and not line.startswith('#'):
  k,v=line.split('=',1);cfg[k.strip()]=v.strip().strip('"').strip("'")
base=cfg['N8N_BASE_URL'].rstrip('/')
def api(path,method='GET',body=None):
 req=urllib.request.Request(base+'/api/v1/'+path,method=method,data=json.dumps(body).encode() if body is not None else None,headers={'X-N8N-API-KEY':cfg['N8N_API_KEY'],'Content-Type':'application/json'})
 with urllib.request.urlopen(req,timeout=40) as r:return json.load(r)
def publish(w):
 saved=api('workflows/'+w['id'],'PUT',{k:w[k] for k in ['name','nodes','connections','settings']})
 api('workflows/'+w['id']+'/activate','POST',{'versionId':saved['versionId']})
viewer=api('workflows/BdQAHptMDjB3az4V');approval=api('workflows/VD7jHIuP2lwoMw5v')
# Keep workflow backups locally in the ignored private operational directory.
backup_dir=root/'backups';backup_dir.mkdir(exist_ok=True)
backup=backup_dir/('before-edit-expiry-'+datetime.datetime.now(datetime.timezone.utc).strftime('%Y%m%dT%H%M%SZ')+'.json')
backup.write_text(json.dumps([viewer,approval]),encoding='utf-8')
next(n for n in approval['nodes'] if n['name']=='Validate Draft Edit')['parameters']['jsCode']=(root/'personal-lead-engine/validate-draft-edit.js').read_text(encoding='utf-8')
n=next(n for n in approval['nodes'] if n['name']=='Edit And Approve Draft')
n['parameters']['query']="SELECT CASE WHEN nullif($5::text,'') IS NOT NULL THEN jsonb_build_object('approved',0,'message',$5::text) ELSE personal_edit_and_approve($1::uuid,$2::bigint,$3::text,$4::text) END AS result;"
n['parameters']['options']['queryReplacement']='={{ [$json.token,$json.email_id,$json.subject,$json.body,$json.validation_error] }}'
next(n for n in viewer['nodes'] if n['name']=='Render Job Progress')['parameters']['jsCode']=(root/'personal-lead-engine/render-progress.js').read_text(encoding='utf-8')
for w in [approval,viewer]:
 publish(w);check=api('workflows/'+w['id']);assert check['active'] and check['versionId']==check['activeVersionId']
access=json.loads((root/'lead-finder/.lead-viewer-access.json').read_text())
auth='Basic '+base64.b64encode((access['username']+':'+access['password']).encode()).decode()
headers={'Authorization':auth,'Content-Type':'application/x-www-form-urlencoded'}
with urllib.request.urlopen(urllib.request.Request(base+'/webhook/personal-lead-engine',headers=headers),timeout=40) as r:
 html=r.read().decode();assert 'data-review=' in html and 'refreshing your review' in html and 'sessionStorage' in html
with urllib.request.urlopen(urllib.request.Request(base+'/webhook/personal-lead-engine-approve',data=b'confirmed=no',headers=headers),timeout=40) as r:
 html=r.read().decode();assert 'Enter a valid subject and complete application text' in html and 'Review expired' not in html
print('Live editor200; invalid request shows real validation error; published versions verified; no approval or send')
