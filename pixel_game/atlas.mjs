import {ATLAS_SIZE,ATLAS_POINTS,boundedPan,playerMapPoint,atlasAction} from './atlas_geometry.mjs';
const $=id=>document.getElementById(id);
const seconds=value=>`${new Intl.NumberFormat('ar-IQ').format(value)} ثانية من زمن العالم`;

export class AtlasPanel{
  constructor(terrain,onTravel,refresh,atGate){
    this.dialog=$('atlas-dialog');this.viewport=$('atlas-viewport');this.layer=$('atlas-world');
    this.markers=$('atlas-markers');this.view=null;this.destination=null;this.connected=false;
    this.onTravel=onTravel;this.refresh=refresh;this.atGate=atGate;this.sending=false;
    this.camera={x:0,y:0,w:0,h:0,fit:1,zoom:1};this.markerRows=[];this.signature='';this.drag=null;
    const ground=$('atlas-ground').getContext('2d');ground.imageSmoothingEnabled=false;
    ground.fillStyle='#283e32';ground.fillRect(0,0,720,480);ground.drawImage(terrain,16,60,540,360);
    // Existing glade, shown as a separate exploration area, never a new region.
    for(let y=90;y<240;y+=8)for(let x=580;x<712;x+=8){
      ground.fillStyle=(x+y)%24?'#36583d':'#4a7048';ground.fillRect(x,y,8,8);
    }
    $('close-atlas').onclick=()=>this.dialog.close();
    $('atlas-destination').onchange=event=>{this.destination=event.target.value;this.render();};
    $('atlas-go').onclick=async()=>{
      const action=atlasAction(this.connected?this.view:null,this.destination,this.atGate());
      if(action.disabled||this.sending)return;
      $('atlas-notice').textContent='';
      this.sending=true;this.render();
      try{if(!await this.onTravel(action))$('atlas-notice').textContent='رفض المحرك التنقل؛ حدّث الخريطة وتحقق من الوصول والنشاط.';}
      finally{this.sending=false;this.refresh();this.render();}
    };
    $('atlas-zoom-in').onclick=()=>this.zoom(1.35);
    $('atlas-zoom-out').onclick=()=>this.zoom(1/1.35);
    $('atlas-fit').onclick=()=>{this.camera.zoom=1;this.resize(true);};
    this.viewport.addEventListener('wheel',event=>{
      event.preventDefault();const box=this.viewport.getBoundingClientRect();
      this.zoom(event.deltaY<0?1.18:1/1.18,event.clientX-box.left,event.clientY-box.top);
    },{passive:false});
    this.viewport.addEventListener('pointerdown',event=>{
      if(event.button!==0||event.target.closest('button'))return;
      this.drag={id:event.pointerId,x:event.clientX,y:event.clientY};
      this.viewport.setPointerCapture(event.pointerId);this.viewport.focus();
    });
    this.viewport.addEventListener('pointermove',event=>{
      if(this.drag?.id!==event.pointerId)return;
      this.camera.x+=event.clientX-this.drag.x;this.camera.y+=event.clientY-this.drag.y;
      this.drag={id:event.pointerId,x:event.clientX,y:event.clientY};this.clamp();this.cameraFrame();
    });
    for(const event of ['pointerup','pointercancel','lostpointercapture'])this.viewport.addEventListener(event,()=>{this.drag=null;});
    this.viewport.addEventListener('keydown',event=>{
      if(event.target!==this.viewport)return;
      const step={ArrowLeft:[40,0],ArrowRight:[-40,0],ArrowUp:[0,40],ArrowDown:[0,-40]}[event.code];
      if(step){event.preventDefault();this.camera.x+=step[0];this.camera.y+=step[1];this.clamp();this.cameraFrame();}
    });
    new ResizeObserver(()=>this.resize()).observe(this.viewport);
  }
  get scale(){return this.camera.fit*this.camera.zoom;}
  clamp(){Object.assign(this.camera,boundedPan(this.camera.x,this.camera.y,this.scale,this.camera.w,this.camera.h));}
  resize(fit=false){
    const c=this.camera,oldScale=this.scale;
    const x=c.w?(c.w/2-c.x)/oldScale:360,y=c.h?(c.h/2-c.y)/oldScale:240;
    c.w=this.viewport.clientWidth;c.h=this.viewport.clientHeight;if(!c.w||!c.h)return;
    c.fit=Math.min(c.w/720,c.h/480);
    c.x=c.w/2-(fit?360:x)*this.scale;c.y=c.h/2-(fit?240:y)*this.scale;
    this.clamp();this.cameraFrame();
  }
  zoom(factor,x=this.camera.w/2,y=this.camera.h/2){
    const before=this.scale;this.camera.zoom=Math.max(1,Math.min(3,this.camera.zoom*factor));
    const ratio=this.scale/before;this.camera.x=x-(x-this.camera.x)*ratio;this.camera.y=y-(y-this.camera.y)*ratio;
    this.clamp();this.cameraFrame();
  }
  cameraFrame(){
    if(this.frame)return;
    this.frame=requestAnimationFrame(()=>{this.frame=null;this.paintCamera();});
  }
  paintCamera(){
    const c=this.camera;this.layer.style.transform=`translate(${c.x}px,${c.y}px) scale(${this.scale})`;
    const rows=[...this.markerRows,{node:$('atlas-player'),point:playerMapPoint(this.view)}];
    for(const {node,point}of rows){
      if(!point){node.hidden=true;continue;}
      const x=c.x+point.x*this.scale,y=c.y+point.y*this.scale;
      node.hidden=x<10||y<10||x>c.w-10||y>c.h-10;
      node.style.left=x+'px';node.style.top=y+'px';
      node.dataset.align=x>c.w-80?'right':x<80?'left':'';
    }
    this.viewport.dataset.zoom=String(c.zoom);this.viewport.dataset.pan=JSON.stringify([c.x,c.y]);
    $('atlas-zoom-out').disabled=c.zoom<=1;$('atlas-zoom-in').disabled=c.zoom>=3;
  }
  open(){this.connected=false;this.loading=true;$('atlas-notice').textContent='';this.dialog.showModal();this.resize();this.render();this.refresh();}
  unavailable(){this.connected=false;this.loading=false;if(this.dialog.open)this.render();}
  update(view){
    if(view?.format!=='carlos-atlas-v1')throw Error('Invalid atlas view');
    this.view=view;this.connected=true;this.loading=false;
    if(!view.places.some(p=>p.id===this.destination))this.destination=view.target_id??view.journey?.destination??view.location_id;
    if(this.dialog.open)this.render();
  }
  render(){
    const view=this.view;
    if(!view){$('atlas-status').textContent='جارٍ قراءة الطرق والوصول من المحرك…';$('atlas-go').disabled=true;return;}
    const name=id=>view.places.find(p=>p.id===id)?.name??'موقع غير مستكشف';
    const signature=JSON.stringify(view.places);
    if(signature!==this.signature){
      this.signature=signature;this.markerRows=[];
      const buttons=[],options=[];
      for(const place of view.places){
        const point=ATLAS_POINTS[place.id];if(!point)continue;
        const button=document.createElement('button');button.type='button';button.className='atlas-pin';
        button.dataset.place=place.id;button.dataset.discovered=String(place.discovered);
        const pin=document.createElement('span');pin.className='atlas-pin-art';pin.textContent=place.discovered?'◆':'؟';
        const label=document.createElement('span');label.className='atlas-label';label.textContent=place.name;
        button.append(pin,label);button.setAttribute('aria-label',place.name+(place.discovered?' · مكتشف':' · طريق معلوم، غير مستكشف'));
        button.onclick=()=>{this.destination=place.id;this.render();};
        buttons.push(button);this.markerRows.push({node:button,point});
        const option=document.createElement('option');option.value=place.id;option.textContent=place.name+(place.discovered?'':' · غير مستكشف');options.push(option);
      }
      this.markers.replaceChildren(...buttons);$('atlas-destination').replaceChildren(...options);
    }
    $('atlas-destination').value=this.destination??'';
    for(const {node}of this.markerRows){node.classList.toggle('selected',node.dataset.place===this.destination);}
    $('atlas-location').textContent=view.journey?`في الطريق: ${name(view.journey.origin)} ← ${name(view.journey.destination)}`:
      `موقعك المؤكد: ${name(view.location_id)}${view.zone==='ruins'?' · أطلال الحارس':''}`;
    $('atlas-target').textContent=view.target_id?`الوجهة المعتمدة: ${name(view.target_id)}`:'لم تعتمد وجهة جديدة';
    $('atlas-status').textContent=!this.connected?(this.loading?'جارٍ تأكيد الوصول والطرق…':'تعذر تأكيد الخريطة؛ أعد فتحها أو انتظر القراءة.'):view.journey?
      `بانتظار تأكيد الوصول · متبقٍ ${Math.max(0,view.journey.due-view.time_seconds)}ث${view.simulation.paused?' · زمن العالم متوقف':''}`:
      view.combat?'أنت في الاستكشاف؛ العودة عبر البوابة الحالية.':'المواقع المكتشفة ظاهرة؛ الضباب يغطي ما لم تصل إليه.';
    const quote=view.quotes.find(q=>q.destination===this.destination);
    $('atlas-duration').textContent=quote?seconds(quote.seconds):'لا طريق معلوم';
    const legs=(quote?.route_ids??[]).map(id=>{
      const road=view.roads.find(r=>r.id===id),li=document.createElement('li');
      li.textContent=road?`${name(road.a)} ↔ ${name(road.b)} · ${seconds(road.seconds)}`:id;return li;
    });$('atlas-legs').replaceChildren(...legs);
    const action=atlasAction(this.connected?view:null,this.destination,this.atGate());
    $('atlas-go').textContent=this.sending?'جارٍ طلب التنقل…':action.label;
    $('atlas-go').disabled=this.sending||Boolean(action.disabled);
    this.paintMap(quote);this.cameraFrame();
  }
  paintMap(quote){
    const fog=$('atlas-fog').getContext('2d');fog.clearRect(0,0,720,480);
    for(let y=0;y<480;y+=12)for(let x=0;x<720;x+=12){
      if(this.view.places.some(p=>p.discovered&&ATLAS_POINTS[p.id]&&
          Math.hypot(x+6-ATLAS_POINTS[p.id].x,y+6-ATLAS_POINTS[p.id].y)<64))continue;
      fog.fillStyle=(x+y)%36?'#172c2a':'#203733';fog.fillRect(x,y,12,12);
    }
    const ctx=$('atlas-roads').getContext('2d');ctx.clearRect(0,0,720,480);
    for(const road of this.view.roads){
      const a=ATLAS_POINTS[road.a],b=ATLAS_POINTS[road.b];if(!a||!b)continue;
      const selected=quote?.route_ids.includes(road.id)||this.view.journey?.route_id===road.id;
      ctx.beginPath();ctx.moveTo(a.x,a.y);ctx.lineTo(b.x,b.y);
      ctx.strokeStyle=selected?'#f4d68b':'#93aa82';ctx.lineWidth=selected?4:2;ctx.setLineDash(selected?[]:[5,4]);ctx.stroke();
    }
  }
}
