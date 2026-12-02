import test from 'node:test';
import assert from 'node:assert/strict';
import {ClockControls} from '../clock.mjs';

function setup() {
  const sent=[],waiters=[],rendered=[];
  const clock=new ClockControls(payload=>{
    sent.push(payload);return new Promise(resolve=>waiters.push(resolve));
  },value=>rendered.push(value));
  clock.observe({paused:false,speed:60});
  return {clock,sent,waiters,rendered};
}

test('an old scene cannot replace the speed while its new command is pending',async()=>{
  const {clock,waiters,rendered}=setup();
  const change=clock.set(false,3600);
  clock.observe({paused:false,speed:60});
  assert.deepEqual(clock.value,{paused:false,speed:3600});
  assert.equal(rendered.at(-1).speed,3600);
  clock.observe({paused:false,speed:3600});waiters[0](true);await change;
  assert.equal(clock.value.speed,3600);
});

test('a player-only acknowledgement establishes speed without a full scene refresh',async()=>{
  const {clock,waiters}=setup();
  const change=clock.set(false,3600);
  waiters[0](true);await change;
  assert.deepEqual(clock.value,{paused:false,speed:3600});
  const pause=clock.set(true);waiters[1](true);await pause;
  const resume=clock.set(false);waiters[2](true);await resume;
  assert.deepEqual(clock.value,{paused:false,speed:3600});
});

test('queued pause and resume retain the latest selected speed before its acknowledgement',async()=>{
  const {clock,sent,waiters}=setup();
  const change=clock.set(false,3600),pause=clock.set(true),resume=clock.set(false);
  assert.deepEqual(sent,[{action:'time',paused:false,speed:3600},
    {action:'time',paused:true,speed:3600},{action:'time',paused:false,speed:3600}]);
  for(let i=0;i<waiters.length;i++) {
    clock.observe({paused:sent[i].paused,speed:sent[i].speed});waiters[i](true);
    await [change,pause,resume][i];
    assert.deepEqual(clock.value,{paused:false,speed:3600});
  }
});

test('a speed selection made during pending pause preserves that pause intent',async()=>{
  const {clock,sent,waiters}=setup();
  const pause=clock.set(true);
  clock.observe({paused:false,speed:60});
  const speed=clock.set(clock.value.paused,3600);
  assert.deepEqual(sent[1],{action:'time',paused:true,speed:3600});
  waiters[0](true);await pause;waiters[1](true);await speed;
  assert.deepEqual(clock.value,{paused:true,speed:3600});
});

test('rejected speed restores the last confirmed clock without spending a new command',async()=>{
  const {clock,sent,waiters}=setup();
  const change=clock.set(false,3600);
  clock.observe({paused:true,speed:60});waiters[0](false);
  assert.equal(await change,false);
  assert.deepEqual(clock.value,{paused:true,speed:60});assert.equal(sent.length,1);
});

test('an older completion cannot override a newer acknowledged intent',async()=>{
  const {clock,waiters}=setup();
  const first=clock.set(false,600),last=clock.set(false,3600);
  waiters[1](true);await last;assert.equal(clock.value.speed,3600);
  waiters[0](true);await first;assert.equal(clock.value.speed,3600);
});

test('latest accepted snapshots reconcile clock controls even when engine revision is unchanged',()=>{
  const {clock}=setup();
  clock.observe({paused:true,speed:600});assert.deepEqual(clock.value,{paused:true,speed:600});
  clock.observe({paused:false,speed:3600});assert.deepEqual(clock.value,{paused:false,speed:3600});
});

test('failed earlier intent cannot erase a later queued speed',async()=>{
  const {clock,waiters}=setup();
  const first=clock.set(false,600),last=clock.set(false,3600);
  waiters[0](false);await first;assert.equal(clock.value.speed,3600);
  waiters[1](true);await last;assert.equal(clock.value.speed,3600);
});
