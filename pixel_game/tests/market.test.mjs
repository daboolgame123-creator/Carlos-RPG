import test from 'node:test';
import assert from 'node:assert/strict';
import {buyLimit,copperOffers,marketError,marketMarkup,marketSignature,sellableStock,validMarketTerms} from '../market.mjs';

const offer = {offer_id:'market-1',seller_id:'salma',resource:'food',payment_resource:'coin_copper',unit_price:3,available:5};
const scene = () => ({
  location_id:'market',location_name:'السوق',time_seconds:100,people:[{id:'salma',name:'سلمى',profession:'تاجر'}],
  economy:{balances:{coin_copper:8,food:2},offers:[offer],unavailable_offers:[],sales:[],sale_receipts:[],needs:{hunger:1}}
});

test('market drafts do not refresh from clock, needs or job progress alone', () => {
  const before = scene();
  const after = {...before,time_seconds:120,economy:{...before.economy,needs:{hunger:2},jobs:[{status:'running'}]}};
  assert.equal(marketSignature('buy',before),marketSignature('buy',after));
  assert.equal(marketSignature('sell',before),marketSignature('sell',after));
  assert.notEqual(marketSignature('buy',before),marketSignature('buy',{
    ...before,economy:{...before.economy,offers:[{...offer,unit_price:4}]}
  }));
});

test('limits follow the quoted stock, available copper and owned units', () => {
  assert.equal(buyLimit(offer,8),2);
  assert.equal(buyLimit(offer,100),5);
  assert.equal(buyLimit(offer,0),0);
  assert.deepEqual(sellableStock({coin_copper:4,food:2,wood:0,labor_units:1}),[['food',2]]);
  assert.equal(validMarketTerms(2,3,2),true);
  for(const n of [0,3,NaN,1.5])assert.equal(validMarketTerms(n,3,2),false);
});

test('quotes and depletion are displayed as distinct facts without fictional vendors', () => {
  const source = scene();
  source.economy.offers = [offer,{...offer,offer_id:'barter',payment_resource:'seed'}];
  source.economy.unavailable_offers = [{seller_id:'salma',resource:'wood',reason:'sold_out'}];
  assert.deepEqual(copperOffers(source.economy),[offer]);
  const html = marketMarkup('buy',source);
  assert.match(html,/salma\.png/);
  assert.match(html,/سلمى/);
  assert.match(html,/نفد العرض/);
  assert.match(html,/value="market-1"/);
  assert.doesNotMatch(html,/value="barter"|نجيب/);
});

test('the sell screen distinguishes awaiting offers and actual receipts', () => {
  const source = scene();
  source.economy.sales=[{offer_id:'my-own',site_id:'market',resource:'food',status:'open',remaining:2,quantity:2,unit_price:3}];
  assert.match(marketMarkup('sell',source),/معروض 2 من 2/);
  assert.doesNotMatch(marketMarkup('sell',source),/قُبض/);
  source.economy.sale_receipts=[{resource:'food',quantity:1,total_paid:3}];
  assert.match(marketMarkup('sell',source),/قُبض 3 نحاسية/);
});

test('backend codes use fixed text and arbitrary diagnostics remain hidden', () => {
  assert.match(marketError('insufficient_copper'),/النحاس/);
  assert.equal(marketError('unknown engine error'),null);
  assert.equal(marketError('toString'),null);
});
