// Full views remain authoritative for open panels and static definitions.
// Compact input replies carry every live combat/gear/progression value.
export function mergeCombatFrame(previous,next){
  if(previous&&next?.revision<previous.revision)return previous;
  if(next?.format!=='carlos-combat-frame-v1')return next;
  if(!previous?.classes||!previous.items||!previous.layout)throw Error('Combat definitions not confirmed');
  return {...previous,...next};
}

export function combatPoseChanged(previous,next){
  return !previous||['clock','status','zone','class_id'].some(key=>previous.combat?.[key]!==next.combat?.[key]);
}
