import test from 'node:test';
import assert from 'node:assert/strict';
import {SkillRequest,skillPayload,requirementLabel,segments} from '../skills.mjs';

const view=(revision=1)=>({revision,skills:{points:2,spent:0,items:[{id:'arms',status:'available'},{id:'forge',status:'locked'}]}});
test('request contains server spending guard and no prototype points, mastery or costs',()=>{
  assert.deepEqual(skillPayload(view(),'arms','id'),{action:'skill_acquire',skill_id:'arms',command_id:'id',expected_spent:0});
});
test('missing, locked and loading skills cannot send acquisitions',async()=>{
  let sent=0;const r=new SkillRequest(async()=>{sent++;return true;});
  assert.equal(await r.acquire('arms'),false);r.consume(view());
  for(const id of ['forge','new-mastery',undefined])assert.equal(await r.acquire(id),false);
  assert.equal(sent,0);
});
test('a pending acquisition reserves the action without deducting client points',async()=>{
  let release;const calls=[];const r=new SkillRequest(p=>{calls.push(p);return new Promise(done=>release=done);});r.consume(view());
  const pending=r.acquire('arms');assert.equal(r.can('arms'),false);assert.equal(await r.acquire('arms'),false);
  assert.equal(r.view.skills.points,2);release(true);assert.equal(await pending,true);assert.equal(calls.length,1);
});
test('lost acknowledgement retries exactly the same payload and command ID',async()=>{
  const calls=[];const r=new SkillRequest(async p=>{calls.push(structuredClone(p));return calls.length===2;});r.consume(view());
  assert.equal(await r.acquire('arms'),true);assert.deepEqual(calls[0],calls[1]);
});
test('unconfirmed failure requires a fresh engine view',async()=>{
  let reads=0;const r=new SkillRequest(async()=>false,()=>{},async()=>{reads++;});r.consume(view());
  assert.equal(await r.acquire('arms'),false);assert.equal(reads,1);assert.equal(r.can('arms'),false);
  r.consume(view(2));assert.equal(r.can('arms'),true);
});
test('outdated reads cannot restore a consumed budget or learned button',()=>{
  const r=new SkillRequest(async()=>true);r.consume({revision:2,skills:{points:1,spent:1,items:[{id:'arms',status:'acquired'}]}});
  r.consume(view());assert.equal(r.view.revision,2);assert.equal(r.can('arms'),false);
});
test('prerequisites display engine mastery and point values and keep Arabic reasons',()=>{
  assert.match(requirementLabel({label:'الإتقان الفعلي',current:2,required:3}),/٢ \/ ٣/);
  assert.equal(requirementLabel({label:'الصيد غير منفذ'}),'الصيد غير منفذ');
});
test('pixel link geometry connects the actual centers after resizing and across skipped rows',()=>{
  assert.deepEqual(segments({center:40,bottom:100},{center:120,top:300}),[[40,100,2,100],[40,200,82,2],[120,200,2,100]]);
  assert.deepEqual(segments({center:100,bottom:80},{center:40,top:120}),[[100,80,2,20],[40,100,62,2],[40,100,2,20]]);
  const jump=segments({center:100,bottom:80},{center:40,top:300},-5);
  assert.equal(jump.length,5);assert.deepEqual(jump[2],[-5,92,2,196]);
});
