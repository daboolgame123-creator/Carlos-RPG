// Presentation coordinates only; all destinations, roads and times come from Python.
// Camera bounds and anchored zoom follow the pixel_world_map atlas prototype.
export const ATLAS_SIZE={width:720,height:480};
export const ATLAS_POINTS={market:{x:286,y:291},bakery:{x:135,y:188},home:{x:141,y:331},
  farm:{x:410,y:367},well:{x:286,y:257},glade:{x:650,y:170},
  iron_mine:{x:563,y:122},smithy:{x:470,y:182},charcoal_kiln:{x:225,y:155},lumberyard:{x:65,y:247}};

export function boundedPan(x,y,scale,width,height){
  const clamp=(value,art,available)=>art<=available?(available-art)/2:Math.max(available-art,Math.min(0,value));
  return {x:clamp(x,ATLAS_SIZE.width*scale,width),y:clamp(y,ATLAS_SIZE.height*scale,height)};
}
export function playerMapPoint(view){
  const trip=view?.journey;
  if(trip){
    const a=ATLAS_POINTS[trip.origin],b=ATLAS_POINTS[trip.destination];
    if(!a||!b||trip.due<=trip.start)return null;
    const t=Math.max(0,Math.min(1,(view.time_seconds-trip.start)/(trip.due-trip.start)));
    return {x:a.x+(b.x-a.x)*t,y:a.y+(b.y-a.y)*t};
  }
  return ATLAS_POINTS[view?.location_id]??null;
}
export function atlasAction(view,destination,atGate=false){
  if(!view)return {disabled:true,label:'جارٍ تأكيد بيانات الخريطة'};
  if(view.combat)return {disabled:true,label:'عد عبر بوابة الاستكشاف أولًا'};
  if(view.activity)return {disabled:true,label:'أكمل نشاطك الحالي أولًا'};
  const quote=view.quotes.find(q=>q.destination===destination);
  if(!quote)return {disabled:true,label:'لا طريق معلوم إلى هذه الوجهة'};
  if(!view.journey&&destination===view.location_id)return {disabled:true,label:'أنت في هذا الموقع'};
  if(quote.entry==='combat_gate'){
    if(view.location_id==='farm'&&!view.journey){
      return atGate?{kind:'gate',label:'اعبر بوابة الاستكشاف'}:
        {disabled:true,label:'اقترب من بوابة البرية في المزرعة'};
    }
    return {kind:'road',site_id:'farm',label:'اذهب إلى بوابة المزرعة'};
  }
  return {kind:'road',site_id:destination,label:view.journey?'اعتمد الوجهة بعد الوصول':'ابدأ التنقل عبر طرق المحرك'};
}
