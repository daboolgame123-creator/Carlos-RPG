import test from 'node:test';
import assert from 'node:assert/strict';
import {readFile} from 'node:fs/promises';
import {catalog, classes, items, newSample, rarities, repair, repairQuote, statsFor, toggleEquip} from '../equipment.mjs';

test('catalog covers every family, rarity and armor weight with original 24×24 RGBA assets', async () => {
  assert.equal(items.length, Object.keys(catalog).length);
  assert.equal(new Set(items.map(item => item.rarity)).size, Object.keys(rarities).length);
  assert.equal(new Set(items.filter(item => item.slot === 'weapon').map(item => item.family)).size, 6);
  assert.equal(new Set(items.filter(item => item.slot === 'armor').map(item => item.type)).size, 3);
  for (const item of items) {
    const png = await readFile(new URL('../assets/' + item.sprite + '.png', import.meta.url));
    assert.equal(png.toString('ascii', 1, 4), 'PNG');
    assert.equal(png.readUInt32BE(16), 24);
    assert.equal(png.readUInt32BE(20), 24);
    assert.equal(png[25], 6);
  }
});

test('all classes can equip all functional weapons, replace a slot, and remove equipment', () => {
  for (const classId of Object.keys(classes)) {
    const state = newSample();
    state.classId = classId;
    for (const item of items.filter(item => item.slot === 'weapon' && item.durability > 0)) {
      assert.ok(toggleEquip(state, item.id));
      assert.equal(state.equipped.weapon, item.id);
      assert.ok(statsFor(state, item).damage > 0);
      assert.ok(toggleEquip(state, item.id));
      assert.equal(state.equipped.weapon, null);
      assert.equal(state.equipped.armor, 'scout-vest');
    }
  }
});

test('broken and unknown equipment cannot replace the equipped item', () => {
  const state = newSample();
  assert.equal(toggleEquip(state, 'amethyst-staff'), false);
  assert.equal(toggleEquip(state, 'toString'), false);
  assert.equal(state.equipped.weapon, 'trail-dagger');
  assert.equal(statsFor(state, catalog['amethyst-staff']).damage, 0);
  assert.equal(state.durability['amethyst-staff'], 0);
});

test('rarity, class mastery and armor weight are tangible comparisons', () => {
  const state = newSample();
  const guard = statsFor(state, catalog['iron-sword']);
  const dawn = statsFor(state, catalog['dawn-blade']);
  assert.ok(dawn.reach > guard.reach && dawn.damage < guard.damage && dawn.interval > guard.interval);
  const warriorBow = statsFor(state, catalog['ash-bow']);
  state.classId = 'ranger';
  assert.ok(statsFor(state, catalog['ash-bow']).damage > warriorBow.damage);
  const light = statsFor(state, catalog['scout-vest']);
  state.durability['gate-plate'] = 100;
  const heavy = statsFor(state, catalog['gate-plate']);
  assert.ok(heavy.defense > light.defense && heavy.movement < light.movement && heavy.evade < light.evade);
});

test('self repair charges materials on either outcome and exposes class chances', () => {
  const state = newSample();
  let id = 'watch-spear';
  assert.equal(repairQuote(state, id).chance, 75);
  assert.equal(repair(state, id, 'self', () => .75), 'failed');
  assert.equal(state.durability[id], 39);
  state.classId = 'goblin';
  assert.equal(repairQuote(state, id).chance, 85);
  assert.equal(repair(state, id, 'self', () => .75), 'restored');
  assert.equal(state.durability[id], 81);
  assert.equal(state.materials, 2);
  assert.equal(repair(state, id, 'self', () => 0), 'restored');
  assert.equal(state.durability[id], 100);
  id = 'iron-sword';
  assert.equal(repair(state, id, 'self'), 'unavailable');
  assert.equal(state.durability[id], 64);
  assert.equal(state.materials, 0);
});

test('the smith restores broken gear once, debits the quoted price, and rejects insufficient copper', () => {
  const state = newSample();
  const id = 'amethyst-staff';
  const quote = repairQuote(state, id);
  assert.equal(repair(state, id, 'smith'), 'restored');
  assert.equal(state.copper, 18 - quote.copper);
  assert.equal(state.durability[id], 100);
  assert.ok(toggleEquip(state, id));
  assert.equal(repair(state, id, 'smith'), 'unavailable');
  assert.equal(repair(state, 'gate-plate', 'smith'), 'unavailable');
  assert.equal(state.copper, 18 - quote.copper);
  assert.equal(state.durability['gate-plate'], 23);
});

test('reset recreates independent sample state', () => {
  const changed = newSample();
  repair(changed, 'amethyst-staff', 'smith');
  const reset = newSample();
  assert.equal(reset.durability['amethyst-staff'], 0);
  assert.equal(reset.copper, 18);
  assert.equal(reset.materials, 6);
});
