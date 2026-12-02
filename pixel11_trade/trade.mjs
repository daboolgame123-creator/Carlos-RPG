// Fixed offers for two fictional stalls. No price updates, production or restocking.
export const products = [
  {id:'wheat', name:'قمح', type:'غذاء', detail:'حبوب للطحن والخبز.'},
  {id:'bread', name:'خبز', type:'غذاء', detail:'خبز طازج من مخبز القرية.'},
  {id:'iron', name:'حديد', type:'مادة', detail:'سبائك صغيرة لأعمال الحدادة.'},
  {id:'wood', name:'خشب', type:'مادة', detail:'قطع خشب للأدوات والمقابض.'},
  {id:'herbs', name:'أعشاب', type:'مادة', detail:'أعشاب مجففة للاستعمال في الوصفات.'},
  {id:'leather', name:'جلود', type:'مادة', detail:'جلد مدبوغ لصناعة الدروع والحقائب.'},
  {id:'kit', name:'مواد الصناعة', type:'مادة', detail:'حزمة خيط ومسامير لصناعة الأدوات وصيانتها.'},
  {id:'sword', name:'سيف الحارس', type:'معدات', detail:'سيف متوازن للضربات القريبة.',
    preview:[['النوع','سيف'],['الندرة','غير شائع'],['الضرر','٢٧'],['المدى','٦٢ بكسل'],['مهلة الضربة','٠٫٥٤ ث'],['المتانة','٦٤٪']]},
  {id:'vest', name:'سترة الكشّاف', type:'معدات', detail:'درع خفيف يترك لك مجالًا للمراوغة.',
    preview:[['النوع','درع خفيف'],['الندرة','عادي'],['الحماية','٦'],['أثر الحركة','٠٪'],['أثر المراوغة','+١٢٪'],['المتانة','٨٤٪']]},
];

// Each offer lists the player's buy price, sell price and opening stock.
export const stores = [
  {id:'salma', name:'سلمى', job:'خبّازة وبائعة مؤن', place:'دكّان المخبز', budget:42,
    offers:{
      wheat:[3,2,8], bread:[3,2,6], iron:[9,5,0], wood:[6,3,3], herbs:[4,2,5],
      leather:[8,4,1], kit:[7,4,0], sword:[28,15,1], vest:[19,10,2],
    },
    reasons:{bread:'قرب الفرن يخفّض كلفة نقل الخبز.', iron:'تأخرت دفعة المنجم، ونفد المخزون السابق.', kit:'استُخدمت الحزمة الأخيرة لإصلاح أدوات المخبز.'}},
  {id:'najib', name:'نجيب', job:'تاجر أدوات ومواد', place:'دكّان السوق', budget:32,
    offers:{
      wheat:[4,2,4], bread:[5,3,3], iron:[7,4,5], wood:[4,2,8], herbs:[3,1,0],
      leather:[6,3,4], kit:[5,3,6], sword:[25,14,2], vest:[22,12,0],
    },
    reasons:{bread:'يشمل سعر الخبز أجرة نقله من المخبز.', iron:'تسلّم التاجر دفعة حديد مباشرة من المنجم.',
      herbs:'زاد الطلب على الأعشاب مع بداية موسم السفر.', vest:'بيعت السترة الأخيرة قبل وصول دفعة الخيّاط.'}},
];

export const productById = new Map(products.map(product => [product.id, product]));
export const storeById = new Map(stores.map(store => [store.id, store]));

export function newSample() {
  return {
    copper:36,
    bag:{wheat:3, herbs:4, leather:2, wood:1},
    stores:Object.fromEntries(stores.map(store => [store.id, {
      copper:store.budget,
      stock:Object.fromEntries(products.map(({id}) => [id, store.offers[id][2]])),
      soldOut:{},
    }])),
  };
}

export function quote(state, storeId, productId, mode) {
  const store = storeById.get(storeId);
  if (!store || !productById.has(productId) || !['buy','sell'].includes(mode)) return null;
  const stall = state.stores[storeId];
  const [ask, bid] = store.offers[productId];
  const buying = mode === 'buy';
  const unit = buying ? ask : bid;
  const available = buying ? stall.stock[productId] : state.bag[productId] ?? 0;
  const funds = buying ? state.copper : stall.copper;
  return {unit, available, funds, max:Math.min(available, Math.floor(funds / unit))};
}

export function transact(state, storeId, productId, mode, quantity) {
  const offer = quote(state, storeId, productId, mode);
  if (!offer || !Number.isSafeInteger(quantity) || quantity < 1 || quantity > offer.max) return false;
  const stall = state.stores[storeId];
  const moved = mode === 'buy' ? quantity : -quantity;
  const total = offer.unit * moved;
  state.copper -= total;
  stall.copper += total;
  state.bag[productId] = (state.bag[productId] ?? 0) + moved;
  stall.stock[productId] -= moved;
  if (stall.stock[productId] === 0) stall.soldOut[productId] = 'بيعت آخر وحدات هذه الدفعة في المتجر.';
  else delete stall.soldOut[productId];
  return true;
}

export function stockReason(state, storeId, productId) {
  const stall = state.stores[storeId];
  const reason = storeById.get(storeId).reasons[productId];
  if (stall.stock[productId] > 0) return reason && storeById.get(storeId).offers[productId][2] > 0 ? reason : '';
  return stall.soldOut[productId] || reason || 'نفدت الدفعة المعروضة.';
}
