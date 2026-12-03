import {VILLAGE_GEOMETRY} from './core.mjs';

const gate=VILLAGE_GEOMETRY.wilderness_gate;

export function onArenaApproach(point){
  return point.x>=gate.approach_x&&point.y>=gate.approach_y;
}

// Separate enter/leave distances prevent threshold chatter without widening
// engine permissions. Missing current presence always revokes the interaction.
export function nearbyStable(point,items,previousId=null,enter=34,leave=46){
  const distance=item=>Math.hypot(point.x-item.x,point.y-item.y);
  const previous=items.find(item=>item.id===previousId);
  if(previous&&distance(previous)<=leave)return previous;
  return items.filter(item=>distance(item)<=enter).sort((a,b)=>distance(a)-distance(b))[0]??null;
}
export function nearArenaGate(point,previous=false){
  return point.x>(previous?gate.leave_x:gate.enter_x)&&
    point.y>(previous?gate.leave_top:gate.enter_top)&&point.y<(previous?gate.leave_bottom:gate.enter_bottom);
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

