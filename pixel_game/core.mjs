// Visual prediction only; authoritative movement/ST comes from the engine.
import geometry from '../simulation/src/carlos_sim/village_geometry.json' with {type:'json'};
export const VILLAGE_GEOMETRY=geometry;
export const SPRINT_MULTIPLIER=geometry.sprint_multiplier;
export const CLASSES = Object.freeze([
  {id:'warrior', name:'المحارب', role:'ثبات في وجه الخطر', color:'#b86946', hp:140, mana:20, power:8, armor:9, speed:geometry.class_speeds.warrior,
    description:'يتقدم بخطوات ثابتة ودرع ثقيل. يتحمل الضربات، لكن حركته أبطأ ومداه قصير.',
    abilities:['ضربة السيف','ضربة دوارة','صدّ الهجمات'], advantage:'صحة مرتفعة وصد اتجاهي', weakness:'بطء الحركة وقصر المدى'},
  {id:'ranger', name:'الرامي', role:'عين على الأفق', color:'#72a878', hp:95, mana:40, power:7, armor:4, speed:geometry.class_speeds.ranger,
    description:'خفيف الحركة، يختار المسافة المناسبة قبل إطلاق سهمه. يصعب عليه الصمود في الاشتباك القريب.',
    abilities:['سهم دقيق','سهم نافذ','مراوغة'], advantage:'سرعة ومدى بعيد', weakness:'صحة أقل في القرب'},
  {id:'mage', name:'الساحر', role:'قوة تحتاج إلى تدبير', color:'#9c88cf', hp:75, mana:120, power:10, armor:2, speed:geometry.class_speeds.mage,
    description:'يستعين بالمعرفة والطاقة السحرية. قدراته قوية، لكن صحته قليلة ومخزون طاقته محدود.',
    abilities:['مقذوف سحري','انفجار النار','تعويذة شفاء'], advantage:'قوة سحرية وطاقة مرتفعتان', weakness:'صحة منخفضة وطاقة محدودة'},
  {id:'goblin', name:'الكوبلن', role:'حيلة وخفة قدم', color:'#a3bb55', hp:85, mana:35, power:5, armor:3, speed:geometry.class_speeds.goblin,
    description:'صغير القامة وسريع الخطوة؛ يعتمد على الحيلة والمرونة. قوته المباشرة وقدرته على التحمل أقل.',
    abilities:['طعنة خنجر','اندفاع هجومي','تخفٍ مؤقت'], advantage:'خفة وتخفٍ مؤقت', weakness:'قصر مدى الخنجر'},
].map(c => Object.freeze({...c, abilities:Object.freeze(c.abilities)})));

export const WORLD = Object.freeze({width:geometry.width, height:geometry.height});
export const NEWS_BOARD = Object.freeze(geometry.news_board);
export const BUILDINGS = Object.freeze(geometry.buildings);
export const TREES = Object.freeze(geometry.trees.map(([x,y])=>({x,y})));
export const OBSTACLES = Object.freeze([
  ...BUILDINGS.map(b=>({x:b.x,y:b.y,w:b.w,h:b.h,kind:'building'})),
  ...TREES.map(t=>({x:t.x-6,y:t.y-7,w:12,h:11,kind:'tree'})),
  ...geometry.extra_obstacles,
]);
export function createPlayer(classId) {
  const characterClass = CLASSES.find(c=>c.id===classId);
  if (!characterClass) throw new RangeError('Unknown class');
  return {x:480,y:432,radius:6,direction:'down',distance:0,characterClass};
}
export function canStand(x,y,radius=6,obstacles=OBSTACLES) {
  if (![x,y,radius].every(Number.isFinite) || radius<=0) return false;
  if(x-radius<16 || y-radius<32 || x+radius>WORLD.width-16 || y+radius>WORLD.height-16) return false;
  return !obstacles.some(o=> x+radius>o.x && x-radius<o.x+o.w && y+radius>o.y && y-radius<o.y+o.h);
}
export function movePlayer(player, inputX, inputY, seconds, obstacles=OBSTACLES,sprinting=false) {
  if (![inputX,inputY,seconds].every(Number.isFinite) || seconds<=0) return false;
  const length=Math.hypot(inputX,inputY);
  if (!length) return false;
  // Normalize diagonals; cap a delayed frame and substep to prevent tunnelling.
  const distance=player.characterClass.speed*(sprinting?SPRINT_MULTIPLIER:1)*Math.min(seconds,0.05);
  const dx=inputX/length*distance, dy=inputY/length*distance;
  const steps=Math.max(1,Math.ceil(distance/2));
  const startX=player.x,startY=player.y;
  for(let i=0;i<steps;i++) {
    if(canStand(player.x+dx/steps,player.y,player.radius,obstacles)) player.x+=dx/steps;
    if(canStand(player.x,player.y+dy/steps,player.radius,obstacles)) player.y+=dy/steps;
  }
  player.direction=Math.abs(inputX)>Math.abs(inputY)?(inputX>0?'right':'left'):(inputY>0?'down':'up');
  const moved=Math.hypot(player.x-startX,player.y-startY);
  player.distance+=moved;
  return moved>0;
}
export function cameraFor(player, width=640,height=360) {
  return {x:Math.max(0,Math.min(WORLD.width-width,Math.round(player.x-width/2))),
    y:Math.max(0,Math.min(WORLD.height-height,Math.round(player.y-height/2)))};
}
export function movementAxes(keys) {
  return {x:Number(keys.has('KeyD')||keys.has('ArrowRight'))-Number(keys.has('KeyA')||keys.has('ArrowLeft')),
    y:Number(keys.has('KeyS')||keys.has('ArrowDown'))-Number(keys.has('KeyW')||keys.has('ArrowUp'))};
}
