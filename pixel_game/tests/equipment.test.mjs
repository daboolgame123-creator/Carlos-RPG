import test from 'node:test';
import assert from 'node:assert/strict';
import {comparisonRows,sourceLabel} from '../equipment.mjs';

const current={damage:20,reach:58,interval:500,defense:2,speed:110,dodge_ms:0};
const selected={damage:17,reach:84,interval:780,defense:2,speed:110,dodge_ms:0};
const delta={damage:-3,reach:26,interval:280,defense:0,speed:0,dodge_ms:0};
test('comparison displays engine calculations and tradeoffs without rarity power rules',()=>{
  const item={rarity:'legendary',damage:999,equipped:false,effective:selected,delta};
  const rows=comparisonRows({effective:current},item);
  assert.equal(rows.find(r=>r.key==='damage').tone,'worse');
  assert.equal(rows.find(r=>r.key==='reach').tone,'better');
  assert.equal(rows.find(r=>r.key==='interval').tone,'worse');
  assert.equal(rows.length,5);
  assert.deepEqual(rows,comparisonRows({effective:current},{...item,rarity:'common'}));
});
test('removal uses the engine-projected empty-slot result, never deleting ownership',()=>{
  const gear={effective:current},item={equipped:true,effective:selected,delta,
    without:{...current,damage:8,reach:28,interval:600},remove_delta:{...delta,damage:-12,reach:-30,interval:100}};
  const before=JSON.stringify({gear,item});const rows=comparisonRows(gear,item);
  assert.equal(rows.find(r=>r.key==='damage').tone,'worse');
  assert.equal(rows.find(r=>r.key==='interval').tone,'worse');
  assert.equal(JSON.stringify({gear,item}),before);
});
test('dodge appears only when the class actually has a dodge duration',()=>{
  const rows=comparisonRows({effective:{...current,dodge_ms:340}},
    {effective:{...selected,dodge_ms:220},delta:{...delta,dodge_ms:-120}});
  assert.equal(rows.find(r=>r.key==='dodge_ms').tone,'worse');
  assert.deepEqual(comparisonRows(null,null),[]);
});
test('sources describe genuine beginning or known monster loot, never a fictional shop',()=>{
  assert.match(sourceLabel('beginning'),/البداية/);
  assert.match(sourceLabel('loot:warden'),/حارس الأطلال/);
  for(const source of ['smith','shop','loot:salma',null,'<script>'])assert.equal(sourceLabel(source),'مصدر غير مؤكد');
});
