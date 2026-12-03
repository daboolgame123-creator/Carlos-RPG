import test from 'node:test';
import assert from 'node:assert/strict';
import {vitalSummary,progressSummary,shortcutButton} from '../hud.mjs';

test('village shows health and reveals stamina only after actual expenditure',()=>{
  let values=vitalSummary({hp:{current:80,max:100},st:{current:60,max:60},mp:{current:0,max:0}});
  assert.equal(values.hp.needed,true);assert.equal(values.hp.ratio,.8);
  assert.equal(values.st.needed,false);assert.equal(values.mp,null);
  values=vitalSummary({st:{current:59.5,max:60}});
  assert.equal(values.st.current,59.5);assert.equal(values.st.needed,true);
});
test('combat exposes real stamina and available mana even when full',()=>{
  const values=vitalSummary({st:{current:60,max:60},mp:{current:35,max:35}},true);
  assert.equal(values.st.needed,true);assert.equal(values.mp.needed,true);
  assert.equal(values.mp.ratio,1);
});
test('unknown, malformed and impossible vitals never create a visible resource',()=>{
  for(const value of [undefined,{current:0,max:0},{current:-1,max:10},
    {current:11,max:10},{current:NaN,max:10},{current:1,max:Infinity},{current:'1',max:10}]){
    assert.equal(vitalSummary({hp:value}).hp,null);
  }
});
test('experience fill uses only the accepted within-level counters',()=>{
  assert.deepEqual(progressSummary({xp_current:20,xp_goal:60}),{current:20,max:60});
  assert.deepEqual(progressSummary({xp_current:0,xp_goal:60}),{current:0,max:60});
  for(const value of [null,{}, {xp_current:-1,xp_goal:60},{xp_current:61,xp_goal:60},
    {xp_current:60,xp_goal:0},{xp_current:'20',xp_goal:60}])assert.equal(progressSummary(value),null);
});
test('all established panel shortcuts retain their targets',()=>{
  const keys={KeyB:'open-economy',KeyI:'open-equipment',KeyC:'open-character',
    KeyK:'open-skills',KeyM:'open-atlas',KeyR:'open-reputation'};
  for(const [key,button]of Object.entries(keys))assert.equal(shortcutButton(key),button);
  assert.equal(shortcutButton('KeyE'),null);assert.equal(shortcutButton('Escape'),null);
});
test('typing in a speech, quantity or selection field never switches a panel',()=>{
  for(const key of ['KeyB','KeyI','KeyC','KeyK','KeyM','KeyR'])assert.equal(shortcutButton(key,true),null);
});
