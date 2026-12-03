import test from 'node:test';
import assert from 'node:assert/strict';
import {TransitionState,PendingWork} from '../loading.mjs';
import {mergeCombatFrame,combatPoseChanged} from '../combat_frame.mjs';
import {CombatUI} from '../combat.mjs';

const trip={origin:'farm',destination:'glade',start:100,due:120};
const transit={revision:10,world_time:102,location_id:'farm',traveling:true,transition:trip,simulation:{paused:false}};
test('transition never predicts arrival or shows elapsed wall time as progress',()=>{
  const state=new TransitionState();state.request('glade');
  state.consume({revision:9,world_time:100,location_id:'farm',traveling:false});
  assert.equal(state.phase,'requesting');assert.equal(state.remaining,null);
  state.consume(transit);assert.equal(state.remaining,18);const text=state.text;
  assert.equal(state.text,text);assert.ok(!text.includes('%'));
  state.consume({...transit,revision:11,world_time:120});
  assert.equal(state.phase,'confirming');assert.ok(state.text.includes('تأكيد الوصول'));
  state.consume({revision:12,world_time:120,location_id:'glade',traveling:false,transition:null});
  assert.equal(state.phase,null);
});
test('pause and disconnect preserve the actual journey; stale replies cannot rewind it',()=>{
  const state=new TransitionState();state.consume(transit);
  state.consume({...transit,revision:11,world_time:105,simulation:{paused:true}});
  assert.equal(state.remaining,15);assert.ok(state.text.includes('متوقف'));
  state.consume(transit);assert.equal(state.remaining,15);
  state.connected=false;assert.ok(state.text.includes('الاتصال'));
  state.finish();assert.equal(state.phase,null);
});
test('automatic village travel and instant acknowledged ruins obey their own facts',()=>{
  const state=new TransitionState();state.request('bakery');
  state.consume({revision:7,time_seconds:6,player_travel:{destination:'bakery',start:0,due:40},simulation:{paused:false}});
  assert.equal(state.remaining,34);
  state.consume({revision:8,time_seconds:40,location_id:'market',player_travel:null});assert.ok(state.phase);
  state.consume({revision:9,time_seconds:40,location_id:'bakery',player_travel:null});assert.equal(state.phase,null);
  state.request('ruins');state.consume({revision:10,combat:{zone:'glade'}});assert.ok(state.phase);
  state.consume({revision:11,combat:{zone:'ruins'}});assert.equal(state.phase,null);
});
test('busy indicator delays fast operations and clears overlapping success/rejection/failure',()=>{
  const work=new PendingWork(250),a=work.begin('read',10),b=work.begin('command',20);
  assert.equal(work.label(259),'');assert.equal(work.label(260),'read');
  work.end(a);assert.equal(work.label(270),'command');work.end(b);assert.equal(work.label(1000),'');
  const c=work.begin('retry',1000);work.end(c);assert.equal(work.tasks.size,0);
});
test('compact combat frames retain confirmed definitions and replace live values',()=>{
  const old={revision:2,classes:{warrior:{}},layout:{obstacles:[]},items:{sword:{}},skills:{points:0},combat:{clock:0},gear:{condition:1000}};
  const frame={format:'carlos-combat-frame-v1',revision:3,combat:{clock:100},gear:{condition:998},progress:{level:2}};
  const merged=mergeCombatFrame(old,frame);assert.equal(merged.layout,old.layout);
  assert.equal(merged.gear.condition,998);assert.equal(merged.progress.level,2);
  assert.equal(mergeCombatFrame(merged,{...frame,revision:1}),merged);
  assert.throws(()=>mergeCombatFrame(null,frame));
  assert.equal(combatPoseChanged(merged,{...merged,revision:4}),false);
  assert.equal(combatPoseChanged(merged,{...merged,combat:{clock:200}}),true);
});
test('static terrain is reused across combat ticks and invalidated by zone or geometry',()=>{
  const previous=globalThis.document;let paints=0;
  globalThis.document={createElement:()=>({getContext:()=>({fillRect(){paints++},fillText(){}})})};
  try{
    const ui=Object.create(CombatUI.prototype),layout={obstacles:[]};
    const view={combat:{zone:'glade'},layout};
    const first=ui.terrainFor(view),count=paints;
    for(let i=0;i<40;i++)assert.equal(ui.terrainFor({...view,revision:i}),first);
    assert.equal(paints,count);
    assert.notEqual(ui.terrainFor({...view,combat:{zone:'ruins'}}),first);
    assert.notEqual(ui.terrainFor({...view,layout:{obstacles:[{x:1,y:2,w:3,h:4}]}}),first);
    assert.equal(ui.terrains.size,2);
  }finally{globalThis.document=previous;}
});
