// Separate enter/leave distances prevent threshold chatter without widening
// engine permissions. Missing current presence always revokes the interaction.
export function nearbyStable(point,items,previousId=null,enter=34,leave=46){
  const distance=item=>Math.hypot(point.x-item.x,point.y-item.y);
  const previous=items.find(item=>item.id===previousId);
  if(previous&&distance(previous)<=leave)return previous;
  return items.filter(item=>distance(item)<=enter).sort((a,b)=>distance(a)-distance(b))[0]??null;
}
export function nearArenaGate(point,previous=false){
  return point.x>(previous?900:912)&&point.y>(previous?280:290)&&point.y<(previous?355:345);
}
// The gate is a physical point beyond the farm's presentation-region radius.
// Its interaction still requires an authoritative, settled farm location;
// display-region selection must not hide the gate at its actual coordinates.
export function arenaGateAvailable({connected,pendingTravel=false,scene,point,previous=false}={}){
  return Boolean(connected&&!pendingTravel&&scene?.location_id==='farm'&&
    !scene.player_travel&&scene.navigation?.pending!==true&&nearArenaGate(point,previous));
}
export function nearbySite(point,sites,previousId=null){
  return nearbyStable(point,sites,previousId,52,64);
}

