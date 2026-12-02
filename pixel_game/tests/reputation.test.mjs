import test from 'node:test';
import assert from 'node:assert/strict';
import {readFileSync} from 'node:fs';
import {canInteract,socialPayload,reactionLabel,historyText,SocialRequest} from '../reputation.mjs';
const view={can_interact:true,people:[{id:'adel',local:true},{id:'salma',local:false}]};
const context={connected:true,present:true,nearbyId:'adel'};
test('interaction needs confirmed local and pixel proximity, not a known portrait alone',()=>{
  assert.equal(canInteract(view,'adel',context),true);
  for(const c of [{...context,connected:false},{...context,present:false},{...context,nearbyId:'salma'},{}])assert.equal(canInteract(view,'adel',c),false);
  assert.equal(canInteract(view,'salma',{...context,nearbyId:'salma'}),false);
  assert.equal(canInteract({...view,can_interact:false},'adel',context),false);
  assert.equal(canInteract(null,'adel',context),false);
});
test('strict player intent contains no trust, resources or other actor capability',()=>{
  assert.deepEqual(socialPayload('social_gift',{recipient_id:'adel',resource:'food',quantity:1},'id'),{action:'social_gift',command_id:'id',recipient_id:'adel',resource:'food',quantity:1});
  for(const quantity of [0,-1,1001,true,1.5,'1'])assert.throws(()=>socialPayload('social_gift',{recipient_id:'adel',resource:'food',quantity},'id'));
  assert.throws(()=>socialPayload('social_observe',{player_id:'adel'},'id'));
  assert.throws(()=>socialPayload('reputation_set',{},'id'));
  for(const text of ['', '   ', 'x'.repeat(501)])assert.throws(()=>socialPayload('social_speak',{recipient_id:'adel',kind:'greeting',text},'id'));
});
test('reaction labels describe recorded conduct without inferring secret emotions',()=>{
  assert.equal(reactionLabel(null),'لا رد مسجل بعد');
  assert.notEqual(reactionLabel({reaction:'refused'}),reactionLabel({reaction:'welcomed'}));
  assert.match(reactionLabel({reaction:'distrusted'}),/تحفّظ/);
  assert.doesNotMatch(reactionLabel({reaction:'unknown'}),/صديق|عدو|ثقة/);
});
test('history distinguishes speech, material transfer, own sightings and unverified hearsay',()=>{
  assert.match(historyText({type:'speech',person_id:'adel',text:'Hello',reaction:'acknowledged'},{adel:'عادل'}),/قلت: Hello/);
  assert.match(historyText({type:'gift',person_id:'adel',resource:'food',quantity:1}),/لا يفترض امتنانًا/);
  const label=historyText({type:'hearsay',person_id:'adel',key:'food:market',claim:'food-state:present; observed_at=42'});
  assert.match(label,/ساحة السوق/);assert.match(label,/غير متحقق/);assert.doesNotMatch(label,/food-state/);
});
test('pending requests cannot issue a second gift; lost acknowledgement uses the exact identity',async()=>{
  let release;const calls=[];
  const r=new SocialRequest(p=>{calls.push(structuredClone(p));return new Promise(done=>release=done);},()=>{});
  const pending=r.run('social_gift',{recipient_id:'adel',resource:'coin_copper',quantity:1});
  assert.equal(await r.run('social_gift',{recipient_id:'adel',resource:'coin_copper',quantity:1}),false);
  release(false);await new Promise(setImmediate);assert.deepEqual(calls[0],calls[1]);
  release(true);assert.equal(await pending,true);assert.equal(r.busy,false);
});
test('rendering player words and claims uses text nodes, no HTML insertion or prototype state',()=>{
  const source=readFileSync(new URL('../reputation.mjs',import.meta.url),'utf8');
  assert.doesNotMatch(source,/innerHTML|insertAdjacentHTML|people\.mjs|trust_before|trust_after|localStorage/);
  assert.match(source,/li\.textContent/);
  assert.match(historyText({type:'speech',text:'<img onerror="evil()">',reaction:'acknowledged'}),/<img/);
});
