const resources={food:'طعام',bread:'خبز',grain:'قمح',wood:'خشب',water:'ماء',seed:'بذور',coin_copper:'نحاسية',plank:'ألواح',iron_ore:'خام حديد',charcoal:'فحم'};
const roles={baker:'خباز',farmer:'مزارع',carpenter:'نجار',woodcutter:'حطاب',blacksmith:'حداد',miner:'عامل منجم'};
const item=r=>resources[r]??'مادة مملوكة';
const esc=s=>String(s).replace(/[&<>"']/g,c=>({'&':'&amp;','<':'&lt;','>':'&gt;','"':'&quot;',"'":'&#39;'}[c]));
const amount=n=>Number.isSafeInteger(n)?String(n):'غير مهيأ';
export class EconomyPanel{
  constructor(onAction){
    this.dialog=document.getElementById('economy-dialog');this.content=document.getElementById('economy-content');
    this.tab='bag';this.scene=null;this.signature='';this.onAction=onAction;this.error=null;
    document.getElementById('close-economy').onclick=()=>this.dialog.close();
    for(const button of this.dialog.querySelectorAll('[data-economy-tab]'))button.onclick=()=>{this.tab=button.dataset.economyTab;this.signature='';this.render();};
    this.content.addEventListener('submit',async event=>{
      event.preventDefault();const form=event.target,action=form.dataset.action,data={};
      for(const [key,value]of new FormData(form))data[key]=['quantity','unit_price'].includes(key)?Number(value):value;
      const button=form.querySelector('button[type=submit]');button.disabled=true;
      try{await this.onAction({action,...data});}finally{button.disabled=false;}
    });
    this.content.addEventListener('click',event=>{
      const b=event.target.closest('[data-economy-action]');if(!b)return;
      const action=b.dataset.economyAction;
      if(action==='eat')this.onAction({action,resource:b.dataset.resource});
      if(action==='work')this.onAction({action,recipe_id:b.dataset.recipe});
      if(action==='withdraw')this.onAction({action,offer_id:b.dataset.offer});
      if(action==='rest')this.onAction({action});
    });
  }
  open(){if(!this.scene)return;this.signature='';this.render();this.dialog.showModal();}
  feedback(message){this.error=message;document.getElementById('economy-notice').textContent=message;}
  update(scene,connected){
    if(connected&&scene.economy?.notice!==this.scene?.economy?.notice)this.error=null;
    this.scene=connected?scene:null;
    const e=this.scene?.economy;
    document.getElementById('wallet-summary').textContent=e?`${amount(e.balances.coin_copper)} نحاسية · جوع ${amount(e.needs.hunger)} · تعب ${amount(e.needs.fatigue)}`:'الحقيبة غير متاحة حاليًا';
    if(this.dialog.open)this.render();
  }
  render(){
    const scene=this.scene,e=scene?.economy;
    document.getElementById('economy-notice').textContent=this.error??e?.notice??'المخزون والرصيد والاحتياجات من المحرك.';
    for(const b of this.dialog.querySelectorAll('[data-economy-tab]'))b.setAttribute('aria-pressed',String(b.dataset.economyTab===this.tab));
    if(!e){this.content.textContent='تعذر تحديث البيانات؛ تحقق من الاتصال قبل تنفيذ معاملة.';return;}
    const signature=JSON.stringify([this.tab,e,scene.location_id,scene.player_hp]);
    if(signature===this.signature)return;this.signature=signature;
    const values=new Map([...this.content.querySelectorAll('[data-field]')].map(i=>[i.dataset.field,i.value]));
    const focused=this.content.contains(document.activeElement)?document.activeElement.dataset.field:null;
    const scroll=this.content.scrollTop;
    const unavailable=scene.player_travel||e.activity||e.can_interact===false?' disabled':'';
    let html='';
    if(this.tab==='bag'){
      html=`<div class="economy-stats"><p>الرصيد<strong>${amount(e.balances.coin_copper)} نحاسية</strong></p><p>الصحة<strong>${amount(scene.player_hp.current)} / ${amount(scene.player_hp.max)}</strong></p><p>الجوع<strong>${amount(e.needs.hunger)} / ١٠٠</strong></p><p>التعب<strong>${amount(e.needs.fatigue)} / ١٠٠</strong></p></div><h3>المواد التي تملكها</h3><div class="economy-list">`;
      for(const [resource,quantity]of Object.entries(e.balances).filter(([r,q])=>r!=='coin_copper'&&q>0)){
        html+=`<article><div><strong>${esc(item(resource))}</strong><span>الكمية: ${quantity}</span></div>${['food','bread'].includes(resource)?`<button data-economy-action="eat" data-resource="${esc(resource)}"${unavailable}>تناول وحدة</button>`:''}</article>`;
      }
      if(!Object.entries(e.balances).some(([r,q])=>r!=='coin_copper'&&q>0))html+='<p class="empty-state">الحقيبة خالية من المواد حاليًا.</p>';
      html+=`</div><p class="economy-hint">المعدات والعقارات ليست مسجلة في هذه التجربة. التحمل المسجل: ${amount(e.vitals?.st?.current)} / ${amount(e.vitals?.st?.max)}؛ وهو منفصل عن التعب البدني.</p><button data-economy-action="rest"${unavailable}>استرح بزمن الراحة الفعلي</button>`;
    }
    if(this.tab==='buy'){
      html='<h3>عروض الموقع الفعلية</h3><div class="economy-list">';
      for(const o of e.offers){
        if(o.payment_resource!=='coin_copper')continue;
        const seller=scene.people.find(p=>p.id===o.seller_id)?.name??'بائع محلي';
        const max=Math.min(o.available,Math.floor((e.balances.coin_copper??0)/o.unit_price),1000);
        html+=`<article><div><strong>${esc(item(o.resource))} · ${esc(seller)}</strong><span>متاح ${o.available} · سعر الوحدة ${o.unit_price} نحاسية</span></div><form data-action="buy"><input type="hidden" name="offer_id" value="${esc(o.offer_id)}"><input type="hidden" name="unit_price" value="${o.unit_price}"><label>الكمية <input aria-label="كمية شراء ${esc(item(o.resource))}" data-field="buy-${esc(o.offer_id)}" name="quantity" type="number" min="1" max="${Math.max(1,max)}" value="1" required></label><button type="submit"${unavailable||max<1?' disabled':''}>شراء</button></form></article>`;
      }
      if(!e.offers.length)html+='<p class="empty-state">لا توجد عروض متاحة في موقعك الآن. قد يتغير المخزون أو حضور البائع مع تقدم الزمن.</p>';
      html+='</div>';
    }
    if(this.tab==='sell'){
      const stock=Object.entries(e.balances).filter(([r,q])=>r!=='coin_copper'&&q>0&&!['labor_units','investigation_attempts','regrowth_reserve','wild_food'].includes(r));
      html='<h3>اعرض سلعة من حقيبتك</h3><p class="economy-hint">يختار السكان الشراء وفق حاجتهم ونقدهم. عرض السلعة لا يعني قبض ثمنها.</p>';
      if(stock.length)html+=`<form class="sale-form" data-action="sell"><label>السلعة<select data-field="sell-resource" name="resource">${stock.map(([r,q])=>`<option value="${esc(r)}">${esc(item(r))} · تملك ${q}</option>`).join('')}</select></label><label>الكمية<input data-field="sell-quantity" aria-label="كمية البيع" name="quantity" type="number" min="1" max="1000" value="1" required></label><label>سعر الوحدة بالنحاس<input data-field="sell-price" aria-label="سعر البيع" name="unit_price" type="number" min="1" max="1000" value="1" required></label><button type="submit"${unavailable}>نشر عرض البيع</button></form>`;
      else html+='<p class="empty-state">لا تملك مادة قابلة للعرض حاليًا.</p>';
      html+='<div class="economy-list">';
      for(const o of e.sales)html+=`<article><div><strong>${esc(item(o.resource))}</strong><span>${o.status==='filled'?'بيع مكتمل':o.status==='closed'?'عرض ملغى':`معروض ${o.remaining} من ${o.quantity}`} · ${o.unit_price} نحاسية للوحدة</span></div>${o.status==='open'&&o.site_id===scene.location_id?`<button data-economy-action="withdraw" data-offer="${esc(o.offer_id)}"${unavailable}>إلغاء العرض</button>`:''}</article>`;
      for(const t of e.sale_receipts)html+=`<article class="paid"><strong>بيع فعلي: ${t.quantity} ${esc(item(t.resource))}</strong><span>قُبض ${t.total_paid} نحاسية</span></article>`;
      html+='</div>';
    }
    if(this.tab==='work'){
      html=`<h3>عقود العمل في ${esc(scene.location_name)}</h3><div class="economy-list">`;
      for(const c of e.contracts)html+=`<article><div><strong>${esc(roles[c.role]??'عمل مهني')}</strong><span>${c.duration_seconds} ثانية · الأجر المتفق عليه ${c.wage_coin} نحاسية</span></div><button data-economy-action="work" data-recipe="${esc(c.recipe_id)}"${unavailable}>ابدأ العمل</button></article>`;
      if(!e.contracts.length)html+='<p class="empty-state">لا عقد عمل موقعًا لك هنا. عقد الخباز متاح في المخبز.</p>';
      for(const j of [...e.jobs].reverse()){
        const remaining=Math.max(0,j.due-scene.time_seconds);
        html+=`<article class="${j.wage_paid!==null?'paid':''}"><div><strong>${j.status==='running'?`تعمل الآن · متبقٍ ${remaining}ث`:'عمل مكتمل'}</strong><span>${j.wage_paid!==null?`أجر مدفوع فعليًا: ${j.wage_paid} نحاسية`:j.status==='completed'?'لم يُسجل دفع الأجر بعد':'ينتظر انتهاء العمل'}</span></div>${j.status==='running'?`<progress max="${j.due-j.start}" value="${scene.time_seconds-j.start}"></progress>`:''}</article>`;
      }
      html+='</div>';
    }
    this.content.innerHTML=html;
    for(const input of this.content.querySelectorAll('[data-field]'))if(values.has(input.dataset.field))input.value=values.get(input.dataset.field);
    if(focused)this.content.querySelector(`[data-field="${CSS.escape(focused)}"]`)?.focus({preventScroll:true});
    this.content.scrollTop=scroll;
  }
}
