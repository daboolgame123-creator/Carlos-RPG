import {WORLD, BUILDINGS, TREES, cameraFor, NEWS_BOARD} from './core.mjs';
import {daylight} from './navigation.mjs';

function rect(ctx,x,y,w,h,color){ctx.fillStyle=color;ctx.fillRect(Math.round(x),Math.round(y),w,h);}
function noise(x,y){let n=(x*374761393+y*668265263)^0x12fa91;n=Math.imul(n^(n>>>13),1274126177);return ((n^(n>>>16))>>>0)/4294967296;}
function drawNewsBoard(ctx){
  const {x,y}=NEWS_BOARD;
  rect(ctx,x-17,y+1,34,5,'#344736');
  for(const post of [x-14,x+10]){
    rect(ctx,post,y-23,4,28,'#503828');
    rect(ctx,post,y-23,1,24,'#946842');
  }
  rect(ctx,x-19,y-27,38,21,'#493221');
  rect(ctx,x-17,y-25,34,17,'#8f633d');
  rect(ctx,x-17,y-20,34,1,'#785234');
  rect(ctx,x-21,y-28,42,3,'#b6844d');
  for(const [dx,dy,w,h] of [[-13,-23,9,12],[-1,-21,7,10],[9,-23,5,8]]){
    rect(ctx,x+dx,y+dy,w,h,'#e6d19d');
    rect(ctx,x+dx+2,y+dy,2,2,'#a76244');
    rect(ctx,x+dx+1,y+dy+4,w-2,1,'#a48a56');
  }
}
export function drawCharacter(ctx,x,y,characterClass,direction='down',step=0,scale=1){
  ctx.save();ctx.translate(Math.round(x),Math.round(y));ctx.scale(scale,scale);
  const goblin=characterClass.id==='goblin',mage=characterClass.id==='mage',warrior=characterClass.id==='warrior';
  const skin=goblin?'#a7b75c':'#deb98a',coat=characterClass.color;
  rect(ctx,-7,-1,14,4,'#162d2670');
  const walk=Math.sin(step)*1.5;
  rect(ctx,-5,-7+walk,4,7,'#293033');rect(ctx,1,-7-walk,4,7,'#293033');
  rect(ctx,-6,-2+walk,5,2,'#302b25');rect(ctx,1,-2-walk,5,2,'#302b25');
  rect(ctx,-6,-18,12,13,'#26352f');rect(ctx,-5,-18,10,12,coat);
  rect(ctx,-5,-8,10,2,'#674b32');rect(ctx,-1,-8,2,2,'#d8b666');
  rect(ctx,-8,-16,3,9,coat);rect(ctx,5,-16,3,9,coat);rect(ctx,-8,-8,3,3,skin);rect(ctx,5,-8,3,3,skin);
  rect(ctx,-5,-27,10,10,skin);rect(ctx,-6,-28,12,4,goblin?'#5b763e':'#503e30');
  if(direction!=='up'){
    rect(ctx,direction==='left'?-5:direction==='right'?3:-3,-22,2,2,'#28352f');
    if(direction==='down')rect(ctx,2,-22,2,2,'#28352f');
    rect(ctx,-2,-18,4,1,'#b17e5b');
  }else rect(ctx,-5,-26,10,7,goblin?'#77934b':'#503e30');
  if(goblin){rect(ctx,-9,-25,4,4,skin);rect(ctx,5,-25,4,4,skin);rect(ctx,-3,-30,6,3,'#689049');}
  if(mage){rect(ctx,-8,-28,16,3,'#6f609c');rect(ctx,-5,-33,10,5,'#9c88cf');rect(ctx,-2,-37,4,5,'#b4a0e4');}
  if(warrior){rect(ctx,-6,-29,12,5,'#9eaaa1');rect(ctx,-5,-29,10,2,'#d4d9c5');rect(ctx,-11,-17,6,11,'#657b78');rect(ctx,-10,-16,4,2,'#b2bba1');}
  if(characterClass.id==='ranger'){rect(ctx,-7,-28,14,4,'#496c4c');rect(ctx,-5,-31,10,4,'#6a955e');}
  if(characterClass.armorFamily==='medium'||characterClass.armorFamily==='heavy'){
    rect(ctx,-5,-17,10,9,characterClass.armorFamily==='heavy'?'#8e9e98':'#687c73');rect(ctx,-4,-16,8,2,'#bcc8b0');
  }
  const weapon=characterClass.weaponFamily??({warrior:'sword',ranger:'bow',mage:'staff',goblin:'dagger'}[characterClass.id]);
  if(weapon==='staff'){rect(ctx,9,-28,2,29,'#9a7951');rect(ctx,7,-31,6,5,'#b8d8e6');}
  if(weapon==='sword'){rect(ctx,9,-21,2,20,'#b8c6bd');rect(ctx,7,-5,6,2,'#cfac60');}
  if(weapon==='bow'){rect(ctx,7,-20,2,16,'#bd9861');rect(ctx,9,-17,2,10,'#bd9861');rect(ctx,7,-20,1,16,'#dfd5b1');}
  if(weapon==='dagger'){rect(ctx,9,-15,2,11,'#c6d3c1');rect(ctx,8,-5,4,2,'#97784f');}
  if(weapon==='axe'){rect(ctx,9,-23,2,24,'#9c784b');rect(ctx,10,-23,7,8,'#bdc7ba');rect(ctx,12,-22,5,2,'#e2e4cb');}
  if(weapon==='spear'){rect(ctx,9,-29,2,30,'#9c784b');rect(ctx,8,-34,4,7,'#c7d3c4');}
  ctx.restore();
}
function drawTree(ctx,t){
  rect(ctx,t.x-20,t.y-2,44,8,'#203e2860');rect(ctx,t.x-5,t.y-25,10,26,'#715739');rect(ctx,t.x-2,t.y-25,3,26,'#9b7849');
  const layers=[[-18,-58,36,16,'#274d3a'],[-25,-45,50,17,'#2c5a3d'],[-29,-31,58,15,'#326544'],[-21,-18,42,9,'#244c36']];
  for(const [x,y,w,h,c]of layers)rect(ctx,t.x+x,t.y+y,w,h,c);
  rect(ctx,t.x-12,t.y-56,21,6,'#477849');rect(ctx,t.x-21,t.y-40,23,5,'#4c7e4c');rect(ctx,t.x+7,t.y-27,16,4,'#417749');rect(ctx,t.x-24,t.y-25,10,3,'#679153');
}
function drawBuilding(ctx,b){
  rect(ctx,b.x+6,b.y+4,b.w+10,b.h+5,'#1c382954');
  rect(ctx,b.x,b.y,b.w,b.h,'#bea47c');rect(ctx,b.x,b.y+b.h-9,b.w,9,'#827f67');rect(ctx,b.x+5,b.y,b.w-10,b.h-10,'#d3bd91');
  for(const x of[b.x+6,b.x+b.w-10])rect(ctx,x,b.y,4,b.h-9,'#806345');
  rect(ctx,b.x,b.y+22,b.w,4,'#92734d');
  const doorX=b.x+Math.floor(b.w/2)-9;
  rect(ctx,doorX-3,b.y+b.h-39,24,30,'#94724d');rect(ctx,doorX,b.y+b.h-37,18,30,'#5c4939');rect(ctx,doorX+3,b.y+b.h-34,2,26,'#78603e');rect(ctx,doorX+13,b.y+b.h-20,2,2,'#dbbf73');
  rect(ctx,doorX-5,b.y+b.h-9,28,5,'#b4ac8e');
  for(const wx of[b.x+20,b.x+b.w-36]){rect(ctx,wx-3,b.y+29,20,24,'#816846');rect(ctx,wx,b.y+32,14,17,'#3d6664');rect(ctx,wx+1,b.y+33,5,6,'#95b9a2');rect(ctx,wx+6,b.y+30,2,20,'#b49461');rect(ctx,wx,b.y+39,15,2,'#b49461');}
  // Stepped roof silhouette, original code-drawn art.
  rect(ctx,b.x-8,b.y-13,b.w+16,19,'#4e4438');
  for(let row=0;row<8;row++){
    const inset=(7-row)*5;rect(ctx,b.x-8+inset,b.y-41+row*5,b.w+16-inset*2,5,b.roof);
    for(let tx=b.x-3+inset+(row%2)*9;tx<b.x+b.w+6-inset;tx+=18)rect(ctx,tx,b.y-40+row*5,12,1,'#e2ba7c42');
  }
  rect(ctx,b.x-8,b.y,b.w+16,4,'#674e3e');rect(ctx,b.x+25,b.y-43,b.w-50,3,'#d0aa77');
  rect(ctx,b.x+b.w-28,b.y-51,12,25,'#85847a');rect(ctx,b.x+b.w-30,b.y-53,16,4,'#b6b29b');
  rect(ctx,doorX-8,b.y+8,34,12,'#594d39');ctx.font='9px Tahoma';ctx.textAlign='center';ctx.fillStyle='#f0deae';ctx.direction='rtl';ctx.fillText(b.name,doorX+9,b.y+17);
}
function drawWell(ctx){
  rect(ctx,455,332,52,7,'#24473170');rect(ctx,460,307,40,29,'#7e8b7e');rect(ctx,462,310,36,14,'#bbc1a4');rect(ctx,468,312,24,9,'#355b5a');rect(ctx,472,314,16,4,'#6b9c9a');
  for(let i=0;i<4;i++)rect(ctx,461+i*10,328,1,6,'#566b62');
  rect(ctx,461,282,4,42,'#86643e');rect(ctx,495,282,4,42,'#86643e');rect(ctx,456,279,48,5,'#ab8050');rect(ctx,477,283,2,27,'#d3ba83');rect(ctx,474,302,8,8,'#967b4e');
  for(let i=0;i<4;i++)rect(ctx,454+i*5,270-i*3,52-i*10,4,'#8b6950');
}
function drawStall(ctx){
  rect(ctx,560,262,46,24,'#735d3c');rect(ctx,557,257,52,8,'#b49a62');
  for(let i=0;i<6;i++){rect(ctx,559+i*8,230,8,23,i%2?'#b9bb87':'#698a70');rect(ctx,559+i*8,251,8,5,i%2?'#dad5a3':'#8ba17a');}
  rect(ctx,560,230,2,45,'#8f7046');rect(ctx,604,230,2,45,'#8f7046');
  for(let i=0;i<7;i++)rect(ctx,566+i*5,259+(i%2)*3,4,3,i%2?'#d5ac5f':'#ac6441');
}
function drawResident(ctx,person,selected){
  // Clothes are visual accents; facts and presence come only from the server.
  let hash=0;for(const letter of person.id)hash=(hash*31+letter.charCodeAt(0))>>>0;
  const coats=['#b58d62','#789a8d','#8a7f9e','#9d865e'];
  drawCharacter(ctx,person.x,person.y,{id:'resident',color:coats[hash%coats.length]},person.direction??'down',(person.walkDistance??0)/5);
  ctx.font='10px Tahoma';ctx.textAlign='center';ctx.direction='rtl';
  const width=Math.ceil(ctx.measureText(person.name).width)+12;
  rect(ctx,person.x-width/2,person.y-44,width,13,selected?'#6d603c':'#16322bee');
  ctx.fillStyle='#f2e4be';ctx.fillText(person.name,person.x,person.y-34);
  if(selected){rect(ctx,person.x-9,person.y+5,18,1,'#f3d48f');}
}
function workEffect(ctx,x,y,activity,seconds){
  if(!['working','producing','resting'].includes(activity))return;
  if(activity==='resting'){ctx.font='9px Tahoma';ctx.fillStyle='#c7d8c1';ctx.fillText('ز',x+11,y-30);return;}
  const swing=Math.floor(seconds/3)%2;
  rect(ctx,x+9,y-17-swing*3,2,12,'#aa8254');rect(ctx,x+5,y-21-swing*3,9,4,'#c6c9a7');
  if(swing)rect(ctx,x+16,y-9,2,2,'#efd28b');
}
export function createRenderer(canvas){
  const ctx=canvas.getContext('2d',{alpha:false});ctx.imageSmoothingEnabled=false;
  const lamps=[[390,258],[542,386],[325,325],[794,322]];
  const lampGlow=document.createElement('canvas');lampGlow.width=lampGlow.height=56;
  const lampCtx=lampGlow.getContext('2d');
  const glow=lampCtx.createRadialGradient(28,28,2,28,28,28);
  glow.addColorStop(0,'#efd29455');glow.addColorStop(1,'#edc87500');
  lampCtx.fillStyle=glow;lampCtx.fillRect(0,0,56,56);
  const terrain=document.createElement('canvas');terrain.width=WORLD.width;terrain.height=WORLD.height;
  const t=terrain.getContext('2d');
  rect(t,0,0,960,640,'#597b4a');
  for(let y=0;y<640;y+=8)for(let x=0;x<960;x+=8){
    const n=noise(x,y);rect(t,x,y,8,8,['#597b4a','#5e804d','#62834f','#567648'][Math.floor(n*4)]);
    if(n>.79){rect(t,x+2,y+3,1,3,'#789354');rect(t,x+4,y+4,1,2,'#42683f');}
    if(n>.988){rect(t,x+2,y+2,2,2,'#d6c17b');rect(t,x+3,y+4,1,2,'#83914a');}
  }
  // Connected footpaths, central square and small garden patches.
  rect(t,421,150,100,470,'#8d855e');rect(t,112,298,770,47,'#8d855e');rect(t,358,258,244,128,'#9e9168');
  rect(t,206,205,32,107,'#9e9168');rect(t,687,208,28,218,'#9e9168');rect(t,215,331,28,98,'#9e9168');rect(t,476,431,210,30,'#9e9168');
  for(let y=0;y<640;y+=8)for(let x=0;x<878;x+=8){
    const n=noise(y+180,x);if(n>.72){const c=t.getImageData(x,y,1,1).data;if(c[0]>130){rect(t,x+1,y+2,3,2,'#b2a37a');if(n>.88)rect(t,x+4,y+6,2,1,'#746e51');}}
  }
  // Farm beds: scenery, no simulated yield.
  rect(t,625,516,150,68,'#776449');for(let row=0;row<5;row++){
    rect(t,629,520+row*12,142,6,'#514c36');for(let col=0;col<17;col++){
      rect(t,633+col*8,516+row*12,2,8,'#b5b16b');rect(t,631+col*8,518+row*12,6,2,'#929e58');
    }
  }
  // River + bridge, same geometry as collision banks.
  rect(t,872,0,88,640,'#b4ad7d');rect(t,878,0,82,640,'#4d8b91');
  for(let y=0;y<640;y+=14)for(let x=884;x<960;x+=19)rect(t,x+(y%3),y,10,2,'#77afb0');
  rect(t,869,284,91,68,'#705b3f');for(let x=872;x<960;x+=9)rect(t,x,286,7,64,'#ae9261');rect(t,868,282,92,4,'#d2b882');rect(t,868,349,92,4,'#584c35');
  rect(t,795,254,80,20,'#203e32');
  rect(t,795,254,80,2,'#e2bf72');
  t.font='10px Tahoma';t.direction='rtl';t.textAlign='center';t.fillStyle='#ead294';
  t.fillText('بوابة البرية ←',835,268);
  rect(t,921,276,6,18,'#d2a958');rect(t,921,344,6,18,'#d2a958');
  for(let x=872;x<960;x+=28){rect(t,x,276,4,14,'#8e734b');rect(t,x,341,4,16,'#8e734b');}
  // Fence pieces leave paths open.
  for(const [sx,ex,y]of[[125,321,568],[558,785,592],[130,298,64]]){
    rect(t,sx,y,ex-sx,3,'#b2a078');rect(t,sx,y+6,ex-sx,3,'#8c805a');for(let x=sx;x<ex;x+=22)rect(t,x,y-4,4,18,'#c2ae7f');
  }
  // Tufts around buildings and path stones.
  for(const [x,y]of[[338,245],[607,373],[351,455],[786,483],[149,373]]){
    rect(t,x,y,10,4,'#47683e');rect(t,x+2,y-4,2,7,'#899853');rect(t,x+6,y-7,2,8,'#78904c');
  }
  const scenery=[...BUILDINGS.map(b=>({y:b.y+b.h,draw:()=>drawBuilding(ctx,b)})),...TREES.map(t=>({y:t.y,draw:()=>drawTree(ctx,t)})),{y:336,draw:()=>drawWell(ctx)},{y:286,draw:()=>drawStall(ctx)},
    {y:373,draw:()=>{rect(ctx,326,354,24,19,'#92774b');rect(ctx,328,356,20,15,'#b0935e');rect(ctx,337,355,3,17,'#735d3f');rect(ctx,327,362,22,2,'#735d3f');}},
    {y:358,draw:()=>{rect(ctx,760,340,28,18,'#737d6c');rect(ctx,764,336,18,15,'#a5aa91');rect(ctx,767,338,9,3,'#c0c1a2');}},
    {y:NEWS_BOARD.y+5,draw:()=>drawNewsBoard(ctx)},
  ];
  // Lamps and benches are small decorative details, not interaction targets.
  for(const [x,y]of lamps)scenery.push({y,draw:()=>{rect(ctx,x,y-28,3,28,'#685a3e');rect(ctx,x-4,y-34,11,9,'#323f32');rect(ctx,x-2,y-32,7,5,'#e2c683');rect(ctx,x-5,y-36,13,2,'#64735a');}});
  return {terrain,draw(player,time,menu=false,people=[],selectedId=null,simulationSeconds=43200,region=null){
    const camera=menu?{x:70,y:100}:cameraFor(player,canvas.width,canvas.height);
    ctx.save();ctx.translate(-camera.x,-camera.y);ctx.drawImage(terrain,0,0);
    if(region?.worldContent){
      // Authored scenery marks real engine sites; no resource counts implied.
      rect(ctx,789,140,54,37,'#626d65');rect(ctx,800,147,31,29,'#202d2c');
      rect(ctx,797,143,5,33,'#8c714b');rect(ctx,830,143,5,33,'#8c714b');rect(ctx,795,142,42,5,'#b09a6a');
      for(const [x,y]of [[805,163],[818,165]])rect(ctx,x,y,5,4,'#a9b5b2');
      rect(ctx,327,195,45,28,'#626b59');rect(ctx,337,201,23,19,'#49352b');rect(ctx,343,211,10,7,'#d38d48');
      rect(ctx,82,314,32,9,'#8f6f47');rect(ctx,89,306,32,8,'#a28251');
      rect(ctx,679,224,23,6,'#667d79');rect(ctx,686,229,9,6,'#526764');
      ctx.font='10px Tahoma';ctx.direction='rtl';ctx.textAlign='center';ctx.fillStyle='#f1dfac';
      for(const [label,x,y]of [['منجم الحديد',815,134],['الحدادة',690,235],['فرن الفحم',350,189],['ساحة الحطابين',100,300]]){
        const width=ctx.measureText(label).width+8;rect(ctx,x-width/2,y-10,width,14,'#20352de8');ctx.fillStyle='#f1dfac';ctx.fillText(label,x,y);
      }
    }
    if(!menu&&region?.site){
      for(const g of region.gates){
        rect(ctx,g.x-9,g.y-5,18,10,g.route_id===region.selected?'#ebc875':'#94b7a0');
        ctx.font='9px Tahoma';ctx.direction='rtl';ctx.textAlign='center';
        const text=`${g.name} · F`,w=ctx.measureText(text).width+10;
        rect(ctx,g.x-w/2,g.y-25,w,14,'#132c28ee');ctx.fillStyle='#eddaa4';ctx.fillText(text,g.x,g.y-15);
      }
    }
    const entities=[...scenery];if(!menu)entities.push({y:player.y,draw:()=>{drawCharacter(ctx,player.x,player.y,{...player.characterClass,weaponFamily:player.weaponFamily,armorFamily:player.armorFamily},player.direction,player.distance/5);workEffect(ctx,player.x,player.y,player.activity,simulationSeconds);}});
    if(!menu)for(const person of people)entities.push({y:person.y,draw:()=>{drawResident(ctx,person,person.id===selectedId);workEffect(ctx,person.x,person.y,person.activity_code,simulationSeconds);}});
    entities.sort((a,b)=>a.y-b.y).forEach(e=>e.draw());
    if(!menu){rect(ctx,Math.round(player.x)-9,Math.round(player.y)+6,18,1,'#d5c484');}
    // Restrained water sparkle; visual only.
    for(let i=0;i<12;i++){const y=(i*51+Math.floor(time/220)%24)%640;rect(ctx,888+i%3*22,y,7,1,'#abc7b1');}
    if(!menu){
      const light=daylight(simulationSeconds+(region?.clockOrigin??0));
      if(light.darkness>0){
        rect(ctx,camera.x,camera.y,canvas.width,canvas.height,`rgba(13,24,56,${light.darkness})`);
        if(light.warmth>0)rect(ctx,camera.x,camera.y,canvas.width,canvas.height,`rgba(238,153,83,${light.warmth})`);
        ctx.globalAlpha=light.darkness/.42;
        for(const [x,y]of lamps)ctx.drawImage(lampGlow,x-28,y-56);
        for(const b of BUILDINGS)for(const wx of[b.x+20,b.x+b.w-36])rect(ctx,wx+1,b.y+33,5,6,'#e0b968aa');
      }
    }
    ctx.restore();
  }};
}
