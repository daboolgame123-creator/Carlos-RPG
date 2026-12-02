import test from 'node:test';
import assert from 'node:assert/strict';
import {NEWS_BOARD,canStand} from '../core.mjs';
import {activeNotices,canReadBoard,noticeMarkup} from '../news.mjs';

test('the physical board blocks passage and can be read only up close with a local view',()=>{
  assert.equal(canStand(NEWS_BOARD.x,NEWS_BOARD.y),false);
  assert.equal(canStand(NEWS_BOARD.x,NEWS_BOARD.y+20),true);
  assert.equal(canReadBoard({x:480,y:410},NEWS_BOARD,[]),false);
  assert.equal(canReadBoard({x:NEWS_BOARD.x,y:NEWS_BOARD.y+20},NEWS_BOARD,null),false);
  assert.equal(canReadBoard({x:NEWS_BOARD.x,y:NEWS_BOARD.y+20},NEWS_BOARD,[]),true);
});

test('only current buy and work opportunities appear in the active tab',()=>{
  const rows=[{kind:'work',active:true},{kind:'depleted'},{kind:'restocked'},
    {kind:'production'},{kind:'price'},{kind:'work',active:false},{kind:'available'}];
  assert.deepEqual(activeNotices(rows),[rows[0],rows[2],rows[6]]);
});

test('show the source quote transition and timestamp and only proven shortage reasons',()=>{
  const row={kind:'price',resource:'food',seller:'<سلمى>',at:86223,before:2,price:3};
  const markup=noticeMarkup(row,'ساحة السوق');
  assert.match(markup,/ساحة السوق.*23:57:03/);
  assert.match(markup,/&lt;سلمى&gt;/);
  assert.match(markup,/3 نحاسية، وكان 2/);
  assert.doesNotMatch(markup,/مخزون/);
  const sold=noticeMarkup({...row,kind:'depleted',reason:'sold_out'},'ساحة السوق');
  assert.match(sold,/بيعت كل وحدات العرض/);
});
