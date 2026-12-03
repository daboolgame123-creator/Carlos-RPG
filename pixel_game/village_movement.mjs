import {movePlayer} from './core.mjs';

// One bounded intent request in flight. Prediction is scenery only; neither
// interaction nor stamina is authorized from the predicted pose.
export class VillageMovement{
  constructor(token,changed=()=>{}){
    this.token=token;this.changed=changed;this.frame=null;this.received=0;
    this.input={mx:0,my:0,sprint:false};this.sent='';this.pending=false;this.last=0;
    this.distance=0;
  }
  consume(frame){
    if(!frame||frame.format!=='carlos-village-frame-v1'||frame.revision<(this.frame?.revision??-1))return;
    const a=this.frame?.locomotion,b=frame.locomotion;
    if(a&&b){const moved=Math.hypot(a.x-b.x,a.y-b.y);if(moved<60)this.distance+=moved;}
    this.frame=frame;this.received=performance.now();this.changed(frame);
  }
  stop(){this.input={mx:0,my:0,sprint:false};this.stopPending=true;this.pump(performance.now(),true);}
  set(mx,my,sprint){this.input={mx,my,sprint:Boolean(sprint)};}
  async pump(now,force=false){
    const moving=Boolean(this.input.mx||this.input.my),signature=JSON.stringify(this.input);
    if(!moving&&!this.frame?.locomotion)return;
    const regenerating=this.frame?.vitals?.st?.current<this.frame?.vitals?.st?.max;
    if(this.pending||(!force&&now-this.last<100)||(!moving&&!regenerating&&signature===this.sent))return;
    this.last=now;this.pending=true;const payload={...this.input};
    try{
      const response=await fetch('/api/movement/input',{method:'POST',headers:{'X-Carlos-Read':this.token,'Content-Type':'application/json'},body:JSON.stringify(payload),cache:'no-store',credentials:'same-origin',signal:AbortSignal.timeout(4000)});
      if(response.ok){this.sent=signature;this.consume(await response.json());}
      else this.last=performance.now()+400;
    }catch{this.last=performance.now()+400;}
    finally{this.pending=false;if(this.stopPending){this.stopPending=false;if(payload.mx||payload.my)this.pump(performance.now(),true);}}
  }
  predicted(player,now){
    const pose=this.frame?.locomotion;if(!pose)return null;
    const result={...player,x:pose.x,y:pose.y,distance:this.distance};
    let elapsed=Math.max(0,Math.min(.15,(now-this.received)/1000));
    const sprint=this.input.sprint&&(this.frame.vitals?.st?.current??0)>0;
    while(elapsed>0){const step=Math.min(.05,elapsed);movePlayer(result,this.input.mx,this.input.my,step,undefined,sprint);elapsed-=step;}
    return result;
  }
}
