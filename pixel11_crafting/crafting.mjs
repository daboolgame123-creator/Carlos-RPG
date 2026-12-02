// Quantities, durations and quality bonuses belong to the prototype.
export const materials = {
  iron:{name:'حديد', icon:'iron'},
  refinedIron:{name:'حديد منقّى', icon:'iron'},
  wood:{name:'خشب', icon:'wood'},
  leather:{name:'جلد', icon:'leather'},
  toughLeather:{name:'جلد مختار', icon:'leather'},
  kit:{name:'مواد الصناعة', icon:'kit'},
};

export const recipes = [
  {id:'sword', name:'سيف الحارس', group:'سلاح', icon:'sword', level:2, duration:3600,
    ingredients:{iron:3, wood:1}, refined:['iron','refinedIron'],
    stat:'الضرر', value:25, detail:'سيف قصير متوازن للحارس أو المسافر.'},
  {id:'spear', name:'رمح الطليعة', group:'سلاح', icon:'spear', level:2, duration:3000,
    ingredients:{wood:2, iron:2}, refined:['iron','refinedIron'],
    stat:'الضرر', value:23, detail:'رأس حديدي ومقبض طويل للضرب من مسافة.'},
  {id:'vest', name:'سترة الكشّاف', group:'درع', icon:'vest', level:1, duration:2900,
    ingredients:{leather:3, kit:1}, refined:['leather','toughLeather'],
    stat:'الحماية', value:6, detail:'سترة مرنة تترك مجالًا واسعًا للحركة.'},
  {id:'mail', name:'درع الحلقات', group:'درع', icon:'mail', level:4, duration:4400,
    ingredients:{iron:5, leather:2, kit:2}, refined:['iron','refinedIron'],
    stat:'الحماية', value:13, detail:'حلقات معدنية فوق بطانة جلدية لحماية أكبر.'},
  {id:'axe', name:'فأس الحطّاب', group:'أداة', icon:'axe', level:2, duration:3200,
    ingredients:{iron:2, wood:2}, refined:['iron','refinedIron'],
    stat:'كفاءة القطع', value:15, detail:'فأس لجمع الخشب وصنع مقابض الأدوات.'},
  {id:'hammer', name:'مطرقة الورشة', group:'أداة', icon:'hammer', level:1, duration:2600,
    ingredients:{iron:2, wood:1, kit:1}, refined:['iron','refinedIron'],
    stat:'كفاءة الطرق', value:12, detail:'مطرقة خفيفة لتشكيل المعدن وتثبيت المسامير.'},
];

export const recipeById = new Map(recipes.map(recipe => [recipe.id, recipe]));
export const qualityNames = ['عادية','متينة','متقنة'];
export const maxMastery = 5;

export function newSample() {
  return {
    mastery:2,
    stock:{iron:6, refinedIron:3, wood:5, leather:3, toughLeather:2, kit:1},
    items:[{id:1, recipeId:'spear', quality:0, value:23, durability:42, used:{wood:2, iron:2}}],
    nextId:2,
    job:null,
  };
}

export function preview(state, recipeId, grade) {
  const recipe = recipeById.get(recipeId);
  if (!recipe || !['standard','refined'].includes(grade)) return null;
  const useRefined = grade === 'refined';
  const [base, alternative] = recipe.refined;
  const ingredients = Object.entries(recipe.ingredients).map(([id, count]) => {
    const material = useRefined && id === base ? alternative : id;
    const available = state.stock[material];
    return {material, count, available, missing:Math.max(0, count - available)};
  });
  const skillMet = state.mastery >= recipe.level;
  const masteryForQuality = Math.min(maxMastery, recipe.level + 2);
  const quality = Number(useRefined) + Number(state.mastery >= masteryForQuality);
  return {
    ingredients, skillMet, quality, masteryForQuality,
    value:Math.round(recipe.value * (1 + quality * .2)),
    durability:[66,83,100][quality],
    ready:skillMet && !state.job && ingredients.every(material => material.missing === 0),
  };
}

export function startCraft(state, recipeId, grade, now) {
  const planned = preview(state, recipeId, grade);
  if (!planned?.ready || !Number.isFinite(now) || now < 0) return false;
  const used = Object.fromEntries(planned.ingredients.map(({material,count}) => [material,count]));
  for (const [id,count] of Object.entries(used)) state.stock[id] -= count;
  state.job = {
    recipeId, used, quality:planned.quality, value:planned.value, durability:planned.durability,
    start:now, due:now + recipeById.get(recipeId).duration,
  };
  return true;
}

export function finishCraft(state, now) {
  if (!state.job || !Number.isFinite(now) || now < state.job.due) return null;
  const {recipeId, used, quality, value, durability} = state.job;
  const item = {id:state.nextId++, recipeId, used, quality, value, durability};
  state.items.push(item);
  state.job = null;
  return item;
}

export function salvageYield(item) {
  return Object.fromEntries(Object.entries(item.used)
    .filter(([,count]) => count >= 2)
    .map(([id,count]) => [id, Math.floor(count / 2)]));
}

export function dismantle(state, id) {
  const index = state.items.findIndex(item => item.id === id);
  if (state.job || index === -1) return null;
  const [item] = state.items.splice(index, 1);
  const recovered = salvageYield(item);
  for (const [material,count] of Object.entries(recovered)) state.stock[material] += count;
  return recovered;
}

export function practice(state) {
  if (state.job || state.mastery >= maxMastery) return false;
  state.mastery += 1;
  return true;
}
