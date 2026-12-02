// Firsthand evidence only. No prototype attitudes, scores or synthetic prices.
const $=id=>document.getElementById(id),n=x=>Number(x).toLocaleString('ar');
const professions={baker:'خباز',farmer:'مزارع',merchant:'تاجر',guard:'حارس',courier:'ناقل',explorer:'مستكشف',resident:'من سكان القرية'};
const activities={working:'يعمل',producing:'ينتج في موقع العمل',resting:'يستريح',foraging:'يجمع الطعام'};
const resources={food:'طعام',bread:'خبز',wheat:'قمح',wood:'خشب',herbs:'أعشاب',coin_copper:'نحاس',iron_fitting:'وصلة حديدية'};
const sites={market:'ساحة السوق',bakery:'المخبز',well:'البئر',farm:'المزرعة',home:'المنزل',glade:'فسحة البرية'};
export const reactions=Object.freeze({acknowledged:'رد على تحيتك',welcomed:'رحّب بعرض المساعدة',considered:'نظر في طلب المساعدة',refused:'رفض طلب المساعدة',distrusted:'تحفّظ على عرض المساعدة',alarmed:'انزعج من التهديد'});
export function reactionLabel(response){return response?reactions[response.reaction]??'لا وصف معروف للرد':'لا رد مسجل بعد';}
export function canInteract(view,id,context){return Boolean(view?.can_interact&&context?.connected&&context?.present&&context.nearbyId===id&&view.people.some(p=>p.id===id&&p.local));}
export function socialPayload(action,data,cid){
  const fields={social_observe:[],social_speak:['recipient_id','kind','text'],social_gift:['recipient_id','resource','quantity'],social_food:['recipient_id','site_id']}[action];
  if(!fields||Object.keys(data).length!==fields.length||fields.some(k=>!Object.hasOwn(data,k)))throw Error('Invalid social fields');
  if(action==='social_gift'&&(!Number.isSafeInteger(data.quantity)||data.quantity<1||data.quantity>1000))throw Error('Invalid gift quantity');
  if(action==='social_speak'&&(!['greeting','offer_help','request_help','threat'].includes(data.kind)||typeof data.text!=='string'||!data.text.trim()||data.text.length>500))throw Error('Invalid speech');
  return {action,command_id:cid,...data};
}
export function historyText(row,names={}){
  const name=names[row.person_id]??'شخصية معروفة';
  if(row.type==='speech')return `${name} · قلت: ${row.question_site?'هل رأيت طعامًا في '+(sites[row.question_site]??row.question_site)+'؟':row.text} · ${reactionLabel({reaction:row.reaction})}`;
  if(row.type==='gift')return `سلّمت ${name} ${n(row.quantity)} من ${resources[row.resource]??row.resource}. إيصال تسليم؛ لا يفترض امتنانًا.`;
  if(row.type==='hearsay'){
    const food=/^food-state:(present|empty); observed_at=(\d+)$/.exec(row.claim);
    const claim=food?`${food[1]==='present'?'وُجد طعام':'لم يوجد طعام'} في ${sites[row.key?.slice(5)]??'موقع مذكور'} عند ${n(food[2])}ث`:row.claim;
    return `سمعت من ${name}: ${claim} · قول غير متحقق`;
  }
  if(row.type==='sighting')return `شاهدت ${(row.people??[]).map(id=>names[id]??'شخصية معروفة').join('، ')} في ${sites[row.site_id]??row.site_id}`;
  return '';
}
export class SocialRequest{
  constructor(send,changed){this.send=send;this.changed=changed;this.busy=false;this.message='';}
  async run(action,data){
    if(this.busy)return false;
    const payload=socialPayload(action,data,crypto.randomUUID());
    this.busy=true;this.message='جارٍ تأكيد النتيجة من المحرك…';this.changed();
    try{
      let ok=await this.send(payload);
      if(!ok)ok=await this.send(payload); // Exact durable identity; no second gift.
      this.message=ok?'سُجل الفعل ونتيجته الفعلية.':'تعذر تأكيد الفعل؛ تحقق من الحضور والموارد ثم حدّث السجل.';
      return ok;
    }finally{this.busy=false;this.changed();}
  }
}
export class ReputationPanel{
  constructor(send,refresh,trade){
    this.dialog=$('reputation-dialog');this.refresh=refresh;this.trade=trade;this.selected=null;
    this.view=null;this.context={};this.loading=true;
    this.request=new SocialRequest(send,()=>this.renderGates());
    $('close-reputation').onclick=()=>this.dialog.close();
    $('people-refresh').onclick=()=>{this.loading=true;this.renderGates();refresh();};
    $('people-observe').onclick=()=>this.request.run('social_observe',{});
    $('people-speech').onsubmit=event=>{event.preventDefault();if(this.allowed())this.request.run('social_speak',{recipient_id:this.selected,kind:$('people-kind').value,text:$('people-text').value});};
    $('people-gift').onsubmit=event=>{event.preventDefault();if(this.allowed())this.request.run('social_gift',{recipient_id:this.selected,resource:$('people-resource').value,quantity:Number($('people-quantity').value)});};
    $('people-food').onclick=()=>{if(this.allowed())this.request.run('social_food',{recipient_id:this.selected,site_id:$('people-site').value});};
    $('people-trade').onclick=()=>{if(this.allowed()){this.dialog.close();trade();}};
  }
  open(id){this.selected=id??this.selected;this.loading=true;this.dialog.showModal();this.render();this.refresh();}
  consume(view){
    if(view.format!=='carlos-road-faces-v1'||!Number.isSafeInteger(view.revision))throw Error('Invalid social view');
    if(this.view?.revision>view.revision)return;
    this.view=view;this.loading=false;if(this.dialog.open)this.render();
  }
  local(context){this.context=context;if(this.dialog.open)this.renderGates();}
  unavailable(){this.loading=true;this.context={};this.renderGates();}
  allowed(){return !this.loading&&!this.request.busy&&canInteract(this.view,this.selected,this.context);}
  renderGates(){
    const enabled=this.allowed();
    for(const id of ['people-say','people-food','people-resource','people-quantity','people-kind','people-text'])$(id).disabled=!enabled;
    const busyPerson=this.view?.people.find(p=>p.id===this.selected)?.activity;
    $('people-give').disabled=!enabled||Boolean(busyPerson)||!$('people-resource').options.length;
    $('people-food').disabled=!enabled||!$('people-site').options.length;
    $('people-trade').disabled=!enabled||!this.view?.people.find(p=>p.id===this.selected)?.offers.length;
    $('people-observe').disabled=this.loading||this.request.busy||!this.view?.can_interact||!this.context.connected||!this.context.present;
    $('people-feedback').textContent=this.loading?'جارٍ تحديث السجل؛ الأفعال تنتظر اتصالًا مؤكدًا.':this.request.message;
    $('people-presence').textContent=enabled?'قريب منك في الموقع المؤكد؛ العالم مستمر أثناء القراءة.':
      !this.context.connected?'بانتظار تأكيد الاتصال.':!this.context.present?'بانتظار تأكيد الوصول من المحرك.':!this.view?.can_interact?'أنهِ النشاط أو عد من القتال قبل التفاعل.':'اقترب من هذه الشخصية في موقعها الفعلي للتفاعل.';
  }
  render(){
    if(!this.view){this.renderGates();return;}
    const rows=this.view.people,names=Object.fromEntries(rows.map(p=>[p.id,p.name]));
    if(!rows.some(p=>p.id===this.selected))this.selected=rows[0]?.id??null;
    $('people-count').textContent=`وجوه عرفتها أو تراها الآن · ${n(rows.length)}`;
    $('people-list').replaceChildren(...rows.map(person=>{
      const card=document.createElement('button');card.className='person-card';card.dataset.person=person.id;card.type='button';
      card.setAttribute('aria-pressed',String(person.id===this.selected));
      if(['salma','adel'].includes(person.id)){const image=document.createElement('img');image.src='/people-art/'+person.id+'.png';image.alt='';card.append(image);}
      else{const icon=document.createElement('span');icon.className='person-silhouette';icon.textContent='♟';icon.setAttribute('aria-hidden','true');card.append(icon);}
      const name=document.createElement('strong');name.textContent=person.name;
      const place=document.createElement('small');place.textContent=person.local?'تراه هنا الآن':person.last_seen?'آخر مشاهدة: '+(sites[person.last_seen.site_id]??person.last_seen.site_id)+' · '+n(person.last_seen.at)+'ث':'من سجل تعاملاتك';
      const response=document.createElement('span');response.textContent=reactionLabel(person.response);
      card.append(name,place,response);card.onclick=()=>{this.selected=person.id;this.render();};return card;
    }));
    const person=rows.find(p=>p.id===this.selected);
    $('people-name').textContent=person?.name??'لا شخصيات معروفة بعد';
    $('people-facts').textContent=person?.local?[professions[person.profession]??'المهنة غير معلومة',activities[person.activity]??'حاضر هنا'].join(' · '):'لا معلومات حالية عن موقع الشخصية أو نشاطها.';
    $('people-response').textContent=reactionLabel(person?.response)+(person?.response?' · من لقاء عند '+n(person.response.at)+'ث':'');
    $('people-offers').textContent=person?.offers.length?person.offers.map(o=>`${resources[o.resource]??o.resource}: ${n(o.unit_price)} نحاس · المعروض ${n(o.available)}`).join('، '):'لا عرض سوق منشور متاح لهذه الشخصية هنا.';
    const options=(id,entries)=>{const select=$(id),old=select.value;select.replaceChildren(...entries.map(([value,label])=>{const option=document.createElement('option');option.value=value;option.textContent=label;return option;}));if(entries.some(([v])=>v===old))select.value=old;};
    options('people-resource',Object.entries(this.view.gift_resources).map(([key,value])=>[key,(resources[key]??key)+' · تملك '+n(value)]));
    options('people-site',this.view.known_sites.map(s=>[s.id,sites[s.id]??s.name]));
    $('people-history').replaceChildren(...this.view.history.map(row=>{const li=document.createElement('li');li.textContent=n(row.at)+'ث · '+historyText(row,names);return li;}));
    $('people-witnesses').replaceChildren(...this.view.witnesses.map(row=>{
      const li=document.createElement('li');const action=row.activity==='talking'?'يتحدث مع '+(names[row.recipient_id]??'شخصية أخرى')+'؛ مضمون الحديث غير مسجل':row.activity==='eating'?'يتناول الطعام':activities[row.activity]??'يقوم بنشاط ظاهر';
      li.textContent=n(row.at)+'ث · '+(names[row.actor_id]??'شخصية شاهدتها')+' '+action+' في '+(sites[row.location_id]??row.location_id);return li;
    }));
    this.renderGates();
  }
}
