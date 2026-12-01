// Presentation regions, never collision walls or authoritative arrival times.
export function villageRegion(point,sites,previousId=null){
  const distance=s=>Math.hypot(point.x-s.x,point.y-s.y);
  const nearest=[...sites].sort((a,b)=>distance(a)-distance(b))[0];
  const previous=sites.find(s=>s.id===previousId);
  return previous&&distance(previous)<=distance(nearest)+10?previous:nearest??null;
}
export function locallyPresent(scene,regionId,mode){
  return Boolean(scene&&!scene.player_travel&&scene.navigation?.pending!==true&&
    (mode!=='manual'||scene.location_id===regionId));
}
