// One bounded intent request in flight. Prediction is scenery only; neither
// interaction nor stamina is authorized from the predicted pose.
export class VillageMovement{
  constructor(token,changed=()=>{}){
    this.token=token;this.changed=changed;this.frame=null;
    this.input={mx:0,my:0,sprint:false};this.sent='';this.pending=false;this.last=0;
  }
  consume(frame){
    if(!frame||frame.format!=='carlos-village-frame-v1'||frame.revision<(this.frame?.revision??-1))return;
    this.frame=frame;this.changed(frame);
  }
  stop(){this.input={mx:0,my:0,sprint:false};this.stopPending=true;this.pump(performance.now(),true);}
  set(mx,my,sprint){
    const moving=Boolean(mx||my);
    this.input={mx,my,sprint:moving&&Boolean(sprint)};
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
  get canSprint(){
    return (this.frame?.vitals?.st?.current??0)>0;
  }
}
