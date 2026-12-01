import {drawCharacter} from './render.mjs';
import {CLASSES,cameraFor} from './core.mjs';
import {simulationTime} from './bridge.mjs';
const $=id=>document.getElementById(id);
export class CombatUI{
  constructor(canvas,token,command,onReturn){
    this.canvas=canvas;this.token=token;this.command=command;this.onReturn=onReturn;
    this.view=null;this.previous=null;this.received=0;this.active=false;this.enabled=true;this.pending=false;
    this.keys=new Set();this.mouse={attack:false,utility:false};this.aim={x:1,y:0};this.camera={x:0,y:0};
    this.pressed={attack:false,special:false,utility:false};
    canvas.addEventListener('contextmenu',e=>{if(this.active)e.preventDefault();});
    canvas.addEventListener('pointermove',e=>{
      if(!this.active)return;const r=canvas.getBoundingClientRect(),p=this.view.combat.player;
      const x=(e.clientX-r.left)*canvas.width/r.width+this.camera.x-p.x,y=(e.clientY-r.top)*canvas.height/r.height+this.camera.y-p.y,d=Math.hypot(x,y)||1;
      this.aim={x:x/d,y:y/d};
    });
    canvas.addEventListener('pointerdown',e=>{if(this.active){e.preventDefault();canvas.focus();if(e.button===0){this.mouse.attack=true;this.pressed.attack=true;}if(e.button===2){this.mouse.utility=true;this.pressed.utility=true;}}});
    window.addEventListener('pointerup',e=>{if(e.button===0)this.mouse.attack=false;if(e.button===2)this.mouse.utility=false;});
    window.addEventListener('keyup',e=>this.keys.delete(e.code));
    $('combat-return').onclick=()=>this.command({action:'combat_leave'});
    setInterval(()=>this.poll(),100);
  }
  clear(){this.keys.clear();this.mouse.attack=false;this.mouse.utility=false;this.pressed={attack:false,special:false,utility:false};}
  key(e){
    if(!this.active)return false;
    if(['KeyW','KeyA','KeyS','KeyD','ArrowUp','ArrowDown','ArrowLeft','ArrowRight','Space','KeyQ','KeyR'].includes(e.code)){
      e.preventDefault();this.keys.add(e.code);
      if(!e.repeat){if(e.code==='KeyQ')this.pressed.special=true;if(e.code==='KeyR')this.pressed.utility=true;if(e.code==='Space')this.pressed.attack=true;}
      return true;
    }
    if(e.code==='KeyE'&&!e.repeat){e.preventDefault();if(!$('combat-return').disabled)this.command({action:'combat_leave'});return true;}
    return false;
  }
  consume(view){
    if(!view)return;
    const was=this.active;this.previous=this.view;this.view=view;this.received=performance.now();
    this.active=Boolean(view.combat&&view.combat.status!=='village');
    document.body.dataset.area=this.active?'combat':'village';$('combat-hud').hidden=!this.active;
    if(was&&!this.active){document.querySelector('.location-panel .eyebrow').textContent='قرية عين الصفا';this.clear();this.onReturn();}
    if(!this.active)return;
    const c=view.combat,s=view.classes[c.class_id],v=view.vitals;
    $('map-location').textContent=c.status==='returning'?'العودة إلى القرية':'فسحة البرية';
    document.querySelector('.location-panel .eyebrow').textContent='خارج القرية';
    $('combat-title').textContent=`فسحة البرية · ${s.name}`;
    for(const [id,key,label]of[['combat-hp','hp','الصحة'],['combat-st','st','التحمل'],['combat-mp','mp','الطاقة السحرية']]){
      $(id).parentElement.hidden=key==='mp'&&v.mp.max===0;$(id).max=Math.max(1,v[key].max);$(id).value=v[key].current;
      $(id+'-text').textContent=`${label} ${v[key].current} من ${v[key].max}`;
    }
    const cooldown=(key,period)=>c.cooldowns[key]>c.clock?`متبقٍ ${((c.cooldowns[key]-c.clock)/1000).toFixed(1)}ث`:`جاهز · إعادة ${period/1000}ث`;
    $('combat-attack').textContent=`نقر/مسافة · ${s.basic} · ${s.cost} ${s.resource==='mp'?'طاقة':'تحمل'} · ${cooldown('attack',s.rate)}`;
    $('combat-special').textContent=`Q · ${s.special} · ${s.special_cost} ${s.resource==='mp'?'طاقة':'تحمل'} · ${cooldown('special',s.special_cd)}`;
    $('combat-utility').textContent=`زر أيمن/R · ${s.utility} · ${s.utility_cost} ${c.class_id==='mage'?'طاقة':'تحمل'}${c.class_id==='warrior'?' +14 لكل صد':''} · ${c.guard?'صد مستمر':cooldown('utility',s.utility_cd)}`;
    $('combat-return').disabled=view.traveling||(c.status!=='dead'&&c.player.x>=150);
    $('combat-return').textContent=c.status==='dead'?'سقطت · العودة الآمنة':'E · العودة إلى القرية';
    $('combat-note').textContent=view.error??(c.status==='returning'?'العودة عبر طريق المحرك…':c.status==='dead'?'انتهت المواجهة؛ لا خسارة مال أو مخزون.':c.paused?'القتال متوقف':c.player.x<190?'مدخل آمن · تتجدد الصحة هنا. اخرج يمينًا للمواجهة.':c.stealth_until>c.clock?'متخفٍ · الهجوم ينهي التخفي':'راقب الدوائر الحمراء قبل الضربة. التحمل والطاقة يتجددان.');
    $('sim-time').textContent=simulationTime(view.world_time)+' · ساعة القتال مستقلة';
    if(view.simulation){$('time-speed').value=String(view.simulation.speed);$('clock-toggle').textContent=view.simulation.paused?'استئناف الزمن':'إيقاف الزمن';}
    $('bridge-status').textContent=view.simulation?.lagging?'سرعة العالم محدودة للحفاظ على استجابة القتال':'العالم يتقدم بساعة مستقلة عن القتال';
    $('combat-enemies').replaceChildren(...c.enemies.map(e=>{const p=document.createElement('span');p.textContent=`${e.name}: ${e.hp}/${e.max_hp}`;return p;}));
  }
  async poll(){
    if(!this.active||this.pending)return;this.pending=true;
    const k=this.keys,has=(...a)=>a.some(x=>k.has(x));
    const body={mx:this.enabled?Number(has('KeyD','ArrowRight'))-Number(has('KeyA','ArrowLeft')):0,
      my:this.enabled?Number(has('KeyS','ArrowDown'))-Number(has('KeyW','ArrowUp')):0,
      ax:this.aim.x,ay:this.aim.y,attack:this.enabled&&(this.pressed.attack||this.mouse.attack||has('Space')),
      special:this.enabled&&(this.pressed.special||has('KeyQ')),utility:this.enabled&&(this.pressed.utility||this.mouse.utility||has('KeyR'))};
    this.pressed={attack:false,special:false,utility:false};
    try{
      const r=await fetch('/api/combat/input',{method:'POST',headers:{'X-Carlos-Read':this.token,'Content-Type':'application/json'},body:JSON.stringify(body),signal:AbortSignal.timeout(4000)});
      if(!r.ok)throw Error('combat read');this.consume(await r.json());
    }catch{this.clear();$('combat-note').textContent='تعذر الاتصال؛ أوقفت الأزرار، جدّد الصفحة لاستعادة حالة المحرك.';}
    finally{this.pending=false;}
  }
  draw(now){
    const view=this.view;if(!this.active||!view)return;
    const c=view.combat,p={...c.player},old=this.previous?.combat;
    const blend=Math.max(0,Math.min(1,(now-this.received)/100));
    if(old&&old.status===c.status){p.x=old.player.x+(p.x-old.player.x)*blend;p.y=old.player.y+(p.y-old.player.y)*blend;}
    const ctx=this.canvas.getContext('2d'),camera=cameraFor(p);this.camera=camera;
    ctx.save();ctx.fillStyle='#435c42';ctx.fillRect(0,0,640,360);ctx.translate(-camera.x,-camera.y);
    ctx.fillStyle='#59784b';ctx.fillRect(0,0,960,640);
    for(let y=32;y<640;y+=24)for(let x=16;x<960;x+=24){ctx.fillStyle=(x+y)%48?'#63804d':'#4d7045';ctx.fillRect(x,y,3,7);}
    ctx.fillStyle='#a09265';ctx.fillRect(30,292,810,55);ctx.fillStyle='#73947b';ctx.fillRect(24,250,160,140);
    ctx.fillStyle='#b7ca8b';ctx.fillRect(187,250,3,140);
    ctx.font='11px Tahoma';ctx.textAlign='center';ctx.direction='rtl';ctx.fillStyle='#f0e2ac';ctx.fillText('مدخل آمن · E للقرية',105,278);
    for(const o of view.layout.obstacles){ctx.fillStyle='#333f36';ctx.fillRect(o.x+4,o.y+5,o.w,o.h);ctx.fillStyle='#7a8272';ctx.fillRect(o.x,o.y,o.w,o.h);ctx.fillStyle='#a6a991';ctx.fillRect(o.x+4,o.y+3,o.w-10,5);}
    for(const e of c.enemies){
      if(e.mode==='windup'){
        ctx.fillStyle=e.heavy?'#ed624b55':'#d5a45544';ctx.strokeStyle=e.heavy?'#ff775c':'#efd17c';ctx.lineWidth=2;
        ctx.beginPath();ctx.arc(e.tx,e.ty,e.heavy?62:38,0,Math.PI*2);ctx.fill();ctx.stroke();
        ctx.fillStyle='#ffe8a3';ctx.fillText(e.heavy?'ضربة خطرة!':'هجوم قريب',e.x,e.y-37);
      }
      if(e.hp<=0){ctx.fillStyle='#58634b';ctx.fillRect(e.x-9,e.y-3,18,5);continue;}
      let x=e.x,y=e.y;const prior=old?.enemies.find(n=>n.id===e.id);
      if(prior){x=prior.x+(x-prior.x)*blend;y=prior.y+(y-prior.y)*blend;}
      ctx.fillStyle='#263a2d';ctx.fillRect(x-13,y,26,5);
      ctx.fillStyle=e.id==='wolf'?'#909580':'#8ca968';ctx.fillRect(x-11,y-18,22,18);ctx.fillRect(x-7,y-22,14,5);
      if(e.id==='wolf'){ctx.fillRect(x-11,y-25,5,10);ctx.fillRect(x+6,y-25,5,10);}
      ctx.fillStyle='#f1d1a0';ctx.fillRect(x-6,y-14,3,3);ctx.fillRect(x+3,y-14,3,3);
      ctx.fillStyle='#26332c';ctx.fillRect(x-20,y-33,40,4);ctx.fillStyle='#d77e5b';ctx.fillRect(x-20,y-33,40*e.hp/e.max_hp,4);
    }
    const cls=CLASSES.find(n=>n.id===c.class_id),direction=Math.abs(p.ax)>Math.abs(p.ay)?(p.ax>0?'right':'left'):(p.ay>0?'down':'up');
    ctx.globalAlpha=c.stealth_until>c.clock?0.4:1;
    if(c.status==='dead'){ctx.save();ctx.translate(p.x,p.y);ctx.rotate(-Math.PI/2);drawCharacter(ctx,0,0,cls,'up',0);ctx.restore();}
    else drawCharacter(ctx,p.x,p.y,cls,direction,c.clock/100);
    ctx.globalAlpha=1;
    if(c.guard){ctx.strokeStyle='#c4e1d5';ctx.lineWidth=3;ctx.beginPath();ctx.arc(p.x,p.y-10,20,Math.atan2(p.ay,p.ax)-1,Math.atan2(p.ay,p.ax)+1);ctx.stroke();}
    for(const shot of c.shots){ctx.fillStyle=c.class_id==='mage'?'#b9a4e9':'#e8cb7c';ctx.fillRect(shot.x-3,shot.y-3,7,5);}
    for(const e of c.effects){
      ctx.fillStyle=['damage','fire'].includes(e.kind)?'#f59a63':e.kind==='heal'?'#a6e7a5':'#f4d792';
      if(e.kind==='fire'||e.kind==='spin'){ctx.strokeStyle=ctx.fillStyle;ctx.lineWidth=4;ctx.beginPath();ctx.arc(e.x,e.y,e.kind==='fire'?75:70,0,Math.PI*2);ctx.stroke();}
      else if(e.amount){ctx.font='bold 13px Tahoma';ctx.fillText((e.kind==='heal'?'+':'−')+e.amount,e.x,e.y-30);}
      else{ctx.fillRect(e.x-10,e.y-15,20,4);ctx.fillRect(e.x-2,e.y-23,4,20);}
    }
    ctx.restore();
  }
}
