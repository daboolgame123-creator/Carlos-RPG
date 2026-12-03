import test from 'node:test';
import assert from 'node:assert/strict';
import {visualPath,pathPosition,journeyPosition,visibleActors,daylight,clearSegment} from '../navigation.mjs';
import {canStand} from '../core.mjs';
const sites=[{id:'market',x:480,y:410},{id:'home',x:223,y:482},{id:'bakery',x:212,y:228},{id:'farm',x:700,y:546},{id:'well',x:480,y:350}];
test('all actual engine roads have collision-safe visual paths in both directions',()=>{
  for(const [a,b]of[['market','home'],['market','bakery'],['bakery','farm'],['farm','well']])for(const[from,to]of[[a,b],[b,a]]){
    const start=sites.find(s=>s.id===from),end=sites.find(s=>s.id===to),path=visualPath(start,end);
    assert.ok(path,`${from} to ${to}`);
    for(let i=0;i<=1000;i++){const p=pathPosition(path,i/1000);assert.ok(canStand(p.x,p.y),`${from} ${i}`);}
    assert.deepEqual({x:pathPosition(path,0).x,y:pathPosition(path,0).y},{x:start.x,y:start.y});
    assert.deepEqual({x:pathPosition(path,1).x,y:pathPosition(path,1).y},{x:end.x,y:end.y});
  }
});
test('impossible path never falls back to walking through a building',()=>{
  assert.equal(visualPath({x:180,y:150},sites[0]),null);
  assert.equal(clearSegment({x:140,y:160},{x:290,y:160}),false);
});
test('journey follows engine start/due and clamps to endpoints',()=>{
  const trip={origin:'market',destination:'bakery',start:100,due:140};
  const a=journeyPosition(trip,sites,0),b=journeyPosition(trip,sites,999),middle=journeyPosition(trip,sites,120);
  assert.equal(a.x,480);assert.equal(b.x,212);assert.ok(canStand(middle.x,middle.y));
  assert.equal(journeyPosition({...trip,due:100},sites,110),null);
});
test('rendered travellers require actual witnessed motion and disappear when it ends',()=>{
  const scene={sites,people:[],motions:[{id:'trip',actor_id:'adel',name:'عادل',origin:'market',destination:'bakery',start:100,due:140}]};
  assert.equal(visibleActors(scene,90).length,0);assert.equal(visibleActors(scene,120)[0].id,'adel');
  assert.equal(visibleActors(scene,140).length,0);assert.equal(visibleActors({...scene,motions:[]},120).length,0);
});
test('a witnessed old-site departure is hidden after the observer travels elsewhere',()=>{
  const scene={location_id:'bakery',sites,people:[],motions:[
    {id:'trip',actor_id:'adel',name:'عادل',origin:'market',destination:'home',start:100,due:190}]};
  assert.equal(visibleActors(scene,150).length,0);
  assert.equal(visibleActors({...scene,location_id:'market'},150).length,1);
});
test('the six-hour night repeats, with smooth dawn and dusk boundaries',()=>{
  const at=(hour,offset=0)=>daylight(hour*3600+offset);
  assert.equal(at(0).label,'ليل');
  assert.equal(at(4,-1).label,'ليل');
  assert.equal(at(4).label,'فجر');
  assert.equal(at(6).label,'نهار');
  assert.equal(at(20).label,'غروب');
  assert.equal(at(22,-1).label,'غروب');
  assert.equal(at(22).label,'ليل');
  assert.deepEqual(at(24),at(0));
  assert.equal(at(12).darkness,0);
  assert.ok(at(5).warmth>0 && at(21).warmth>0);
  assert.ok(at(4).darkness>at(5).darkness && at(5).darkness>at(6).darkness);
  assert.ok(at(20).darkness<at(21).darkness && at(21).darkness<at(22).darkness);
  for(const hour of [4,6,20,22]){
    assert.ok(Math.abs(at(hour,-1).darkness-at(hour).darkness)<.001);
    assert.ok(Math.abs(at(hour,-1).warmth-at(hour).warmth)<.001);
  }
});
