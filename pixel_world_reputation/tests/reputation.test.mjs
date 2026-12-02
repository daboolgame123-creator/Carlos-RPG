import test from 'node:test';
import assert from 'node:assert/strict';
import {readFile} from 'node:fs/promises';
import {levels, people, personById, regions, situations} from '../people.mjs';
import {act, advanceDay, encounter, newSample, standing} from '../reputation.mjs';

test('two places each have three distinct people and four locally witnessed situations', async () => {
  assert.equal(Object.keys(regions).length, 2);
  assert.equal(people.length, 6);
  assert.equal(personById.size, 6);
  const portraits = new Set();
  for (const person of people) {
    assert.equal(person.lines.length, levels.length);
    const png = await readFile(new URL('../assets/' + person.id + '.png', import.meta.url));
    assert.equal(png.toString('ascii', 1, 4), 'PNG');
    assert.equal(png[25], 6);
    portraits.add(png.toString('base64'));
  }
  assert.equal(portraits.size, 6);
  for (const region of Object.keys(regions)) {
    assert.equal(people.filter(person => person.region === region).length, 3);
    assert.deepEqual(situations.filter(situation => situation.region === region).map(situation => situation.kind),
      ['help','trade','rival','law']);
  }
  for (const situation of situations) {
    for (const [id] of situation.local) assert.equal(personById.get(id).region, situation.region);
    for (const [id] of situation.abroad) assert.notEqual(personById.get(id).region, situation.region);
  }
});

test('one lawful competitor provokes divergent reactions without a regional penalty', () => {
  const state = newSample();
  const note = act(state,'safa','bread-stall');
  assert.deepEqual(note.responses.map(res => [res.id,res.before,res.after]), [
    ['salma','حياد','حذر'], ['najib','حياد','ثقة'], ['adel','ثقة','ثقة'],
  ]);
  assert.equal(encounter(state,'salma').price, 6);
  assert.equal(encounter(state,'najib').price, 7);
  assert.equal(standing(state,'safa'), 'غير معروف على نطاق واسع');
  assert.equal(state.regions.safa.wanted, null);
});

test('help changes greeting, price, work and cooperation immediately for the recipient', () => {
  const state = newSample();
  const before = encounter(state,'salma');
  act(state,'safa','firewood');
  const after = encounter(state,'salma');
  assert.equal(after.label,'صداقة');
  assert.equal(after.price,2);
  assert.notEqual(before.speech,after.speech);
  assert.match(after.reason,/الحطب/);
  assert.match(after.work,/الأرغفة/);
  assert.match(after.cooperation,/تحجز/);
  assert.equal(standing(state,'safa'),'يذكرونك بالثقة');
  assert.equal(standing(state,'saru'),'غير معروف على نطاق واسع');
});

test('news reaches one person per day and the second delivery updates only its destination standing', () => {
  const state = newSample();
  act(state,'safa','firewood');
  assert.equal(state.regions.saru.notes.length,0);
  assert.equal(encounter(state,'mariam').label,'حياد');
  assert.equal(advanceDay(state).length,1);
  assert.equal(encounter(state,'mariam').label,'ثقة');
  assert.equal(encounter(state,'rashid').label,'حياد');
  assert.equal(state.regions.saru.notes[0].source,'حديث مسافر');
  assert.equal(standing(state,'saru'),'غير معروف على نطاق واسع');
  assert.equal(advanceDay(state).length,1);
  assert.equal(encounter(state,'rashid').label,'ثقة');
  assert.equal(state.regions.saru.notes[0].source,'شهادة ثانية');
  assert.equal(standing(state,'saru'),'يذكرونك بالثقة');
  assert.deepEqual(advanceDay(state),[]);
  assert.equal(state.regions.saru.notes.length,2);
});

test('a wanted notice and postponed work stay local even after confirmed news arrives', () => {
  const state = newSample();
  act(state,'safa','safa-gate');
  assert.equal(state.regions.safa.wanted.reward,12);
  assert.equal(encounter(state,'najib').label,'عداء');
  assert.equal(encounter(state,'najib').price,null);
  act(state,'safa','iron-deal');
  assert.equal(encounter(state,'adel').label,'ثقة');
  assert.match(encounter(state,'adel').work,/تراجع الحارس/);
  assert.equal(standing(state,'safa'),'سمعة متباينة');
  advanceDay(state);
  advanceDay(state);
  assert.equal(state.regions.saru.wanted,null);
  assert.doesNotMatch(encounter(state,'zahra').work,/تراجع الحارس/);
  assert.ok(state.regions.saru.notes.some(note => note.kind === 'law' && note.source === 'شهادة ثانية'));
  assert.equal(state.regions.safa.wanted.reward,12);
});

test('rejects mismatched regions and duplicate scenes and starts a clean sample each time', () => {
  const state = newSample();
  assert.equal(act(state,'saru','firewood'),null);
  assert.equal(act(state,'safa','unlisted'),null);
  assert.deepEqual(state,newSample());
  assert.ok(act(state,'saru','saru-gate'));
  const progressed = structuredClone(state);
  assert.equal(act(state,'saru','saru-gate'),null);
  assert.deepEqual(state,progressed);
  assert.equal(newSample().regions.saru.wanted,null);
});
