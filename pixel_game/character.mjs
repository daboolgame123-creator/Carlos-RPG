const $=id=>document.getElementById(id);
const number=new Intl.NumberFormat('ar-IQ',{maximumFractionDigits:2});
const n=value=>number.format(value);
const text=(node,value)=>{if(node.textContent!==value)node.textContent=value;};
const attributes=[
  ['strength','القوة','تزيد ضرر الأسلحة، وتأثيرها أقل على السحر.'],
  ['vitality','الحيوية','تزيد الحد الأقصى للصحة.'],
  ['agility','الرشاقة','تزيد سرعة الحركة والضربات في القتال.'],
  ['intelligence','الذكاء','يقوّي السحر والشفاء، وقدرات الفئات الأخرى.'],
  ['endurance','التحمل','يزيد مخزون التحمل وسرعة تجدده.'],
];

// Reserve clicks immediately; send in order against the last confirmed budget.
// An ambiguous response retries the SAME command ID and expected_spent.
export class AllocationQueue{
  constructor(send,changed=()=>{},refresh=async()=>{}){
    this.send=send;this.changed=changed;this.refresh=refresh;this.items=[];this.running=false;this.uncertain=false;this.state='idle';
  }
  consume(view){
    if(this.view&&view.revision<this.view.revision)return;
    this.view=view;this.uncertain=false;this.changed();
  }
  get remaining(){return Math.max(0,(this.view?.development?.points??0)-this.items.length);}
  canAllocate(attribute){
    const dev=this.view?.development;
    return Boolean(!this.uncertain&&dev&&this.view.combat?.status==='village'&&this.remaining>0&&
      attributes.some(([key])=>key===attribute)&&
      dev.allocated[attribute]+this.items.filter(item=>item.attribute===attribute).length<dev.attribute_cap);
  }
  enqueue(attribute){
    if(!this.canAllocate(attribute))return false;
    this.items.push({attribute,command_id:crypto.randomUUID()});this.state='queued';this.changed();this.drain();return true;
  }
  async drain(){
    if(this.running)return;this.running=true;
    try{
      while(this.items.length){
        const item=this.items[0];
        const payload={action:'character_allocate',...item,
          expected_spent:Object.values(this.view.development.allocated).reduce((a,b)=>a+b,0)};
        let ok=await this.send(payload);
        if(!ok)ok=await this.send(payload);
        if(!ok){
          this.uncertain=true;this.items=[];this.state='failed';this.changed();
          await this.refresh();break;
        }
        this.items.shift();this.state=this.items.length?'queued':'done';this.changed();
      }
    }catch{
      this.items=[];this.state='failed';this.uncertain=true;this.changed();
      await this.refresh();
    }finally{this.running=false;this.changed();}
  }
}

export class CharacterPanel{
  constructor(command,refresh){
    this.queue=new AllocationQueue(command,()=>{if($('character-dialog').open)this.render();},refresh);
    this.rows=new Map();
    $('close-character').onclick=()=>$('character-dialog').close();
    $('character-attributes').addEventListener('click',event=>{if(!this.loading)this.queue.enqueue(event.target.dataset.attribute);});
  }
  consume(view){this.queue.consume(view);}
  get view(){return this.queue.view;}
  open(){this.loading=true;this.signature=null;this.render();$('character-dialog').showModal();}
  render(){
    const view=this.view,dev=view?.development,q=this.queue;
    if(!dev){text($('character-summary'),'اختر فئتك لتهيئة الشخصية.');return;}
    const signature=JSON.stringify([dev,view.progress,view.combat?.class_id,view.combat?.status,q.items.map(i=>i.attribute),q.state,q.uncertain,this.loading]);
    if(signature===this.signature)return;this.signature=signature;
    const kind=view.combat.class_id,cls=view.classes[kind],p=view.progress;
    text($('character-summary'),`${cls.name} · المستوى القتالي ${n(p.level)} · نقاط متاحة ${n(q.remaining)}`);
    text($('character-xp-label'),`خبرة المستوى ${n(p.xp_current)} من ${n(p.xp_goal)}`);
    $('character-xp').max=p.xp_goal;$('character-xp').value=p.xp_current;
    text($('character-notice'),this.loading?'جاري تحديث بيانات الشخصية…':q.state==='failed'?(q.uncertain?'تعذر تأكيد الطلب؛ سيُستأنف التوزيع بعد عودة الاتصال.':'تعذر تأكيد الطلب؛ حُدث الرصيد من المحرك. أعد توزيع النقاط المتبقية.'):
      q.items.length?`قيد التوزيع: ${n(q.items.length)} · يمكنك متابعة اختيار النقاط`:q.state==='done'?'وُزّعت نقاط التطوير.':'');
    if(!this.rows.size){
      $('character-attributes').replaceChildren(...attributes.map(([key,label,hint])=>{
        const row=document.createElement('article'),info=document.createElement('div'),title=document.createElement('strong'),small=document.createElement('small'),button=document.createElement('button');
        small.textContent=hint;info.append(title,small);button.dataset.attribute=key;button.textContent='+١';button.setAttribute('aria-label',`زيادة ${label}`);
        this.rows.set(key,{title,button});row.append(info,button);return row;
      }));
    }
    for(const [key,label] of attributes){
      const {title,button}=this.rows.get(key);
      text(title,`${label} ${n(dev.attributes[key])} · الموزّع +${n(dev.allocated[key])}`);
      button.disabled=this.loading||!q.canAllocate(key);
    }
    text($('combat-mastery-hint'),`تزداد خبرة فئتك بالضرر الفعلي على عدو حي، حتى حد صحته لكل مواجهة. كل مستوى إتقان يزيد الضرر ${n(dev.rules.mastery_damage_percent)}٪ مع تقريب الضرر للأعلى.`);
    text($('baker-mastery-hint'),`اكتمال عقد الخباز يمنح ${n(dev.rules.baker_xp_per_job)} خبرة مهنية فقط. البداية والعمل المرفوض واستلام الأجر لا تمنح خبرة إضافية. رتبة تجريبية؛ الأجر والمواد وزمن الخَبز كما هي.`);
    const s=dev.effective;
    text($('character-derived'),`الصحة القصوى ${n(s.hp)} · التحمل ${n(s.st)} · الطاقة ${n(s.mp)} · الضرر الأساسي ${n(dev.basic_damage)} · سرعة الحركة ${n(s.speed)} · مهلة الضربة ${n(s.rate/1000)}ث · تجدد التحمل ${n(s.st_regen)}/ث`);
    const masterySignature=JSON.stringify([dev.combat,dev.combat_goals,dev.baker,dev.baker_goal,kind]);
    if(masterySignature!==this.masterySignature){
      this.masterySignature=masterySignature;
      $('character-mastery').replaceChildren(...Object.entries(dev.combat).map(([id,value])=>this.mastery(view.classes[id].name,value,dev.combat_goals[id],id===kind)));
      $('character-baker').replaceChildren(this.mastery('الخباز',dev.baker,dev.baker_goal));
    }
    text($('character-rules'),view.combat.status==='village'?`كل مستوى قتالي يمنح ${n(dev.rules.points_per_level)} نقاط. التوزيع نهائي داخل الجلسة ويحافظ على نسبة الموارد.`:'عد إلى القرية لتوزيع النقاط. يمكنك متابعة تقدمك هنا أثناء القتال.');
  }
  mastery(label,value,goal,active=false){
    const row=document.createElement('article'),title=document.createElement('strong'),caption=document.createElement('small'),bar=document.createElement('progress');
    title.textContent=`${label}${active?' · الفئة الحالية':''} — إتقان ${n(value.level)}`;
    caption.textContent=goal?`${n(value.xp)} من ${n(goal)} للمستوى التالي`:'بلغت الحد التجريبي';
    bar.max=goal||1;bar.value=goal?value.xp:1;bar.setAttribute('aria-label',`تقدم إتقان ${label}`);
    row.append(title,caption,bar);return row;
  }
}
