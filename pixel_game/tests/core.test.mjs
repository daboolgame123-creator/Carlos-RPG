import test from 'node:test';
import assert from 'node:assert/strict';
import {CLASSES,WORLD,BUILDINGS,OBSTACLES,createPlayer,canStand,movePlayer,cameraFor,movementAxes} from '../core.mjs';

test('all four classes spawn outside obstacles with distinct movement speeds',()=>{
  assert.equal(CLASSES.length,4);assert.equal(new Set(CLASSES.map(c=>c.speed)).size,4);
  for(const c of CLASSES){const p=createPlayer(c.id);assert.ok(canStand(p.x,p.y));assert.equal(p.characterClass,c);}
  assert.throws(()=>createPlayer('__proto__'),RangeError);
});
test('diagonal travel has the same length as axial travel',()=>{
  const a=createPlayer('warrior'),b=createPlayer('warrior');movePlayer(a,1,0,.05);movePlayer(b,1,1,.05);
  assert.ok(Math.abs(a.distance-b.distance)<1e-9);
});
test('distance follows elapsed time at 30 and 60 FPS',()=>{
  const a=createPlayer('ranger'),b=createPlayer('ranger');
  for(let i=0;i<30;i++)movePlayer(a,0,1,1/30);
  for(let i=0;i<60;i++)movePlayer(b,0,1,1/60);
  assert.ok(Math.abs(a.y-b.y)<1e-8);assert.ok(Math.abs(a.distance-105)<1e-8);
});
test('long frames are capped and never teleport through a thin obstacle',()=>{
  const p=createPlayer('goblin');const wall=[{x:487,y:400,w:1,h:60}];
  for(let i=0;i<100;i++)movePlayer(p,1,0,999,wall);
  assert.ok(p.x<=481);assert.ok(canStand(p.x,p.y,p.radius,wall));
});
test('well blocks walking north, allows leaving in another direction',()=>{
  const p=createPlayer('warrior');for(let i=0;i<300;i++)movePlayer(p,0,-1,1/60);
  assert.ok(p.y>=342 && p.y<344);const oldX=p.x;
  for(let i=0;i<60;i++)movePlayer(p,1,0,1/60);
  assert.ok(p.x>oldX+70);assert.ok(canStand(p.x,p.y));
});
test('every building wall blocks all four approaches',()=>{
  for(const b of BUILDINGS){
    const positions=[[b.x-6,b.y+b.h/2,1,0],[b.x+b.w+6,b.y+b.h/2,-1,0],[b.x+b.w/2,b.y-6,0,1],[b.x+b.w/2,b.y+b.h+6,0,-1]];
    for(const[x,y,dx,dy]of positions){const p={...createPlayer('goblin'),x,y};for(let i=0;i<20;i++)movePlayer(p,dx,dy,.05);assert.ok(canStand(p.x,p.y));assert.ok(Math.hypot(p.x-x,p.y-y)<.01);}
  }
});
test('water blocks entry and the bridge remains passable',()=>{
  assert.equal(canStand(900,150),false);assert.equal(canStand(900,320),true);
  const p={...createPlayer('goblin'),x:850,y:320};for(let i=0;i<60;i++)movePlayer(p,1,0,1/60);
  assert.ok(p.x>936);assert.ok(p.x<=WORLD.width-p.radius-16);
});
test('world edges retain player footprint',()=>{
  for(const[x,y]of[[0,300],[960,300],[400,0],[400,640]])assert.equal(canStand(x,y),false);
  const p={...createPlayer('goblin'),x:480,y:590};for(let i=0;i<120;i++)movePlayer(p,0,1,.05);
  assert.ok(p.y<=618);assert.ok(canStand(p.x,p.y));
});
test('invalid deltas and empty input do not corrupt player',()=>{
  const p=createPlayer('mage'),before={...p};
  for(const[x,y,t]of[[NaN,1,.01],[1,Infinity,.01],[1,0,-1],[1,0,NaN],[0,0,1]])assert.equal(movePlayer(p,x,y,t),false);
  assert.deepEqual(p,before);assert.equal(canStand(NaN,1),false);
});
test('camera stays inside world at each extreme',()=>{
  assert.deepEqual(cameraFor({x:0,y:0}),{x:0,y:0});assert.deepEqual(cameraFor({x:960,y:640}),{x:320,y:280});
});
test('physical keyboard codes support WASD, arrows and opposing keys',()=>{
  assert.deepEqual(movementAxes(new Set(['KeyW','ArrowRight'])),{x:1,y:-1});
  assert.deepEqual(movementAxes(new Set(['KeyW','KeyS','KeyA','KeyD'])),{x:0,y:0});
  assert.deepEqual(movementAxes(new Set()),{x:0,y:0});
});
test('cardinal exploration remains legal through thousands of frames for every class',()=>{
  for(const c of CLASSES){const p=createPlayer(c.id);let seed=17;
    for(let i=0;i<4000;i++){seed=(Math.imul(seed,1664525)+1013904223)>>>0;const d=[[1,0],[-1,0],[0,1],[0,-1]][seed%4];movePlayer(p,...d,1/30);assert.ok(canStand(p.x,p.y));}
  }
  assert.ok(OBSTACLES.some(o=>o.kind==='tree'));
});
