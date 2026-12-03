import test from 'node:test';
import assert from 'node:assert/strict';
import {WalkingIntent} from '../roaming.mjs';
import {visibleActors} from '../navigation.mjs';
import {siteReady,SITE_SERVICES} from '../site_interaction.mjs';

test('rapid border changes coalesce without duplicate or stale acknowledgements',()=>{
  const intent=new WalkingIntent(220);
  intent.observe('well',0);intent.observe('market',90);intent.observe('well',170);
  assert.equal(intent.next(300),null);assert.equal(intent.next(390),'well');
  intent.begin('well');intent.observe('smithy',400);assert.equal(intent.next(1000),null);
  intent.finish('well',true,1100);assert.equal(intent.next(1100),'smithy');
  intent.begin('smithy');intent.finish('well',false,1200);assert.equal(intent.next(1500),null);
  intent.finish('smithy',true,1500);assert.equal(intent.next(3000),null);
});
test('failed intentions back off, then retry exactly the current destination',()=>{
  const intent=new WalkingIntent();intent.observe('iron_mine',0);intent.begin('iron_mine');
  intent.finish('iron_mine',false,300);assert.equal(intent.next(1499),null);
  assert.equal(intent.next(1500),'iron_mine');
});
test('visual people stay rendered when interaction-only arrays are empty',()=>{
  const actor={id:'adel',name:'Adel',x:518,y:432,motion:null};
  const scene={people:[],motions:[],sight:{actors:[actor]},location_id:'market'};
  assert.deepEqual(visibleActors(scene,100),[actor]);
});
test('every real village site has an explanation and transactions still require actual arrival and proximity',()=>{
  const expected=['market','bakery','home','farm','well','iron_mine','smithy','charcoal_kiln','lumberyard'];
  assert.deepEqual(Object.keys(SITE_SERVICES).sort(),expected.sort());
  for(const site of Object.values(SITE_SERVICES))assert.ok(site.role.length>15);
  const site={id:'smithy',x:690,y:238},point={x:690,y:250};
  const scene={location_id:'smithy',navigation:{pending:false}};
  assert.equal(siteReady(scene,site,point),true);
  assert.equal(siteReady({...scene,location_id:'market'},site,point),false);
  assert.equal(siteReady({...scene,player_travel:{due:120}},site,point),false);
  assert.equal(siteReady(scene,site,{x:0,y:0}),false);
});
