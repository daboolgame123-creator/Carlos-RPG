// Clock commands carry both fields. Keep the latest requested pair separate
// from confirmed snapshots until its queued command finishes.
export class ClockControls {
  constructor(send, changed=()=>{}) {
    this.send=send;this.changed=changed;
    this.confirmed={paused:true,speed:10};
    this.pending=[];this.serial=0;this.acknowledged=0;
  }
  get value() {
    const intent=this.pending.findLast(item=>item.id>this.acknowledged);
    return intent?{paused:intent.paused,speed:intent.speed}:{...this.confirmed};
  }
  observe(simulation) {
    this.confirmed={paused:simulation.paused,speed:simulation.speed};
    this.changed(this.value);
  }
  async set(paused,speed=this.value.speed) {
    const intent={id:++this.serial,paused,speed};
    this.pending.push(intent);this.changed(this.value);
    try {
      const ok=await this.send({action:'time',paused,speed});
      if(ok&&intent.id>this.acknowledged) {
        this.acknowledged=intent.id;
        this.confirmed={paused,speed};
      }
      return ok;
    } finally {
      this.pending=this.pending.filter(item=>item!==intent);
      this.changed(this.value);
    }
  }
}
