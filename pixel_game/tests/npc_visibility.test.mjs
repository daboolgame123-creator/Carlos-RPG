import test from 'node:test';
import assert from 'node:assert/strict';
import {execFileSync} from 'node:child_process';
import {fileURLToPath} from 'node:url';
import {canStand} from '../core.mjs';
import {visualPath,journeyPosition} from '../navigation.mjs';

test('every real resident has a unique collision-safe anchor and visible path on every authored village road',()=>{
  const script=`import sys,json
sys.path.insert(0,'pixel_game')
from engine_bridge import EngineReadSession,ACTOR_ORDER,SITES,display_position,WORLD
s=EngineReadSession(economic_play=True,world_content=True)
try:
 state=s.store.load(WORLD)
 print(json.dumps({'sites':list(SITES),'routes':[dict(r) for r in state.routes.values() if 'glade' not in (r['a'],r['b'])],
 'actors':ACTOR_ORDER,'anchors':[{'actor':a,'site':p['id'],'x':display_position(a,p['id'])[0],'y':display_position(a,p['id'])[1]} for a in ACTOR_ORDER for p in SITES]}))
finally:s.close()`;
  const data=JSON.parse(execFileSync('python',['-c',script],{
    cwd:fileURLToPath(new URL('../..',import.meta.url)),encoding:'utf8'}));
  assert.equal(data.actors.length,12);
  for(const site of data.sites){
    const points=data.anchors.filter(point=>point.site===site.id);
    assert.equal(new Set(points.map(point=>`${point.x},${point.y}`)).size,12,`${site.id}: NPCs must not hide behind each other`);
    for(const point of points)assert.ok(canStand(point.x,point.y),`${point.actor} at ${site.id}`);
  }
  for(const actor of data.actors)for(const route of data.routes)for(const [a,b] of [[route.a,route.b],[route.b,route.a]]){
    const start=data.anchors.find(p=>p.actor===actor&&p.site===a),end=data.anchors.find(p=>p.actor===actor&&p.site===b);
    const path=visualPath(start,end);
    assert.ok(path,`${actor}: ${a} -> ${b}`);
    const trip={origin:a,destination:b,start:100,due:100+route.seconds,from_x:start.x,from_y:start.y,to_x:end.x,to_y:end.y};
    for(const progress of [0,.25,.5,.75,1]){
      const point=journeyPosition(trip,data.sites,100+route.seconds*progress);
      assert.ok(point&&canStand(point.x,point.y),`${actor}: visible during ${a} -> ${b}`);
    }
  }
  // Coordinates used by the existing seven-resident performance baseline stay
  // identical even when new professions are available in the same process.
  assert.deepEqual(data.anchors.find(p=>p.actor==='salma'&&p.site==='market'),
    {actor:'salma',site:'market',x:376,y:420});
  assert.deepEqual(data.anchors.find(p=>p.actor==='huda'&&p.site==='well'),
    {actor:'huda',site:'well',x:502,y:362});
});
