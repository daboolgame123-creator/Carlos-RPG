import {CLASSES,createPlayer,movePlayer,movementAxes} from './core.mjs';
import {createRenderer,drawCharacter} from './render.mjs';

const $=id=>document.getElementById(id);
const keys=new Set(),world=$('world'),renderer=createRenderer(world);
let screen='menu',selected=CLASSES[0],player=createPlayer(selected.id),last=0,welcomeTime=0;
const logo=$('logo').getContext('2d');
logo.font='bold 65px Tahoma';logo.textAlign='center';logo.direction='rtl';
logo.fillStyle='#6b5939';logo.fillText('كارلوس',120,65);logo.fillStyle='#e8c97d';logo.fillText('كارلوس',120,60);
// Low-resolution canvas preserves joined Arabic letterforms with a pixel edge.
for(let x=20;x<220;x+=20){logo.fillStyle='#fff0b933';logo.fillRect(x,22,3,2);}

function show(next,focusId){
  keys.clear();screen=next;document.body.dataset.screen=next;
  $('menu').hidden=next!=='menu';$('selection').hidden=next!=='selection';
  $('hud').hidden=!['village','pause'].includes(next);$('pause').hidden=next!=='pause';
  if(focusId)$(focusId).focus({preventScroll:true});
}
const statLabels=[['hp','الصحة'],['mana','الطاقة'],['power','القوة'],['armor','الدفاع'],['speed','السرعة']];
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
$('enter-village').onclick=()=>{
  player=createPlayer(selected.id);$('hud-class').textContent=selected.name;$('hud-health').textContent=`الصحة ${selected.hp} / ${selected.hp}`;
  const portrait=$('hud-portrait').getContext('2d');portrait.clearRect(0,0,32,40);drawCharacter(portrait,16,38,selected);
  welcomeTime=performance.now();$('welcome').classList.remove('faded');show('village','world');
};
function pause(){if(screen==='village')show('pause','resume');}
$('pause-button').onclick=pause;
$('resume').onclick=()=>show('village','world');
$('change-class').onclick=()=>show('selection','enter-village');
$('return-menu').onclick=()=>show('menu','new-game');
$('controls').onclick=()=>{$('help').showModal();};
$('close-help').onclick=()=>{$('help').close();};
window.addEventListener('keydown',event=>{
  if($('help').open)return;
  if(event.code==='Escape'&&!event.repeat){
    if(screen==='village')pause();else if(screen==='pause')show('village','world');else if(screen==='selection')show('menu','new-game');
    event.preventDefault();return;
  }
  if(screen!=='village'||event.ctrlKey||event.altKey||event.metaKey)return;
  if(['ArrowUp','ArrowDown','ArrowLeft','ArrowRight','KeyW','KeyA','KeyS','KeyD'].includes(event.code)){
    event.preventDefault();keys.add(event.code);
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
  if(screen==='village'){
    const axes=movementAxes(keys);movePlayer(player,axes.x,axes.y,dt);
    if(now-welcomeTime>6500)$('welcome').classList.add('faded');
  }
  // Cap scenery drawing at 30 FPS; movement still follows elapsed time.
  if(now-previousRender>=1000/30){renderer.draw(player,reduceMotion.matches||screen==='pause'?0:now,!['village','pause'].includes(screen));previousRender=now;}
  requestAnimationFrame(frame);
}
show('menu');requestAnimationFrame(frame);
