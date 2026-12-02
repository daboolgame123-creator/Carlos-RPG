export class PathPlanner{
  constructor(){
    this.cache=new Map();this.pending=new Map();this.failed=false;
    this.worker=new Worker(new URL('./path_worker.mjs',import.meta.url),{type:'module'});
    this.worker.onmessage=({data})=>{
      this.cache.set(data.key,data.path);if(this.cache.size>64)this.cache.delete(this.cache.keys().next().value);
      this.pending.get(data.key)?.(data.path);this.pending.delete(data.key);
    };
    this.worker.onerror=()=>{this.failed=true;for(const resolve of this.pending.values())resolve(null);this.pending.clear();};
    this.peek=(a,b)=>this.cache.get(this.key(a,b))??null;
  }
  key(a,b){return [a.x,a.y,b.x,b.y].map(Math.round).join(',');}
  ensure(a,b){
    const key=this.key(a,b);if(this.cache.has(key))return Promise.resolve(this.cache.get(key));
    if(this.failed)return Promise.resolve(null);
    if(this.pending.has(key))return new Promise(resolve=>{const previous=this.pending.get(key);this.pending.set(key,p=>{previous(p);resolve(p);});});
    return new Promise(resolve=>{this.pending.set(key,resolve);this.worker.postMessage({key,start:{x:a.x,y:a.y},end:{x:b.x,y:b.y}});});
  }
  prime(scene,origin=null){
    const tasks=[];
    for(const m of scene.motions??[])tasks.push(this.ensure({x:m.from_x,y:m.from_y},{x:m.to_x,y:m.to_y}));
    if(scene.player_travel){const t=scene.player_travel,a=origin??scene.sites.find(s=>s.id===t.origin),b=scene.sites.find(s=>s.id===t.destination);if(a&&b)tasks.push(this.ensure(a,b));}
    return Promise.all(tasks);
  }
}
