import {visualPath} from './navigation.mjs';

export class PathPlanner{
  constructor(){
    this.cache=new Map();this.pending=new Map();this.failed=false;
    this.peek=(a,b)=>this.cache.get(this.key(a,b))??null;
    try{
      this.worker=new Worker(new URL('./path_worker.mjs',import.meta.url),{type:'module'});
      this.worker.onmessage=({data})=>this.finish(data.key,data.path);
      this.worker.onerror=()=>{
        this.failed=true;this.worker.terminate();
        // A worker failure must not permanently erase a witnessed traveller.
        // The same bounded collision planner remains authoritative for drawing;
        // never substitute a straight line through a building.
        for(const [key,request] of this.pending)this.finish(key,visualPath(request.a,request.b));
      };
    }catch{this.failed=true;}
  }
  finish(key,path){
    this.cache.set(key,path);if(this.cache.size>64)this.cache.delete(this.cache.keys().next().value);
    this.pending.get(key)?.resolve(path);this.pending.delete(key);
  }
  key(a,b){return [a.x,a.y,b.x,b.y].map(Math.round).join(',');}
  ensure(a,b){
    const key=this.key(a,b);if(this.cache.has(key))return Promise.resolve(this.cache.get(key));
    if(this.failed){const path=visualPath(a,b);this.finish(key,path);return Promise.resolve(path);}
    if(this.pending.has(key))return this.pending.get(key).promise;
    const request={a:{x:a.x,y:a.y},b:{x:b.x,y:b.y}};
    request.promise=new Promise(resolve=>{request.resolve=resolve;});
    this.pending.set(key,request);
    this.worker.postMessage({key,start:request.a,end:request.b});
    return request.promise;
  }
  prime(scene,origin=null){
    const tasks=[];
    for(const m of scene.motions??[])tasks.push(this.ensure({x:m.from_x,y:m.from_y},{x:m.to_x,y:m.to_y}));
    if(scene.player_travel){const t=scene.player_travel,a=origin??scene.sites.find(s=>s.id===t.origin),b=scene.sites.find(s=>s.id===t.destination);if(a&&b)tasks.push(this.ensure(a,b));}
    return Promise.all(tasks);
  }
}
