import {CLASSES,createPlayer,movePlayer,movementAxes,NEWS_BOARD} from './core.mjs';
import {createRenderer,drawCharacter} from './render.mjs';
import {nearbyPerson,mappedSite,simulationTime,validateScene} from './bridge.mjs';
import {journeyPosition,visibleActors,daylight,siteGates} from './navigation.mjs';
import {PathPlanner} from './path_planner.mjs';
import {EconomyPanel} from './economy.mjs';
import {marketError} from './market.mjs';
import {villageRegion,locallyPresent,WalkingIntent} from './roaming.mjs';
import {CombatUI} from './combat.mjs';
import {CharacterPanel} from './character.mjs';
import {canReadBoard,NewsPanel} from './news.mjs';
import {ClockControls} from './clock.mjs';
import {AtlasPanel} from './atlas.mjs';
import {EquipmentPanel} from './equipment.mjs';
import {SkillsPanel} from './skills.mjs';
import {ReputationPanel} from './reputation.mjs';
import {nearbyStable,nearArenaGate,arenaGateAvailable,nearbySite,onArenaApproach} from './interaction.mjs';
import {TransitionPanel,BusyIndicator} from './loading.mjs';
import {CompactHUD} from './hud.mjs';
import {VillageMovement} from './village_movement.mjs';
import {SitePanel} from './site_interaction.mjs';

const $=id=>document.getElementById(id);
const keys=new Set(),world=$('world'),renderer=createRenderer(world);
const paths=new PathPlanner();
const originalCanvas={width:world.width,height:world.height};
function resizeWorld(){
  const narrow=innerWidth<=700;
  const width=narrow?Math.max(160,Math.floor(Math.min(320,640*innerWidth/innerHeight))):originalCanvas.width;
  const height=narrow?Math.round(width*innerHeight/innerWidth):originalCanvas.height;
  if(world.width!==width||world.height!==height){world.width=width;world.height=height;world.getContext('2d').imageSmoothingEnabled=false;}
}
window.addEventListener('resize',resizeWorld);resizeWorld();
const transition=new TransitionPanel(),busy=new BusyIndicator();
const walkingIntent=new WalkingIntent();
let screen='menu',selected=CLASSES[0],player=createPlayer(selected.id),last=0,welcomeTime=0;
let scene=null,nearest=null,reading=false,requestSerial=0,lastApplied=0;
let receivedAt=0,previousClock=0,edgeExit=null,travelOrigin=null,inspectedId=null;
let controlQueue=Promise.resolve(),pendingControl=false,pendingTravel=false,routeSignature='',gates=[],connected=false;
let travelMode='auto',regionId=null,walkRequested=null,walkSending=false,visibleScene=null,localScene=null;
let walkRetryAt=0;
let autoIntent=0;
let readingAtlas=false,atlasRequest=0,boardNearSticky=false,arenaNear=false;
let nearbyPlace=null;
const token=document.querySelector('meta[name="carlos-read-token"]').content;
const clockControls=new ClockControls(payload=>command(payload),value=>{$('time-speed').value=String(value.speed);});
const economyPanel=new EconomyPanel(payload=>command(payload));
const newsPanel=new NewsPanel();
const combat=new CombatUI(world,token,payload=>command(payload),()=>{travelMode='auto';if(!reading){connected=false;updateLocalView();readScene(true);}});
const character=new CharacterPanel(payload=>command(payload),()=>readCharacter());
const skills=new SkillsPanel(payload=>command(payload),()=>readCharacter());
const reputation=new ReputationPanel(payload=>command(payload),()=>readRelationships(),()=>$('open-economy').click());
const movement=new VillageMovement(token,view=>{if(!combat.active)hud.updateVitals(view.vitals,false);});
const hud=new CompactHUD({beforeOpen:()=>{keys.clear();movement.stop();combat.clear();combat.enabled=false;},afterClose:()=>{combat.enabled=screen==='village'&&!document.querySelector('dialog[open]');if(screen==='village')world.focus();}});
const sitePanel=new SitePanel(()=>scene,()=>player,siteId=>{
  if(!scene||scene.player_activity)return;
  travelMode='manual';regionId=siteId;walkingIntent.observe(siteId,performance.now()-300);syncWalking();
},service=>{
  if(service==='repair'){$('open-equipment').click();return;}
  economyPanel.tab=service;economyPanel.signature='';$('open-economy').click();
});
$('interact-site').onclick=()=>{if(nearbyPlace&&!$('interact-site').disabled)sitePanel.open(nearbyPlace);};
$('open-reputation').onclick=()=>{keys.clear();combat.clear();combat.enabled=false;reputation.open();};
$('person-social').onclick=()=>{const id=inspectedId;$('person-dialog').close();keys.clear();combat.clear();combat.enabled=false;reputation.open(id);};
reputation.dialog.addEventListener('close',()=>{keys.clear();combat.enabled=screen==='village';world.focus();if(!combat.active)readScene();});
reputation.dialog.addEventListener('cancel',event=>{event.preventDefault();reputation.dialog.close();pause();});
$('open-skills').onclick=()=>{keys.clear();combat.clear();combat.enabled=false;skills.open();readCharacter();};
$('skills-dialog').addEventListener('close',()=>{keys.clear();combat.enabled=screen==='village';world.focus();if(!combat.active)readScene();});
const equipment=new EquipmentPanel(payload=>command(payload),()=>readCharacter());
$('open-equipment').onclick=()=>{keys.clear();combat.clear();combat.enabled=false;equipment.open();};
$('equipment-dialog').addEventListener('close',()=>{keys.clear();combat.enabled=screen==='village';world.focus();if(!combat.active)readScene();});
$('gear-open-resources').onclick=()=>{if(combat.active)return;equipment.dialog.close();$('open-economy').click();};
const atlas=new AtlasPanel(renderer.terrain,beginAtlasTravel,()=>readAtlas(),()=>
  atlas.view?.location_id==='farm'&&!atlas.view?.journey&&nearArenaGate(player,arenaNear));
$('open-atlas').onclick=()=>{keys.clear();combat.clear();combat.enabled=false;atlas.open();};
$('atlas-dialog').addEventListener('close',()=>{keys.clear();atlasRequest++;combat.enabled=screen==='village';world.focus();if(!combat.active)readScene();});
combat.onCharacterView=view=>{
  hud.consumePlayer(view);
  character.consume(view);equipment.consume(view);skills.consume(view);
  $('gear-open-resources').disabled=Boolean(view.combat&&view.combat.status!=='village');
  player.weaponFamily=view.gear?.effective.family;
  player.armorFamily=view.gear?.items.find(row=>row.id===view.gear.equipped.armor)?.family;
};
$('open-character').onclick=()=>{keys.clear();combat.clear();combat.enabled=false;character.open();readCharacter();};
$('character-dialog').addEventListener('close',()=>{keys.clear();combat.enabled=screen==='village';world.focus();if(!combat.active)readScene();});
let arenaPending=false;
combat.busy=busy;
combat.onView=view=>{transition.consume(view);hud.consumePlayer(view);if(combat.active)arenaPending=false;};
combat.onUnavailable=()=>transition.unavailable();
$('enter-combat').onclick=()=>{
  if(arenaPending||!arenaGateAvailable({connected,pendingTravel,scene,point:player,previous:arenaNear}))return;
  keys.clear();movement.stop();arenaPending=true;
  return command({action:'combat_enter'}).then(ok=>{
    if(ok)travelMode='auto';
    else arenaPending=false;
    return ok;
  });
};
$('open-economy').onclick=()=>{keys.clear();updateLocalView();economyPanel.open();};
// Input was cleared on opening. A queued close event must preserve keys pressed
// after the dialog closed, otherwise the first held movement key is lost.
$('economy-dialog').addEventListener('close',()=>{if(screen==='village')world.focus();});
$('open-news').onclick=()=>{
  if(screen!=='village'||!canReadBoard(player,NEWS_BOARD,newsPanel.rows,boardNearSticky))return;
  keys.clear();newsPanel.open();
};
$('news-dialog').addEventListener('close',()=>{keys.clear();if(screen==='village')world.focus();});
function displayClock(now=performance.now()){
  if(!scene)return 0;
  if(scene.simulation?.paused||screen==='pause')return scene.time_seconds;
  return previousClock+(scene.time_seconds-previousClock)*Math.max(0,Math.min(1,(now-receivedAt)/500));
}
function updatePerson(){
  if(!$('person-dialog').open)return;
  const person=localScene?.people.find(p=>p.id===inspectedId);
  $('person-profession').textContent=person?.profession??'غير متاحة الآن';
  $('person-activity').textContent=person?.activity??'غادر نطاق الإدراك المحلي';
  $('person-location').textContent=person?scene.location_name:'لا موقع حالي معلوم';
  $('person-note').textContent=person?'العالم مستمر أثناء قراءة المعلومات.':'المعلومات الحالية محجوبة حتى تلتقي الشخصية مجددًا.';
  $('person-social').disabled=!person;
}
function updateLocalView(){
  if(!scene)return;
  const present=connected&&!pendingTravel&&locallyPresent(scene,regionId,travelMode);
  visibleScene=connected?scene:{...scene,sight:null,people:[],motions:[]};
  localScene=present?scene:{...scene,people:[],motions:[],economy:{...scene.economy,
    offers:[],unavailable_offers:[],contracts:[],can_interact:false,notice:'الوصول المحلي غير مؤكد بعد؛ استأنف الزمن وانتظر انتهاء الطريق.'}};
  economyPanel.update(localScene,connected);updatePerson();
  if(sitePanel.dialog.open)sitePanel.render();
  reputation.local({connected,present:present&&!combat.active,
    nearbyId:present?nearbyPerson(player,localScene.people,nearest?.id)?.id:null});
  newsPanel.update(connected&&present?scene.news_board:null,scene.sites);
  for(const b of $('travel-routes').querySelectorAll('button'))b.disabled=!present;
  $('arrival-status').hidden=present;
  $('arrival-status').textContent=connected?'بانتظار تأكيد الوصول من المحرك'+(scene.simulation?.paused?' · زمن العالم متوقف؛ استأنف لإكمال الطريق':''):'بانتظار استعادة الاتصال وتأكيد الوصول';
  if(!present&&!$('travel-routes').childElementCount){
    const button=document.createElement('button');button.disabled=true;button.dataset.waiting='true';
    button.textContent='الانتقال · بانتظار تأكيد الوصول';$('travel-routes').append(button);
  }
  if(present)for(const b of $('travel-routes').querySelectorAll('[data-waiting]'))b.remove();
}
function syncWalking(){
  if(combat.active||arenaPending)return;
  if(!connected||!scene||travelMode!=='manual'||!regionId||walkSending||scene.player_activity)return;
  walkingIntent.observe(regionId,performance.now());
  if(!scene.player_travel&&!scene.navigation?.pending&&regionId===scene.location_id){walkingIntent.sent=regionId;return;}
  const target=walkingIntent.next(performance.now());if(!target)return;
  walkSending=true;walkRequested=target;walkingIntent.begin(target);
  command({action:'walk',site_id:target}).then(ok=>{walkingIntent.finish(target,ok,performance.now());if(!ok)walkRequested=null;}).finally(()=>{walkSending=false;});
}
function applyScene(result,ticket){
  validateScene(result);if(ticket<lastApplied)return;
  lastApplied=ticket;
  const now=performance.now(),sample=displayClock(now),old=scene;
  previousClock=old?Math.min(sample,result.time_seconds):result.time_seconds;
  receivedAt=now;scene=result;
  movement.consume(scene.movement_view);
  hud.consumeScene(scene);
  // A queued destination can start another real road between scene reads.
  // Its visual origin belongs to that new leg, not the initial click position.
  if(old?.player_travel&&scene.player_travel&&
      (old.player_travel.route_id!==scene.player_travel.route_id||old.player_travel.start!==scene.player_travel.start))travelOrigin=null;
  connected=true;paths.prime(scene,travelOrigin);
  if(travelMode==='auto'||transition.state.phase)transition.consume(scene);
  combat.consume(scene.combat_view);
  if(combat.active)arenaPending=false;
  // A new view follows confirmed engine travel until actual keyboard input.
  // Reloading must not reinterpret a default avatar pose as a new destination.
  if(!old){travelMode=scene.navigation?.mode==='manual'&&scene.movement_view?.locomotion?'manual':'auto';regionId=scene.location_id;walkRequested=scene.navigation?.target_id??null;walkingIntent.sent=walkRequested??scene.location_id;}
  player.activity=scene.player_activity?.kind??null;
  if(!scene.player_travel&&(!old||(travelMode==='auto'&&(old.location_id!==scene.location_id||old.player_travel)))){
    const site=!old&&travelMode==='manual'?scene.movement_view?.locomotion:scene.sites.find(s=>s.id===scene.location_id);
    if(site){player.x=site.x;player.y=site.y;player.distance=0;regionId=site.id??villageRegion(player,scene.sites)?.id??scene.location_id;}travelOrigin=null;
  }
  if(!regionId)regionId=villageRegion(player,scene.sites)?.id??null;
  const hp=scene.player_hp,knownHp=Number.isSafeInteger(hp?.current)&&Number.isSafeInteger(hp?.max)&&hp.max>0;
  document.querySelector('.health-track').hidden=!knownHp;
  if(knownHp)document.querySelector('.health-track i').style.width=`${Math.max(0,Math.min(100,hp.current/hp.max*100))}%`;
  $('hud-health').textContent=knownHp?`صحة المحرك ${hp.current} / ${hp.max}`:'الصحة غير مهيأة في المحرك';
  $('hud-level').textContent=Number.isSafeInteger(scene.player_level)?`المستوى ${scene.player_level}`:'المستوى غير مهيأ في المحرك';
  $('bridge-status').textContent=scene.simulation.error??(scene.simulation.paused?'متصل · الزمن متوقف':scene.simulation.lagging?'متصل · السرعة محدودة بقدرة الجهاز':'متصل · السكان يتصرفون عبر المحرك');
  updateClockStatus(scene.simulation);
  $('time-speed').disabled=Boolean(scene.economy?.rest);
  $('rest-summary').hidden=!scene.economy?.rest;
  $('rest-summary').textContent=scene.economy?.rest?`استراحة · متبقٍ ${scene.economy.rest.remaining_seconds}ث · الإلغاء من الحقيبة`:'';
  $('engine-location').textContent=scene.player_travel?`في الطريق إلى ${scene.sites.find(s=>s.id===scene.player_travel.destination)?.name??''} · متبقٍ ${Math.max(0,scene.player_travel.due-scene.time_seconds)}ث`:`موضع المحرك: ${scene.location_name}`;
  const signature=JSON.stringify([scene.exits,scene.player_travel?.route_id]);
  if(locallyPresent(scene,regionId,travelMode)&&signature!==routeSignature){
    gates=siteGates(scene.sites.find(s=>s.id===scene.location_id),scene.exits??[],scene.sites);
    routeSignature=signature;$('travel-routes').replaceChildren();
    for(const exit of scene.exits??[]){
      if(exit.destination==='glade')continue; // Enter through the visible bridge gate.
      const button=document.createElement('button');button.dataset.route=exit.route_id;
      button.textContent=`${scene.sites.find(s=>s.id===exit.destination)?.name??exit.destination} · ${exit.seconds}ث`;
      button.onclick=()=>travel(exit);$('travel-routes').append(button);
    }
  }
  $('travel-status').textContent='تجول حر · الطرق للتنقل التلقائي';
  updateLocalView();
}
function connectionFailed(){
  transition.unavailable();
  connected=false;nearest=null;if(scene)scene={...scene,people:[],motions:[]};
  $('inspect-person').hidden=false;$('inspect-person').disabled=true;$('inspect-person').textContent='المعلومات · بانتظار تأكيد الاتصال';$('open-news').hidden=true;
  $('sim-time').textContent='وقت المحاكاة غير متاح';$('hud-health').textContent='صحة المحرك غير متاحة';
  $('bridge-status').textContent='تعذرت القراءة؛ تحقق من نافذة تشغيل Python ثم جدّد المشهد.';updatePerson();
  economyPanel.update(scene,false);
  newsPanel.update(null,[]);
  visibleScene=scene;
  updateLocalView();
}
async function readAtlas(){
  if(readingAtlas||!atlas.dialog.open||pendingControl)return;
  readingAtlas=true;const ticket=++atlasRequest;
  const done=busy.begin('جارٍ تحديث الأطلس…');
  try{
    const response=await fetch('/api/atlas',{headers:{'X-Carlos-Read':token},cache:'no-store',credentials:'same-origin'});
    if(!response.ok)throw Error('atlas read');const view=await response.json();
    if(ticket===atlasRequest&&atlas.dialog.open)atlas.update(view);
  }catch{if(ticket===atlasRequest)atlas.unavailable();}
  finally{done();readingAtlas=false;}
}
async function beginAtlasTravel(action){
  if(action.kind==='gate'){
    if(atlas.view?.location_id!=='farm'||atlas.view.journey||!nearArenaGate(player,arenaNear))return false;
    atlas.dialog.close();return $('enter-combat').onclick();
  }
  keys.clear();combat.clear();autoIntent++;travelMode='auto';walkRequested=null;
  if(!scene?.player_travel)travelOrigin={x:player.x,y:player.y};
  pendingTravel=true;atlasRequest++;updateLocalView();
  return command({action:'map_travel',site_id:action.site_id});
}
async function readScene(showBusy=false){
  if(reading||pendingControl||$('character-dialog').open||equipment.dialog.open||skills.dialog.open||combat.active)return;
  const ticket=++requestSerial;reading=true;$('refresh-scene').disabled=true;
  const done=showBusy?busy.begin('جارٍ تحديث المشهد…'):()=>{};
  try{
    const response=await fetch('/api/scene',{headers:{'X-Carlos-Read':token},cache:'no-store',credentials:'same-origin'});
    if(!response.ok)throw new Error('read failed');
    applyScene(await response.json(),ticket);
  }catch{
    if(ticket>=lastApplied)connectionFailed();
  }finally{done();reading=false;$('refresh-scene').disabled=false;}
}
let readingRelationships=false;
async function readRelationships(){
  if(readingRelationships||pendingControl||!reputation.dialog.open)return;
  readingRelationships=true;
  const done=busy.begin('جارٍ تحديث الوجوه والسجل…');
  try{
    const response=await fetch('/api/relationships',{headers:{'X-Carlos-Read':token},cache:'no-store',credentials:'same-origin'});
    if(!response.ok)throw Error('relationships read');
    reputation.consume(await response.json());updateLocalView();
  }catch{reputation.unavailable();}
  finally{done();readingRelationships=false;}
}
function updateClockStatus(simulation){
  clockControls.observe(simulation);
  const stopped=simulation.paused;
  $('world-clock-status').textContent=stopped?'زمن العالم متوقف · إيقاف مؤقت':'زمن العالم جارٍ';
  $('pause-confirmation').textContent=stopped?'العالم متوقف. الحركة والقتال متوقفان حتى المتابعة.':'جارٍ تأكيد إيقاف العالم…';
}
function applyPlayerView(view,ticket){
  if(ticket<lastApplied||scene?.combat_view?.revision>view.revision)return;lastApplied=ticket;connected=true;
  combat.consume(view);updateClockStatus(view.simulation);
  hud.consumePlayer(view);
  if(scene){
    scene={...scene,combat_view:view,player_hp:view.vitals.hp,player_level:view.progress.level,
      simulation:{...scene.simulation,...view.simulation}};
    const hp=view.vitals.hp,known=Number.isSafeInteger(hp.current)&&Number.isSafeInteger(hp.max)&&hp.max>0;
    $('hud-level').textContent=Number.isSafeInteger(view.progress.level)?`المستوى ${view.progress.level}`:'المستوى غير مهيأ في المحرك';
    document.querySelector('.health-track').hidden=!known;
    $('hud-health').textContent=known?`صحة المحرك ${hp.current} / ${hp.max}`:'الصحة غير مهيأة في المحرك';
    if(known)document.querySelector('.health-track i').style.width=`${hp.current/hp.max*100}%`;
  }
}
let readingCharacter=false;
async function readCharacter(){
  if(readingCharacter||pendingControl)return;readingCharacter=true;const ticket=++requestSerial;
  const done=busy.begin('جارٍ تحديث الشخصية…');
  try{
    const response=await fetch('/api/character',{headers:{'X-Carlos-Read':token},cache:'no-store'});
    if(!response.ok)throw Error('character read');applyPlayerView(await response.json(),ticket);
    character.loading=false;if($('character-dialog').open)character.render();
  }catch{$('character-notice').textContent='تعذر تحديث الشخصية؛ تحقق من الاتصال.';if(equipment.dialog.open)equipment.unavailable();if(skills.dialog.open)skills.unavailable();}
  finally{done();readingCharacter=false;}
}
function command(payload){
  const destination=payload.action==='combat_enter'?'glade':payload.action==='combat_leave'?'farm':
    payload.action==='combat_ruins'?'ruins':payload.action==='map_travel'?payload.site_id:
    payload.action==='travel'?scene?.exits?.find(exit=>exit.route_id===payload.route_id)?.destination:null;
  if(destination)transition.request(destination);
  const done=busy.begin(destination?'جارٍ تأكيد الطريق…':'جارٍ تأكيد العملية…');
  controlQueue=controlQueue.then(async()=>{
    pendingControl=true;const ticket=++requestSerial;
    try{
      const response=await fetch('/api/control',{method:'POST',headers:{'X-Carlos-Read':token,'Content-Type':'application/json'},
        body:JSON.stringify({command_id:crypto.randomUUID(),...payload}),cache:'no-store',credentials:'same-origin'});
      if(!response.ok){
        if(destination)transition.finish();
        const rejection=await response.json().catch(()=>null);
        const message=marketError(rejection?.market_error)??'رفض المحرك الطلب؛ تحقق من الحضور والكمية والرصيد والمدخلات المتاحة.';
        $('bridge-status').textContent=message;economyPanel.feedback(message);return false;
      }
      economyPanel.error=null;
      const data=await response.json();
      if(data.player_only)applyPlayerView(data,ticket);
      else if(data.combat_only){combat.consume(data);lastApplied=ticket;updateClockStatus(data.simulation);}else applyScene(data,ticket);
      if(data.relationships)reputation.consume(data.relationships);
      return true;
    }catch{if(destination)transition.finish();connectionFailed();return false;}finally{done();pendingControl=false;if(['travel','map_travel'].includes(payload.action)){pendingTravel=false;updateLocalView();}}
  });return controlQueue;
}
function setTime(paused,speed=clockControls.value.speed){return clockControls.set(paused,speed);}
async function travel(exit){
  if(!connected||!scene||scene.player_travel||pendingTravel||!locallyPresent(scene,regionId,travelMode))return;
  const from={x:player.x,y:player.y};
  const dest=scene.sites.find(s=>s.id===exit.destination);if(!dest)return;
  pendingTravel=true;keys.clear();const intent=++autoIntent;
  if(!await paths.ensure(from,dest)){pendingTravel=false;$('bridge-status').textContent='تعذر رسم طريق آمن؛ اقترب من وسط الموقع.';return;}
  if(intent!==autoIntent){pendingTravel=false;return;}
  keys.clear();travelMode='auto';walkRequested=null;travelOrigin=from;edgeExit=null;command({action:'travel',route_id:exit.route_id});
}
$('time-speed').onchange=()=>setTime(clockControls.value.paused,Number($('time-speed').value));
setInterval(()=>{if(screen!=='village')return;if(reputation.dialog.open){readScene();readRelationships();return;}if(atlas.dialog.open){readAtlas();return;}if(equipment.dialog.open||skills.dialog.open){readCharacter();return;}if(combat.active)return;if($('character-dialog').open){readCharacter();return;}syncWalking();readScene();},500);
function inspectPerson(){
  const person=localScene&&nearbyPerson(player,localScene.people,nearest?.id);
  if(screen!=='village'||!connected||pendingTravel||!locallyPresent(scene,regionId,travelMode)||!person)return;
  keys.clear();inspectedId=person.id;$('person-name').textContent=person.name;
  $('person-profession').textContent=person.profession;$('person-activity').textContent=person.activity;
  $('person-location').textContent=scene.location_name;
  $('person-dialog').showModal();
  updatePerson();
}
$('refresh-scene').onclick=()=>combat.active?combat.poll():readScene(true);
$('inspect-person').onclick=inspectPerson;
$('close-person').onclick=()=>$('person-dialog').close();
$('person-dialog').addEventListener('close',()=>{keys.clear();if(screen==='village')world.focus();});
const logo=$('logo').getContext('2d');
logo.font='bold 65px Tahoma';logo.textAlign='center';logo.direction='rtl';
logo.fillStyle='#6b5939';logo.fillText('كارلوس',120,65);logo.fillStyle='#e8c97d';logo.fillText('كارلوس',120,60);
// Low-resolution canvas preserves joined Arabic letterforms with a pixel edge.
for(let x=20;x<220;x+=20){logo.fillStyle='#fff0b933';logo.fillRect(x,22,3,2);}

function show(next,focusId){
  if(next==='menu'||next==='selection')transition.finish();
  keys.clear();screen=next;document.body.dataset.screen=next;
  if(next!=='village'&&$('news-dialog').open)$('news-dialog').close();
  $('menu').hidden=next!=='menu';$('selection').hidden=next!=='selection';
  $('hud').hidden=!['village','pause'].includes(next);$('pause').hidden=next!=='pause';
  if(focusId)$(focusId).focus({preventScroll:true});
}
const statLabels=[['hp','صحة الفئة الأولية'],['speed','سرعة التجول']];
for(const c of CLASSES){
  const card=document.createElement('article');card.className='class-card';card.dataset.class=c.id;
  // All interpolated data is authored locally in core.mjs; no external content.
  card.innerHTML=`<div class="portrait-scene"><canvas width="32" height="40" aria-label="شخصية ${c.name} بالبكسل" role="img"></canvas></div><h3>${c.name}</h3><p class="role">${c.role}</p><p class="description">${c.description}</p><div class="stats">${statLabels.map(([key,label])=>`<div><span>${label}</span><b>${c[key]}</b></div>`).join('')}<div><span>المستوى</span><b>١</b></div></div><div class="abilities">${c.abilities.map(a=>`<span>${a}</span>`).join('')}</div><p class="tradeoff">ميزة: ${c.advantage}<br>تحدٍّ: ${c.weakness}</p><button type="button" aria-pressed="false">اختيار ${c.name}</button>`;
  drawCharacter(card.querySelector('canvas').getContext('2d'),16,38,c);
  card.querySelector('button').addEventListener('click',()=>selectClass(c));$('class-list').append(card);
}
function selectClass(c){
  selected=c;
  for(const card of document.querySelectorAll('.class-card')){
    const active=card.dataset.class===c.id;card.classList.toggle('selected',active);
    card.querySelector('button').setAttribute('aria-pressed',String(active));
    card.querySelector('button').textContent=active?'تم الاختيار':`اختيار ${CLASSES.find(c=>c.id===card.dataset.class).name}`;
  }
  $('enter-village').textContent=`ابدأ بـ${c.name}`;
}
selectClass(selected);
$('new-game').onclick=()=>show('selection','back');
$('back').onclick=()=>show('menu','new-game');
$('enter-village').onclick=async()=>{
  player=createPlayer(selected.id);$('hud-class').textContent=selected.name;$('hud-health').textContent=`الصحة ${selected.hp} / ${selected.hp}`;
  scene=null;visibleScene=null;localScene=null;nearest=null;edgeExit=null;travelOrigin=null;routeSignature='';gates=[];regionId=null;travelMode='auto';walkRequested=null;walkingIntent.reset();
  const portrait=$('hud-portrait').getContext('2d');portrait.clearRect(0,0,32,40);drawCharacter(portrait,16,38,selected);
  welcomeTime=performance.now();$('welcome').classList.remove('faded');show('village','world');
  await readScene(true);await setTime(false);
  combat.enabled=true;
  if(!combat.active){await command({action:'combat_class',class_id:selected.id});await command({action:'equipment_setup'});}
  else await command({action:'combat_pause',paused:false});
};
function pause(){if(screen==='village'){movement.stop();show('pause','resume');$('pause-confirmation').textContent='جارٍ تأكيد إيقاف العالم…';setTime(true);combat.clear();combat.enabled=false;command({action:'combat_pause',paused:true});}}
$('pause-button').onclick=pause;
$('resume').onclick=()=>{show('village','world');setTime(false);combat.enabled=true;command({action:'combat_pause',paused:false});};
$('change-class').onclick=()=>show('selection','enter-village');
$('return-menu').onclick=()=>show('menu','new-game');
$('controls').onclick=()=>{$('help').showModal();};
$('close-help').onclick=()=>{$('help').close();};
window.addEventListener('keydown',event=>{
  if(hud.settingsOpen||sitePanel.dialog.open)return;
  if(reputation.dialog.open){if(event.code==='KeyR'&&!event.repeat&&!(event.target instanceof HTMLTextAreaElement)&&!(event.target instanceof HTMLInputElement)){event.preventDefault();reputation.dialog.close();}return;}
  if(skills.dialog.open){if(event.code==='KeyK'&&!event.repeat){event.preventDefault();skills.dialog.close();}return;}
  if(equipment.dialog.open){if(event.code==='KeyI'&&!event.repeat){event.preventDefault();equipment.dialog.close();}return;}
  if(atlas.dialog.open){if(event.code==='KeyM'&&!event.repeat){event.preventDefault();atlas.dialog.close();}return;}
  if($('help').open||$('person-dialog').open||$('economy-dialog').open||$('character-dialog').open||$('news-dialog').open)return;
  if(event.code==='Escape'&&!event.repeat){
    if(screen==='village')pause();else if(screen==='pause'){$('resume').click();}else if(screen==='selection')show('menu','new-game');
    event.preventDefault();return;
  }
  if(screen!=='village'||event.ctrlKey||event.altKey||event.metaKey)return;
  if(event.target instanceof HTMLSelectElement)return;
  if(event.code==='KeyK'&&!event.repeat){event.preventDefault();$('open-skills').click();return;}
  if(event.code==='KeyR'&&!event.repeat){event.preventDefault();$('open-reputation').click();return;}
  if(event.code==='KeyI'&&!event.repeat){event.preventDefault();$('open-equipment').click();return;}
  if(event.code==='KeyM'&&!event.repeat){event.preventDefault();$('open-atlas').click();return;}
  if(event.code==='KeyC'&&!event.repeat){event.preventDefault();$('open-character').click();return;}
  if(combat.active){combat.key(event);return;}
  if(arenaPending)return;
  if(event.code==='KeyE'&&!event.repeat&&!$('enter-combat').hidden){$('enter-combat').click();event.preventDefault();return;}
  if(event.code==='KeyE'&&!event.repeat&&!$('open-news').hidden){$('open-news').click();event.preventDefault();return;}
  if(event.code==='KeyE'&&!event.repeat&&!$('interact-site').hidden){$('interact-site').click();event.preventDefault();return;}
  if(event.code==='KeyE'&&!event.repeat){event.preventDefault();inspectPerson();return;}
  if(event.code==='KeyB'&&!event.repeat){event.preventDefault();keys.clear();updateLocalView();economyPanel.open();return;}
  if(event.code==='KeyF'&&!event.repeat&&edgeExit){event.preventDefault();travel(edgeExit);return;}
  if(['ShiftLeft','ShiftRight'].includes(event.code)){event.preventDefault();keys.add(event.code);return;}
  if(['ArrowUp','ArrowDown','ArrowLeft','ArrowRight','KeyW','KeyA','KeyS','KeyD'].includes(event.code)){
    event.preventDefault();
    autoIntent++;
    if(travelMode!=='manual'){travelMode='manual';walkRequested=null;walkingIntent.reset();updateLocalView();}
    keys.add(event.code);
  }
});
window.addEventListener('keyup',event=>keys.delete(event.code));
window.addEventListener('blur',()=>{keys.clear();pause();});
document.addEventListener('visibilitychange',()=>{if(document.hidden){keys.clear();pause();}});
world.addEventListener('pointerdown',()=>{if(screen==='village')world.focus();});
const reduceMotion=window.matchMedia('(prefers-reduced-motion: reduce)');
let previousRender=0;
function frame(now){
  const dt=last?Math.min((now-last)/1000,.05):0;last=now;
  if($('character-dialog').open||atlas.dialog.open||equipment.dialog.open||skills.dialog.open){requestAnimationFrame(frame);return;}
  const simTime=displayClock(now);
  const movable=screen==='village'&&!combat.active&&!document.querySelector('dialog[open]')&&scene&&!scene.player_activity&&!arenaPending&&travelMode==='manual';
  const movementInput=movable?movementAxes(keys):{x:0,y:0};
  movement.set(movementInput.x,movementInput.y,movable&&(keys.has('ShiftLeft')||keys.has('ShiftRight')));
  if(screen==='village'&&!combat.active)movement.pump(now);
  if(combat.active){$('enter-combat').hidden=true;if(screen==='village'&&now-previousRender>=1000/30){combat.draw(now);previousRender=now;}requestAnimationFrame(frame);return;}
  if(scene?.player_travel&&travelMode==='auto'){
    const pose=journeyPosition(scene.player_travel,scene.sites,simTime,travelOrigin,paths.peek);
    if(pose){player.x=pose.x;player.y=pose.y;player.direction=pose.direction;player.distance=pose.distance;}
  }
  if(screen==='village'&&!document.querySelector('dialog[open]')){
    if(scene&&!scene.player_activity&&!arenaPending){
      if(movable)movePlayer(player,movementInput.x,movementInput.y,dt,undefined,movement.input.sprint&&movement.canSprint);
      const next=onArenaApproach(player)?'farm':villageRegion(player,scene.sites,regionId)?.id??null;
      if(next!==regionId){regionId=next;walkingIntent.observe(next,now);nearest=null;$('inspect-person').hidden=true;updateLocalView();}
      edgeExit=connected&&!pendingTravel&&locallyPresent(scene,regionId,travelMode)?nearbyStable(player,gates.map(g=>({...g,id:g.route_id})),edgeExit?.route_id,30,42):null;
      $('travel-status').textContent=edgeExit?`F · السفر إلى ${edgeExit.name}`:scene.player_travel||scene.navigation?.pending?'تجول حر · الوصول المعتمد قيد التنفيذ':'تجول حر · الطرق للتنقل التلقائي';
    }
    if(scene?.player_activity)$('travel-status').textContent=scene.player_activity.kind==='working'?'تعمل الآن · الحركة بعد انتهاء العمل':'تستريح الآن · الحركة بعد انتهاء الراحة';
    arenaNear=arenaGateAvailable({connected,pendingTravel,scene,point:player,previous:arenaNear});
    $('enter-combat').hidden=!arenaNear;
    if(arenaPending)$('travel-status').textContent='طريق فسحة البرية · انتظر الوصول الفعلي';
    if(now-welcomeTime>6500)$('welcome').classList.add('faded');
    nearest=localScene?nearbyPerson(player,localScene.people,nearest?.id):null;
    const boardNear=canReadBoard(player,NEWS_BOARD,newsPanel.rows,boardNearSticky)&&(boardNearSticky||!nearest||
      Math.hypot(player.x-NEWS_BOARD.x,player.y-NEWS_BOARD.y)<=Math.hypot(player.x-nearest.x,player.y-nearest.y));
    boardNearSticky=boardNear;
    nearbyPlace=scene?nearbySite(player,scene.sites,nearbyPlace?.id):null;
    const personCloser=nearest&&nearbyPlace&&Math.hypot(player.x-nearest.x,player.y-nearest.y)+8<Math.hypot(player.x-nearbyPlace.x,player.y-nearbyPlace.y);
    $('interact-site').hidden=!nearbyPlace||Boolean(boardNear)||arenaNear||Boolean(personCloser);
    $('interact-site').disabled=!connected||pendingTravel||Boolean(scene?.player_activity);
    $('interact-site').textContent=nearbyPlace?`E · ${nearbyPlace.name} · الخدمات`:'';
    $('open-news').hidden=!boardNear;
    $('inspect-person').hidden=boardNear||arenaNear;
    const confirmed=connected&&!pendingTravel&&scene&&locallyPresent(scene,regionId,travelMode);
    $('inspect-person').disabled=!confirmed||!nearest;
    if(!confirmed)$('inspect-person').textContent=connected?'المعلومات · بانتظار تأكيد الوصول':'المعلومات · بانتظار تأكيد الاتصال';
    else if(!nearest)$('inspect-person').textContent='اقترب من شخصية للمعلومات';
    if(confirmed&&nearest&&!boardNear)$('inspect-person').textContent=`E · معلومات ${nearest.name}`;
  }
  if(scene){
    $('sim-time').textContent=simulationTime(scene.time_seconds,scene.clock_origin_seconds??0)+` · ${daylight(scene.time_seconds+(scene.clock_origin_seconds??0)).label}`;
    $('map-location').textContent=travelMode==='manual'?scene.sites.find(s=>s.id===regionId)?.name??'داخل القرية':scene.player_travel?'على الطريق':scene.location_name;
  }
  // Cap scenery drawing at 30 FPS; movement still follows elapsed time.
  if(now-previousRender>=1000/30){renderer.draw(player,reduceMotion.matches||screen==='pause'?0:now,!['village','pause'].includes(screen),visibleScene?visibleActors(visibleScene,simTime,paths.peek):[],nearest?.id,simTime,{site:scene&&!scene.player_travel?scene.sites.find(s=>s.id===scene.location_id):null,gates,selected:edgeExit?.route_id,clockOrigin:scene?.clock_origin_seconds??0,worldContent:Boolean(scene?.sites.some(s=>s.id==='iron_mine'))});previousRender=now;}
  requestAnimationFrame(frame);
}
show('menu');requestAnimationFrame(frame);

