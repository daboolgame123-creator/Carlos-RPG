import {movePlayer,SPRINT_MULTIPLIER} from './core.mjs';

const LEAD_SECONDS=.1;
const MOVING_CORRECTION_RATE=2;
const IDLE_CORRECTION_RATE=6;

// One bounded intent request in flight. Prediction is scenery only; neither
// interaction nor stamina is authorized from the predicted pose.
export class VillageMovement{
  constructor(token,changed=()=>{}){
    this.token=token;this.changed=changed;this.frame=null;
    this.input={mx:0,my:0,sprint:false};this.sent='';this.pending=false;this.last=0;
    this.previewOrigin=null;
  }
  consume(frame){
    if(!frame||frame.format!=='carlos-village-frame-v1'||frame.revision<(this.frame?.revision??-1))return;
    this.frame=frame;this.changed(frame);
  }
  stop(){this.input={mx:0,my:0,sprint:false};this.stopPending=true;this.pump(performance.now(),true);}
  set(mx,my,sprint){
    const moving=Boolean(mx||my);
    this.input={mx,my,sprint:moving&&Boolean(sprint)};
    if(!moving)this.previewOrigin=null;
  }
  async pump(now,force=false){
    const moving=Boolean(this.input.mx||this.input.my),signature=JSON.stringify(this.input);
    if(!moving&&!this.frame?.locomotion)return;
    const regenerating=this.frame?.vitals?.st?.current<this.frame?.vitals?.st?.max;
    const unchanged=signature===this.sent;
    if(this.pending||(!force&&(now<this.last||(unchanged&&now-this.last<100)))||(!moving&&!regenerating&&unchanged))return;
    this.last=now;this.pending=true;const payload={...this.input};
    try{
      const response=await fetch('/api/movement/input',{method:'POST',headers:{'X-Carlos-Read':this.token,'Content-Type':'application/json'},body:JSON.stringify(payload),cache:'no-store',credentials:'same-origin',signal:AbortSignal.timeout(4000)});
      if(response.ok){this.sent=signature;this.consume(await response.json());}
      else this.last=performance.now()+400;
    }catch{this.last=performance.now()+400;}
    finally{this.pending=false;if(this.stopPending){this.stopPending=false;if(payload.mx||payload.my)this.pump(performance.now(),true);}}
  }
  advance(player,dt){
    const {mx,my,sprint}=this.input;
    const inputLength=Math.hypot(mx,my);
    const pose=this.frame?.locomotion;
    if(!pose&&!inputLength)return;
    const confirmed=pose??(this.previewOrigin??={x:player.x,y:player.y});
    const sprinting=sprint&&(this.frame?.vitals?.st?.current??0)>0;
    const speed=player.characterClass.speed*(sprinting?SPRINT_MULTIPLIER:1);
    const vx=speed*mx/(inputLength||1),vy=speed*my/(inputLength||1);

    // Keep the displayed pose across snapshots. Converge toward one server
    // step of lead while moving, and toward the confirmed pose when idle.
    const dx=confirmed.x+vx*LEAD_SECONDS-player.x;
    const dy=confirmed.y+vy*LEAD_SECONDS-player.y;
    const error=Math.hypot(dx,dy);
    if(!inputLength&&error<.01)return;
    // Correction can slow held input to a stop, but cannot reverse it.
    const rate=inputLength?MOVING_CORRECTION_RATE:IDLE_CORRECTION_RATE;
    const correction=Math.min(rate,speed/(error||1));
    const x=vx+dx*correction,y=vy+dy*correction;
    const pace=Math.min(1.25,Math.hypot(x,y)/speed);
    const {direction,distance}=player;
    movePlayer(player,x,y,dt*pace,undefined,sprinting);
    if(!inputLength){player.direction=direction;player.distance=distance;}
  }
}
