import {dismantle, finishCraft, materials, maxMastery, newSample, practice, preview, qualityNames, recipeById, recipes, salvageYield, startCraft} from './crafting.mjs';

const byId = id => document.getElementById(id);
const n = new Intl.NumberFormat('ar-IQ', {maximumFractionDigits:1, useGrouping:false}).format;
const narrow = matchMedia('(max-width: 680px)');
const image = (id, size) => `<img src="assets/${id}.png" alt="" width="${size}" height="${size}">`;
const seconds = milliseconds => n(milliseconds / 1000) + ' ث';
const dialog = byId('salvage');
let state = newSample();
let selected = 'sword';
let grade = 'standard';
let interval = null;
let salvageId = null;

byId('recipes').innerHTML = recipes.map(recipe =>
  `<button type="button" class="recipe" data-recipe="${recipe.id}">
    ${image(recipe.icon, 36)}<span><strong>${recipe.name}</strong><small>${recipe.group} · إتقان ${n(recipe.level)} · ${seconds(recipe.duration)}</small></span>
  </button>`
).join('');

function announce(message) {
  byId('feedback').textContent = message;
}

function renderSupplies() {
  byId('stock').innerHTML = Object.entries(materials).map(([id, material]) =>
    `<li data-stock="${id}">${image(material.icon, 24)}<span>${material.name}</span><b>${n(state.stock[id])}</b></li>`
  ).join('');
  byId('inventory').innerHTML = state.items.map(item => {
    const recipe = recipeById.get(item.recipeId);
    return `<li><button type="button" data-item="${item.id}" ${state.job ? 'disabled' : ''}>
      ${image(recipe.icon, 36)}<span><strong>${recipe.name}</strong>
      <small>${qualityNames[item.quality]} · متانة ${n(item.durability)}٪</small>
      <small>${recipe.stat} ${n(item.value)}</small></span>
      <span class="dismantle">تفكيك</span></button></li>`;
  }).join('') || '<li class="hint">لا توجد قطع للتفكيك.</li>';
}

function renderDetails() {
  const recipe = recipeById.get(selected);
  const planned = preview(state, selected, grade);
  byId('output').innerHTML = `<div class="piece">${image(recipe.icon, 72)}
    <div><small>معاينة ${recipe.group}</small><h2 id="item-title">${recipe.name}</h2><p>${recipe.detail}</p></div>
  </div>
  <dl class="stats" aria-label="خصائص القطعة الناتجة">
    <div><dt>الجودة المتوقعة</dt><dd id="quality">${qualityNames[planned.quality]}</dd></div>
    <div><dt>${recipe.stat}</dt><dd id="item-stat">${n(planned.value)}</dd></div>
    <div><dt>المتانة عند الصنع</dt><dd>${n(planned.durability)}٪</dd></div>
  </dl>`;
  byId('standard-name').textContent = materials[recipe.refined[0]].name;
  byId('refined-name').textContent = materials[recipe.refined[1]].name;
  byId('quality-hint').textContent = 'ترتفع الجودة درجة بالمادة المحسّنة، ودرجة أخرى عند إتقان ' + n(planned.masteryForQuality) + '.';
  for (const option of document.querySelectorAll('input[name="grade"]')) option.checked = option.value === grade;
  const requirement = byId('requirement');
  requirement.textContent = 'الإتقان المطلوب ' + n(recipe.level) + ' · الحالي ' + n(state.mastery);
  requirement.classList.toggle('bad', !planned.skillMet);
  byId('ingredients').innerHTML = planned.ingredients.map(({material,count,available,missing}) => `<tr data-material="${material}">
    <th scope="row"><span class="material-name">${image(materials[material].icon,24)}${materials[material].name}</span></th>
    <td>${n(count)}</td><td>${n(available)}</td><td class="${missing ? 'bad' : ''}">${n(missing)}</td>
  </tr>`).join('');
  byId('craft').disabled = !planned.ready;
  byId('craft').textContent = 'ابدأ الصناعة · ' + seconds(recipe.duration);
  let note = 'تُصرف المواد عند بدء الصناعة.';
  if (state.job) note = 'أكمل العمل الجاري قبل بدء وصفة أخرى.';
  else if (!planned.skillMet) note = 'ارفع إتقان الصناعة لتتمكن من بدء هذه الوصفة.';
  else if (!planned.ready) note = 'أكمل المواد الناقصة أو اختر درجة أخرى.';
  byId('hint').textContent = note;
}

function render() {
  byId('mastery').textContent = n(state.mastery) + ' من ' + n(maxMastery);
  byId('practice').disabled = Boolean(state.job) || state.mastery >= maxMastery;
  for (const button of byId('recipes').children) {
    button.setAttribute('aria-pressed', button.dataset.recipe === selected);
    button.querySelector('small').classList.toggle('bad', state.mastery < recipeById.get(button.dataset.recipe).level);
  }
  renderSupplies();
  renderDetails();
}

function stopClock() {
  window.clearInterval(interval);
  interval = null;
}

function updateJob() {
  const job = state.job;
  if (!job) return;
  const now = performance.now();
  const recipe = recipeById.get(job.recipeId);
  const item = finishCraft(state, now);
  byId('progress').value = item ? 100 : Math.min(99, Math.floor(100 * (now - job.start) / (job.due - job.start)));
  if (item) {
    stopClock();
    byId('activity').classList.remove('running');
    byId('job-name').textContent = 'اكتمل صنع ' + recipe.name;
    byId('job-time').textContent = '١٠٠٪';
    render();
    announce('أُضيفت القطعة إلى معداتك. الجودة ' + qualityNames[item.quality] + '.');
    return;
  }
  byId('job-name').textContent = 'صناعة ' + recipe.name;
  byId('job-time').textContent = seconds(Math.ceil((job.due - now) / 100) * 100) + ' متبقية';
}

byId('recipes').addEventListener('click', event => {
  const recipe = event.target.closest('[data-recipe]');
  if (!recipe) return;
  if (selected !== recipe.dataset.recipe) grade = 'standard';
  selected = recipe.dataset.recipe;
  render();
  if (narrow.matches) {
    byId('details').focus({preventScroll:true});
    byId('details').scrollIntoView({block:'start'});
  }
});

for (const option of document.querySelectorAll('input[name="grade"]')) {
  option.addEventListener('change', () => {
    grade = option.value;
    renderDetails();
  });
}

byId('practice').addEventListener('click', () => {
  if (!practice(state)) return;
  render();
  announce('بلغ إتقان الصناعة ' + n(state.mastery) + '.');
});

byId('craft').addEventListener('click', () => {
  if (!startCraft(state, selected, grade, performance.now())) return;
  byId('activity').hidden = false;
  byId('activity').classList.add('running');
  render();
  announce('بدأ العمل وصُرفت مواد الوصفة.');
  byId('details').focus({preventScroll:true});
  updateJob();
  interval = window.setInterval(updateJob, 100);
});

byId('inventory').addEventListener('click', event => {
  const button = event.target.closest('[data-item]');
  if (!button) return;
  const item = state.items.find(record => record.id === Number(button.dataset.item));
  if (!item || state.job) return;
  salvageId = item.id;
  byId('salvage-item').textContent = recipeById.get(item.recipeId).name + ' · جودة ' + qualityNames[item.quality];
  byId('recovered').innerHTML = Object.entries(salvageYield(item)).map(([id,count]) => `<li data-recovery="${id}">
    ${image(materials[id].icon, 24)}${materials[id].name} · ${n(count)}</li>`).join('');
  dialog.showModal();
});

byId('confirm-salvage').addEventListener('click', () => {
  const returned = dismantle(state, salvageId);
  if (!returned) return;
  dialog.close();
  renderSupplies();
  renderDetails();
  byId('owned-title').focus({preventScroll:true});
  announce('تم التفكيك. أُضيفت المواد المستعادة إلى مخزونك.');
});

dialog.addEventListener('close', () => { salvageId = null; });
byId('back').addEventListener('click', () => {
  const node = byId('recipes').querySelector(`[data-recipe="${selected}"]`);
  node.focus({preventScroll:true});
  node.scrollIntoView({block:'center'});
});

byId('reset').addEventListener('click', () => {
  stopClock();
  state = newSample();
  selected = 'sword';
  grade = 'standard';
  byId('activity').hidden = true;
  byId('activity').classList.remove('running');
  render();
  announce('عادت الوصفات والإتقان والمخزون إلى الحالة الأولى.');
});

render();
