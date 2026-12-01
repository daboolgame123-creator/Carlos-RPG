import test from 'node:test';
import assert from 'node:assert/strict';
import {villageRegion,locallyPresent} from '../roaming.mjs';
import {createPlayer,movePlayer,canStand} from '../core.mjs';
const sites=[{id:'market',x:480,y:410,radius:145},{id:'bakery',x:212,y:228,radius:86},{id:'well',x:480,y:350,radius:76},{id:'farm',x:700,y:546,radius:100},{id:'home',x:223,y:482,radius:84}];
test('every walkable village point has a region, including beyond former radii',()=>{
  let outside=0;
  for(let y=40;y<620;y+=8)for(let x=24;x<940;x+=8)if(canStand(x,y)){
    const region=villageRegion({x,y},sites);assert.ok(region);
    if(Math.hypot(x-region.x,y-region.y)>region.radius)outside++;
  }
  assert.ok(outside>3000);
  for(const s of sites)assert.equal(villageRegion(s,sites).id,s.id);
});
test('region hysteresis prevents border chatter without impeding movement',()=>{
  assert.equal(villageRegion({x:480,y:379},sites,'market').id,'market');
  assert.equal(villageRegion({x:480,y:372},sites,'market').id,'well');
  const p=createPlayer('warrior');p.x=700;p.y=546;
  // West crosses the former radius before encountering the actual tree.
  for(let i=0;i<200;i++)movePlayer(p,-1,0,1/60);
  assert.ok(p.x<600,'free movement crosses the old farm radius');
  assert.ok(canStand(p.x,p.y));
});
test('local interactions require both physical region and confirmed engine arrival',()=>{
  const s={location_id:'market',player_travel:null,navigation:{pending:false}};
  assert.equal(locallyPresent(s,'market','manual'),true);
  assert.equal(locallyPresent(s,'well','manual'),false);
  assert.equal(locallyPresent({...s,navigation:{pending:true}},'market','manual'),false);
  assert.equal(locallyPresent({...s,navigation:{pending:true}},'market','auto'),false);
  assert.equal(locallyPresent({...s,player_travel:{due:40}},'market','auto'),false);
  assert.equal(locallyPresent(null,'market','manual'),false);
});
