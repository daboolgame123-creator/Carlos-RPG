import test from 'node:test';
import assert from 'node:assert/strict';
import {readFile} from 'node:fs/promises';
import {newSample, products, quote, stockReason, stores, transact} from '../trade.mjs';

function totalCopper(state) {
  return state.copper + Object.values(state.stores).reduce((sum, store) => sum + store.copper, 0);
}

function copies(state, id) {
  return (state.bag[id] ?? 0) + Object.values(state.stores).reduce((sum, store) => sum + store.stock[id], 0);
}

test('each product has an icon, quoted stock and a spread at both stores', async () => {
  for (const {id} of products) {
    const png = await readFile(new URL('../assets/' + id + '.png', import.meta.url));
    assert.equal(png.toString('ascii', 1, 4), 'PNG');
    assert.equal(png.readUInt32BE(16), png.readUInt32BE(20));
    assert.equal(png[25], 6);
    for (const store of stores) {
      const [ask, bid, stock] = store.offers[id];
      assert.ok(ask > bid && bid > 0 && Number.isSafeInteger(stock) && stock >= 0);
    }
  }
  const state = newSample();
  assert.equal(quote(state, 'salma', 'bread', 'buy').unit, 3);
  assert.equal(quote(state, 'najib', 'bread', 'buy').unit, 5);
});

test('buying and reselling chosen quantities transfers existing goods and copper between the correct parties', () => {
  const state = newSample();
  const initial = totalCopper(state);
  const bread = copies(state, 'bread');
  assert.ok(transact(state, 'salma', 'bread', 'buy', 2));
  assert.equal(state.copper, 30);
  assert.equal(state.stores.salma.copper, 48);
  assert.equal(state.stores.salma.stock.bread, 4);
  assert.equal(state.bag.bread, 2);
  assert.ok(transact(state, 'najib', 'bread', 'sell', 2));
  assert.equal(state.copper, 36);
  assert.equal(state.stores.najib.copper, 26);
  assert.equal(state.stores.najib.stock.bread, 5);
  assert.equal(state.bag.bread, 0);
  assert.equal(copies(state, 'bread'), bread);
  assert.equal(totalCopper(state), initial);
});

test('incorrect amounts, unknown requests and unowned stock leave all state untouched', () => {
  const state = newSample();
  const snapshot = structuredClone(state);
  for (const amount of [0, -2, 1.5, Infinity, NaN, '2', 7]) {
    assert.equal(transact(state, 'salma', 'bread', 'buy', amount), false);
  }
  assert.equal(transact(state, 'salma', 'bread', 'sell', 1), false);
  assert.equal(transact(state, 'salma', 'iron', 'buy', 1), false);
  assert.equal(transact(state, 'unknown', 'bread', 'buy', 1), false);
  assert.equal(transact(state, 'salma', 'unknown', 'sell', 1), false);
  assert.equal(transact(state, 'salma', 'bread', 'gift', 1), false);
  assert.deepEqual(state, snapshot);
});

test('buyers cannot exceed their balances, even with enough stock on offer', () => {
  const state = newSample();
  assert.equal(quote(state, 'najib', 'sword', 'buy').max, 1);
  assert.equal(transact(state, 'najib', 'sword', 'buy', 2), false);
  assert.ok(transact(state, 'najib', 'sword', 'buy', 1));
  assert.equal(quote(state, 'najib', 'sword', 'buy').max, 0);
  // A bounded fixture verifies the same limit for the merchant buying from the player.
  state.stores.salma.copper = 3;
  assert.equal(quote(state, 'salma', 'wheat', 'sell').max, 1);
  assert.equal(transact(state, 'salma', 'wheat', 'sell', 2), false);
  assert.ok(transact(state, 'salma', 'wheat', 'sell', 1));
  assert.equal(state.stores.salma.copper, 1);
  assert.equal(quote(state, 'salma', 'wheat', 'sell').max, 0);
});

test('opening shortages are replaced by transaction evidence when resale replenishes a store', () => {
  const state = newSample();
  assert.match(stockReason(state, 'salma', 'iron'), /المنجم/);
  assert.ok(transact(state, 'najib', 'iron', 'buy', 1));
  assert.ok(transact(state, 'salma', 'iron', 'sell', 1));
  assert.equal(stockReason(state, 'salma', 'iron'), '');
  assert.ok(transact(state, 'salma', 'iron', 'buy', 1));
  assert.match(stockReason(state, 'salma', 'iron'), /آخر وحدات/);
  assert.match(stockReason(newSample(), 'salma', 'iron'), /المنجم/);
});
