import {availableStock, htmlText as esc, itemIcon, itemName} from './market.mjs';

const roles = {baker:'خباز', farmer:'مزارع', carpenter:'نجار', woodcutter:'حطاب', blacksmith:'حداد', miner:'عامل منجم'};
const stock = value => Number.isSafeInteger(value) ? value : 'غير معلوم';
const name = resource => ({food:'خبز', oven:'فرن', sickle:'منجل', hoe:'معول'})[resource] ?? itemName(resource);
const reasons = {
  inputs:'بعض المواد ناقصة أو كميتها غير معلومة.',
  tool:'أداة العمل غير متاحة حاليًا.',
  output:'لا يمكن إيداع الناتج في مخزون الورشة الآن.',
  wage:'رصيد الورشة لا يكفي لدفع الأجر.',
};
const art = (id,size) => `<img src="/workshop-art/${id}.png" width="${size}" height="${size}" alt="">`;

export function workProgress(start,due,time){
  return {remaining:Math.max(0,due-time), elapsed:Math.max(0,Math.min(due-start,time-start))};
}

function recipeMarkup(contract, blocked, balances={}){
  const materials = contract.inputs.map(input =>
    `<li>${itemIcon(input.resource)}<div><strong>${esc(name(input.resource))}</strong>
      <span>مطلوب ${input.required} · في الورشة ${stock(input.available)}</span>
      ${input.missing > 0 ? `<span class="workshop-missing">ناقص ${input.missing}</span>` : ''}</div>${input.missing>0&&(balances[input.resource]??0)>0?`<button data-economy-action="deposit" data-recipe="${esc(contract.recipe_id)}" data-resource="${esc(input.resource)}" data-quantity="${Math.min(input.missing,balances[input.resource])}"${blocked?' disabled':''}>أودع من حقيبتك</button>`:''}</li>`
  ).join('');
  const tool = contract.tool;
  const output = contract.output;
  const title = `${roles[contract.role] ?? 'عمل مهني'} · ${name(output.resource)}`;
  return `<section class="workshop-card" aria-label="${esc(title)}">
    <h4>${esc(title)}</h4><p>${contract.duration_seconds} ثانية عمل · الأجر المتفق عليه ${contract.wage_coin} نحاسية</p>
    <ul class="workshop-materials">${materials}
      <li>${itemIcon(tool.resource)}<div><strong>${esc(name(tool.resource))}</strong>
      <span>في الورشة ${stock(tool.available)} · محجوز ${tool.reserved}</span></div></li>
      <li>${itemIcon(output.resource)}<div><strong>الناتج · ${output.quantity} ${esc(name(output.resource))}</strong>
      <span>يُودع في مخزون الورشة · المخزون الحالي ${stock(output.in_stock)}</span></div></li>
    </ul>
    ${contract.blockers.map(code => `<p class="workshop-missing">${reasons[code]}</p>`).join('')}
    <button data-economy-action="work" data-recipe="${esc(contract.recipe_id)}"${blocked || contract.blockers.length ? ' disabled' : ''}>ابدأ العمل</button>
  </section>`;
}

function jobMarkup(job,time){
  const running = job.status === 'running';
  const {remaining,elapsed} = workProgress(job.start,job.due,time);
  const tracking = running ? `data-work-start="${job.start}" data-work-due="${job.due}"` : '';
  const title = running ? `تعمل الآن · متبقٍ ${remaining}ث` : 'عمل مكتمل';
  const wage = job.wage_paid !== null ? `أجر مدفوع فعليًا: ${job.wage_paid} نحاسية` :
    running ? 'يُسجل الأجر بعد اكتمال العمل' : 'لم يُسجل دفع الأجر بعد';
  const result = job.result ? `<span>أُضيف إلى الورشة ${job.result.quantity} ${esc(name(job.result.resource))}</span>` : '';
  return `<article class="${job.wage_paid !== null ? 'paid' : ''}" ${tracking}><div><strong>${title}</strong><span>${wage}</span>${result}</div>
    ${running ? `<progress aria-label="تقدم العمل" max="${job.due-job.start}" value="${elapsed}"></progress>` : ''}</article>`;
}

export function workshopMarkup(scene, blocked, submitting){
  const {contracts,jobs} = scene.economy;
  const balances=availableStock(scene.economy);
  return `<div class="workshop-board">
    <div class="workshop-banner">${art('anvil',48)}<div><h3>ورشة عين الصفا</h3><p>${esc(scene.location_name)} · عقود العمل</p></div></div>
    ${blocked ? `<p class="economy-hint">${esc(blocked)}</p>` : ''}
    ${contracts.map(contract => recipeMarkup(contract,blocked || submitting,balances)).join('')}
    ${contracts.length ? '' : '<p class="empty-state">لا عقد عمل متاح لك هنا. ابحث في المخبز أو المنجم أو الحدادة أو ساحة الحطابين.</p>'}
    ${jobs.length ? `<h4>سجل عملك</h4><div class="economy-list">${[...jobs].reverse().map(job => jobMarkup(job,scene.time_seconds)).join('')}</div>` : ''}
    ${scene.simulation?.paused && jobs.some(job=>job.status==='running') ? '<p class="economy-hint">الزمن متوقف. استأنفه من لوحة القرية لإكمال العمل.</p>' : ''}
  </div>`;
}
