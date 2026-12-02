import test from 'node:test';
import assert from 'node:assert/strict';
import {workProgress,workshopMarkup} from '../workshop.mjs';

test('workshop renders real terms, stock shortage and actual results',()=>{
  const contract={recipe_id:'bake',role:'baker',duration_seconds:90,wage_coin:2,
    inputs:[{resource:'grain',required:1,available:0,missing:1}],
    tool:{resource:'oven',available:2,reserved:1},
    output:{resource:'food',quantity:1,in_stock:3},blockers:['inputs']};
  const scene={location_name:'المخبز',time_seconds:100,economy:{contracts:[contract],jobs:[
    {status:'completed',start:0,due:90,wage_paid:2,result:{resource:'food',quantity:1}},
  ]}};
  const html=workshopMarkup(scene,'',false);
  for(const text of ['ناقص 1','في الورشة 0','محجوز 1','المخزون الحالي 3','أُضيف إلى الورشة 1 خبز','أجر مدفوع فعليًا: 2']){
    assert.ok(html.includes(text));
  }
  assert.match(html,/data-recipe="bake" disabled/);
  assert.ok(!workshopMarkup({...scene,economy:{contracts:[],jobs:[]}},'',false).includes('data-recipe'));
});

test('work progress is bounded to the engine start and due time',()=>{
  assert.deepEqual(workProgress(10,100,10),{remaining:90,elapsed:0});
  assert.deepEqual(workProgress(10,100,40),{remaining:60,elapsed:30});
  assert.deepEqual(workProgress(10,100,105),{remaining:0,elapsed:90});
});
