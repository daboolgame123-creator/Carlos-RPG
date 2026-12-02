import {people, personById, regions, situations} from './people.mjs';
import {act, advanceDay, encounter, newSample, standing} from './reputation.mjs';

const byId = id => document.getElementById(id);
const n = new Intl.NumberFormat('ar-IQ').format;
const narrow = matchMedia('(max-width: 680px)');
const image = (id, size) => `<img src="assets/${id}.png" alt="" width="${size}" height="${size}">`;
const kindIcon = {help:'help',trade:'trade',rival:'market',law:'danger'};
const initialView = () => ({region:'safa', person:'salma', report:0});
let state = newSample();
let view = initialView();

const badge = relation => `<span class="state" data-score="${relation.score}">${relation.label}</span>`;

function announce(message) {
  byId('announcement').textContent = message;
}

function focusPanel(id) {
  byId(id).focus({preventScroll:true});
  byId(id).scrollIntoView({block:narrow.matches ? 'start' : 'nearest'});
}

function renderRegions() {
  byId('day').textContent = 'اليوم ' + n(state.day);
  byId('regions').innerHTML = Object.entries(regions).map(([id, region]) => `
    <button type="button" class="region" data-region="${id}" aria-pressed="${view.region === id}">
      <span><strong>${region.name}</strong><small>${region.place}</small></span>
      <span class="standing">${standing(state,id)}</span>
    </button>`).join('');
}

function renderPeople() {
  byId('people').innerHTML = people.filter(person => person.region === view.region).map(person => `
    <button type="button" class="person-tile" data-person="${person.id}" aria-pressed="${view.person === person.id}">
      ${image(person.id,36)}<span><strong>${person.name}</strong><small>${person.role}</small></span>
      ${badge(encounter(state,person.id))}
    </button>`).join('');
  const {wanted, notes} = state.regions[view.region];
  const distant = notes.find(note => note.kind === 'law' && note.origin !== view.region);
  const localStatus = wanted ? 'مطلوب للمراجعة هنا · منذ اليوم ' + n(wanted.day) : 'لا يوجد تعميم محلي بحقك';
  let detail = 'يصدر التعميم في المنطقة التي سجّلت المخالفة.';
  if (wanted) detail = 'مكافأة ' + n(wanted.reward) + ' نحاسية لمن يدلّ عليك. الجهة المعلنة ' + wanted.contact + '.';
  else if (distant) detail = 'بلغنا خبر المخالفة من ' + regions[distant.origin].name + '، وتعميمها صادر هناك.';
  byId('wanted').innerHTML = `<aside class="notice ${wanted ? 'posted' : ''}" data-posted="${Boolean(wanted)}">
    ${image('bounty',30)}<div><strong>${localStatus}</strong><p>${detail}</p></div></aside>`;
}

function renderConversation() {
  const person = personById.get(view.person);
  const relation = encounter(state,person.id);
  let trade = '';
  if (person.price) {
    const offered = relation.price === null ? 'يمتنع عن البيع لك.' :
      `${person.goods} · <b id="price">${n(relation.price)}</b> نحاس`;
    const normal = relation.price !== null && relation.price !== person.price ?
      `<small>السعر المعتاد ${n(person.price)} نحاس</small>` : '';
    trade = `<div><dt>عرض البيع</dt><dd id="trade-offer">${offered}${normal}</dd></div>`;
  }
  byId('person').innerHTML = `<div class="profile">${image(person.id,80)}<div>
      <h2 id="person-name">${person.name} · ${person.role}</h2><small>${person.trait}</small>
      ${badge(relation)}</div></div>
    <blockquote id="speech">«${relation.speech}»</blockquote><p class="reason" id="reason">${relation.reason}</p>
    <h3>ما يعرضه عليك</h3>
    <dl class="offers">${trade}<div><dt>فرصة عمل</dt><dd id="work-offer">${relation.work}</dd></div>
      <div><dt>التعاون</dt><dd id="cooperation">${relation.cooperation}</dd></div>
    </dl>`;
}

function renderActions() {
  byId('actions').innerHTML = situations.filter(situation => situation.region === view.region).map(situation => {
    const done = state.acted.has(situation.id);
    return `<button type="button" class="action" data-action="${situation.id}" data-kind="${situation.kind}" ${done ? 'disabled' : ''}>
      ${image(kindIcon[situation.kind],36)}<span><strong>${situation.title}</strong>
      <small>${situation.summary}</small>${done ? '<span class="done">تمّت التجربة</span>' : ''}</span>
    </button>`;
  }).join('');
}

function renderBoard() {
  const notes = state.regions[view.region].notes;
  byId('board-place').textContent = regions[view.region].name;
  byId('reports').innerHTML = notes.map((note,index) => `<button type="button" class="report" data-report="${index}"
    aria-pressed="${view.report === index}">${note.title}
    <small>اليوم ${n(note.day)} · ${note.source} · ${regions[note.origin].name}</small></button>`
  ).join('') || '<p class="no-news">لم تُعلّق أخبار عنك هنا بعد.</p>';
  const note = notes[view.report];
  byId('responses').innerHTML = note ? `<h3 id="responses-title">${note.source}</h3>
    <p>${note.text}</p><ul class="reactions">${note.responses.map(response => {
      const person = personById.get(response.id);
      const label = response.before === response.after ? 'بقيت العلاقة عند ' + response.after :
        response.before + '، ثم ' + response.after;
      return `<li><button type="button" data-meet="${response.id}">
        <strong>${person.name} · ${label}</strong><small>${response.reason}</small>
      </button></li>`;
    }).join('')}</ul>` : '<h3 id="responses-title">ردود أهل المنطقة</h3><p>ستظهر الشهادات وردود الفعل عندما يحدث موقف أو يصل خبر.</p>';
}

function render() {
  renderRegions();
  renderPeople();
  renderConversation();
  renderActions();
  renderBoard();
}

byId('regions').addEventListener('click', event => {
  const id = event.target.closest('[data-region]')?.dataset.region;
  if (!id) return;
  view = {region:id, person:people.find(person => person.region === id).id, report:0};
  render();
  byId('regions').querySelector(`[data-region="${id}"]`).focus({preventScroll:true});
  announce('أنت الآن في ' + regions[id].name + '.');
});

byId('people').addEventListener('click', event => {
  const id = event.target.closest('[data-person]')?.dataset.person;
  if (!id) return;
  view.person = id;
  renderPeople();
  renderConversation();
  if (narrow.matches) focusPanel('conversation');
  else byId('people').querySelector(`[data-person="${id}"]`).focus({preventScroll:true});
});

byId('actions').addEventListener('click', event => {
  const id = event.target.closest('[data-action]')?.dataset.action;
  if (!id) return;
  const note = act(state,view.region,id);
  if (!note) return;
  view.report = 0;
  render();
  announce('وقع الموقف. تظهر ردود أهل ' + regions[view.region].name + ' عند الخبر.');
  focusPanel('responses');
});

byId('reports').addEventListener('click', event => {
  const index = event.target.closest('[data-report]')?.dataset.report;
  if (index === undefined) return;
  view.report = Number(index);
  renderBoard();
  byId('reports').querySelector(`[data-report="${index}"]`).focus({preventScroll:true});
});

byId('responses').addEventListener('click', event => {
  const id = event.target.closest('[data-meet]')?.dataset.meet;
  if (!id) return;
  view.person = id;
  renderPeople();
  renderConversation();
  focusPanel('conversation');
});

byId('next-day').addEventListener('click', () => {
  const visits = advanceDay(state);
  const count = visits.filter(visit => visit.destination === view.region).length;
  if (count) view.report = 0;
  render();
  announce(count ? 'وصلت أخبار إلى ' + regions[view.region].name + ' هذا اليوم.' :
    'تقدّم اليوم. لم يصل خبر جديد هنا.');
});

byId('back').addEventListener('click', () => {
  const node = byId('people').querySelector(`[data-person="${view.person}"]`);
  node.focus({preventScroll:true});
  node.scrollIntoView({block:'center'});
});

byId('reset').addEventListener('click', () => {
  state = newSample();
  view = initialView();
  render();
  announce('عادت الشخصيات والأخبار والتعاميم إلى بداية المشهد.');
});

render();
