// Presentation only: ownership, sources, calculations and deltas are engine data.
const $=id=>document.getElementById(id);
const n=value=>new Intl.NumberFormat('ar-IQ',{maximumFractionDigits:2}).format(value);
export const slotNames={weapon:'السلاح',armor:'الدرع',ward:'الوقاية'};
const metrics=[['damage','ضرر الضربة',1],['reach','المدى بالبكسل',1],['interval','مهلة الضربة بالثانية',-1],
  ['defense','الحماية',1],['speed','سرعة حركة القتال',1],['dodge_ms','مدة المراوغة بالثانية',1]];
export function comparisonRows(gear,item){
  if(!gear||!item)return [];
  const after=item.equipped?item.without:item.effective,delta=item.equipped?item.remove_delta:item.delta;
  return metrics.filter(([key])=>key!=='dodge_ms'||gear.effective[key]||after[key]).map(([key,label,direction])=>{
    const divisor=['interval','dodge_ms'].includes(key)?1000:1;
    const change=delta[key];
    return {key,label,before:n(gear.effective[key]/divisor),after:n(after[key]/divisor),
      delta:change?(change>0?'+':'−')+n(Math.abs(change/divisor)):'—',
      tone:change*direction>0?'better':change*direction<0?'worse':''};
  });
}
export function sourceLabel(source){
  if(source==='beginning')return 'من تجهيزات البداية';
  const enemies={slime:'الوحل البري',wolf:'الذئب',stalker:'مطارد الأطلال',warden:'حارس الأطلال'};
  return source?.startsWith('loot:')&&enemies[source.slice(5)]?'غنيمة من '+enemies[source.slice(5)]:'مصدر غير مؤكد';
}
function icon(item){
  const sprite=item?.sprite;
  if(sprite&&/^[a-z-]+$/.test(sprite)){
    const img=document.createElement('img');img.src='/equipment-art/'+sprite+'.png';img.alt='';img.width=48;img.height=48;return img;
  }
  const mark=document.createElement('span');mark.className='gear-glyph';mark.textContent='◇';return mark;
}

export function conditionLabel(item){
  if(item?.condition===undefined)return 'هذه القطعة لا تخضع للتلف.';
  return 'المتانة '+n(item.condition/10)+'% · الفعالية '+n(item.effectiveness/10)+'%'+
    (item.condition===0?' · مكسورة؛ تبقى مملوكة وقابلة للإصلاح.':'');
}
export function repairPayload(quote){
  return {action:'equipment_repair',item:quote.item,method:quote.method,
    service_id:quote.service_id,expected_condition:quote.expected_condition,expected_nonce:quote.expected_nonce};
}
export function repairLabel(quote){
  const material=quote.material==='wood'?'خشب':'قطع تثبيت حديدية';
  return (quote.method==='self'?'إصلاح ذاتي':'إصلاح حداد')+' · '+n(quote.material_cost)+' '+material+
    (quote.method==='smith'?' من مخزون الحداد · '+n(quote.fee)+' نحاس':'')+
    ' · نجاح '+n(quote.chance)+'% · استعادة '+n(quote.restore/10)+'%';
}
export class EquipmentPanel{
  constructor(send,refresh){
    this.send=send;this.refresh=refresh;this.dialog=$('equipment-dialog');this.selected=null;
    this.filter='all';this.nodes=new Map();this.sending=false;this.loading=true;this.signature='';
    $('close-equipment').onclick=()=>this.dialog.close();
    for(const button of this.dialog.querySelectorAll('[data-gear-filter]'))button.onclick=()=>{this.filter=button.dataset.gearFilter;this.render();};
    $('gear-action').onclick=()=>this.act();
  }
  consume(view){
    if(this.view&&view.revision<this.view.revision)return;
    this.view=view;this.loading=false;
    if(this.dialog.open)this.render();
  }
  open(){this.loading=true;this.signature='';$('gear-notice').textContent='';this.dialog.showModal();this.render();this.refresh();}
  unavailable(){this.loading=true;$('gear-notice').textContent='تعذر تأكيد المعدات؛ انتظر تحديث الاتصال.';this.render();}
  select(id){this.selected=id;this.render();
    if(matchMedia('(max-width:650px)').matches)$('gear-details').scrollIntoView({block:'nearest'});
  }
  async act(){
    const gear=this.view?.gear,item=gear?.items.find(row=>row.id===this.selected);
    if(this.loading||this.sending||!gear?.can_change||!item)return;
    const payload=item.equipped?{action:'equipment_remove',slot:item.slot}:{action:'equipment_equip',item:item.id};
    this.sending=true;$('gear-notice').textContent='جارٍ تأكيد تغيير المعدات…';this.render();
    try{
      const ok=await this.send(payload);
      $('gear-notice').textContent=ok?'أكد المحرك تغيير المعدات.':'رفض المحرك الطلب؛ تحقق من الملكية والوصول إلى موضع آمن.';
    }finally{this.sending=false;this.render();this.refresh();}
  }
  async repair(quote){
    if(this.loading||this.sending||!quote.allowed)return;
    const payload=this.pendingRepair??{command_id:crypto.randomUUID(),...repairPayload(quote)};
    this.pendingRepair=payload;this.sending=true;this.render();
    try{
      const ok=await this.send(payload);
      if(ok)this.pendingRepair=null;
      $('gear-notice').textContent=ok?'سجل المحرك نتيجة الإصلاح أدناه.':'لم يتأكد الطلب؛ حدّث البيانات قبل إعادة المحاولة بنفس هوية الطلب.';
    }finally{this.sending=false;this.render();this.refresh();}
  }
  render(){
    const view=this.view,gear=view?.gear;
    $('gear-action').disabled=true;
    if(!gear){$('gear-summary').textContent='جارٍ تأكيد حقيبتك من المحرك…';return;}
    if(!gear.items.some(row=>row.id===this.selected))this.selected=gear.equipped.weapon??gear.items[0]?.id;
    const signature=JSON.stringify([gear,view.combat?.class_id,this.selected,this.filter,this.loading,this.sending,this.pendingRepair]);
    if(signature===this.signature){
      $('gear-action').disabled=this.loading||this.sending||!gear.can_change;return;
    }
    this.signature=signature;
    const cls=view.classes[view.combat.class_id];
    $('gear-summary').textContent=cls.name+' · '+n(gear.items.length)+' قطع مملوكة';
    $('gear-mastery').textContent='إتقان الفئة '+n(gear.effective.mastery_level)+' · يقوّي ضرر السلاح بالإحصائيات الحالية';
    $('gear-presence').textContent=gear.can_change?'التجهيز متاح في موضعك الآمن.':view.traveling?
      'بانتظار تأكيد الوصول؛ التجهيز معطل أثناء السفر.':'التجهيز معطل؛ عد إلى القرية أو المدخل الآمن وأنهِ المقذوفات الجارية.';
    for(const button of this.dialog.querySelectorAll('[data-gear-filter]'))button.setAttribute('aria-pressed',String(button.dataset.gearFilter===this.filter));
    const owned=new Set(gear.items.map(row=>row.id));
    for(const [id,button]of this.nodes)if(!owned.has(id)){button.remove();this.nodes.delete(id);}
    for(const item of gear.items){
      let button=this.nodes.get(item.id);
      if(!button){
        button=document.createElement('button');button.type='button';button.dataset.gearItem=item.id;
        const name=document.createElement('strong'),rarity=document.createElement('small'),state=document.createElement('span');
        button.append(icon(item),name,rarity,state);button.onclick=()=>this.select(item.id);
        this.nodes.set(item.id,button);$('gear-bag').append(button);
      }
      button.dataset.rarity=item.rarity;button.setAttribute('aria-pressed',String(this.selected===item.id));
      button.querySelector('strong').textContent=item.name;
      button.querySelector('small').textContent=gear.rarities[item.rarity];
      button.lastElementChild.textContent=item.equipped?'مجهّز':slotNames[item.slot];
      button.hidden=this.filter!=='all'&&item.slot!==this.filter;
    }
    $('gear-slots').replaceChildren(...Object.entries(slotNames).map(([slot,label])=>{
      const item=gear.items.find(row=>row.id===gear.equipped[slot]),button=document.createElement('button');
      button.type='button';button.dataset.gearSlot=slot;button.append(icon(item));
      const text=document.createElement('span');text.textContent=label+' · '+(item?.name??'خانة فارغة');button.append(text);
      button.disabled=!item;button.onclick=()=>this.select(item.id);return button;
    }));
    const item=gear.items.find(row=>row.id===this.selected);if(!item)return;
    $('gear-item-title').textContent=item.name;
    $('gear-item-art').replaceChildren(icon(item));$('gear-rarity').dataset.rarity=item.rarity;
    $('gear-rarity').textContent=gear.rarities[item.rarity]+' · '+(gear.families[item.family]??slotNames[item.slot]);
    $('gear-source').textContent=sourceLabel(item.source);
    $('gear-condition').hidden=!gear.durability_enabled;
    $('gear-durability').textContent=conditionLabel(item);
    $('gear-condition-meter').hidden=item.condition===undefined;
    $('gear-condition-meter').value=item.condition??1000;
    $('gear-repair-options').replaceChildren(...(item.repairs??[]).map(quote=>{
      const box=document.createElement('div'),button=document.createElement('button'),reason=document.createElement('p');
      button.type='button';button.dataset.repairMethod=quote.method;
      button.textContent=repairLabel(quote);button.disabled=this.loading||this.sending||!quote.allowed||
        !!(this.pendingRepair&&(this.pendingRepair.item!==quote.item||this.pendingRepair.method!==quote.method||this.pendingRepair.service_id!==quote.service_id));
      button.onclick=()=>this.repair(quote);reason.textContent=quote.reason;
      box.append(button,reason);return box;
    }));
    const receipt=gear.repair_receipt;
    $('gear-repair-receipt').textContent=receipt?((receipt.success?'نجح الإصلاح':'فشلت المحاولة')+' · '+
      (gear.items.find(row=>row.id===receipt.item)?.name??receipt.item)+' · المتانة '+n(receipt.after/10)+'% · استهلك '+
      n(receipt.material_cost)+' مادة · الأجرة '+n(receipt.fee)+' نحاس'):'لا توجد محاولة إصلاح مسجلة.';
    if(this.pendingRepair&&receipt?.nonce>this.pendingRepair.expected_nonce)this.pendingRepair=null;
    $('gear-style').textContent=item.slot==='weapon'?item.effective.style+' · '+
      n(item.effective.cost)+' '+(item.effective.resource==='mp'?'طاقة سحرية':'تحمل'):'الحماية والحركة محسوبتان مع بقية معداتك.';
    $('gear-comparison-caption').textContent=item.equipped?'التأثير بعد إزالة هذه القطعة':'التأثير بعد تجهيز هذه القطعة';
    $('gear-comparison-body').replaceChildren(...comparisonRows(gear,item).map(row=>{
      const tr=document.createElement('tr');tr.dataset.gearMetric=row.key;
      for(const value of [row.label,row.before,row.after,row.delta]){const td=document.createElement('td');td.textContent=value;tr.append(td);}
      tr.lastElementChild.className=row.tone;return tr;
    }));
    $('gear-action').textContent=this.sending?'جارٍ التأكيد…':item.equipped?'إزالة التجهيز':'تجهيز القطعة';
    $('gear-action').disabled=this.loading||this.sending||!gear.can_change;
  }
}
