import {newSample, productById, products, quote, stockReason, storeById, stores, transact} from './trade.mjs';

const byId = id => document.getElementById(id);
const n = new Intl.NumberFormat('ar-IQ', {useGrouping:false}).format;
const narrow = matchMedia('(max-width: 700px)');
const image = (id, size) => `<img src="assets/${id}.png" alt="" width="${size}" height="${size}">`;
const copper = amount => n(amount) + ' نحاس';

let state = newSample();
let merchant = 'salma';
let selected = 'bread';
let mode = 'buy';

const quantity = byId('quantity');
const order = byId('order');

byId('merchants').innerHTML = stores.map(store =>
  `<button type="button" class="merchant" data-merchant="${store.id}">
    ${image(store.id, 80)}<span><strong>${store.name}</strong><small>${store.job}</small>
    <span class="place">${store.place}</span></span><span class="current"></span>
  </button>`
).join('');

function quantityValue() {
  const digits = quantity.value.trim()
    .replace(/[٠-٩]/g, digit => digit.charCodeAt(0) - 0x660)
    .replace(/[۰-۹]/g, digit => digit.charCodeAt(0) - 0x6f0);
  return /^\d+$/.test(digits) ? Number(digits) : NaN;
}

function currentQuote() {
  return quote(state, merchant, selected, mode);
}

function renderListings() {
  const store = storeById.get(merchant);
  const {stock, copper:cash} = state.stores[merchant];
  const focused = document.activeElement?.dataset;
  const focusedTrade = focused?.buy || focused?.sell;
  const focusedMode = focused?.buy ? 'buy' : 'sell';
  byId('store-title').textContent = 'بضائع ' + store.name;
  byId('stock-count').textContent = n(products.filter(item => stock[item.id] > 0).length) + ' متاحة من ' + n(products.length);
  byId('wallet').textContent = n(state.copper);
  byId('merchant-funds').textContent = n(cash);
  for (const button of byId('merchants').children) {
    const active = button.dataset.merchant === merchant;
    button.setAttribute('aria-pressed', active);
    button.querySelector('.current').textContent = active ? 'المتجر الحالي' : '';
  }
  byId('goods').innerHTML = products.map(({id,name,type}) => {
    const active = mode === 'buy' && selected === id;
    return `<tr class="${active ? 'selected' : ''}">
      <td><button type="button" class="goods-button" data-buy="${id}" aria-pressed="${active}">
        ${image(id, 32)}<span><strong>${name}</strong><small>${type}</small></span></button></td>
      <td>${n(store.offers[id][0])}</td>
      <td class="stock ${stock[id] === 0 ? 'empty' : ''}">${stock[id] ? n(stock[id]) : 'نافد'}</td>
    </tr>`;
  }).join('');

  const owned = products.filter(item => state.bag[item.id] > 0);
  byId('bag-count').textContent = n(owned.length) + ' أصناف';
  byId('bag').innerHTML = owned.map(({id,name}) =>
    `<li><button type="button" class="bag-button" data-sell="${id}" aria-pressed="${mode === 'sell' && selected === id}">
      ${image(id, 32)}<span><strong>${name}</strong><small>${copper(store.offers[id][1])} للوحدة</small></span>
      <span class="bag-count">×${n(state.bag[id])}</span></button></li>`
  ).join('') || '<li class="hint">حقيبتك فارغة.</li>';

  if (focusedTrade) document.querySelector(`[data-${focusedMode}="${focusedTrade}"]`)?.focus({preventScroll:true});
}

function renderOrder() {
  const {unit, available, max} = currentQuote();
  const count = quantityValue();
  const valid = Number.isSafeInteger(count) && count > 0 && count <= max;
  byId('total').textContent = valid ? copper(unit * count) : '—';
  byId('confirm').disabled = !valid;
  byId('confirm').textContent = mode === 'buy' ? 'تأكيد الشراء' : 'تأكيد البيع';
  byId('less').disabled = max === 0 || !Number.isFinite(count) || count <= 1;
  byId('more').disabled = max === 0 || count >= max;
  byId('max').disabled = max === 0;
  quantity.disabled = max === 0;
  quantity.setAttribute('aria-invalid', max > 0 && !valid);
  quantity.setAttribute('aria-describedby', 'limit');
  let message = 'الحد المتاح ' + n(max) + ' وحدة.';
  if (available === 0) message = mode === 'buy' ? 'نفدت السلعة من هذا المتجر.' : 'حقيبتك لا تحتوي على هذه السلعة.';
  else if (max === 0) message = mode === 'buy' ? 'رصيدك لا يكفي لشراء وحدة.' : 'نحاس التاجر لا يكفي لشراء وحدة منك.';
  else if (!valid) message = 'أدخل عددًا صحيحًا من ' + n(1) + ' إلى ' + n(max) + '.';
  else if (max < available) message += mode === 'buy' ? ' يحدده رصيدك.' : ' يحدده رصيد التاجر.';
  byId('limit').textContent = message;
}

function renderDetails() {
  const product = productById.get(selected);
  byId('product-icon').src = 'assets/' + selected + '.png';
  byId('product-title').textContent = product.name;
  byId('mode').textContent = (mode === 'buy' ? 'شراء من ' : 'بيع إلى ') + storeById.get(merchant).name;
  byId('description').textContent = product.detail;
  const reason = mode === 'buy' ? stockReason(state, merchant, selected) : '';
  byId('reason').textContent = reason;
  byId('reason').hidden = !reason;
  byId('preview').hidden = !product.preview;
  byId('preview').innerHTML = product.preview?.map(([key,value]) => `<div><dt>${key}</dt><dd>${value}</dd></div>`).join('') || '';
  byId('comparison-title').textContent = mode === 'buy' ? 'سعر الوحدة عند الشراء' : 'ما يدفعه كل تاجر للوحدة';
  byId('comparison').innerHTML = stores.map(store => {
    const listing = quote(state, store.id, selected, mode);
    const left = state.stores[store.id].stock[selected];
    return `<div class="price ${merchant === store.id ? 'active' : ''}" data-price="${store.id}">
      <span>${store.place}</span><b>${copper(listing.unit)}</b>
      ${mode === 'buy' ? `<small class="${left ? '' : 'empty'}">${left ? 'المخزون ' + n(left) : 'نافد'}</small>` : ''}
    </div>`;
  }).join('');
  renderOrder();
}

function render() {
  renderListings();
  renderDetails();
}

function selectOffer(id, nextMode) {
  selected = id;
  mode = nextMode;
  quantity.value = n(1);
  byId('feedback').textContent = '';
  render();
  if (narrow.matches) {
    byId('details').focus({preventScroll:true});
    byId('details').scrollIntoView({block:'start'});
  }
}

byId('merchants').addEventListener('click', event => {
  const button = event.target.closest('[data-merchant]');
  if (!button) return;
  merchant = button.dataset.merchant;
  quantity.value = n(1);
  byId('feedback').textContent = '';
  render();
});

for (const [id, direction] of [['goods','buy'], ['bag','sell']]) {
  byId(id).addEventListener('click', event => {
    const button = event.target.closest('[data-' + direction + ']');
    if (button) selectOffer(button.dataset[direction], direction);
  });
}

function setQuantity(count) {
  if (count > 0) quantity.value = n(count);
  renderOrder();
}

quantity.addEventListener('input', renderOrder);
byId('less').addEventListener('click', () => setQuantity(Math.min(currentQuote().max, Math.max(1, quantityValue() - 1))));
byId('more').addEventListener('click', () => setQuantity(Math.min(currentQuote().max, (quantityValue() || 0) + 1)));
byId('max').addEventListener('click', () => setQuantity(currentQuote().max));

order.addEventListener('submit', event => {
  event.preventDefault();
  const count = quantityValue();
  const cost = currentQuote().unit * count;
  if (!transact(state, merchant, selected, mode, count)) return;
  byId('feedback').textContent = (mode === 'buy' ? 'اشتريت' : 'بعت') + ' ' + n(count) + ' × ' +
    productById.get(selected).name + ' مقابل ' + copper(cost) + '.';
  quantity.value = n(1);
  render();
  if (byId('confirm').disabled) byId('details').focus({preventScroll:true});
});

byId('back').addEventListener('click', () => {
  const target = document.querySelector(`[data-${mode}="${selected}"]`) ??
    byId('bag').querySelector('button') ?? document.querySelector('[data-buy]');
  target.focus({preventScroll:true});
  target.scrollIntoView({block:'center'});
});

byId('reset').addEventListener('click', () => {
  state = newSample();
  merchant = 'salma';
  selected = 'bread';
  mode = 'buy';
  quantity.value = n(1);
  byId('feedback').textContent = 'عادت الحقيبة والأسعار والمخزون إلى الحالة الأولى.';
  render();
});

quantity.value = n(1);
render();
