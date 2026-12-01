const $=id=>document.getElementById(id);
const number=new Intl.NumberFormat('ar-IQ',{maximumFractionDigits:2});
const n=value=>number.format(value);
const attributes=[
  ['strength','القوة','تزيد ضرر الأسلحة، وتأثيرها أقل على السحر.'],
  ['vitality','الحيوية','تزيد الحد الأقصى للصحة.'],
  ['agility','الرشاقة','تزيد سرعة الحركة والضربات في القتال.'],
  ['intelligence','الذكاء','يقوّي السحر والشفاء، وقدرات الفئات الأخرى.'],
  ['endurance','التحمل','يزيد مخزون التحمل وسرعة تجدده.'],
];

export class CharacterPanel{
  constructor(command){
    this.command=command;this.pending=false;
    $('close-character').onclick=()=>$('character-dialog').close();
    $('character-attributes').addEventListener('click',async event=>{
      const attribute=event.target.dataset.attribute;
      if(!attribute||this.pending||!this.view?.development)return;
      const spent=Object.values(this.view.development.allocated).reduce((a,b)=>a+b,0);
      this.pending=true;this.render(true);
      try{
        const ok=await this.command({action:'character_allocate',attribute,expected_spent:spent});
        $('character-notice').textContent=ok?'وُزّعت نقطة التطوير.':'تعذر التوزيع؛ تحقق من النقاط وموقعك ثم أعد المحاولة.';
      }finally{this.pending=false;this.render(true);}
    });
  }
  consume(view){this.view=view;if($('character-dialog').open)this.render();}
  open(){this.signature=null;this.render();$('character-dialog').showModal();}
  render(force=false){
    const view=this.view,dev=view?.development;
    if(!dev){$('character-summary').textContent='اختر فئتك لتهيئة الشخصية.';return;}
    const signature=JSON.stringify([dev,view.progress,view.combat?.class_id,view.combat?.status,this.pending]);
    if(!force&&signature===this.signature)return;this.signature=signature;
    const kind=view.combat.class_id,cls=view.classes[kind],p=view.progress;
    $('character-summary').textContent=`${cls.name} · المستوى القتالي ${n(p.level)} · نقاط متاحة ${n(dev.points)}`;
    $('character-xp-label').textContent=`خبرة المستوى ${n(p.xp_current)} من ${n(p.xp_goal)}`;
    $('character-xp').max=p.xp_goal;$('character-xp').value=p.xp_current;
    $('character-attributes').replaceChildren(...attributes.map(([key,label,hint])=>{
      const row=document.createElement('article'),info=document.createElement('div'),title=document.createElement('strong'),small=document.createElement('small'),button=document.createElement('button');
      title.textContent=`${label} ${n(dev.attributes[key])} · الموزّع +${n(dev.allocated[key])}`;small.textContent=hint;
      info.append(title,small);button.dataset.attribute=key;button.textContent='+١';button.setAttribute('aria-label',`زيادة ${label}`);
      button.disabled=this.pending||dev.points<1||dev.allocated[key]>=dev.attribute_cap||view.combat.status!=='village';
      row.append(info,button);return row;
    }));
    $('combat-mastery-hint').textContent=`تزداد خبرة فئتك بالضرر الفعلي على عدو حي، حتى حد صحته لكل مواجهة. كل مستوى إتقان يزيد الضرر ${n(dev.rules.mastery_damage_percent)}٪ مع تقريب الضرر للأعلى.`;
    $('baker-mastery-hint').textContent=`اكتمال عقد الخباز يمنح ${n(dev.rules.baker_xp_per_job)} خبرة مهنية فقط. البداية والعمل المرفوض واستلام الأجر لا تمنح خبرة إضافية. رتبة تجريبية؛ الأجر والمواد وزمن الخَبز كما هي.`;
    const s=dev.effective;
    $('character-derived').textContent=`الصحة القصوى ${n(s.hp)} · التحمل ${n(s.st)} · الطاقة ${n(s.mp)} · الضرر الأساسي ${n(dev.basic_damage)} · سرعة الحركة ${n(s.speed)} · مهلة الضربة ${n(s.rate/1000)}ث · تجدد التحمل ${n(s.st_regen)}/ث`;
    $('character-mastery').replaceChildren(...Object.entries(dev.combat).map(([id,value])=>this.mastery(view.classes[id].name,value,dev.combat_goals[id],id===kind)));
    $('character-baker').replaceChildren(this.mastery('الخباز',dev.baker,dev.baker_goal));
    $('character-rules').textContent=view.combat.status==='village'?`كل مستوى قتالي يمنح ${n(dev.rules.points_per_level)} نقاط. التوزيع نهائي داخل الجلسة ويحافظ على نسبة الموارد.`:'عد إلى القرية لتوزيع النقاط. يمكنك متابعة تقدمك هنا أثناء القتال.';
  }
  mastery(label,value,goal,active=false){
    const row=document.createElement('article'),title=document.createElement('strong'),text=document.createElement('small'),bar=document.createElement('progress');
    title.textContent=`${label}${active?' · الفئة الحالية':''} — إتقان ${n(value.level)}`;
    text.textContent=goal?`${n(value.xp)} من ${n(goal)} للمستوى التالي`:'بلغت الحد التجريبي';
    bar.max=goal||1;bar.value=goal?value.xp:1;bar.setAttribute('aria-label',`تقدم إتقان ${label}`);
    row.append(title,text,bar);return row;
  }
}
