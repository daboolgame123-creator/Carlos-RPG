import test from 'node:test';
import assert from 'node:assert/strict';
import {nearbyPerson,mappedSite,simulationTime,validateScene} from '../bridge.mjs';
import {canStand,createPlayer,movePlayer} from '../core.mjs';

test('interaction requires approach and chooses nearest local person',()=>{
  const people=[{id:'a',x:518,y:432},{id:'b',x:400,y:373}];
  const player=createPlayer('warrior');assert.equal(nearbyPerson(player,people),null);
  movePlayer(player,1,0,.05);movePlayer(player,1,0,.05);
  assert.equal(nearbyPerson(player,people).id,'a');
  assert.ok(canStand(player.x,player.y));
});
test('site lookup prefers the specific landmark, no engine mutation',()=>{
  const sites=[{id:'market',x:480,y:410,radius:145},{id:'well',x:480,y:350,radius:28}];
  assert.equal(mappedSite({x:480,y:350},sites).id,'well');
  assert.equal(mappedSite({x:700,y:300},sites),null);
});
test('clock displays engine seconds across minute and day boundaries',()=>{
  assert.equal(simulationTime(0),'اليوم 1 · 00:00:00');
  assert.equal(simulationTime(3661),'اليوم 1 · 01:01:01');
  assert.equal(simulationTime(86400),'اليوم 2 · 00:00:00');
  assert.equal(simulationTime(NaN),'غير متاح');
});
test('rejects incoherent local people and malformed scene',()=>{
  const good={format:'carlos-pixel-read-v1',read_only:true,time_seconds:0,location_id:'market',people:[],sites:[]};
  assert.equal(validateScene(good),good);
  assert.throws(()=>validateScene({...good,people:[{id:'remote',name:'x',profession:'x',activity:'x',location_id:'farm',x:1,y:2}]}));
  assert.throws(()=>validateScene({...good,time_seconds:-1}));
  assert.throws(()=>validateScene({...good,sites:[{id:'x',name:'x',x:1,y:2,radius:NaN}]}));
});
