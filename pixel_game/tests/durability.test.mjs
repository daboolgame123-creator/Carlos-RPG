import test from 'node:test';
import assert from 'node:assert/strict';
import {conditionLabel,repairPayload,repairLabel} from '../equipment.mjs';

test('condition and broken status display engine values without changing them',()=>{
  const item={condition:0,effectiveness:0};
  assert.match(conditionLabel(item),/مكسورة/);assert.deepEqual(item,{condition:0,effectiveness:0});
  assert.match(conditionLabel({}),/لا تخضع/);
  assert.match(conditionLabel({condition:752,effectiveness:814}),/٧٥٫٢/);
});
test('repair command carries authoritative stale guards and no client chance or balance',()=>{
  const quote={item:'practice-bow',method:'self',service_id:null,expected_nonce:4,expected_condition:225,chance:82,fee:99};
  assert.deepEqual(repairPayload(quote),{action:'equipment_repair',item:'practice-bow',method:'self',service_id:null,expected_nonce:4,expected_condition:225});
  assert.equal(quote.fee,99);
});
test('finite costs and probability come from the engine quote',()=>{
  const q={method:'self',material:'wood',material_cost:1,chance:55,restore:250,fee:0};
  assert.match(repairLabel(q),/خشب/);assert.match(repairLabel(q),/٥٥/);
  assert.match(repairLabel({...q,method:'smith',chance:100,fee:3}),/مخزون الحداد/);
});
