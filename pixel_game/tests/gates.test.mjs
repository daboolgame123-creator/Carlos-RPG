import test from 'node:test';
import assert from 'node:assert/strict';
import {siteGates,visualPath,pathPosition} from '../navigation.mjs';
import {canStand} from '../core.mjs';
const sites=[{id:'market',x:480,y:410,radius:145},{id:'bakery',x:212,y:228,radius:86},{id:'farm',x:700,y:546,radius:100},{id:'well',x:480,y:350,radius:76},{id:'home',x:223,y:482,radius:84}];
const roads=[['market','bakery'],['market','home'],['bakery','farm'],['farm','well']];
test('all sites have distinct visible reachable exits, in both road directions',()=>{
  let tested=0;
  for(const site of sites){
    const exits=roads.filter(r=>r.includes(site.id)).map(([a,b])=>({route_id:[a,b].join('-'),destination:a===site.id?b:a}));
    const gates=siteGates(site,exits,sites);assert.equal(gates.length,exits.length,site.id);
    for(let i=0;i<gates.length;i++){
      const g=gates[i];assert.ok(canStand(g.x,g.y));
      assert.ok(gates.slice(i+1).every(b=>Math.hypot(g.x-b.x,g.y-b.y)>=35));
      const path=visualPath(site,g);assert.ok(path,site.id+' reachable gate');
      for(let k=0;k<=300;k++){const p=pathPosition(path,k/300);assert.ok(canStand(p.x,p.y));assert.ok(Math.hypot(p.x-site.x,p.y-site.y)<=site.radius,site.id+' exit inside visible boundary');}
      tested++;
    }
  }
  assert.equal(tested,8);
});
