import {catalog, classes, items, newSample, rarities, repair, repairQuote, statsFor, toggleEquip} from './equipment.mjs';

const byId = id => document.getElementById(id);
const number = new Intl.NumberFormat('ar-IQ', {maximumFractionDigits:2});
const n = value => number.format(value);
const pct = value => n(value) + '٪';
const signed = value => (value > 0 ? '+' : value < 0 ? '−' : '') + n(Math.abs(value));
const img = item => '<img src="assets/' + item.sprite + '.png" alt="" width="48" height="48">';
const slotNames = {weapon:'السلاح', armor:'الدرع'};
const metrics = {
  weapon:[
    ['damage','الضرر',n,1],
    ['reach','المدى',v => n(v) + ' بكسل',1],
    ['interval','مهلة الضربة',v => n(v / 1000) + ' ث',-1],
    ['mastery','إتقان السلاح',pct,1],
  ],
  armor:[
    ['defense','الحماية',n,1],
    ['movement','سرعة الحركة',v => signed(v) + '٪',1],
    ['evade','المراوغة',v => signed(v) + '٪',1],
  ],
};

let state = newSample();
let selected = 'iron-sword';
let filter = 'all';
const dialog = byId('repair-dialog');

function setStatus(message) {
  byId('status').textContent = message;
}

function selectItem(id) {
  selected = id;
  setStatus('');
  render();
  if (matchMedia('(max-width: 670px)').matches) {
    byId('details').focus({preventScroll:true});
    byId('details').scrollIntoView({block:'start'});
  }
}

function renderBag() {
  const visible = items.filter(item => filter === 'all' || item.slot === filter);
  const focused = document.activeElement?.dataset.item;
  byId('item-count').textContent = n(visible.length) + ' قطع';
  byId('bag').innerHTML = visible.map(item => {
    const value = state.durability[item.id];
    const equipped = state.equipped[item.slot] === item.id;
    return `<button type="button" class="item" data-item="${item.id}" data-rarity="${item.rarity}" aria-pressed="${item.id === selected}">
      ${img(item)}<strong>${item.name}</strong><small>${rarities[item.rarity]}</small>
      <span class="item-status ${value === 0 ? 'broken' : ''}">${equipped ? 'مجهّز · ' : ''}${value === 0 ? 'تالف' : pct(value)}</span>
    </button>`;
  }).join('');
  if (focused) byId('bag').querySelector('[data-item="' + focused + '"]')?.focus({preventScroll:true});
}

function renderSlots() {
  const focused = document.activeElement?.dataset.slot;
  byId('slots').innerHTML = Object.entries(state.equipped).map(([slot, id]) => {
    const item = catalog[id];
    return `<button type="button" class="slot" data-slot="${slot}" ${item ? '' : 'disabled'}>
      ${item ? img(item) : '<span aria-hidden="true">◇</span>'}
      <span>${item?.name ?? 'خانة فارغة'}<small>${slotNames[slot]}</small></span>
    </button>`;
  }).join('');
  if (focused) byId('slots').querySelector('[data-slot="' + focused + '"]')?.focus({preventScroll:true});
}

function renderDetails() {
  const item = catalog[selected];
  const equipped = catalog[state.equipped[item.slot]];
  const isEquipped = equipped?.id === item.id;
  const condition = state.durability[item.id];
  byId('item-summary').innerHTML = `<div class="item-heading" data-rarity="${item.rarity}">
    ${img(item)}<div><h2 id="item-title">${item.name}</h2>
    <small>${item.type} · ${rarities[item.rarity]}</small></div></div>
    <p class="description">${item.use}</p>`;
  const wear = condition === 0 ? 'broken' : condition < 60 ? 'worn' : 'good';
  const wearLabel = {broken:'تالف', worn:'مستهلك', good:'صالح'}[wear];
  byId('durability').innerHTML = `<div class="condition" data-condition="${wear}">
    <p>المتانة <strong>${wearLabel} · ${pct(condition)}</strong></p>
    <progress aria-label="المتانة" max="100" value="${condition}">${pct(condition)}</progress></div>`;
  const current = statsFor(state, equipped);
  const candidate = statsFor(state, item);
  const rows = metrics[item.slot].map(([key, label, format, direction]) => {
    const delta = current ? candidate[key] - current[key] : 0;
    const change = delta * direction;
    const difference = key === 'interval' ? delta / 1000 : delta;
    const unit = key === 'interval' ? ' ث' : ['mastery', 'movement', 'evade'].includes(key) ? '٪' : '';
    const display = delta ? '<bdi dir="ltr">' + signed(difference) + '</bdi>' + unit : '—';
    return `<tr><th scope="row">${label}</th><td>${current ? format(current[key]) : '—'}</td>
      <td>${format(candidate[key])}</td><td class="${change > 0 ? 'better' : change < 0 ? 'worse' : ''}">${display}</td></tr>`;
  }).join('');
  const baseline = equipped ? 'مقارنة مع ' + equipped.name : 'خانة ' + slotNames[item.slot] + ' فارغة';
  byId('comparison').innerHTML = `<table class="comparison">
    <caption>${baseline}</caption>
    <thead><tr><th scope="col">الخاصية</th><th scope="col">الحالي</th><th scope="col">المختار</th><th scope="col">الفرق</th></tr></thead>
    <tbody>${rows}</tbody></table>`;
  byId('equip').textContent = isEquipped ? 'إزالة التجهيز' : 'تجهيز';
  byId('equip').disabled = condition === 0 && !isEquipped;
  byId('open-repair').disabled = condition === 100;
  byId('action-hint').textContent = wear === 'broken' ? 'أصلح هذه القطعة لتتمكن من تجهيزها.'
    : wear === 'worn' ? 'انخفاض المتانة يقلل ' + (item.slot === 'weapon' ? 'الضرر.' : 'الحماية.')
    : condition === 100 ? 'المتانة كاملة.' : '';
}

function renderRepair() {
  const quote = repairQuote(state, selected);
  byId('repair-item').textContent = catalog[selected].name + ' · المتانة ' + pct(state.durability[selected]);
  byId('self-quote').textContent = n(quote.materials) + ' مواد · نجاح ' + pct(quote.chance)
    + ' · استعادة ' + n(quote.restoration) + ' نقطة عند النجاح';
  byId('smith-quote').textContent = n(quote.copper) + ' نحاسيات · متانة ' + pct(100);
  byId('repair-self').disabled = !quote.restoration || state.materials < quote.materials;
  byId('repair-smith').disabled = !quote.restoration || state.copper < quote.copper;
  if (state.materials < quote.materials) byId('self-quote').textContent += ' · المواد غير كافية';
  if (state.copper < quote.copper) byId('smith-quote').textContent += ' · النحاس غير كافٍ';
}

function render() {
  byId('resources').innerHTML = `<span class="resource"><i aria-hidden="true"></i> النحاس <b id="copper">${n(state.copper)}</b></span>
    <span class="resource"><i aria-hidden="true"></i> مواد الإصلاح <b id="materials">${n(state.materials)}</b></span>`;
  byId('class').value = state.classId;
  for (const button of byId('filters').querySelectorAll('button')) {
    button.setAttribute('aria-pressed', button.dataset.filter === filter);
  }
  renderSlots();
  renderBag();
  renderDetails();
  if (dialog.open) renderRepair();
}

function applyRepair(method) {
  const result = repair(state, selected, method);
  const message = {
    restored:'تم الإصلاح. المتانة الآن ' + pct(state.durability[selected]) + '.',
    failed:'لم ينجح الإصلاح الذاتي. استُهلكت المواد وبقيت المتانة كما هي.',
    unavailable:'الإصلاح غير متاح لهذه القطعة أو الموارد غير كافية.',
  }[result];
  render();
  byId('repair-status').textContent = message;
  setStatus(message);
}

byId('class').innerHTML = Object.entries(classes).map(([id, data]) => `<option value="${id}">${data.name}</option>`).join('');
byId('class').addEventListener('change', event => {
  state.classId = event.target.value;
  setStatus('حُدّثت المقارنة وفق إتقان ' + classes[state.classId].name + '.');
  render();
});
byId('bag').addEventListener('click', event => {
  const button = event.target.closest('[data-item]');
  if (button) selectItem(button.dataset.item);
});
byId('slots').addEventListener('click', event => {
  const item = state.equipped[event.target.closest('[data-slot]')?.dataset.slot];
  if (item) {
    filter = catalog[item].slot;
    selectItem(item);
  }
});
byId('filters').addEventListener('click', event => {
  const button = event.target.closest('[data-filter]');
  if (!button) return;
  filter = button.dataset.filter;
  if (filter !== 'all' && catalog[selected].slot !== filter) {
    selected = items.find(item => item.slot === filter).id;
  }
  setStatus('');
  render();
});
byId('equip').addEventListener('click', () => {
  if (!toggleEquip(state, selected)) return;
  const equipped = state.equipped[catalog[selected].slot] === selected;
  setStatus((equipped ? 'جُهّزت القطعة ' : 'أُزيلت القطعة ') + catalog[selected].name + '.');
  render();
});
byId('open-repair').addEventListener('click', () => {
  byId('repair-status').textContent = '';
  renderRepair();
  dialog.showModal();
});
byId('repair-self').addEventListener('click', () => applyRepair('self'));
byId('repair-smith').addEventListener('click', () => applyRepair('smith'));
byId('reset').addEventListener('click', () => {
  state = newSample();
  selected = 'iron-sword';
  filter = 'all';
  setStatus('عادت المعدات والموارد إلى الحالة التجريبية الأولى.');
  render();
});

render();
