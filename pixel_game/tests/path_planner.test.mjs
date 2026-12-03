import test from 'node:test';
import assert from 'node:assert/strict';
import {PathPlanner} from '../path_planner.mjs';
import {visibleActors,clearSegment} from '../navigation.mjs';

const start={x:480,y:410},end={x:212,y:228};
function motionScene(){return {location_id:'market',people:[],sites:[],motions:[
  {actor_id:'adel',name:'عادل',origin:'market',destination:'bakery',
   from_x:start.x,from_y:start.y,to_x:end.x,to_y:end.y,start:0,due:40}]};}

test('worker failure resolves every pending route with collision-safe geometry and keeps a witnessed actor visible',async()=>{
  const original=globalThis.Worker;
  let instance;
  globalThis.Worker=class{constructor(){instance=this;}postMessage(){}terminate(){this.terminated=true;}};
  try{
    const planner=new PathPlanner(),one=planner.ensure(start,end),duplicate=planner.ensure(start,end);
    assert.equal(one,duplicate,'concurrent readers share one calculation');
    instance.onerror();
    const path=await one;
    assert.ok(instance.terminated);assert.ok(path);
    assert.ok(path.points.slice(1).every((point,i)=>clearSegment(path.points[i],point)));
    const actors=visibleActors(motionScene(),20,planner.peek);
    assert.equal(actors.length,1);assert.equal(actors[0].id,'adel');
    assert.equal(planner.pending.size,0);
    assert.equal(await planner.ensure(start,end),path,'fallback remains cached');
    assert.equal(visibleActors({...motionScene(),location_id:'bakery'},20,planner.peek).length,0,
      'changing observer site cannot reveal a previous departure');
    assert.equal(visibleActors(motionScene(),40,planner.peek).length,0,'arrival needs a fresh local snapshot');
  }finally{globalThis.Worker=original;}
});

test('a blocked worker constructor still draws valid routes, but never crosses an impossible building',async()=>{
  const original=globalThis.Worker;
  globalThis.Worker=class{constructor(){throw Error('worker unavailable');}};
  try{
    const planner=new PathPlanner();
    assert.ok(await planner.ensure(start,end));
    assert.equal(await planner.ensure({x:180,y:150},end),null);
    assert.equal(planner.peek({x:180,y:150},end),null);
    for(let i=0;i<80;i++)await planner.ensure({x:420+i,y:410},end);
    assert.ok(planner.cache.size<=64);
  }finally{globalThis.Worker=original;}
});

test('normal worker path stays asynchronous, shares its result and does not run fallback geometry',async()=>{
  const original=globalThis.Worker;
  let instance;
  globalThis.Worker=class{constructor(){instance=this;this.sent=[];}postMessage(data){this.sent.push(data);}terminate(){}};
  try{
    const planner=new PathPlanner(),one=planner.ensure(start,end),two=planner.ensure(start,end);
    assert.equal(instance.sent.length,1);assert.equal(planner.peek(start,end),null);
    const path={points:[start,end],lengths:[0,1],total:1};
    instance.onmessage({data:{key:planner.key(start,end),path}});
    assert.equal(await one,path);assert.equal(await two,path);assert.equal(planner.peek(start,end),path);
  }finally{globalThis.Worker=original;}
});
