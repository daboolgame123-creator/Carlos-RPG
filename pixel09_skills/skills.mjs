export const domains = [
  {id:'combat', name:'القتال', initialMastery:2, color:'#e4bb74'},
  {id:'craft', name:'المهن', initialMastery:1, color:'#b4ce91'},
  {id:'survival', name:'الاستكشاف والبقاء', initialMastery:2, color:'#91c9bb'},
];

// Positions describe only the tree layout. Requirements are evaluated independently.
export const skills = [
  {id:'arms', domain:'combat', row:0, lane:0, name:'إتقان الأسلحة', cost:1, requires:[],
    benefit:'يزيد ضرر الضربات الأساسية للأسلحة التي تتقنها بنسبة ٥٪.'},
  {id:'combo', domain:'combat', row:1, lane:0, name:'ضربة متتابعة', cost:2, mastery:2, requires:['arms'],
    benefit:'تفتح ضربة خاصة من ضربتين. تُضيف الثانية ٣٠٪ من ضرر الأولى.'},
  {id:'dodge', domain:'combat', row:1, lane:1, name:'خطوة مراوغة', cost:1, requires:['arms'],
    benefit:'تخفض تكلفة المراوغة بمقدار ٣ نقاط تحمّل.'},
  {id:'rune', domain:'combat', row:2, lane:0, name:'نبضة سحرية', cost:3, mastery:4, requires:['combo'],
    benefit:'تفتح نبضة سحرية قصيرة المدى تصيب عدة أهداف مقابل ١٨ نقطة طاقة.'},
  {id:'guard', domain:'combat', row:2, lane:1, name:'صدّ محسوب', cost:2, mastery:3, requires:['dodge'],
    benefit:'تخفض تكلفة الصد الناجح بمقدار ٤ نقاط تحمّل.'},

  {id:'tools', domain:'craft', row:0, lane:0, name:'أساسيات الحرفة', cost:1, requires:[],
    benefit:'تفتح صنع الأدوات البسيطة من مواد الحرف المتاحة.'},
  {id:'forge', domain:'craft', row:1, lane:0, name:'حدادة ميدانية', cost:1, requires:['tools'],
    benefit:'تفتح وصفة صناعة النصل الحديدي عند منضدة الحدادة.'},
  {id:'trade', domain:'craft', row:1, lane:1, name:'فطنة تاجر', cost:1, requires:['tools'],
    benefit:'تعرض مقارنة عروض السوق المحلي قبل الصفقة.'},
  {id:'repair', domain:'craft', row:2, lane:0, name:'صيانة متقنة', cost:2, mastery:3, requires:['forge'],
    benefit:'تزيد المتانة القصوى ١٠٪، وترفع فرصة الإصلاح الذاتي ١٥ نقطة مئوية.'},
  {id:'deal', domain:'craft', row:2, lane:1, name:'صفقة رابحة', cost:2, mastery:4, requires:['trade'],
    benefit:'تخفض رسوم الصفقات المحلية بمقدار نحاسية واحدة، حتى حد الصفر.'},

  {id:'gather', domain:'survival', row:0, lane:0, name:'جمع الموارد', cost:1, requires:[],
    benefit:'يتيح جمع الأعشاب والألياف من مواضعها المعروفة.'},
  {id:'hunt', domain:'survival', row:1, lane:0, name:'تعقّب الطرائد', cost:2, mastery:2, requires:['gather'],
    benefit:'يكشف آثار الطرائد القريبة لتسهيل تتبعها.'},
  {id:'traces', domain:'survival', row:1, lane:1, name:'قراءة الآثار', cost:1, requires:['gather'],
    benefit:'يساعد على تمييز دلائل الطرق والمواضع المهجورة.'},
  {id:'rations', domain:'survival', row:2, lane:0, name:'مؤونة الطريق', cost:2, mastery:3, requires:['hunt'],
    benefit:'تمتد مدة أثر مؤونة السفر بنسبة ٢٠٪.'},
  {id:'treasure', domain:'survival', row:2, lane:1, name:'حاسة الكنوز', cost:3, mastery:4, requires:['traces'],
    benefit:'تظهر علامة عند الاقتراب من مخبأ اكتشفت دليله مسبقًا.'},
];

export const skillById = new Map(skills.map(skill => [skill.id, skill]));
export const maxMastery = 5;

export function newSample() {
  return {
    points:7,
    mastery:Object.fromEntries(domains.map(domain => [domain.id, domain.initialMastery])),
    acquired:new Set(['arms']),
  };
}

export function requirementsFor(state, skill) {
  return [
    ...skill.requires.map(id => ({kind:'skill', id, met:state.acquired.has(id)})),
    ...(skill.mastery ? [{
      kind:'mastery', current:state.mastery[skill.domain],
      required:skill.mastery, met:state.mastery[skill.domain] >= skill.mastery,
    }] : []),
  ];
}

export function skillStatus(state, skill) {
  if (state.acquired.has(skill.id)) return 'acquired';
  if (state.points < skill.cost || requirementsFor(state, skill).some(requirement => !requirement.met)) {
    return 'locked';
  }
  return 'available';
}

export function acquire(state, id) {
  const skill = skillById.get(id);
  if (!skill || skillStatus(state, skill) !== 'available') return false;
  state.points -= skill.cost;
  state.acquired.add(id);
  return true;
}

export function practice(state, domain) {
  if (!Object.hasOwn(state.mastery, domain) || state.mastery[domain] >= maxMastery) return false;
  state.mastery[domain] += 1;
  return true;
}
