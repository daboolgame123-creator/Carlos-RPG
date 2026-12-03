// Render public quotes only. The engine remains the authority for every transfer.
const names = {
  food:'طعام', bread:'خبز', grain:'قمح', wood:'خشب', water:'ماء', seed:'بذور',
  plank:'ألواح', iron:'حديد', iron_ore:'خام حديد', charcoal:'فحم',
  herbs:'أعشاب', leather:'جلود', coin_copper:'نحاسية',
  iron_fitting:'مشغولة حديدية',iron_ore_reserve:'احتياطي خام الحديد',standing_timber:'أشجار قائمة',pickaxe:'معول تعدين',anvil:'سندان',kiln_tool:'أداة فرن الفحم',axe:'فأس',
};
const icons = {
  food:'bread', bread:'bread', grain:'wheat', seed:'wheat', wood:'wood', plank:'wood',
  iron:'iron', iron_ore:'iron', herbs:'herbs', leather:'leather',
};
const blocked = new Set(['coin_copper','labor_units','investigation_attempts','regrowth_reserve','wild_food']);
const errors = {
  not_local:'انتظر وصولك المؤكد إلى الموقع قبل المعاملة.',
  busy:'انتظر انتهاء النشاط الحالي قبل المعاملة.',
  offer_unavailable:'العرض لم يعد متاحًا هنا. راجع عروض السوق الحالية.',
  sold_out:'اكتمل بيع هذا العرض.',
  price_changed:'السعر المرسل لا يطابق العرض الحالي. راجع السعر قبل الشراء.',
  insufficient_stock:'الكمية المطلوبة تفوق المتاح في العرض.',
  insufficient_copper:'رصيد النحاس المتاح لا يكفي للشراء.',
  insufficient_owned:'الكمية المطلوبة تفوق مخزونك المتاح للعرض. ألغِ عرضًا قائمًا لتحرير كميته.',
  not_sellable:'هذا المورد غير قابل للبيع.',
  cannot_withdraw:'لا يمكنك إلغاء هذا العرض. تحقق أنه عرضك وما زال مفتوحًا في موقعك.',
  rejected:'رفض المحرك المعاملة. راجع شروط العرض وحضور البائع ورصيدك.',
};

export const itemName = resource => Object.hasOwn(names,resource) ? names[resource] : 'مادة مملوكة';
export const htmlText = value => String(value).replace(/[&<>"']/g, character => (
  {'&':'&amp;', '<':'&lt;', '>':'&gt;', '"':'&quot;', "'":'&#39;'}[character]
));
export const marketError = code => Object.hasOwn(errors,code) ? errors[code] : null;
const amount = value => Number.isSafeInteger(value) ? String(value) : 'غير معلوم';
const image = id => `<img src="/market-art/${id}.png" width="32" height="32" alt="">`;
export const itemIcon = resource => image(Object.hasOwn(icons,resource) ? icons[resource] : 'kit');
export const buyLimit = (offer, coins) => Math.max(0, Math.min(
  offer.available, Math.floor((coins ?? 0) / offer.unit_price), 1000
));
export const sellableStock = balances => Object.entries(balances).filter(
  ([resource,quantity]) => !blocked.has(resource) && Number.isSafeInteger(quantity) && quantity > 0
);
export function availableStock(economy) {
  return Object.fromEntries(Object.entries(economy.balances).map(
    ([resource, quantity]) => [resource,economy.sale_stock?.[resource]?.available??quantity]
  ));
}

export const copperOffers = economy => economy.offers.filter(offer => offer.payment_resource === 'coin_copper');

function sellers(scene) {
  const economy = scene.economy;
  const quotes = copperOffers(economy);
  const unavailable = economy.unavailable_offers ?? [];
  const byId = new Map(scene.people.map(person => [person.id, person]));
  const ids = new Set([...quotes, ...unavailable].map(offer => offer.seller_id));
  return [...ids].map(id => {
    const person = byId.get(id);
    return {
      id, name:person?.name ?? 'بائع محلي', profession:person?.profession ?? 'عرض معلن في الموقع',
      offers:quotes.filter(offer => offer.seller_id === id),
      unavailable:unavailable.filter(offer => offer.seller_id === id),
    };
  });
}

export function marketSignature(tab, scene) {
  const e = scene.economy;
  return JSON.stringify([tab,scene.location_id,scene.location_name,
    tradeBlocked(scene),e.balances,e.sale_stock,tab === 'buy' ? sellers(scene) : [e.sales,e.sale_receipts]]);
}

export function tradeBlocked(scene) {
  if (scene.player_travel || scene.economy.can_interact === false) return marketError('not_local');
  if (scene.economy.activity) return marketError('busy');
  return '';
}

function stockMarkup({balances,sale_stock}) {
  const owned = Object.entries(balances).filter(([key,value]) => key !== 'coin_copper' && value > 0);
  return `<aside class="market-pouch"><h3>حقيبتك</h3>
    <p class="market-coins">رصيدك <strong>${amount(balances.coin_copper)} نحاسية</strong></p>
    <ul>${owned.map(([resource,quantity]) => {
      const stock=sale_stock?.[resource];
      return `<li>${itemIcon(resource)}<span>${itemName(resource)}<br>
        <small>متاح ${amount(stock?.available??quantity)} · معروض ${amount(stock?.listed??0)}</small>
      </span><b>${amount(quantity)}</b></li>`;
    }).join('')}</ul>
    ${owned.length ? '' : '<p class="market-muted">لا مواد في الحقيبة حاليًا.</p>'}</aside>`;
}

function quantityMarkup({field,label,max,disabled}) {
  return `<label>الكمية<span class="market-quantity">
    <button type="button" data-market-step="-1" aria-label="تقليل الكمية" disabled>−</button>
    <input aria-label="${label}" data-field="${field}" name="quantity" type="number" min="1" max="${max}" value="1" required${disabled}>
    <button type="button" data-market-step="1" aria-label="زيادة الكمية"${disabled}>+</button>
    <button type="button" data-market-step="max"${disabled}>الأقصى</button>
  </span></label>`;
}

function buyMarkup(scene, reason) {
  const {economy:e} = scene;
  const disabled = reason ? ' disabled' : '';
  const groups = sellers(scene);
  if (!groups.length) return `<div class="market-empty">${image('shop')}
    <p>${reason || 'لا توجد عروض شراء محلية بالنحاس الآن.'}</p></div>`;
  return groups.map(seller => `<section class="market-stall">
    <div class="market-vendor">${image(seller.id === 'salma' ? 'salma' : 'shop')}
      <div><h3>${htmlText(seller.name)}</h3><small>${htmlText(seller.profession)}</small></div>
    </div>
    <div class="market-list">${seller.offers.map(offer => {
      const resource = itemName(offer.resource);
      const limit = buyLimit(offer,e.balances.coin_copper);
      return `<article class="market-item" data-quote="${htmlText(offer.offer_id)}">
        <div class="market-item-title">${itemIcon(offer.resource)}<div><strong>${resource}</strong>
          <span>متاح ${offer.available} · ${offer.unit_price} نحاسية للوحدة</span></div></div>
        <form data-action="buy" data-limit="${limit}">
          <input type="hidden" name="offer_id" value="${htmlText(offer.offer_id)}">
          <input type="hidden" name="unit_price" value="${offer.unit_price}">
          ${quantityMarkup({field:'buy-' + htmlText(offer.offer_id),label:'كمية شراء ' + resource,max:Math.max(1,limit),disabled:disabled || (limit ? '' : ' disabled')})}
          <div class="market-confirm"><output data-market-total></output><button type="submit" class="primary"${disabled || (limit ? '' : ' disabled')}>شراء</button></div>
          ${!limit && !reason ? '<p class="market-muted">رصيدك لا يكفي لشراء وحدة.</p>' : ''}
        </form></article>`;
    }).join('')}${seller.unavailable.map(offer => `<article class="market-item market-empty">
        <div class="market-item-title">${itemIcon(offer.resource)}<div><strong>${itemName(offer.resource)}</strong>
          <span>${offer.reason === 'sold_out' ? 'نفد العرض · بيعت كميته بالكامل' : 'لا كمية متاحة من هذا العرض'}</span></div></div>
      </article>`).join('')}</div></section>`).join('');
}

function sellMarkup(scene, reason) {
  const e = scene.economy;
  const available = availableStock(e);
  const stock = sellableStock(e.balances).map(([id]) => [id,available[id]]);
  const disabled = reason ? ' disabled' : '';
  const form = stock.length ? `<form class="market-sale" data-action="sell">
    <label>السلعة<select data-field="sell-resource" name="resource"${disabled}>${stock.map(([id,quantity]) =>
      `<option value="${htmlText(id)}" data-available="${quantity}">${itemName(id)} · متاح ${quantity}</option>`).join('')}</select></label>
    ${quantityMarkup({field:'sell-quantity',label:'كمية البيع',max:Math.max(1,Math.min(stock[0][1],1000)),disabled})}
    <label>سعر الوحدة بالنحاس<input data-field="sell-price" aria-label="سعر البيع" name="unit_price" type="number" min="1" max="1000" value="1" required${disabled}></label>
    <div class="market-confirm"><output data-market-total></output><button type="submit" class="primary"${disabled}>نشر عرض البيع</button></div>
  </form>` : '<p class="market-muted">لا توجد مواد غير محجوزة للعرض حاليًا.</p>';
  return `<h3>اعرض سلعة في ${htmlText(scene.location_name)}</h3>
    <p class="market-muted">يحجز النشر الكمية من المتاح. يصل الثمن عند البيع الفعلي وتعود الكمية غير المبيعة إلى المتاح عند الإلغاء.</p>
    ${form}<div class="market-list market-receipts">
      ${e.sales.map(offer => `<article class="market-item"><div class="market-item-title">
        ${itemIcon(offer.resource)}<div><strong>${itemName(offer.resource)}</strong>
        <span>${offer.status === 'filled' ? 'بيع مكتمل' : offer.status === 'closed' ? 'عرض ملغى' :
          `معروض ${offer.remaining} من ${offer.quantity}`} · ${offer.unit_price} نحاسية للوحدة</span></div></div>
        ${offer.status === 'open' && offer.site_id === scene.location_id ?
          `<button type="button" data-economy-action="withdraw" data-offer="${htmlText(offer.offer_id)}"${disabled}>إلغاء العرض</button>` : ''}
      </article>`).join('')}
      ${e.sale_receipts.map(trade => `<article class="market-item market-paid"><div class="market-item-title">
        ${itemIcon(trade.resource)}<div><strong>بيع فعلي: ${trade.quantity} ${itemName(trade.resource)}</strong>
        <span>قُبض ${trade.total_paid} نحاسية</span></div></div></article>`).join('')}
    </div>`;
}

export function marketMarkup(tab, scene) {
  const reason = tradeBlocked(scene);
  return `<div class="market-board"><div class="market-banner"><div><small>${htmlText(scene.location_name)}</small>
    <h3>${tab === 'buy' ? 'بضائع الموقع' : 'عروض حقيبتك'}</h3></div>${image('shop')}</div>
    <div class="market-layout"><div class="market-main">${reason ? `<p class="market-muted">${reason}</p>` : ''}
      ${tab === 'buy' ? buyMarkup(scene,reason) : sellMarkup(scene,reason)}</div>${stockMarkup(scene.economy)}</div>
  </div>`;
}

// Field state is kept independently of the periodic scene signature.
export function syncMarketForm(form, disabled = false) {
  const buy = form.dataset.action === 'buy';
  const quantity = form.elements.quantity;
  const unit = Number(form.elements.unit_price.value);
  const limit = buy ? Number(form.dataset.limit) : Math.min(1000,Number(form.elements.resource.selectedOptions[0]?.dataset.available ?? 0));
  const count = Number(quantity.value);
  const valid = validMarketTerms(count,unit,limit);
  quantity.max = Math.max(1,limit);
  form.querySelector('[type=submit]').disabled = disabled || !valid;
  for (const button of form.querySelectorAll('[data-market-step]')) {
    const step = button.dataset.marketStep;
    button.disabled = disabled || !limit || (step === '-1' ? count <= 1 : step === '1' ? count >= limit : false);
  }
  form.querySelector('[data-market-total]').textContent = valid ?
    (buy ? 'الإجمالي ' : 'قيمة العرض ') + count * unit + ' نحاسية' : 'الكمية المتاحة ' + limit;
  return limit;
}

export function validMarketTerms(count, unit, limit) {
  return Number.isSafeInteger(count) && count >= 1 && count <= limit &&
    Number.isSafeInteger(unit) && unit >= 1 && unit <= 1000;
}
