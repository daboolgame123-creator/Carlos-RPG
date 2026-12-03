import test from 'node:test';
import assert from 'node:assert/strict';
import {boundedPan,playerMapPoint,atlasAction,ATLAS_POINTS} from '../atlas_geometry.mjs';
import {nearbyStable,nearArenaGate,arenaGateAvailable} from '../interaction.mjs';
import {nearbyPerson} from '../bridge.mjs';
import {canReadBoard} from '../news.mjs';

test('camera clamps drag at both edges and centers an undersized atlas',()=>{
  assert.deepEqual(boundedPan(100,-1000,2,720,480),{x:0,y:-480});
  assert.deepEqual(boundedPan(-999,999,.5,720,480),{x:180,y:120});
});
test('player marker follows confirmed engine journey time, including pause and bounds',()=>{
  const view={journey:{origin:'market',destination:'bakery',start:10,due:50},time_seconds:30};
  assert.deepEqual(playerMapPoint(view),{x:(286+135)/2,y:(291+188)/2});
  assert.deepEqual(playerMapPoint({...view,time_seconds:100}),ATLAS_POINTS.bakery);
  assert.deepEqual(playerMapPoint({...view,time_seconds:0}),ATLAS_POINTS.market);
  assert.deepEqual(playerMapPoint({location_id:'well'}),ATLAS_POINTS.well);
  assert.equal(playerMapPoint(null),null);
});
const base={location_id:'market',quotes:[{destination:'bakery',entry:'road'},{destination:'glade',entry:'combat_gate'}]};
test('travel actions use a server quote, refuse unknown places and do not supply time',()=>{
  assert.equal(atlasAction(base,'well').disabled,true);
  assert.equal(atlasAction(null,'bakery').disabled,true);
  assert.deepEqual(atlasAction(base,'bakery'),{kind:'road',site_id:'bakery',label:'ابدأ التنقل عبر طرق المحرك'});
  assert.equal(atlasAction({...base,activity:'working'},'bakery').disabled,true);
  assert.equal(atlasAction({...base,combat:true},'bakery').disabled,true);
});
test('exploration keeps the actual farm gate and never invents a glade teleport',()=>{
  assert.equal(atlasAction(base,'glade').site_id,'farm');
  assert.equal(atlasAction({...base,location_id:'farm'},'glade').disabled,true);
  assert.equal(atlasAction({...base,location_id:'farm'},'glade',true).kind,'gate');
  assert.equal(atlasAction({...base,location_id:'farm',journey:{}},'glade',true).kind,'road');
});
test('in-flight destination changes remain queued and current locations are disabled',()=>{
  assert.match(atlasAction({...base,journey:{}},'bakery').label,/بعد الوصول/);
  assert.equal(atlasAction({...base,location_id:'bakery'},'bakery').disabled,true);
});
test('information stays focused across enter boundary and revokes on leaving or lost presence',()=>{
  const people=[{id:'salma',x:0,y:0},{id:'adel',x:60,y:0}];
  assert.equal(nearbyPerson({x:33,y:0},people).id,'adel');
  assert.equal(nearbyPerson({x:35,y:0},people,'salma').id,'salma');
  assert.equal(nearbyPerson({x:46,y:0},[people[0]],'salma').id,'salma');
  assert.equal(nearbyPerson({x:47,y:0},[people[0]],'salma'),null);
  assert.equal(nearbyPerson({x:35,y:0},[],'salma'),null);
});
test('route and exploration prompts retain separate leave boundaries',()=>{
  const gates=[{id:'road',x:0,y:0}];
  assert.equal(nearbyStable({x:35,y:0},gates,null,30,42),null);
  assert.equal(nearbyStable({x:35,y:0},gates,'road',30,42).id,'road');
  assert.equal(nearbyStable({x:43,y:0},gates,'road',30,42),null);
  assert.equal(nearArenaGate({x:906,y:288}),false);
  assert.equal(nearArenaGate({x:906,y:288},true),true);
  assert.equal(nearArenaGate({x:899,y:288},true),false);
});
test('wilderness gate follows its physical point while engine presence stays authoritative',()=>{
  const scene={location_id:'farm',navigation:{mode:'manual',pending:false}};
  const point={x:930,y:320}; // Closest display region is not the farm anchor.
  assert.equal(arenaGateAvailable({connected:true,scene,point}),true);
  assert.equal(arenaGateAvailable({connected:false,scene,point}),false);
  assert.equal(arenaGateAvailable({connected:true,pendingTravel:true,scene,point}),false);
  assert.equal(arenaGateAvailable({connected:true,scene:{...scene,player_travel:{}},point}),false);
  assert.equal(arenaGateAvailable({connected:true,scene:{...scene,navigation:{pending:true}},point}),false);
  assert.equal(arenaGateAvailable({connected:true,scene:{...scene,location_id:'market'},point}),false);
  assert.equal(arenaGateAvailable({connected:true,scene,point:{x:899,y:320}}),false);
});
test('board boundary retention requires currently authorized rows',()=>{
  const board={x:0,y:0};
  assert.equal(canReadBoard({x:40,y:0},board,[{}]),false);
  assert.equal(canReadBoard({x:40,y:0},board,[{}],true),true);
  assert.equal(canReadBoard({x:40,y:0},board,[],true),true);
  assert.equal(canReadBoard({x:40,y:0},board,null,true),false);
});

