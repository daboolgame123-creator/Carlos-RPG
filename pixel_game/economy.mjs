import {htmlText as esc, itemIcon, itemName as item, marketMarkup, marketSignature, syncMarketForm, tradeBlocked} from './market.mjs';

const roles={baker:'خباز',farmer:'مزارع',carpenter:'نجار',woodcutter:'حطاب',blacksmith:'حداد',miner:'عامل منجم'};
const amount=n=>Number.isSafeInteger(n)?String(n):'غير مهيأ';
export class EconomyPanel{
  constructor(onAction){
    this.dialog=document.getElementById('economy-dialog');this.content=document.getElementById('economy-content');
    this.tab='bag';this.scene=null;this.signature='';this.onAction=onAction;this.error=null;
    this.submitting=false;
    document.getElementById('close-economy').onclick=()=>this.dialog.close();
    for(const button of this.dialog.querySelectorAll('[data-economy-tab]'))button.onclick=()=>{this.tab=button.dataset.economyTab;this.signature='';this.render();};
    this.content.addEventListener('submit',async event=>{
      event.preventDefault();const form=event.target,action=form.dataset.action,data={};
      if(this.submitting||!this.scene||tradeBlocked(this.scene))return;
      syncMarketForm(form);
      if(form.querySelector('[type=submit]').disabled||!form.reportValidity())return;
      for(const [key,value]of new FormData(form))data[key]=['quantity','unit_price'].includes(key)?Number(value):value;
      await this.marketAction({action,...data});
    });
    for(const type of ['input','change'])this.content.addEventListener(type,event=>{
      const form=event.target.closest('form[data-action]');
      if(form&&this.scene)syncMarketForm(form,this.submitting||Boolean(tradeBlocked(this.scene)));
    });
    this.content.addEventListener('click',event=>{
      const step=event.target.closest('[data-market-step]');
      if(step&&this.scene){
        const form=step.form,limit=syncMarketForm(form,this.submitting||Boolean(tradeBlocked(this.scene)));
        const field=form.elements.quantity;
        field.value=step.dataset.marketStep==='max'?limit:
          Math.max(1,Math.min(limit,(Number(field.value)||0)+Number(step.dataset.marketStep)));
        syncMarketForm(form,this.submitting||Boolean(tradeBlocked(this.scene)));
        return;
      }
      const b=event.target.closest('[data-economy-action]');if(!b)return;
      const action=b.dataset.economyAction;
      if(action==='eat')this.onAction({action,resource:b.dataset.resource});
      if(action==='work')this.onAction({action,recipe_id:b.dataset.recipe});
      if(action==='withdraw')this.marketAction({action,offer_id:b.dataset.offer});
      if(action==='rest')this.onAction({action});
    });
  }
  async marketAction(payload){
    if(this.submitting||!this.scene||tradeBlocked(this.scene))return;
    this.submitting=true;this.updateMarketForms();
    try{await this.onAction(payload);}finally{this.submitting=false;this.updateMarketForms();}
  }
  updateMarketForms(){
    const disabled=this.submitting||!this.scene||Boolean(tradeBlocked(this.scene));
    for(const form of this.content.querySelectorAll('form[data-action]'))syncMarketForm(form,disabled);
    for(const button of this.content.querySelectorAll('[data-economy-action="withdraw"]'))button.disabled=disabled;
  }
  updateWorkProgress(time){
    for(const article of this.content.querySelectorAll('[data-work-start]')){
      const due=Number(article.dataset.workDue),start=Number(article.dataset.workStart);
      article.querySelector('strong').textContent=`تعمل الآن · متبقٍ ${Math.max(0,due-time)}ث`;
      article.querySelector('progress').value=Math.min(due-start,Math.max(0,time-start));
    }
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
    if(!e){
      if(this.signature!=='offline')this.content.textContent='تعذر تحديث البيانات؛ تحقق من الاتصال قبل تنفيذ معاملة.';
      this.signature='offline';
      return;
    }
    const market=this.tab==='buy'||this.tab==='sell';
    const signature=market?marketSignature(this.tab,scene):JSON.stringify(this.tab==='work'?
      [this.tab,scene.location_id,e.contracts,e.jobs,tradeBlocked(scene)]:
      [this.tab,e.balances,e.needs,e.vitals?.st,scene.player_hp,tradeBlocked(scene)]);
    if(signature===this.signature){
      if(this.tab==='work')this.updateWorkProgress(scene.time_seconds);
      return;
    }
    this.signature=signature;
    const values=new Map([...this.content.querySelectorAll('[data-field]')].map(i=>[i.dataset.field,i.value]));
    const focused=this.content.contains(document.activeElement)?document.activeElement.dataset.field:null;
    const scroll=this.content.scrollTop;
    const unavailable=scene.player_travel||e.activity||e.can_interact===false?' disabled':'';
    let html='';
    if(this.tab==='bag'){
      html=`<div class="economy-stats"><p>الرصيد<strong>${amount(e.balances.coin_copper)} نحاسية</strong></p><p>الصحة<strong>${amount(scene.player_hp.current)} / ${amount(scene.player_hp.max)}</strong></p><p>الجوع<strong>${amount(e.needs.hunger)} / ١٠٠</strong></p><p>التعب<strong>${amount(e.needs.fatigue)} / ١٠٠</strong></p></div><h3>المواد التي تملكها</h3><div class="economy-list">`;
      for(const [resource,quantity]of Object.entries(e.balances).filter(([r,q])=>r!=='coin_copper'&&q>0)){
        html+=`<article><div class="market-item-title">${itemIcon(resource)}<div><strong>${esc(item(resource))}</strong><span>الكمية: ${quantity}</span></div></div>${['food','bread'].includes(resource)?`<button data-economy-action="eat" data-resource="${esc(resource)}"${unavailable}>تناول وحدة</button>`:''}</article>`;
      }
      if(!Object.entries(e.balances).some(([r,q])=>r!=='coin_copper'&&q>0))html+='<p class="empty-state">الحقيبة خالية من المواد حاليًا.</p>';
      html+=`</div><p class="economy-hint">المعدات والعقارات ليست مسجلة في هذه التجربة. التحمل المسجل: ${amount(e.vitals?.st?.current)} / ${amount(e.vitals?.st?.max)}؛ وهو منفصل عن التعب البدني.</p><button data-economy-action="rest"${unavailable}>استرح بزمن الراحة الفعلي</button>`;
    }
    if(market)html=marketMarkup(this.tab,scene);
    if(this.tab==='work'){
      html=`<h3>عقود العمل في ${esc(scene.location_name)}</h3><div class="economy-list">`;
      for(const c of e.contracts)html+=`<article><div><strong>${esc(roles[c.role]??'عمل مهني')}</strong><span>${c.duration_seconds} ثانية · الأجر المتفق عليه ${c.wage_coin} نحاسية</span></div><button data-economy-action="work" data-recipe="${esc(c.recipe_id)}"${unavailable}>ابدأ العمل</button></article>`;
      if(!e.contracts.length)html+='<p class="empty-state">لا عقد عمل موقعًا لك هنا. عقد الخباز متاح في المخبز.</p>';
      for(const j of [...e.jobs].reverse()){
        const remaining=Math.max(0,j.due-scene.time_seconds);
        html+=`<article ${j.status==='running'?`data-work-start="${j.start}" data-work-due="${j.due}"`:''} class="${j.wage_paid!==null?'paid':''}"><div><strong>${j.status==='running'?`تعمل الآن · متبقٍ ${remaining}ث`:'عمل مكتمل'}</strong><span>${j.wage_paid!==null?`أجر مدفوع فعليًا: ${j.wage_paid} نحاسية`:j.status==='completed'?'لم يُسجل دفع الأجر بعد':'ينتظر انتهاء العمل'}</span></div>${j.status==='running'?`<progress max="${j.due-j.start}" value="${scene.time_seconds-j.start}"></progress>`:''}</article>`;
      }
      html+='</div>';
    }
    this.content.innerHTML=html;
    for(const input of this.content.querySelectorAll('[data-field]')){
      const value=values.get(input.dataset.field);
      if(value===undefined)continue;
      if(input.tagName==='SELECT'&&![...input.options].some(option=>option.value===value))continue;
      input.value=value;
    }
    if(market)this.updateMarketForms();
    if(focused)this.content.querySelector(`[data-field="${CSS.escape(focused)}"]`)?.focus({preventScroll:true});
    this.content.scrollTop=scroll;
  }
}
