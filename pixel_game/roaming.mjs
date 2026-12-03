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

// Region labels update immediately. Road requests wait for a stable intention,
// and one in-flight request owns its acknowledgement even if the player turns.
export class WalkingIntent{
  constructor(delay=220){this.delay=delay;this.reset();}
  reset(){this.target=null;this.since=0;this.sent=null;this.inFlight=null;this.retryAt=0;}
  observe(target,now){if(target!==this.target){this.target=target;this.since=now;}}
  next(now){return this.target&&this.target!==this.sent&&!this.inFlight&&now>=this.retryAt&&now-this.since>=this.delay?this.target:null;}
  begin(target){this.inFlight=target;}
  finish(target,ok,now){if(this.inFlight!==target)return;this.inFlight=null;if(ok)this.sent=target;else this.retryAt=now+1200;}
}
