// A fixed, linked set of notices. Moving the clock only reveals authored entries.
export const lastDay = 4;
export const regions = {
  village:'عين الصفا',
  road:'طريق الممر',
  south:'درب الجنوب',
};
export const types = {
  shop:{name:'الدكاكين', label:'خبر دكّان'},
  market:{name:'السلع والأسعار', label:'سوق'},
  work:{name:'العمل', label:'فرصة عمل'},
  trade:{name:'التجارة', label:'فرصة تجارة'},
  supply:{name:'التوريد', label:'طلب توريد'},
  danger:{name:'التحذيرات', label:'تحذير طريق'},
  help:{name:'المساعدة', label:'طلب مساعدة'},
  bounty:{name:'المطلوبون', label:'إعلان مكافأة'},
};

export const notices = [
  {id:'wolves', day:1, region:'road', place:'ممرّ الحجارة', type:'danger',
    title:'ذئاب عند ممرّ الحجارة', brief:'توقفت العربات قرب الممر بعد ظهور ذئاب على الطريق.',
    cause:'رأى الرعاة قطيعًا قرب العربات عند الفجر.', result:'أجّل السائقون رحلات الحمولة إلى عين الصفا.',
    action:'اتبع الدرب الجنوبي أو اسأل الحارس عند البوابة الشرقية عن آخر مشاهدة.', until:3},
  {id:'bakery-open', day:1, region:'village', place:'قرب بئر عين الصفا', type:'shop',
    title:'سلمى تفتتح بسطة للخبز', brief:'تُعرض أرغفة الفرن عند البئر صباحًا.',
    cause:'ازداد مرور المسافرين قرب البئر.', result:'صارت المؤن متاحة عند البئر إلى جانب المخبز.',
    action:'اشتر مؤونة الطريق من سلمى صباحًا في البسطة.'},
  {id:'help-well', day:1, region:'village', place:'بئر عين الصفا', type:'help',
    title:'هدى تحتاج يدًا عند البئر', brief:'انقطع حبل الدلو قبل جولة توزيع الماء.',
    cause:'تآكل الحبل القديم عند البكرة.', result:'تأخرت جولة الماء حتى يصل حبل بديل.',
    action:'أحضر حبلًا إلى هدى عند البئر. تعرض رغيفين شكرًا على المساعدة.', until:2},
  {id:'wood-order', day:1, region:'village', place:'مخبز سلمى', type:'supply',
    title:'حطب مطلوب للفرن', brief:'تحتاج سلمى حطبًا قبل دفعة الخبز المسائية.',
    cause:'زاد الخَبز بعد افتتاح البسطة.', result:'المخبز مستعد لدفع ست نحاسيات مقابل ثلاث قطع خشب.',
    action:'سلّم ثلاث قطع خشب لسلمى في المخبز قبل نهاية اليوم الثالث.', until:3, related:['bakery-open']},

  {id:'iron-price', day:2, region:'village', place:'دكّان نجيب', type:'market',
    title:'الحديد يقلّ وسعره يرتفع', brief:'السبيكة في دكّان نجيب بعشر نحاسيات بعد أن كانت بسبع.',
    cause:'لم تعبر شحنة المنجم ممرّ الحجارة.', result:'تبقت سبائك قليلة، وارتفع سعرها من ٧ إلى ١٠ نحاسيات.',
    action:'قارن السعر عند نجيب بعرض شراء عادل قبل أن تبيع مخزونك.', until:3, related:['wolves']},
  {id:'wolf-bounty', day:2, region:'road', place:'البوابة الشرقية', type:'bounty',
    title:'مطلوب ذئب الممرّ الرمادي', brief:'يعرض الحارس مكافأة مقابل إبعاد الذئب عن طريق التجار.',
    cause:'قاد الذئب القطيع إلى الطريق أكثر من مرة.', result:'خُصصت مكافأة قدرها ١٢ نحاسية عند ثبوت زوال الخطر.',
    action:'اسأل الحارس عند البوابة الشرقية عن آخر أثر للذئب والمكافأة.', until:3, related:['wolves']},
  {id:'smith-strain', day:2, region:'village', place:'ورشة عادل', type:'shop',
    title:'عادل يقلّص عمل الورشة', brief:'يتوقف صنع القطع الجديدة بينما تكفي المواد للإصلاحات الصغيرة.',
    cause:'تأخرت شحنة الحديد وازدادت كلفة السبائك المتبقية.', result:'يقبل عادل إصلاح الأدوات الصغيرة حتى نفاد السبيكة الأخيرة.',
    action:'إن كانت لديك أداة خفيفة تحتاج إصلاحًا، اسأل عادل عن مكان في دور اليوم.', until:2, related:['iron-price']},
  {id:'iron-order', day:2, region:'village', place:'ورشة عادل', type:'supply',
    title:'عادل يطلب سبائك للورشة', brief:'ثلاث سبائك تكفي لإكمال الطلبات المؤجلة.',
    cause:'تأخر الحديد ووصل مخزون الورشة إلى آخر سبيكة.', result:'يعرض عادل ٢٤ نحاسية مقابل ثلاث سبائك.',
    action:'اعرض ثلاث سبائك على عادل قبل إغلاق الورشة المؤقت.', until:2, related:['iron-price','smith-strain']},

  {id:'smith-closed', day:3, region:'village', place:'ورشة عادل', type:'shop',
    title:'ورشة عادل تغلق مؤقتًا', brief:'نفد الحديد وتوقف استقبال أعمال الحدادة.',
    cause:'لم يصل الحديد الكافي قبل انتهاء المخزون.', result:'توقفت الإصلاحات والطلبات حتى وصول الشحنة البديلة.',
    action:'اسأل ناقلي الدرب الجنوبي عن موعد الشحنة، أو ارجع إلى اللوحة غدًا.', until:3, related:['iron-order']},
  {id:'south-trade', day:3, region:'south', place:'محطة الدرب الجنوبي', type:'trade',
    title:'العربات تشتري مؤونة للدرب', brief:'اختارت القافلة الطريق الأطول وتحتاج أرغفة إضافية.',
    cause:'اتجهت العربات جنوبًا لتجاوز الممرّ المتعطل.', result:'يعرض السائق خمسة نحاسيات للرغيف عند محطة الدرب.',
    action:'اعرض الخبز عند المحطة قبل مغادرة القافلة في نهاية اليوم الثالث.', until:3, related:['wolves','bakery-open']},

  {id:'smith-reopens', day:4, region:'village', place:'ورشة عادل', type:'shop',
    title:'تفتح الورشة من جديد', brief:'وصل الحديد من الدرب الجنوبي واستؤنفت الإصلاحات.',
    cause:'أوصل الناقلون شحنة حديد عبر الطريق البديل.', result:'استقبل عادل المعدات المتأخرة وانخفض سعر السبيكة إلى ٨ نحاسيات.',
    action:'خذ المعدات المتضررة إلى عادل واستفسر عن العمل الجديد.', related:['smith-closed','south-trade']},
  {id:'bakery-busy', day:4, region:'village', place:'مخبز سلمى', type:'shop',
    title:'ازدهار المخبز بعد عبور القافلة', brief:'زاد بيع الخبز ووسّعت سلمى ساعات البسطة.',
    cause:'اشترى سائقو الدرب الجنوبي مؤونتهم من المخبز.', result:'أصبحت البسطة قرب البئر مفتوحة حتى المساء.',
    action:'اشتر مؤونة مسائية من البسطة قبل رحلة الغد.', related:['bakery-open','south-trade']},
  {id:'smith-work', day:4, region:'village', place:'ورشة عادل', type:'work',
    title:'فرصة عمل في فرز الحديد', brief:'يحتاج عادل مساعدًا لفرز الشحنة الجديدة.',
    cause:'وصلت الشحنة كلها دفعة واحدة.', result:'يعرض عادل خمس نحاسيات لقاء فرز المواد في الوردية.',
    action:'قابل عادل عند الورشة نهارًا للتقدم إلى الوردية.', related:['smith-reopens']},
];

export const noticeById = new Map(notices.map(notice => [notice.id, notice]));

export function shownNotices(day, region = 'all', type = 'all') {
  return notices.filter(notice => notice.day <= day &&
    (region === 'all' || region === notice.region) &&
    (type === 'all' || type === notice.type)
  ).sort((a, b) => b.day - a.day);
}

export function relatedNotices(day, id) {
  const source = noticeById.get(id);
  if (!source || source.day > day) return [];
  const previous = source.related ?? [];
  return shownNotices(day).filter(notice =>
    previous.includes(notice.id) || notice.related?.includes(id));
}

export function opportunityOpen(notice, day) {
  return day >= notice.day && (notice.until === undefined || day <= notice.until);
}
