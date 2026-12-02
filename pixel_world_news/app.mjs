import {lastDay, noticeById, opportunityOpen, regions, relatedNotices, shownNotices, types} from './news.mjs';

const byId = id => document.getElementById(id);
const n = new Intl.NumberFormat('ar-IQ').format;
const narrow = matchMedia('(max-width: 760px)');
const icon = (type, size) => `<img src="assets/${type}.png" alt="" width="${size}" height="${size}">`;
const initialView = () => ({day:1, region:'all', type:'all', selected:'wolves'});
let view = initialView();

byId('region').innerHTML = '<option value="all">كل المناطق</option>' +
  Object.entries(regions).map(([id, name]) => `<option value="${id}">${name}</option>`).join('');
byId('type').innerHTML = '<option value="all">كل الأنواع</option>' +
  Object.entries(types).map(([id, type]) => `<option value="${id}">${type.name}</option>`).join('');

function announce(message) {
  byId('announcement').textContent = message;
}

function focusReading(scroll) {
  byId('details').focus({preventScroll:true});
  if (scroll) byId('details').scrollIntoView({block:'start'});
}

function renderLetters(list) {
  const focused = document.activeElement?.dataset.notice;
  byId('empty').hidden = list.length !== 0;
  byId('letters').innerHTML = list.map(notice => {
    const open = opportunityOpen(notice, view.day);
    return `<button type="button" class="letter" data-notice="${notice.id}" aria-pressed="${view.selected === notice.id}">
      <span class="letter-top">${icon(notice.type,32)}<span class="letter-type">${types[notice.type].label}</span></span>
      <strong>${notice.title}</strong><span class="brief">${notice.brief}</span>
      <span class="letter-foot"><span>${notice.place} · اليوم ${n(notice.day)}</span>
        ${open ? '' : '<span class="closed">إعلان سابق</span>'}
      </span>
    </button>`;
  }).join('');
  if (focused) byId('letters').querySelector(`[data-notice="${focused}"]`)?.focus({preventScroll:true});
}

function renderReading() {
  const notice = noticeById.get(view.selected);
  byId('back').hidden = !notice;
  if (!notice) {
    byId('reading').innerHTML = '<h2 id="notice-title">قراءة الإعلان</h2><p class="metadata">تظهر تفاصيل الخبر هنا عند اختياره من اللوحة.</p>';
    return;
  }
  const open = opportunityOpen(notice, view.day);
  const related = relatedNotices(view.day, notice.id);
  byId('reading').innerHTML = `<div class="reading-heading">${icon(notice.type,48)}
     <div><small>${types[notice.type].label}</small><h2 id="notice-title">${notice.title}</h2></div></div>
    <p class="metadata">${regions[notice.region]} · ${notice.place} · اليوم ${n(notice.day)}</p>
    <section class="opportunity" data-open="${open}" aria-labelledby="action-title">
      <h3 id="action-title">${open ? 'ماذا يمكنك أن تفعل؟' : 'انتهت مدة الإعلان'}</h3>
      <p>${open ? notice.action : 'كان الإعلان متاحًا حتى نهاية اليوم ' + n(notice.until) + '. راجع الأخبار المرتبطة لمعرفة ما حدث بعده.'}</p>
    </section>
    <dl class="facts">
      <div><dt>السبب</dt><dd>${notice.cause}</dd></div>
      <div><dt>النتيجة وقت النشر</dt><dd>${notice.result}</dd></div>
    </dl>
    ${related.length ? `<section class="related" aria-labelledby="related-title">
      <h3 id="related-title">أخبار مرتبطة</h3><ul>
      ${related.map(entry => `<li><button type="button" data-related="${entry.id}">
        ${entry.title}<small>${regions[entry.region]} · اليوم ${n(entry.day)}</small></button></li>`).join('')}
      </ul></section>` : ''}`;
}

function render() {
  const list = shownNotices(view.day, view.region, view.type);
  if (!list.some(notice => notice.id === view.selected)) view.selected = list[0]?.id;
  byId('day').textContent = 'اليوم ' + n(view.day) + ' من ' + n(lastDay);
  byId('next-day').disabled = view.day === lastDay;
  byId('next-day').textContent = view.day === lastDay ? 'آخر يوم في المشهد' : 'اليوم التالي';
  byId('region').value = view.region;
  byId('type').value = view.type;
  renderLetters(list);
  renderReading();
}

byId('letters').addEventListener('click', event => {
  const card = event.target.closest('[data-notice]');
  if (!card) return;
  view.selected = card.dataset.notice;
  render();
  if (narrow.matches) focusReading(true);
});

byId('reading').addEventListener('click', event => {
  const button = event.target.closest('[data-related]');
  if (!button) return;
  const next = noticeById.get(button.dataset.related);
  if (!next || next.day > view.day) return;
  // Relax only the filters that would hide the selected article.
  if (view.region !== next.region) view.region = 'all';
  if (view.type !== next.type) view.type = 'all';
  view.selected = next.id;
  render();
  announce('فُتح الخبر المرتبط «' + next.title + '».');
  focusReading(narrow.matches);
});

for (const field of ['region','type']) {
  byId(field).addEventListener('change', event => {
    view[field] = event.target.value;
    const count = shownNotices(view.day, view.region, view.type).length;
    render();
    announce(count ? 'عدد الإعلانات المطابقة ' + n(count) + '.' : 'لا إعلانات مطابقة.');
  });
}

byId('next-day').addEventListener('click', () => {
  if (view.day >= lastDay) return;
  view.day += 1;
  const newNotices = shownNotices(view.day, view.region, view.type).filter(notice => notice.day === view.day);
  if (newNotices.length) view.selected = newNotices[0].id;
  render();
  announce(newNotices.length ? 'تقدّم الزمن. ظهرت إعلانات جديدة مطابقة: ' + n(newNotices.length) + '.' :
    'تقدّم الزمن. لا إعلانات جديدة تطابق التصفية.');
});

byId('back').addEventListener('click', () => {
  const card = byId('letters').querySelector(`[data-notice="${view.selected}"]`);
  if (card) {
    card.focus({preventScroll:true});
    card.scrollIntoView({block:'center'});
  }
});

byId('reset').addEventListener('click', () => {
  view = initialView();
  render();
  announce('عادت اللوحة إلى اليوم الأول.');
});

render();
