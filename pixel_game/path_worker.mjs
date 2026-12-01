// Only geometry for an already approved route. No world clock or NPC policy.
import {visualPath} from './navigation.mjs';
self.onmessage=({data})=>{
  const {key,start,end}=data;
  self.postMessage({key,path:visualPath(start,end)});
};
