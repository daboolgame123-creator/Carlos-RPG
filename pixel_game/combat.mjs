import {drawCharacter} from './render.mjs';
import {CLASSES,cameraFor} from './core.mjs';
import {simulationTime} from './bridge.mjs';
import {mergeCombatFrame,combatPoseChanged} from './combat_frame.mjs';
const $=id=>document.getElementById(id);
export function paintCombatTerrain(canvas,zone,layout){
    const ctx=canvas.getContext('2d');
    ctx.fillStyle=zone==='ruins'?'#575263':'#59784b';ctx.fillRect(0,0,960,640);
    for(let y=32;y<640;y+=24)for(let x=16;x<960;x+=24){ctx.fillStyle=zone==='ruins'?((x+y)%48?'#635d71':'#464354'):((x+y)%48?'#63804d':'#4d7045');ctx.fillRect(x,y,3,7);}
    for(let x=35;x<955;x+=31){
      const y=53+(x*7%40);
      ctx.fillStyle=zone==='ruins'?'#3d3845':'#345539';
      ctx.fillRect(x,y,18,zone==='ruins'?32:19);
      ctx.fillRect(x+2,599-y%27,19,21);
      ctx.fillStyle=zone==='ruins'?'#827487':'#769755';
      ctx.fillRect(x+2,y+2,12,5);
    }
    ctx.fillStyle='#a09265';ctx.fillRect(30,292,810,55);ctx.fillStyle='#73947b';ctx.fillRect(24,250,160,140);
    ctx.fillStyle='#b7ca8b';ctx.fillRect(187,250,3,140);
    ctx.font='11px Tahoma';ctx.textAlign='center';ctx.direction='rtl';ctx.fillStyle='#f0e2ac';ctx.fillText('مدخل آمن · E للقرية',105,278);
    if(zone!=='ruins'){
      ctx.fillStyle='#dbc17c';ctx.fillRect(891,284,7,76);ctx.fillRect(930,284,7,76);ctx.fillRect(891,284,46,7);
      ctx.fillText('أطلال الحارس ←',888,272);
    }
    for(const o of layout.obstacles){ctx.fillStyle='#333f36';ctx.fillRect(o.x+4,o.y+5,o.w,o.h);ctx.fillStyle='#7a8272';ctx.fillRect(o.x,o.y,o.w,o.h);ctx.fillStyle='#a6a991';ctx.fillRect(o.x+4,o.y+3,o.w-10,5);}
    return canvas;
}
export class CombatUI{
  constructor(canvas,token,command,onReturn){
    this.canvas=canvas;this.token=token;this.command=command;this.onReturn=onReturn;
    this.view=null;this.previous=null;this.received=0;this.active=false;this.enabled=true;this.pending=false;
    this.keys=new Set();this.mouse={attack:false,utility:false};this.aim={x:1,y:0};this.camera={x:0,y:0};
    this.pressed={attack:false,special:false,utility:false};
    canvas.addEventListener('contextmenu',e=>{if(this.active)e.preventDefault();});
    const track=e=>{this.pointer={x:e.clientX,y:e.clientY};};
    canvas.addEventListener('pointermove',track);
    canvas.addEventListener('pointerdown',e=>{
      if(!this.active)return;
      track(e);e.preventDefault();canvas.focus();
      const key=e.button===0?'attack':e.button===2?'utility':null;
      if(key){this.mouse[key]=true;this.pressed[key]=true;}
    });
    $('combat-ruins').onclick=()=>this.command({action:'combat_ruins'});
    $('combat-bag').addEventListener('click',e=>{
      if(e.target.dataset.item)this.command({action:'combat_equip',item:e.target.dataset.item});
    });
    window.addEventListener('pointerup',e=>{if(e.button===0)this.mouse.attack=false;if(e.button===2)this.mouse.utility=false;});
    window.addEventListener('keyup',e=>this.keys.delete(e.code));
    $('combat-return').onclick=()=>this.command({action:'combat_leave'});
    setInterval(()=>this.poll(),100);
  }
  clear(){this.keys.clear();this.mouse.attack=false;this.mouse.utility=false;this.pressed={attack:false,special:false,utility:false};}
  key(e){
    if(!this.active)return false;
    if(this.inTransit){e.preventDefault();return true;}
    if(['KeyW','KeyA','KeyS','KeyD','ArrowUp','ArrowDown','ArrowLeft','ArrowRight','Space','KeyQ','ShiftLeft','ShiftRight'].includes(e.code)){
      e.preventDefault();this.keys.add(e.code);
      if(!e.repeat){if(e.code==='KeyQ')this.pressed.special=true;if(e.code==='Space')this.pressed.utility=true;}
      return true;
    }
    if(e.code==='KeyE'&&!e.repeat){e.preventDefault();if(!$('combat-return').disabled)this.command({action:'combat_leave'});return true;}
    return false;
  }
  consume(view){
    if(!view||this.view&&view.revision<this.view.revision)return;
    const compact=view.format==='carlos-combat-frame-v1';view=mergeCombatFrame(this.view,view);
    const was=this.active,old=this.view,now=performance.now();
    if(combatPoseChanged(old,view)){
      this.previous=old;this.interpolationMs=Math.max(100,Math.min(250,now-this.received));this.received=now;
    }
    this.view=view;
    if(!compact)this.onCharacterView?.(view);
    const points=view.development?.points??0;
    $('open-character').dataset.points=points>0?String(points):'';
    this.inTransit=Boolean(view.transition);
    this.active=Boolean(this.inTransit||view.combat&&view.combat.status!=='village');
    this.onView?.(view);
    document.body.dataset.area=this.active?'combat':'village';$('combat-hud').hidden=!this.active;
    if(was&&!this.active){document.querySelector('.location-panel .eyebrow').textContent='قرية عين الصفا';this.clear();this.onReturn();}
    const progress=view.progress;
    $('combat-progress').textContent='المستوى '+(progress.level??1)+' · الخبرة '+(progress.xp_current??0)+' / '+(progress.xp_goal??60);
    const bag=$('combat-bag'), signature=JSON.stringify([progress.inventory,progress.equipment,view.gear?.can_change]);
    if(this.bagSignature!==signature){
      this.bagSignature=signature;
      if(view.gear){
        const summary=document.createElement('p');summary.textContent=Object.values(progress.equipment).map(id=>view.items[id].name).join(' · ')||'دون تجهيزات';
        const open=document.createElement('button');open.textContent='الحقيبة والمقارنة · I';open.onclick=()=>$('open-equipment').click();
        bag.replaceChildren(summary,open);
      }else bag.replaceChildren(...Object.keys(progress.inventory).map(id=>{
        const item=view.items[id], equipped=progress.equipment[item.slot]===id;
        const button=document.createElement('button');
        button.dataset.item=id;
        button.disabled=equipped;
        button.textContent=item.name+' · '+(item.slot==='weapon'?'ضرر +':'وقاية +')+item.bonus+' · '+(equipped?'مجهّز':'تجهيز');
        return button;
      }));
      if(!bag.childElementCount)bag.textContent='الحقيبة فارغة';
    }
    if(!this.active)return;
    const c=view.combat,s=view.development?.effective??view.classes[c.class_id],v=view.vitals;
    const area=c.zone==='ruins'?'أطلال الحارس':'فسحة البرية';
    $('combat-ruins').hidden=c.status!=='active'||c.paused||c.zone==='ruins'||c.player.x<865||Math.abs(c.player.y-320)>55;
    $('map-location').textContent=c.status==='returning'?'العودة إلى القرية':area;
    document.querySelector('.location-panel .eyebrow').textContent='خارج القرية';
    $('combat-title').textContent=`${area} · ${s.name}`;
    for(const [id,key,label]of[['combat-hp','hp','الصحة'],['combat-st','st','التحمل'],['combat-mp','mp','الطاقة السحرية']]){
      $(id).parentElement.hidden=key==='mp'&&v.mp.max===0;$(id).max=Math.max(1,v[key].max);$(id).value=v[key].current;
      $(id+'-text').textContent=`${label} ${v[key].current} من ${v[key].max}`;
    }
    const cooldown=(key,period)=>c.cooldowns[key]>c.clock?`متبقٍ ${((c.cooldowns[key]-c.clock)/1000).toFixed(1)}ث`:`جاهز · إعادة ${period/1000}ث`;
    $('combat-attack').textContent=`نقر أيسر · ${s.basic} · ${s.basic_cost??s.cost} ${(s.basic_resource??s.resource)==='mp'?'طاقة':'تحمل'} · ${cooldown('attack',s.rate)}`;
    $('combat-special').textContent=`Q · ${s.special} · ${s.special_cost} ${s.resource==='mp'?'طاقة':'تحمل'} · ${cooldown('special',s.special_cd)}`;
    $('combat-utility').textContent=`Space / زر أيمن · ${s.utility} · ${s.utility_cost} ${c.class_id==='mage'?'طاقة':'تحمل'}${c.class_id==='warrior'?` +${s.block_cost??14} لكل صد`:''} · ${c.guard?'صد مستمر':cooldown('utility',s.utility_cd)}`;
    $('combat-return').disabled=view.traveling||(c.status!=='dead'&&c.player.x>=150);
    $('combat-return').textContent=c.status==='dead'?'سقطت · العودة الآمنة':'E · العودة إلى القرية';
    $('combat-note').textContent=view.error??(c.status==='returning'?'العودة عبر طريق المحرك…':c.status==='dead'?'انتهت المواجهة؛ لا خسارة مال أو مخزون.':c.paused?'القتال متوقف':c.player.x<190?'مدخل آمن · تتجدد الصحة هنا. اخرج يمينًا للمواجهة.':c.stealth_until>c.clock?'متخفٍ · الهجوم ينهي التخفي':'راقب الدوائر الحمراء قبل الضربة. التحمل والطاقة يتجددان.');
    $('sim-time').textContent=simulationTime(view.world_time)+' · ساعة القتال مستقلة';
    if(view.simulation){$('time-speed').value=String(view.simulation.speed);$('world-clock-status').textContent=view.simulation.paused?'زمن العالم متوقف · إيقاف مؤقت':'زمن العالم جارٍ';}
    $('bridge-status').textContent=view.simulation?.lagging?'سرعة العالم محدودة للحفاظ على استجابة القتال':'العالم يتقدم بساعة مستقلة عن القتال';
    const enemySignature=JSON.stringify(c.enemies.map(e=>[e.id,e.hp,e.max_hp]));
    if(enemySignature!==this.enemySignature){this.enemySignature=enemySignature;$('combat-enemies').replaceChildren(...c.enemies.map(e=>{const p=document.createElement('span');p.textContent=`${e.name}: ${e.hp}/${e.max_hp}`;return p;}));}
  }
  async poll(){
    if(!this.active||this.pending||(!this.enabled&&this.view?.combat?.paused))return;this.pending=true;
    const k=this.keys,has=(...a)=>a.some(x=>k.has(x));
    const target=this.target();
    const body={...target,mx:this.enabled?Number(has('KeyD','ArrowRight'))-Number(has('KeyA','ArrowLeft')):0,
      my:this.enabled?Number(has('KeyS','ArrowDown'))-Number(has('KeyW','ArrowUp')):0,
      ax:this.aim.x,ay:this.aim.y,attack:this.enabled&&(this.pressed.attack||this.mouse.attack),
      special:this.enabled&&(this.pressed.special||has('KeyQ')),utility:this.enabled&&(this.pressed.utility||this.mouse.utility||has('Space')),
      sprint:this.enabled&&has('ShiftLeft','ShiftRight')};
    this.pressed={attack:false,special:false,utility:false};
    const done=this.busy?.begin('جارٍ تحديث القتال…')??(()=>{});
    try{
      const r=await fetch('/api/combat/input',{method:'POST',headers:{'X-Carlos-Read':this.token,'Content-Type':'application/json','X-Carlos-Combat-View':'frame-v1'},body:JSON.stringify(body),signal:AbortSignal.timeout(4000)});
      if(!r.ok)throw Error('combat read');this.consume(await r.json());
    }catch{this.clear();this.onUnavailable?.();$('combat-note').textContent='تعذر الاتصال؛ أوقفت الأزرار، جدّد الصفحة لاستعادة حالة المحرك.';}
    finally{done();this.pending=false;}
  }
  target(){
    if(!this.pointer)return {};
    const r=this.canvas.getBoundingClientRect();
    if(!r.width||!r.height)return {};
    return {target_x:Math.max(0,Math.min(960,(this.pointer.x-r.left)*this.canvas.width/r.width+this.camera.x)),
      target_y:Math.max(0,Math.min(640,(this.pointer.y-r.top)*this.canvas.height/r.height+this.camera.y))};
  }
  terrainFor(view){
    const key=JSON.stringify([view.combat.zone,view.layout.obstacles]);
    this.terrains??=new Map();
    if(!this.terrains.has(key)){
      const canvas=document.createElement('canvas');canvas.width=960;canvas.height=640;
      this.terrains.set(key,paintCombatTerrain(canvas,view.combat.zone,view.layout));
      if(this.terrains.size>2)this.terrains.delete(this.terrains.keys().next().value);
    }
    return this.terrains.get(key);
  }
  draw(now){
    const view=this.view;if(!this.active||!view)return;
    const c=view.combat,p={...c.player},old=this.previous?.combat;
    const blend=Math.max(0,Math.min(1,(now-this.received)/(this.interpolationMs??100)));
    if(old&&old.status===c.status&&old.zone===c.zone){p.x=old.player.x+(p.x-old.player.x)*blend;p.y=old.player.y+(p.y-old.player.y)*blend;}
    const ctx=this.canvas.getContext('2d'),camera=cameraFor(p,this.canvas.width,this.canvas.height);this.camera=camera;
    ctx.save();ctx.fillStyle='#435c42';ctx.fillRect(0,0,this.canvas.width,this.canvas.height);ctx.translate(-camera.x,-camera.y);
    ctx.drawImage(this.terrainFor(view),0,0);
    ctx.font='11px Tahoma';ctx.textAlign='center';ctx.direction='rtl';
    for(const e of c.enemies){
      if(e.mode==='windup'){
        ctx.fillStyle=e.heavy?'#ed624b55':'#d5a45544';ctx.strokeStyle=e.heavy?'#ff775c':'#efd17c';ctx.lineWidth=2;
        ctx.beginPath();ctx.arc(e.tx,e.ty,e.heavy?(e.id==='warden'?100:62):(e.id==='warden'?45:38),0,Math.PI*2);ctx.fill();ctx.stroke();
        ctx.fillStyle='#ffe8a3';ctx.fillText(e.id==='warden'?(e.heavy?'زلزال الحارس!':'مخلب الحارس'):e.heavy?'ضربة خطرة!':'هجوم قريب',e.x,e.y-37);
      }
      if(e.hp<=0){ctx.fillStyle='#58634b';ctx.fillRect(e.x-9,e.y-3,18,5);continue;}
      let x=e.x,y=e.y;const prior=old?.enemies.find(n=>n.id===e.id);
      if(prior){x=prior.x+(x-prior.x)*blend;y=prior.y+(y-prior.y)*blend;}
      ctx.fillStyle='#263a2d';ctx.fillRect(x-13,y,26,5);
      ctx.fillStyle=e.id==='warden'?'#b77482':e.id==='wolf'?'#909580':'#8ca968';ctx.fillRect(x-11,y-18,22,18);ctx.fillRect(x-7,y-22,14,5);
      if(e.id==='wolf'){ctx.fillRect(x-11,y-25,5,10);ctx.fillRect(x+6,y-25,5,10);}
      ctx.fillStyle='#f1d1a0';ctx.fillRect(x-6,y-14,3,3);ctx.fillRect(x+3,y-14,3,3);
      ctx.fillStyle='#26332c';ctx.fillRect(x-20,y-33,40,4);ctx.fillStyle='#d77e5b';ctx.fillRect(x-20,y-33,40*e.hp/e.max_hp,4);
    }
    const cls={...CLASSES.find(n=>n.id===c.class_id),weaponFamily:view.gear?.effective.family,
      armorFamily:view.gear?.items.find(row=>row.id===view.gear.equipped.armor)?.family},direction=Math.abs(p.ax)>Math.abs(p.ay)?(p.ax>0?'right':'left'):(p.ay>0?'down':'up');
    ctx.globalAlpha=c.stealth_until>c.clock?0.4:1;
    if(c.status==='dead'){ctx.save();ctx.translate(p.x,p.y);ctx.rotate(-Math.PI/2);drawCharacter(ctx,0,0,cls,'up',0);ctx.restore();}
    else drawCharacter(ctx,p.x,p.y,cls,direction,c.clock/100);
    ctx.globalAlpha=1;
    if(c.guard){ctx.strokeStyle='#c4e1d5';ctx.lineWidth=3;ctx.beginPath();ctx.arc(p.x,p.y-10,20,Math.atan2(p.ay,p.ax)-1,Math.atan2(p.ay,p.ax)+1);ctx.stroke();}
    for(const shot of c.shots){
      const magical=shot.family?shot.family==='staff':c.class_id==='mage';
      ctx.strokeStyle=magical?'#b9a4e9':'#f5d583';ctx.lineWidth=shot.pierce?4:2;
      ctx.beginPath();ctx.moveTo(shot.x,shot.y);ctx.lineTo(shot.x-shot.ax*17,shot.y-shot.ay*17);ctx.stroke();
      ctx.fillStyle=magical?'#b9a4e9':'#e8cb7c';ctx.fillRect(shot.x-3,shot.y-3,magical?7:9,magical?7:3);}
    for(const e of c.effects){
      ctx.fillStyle=['damage','fire'].includes(e.kind)?'#f59a63':e.kind==='heal'?'#a6e7a5':'#f4d792';
      if(e.kind==='fire'||e.kind==='spin'){ctx.strokeStyle=ctx.fillStyle;ctx.lineWidth=4;ctx.beginPath();ctx.arc(e.x,e.y,e.kind==='fire'?75:70,0,Math.PI*2);ctx.stroke();}
      else if(e.kind==='quake'||e.kind==='claw'){
        ctx.strokeStyle='#ff8b6b';ctx.lineWidth=5;
        ctx.beginPath();ctx.arc(e.x,e.y,e.kind==='quake'?100:45,0,Math.PI*2);ctx.stroke();
      }
      else if(e.kind==='thrust'||e.kind==='jab'){
        ctx.strokeStyle='#f4e7b8';ctx.lineWidth=e.kind==='thrust'?3:2;const reach=e.kind==='thrust'?85:25;
        ctx.beginPath();ctx.moveTo(p.x,p.y);ctx.lineTo(p.x+p.ax*reach,p.y+p.ay*reach);ctx.stroke();
      }
      else if(e.kind==='heavy'||e.kind==='orb'){
        ctx.strokeStyle=e.kind==='orb'?'#c3a4ed':'#ecb46d';ctx.lineWidth=5;ctx.beginPath();
        const angle=Math.atan2(p.ay,p.ax);ctx.arc(e.x,e.y,e.kind==='orb'?38:32,e.kind==='orb'?0:angle-1.8,e.kind==='orb'?Math.PI*2:angle+1.8);ctx.stroke();
      }
      else if(e.kind==='slash'){
        ctx.strokeStyle='#fff0b4';ctx.lineWidth=3;const angle=Math.atan2(p.ay,p.ax);
        ctx.beginPath();ctx.arc(e.x,e.y,16,angle-1,angle+1);ctx.stroke();
      }
      else if(e.amount){ctx.font='bold 13px Tahoma';ctx.fillText((e.kind==='xp'?'+ خبرة ':e.kind==='heal'?'+':'−')+e.amount,e.x,e.y-30);}
      else{ctx.fillRect(e.x-10,e.y-15,20,4);ctx.fillRect(e.x-2,e.y-23,4,20);}
    }
    const target=this.target();
    if(target.target_x!==undefined){
      ctx.strokeStyle='#fff0c0';ctx.lineWidth=1;ctx.beginPath();
      ctx.arc(target.target_x,target.target_y,5,0,Math.PI*2);ctx.stroke();
    }
    ctx.restore();
  }
}
