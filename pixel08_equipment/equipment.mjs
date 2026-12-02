// Sample data only. Stable IDs let the interface consume an engine projection later.
export const rarities = {
  common: 'عادي', uncommon: 'غير شائع', rare: 'نادر',
  epic: 'ملحمي', legendary: 'أسطوري',
};

export const classes = {
  warrior: {name:'المحارب', repair:75, mastery:{sword:100, axe:100, dagger:80, spear:95, bow:70, staff:65}},
  ranger: {name:'الرامي', repair:70, mastery:{sword:75, axe:65, dagger:90, spear:80, bow:100, staff:65}},
  mage: {name:'الساحر', repair:65, mastery:{sword:65, axe:60, dagger:75, spear:65, bow:75, staff:100}},
  goblin: {name:'الكوبلن', repair:85, mastery:{sword:80, axe:70, dagger:100, spear:70, bow:85, staff:70}},
};

export const items = [
  {id:'iron-sword', sprite:'sword', name:'سيف الحارس', family:'sword', type:'سيف', rarity:'uncommon', slot:'weapon',
    stats:{damage:27, reach:62, interval:540}, durability:64,
    use:'ضربة قريبة متوازنة بين قوة الإصابة وسرعة تكرارها.'},
  {id:'woodland-axe', sprite:'axe', name:'فأس الحطّاب', family:'axe', type:'فأس', rarity:'common', slot:'weapon',
    stats:{damage:35, reach:54, interval:860}, durability:91,
    use:'ضربة قريبة قوية بمهلة أطول بين الضربات.'},
  {id:'trail-dagger', sprite:'dagger', name:'خنجر الدرب', family:'dagger', type:'خنجر', rarity:'common', slot:'weapon',
    stats:{damage:17, reach:37, interval:350}, durability:86,
    use:'طعنات متقاربة تصلح للمسافة القصيرة.'},
  {id:'watch-spear', sprite:'spear', name:'رمح الطليعة', family:'spear', type:'رمح', rarity:'rare', slot:'weapon',
    stats:{damage:25, reach:96, interval:700}, durability:39,
    use:'طعن خطي يمنحك أبعد مدى بين الأسلحة القريبة.'},
  {id:'ash-bow', sprite:'bow', name:'قوس الدردار', family:'bow', type:'قوس', rarity:'rare', slot:'weapon',
    stats:{damage:23, reach:320, interval:690}, durability:72,
    use:'سهم بعيد المدى يحافظ على المسافة.'},
  {id:'amethyst-staff', sprite:'staff', name:'عصا الجمشت', family:'staff', type:'عصا سحرية', rarity:'epic', slot:'weapon',
    stats:{damage:34, reach:270, interval:980}, durability:0,
    use:'مقذوف سحري قوي بمدى أقل من القوس وتكرار أبطأ.'},
  {id:'dawn-blade', sprite:'dawn-sword', name:'نصل الفجر', family:'sword', type:'سيف', rarity:'legendary', slot:'weapon',
    stats:{damage:24, reach:83, interval:780}, durability:100,
    use:'نصل أطول من سيف الحارس، يضحي بالضرر وسرعة التكرار مقابل المدى.'},
  {id:'scout-vest', sprite:'light-armor', name:'سترة الكشّاف', type:'درع خفيف', rarity:'common', slot:'armor',
    stats:{defense:6, movement:0, evade:12}, durability:84,
    use:'حماية خفيفة تترك الحركة كاملة وتسهّل المراوغة.'},
  {id:'ring-mail', sprite:'medium-armor', name:'درع الحلقات', type:'درع متوسط', rarity:'uncommon', slot:'armor',
    stats:{defense:13, movement:-6, evade:4}, durability:54,
    use:'حماية وسطية مقابل قدر محدود من سرعة الحركة والمراوغة.'},
  {id:'gate-plate', sprite:'heavy-armor', name:'صفيحة الحصن', type:'درع ثقيل', rarity:'epic', slot:'armor',
    stats:{defense:22, movement:-15, evade:-8}, durability:23,
    use:'الحماية الأعلى، مع أثر واضح في الحركة والمراوغة.'},
];

export const catalog = Object.fromEntries(items.map(item => [item.id, item]));

export function newSample() {
  return {
    classId:'warrior',
    equipped:{weapon:'trail-dagger', armor:'scout-vest'},
    durability:Object.fromEntries(items.map(item => [item.id, item.durability])),
    materials:6,
    copper:18,
  };
}

export function statsFor(state, item) {
  if (!item) return null;
  const character = classes[state.classId];
  const condition = Math.min(1, state.durability[item.id] / 60);
  if (item.slot === 'armor') {
    return {...item.stats, defense:Math.round(item.stats.defense * condition)};
  }
  const mastery = character.mastery[item.family];
  return {...item.stats, damage:Math.round(item.stats.damage * condition * mastery / 100), mastery};
}

export function toggleEquip(state, id) {
  const item = catalog[id];
  if (!Object.hasOwn(catalog, id)) return false;
  if (state.equipped[item.slot] === id) {
    state.equipped[item.slot] = null;
    return true;
  }
  if (state.durability[id] === 0) return false;
  state.equipped[item.slot] = id;
  return true;
}

export function repairQuote(state, id) {
  const missing = 100 - state.durability[id];
  return {
    materials:2, chance:classes[state.classId].repair,
    restoration:Math.min(42, missing),
    copper:missing > 0 ? Math.ceil(missing / 10) + 2 : 0,
  };
}

export function repair(state, id, method, roll = Math.random) {
  if (!Object.hasOwn(catalog, id) || !['self','smith'].includes(method)) return 'unavailable';
  const quote = repairQuote(state, id);
  if (!quote.restoration) return 'unavailable';
  if (method === 'smith') {
    if (state.copper < quote.copper) return 'unavailable';
    state.copper -= quote.copper;
    state.durability[id] = 100;
    return 'restored';
  }
  if (state.materials < quote.materials) return 'unavailable';
  state.materials -= quote.materials;
  if (roll() * 100 >= quote.chance) return 'failed';
  state.durability[id] += quote.restoration;
  return 'restored';
}
