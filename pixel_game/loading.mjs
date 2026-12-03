const names={market:'ساحة السوق',bakery:'المخبز',well:'البئر',farm:'المزرعة',home:'المنزل',glade:'فسحة البرية',ruins:'أطلال الحارس'};

// All time/arrival facts come from an acknowledged view. No wall-time estimate,
// progress percentage, simulated travel or local authorization lives here.
export class TransitionState{
  request(destination){this.destination=destination;this.phase='requesting';this.acknowledged=false;this.revision=-1;this.remaining=null;this.connected=true;}
  consume(view){
    if(!Number.isSafeInteger(view?.revision)||view.revision<(this.revision??-1))return;
    this.connected=true;
    const trip=view.transition??view.player_travel;
    const time=view.world_time??view.time_seconds;
    if(trip){
      this.destination=trip.destination;this.revision=view.revision;this.acknowledged=true;
      this.remaining=Math.max(0,trip.due-time);this.paused=Boolean(view.simulation?.paused);
      this.phase=this.remaining?'traveling':'confirming';
    }else if(this.phase&&this.destination==='ruins'&&view.combat?.zone==='ruins'){this.finish();}
    else if(this.phase&&this.acknowledged&&view.location_id===this.destination&&!view.traveling){this.finish();}
    else if(this.phase){
      this.paused=Boolean(view.simulation?.paused);
      if(this.acknowledged&&Number.isFinite(time)&&Number.isFinite(this.remaining)&&this.due!==undefined)this.remaining=Math.max(0,this.due-time);
    }
    if(trip)this.due=trip.due;
  }
  finish(){this.phase=null;this.destination=null;this.remaining=null;this.acknowledged=false;this.due=undefined;}
  get text(){
    if(!this.phase)return '';
    if(this.connected===false)return 'بانتظار استعادة الاتصال؛ الوصول غير مؤكد.';
    if(this.phase==='requesting')return 'جارٍ تأكيد بدء الطريق…';
    if(this.paused)return 'زمن العالم متوقف؛ استأنف لإكمال الطريق.';
    if(!this.remaining)return 'انتهى موعد الطريق؛ بانتظار تأكيد الوصول.';
    return `على الطريق · المتبقي ${this.remaining.toLocaleString('ar')}ث من زمن العالم`;
  }
}

export class TransitionPanel{
  constructor(){this.state=new TransitionState();this.element=document.getElementById('area-transition');}
  request(destination){this.state.request(destination);this.render();}
  consume(view){this.state.consume(view);this.render();}
  finish(){this.state.finish();this.render();}
  unavailable(){this.state.connected=false;this.render();}
  render(){
    if(!this.state.phase&&this.element.hidden)return;
    this.element.hidden=!this.state.phase;
    document.getElementById('transition-destination').textContent=names[this.state.destination]??'الوجهة المختارة';
    document.getElementById('transition-status').textContent=this.state.text;
  }
}

export class PendingWork{
  constructor(delay=250){this.delay=delay;this.serial=0;this.tasks=new Map();}
  begin(label,now){const id=++this.serial;this.tasks.set(id,{label,at:now});return id;}
  end(id){this.tasks.delete(id);}
  label(now){return [...this.tasks.values()].find(task=>now-task.at>=this.delay)?.label??'';}
}

export class BusyIndicator{
  constructor(){this.work=new PendingWork();this.element=document.getElementById('local-busy');}
  begin(label){
    const id=this.work.begin(label,performance.now());
    const timer=setTimeout(()=>this.render(),this.work.delay);
    return ()=>{clearTimeout(timer);this.work.end(id);this.render();};
  }
  render(){const label=this.work.label(performance.now());if(label===this.label)return;this.label=label;this.element.hidden=!label;document.getElementById('local-busy-label').textContent=label;}
}
