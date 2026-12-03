// Visual path for an ALREADY authorized engine journey. No NPC decisions here.
import {canStand,WORLD} from './core.mjs';
const STEP=8,W=WORLD.width/STEP,H=WORLD.height/STEP,cache=new Map();
const roads=[[421,150,100,470],[112,298,770,47],[358,258,244,128],[206,205,32,107],[687,208,28,218],[215,331,28,98],[476,431,210,30]];
const onRoad=(x,y)=>roads.some(([rx,ry,w,h])=>x>=rx&&x<=rx+w&&y>=ry&&y<=ry+h);
export function clearSegment(a,b){
  const steps=Math.max(1,Math.ceil(Math.hypot(b.x-a.x,b.y-a.y)/2));
  for(let i=0;i<=steps;i++)if(!canStand(a.x+(b.x-a.x)*i/steps,a.y+(b.y-a.y)*i/steps))return false;
  return true;
}
function cell(point){
  let best=null;
  for(let dy=-2;dy<=2;dy++)for(let dx=-2;dx<=2;dx++){
    const x=Math.round(point.x/STEP)+dx,y=Math.round(point.y/STEP)+dy;
    const p={x:x*STEP,y:y*STEP};
    if(x<0||x>=W||y<0||y>=H||!clearSegment(point,p))continue;
    const distance=Math.hypot(p.x-point.x,p.y-point.y);
    if(!best||distance<best.distance)best={x,y,distance};
  }
  return best;
}
export function visualPath(start,end){
  const key=[start.x,start.y,end.x,end.y].map(Math.round).join(',');
  if(cache.has(key))return cache.get(key);
  const a=cell(start),b=cell(end);if(!a||!b)return null;
  const index=(x,y)=>y*W+x,goal=index(b.x,b.y),first=index(a.x,a.y);
  const scores=new Float64Array(W*H).fill(Infinity),parents=new Int32Array(W*H).fill(-1),closed=new Uint8Array(W*H),heap=[];
  function push(item){let i=heap.length;heap.push(item);while(i){const p=(i-1)>>1;if(heap[p].f<=item.f)break;heap[i]=heap[p];i=p;heap[i]=item;}}
  function pop(){const best=heap[0],last=heap.pop();if(heap.length){heap[0]=last;let i=0;while(true){let j=i*2+1;if(j>=heap.length)break;if(j+1<heap.length&&heap[j+1].f<heap[j].f)j++;if(heap[i].f<=heap[j].f)break;[heap[i],heap[j]]=[heap[j],heap[i]];i=j;}}return best;}
  scores[first]=0;push({id:first,f:0});
  while(heap.length){
    const {id}=pop();if(closed[id])continue;if(id===goal)break;closed[id]=1;
    const x=id%W,y=Math.floor(id/W);
    for(const [dx,dy] of [[1,0],[-1,0],[0,1],[0,-1]]){
      const nx=x+dx,ny=y+dy;if(nx<0||nx>=W||ny<0||ny>=H)continue;
      const ni=index(nx,ny);if(closed[ni]||!canStand(nx*STEP,ny*STEP))continue;
      const next=scores[id]+(onRoad(nx*STEP,ny*STEP)?1:4);
      if(next<scores[ni]){scores[ni]=next;parents[ni]=id;push({id:ni,f:next+Math.abs(nx-b.x)+Math.abs(ny-b.y)});}
    }
  }
  if(scores[goal]===Infinity)return null;
  const points=[];for(let id=goal;id!==-1;id=parents[id])points.push({x:(id%W)*STEP,y:Math.floor(id/W)*STEP});
  points.reverse();points.unshift({...start});points.push({...end});
  const clean=points.filter((p,i)=>i===0||p.x!==points[i-1].x||p.y!==points[i-1].y);
  if(!clean.slice(1).every((p,i)=>clearSegment(clean[i],p)))return null;
  const lengths=[0];for(let i=1;i<clean.length;i++)lengths.push(lengths[i-1]+Math.hypot(clean[i].x-clean[i-1].x,clean[i].y-clean[i-1].y));
  const path={points:clean,lengths,total:lengths.at(-1)};
  cache.set(key,path);if(cache.size>64)cache.delete(cache.keys().next().value);
  return path;
}
export function pathPosition(path,progress){
  if(!path)return null;
  const distance=Math.max(0,Math.min(1,progress))*path.total;
  let i=1;while(i<path.lengths.length-1&&path.lengths[i]<distance)i++;
  const a=path.points[i-1]??path.points[0],b=path.points[i]??a;
  const span=(path.lengths[i]??0)-(path.lengths[i-1]??0),p=span?(distance-path.lengths[i-1])/span:0;
  return {x:a.x+(b.x-a.x)*p,y:a.y+(b.y-a.y)*p,distance,
    direction:Math.abs(b.x-a.x)>Math.abs(b.y-a.y)?(b.x>a.x?'right':'left'):(b.y>a.y?'down':'up')};
}
export function journeyPosition(trip,sites,seconds,origin=null,resolvePath=visualPath){
  const a=origin??(Number.isFinite(trip.from_x)?{x:trip.from_x,y:trip.from_y}:sites.find(s=>s.id===trip.origin));
  const b=Number.isFinite(trip.to_x)?{x:trip.to_x,y:trip.to_y}:sites.find(s=>s.id===trip.destination);
  if(!a||!b||trip.due<=trip.start)return null;
  return pathPosition(resolvePath(a,b),(seconds-trip.start)/(trip.due-trip.start));
}
export function visibleActors(scene,seconds,resolvePath=visualPath){
  if(scene.sight){
    return scene.sight.actors.map(actor=>{
      const motion=actor.motion;
      const pose=motion?pathPosition(motion.path,(seconds-motion.start)/(motion.due-motion.start)):null;
      return pose?{...actor,...pose,walkDistance:pose.distance}:actor;
    });
  }
  const actors=new Map(scene.people.map(p=>[p.id,p]));
  for(const motion of scene.motions??[]){
    // A witnessed departure belongs to the site where it was seen. A later
    // arrival elsewhere must not keep drawing that previous site's traveller.
    if(scene.location_id&&motion.origin!==scene.location_id)continue;
    if(seconds<motion.start||seconds>=motion.due)continue;
    const p=journeyPosition(motion,scene.sites,seconds,null,resolvePath);
    if(p)actors.set(motion.actor_id,{id:motion.actor_id,name:motion.name,...p,walkDistance:p.distance});
  }
  return [...actors.values()];
}
export function siteGates(site,exits,sites){
  if(!site)return [];
  const gates=[];
  for(const exit of exits){
    const dest=sites.find(s=>s.id===exit.destination);if(!dest)continue;
    const angle=Math.atan2(dest.y-site.y,dest.x-site.x);
    for(const degrees of[0,25,-25,50,-50,75,-75,100,-100,135,-135,180]){
      const a=angle+degrees*Math.PI/180,r=site.radius-12;
      const p={x:Math.round(site.x+Math.cos(a)*r),y:Math.round(site.y+Math.sin(a)*r)};
      if(canStand(p.x,p.y)&&gates.every(g=>Math.hypot(g.x-p.x,g.y-p.y)>=35)){
        gates.push({...p,...exit,name:dest.name??dest.id});break;
      }
    }
  }
  return gates;
}
export function daylight(seconds){
  const hour=((seconds%86400)+86400)%86400/3600;
  if(hour<4||hour>=22)return {hour,darkness:.42,warmth:0,label:'ليل'};
  if(hour>=6&&hour<20)return {hour,darkness:0,warmth:0,label:'نهار'};
  const dawn=hour<6;
  const t=dawn?(6-hour)/2:(hour-20)/2;
  const shade=t*t*(3-2*t);
  return {hour,darkness:.42*shade,warmth:.36*shade*(1-shade),label:dawn?'فجر':'غروب'};
}
