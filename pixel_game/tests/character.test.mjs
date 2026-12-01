import test from 'node:test';
import assert from 'node:assert/strict';
import {AllocationQueue} from '../character.mjs';
const tick=()=>new Promise(resolve=>setImmediate(resolve));
function view(points=3,revision=1,allocated={}){
  return {revision,combat:{status:'village'},development:{points,attribute_cap:30,
    allocated:{strength:0,vitality:0,agility:0,intelligence:0,endurance:0,...allocated}}};
}
test('rapid clicks reserve the budget while only one command is in flight',async()=>{
  const sent=[],pending=[];let q;
  q=new AllocationQueue(payload=>{sent.push(payload);return new Promise(resolve=>pending.push(resolve));});
  q.consume(view());assert(q.enqueue('strength'));assert(q.enqueue('vitality'));assert(q.enqueue('endurance'));
  assert(!q.enqueue('strength'));assert.equal(sent.length,1);assert.equal(q.remaining,0);
  q.consume(view(2,2,{strength:1}));pending.shift()(true);await tick();
  assert.equal(sent.length,2);assert.equal(sent[1].expected_spent,1);
  q.consume(view(1,3,{strength:1,vitality:1}));pending.shift()(true);await tick();
  assert.equal(sent.length,3);assert.equal(sent[2].expected_spent,2);
  q.consume(view(0,4,{strength:1,vitality:1,endurance:1}));pending.shift()(true);await tick();
  assert.equal(q.items.length,0);assert.equal(q.state,'done');
  assert.equal(new Set(sent.map(p=>p.command_id)).size,3);
});
test('lost acknowledgement retries the same ID and allocation expectation',async()=>{
  let q;const sent=[];
  q=new AllocationQueue(async payload=>{
    sent.push(payload);
    if(sent.length===1)return false;
    q.consume(view(2,2,{strength:1}));return true;
  });
  q.consume(view());q.enqueue('strength');await tick();
  assert.equal(sent.length,2);assert.deepEqual(sent[0],sent[1]);
  assert.equal(q.view.development.points,2);assert.equal(q.items.length,0);
});
test('failed retries stop queued actions and reconcile the authoritative budget',async()=>{
  let q,calls=0,refreshes=0;
  q=new AllocationQueue(async()=>{calls++;return false;},()=>{},async()=>{refreshes++;q.consume(view(2,2,{strength:1}));});
  q.consume(view());q.enqueue('strength');q.enqueue('vitality');await tick();
  assert.equal(calls,2);assert.equal(refreshes,1);assert.equal(q.items.length,0);
  assert.equal(q.state,'failed');assert.equal(q.view.development.points,2);
});
test('older reads cannot roll back the allocation budget; caps and encounter rules hold',()=>{
  const q=new AllocationQueue(async()=>false);
  q.consume(view(2,3,{strength:30}));q.consume(view(3,2));
  assert.equal(q.view.revision,3);assert(!q.canAllocate('strength'));assert(!q.canAllocate('luck'));
  q.consume({...view(2,4),combat:{status:'active'}});assert(!q.canAllocate('vitality'));
});

test('uncertain budget stays locked until an authoritative read succeeds',async()=>{
  const q=new AllocationQueue(async()=>false);
  q.consume(view());q.enqueue('strength');await tick();
  assert(q.uncertain);assert(!q.canAllocate('strength'));
  q.consume(view(2,2,{strength:1}));assert(!q.uncertain);assert(q.canAllocate('vitality'));
});
