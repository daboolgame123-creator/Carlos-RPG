import test from 'node:test';
import assert from 'node:assert/strict';
import {execFileSync} from 'node:child_process';
import {fileURLToPath} from 'node:url';
import {CLASSES,OBSTACLES,canStand,createPlayer,movePlayer,SPRINT_MULTIPLIER} from '../core.mjs';

test('authoritative Python geometry and movement agree with the browser prediction for all classes',()=>{
  const script=`import sys,json
sys.path.insert(0,'simulation/src')
from carlos_sim.rpg_state import unknown_profile
from carlos_sim.pixel_combat import configure
from carlos_sim.pixel_locomotion import initialize,step,OBSTACLES,stand,GEOMETRY
cases=[]
for kind in GEOMETRY['class_speeds']:
 p=unknown_profile();configure(p,kind);initialize(p,'market')
 for i in range(10):step(p,100,{'mx':0,'my':1,'sprint':True})
 cases.append({'kind':kind,'pose':p['locomotion'],'st':p['vitals']['st']['current']})
points=[{'x':x,'y':y,'stands':stand(x,y)} for x in range(16,945,16) for y in range(32,625,16)]
print(json.dumps({'obstacles':OBSTACLES,'cases':cases,'points':points}))`;
  const actual=JSON.parse(execFileSync('python',['-c',script],{
    cwd:fileURLToPath(new URL('../..',import.meta.url)),encoding:'utf8'}));
  assert.deepEqual(actual.obstacles,OBSTACLES,'single JSON source must define the same physical walls');
  for(const point of actual.points)assert.equal(canStand(point.x,point.y),point.stands,`${point.x},${point.y}`);
  for(const row of actual.cases){
    const predicted={...createPlayer(row.kind),x:480,y:410};
    for(let i=0;i<60;i++)movePlayer(predicted,0,1,1/60,undefined,true);
    assert.ok(Math.abs(predicted.x-row.pose.x)<.02);
    assert.ok(Math.abs(predicted.y-row.pose.y)<.02,`${row.kind} predicts the authoritative distance`);
    assert.ok(row.st>0&&row.pose.sprinting);
  }
});

test('Shift prediction preserves class order, diagonal normalization, walls and frame debt bounds',()=>{
  const distances=[];
  for(const character of CLASSES){
    const p={...createPlayer(character.id),x:480,y:410},diagonal={...p};
    movePlayer(p,0,1,.05,undefined,true);
    movePlayer(diagonal,1,1,.05,undefined,true);
    assert.ok(Math.abs(p.distance-character.speed*.05*SPRINT_MULTIPLIER)<1e-8);
    assert.ok(Math.abs(p.distance-diagonal.distance)<1e-8);
    distances.push(p.distance);
    const wall={...createPlayer(character.id),x:480,y:342};
    for(let i=0;i<60;i++)movePlayer(wall,0,-1,999,undefined,true);
    assert.equal(wall.y,342);assert.equal(wall.distance,0);
  }
  assert.equal(new Set(distances).size,4);
  assert.ok(distances[0]<distances[2]&&distances[2]<distances[1]&&distances[1]<distances[3]);
});
