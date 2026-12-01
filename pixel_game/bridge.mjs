// Presentation helpers only: engine decides presence and public facts.
export const INTERACTION_DISTANCE=34;
export function nearbyPerson(player,people){
  return people.filter(p=>Math.hypot(p.x-player.x,p.y-player.y)<=INTERACTION_DISTANCE)
    .sort((a,b)=>Math.hypot(a.x-player.x,a.y-player.y)-Math.hypot(b.x-player.x,b.y-player.y))[0]??null;
}
export function mappedSite(player,sites){
  return sites.filter(s=>Math.hypot(s.x-player.x,s.y-player.y)<=s.radius)
    .sort((a,b)=>a.radius-b.radius)[0]??null;
}
export function simulationTime(seconds){
  if(!Number.isSafeInteger(seconds)||seconds<0)return 'غير متاح';
  const pad=n=>String(n).padStart(2,'0');
  return `اليوم ${Math.floor(seconds/86400)+1} · ${pad(Math.floor(seconds/3600)%24)}:${pad(Math.floor(seconds/60)%60)}:${pad(seconds%60)}`;
}
export function validateScene(scene){
  if(!scene||scene.format!=='carlos-pixel-read-v1'||scene.read_only!==true||
    !Number.isSafeInteger(scene.time_seconds)||scene.time_seconds<0||
    !Array.isArray(scene.people)||!Array.isArray(scene.sites))throw new Error('مشهد غير صالح');
  const ids=new Set();
  for(const p of scene.people){
    if(typeof p.id!=='string'||ids.has(p.id)||typeof p.name!=='string'||
       typeof p.profession!=='string'||typeof p.activity!=='string'||
       p.location_id!==scene.location_id||![p.x,p.y].every(Number.isFinite))throw new Error('بيانات شخصية غير صالحة');
    ids.add(p.id);
  }
  for(const s of scene.sites)if(typeof s.id!=='string'||typeof s.name!=='string'||
    ![s.x,s.y,s.radius].every(Number.isFinite)||s.radius<=0)throw new Error('موقع غير صالح');
  return scene;
}
