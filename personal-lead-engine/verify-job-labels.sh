#!/bin/sh
python3 - <<'PY'
import json,subprocess
c=json.loads(subprocess.check_output(['docker','inspect','n8n-postgres-1']))[0];e=dict(v.split('=',1) for v in c['Config']['Env'] if '=' in v)
def sql(q,db=None):return subprocess.check_output(['docker','exec','n8n-postgres-1','psql','-U',e.get('POSTGRES_USER','postgres'),'-d',db or e.get('POSTGRES_DB','n8n'),'-At','-c',q],text=True)
w=json.loads(sql("SELECT json_build_object('nodes',nodes,'active',active,'published',\"versionId\"=\"activeVersionId\") FROM workflow_entity WHERE id='LNC3c7HBXzyN8XLD'"))
source=next(n['parameters']['jsCode'] for n in w['nodes'] if n['name']=='Detect Employer Reply')
js=r'''const assert=require('assert');const fn=new Function('$json','$',SOURCE);const sent={id:'sent1',internalDate:'100',labelIds:['SENT'],payload:{headers:[{name:'From',value:'Me <me@example.test>'}]}};const make=(from,extra=[])=>({id:'reply1',internalDate:'200',labelIds:['INBOX'],payload:{headers:[{name:'From',value:from},...extra]}});const run=m=>fn({id:'thread1',messages:[sent,...m]},()=>({item:{json:{id:1,gmail_message_id:'sent1'}}})).json.has_reply;assert.equal(run([]),false);assert.equal(run([make('Employer <hr@example.test>')]),true);assert.equal(run([make('me@example.test')]),false);assert.equal(run([make('mailer-daemon@example.test')]),false);assert.equal(run([make('hr@example.test',[{name:'Auto-Submitted',value:'auto-replied'}])]),false);console.log('Reply detection fixtures passed');'''.replace('SOURCE',json.dumps(source))
print(subprocess.check_output(['docker','exec','n8n-n8n-1','node','-e',js],text=True))
print(sql("SELECT json_build_object('name',name,'active',active,'published',\"versionId\"=\"activeVersionId\") FROM workflow_entity WHERE id IN ('267tuU6TqoURYodO','DFwjA5pKyCvZxRSx','BxUyHc5ECTcopH5G','LNC3c7HBXzyN8XLD')"))
print(sql("SELECT json_build_object('last_monitor_status',status) FROM execution_entity WHERE \"workflowId\"='LNC3c7HBXzyN8XLD' ORDER BY id DESC LIMIT 1;"))
PY