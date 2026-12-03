import {htmlText as esc, itemIcon, itemName as item, availableStock, marketMarkup, marketSignature, syncMarketForm, tradeBlocked} from './market.mjs';
import {workProgress, workshopMarkup} from './workshop.mjs';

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
      if(action==='equipment'){this.dialog.close();document.getElementById('open-equipment').click();return;}
      if(action==='eat')this.onAction({action,resource:b.dataset.resource});
      if(action==='work'&&!b.disabled)this.startWork(b);
      if(action==='withdraw')this.marketAction({action,offer_id:b.dataset.offer});
      if(action==='rest'&&!b.disabled)this.onAction({action,seconds:Number(this.content.querySelector('[data-field="rest-duration"]').value)});
      if(action==='rest_cancel'&&!b.disabled)this.onAction({action});
      if(action==='deposit'&&!b.disabled)this.marketAction({action,recipe_id:b.dataset.recipe,resource:b.dataset.resource,quantity:Number(b.dataset.quantity)});
    });
  }
  async startWork(button){
    if(this.submitting||!this.scene||tradeBlocked(this.scene))return;
    this.submitting=true;
    this.render();
    try{await this.onAction({action:'work',recipe_id:button.dataset.recipe});}
    finally{this.submitting=false;if(this.dialog.open)this.render();}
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
      const {remaining,elapsed}=workProgress(start,due,time);
      article.querySelector('strong').textContent=`تعمل الآن · متبقٍ ${remaining}ث`;
      article.querySelector('progress').value=elapsed;
    }
  }
  open(){if(!this.scene)return;this.signature='';this.render();this.dialog.showModal();}
  feedback(message){
    this.error=message;
    const notice=document.getElementById('economy-notice');notice.textContent=message;notice.hidden=false;
  }
  update(scene,connected){
    if(connected&&scene.economy?.notice!==this.scene?.economy?.notice)this.error=null;
    this.scene=connected?scene:null;
    const e=this.scene?.economy;
    document.getElementById('wallet-summary').textContent=e?`${amount(e.balances.coin_copper)} نحاسية · جوع ${amount(e.needs.hunger)} · تعب ${amount(e.needs.fatigue)}`:'الحقيبة غير متاحة حاليًا';
    if(this.dialog.open)this.render();
  }
  render(){
    const scene=this.scene,e=scene?.economy;
    const notice=document.getElementById('economy-notice');
    notice.textContent=this.error??(this.tab==='work'?'':e?.notice??'المخزون والرصيد والاحتياجات من المحرك.');
    notice.hidden=!notice.textContent;
    for(const b of this.dialog.querySelectorAll('[data-economy-tab]'))b.setAttribute('aria-pressed',String(b.dataset.economyTab===this.tab));
    if(!e){
      if(this.signature!=='offline')this.content.textContent='تعذر تحديث البيانات؛ تحقق من الاتصال قبل تنفيذ معاملة.';
      this.signature='offline';
      return;
    }
    const market=this.tab==='buy'||this.tab==='sell';
    const signature=market?marketSignature(this.tab,scene):JSON.stringify(this.tab==='work'?
      [this.tab,scene.location_id,e.contracts,e.jobs,e.sale_stock,tradeBlocked(scene),this.submitting,scene.simulation.paused]:
      [this.tab,e.balances,e.sale_stock,e.needs,e.vitals?.st,scene.player_hp,e.equipment_configured,tradeBlocked(scene),e.rest]);
    if(signature===this.signature){
      if(this.tab==='work')this.updateWorkProgress(scene.time_seconds);
      return;
    }
    this.signature=signature;
    const values=new Map([...this.content.querySelectorAll('[data-field]')].map(i=>[i.dataset.field,i.value]));
    const focused=this.content.contains(document.activeElement)?document.activeElement.dataset.field:null;
    const scroll=this.content.scrollTop;
    const unlisted=availableStock(e);
    const unavailable=scene.player_travel||e.activity||e.can_interact===false?' disabled':'';
    let html='';
    if(this.tab==='bag'){
      html=`<div class="economy-stats"><p>الرصيد<strong>${amount(e.balances.coin_copper)} نحاسية</strong></p><p>الصحة<strong>${amount(scene.player_hp.current)} / ${amount(scene.player_hp.max)}</strong></p><p>الجوع<strong>${amount(e.needs.hunger)} / ١٠٠</strong></p><p>التعب<strong>${amount(e.needs.fatigue)} / ١٠٠</strong></p></div><h3>المواد التي تملكها</h3><div class="economy-list">`;
      for(const [resource,quantity]of Object.entries(e.balances).filter(([r,q])=>r!=='coin_copper'&&q>0)){
        html+=`<article><div class="market-item-title">${itemIcon(resource)}<div><strong>${esc(item(resource))}</strong><span>الكمية: ${quantity}</span></div></div>${['food','bread'].includes(resource)?`<button data-economy-action="eat" data-resource="${esc(resource)}"${unlisted[resource]>0?unavailable:' disabled'}>تناول وحدة</button>`:''}</article>`;
      }
      if(!Object.entries(e.balances).some(([r,q])=>r!=='coin_copper'&&q>0))html+='<p class="empty-state">الحقيبة خالية من المواد حاليًا.</p>';
      html+=`</div>${e.equipment_configured?'<button data-economy-action="equipment">الحقيبة والمعدات · I</button>':''}<p class="economy-hint">${e.equipment_configured?'المعدات مسجلة في حقيبة المعدات.':'المعدات غير مهيأة بعد.'} التحمل المسجل: ${amount(e.vitals?.st?.current)} / ${amount(e.vitals?.st?.max)}؛ وهو منفصل عن التعب البدني.</p>`;
      html+=e.rest?`<section class="rest-status" role="status"><strong>تستريح الآن · متبقٍ ${e.rest.remaining_seconds}ث</strong><progress aria-label="تقدم الاستراحة" max="${e.rest.duration_seconds}" value="${e.rest.duration_seconds-e.rest.remaining_seconds}"></progress><p>سرعة تلقائية ×3600 · تعود بعدها ×${e.rest.previous_speed??scene.simulation.speed}</p><button data-economy-action="rest_cancel">إلغاء الاستراحة</button></section>`:
        `<label>مدة الاستراحة <select data-field="rest-duration" aria-label="مدة الاستراحة">${[[1800,'نصف ساعة'],[3600,'ساعة'],[7200,'ساعتان'],[14400,'أربع ساعات'],[28800,'ثماني ساعات']].map(([v,label])=>`<option value="${v}">${label}</option>`).join('')}</select></label><p class="economy-hint">تُسرّع الساعة تلقائيًا. التعافي عند اكتمال المدة؛ الإلغاء يعيد السرعة دون تعافٍ مبكر.</p><button data-economy-action="rest"${unavailable}>ابدأ الاستراحة</button>`;
    }
    if(market)html=marketMarkup(this.tab,scene);
    if(this.tab==='work')html=workshopMarkup(scene,tradeBlocked(scene),this.submitting);
    this.content.innerHTML=html;
    for(const input of this.content.querySelectorAll('[data-field]')){
      const value=values.get(input.dataset.field);
      if(value===undefined)continue;
      if(input.tagName==='SELECT'&&![...input.options].some(option=>option.value===value)){
        if(input.dataset.field==='sell-resource'){
          const placeholder=new Option('اختر السلعة','');
          placeholder.disabled=true;
          input.prepend(placeholder);
          input.value='';
        }
        continue;
      }
      input.value=value;
    }
    if(market)this.updateMarketForms();
    if(focused)this.content.querySelector(`[data-field="${CSS.escape(focused)}"]`)?.focus({preventScroll:true});
    this.content.scrollTop=scroll;
  }
}
