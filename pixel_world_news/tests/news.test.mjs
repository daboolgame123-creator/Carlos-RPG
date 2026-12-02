import test from 'node:test';
import assert from 'node:assert/strict';
import {readFile} from 'node:fs/promises';
import {lastDay, noticeById, notices, opportunityOpen, regions, relatedNotices, shownNotices, types} from '../news.mjs';

test('every notice has a distinct id, place, cause, consequence, action and illustrated type', async () => {
  assert.equal(noticeById.size, notices.length);
  assert.equal(new Set(notices.map(notice => notice.type)).size, Object.keys(types).length);
  for (const notice of notices) {
    assert.ok(regions[notice.region] && types[notice.type]);
    assert.ok(notice.place && notice.cause && notice.result && notice.action);
    assert.ok(Number.isInteger(notice.day) && notice.day >= 1 && notice.day <= lastDay);
    if (notice.until !== undefined) assert.ok(notice.until >= notice.day && notice.until <= lastDay);
    for (const id of notice.related ?? []) {
      assert.notEqual(id, notice.id);
      assert.ok(noticeById.has(id) && noticeById.get(id).day <= notice.day);
    }
  }
  const pngs = await Promise.all(Object.keys(types).map(id => readFile(new URL('../assets/' + id + '.png', import.meta.url))));
  assert.equal(new Set(pngs.map(png => png.toString('base64'))).size, 8);
  for (const image of pngs) {
    assert.equal(image.toString('ascii', 1, 4), 'PNG');
    assert.equal(image.readUInt32BE(16), 16);
    assert.equal(image.readUInt32BE(20), 16);
  }
});

test('days only reveal the authored notices through the current date, newest first', () => {
  assert.deepEqual([1,2,3,4].map(day => shownNotices(day).length), [4,8,10,13]);
  assert.equal(shownNotices(1).some(notice => notice.id === 'iron-price'), false);
  assert.equal(shownNotices(3).some(notice => notice.id === 'smith-reopens'), false);
  assert.equal(shownNotices(4)[0].id, 'smith-reopens');
});

test('region and type filters combine without changing the underlying sequence', () => {
  assert.deepEqual(shownNotices(4,'south','trade').map(notice => notice.id), ['south-trade']);
  assert.deepEqual(shownNotices(2,'village','bounty'), []);
  assert.deepEqual(shownNotices(1,'road','all').map(notice => notice.id), ['wolves']);
  assert.equal(shownNotices(4).length, 13);
});

test('linked notices expose causes and later outcomes once they have been published', () => {
  assert.deepEqual(relatedNotices(1,'wolves'), []);
  assert.deepEqual(relatedNotices(2,'wolves').map(notice => notice.id), ['iron-price','wolf-bounty']);
  assert.ok(relatedNotices(3,'smith-closed').some(notice => notice.id === 'iron-order'));
  assert.ok(relatedNotices(4,'smith-closed').some(notice => notice.id === 'smith-reopens'));
  assert.ok(relatedNotices(4,'smith-reopens').some(notice => notice.id === 'smith-work'));
  assert.deepEqual(relatedNotices(2,'smith-reopens'), []);
});

test('expiration ends an opportunity but keeps the dated notice and its facts', () => {
  const order = noticeById.get('iron-order');
  assert.equal(opportunityOpen(order,1), false);
  assert.equal(opportunityOpen(order,2), true);
  assert.equal(opportunityOpen(order,3), false);
  assert.ok(shownNotices(4).includes(order));
  assert.equal(opportunityOpen(noticeById.get('smith-work'),4), true);
});
