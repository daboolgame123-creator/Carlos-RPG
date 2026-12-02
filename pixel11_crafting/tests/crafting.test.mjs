import test from 'node:test';
import assert from 'node:assert/strict';
import {readFile} from 'node:fs/promises';
import {dismantle, finishCraft, materials, maxMastery, newSample, practice, preview, recipes, salvageYield, startCraft} from '../crafting.mjs';

test('six recipes cover weapons, armor and tools with valid materials and pixel assets', async () => {
  assert.equal(recipes.length, 6);
  assert.equal(new Set(recipes.map(recipe => recipe.id)).size, 6);
  for (const group of ['سلاح','درع','أداة']) assert.equal(recipes.filter(recipe => recipe.group === group).length, 2);
  for (const recipe of recipes) {
    const [base,refined] = recipe.refined;
    assert.ok(recipe.ingredients[base] && materials[refined] && base !== refined);
    assert.ok(Object.entries(recipe.ingredients).every(([id, quantity]) => materials[id] && Number.isInteger(quantity) && quantity > 0));
  }
  const icons = new Set([...recipes.map(recipe => recipe.icon), ...Object.values(materials).map(material => material.icon), 'smith','anvil','tongs']);
  for (const icon of icons) {
    const png = await readFile(new URL('../assets/' + icon + '.png', import.meta.url));
    assert.equal(png.toString('ascii', 1, 4), 'PNG');
    assert.equal(png[25], 6);
  }
});

test('changing material quality and mastery each improves the preview', () => {
  const state = newSample();
  const basic = preview(state, 'sword', 'standard');
  const refined = preview(state, 'sword', 'refined');
  assert.deepEqual([basic.quality, refined.quality], [0,1]);
  assert.ok(refined.value > basic.value && refined.durability > basic.durability);
  assert.equal(refined.ingredients[0].material, 'refinedIron');
  practice(state);
  practice(state);
  const practiced = preview(state, 'sword', 'standard');
  const best = preview(state, 'sword', 'refined');
  assert.deepEqual([practiced.quality, best.quality], [1,2]);
  assert.ok(best.value > refined.value && best.durability > refined.durability);
  assert.equal(preview(state, 'mail', 'standard').quality, 0);
  practice(state);
  assert.equal(preview(state, 'mail', 'standard').quality, 1);
});

test('missing material, low mastery or invalid input rejects without consuming stock', () => {
  const state = newSample();
  const initial = structuredClone(state);
  assert.equal(preview(state, 'mail', 'standard').skillMet, false);
  assert.equal(preview(state, 'mail', 'standard').ingredients.find(item => item.material === 'kit').missing, 1);
  assert.equal(preview(state, 'vest', 'refined').ingredients[0].missing, 1);
  for (const [id,grade,time] of [
    ['mail','standard',0], ['vest','refined',0], ['unknown','standard',0],
    ['sword','invented',0], ['sword','standard',NaN], ['sword','standard',-1],
  ]) assert.equal(startCraft(state,id,grade,time), false);
  assert.deepEqual(state, initial);
});

test('one job spends chosen materials once and matches its preview exactly at completion', () => {
  const state = newSample();
  const forecast = preview(state, 'sword', 'refined');
  assert.ok(startCraft(state, 'sword', 'refined', 20));
  assert.deepEqual([state.stock.refinedIron, state.stock.iron, state.stock.wood], [0,6,4]);
  assert.equal(state.items.length, 1);
  assert.equal(startCraft(state, 'spear', 'standard', 21), false);
  assert.equal(dismantle(state, 1), null);
  assert.equal(practice(state), false);
  assert.equal(finishCraft(state, 3619.9), null);
  const item = finishCraft(state, 3620);
  assert.deepEqual([item.quality,item.value,item.durability], [forecast.quality,forecast.value,forecast.durability]);
  assert.deepEqual(item.used, {refinedIron:3,wood:1});
  assert.equal(finishCraft(state, 9999), null);
  assert.equal(state.items.length, 2);
});

test('salvage returns exact grades, rounded down, and cannot remove a piece twice', () => {
  const state = newSample();
  assert.deepEqual(salvageYield(state.items[0]), {wood:1,iron:1});
  assert.ok(startCraft(state, 'sword', 'refined', 0));
  const forged = finishCraft(state, 3600);
  assert.deepEqual(dismantle(state, forged.id), {refinedIron:1});
  assert.deepEqual([state.stock.refinedIron, state.stock.iron, state.stock.wood], [1,6,4]);
  assert.equal(dismantle(state, forged.id), null);
  assert.equal(state.stock.refinedIron, 1);
});

test('training has a cap and new samples restore all opening values', () => {
  const state = newSample();
  for (let i = 0; i < 9; i++) practice(state);
  assert.equal(state.mastery, maxMastery);
  assert.equal(practice(state), false);
  assert.ok(startCraft(state, 'axe', 'standard', 0));
  const reset = newSample();
  assert.equal(reset.mastery, 2);
  assert.equal(reset.stock.iron, 6);
  assert.equal(reset.job, null);
  assert.equal(reset.items.length, 1);
});
