import test from 'node:test';
import assert from 'node:assert/strict';
import {readFile} from 'node:fs/promises';
import {acquire, domains, maxMastery, newSample, practice, requirementsFor, skillById, skills, skillStatus} from '../skills.mjs';

const status = (state, id) => skillStatus(state, skillById.get(id));

test('fifteen nodes have distinct icons and valid descending prerequisite paths', async () => {
  assert.equal(skills.length, 15);
  assert.equal(skillById.size, skills.length);
  for (const {id} of domains) assert.equal(skills.filter(skill => skill.domain === id).length, 5);
  const images = new Set();
  for (const skill of skills) {
    for (const id of skill.requires) {
      const parent = skillById.get(id);
      assert.equal(parent.domain, skill.domain);
      assert.ok(parent.row < skill.row);
    }
    const png = await readFile(new URL('../assets/' + skill.id + '.png', import.meta.url));
    assert.equal(png.readUInt32BE(16), 16);
    assert.equal(png.readUInt32BE(20), 16);
    assert.equal(png[25], 6);
    images.add(png.toString('base64'));
  }
  assert.equal(images.size, 15);
});

test('hybrid availability requires points, a prerequisite and the matching mastery', () => {
  const state = newSample();
  assert.equal(status(state, 'arms'), 'acquired');
  assert.equal(status(state, 'combo'), 'available');
  assert.equal(status(state, 'rune'), 'locked');
  assert.equal(acquire(state, 'rune'), false);
  assert.deepEqual(requirementsFor(state, skillById.get('rune')).map(r => r.met), [false,false]);
  assert.ok(acquire(state, 'combo'));
  assert.deepEqual(requirementsFor(state, skillById.get('rune')).map(r => r.met), [true,false]);
  practice(state, 'craft');
  practice(state, 'craft');
  assert.equal(status(state, 'rune'), 'locked');
  practice(state, 'combat');
  practice(state, 'combat');
  assert.equal(state.points, 5);
  assert.equal(status(state, 'rune'), 'available');
  assert.ok(acquire(state, 'rune'));
  assert.equal(state.points, 2);
});

test('points are shared across paths and repeated or rejected actions do not spend them', () => {
  const state = newSample();
  assert.ok(acquire(state, 'tools'));
  assert.ok(acquire(state, 'trade'));
  assert.ok(acquire(state, 'combo'));
  assert.ok(acquire(state, 'gather'));
  assert.ok(acquire(state, 'hunt'));
  assert.equal(state.points, 0);
  assert.equal(status(state, 'dodge'), 'locked');
  assert.equal(acquire(state, 'dodge'), false);
  assert.equal(acquire(state, 'hunt'), false);
  assert.equal(acquire(state, 'made-up'), false);
  assert.equal(state.points, 0);
});

test('craft repair and exploration treasure are alternative specializations', () => {
  const state = newSample();
  for (const id of ['tools','forge','gather','traces']) assert.ok(acquire(state, id));
  for (const domain of ['craft','survival']) {
    practice(state, domain);
    practice(state, domain);
  }
  assert.equal(status(state, 'repair'), 'available');
  assert.equal(status(state, 'treasure'), 'available');
  assert.ok(acquire(state, 'treasure'));
  assert.equal(status(state, 'repair'), 'locked');
  assert.equal(state.points, 0);
});

test('practice caps one branch and reset restores independent values', () => {
  const state = newSample();
  for (let i = 0; i < 10; i++) practice(state, 'craft');
  assert.deepEqual(state.mastery, {combat:2, craft:maxMastery, survival:2});
  assert.equal(practice(state, 'craft'), false);
  assert.equal(practice(state, 'toString'), false);
  acquire(state, 'tools');
  assert.deepEqual(newSample(), {points:7, mastery:{combat:2, craft:1, survival:2}, acquired:new Set(['arms'])});
});
